# macOS release archives contain only the app and its public resources.
function Write-MoiMacIcon($sourceIcon, $resources, $scratch) {
    $icons = "$scratch/AppIcon.iconset"
    $null = [IO.Directory]::CreateDirectory($icons)
    foreach ($size in 16,32,128,256,512) {
        foreach ($scale in 1,2) {
            $pixels = $size * $scale
            $suffix = if ($scale -eq 2) { '@2x' } else { '' }
            $file = "$icons/icon_${size}x$size$suffix.png"
            Invoke-MoiTool sips -s format png -z $pixels $pixels $sourceIcon --out $file | Out-Null
        }
    }
    Invoke-MoiTool iconutil -c icns $icons -o "$resources/AppIcon.icns"
}

function Export-MoiMacBundle($native, $files, $camera) {
    $exe = if ($config.executable) { $config.executable } else { $config.id.Split('.')[-1] }
    Test-MoiExecutable $exe
    $archive = "$releaseDir/$exe-$appVersion-$($profileInfo.system).zip"
    $icon = if ($config.macosIcon) { $config.macosIcon }
            elseif ($config.androidIcon) { $config.androidIcon }
            else { "$root/assets/moi.png" }
    $name = [Security.SecurityElement]::Escape($config.name)
    $version = ($appVersion -split '[-+]', 2)[0]
    $code = if ($config.versionCode) { $config.versionCode } else { 1 }
    $usage = if ($camera) {
        "<key>NSCameraUsageDescription</key><string>$name uses the camera for capture and preview.</string>"
    }
    Invoke-MoiScratch {
        param($scratch)
        $bundle = "$scratch/$exe.app"
        $contents = "$bundle/Contents"
        $resources = "$contents/Resources"
        $null = [IO.Directory]::CreateDirectory("$contents/MacOS")
        $null = [IO.Directory]::CreateDirectory($resources)
        [IO.File]::Copy("$native/moi", "$contents/MacOS/$exe")
        Invoke-MoiTool chmod +x "$contents/MacOS/$exe"
        foreach ($file in $files) {
            $null = [IO.Directory]::CreateDirectory((Split-Path "$resources/$file"))
            [IO.File]::Copy("$native/$file", "$resources/$file")
        }
        Write-MoiMacIcon $icon $resources $scratch
        [IO.File]::WriteAllText("$contents/Info.plist", @"
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleExecutable</key><string>$exe</string>
<key>CFBundleDisplayName</key><string>$name</string>
<key>CFBundleName</key><string>$name</string>
<key>CFBundleIdentifier</key><string>$($config.id)</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>$version</string>
<key>CFBundleVersion</key><string>$code</string>
<key>CFBundleIconFile</key><string>AppIcon</string>
<key>NSHighResolutionCapable</key><true/>
<key>NSPrincipalClass</key><string>NSApplication</string>
$usage
</dict></plist>
"@)
        Invoke-MoiTool plutil -lint "$contents/Info.plist"
        Invoke-MoiTool codesign --force --sign - --timestamp=none $bundle
        Invoke-MoiTool codesign --verify --deep --strict $bundle
        Invoke-MoiTool ditto -c -k --norsrc --keepParent $bundle "$scratch/app.zip"
        [IO.File]::Move("$scratch/app.zip", $archive, $true)
    }
    "Built $archive"
}

function Build-MoiMacOS {
    $native = "$work/native"
    $modules = @(Get-Content "$work/modules.txt")
    foreach ($module in 'network','playback') {
        if ($modules -contains $module) { throw "moi/$module is unavailable on macOS." }
    }
    Invoke-MoiTool pwsh -NoProfile -File "$root/tools/macos-sdl.ps1"
    Write-MoiDesktopTitle $config "$work/resources"
    $arch = if ($profileInfo.system -eq 'macos-arm64') { 'arm64' } else { 'x86_64' }
    $pluginDir = if (Test-Path -LiteralPath "$work/plugins/packages.txt") { "$work/plugins" } else { '' }
    $options = @("-DCHEZ_ROOT=$chez", "-DMOI_CHEZ_MACHINE=$hostMachine", "-DCMAKE_OSX_ARCHITECTURES=$arch",
        "-DSDL3_DIR=$sdk/$($profileInfo.system)/SDL3-3.4.22/lib/cmake/SDL3", "-DMOI_PLUGIN_DIR=$pluginDir",
        "-DMOI_RENDERER=$Renderer", "-DMOI_DEVELOPMENT=$development", "-DMOI_PRODUCTION=$Release")
    foreach ($module in 'camera','gamepad','images','database') {
        $enabled = $modules -contains $module -or ($development -and $module -in 'camera','gamepad')
        $options += "-DMOI_$($module.ToUpperInvariant())=$enabled"
    }
    Invoke-MoiTool cmake -S "$root/native" -B $native -G Ninja '-DCMAKE_BUILD_TYPE=Release' @options
    Invoke-MoiTool cmake --build $native
    $files = 'app.boot','petite.boot','NOTICES.txt'
    foreach ($file in $files) { [IO.File]::Copy("$assets/$file", "$native/$file", $true) }
    $files += @(Copy-MoiContent 'native')
    if ($development) { return }
    if ($Release) { Export-MoiMacBundle $native $files ($modules -contains 'camera'); return }
    "Built $native/moi"
    if ($Action -eq 'run') { Invoke-MoiTool "$native/moi" }
}
