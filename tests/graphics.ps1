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
Copy-Item -LiteralPath "$root/tests/graphics.ss" -Destination "$work/main.ss"
'<svg xmlns="http://www.w3.org/2000/svg" width="100" height="50" viewBox="0 0 100 50"><path d="M0 0H100V50H0z" fill="#ff3300"/></svg>' | Set-Content "$assets/mark.svg"
# Two 1x1 frames with a red/green palette and 100/200 ms delays.
[IO.File]::WriteAllBytes("$assets/pulse.gif", [Convert]::FromHexString(
    '47494638396101000100800000ff000000ff0021f904000a0000002c000000000100010000020244010021f90400140000002c00000000010001000002024c01003b'))
[IO.File]::WriteAllBytes("$assets/bad.gif", [Convert]::FromHexString('474946383961ffffffff'))
& "$root/moi.ps1" build $work -Target $Target -Renderer $Renderer
if ($LASTEXITCODE) { throw 'Graphics build failed' }
Add-Type -AssemblyName System.Drawing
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
        Assert-Color 70 340 0 255 0
        Assert-Color 190 340 0 255 0
        Assert-Color 240 340 0 255 0
        Assert-Color 40 400 17 27 37
        Assert-Color 100 400 255 255 255
        Assert-Color 55 155 255 51 0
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
        Start-Sleep -Seconds 3
        $appPid = (Invoke-GraphicsAdb shell pidof $id).Trim()
        $log = (Invoke-GraphicsAdb logcat -d "--pid=$appPid") -join [Environment]::NewLine
        if ($log -notmatch 'first frame' -or ($Renderer -ne 'default' -and $log -notmatch "moi: renderer $Renderer")) {
            throw "Renderer mismatch or no first frame for $id"
        }
        & $adb -s $Serial exec-out screencap -p > "$work/frame-0.png"
        if ($LASTEXITCODE) { throw 'Capture failed' }
        Test-GraphicsFrame "$work/frame-0.png"
    } finally { Invoke-GraphicsAdb uninstall $id }
}
"PASS $Target $Renderer linear, radial and sweep gradients, SVG aspect ratio, GIF frame timing, looping and clamping in $work"
