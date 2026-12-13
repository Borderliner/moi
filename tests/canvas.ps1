#Requires -Version 7.0
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot
$work = Join-Path $root 'build/checks/canvas'
$null = [IO.Directory]::CreateDirectory($work)
[IO.File]::WriteAllText("$work/moi.json", '{"name":"Canvas","id":"org.moi.canvas"}')
$null = [IO.Directory]::CreateDirectory("$work/assets/art")
Copy-Item -LiteralPath "$root/assets/moi.png" -Destination "$work/assets/art/robot.png"
Copy-Item -LiteralPath "$root/tests/viewport.ss" -Destination "$work/main.ss"
Copy-Item -LiteralPath "$env:WINDIR/Fonts/arial.ttf" -Destination "$work/assets/test.ttf"
& "$root/moi.ps1" build $work -Target windows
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
        if ($frame.GetPixel(88,234).G -lt 200) { throw 'PNG' }
        foreach ($y in 302,360,410) {
            $count = 0
            for ($i = 16; $i -lt 240; ++$i) {
                for ($j = $y; $j -lt $y + 46; ++$j) {
                    if ($frame.GetPixel($i,$j).G -gt 110) { ++$count }
                }
            }
            if ($count -lt 100) { throw "Missing shaped text at $y" }
        }
        $ink = 0
        for ($x = 20; $x -lt 180; ++$x) {
            for ($y = 495; $y -lt 535; ++$y) {
                $pixel = $frame.GetPixel($x, $y)
                if ($pixel -ne $frame.GetPixel($x, ($y + 50))) { throw 'Text shifted after translation' }
                if ($pixel -ne $background) { ++$ink }
            }
        }
        if ($ink -lt 100) { throw 'Missing text alignment sample' }
    } finally { $frame.Dispose() }
    'PASS canvas pixels'
} finally { Pop-Location }
