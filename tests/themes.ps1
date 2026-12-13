#Requires -Version 7.0
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot
$work = Join-Path $root 'build/checks/themes'
$null = [IO.Directory]::CreateDirectory("$work/assets")
[IO.File]::WriteAllText("$work/moi.json", '{"name":"Themes","id":"org.moi.themes"}')
Copy-Item -LiteralPath "$root/tests/themes.ss" -Destination "$work/main.ss"
Copy-Item -LiteralPath "$env:WINDIR/Fonts/arial.ttf" -Destination "$work/assets/test.ttf"
& "$root/moi.ps1" build $work -Target windows
if ($LASTEXITCODE) { throw 'Theme build failed' }
Add-Type -AssemblyName System.Drawing
function Assert-MoiPixel($bitmap, $x, $y, $expected) {
    $actual = $bitmap.GetPixel($x,$y).ToArgb() -band 0xffffff
    if ($actual -ne $expected) {
        throw ('Pixel at {0},{1} expected {2:x6} but saw {3:x6}' -f $x,$y,$expected,$actual)
    }
}
$driver = $env:SDL_VIDEODRIVER
$renderer = $env:SDL_RENDER_DRIVER
Push-Location $work
try {
    $env:SDL_VIDEODRIVER = 'dummy'
    $env:SDL_RENDER_DRIVER = 'software'
    & "$root/build/windows/native/moi.exe" --smoke
    if ($LASTEXITCODE) { throw 'Theme smoke failed' }
    $palettes = @(
        @(0x111b25,0x1e2e3c,0x9bf1c9,0x253949),
        @(0xf2f7f5,0xffffff,0x00634e,0xe2eeeb),
        @(0,0x101010,0x87ffe3,0x171717)
    )
    for ($i=0; $i -lt 3; ++$i) {
        $bitmap = [Drawing.Bitmap]::new("$work/frame-$i.png")
        try {
            $colors = $palettes[$i]
            Assert-MoiPixel $bitmap 2 2 $colors[0]
            Assert-MoiPixel $bitmap 70 27 $colors[1]
            Assert-MoiPixel $bitmap 65 300 $colors[2]
            Assert-MoiPixel $bitmap 65 560 $colors[3]
            Assert-MoiPixel $bitmap 26 376 0xe2eeeb
            # Smoke input taps the buttons. Only keyboard input should reveal a focus ring.
            Assert-MoiPixel $bitmap 21 330 $colors[0]
            Assert-MoiPixel $bitmap 21 560 $colors[0]
        } finally { $bitmap.Dispose() }
    }
    'PASS live theme changes, nested styles, pointer focus and software opacity fallback'
} finally {
    $env:SDL_VIDEODRIVER = $driver
    $env:SDL_RENDER_DRIVER = $renderer
    Pop-Location
}
