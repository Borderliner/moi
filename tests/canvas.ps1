#Requires -Version 7.0
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot
$work = Join-Path $root 'build/checks/canvas'
$null = [IO.Directory]::CreateDirectory($work)
& "$root/moi.ps1" build "$root/tests/viewport.ss" -Target windows
if ($LASTEXITCODE) { throw 'Canvas build failed' }
Add-Type -AssemblyName System.Drawing
Push-Location $work
try {
    $env:SDL_VIDEODRIVER = 'dummy'
    $env:SDL_RENDER_DRIVER = 'software'
    & "$root/build/windows/native/moi.exe" --smoke
    if ($LASTEXITCODE) { throw 'Canvas smoke failed' }
    $frame = [Drawing.Bitmap]::new("$work/frame-2.png")
    try {
        $background = $frame.GetPixel(0,0)
        if ($frame.GetPixel(10,10) -ne $background -or $frame.GetPixel(22,35).R -lt 200 -or
            $frame.GetPixel(190,35).B -lt 200) { throw 'Rounded gradient' }
        if ($frame.GetPixel(20,100) -ne $background -or $frame.GetPixel(80,100) -ne $background -or
            [math]::Abs($frame.GetPixel(65,145).R - 136) -gt 3) { throw 'Clip, transform or opacity' }
        if ($frame.GetPixel(170,140) -ne $background -or $frame.GetPixel(170,100).G -lt 253) {
            throw 'Concave path or state restoration'
        }
    } finally { $frame.Dispose() }
    'PASS canvas pixels'
} finally { Pop-Location }
