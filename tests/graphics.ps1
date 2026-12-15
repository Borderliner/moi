#Requires -Version 7.4
param([ValidateSet('windows','arm64-v8a','x86_64')][string]$Target='windows',
      [ValidateSet('default','gpu','software')][string]$Renderer='default', [string]$Serial)
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot
$token = [guid]::NewGuid().ToString('N')
$id = "org.moi.graphics.t$token"
$work = Join-Path $root "build/checks/graphics-$token"
$assets = Join-Path $work 'assets'
$null = [IO.Directory]::CreateDirectory($assets)
@{ name='Graphics'; id=$id } | ConvertTo-Json | Set-Content "$work/moi.json"
Copy-Item -LiteralPath "$root/tests/shaders" -Destination "$work/shaders" -Recurse
Copy-Item -LiteralPath "$root/tests/graphics.ss" -Destination "$work/main.ss"
'<svg xmlns="http://www.w3.org/2000/svg" width="100" height="50" viewBox="0 0 100 50"><path d="M0 0H100V50H0z" fill="#ff3300"/></svg>' | Set-Content "$assets/mark.svg"
# Two 1x1 frames with a red/green palette and 100/200 ms delays.
[IO.File]::WriteAllBytes("$assets/pulse.gif", [Convert]::FromHexString(
    '47494638396101000100800000ff000000ff0021f904000a0000002c000000000100010000020244010021f90400140000002c00000000010001000002024c01003b'))
[IO.File]::WriteAllBytes("$assets/bad.gif", [Convert]::FromHexString('474946383961ffffffff'))
Add-Type -AssemblyName System.Drawing
foreach ($name in 'tiles','mask') {
    $bmp = [Drawing.Bitmap]::new(16, 8)
    try {
        foreach ($y in 0..7) {
            foreach ($x in 0..15) {
                $color = if ($name -eq 'tiles') {
                    if ($x -lt 8) { [Drawing.Color]::Red } else { [Drawing.Color]::Lime }
                } elseif ($x -lt 8) { [Drawing.Color]::Black } else { [Drawing.Color]::Transparent }
                $bmp.SetPixel($x, $y, $color)
            }
        }
        $bmp.Save("$assets/$name.png", [Drawing.Imaging.ImageFormat]::Png)
    } finally { $bmp.Dispose() }
}
& "$root/moi.ps1" build $work -Target $Target -Renderer $Renderer
if ($LASTEXITCODE) { throw 'Graphics build failed' }
$file = if ($Target -eq 'windows') { "$root/build/moi-windows-x64.zip" } else { "$root/build/moi-$Target.apk" }
$archive = [IO.Compression.ZipFile]::OpenRead($file)
try {
    $shaders = @($archive.Entries | Where-Object FullName -Match 'shaders/swap\.' | ForEach-Object Name | Sort-Object)
    $expected = if ($Target -eq 'windows') { 'swap.dxil swap.spv' } else { 'swap.spv' }
    if (($shaders -join ' ') -ne $expected) { throw "Unexpected shader files in package ($shaders)" }
} finally { $archive.Dispose() }
function Test-GraphicsFrame($path) {
    $bmp = [Drawing.Bitmap]::new($path)
    try {
        $s = $bmp.Width / 360.0
        function Assert-Color([int]$x, [int]$y, [int]$r, [int]$g, [int]$b) {
            $c = $bmp.GetPixel([int]($x*$s), [int]($y*$s))
            if ([Math]::Abs($c.R-$r) -gt 3 -or [Math]::Abs($c.G-$g) -gt 3 -or [Math]::Abs($c.B-$b) -gt 3) {
                throw "Unexpected color at $x,$y in $path ($c)"
            }
        }
        Assert-Color 282 614 72 216 130
        Assert-Color 328 125 128 0 127
        if ($log -match 'moi: renderer gpu') {
            Assert-Color 35 250 51 51 51
            $left = $bmp.GetPixel([int](58*$s), [int](250*$s)).R
            $right = $bmp.GetPixel([int](62*$s), [int](250*$s)).R
            if ($left -le 58 -or $right -ge 251 -or $left -ge $right) { throw "Blur boundary ($left $right) $path" }
            Assert-Color 329 340 255 255 255
            Assert-Color 185 405 255 0 0
            Assert-Color 285 405 0 255 0
            Assert-Color 232 405 0 0 0
            foreach ($i in 0..17) { Assert-Color (11 + $i*19) 20 255 255 255 }
            Assert-Color 40 70 0 0 255
            Assert-Color 140 70 0 0 128
        } else {
            Assert-Color 35 250 255 255 255
            Assert-Color 40 70 255 0 0
            Assert-Color 140 70 255 0 0
        }
        $near = $bmp.GetPixel([int](315*$s), [int](340*$s)).R
        $far = $bmp.GetPixel([int](309*$s), [int](340*$s)).R
        if ($near -le $far -or $near -gt 160 -or $far -gt 32) { throw "Shadow falloff ($near $far) $path" }
        Assert-Color 20 215 0 0 0
        Assert-Color 240 70 255 0 0
        Assert-Color 70 340 0 255 0
        Assert-Color 190 340 0 255 0
        Assert-Color 240 340 0 255 0
        Assert-Color 40 400 17 27 37
        Assert-Color 100 400 255 255 255
        Assert-Color 40 450 255 0 0
        Assert-Color 80 450 17 27 37
        Assert-Color 140 450 17 27 37
        Assert-Color 250 450 0 208 0
        Assert-Color 40 490 17 27 37
        Assert-Color 40 510 255 0 0
        Assert-Color 140 495 0 255 0
        Assert-Color 180 545 255 0 0
        Assert-Color 240 500 33 59 85
        Assert-Color 280 500 16 32 48
        Assert-Color 240 540 255 27 37
        Assert-Color 50 577 17 0 37
        Assert-Color 120 577 64 144 128
        Assert-Color 180 577 255 0 0
        Assert-Color 55 155 255 51 0
        Assert-Color 270 585 128 0 0
        Assert-Color 55 125 17 27 37
        foreach ($y in 150,250) {
            Assert-Color 155 $y 255 0 0
            Assert-Color 255 $y 0 255 0
        }
    } finally { $bmp.Dispose() }
}
if ($Target -eq 'windows') {
    $proc = Start-Process -FilePath "$root/build/windows/native/moi.exe" -WindowStyle Hidden -PassThru -WorkingDirectory $work -ArgumentList '--smoke' -RedirectStandardError "$work/render.log"
    if (!$proc.WaitForExit(20000)) { $proc.Kill(); throw "Timeout, see $work/render.log" }
    $log = Get-Content "$work/render.log" -Raw
    if ($proc.ExitCode -or $log -notmatch 'first frame') { throw $log }
    if ($Renderer -ne 'default' -and $log -notmatch "moi: renderer $Renderer") { throw $log }
    foreach ($n in 0..2) { Test-GraphicsFrame "$work/frame-$n.png" }
} else {
    $sdk = if ($env:MOI_SDK) { $env:MOI_SDK } else { "$HOME/.moi/sdk" }
    $adb = "$sdk/android/platform-tools/adb.exe"
    function Invoke-GraphicsAdb {
        & $adb -s $Serial @args
        if ($LASTEXITCODE) { throw "ADB failed $args" }
    }
    if ($Serial -notmatch '^emulator-\d+$' -or
        (Invoke-GraphicsAdb emu avd name | Select-Object -First 1).Trim() -notin 'moi16k','moi30','moiarm') {
        throw 'Use a dedicated moi emulator'
    }
    if (((Invoke-GraphicsAdb install "$root/build/moi-$Target.apk") -join ' ') -notmatch 'Success') { throw 'Install failed' }
    try {
        $null = Invoke-GraphicsAdb shell am start -W -n "$id/org.moi.scheme.MoiActivity"
        $appPid = (Invoke-GraphicsAdb shell pidof $id).Trim()
        $timeout = (Get-Date).AddSeconds(25)
        do {
            Start-Sleep -Milliseconds 400
            $log = (Invoke-GraphicsAdb logcat -d "--pid=$appPid") -join [Environment]::NewLine
        } until ($log -match 'moi: first frame' -or (Get-Date) -ge $timeout)
        Set-Content -LiteralPath "$work/render.log" -Value $log
        if ($log -notmatch 'first frame' -or ($Renderer -ne 'default' -and $log -notmatch "moi: renderer $Renderer")) {
            throw "Renderer mismatch or no first frame for $id"
        }
        Start-Sleep -Milliseconds 550
        & $adb -s $Serial exec-out screencap -p > "$work/frame-0.png"
        if ($LASTEXITCODE) { throw 'Capture failed' }
        Test-GraphicsFrame "$work/frame-0.png"
    } finally { Invoke-GraphicsAdb uninstall $id }
}
"PASS $Target $Renderer glass, shadow, shaders, gradients, SVG, animated GIF, masks, compositing, crop, fit and reflection in $work"
