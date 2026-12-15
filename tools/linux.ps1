# Use the host ta6le compiler and kernel. Keep this SDL installation
# independent of both system SDL packages and the Android SDK.
function Initialize-MoiLinuxSDL {
    $prefix = "$sdk/linux-x64/SDL3-3.4.22"
    if (![IO.File]::Exists("$prefix/lib/cmake/SDL3/SDL3Config.cmake")) {
        $build = "$prefix/build"
        Invoke-MoiTool cmake -S $sdl -B $build -G Ninja '-DCMAKE_BUILD_TYPE=Release' `
            "-DCMAKE_INSTALL_PREFIX=$prefix" '-DCMAKE_INSTALL_LIBDIR=lib' `
            '-DSDL_STATIC=ON' '-DSDL_SHARED=OFF' '-DSDL_TEST_LIBRARY=OFF' '-DSDL_TESTS=OFF'
        Invoke-MoiTool cmake --build $build
        Invoke-MoiTool cmake --install $build
    }
}

function Build-MoiLinux {
    $native = "$work/native"
    $modules = @(Get-Content "$work/modules.txt")
    if ($modules -contains 'playback' -and ![IO.File]::Exists("$work/plugins/playback.txt")) {
        throw 'Linux playback requires a playback provider. Add mpv and import it in your app.'
    }
    if ($modules -contains 'network') {
        throw 'Linux network transports are unavailable.'
    }
    Initialize-MoiLinuxSDL
    Write-MoiDesktopTitle $config "$work/resources"
    $pluginDir = if (Test-Path -LiteralPath "$work/plugins/packages.txt") { "$work/plugins" } else { '' }
    $probe = if ($env:MOI_SERVICE_PROBE -eq '1') { 'ON' } else { 'OFF' }
    $options = @("-DCHEZ_ROOT=$chez", "-DSDL3_DIR=$sdk/linux-x64/SDL3-3.4.22/lib/cmake/SDL3",
        "-DMOI_PLUGIN_DIR=$pluginDir", "-DMOI_SERVICE_PROBE=$probe",
        "-DMOI_RENDERER=$Renderer", "-DMOI_DEVELOPMENT=$development", "-DMOI_PRODUCTION=$Release")
    foreach ($module in 'camera','gamepad','images','database','playback') {
        $enabled = $modules -contains $module -or ($development -and $module -in 'camera','gamepad')
        $options += "-DMOI_$($module.ToUpperInvariant())=$enabled"
    }
    Invoke-MoiTool cmake -S "$root/native" -B $native -G Ninja '-DCMAKE_BUILD_TYPE=Release' @options
    Invoke-MoiTool cmake --build $native
    $files = 'app.boot','petite.boot','NOTICES.txt'
    foreach ($file in $files) { [IO.File]::Copy("$assets/$file", "$native/$file", $true) }
    $files += @(Copy-MoiContent 'native')
    if ([IO.Directory]::Exists("$work/plugins/runtime/linux")) {
        $null = [IO.Directory]::CreateDirectory("$native/lib")
        foreach ($lib in Get-ChildItem -LiteralPath "$work/plugins/runtime/linux" -File) {
            [IO.File]::Copy($lib.FullName, "$native/lib/$($lib.Name)", $true)
            $files += "lib/$($lib.Name)"
        }
    }
    if ($development) { return }
    if ($Release) {
        $exe = if ($config.executable) { $config.executable } else { $config.id.Split('.')[-1] }
        Test-MoiExecutable $exe
        if ($exe -eq 'content') { throw 'The executable name content is reserved for assets.' }
        $archive = "$releaseDir/$exe-$appVersion-linux-x64.tar.gz"
        # Include only the executable and public assets. Keep Ninja outputs
        # and development intermediates out of the installation directory.
        $temp = "$work/$([guid]::NewGuid().ToString('N'))"
        $null = [IO.Directory]::CreateDirectory($temp)
        try {
            [IO.File]::Copy("$native/moi", "$temp/$exe")
            Invoke-MoiTool tar -czf "$temp/bundle.tar.gz" -C $temp $exe -C $native -- @files
            [IO.File]::Move("$temp/bundle.tar.gz", $archive, $true)
        } finally {
            if ((Split-Path (Resolve-Path -LiteralPath $temp).Path) -eq $work) {
                Remove-Item -LiteralPath $temp -Recurse -Force
            }
        }
        "Built $archive"
        return
    }
    "Built $native/moi"
    if ($Action -eq 'run') { Invoke-MoiTool "$native/moi" }
}
