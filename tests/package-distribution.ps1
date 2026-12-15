#Requires -Version 7.4
# Inspect the outputs of release builds of examples/sona and examples/palette.
param([ValidateSet('windows','arm64-v8a','x86_64')][string[]]$Targets = @('windows'),
      [switch]$Signed)
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot
$work = "$root/build/checks/distribution-$([guid]::NewGuid().ToString('N'))"
foreach ($target in $Targets) {
    foreach ($name in 'palette','sona') {
        $project = "$root/examples/$name"
        $cfg = Get-Content "$project/moi.json" -Raw | ConvertFrom-Json -AsHashtable
        $dir = "$root/build/release/$($cfg.id)"
        $windows = $target -eq 'windows'
        $exe = $cfg.executable ?? $name
        $suffix = if ($Signed) { '' } else { '-unsigned' }
        $file = if ($windows) { "$dir/$exe-$($cfg.version)-windows-x64.zip" }
                else { "$dir/$($cfg.id)-$($cfg.version)-$target$suffix.apk" }
        $zip = [IO.Compression.ZipFile]::OpenRead($file)
        try {
            $paths = $zip.Entries.FullName
            if ($paths -match '\.(mkv|mp4|webm|mp3|wav|flac|ogg|m4a)$') { throw "Test media in $file" }
            $codecs = @($paths -match '(^|/)lib(mpv(-2)?|av\w+|swresample|swscale)\.(dll|so)$')
            if ($name -eq 'palette' -and $codecs.Count) { throw "Unexpected codecs in $file" }
            if ($name -eq 'sona') {
                $expected = if ($windows) { 'libmpv-2.dll' } else {
                    'mpv','avcodec','avdevice','avfilter','avformat','avutil','swresample','swscale' |
                        ForEach-Object { "lib/$target/lib$_.so" }
                }
                foreach ($path in $expected) {
                    if ($codecs -cnotcontains $path) { throw "Missing $path in $file" }
                }
            }
            $notice = if ($windows) { 'NOTICES.txt' } else { 'assets/NOTICES.txt' }
            $reader = [IO.StreamReader]::new($zip.GetEntry($notice).Open())
            try { $lines = $reader.ReadToEnd() -split '\r?\n' } finally { $reader.Dispose() }
            foreach ($package in 'spectrum','swatches','mpv','moi-icons') {
                if (($lines -ccontains $package) -ne $cfg.dependencies.Contains($package)) {
                    throw "Unexpected notice set for $package in $file"
                }
            }
        } finally { $zip.Dispose() }
        if ($windows) {
            $run = "$work/$name"
            [IO.Compression.ZipFile]::ExtractToDirectory($file,$run)
            $proc = Start-Process -FilePath "$run/$exe.exe" -WindowStyle Hidden -WorkingDirectory $run `
                -Environment @{SDL_VIDEODRIVER='dummy';SDL_RENDER_DRIVER='software'} `
                -ArgumentList '--smoke' -PassThru
            if (!$proc.WaitForExit(30000)) { $proc.Kill(); throw "Timeout launching $file" }
            if ($proc.ExitCode -or !(Test-Path "$run/frame-2.png")) { throw "Smoke failed for $file" }
        }
        "PASS $name release on $target"
    }
}
