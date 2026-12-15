#Requires -Version 7.0
param([Parameter(Mandatory)][string]$Directory)
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot
$release = (Resolve-Path -LiteralPath $Directory).Path
Set-Location -LiteralPath $root
. "$root/tools/host.ps1"
$hostMachine = (Get-MoiHostProfile).machine
$sdk = if ($env:MOI_SDK) { $env:MOI_SDK } else { "$HOME/.moi/sdk" }
$chez = "$sdk/csv10.4.1"
$scheme = "$chez/$hostMachine/bin/$hostMachine/scheme"
if ($IsWindows) { $scheme += '.exe' }
$probes = 'MOI_LIVE_DIR','initial.so','moi-live','unable to locate expanded library file','No mounted UI tree.','Pick a control','Picked #~a','expected a string, symbol or integer key','Preview requires a mounted UI tree.','Motion speed updated.','update_us','dispatch!','ui-graph','process_peak_kib','Reactive dependencies (cumulative build time)'
. "$root/tools/clean.ps1"
Invoke-MoiScratch {
    param($work)
    foreach ($target in 'windows','x86_64','arm64-v8a') {
        $dir = Join-Path $work $target
        $null = [IO.Directory]::CreateDirectory("$dir/core")
        if ($target -eq 'windows') {
            if (!$IsWindows) { continue }
            $patch = 'host'
            $boot = "$chez/$hostMachine/boot/$hostMachine"
            $file = 'moi-windows-x64.zip'
            $prefix = ''
        } else {
            $machine = if ($target -eq 'x86_64') { 'ta6le' } else { 'tarm64le' }
            $patch = if ($machine -eq $hostMachine) { 'host' } else { "$chez/xc-$machine/s/xpatch" }
            $boot = "$chez/boot/$machine"
            $file = "moi-$target.apk"
            $prefix = 'assets/'
        }
        # Rebuild a development boot image as a positive control for every marker.
        & $scheme --script tools/live/compile.ss $patch "$dir/core" host $dir "$dir/dev.boot" "$boot/scheme.boot"
        if ($LASTEXITCODE) { throw "Cannot create $target control" }
        # A project can import any public framework library. Only the compiled
        # development cache is on its framework search path during reloads.
        foreach ($lib in Get-ChildItem -LiteralPath "$root/scheme" -Filter '*.sls' -Recurse -File) {
            $path = [IO.Path]::GetRelativePath("$root/scheme", $lib.FullName).Replace('\','/')
            if ($path -match '(^|/)private/') { continue }
            $obj = [IO.Path]::ChangeExtension($path, '.so')
            if (![IO.File]::Exists("$dir/core/$obj")) { throw "Missing $path in the $target development host" }
        }
        $zip = [IO.Compression.ZipFile]::OpenRead("$release/$file")
        try {
            # A different app can pass the negative checks below. Identify the
            # mascot independently of the most recent build in the workspace.
            $icon = $zip.GetEntry("${prefix}content/moi.png")
            if (!$icon) { throw "Missing mascot artwork in $file" }
            $stream = $icon.Open()
            try {
                if ((Get-FileHash -InputStream $stream).Hash -ne (Get-FileHash "$root/assets/moi.png").Hash) {
                    throw "Mismatched mascot artwork in $file"
                }
            } finally { $stream.Dispose() }
            $native = if ($target -eq 'windows') { 'moi.exe' } else { "lib/$target/libmain.so" }
            if ($zip.Entries.FullName -match '(^|/)lib(mpv|avcodec|avformat|avfilter|swscale)') {
                throw "Unexpected optional codec in $file"
            }
            $entry = $zip.GetEntry($native)
            [IO.Compression.ZipFileExtensions]::ExtractToFile($entry,"$dir/runtime")
            $symbols = [Text.Encoding]::ASCII.GetString([IO.File]::ReadAllBytes("$dir/runtime"))
            foreach ($marker in 'moi_camera_count','moi_camera_preview','moi_pad_count','moi_pad_open','moi_camera_test_frame','moi_test_attach','moi_profile','moi_trace','bench_clock','bench_emit','moi_db_open','moi_net_create','moi_player_call') {
                if ($symbols.Contains($marker)) { throw "Unexpected development or optional service in the mascot demo ($marker)" }
            }
            if ($target -ne 'windows') {
                $aapt = "$sdk/android/build-tools/35.0.0/aapt2"
                if ($IsWindows) { $aapt += '.exe' }
                $permissions = & $aapt dump permissions "$release/$file"
                if ($LASTEXITCODE -or $permissions -match 'android.permission.(CAMERA|INTERNET)') {
                    throw "Unexpected camera or network permission in $file"
                }
            }
            $boots = @($zip.Entries | Where-Object FullName -Match '\.boot$')
            if ($boots.Count -ne 2) { throw "Unexpected boot images in $file" }
            foreach ($name in 'app.boot','petite.boot') {
                $entry = $zip.GetEntry("$prefix$name")
                [IO.Compression.ZipFileExtensions]::ExtractToFile($entry,"$dir/$name")
            }
            foreach ($entry in $zip.Entries) {
                if ($entry.FullName -match '(^|/)lib(mpv(-2)?|avcodec|avformat|avutil|swresample|swscale)\.(dll|so)$') {
                    throw "Unexpected optional codec $entry in $file"
                }
                if ($entry.FullName -match '(^|/)(moi-live|update\.so|initial\.so|.*\.(ss|sls|wpo))$') {
                    throw "Unexpected development file $entry in $file"
                }
            }
        } finally { $zip.Dispose() }
        $controls = @('dev')
        $images = @("$dir/dev.boot")
        if ($target -eq 'windows') {
            $controls += 'native-dev'
            $images += "$dir/native-dev.boot", '--native'
        }
        & $scheme --script tests/release-isolation.ss @images "$dir/app.boot" "$dir/petite.boot"
        if ($LASTEXITCODE) { throw "Could not decode $file" }
        foreach ($name in ($controls + @('app','petite'))) {
            $contents = [Text.Encoding]::ASCII.GetString([IO.File]::ReadAllBytes("$dir/$name.boot.raw"))
            foreach ($probe in $probes) {
                if ($contents.Contains($probe) -ne ($name -in $controls)) {
                    throw "Unexpected presence or absence of $probe in $target $name"
                }
            }
        }
        "PASS $file has no reload service, REPL compiler or UI inspector"
    }
}
