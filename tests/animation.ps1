#Requires -Version 7.0
param([string]$Serial, [ValidateSet('x86_64','arm64-v8a')][string]$Abi = 'x86_64')
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot
$work = Join-Path $root 'build/checks'
$null = [IO.Directory]::CreateDirectory($work)
$token = [guid]::NewGuid().ToString('N')
$project = Join-Path $work "Motion-$token"
$id = "org.moi.motiontest.t$token"
$sdk = if ($env:MOI_SDK) { $env:MOI_SDK } else { "$HOME/.moi/sdk" }
$adb = "$sdk/android/platform-tools/adb.exe"
function Invoke-MoiMotionAdb {
    & $adb -s $Serial @args
    if ($LASTEXITCODE) { throw "ADB failed $args" }
}
$installed = $false
$proc = $null
$driver = $env:SDL_VIDEODRIVER
$renderer = $env:SDL_RENDER_DRIVER
try {
    if ($Serial) {
        if ($Serial -notmatch '^emulator-\d+$' -or
            (Invoke-MoiMotionAdb emu avd name | Select-Object -First 1).Trim() -notin 'moiarm','moi30','moi16k') {
            throw 'Use a dedicated moi emulator'
        }
        & "$root/moi.ps1" new $project -Name 'moi motion test' -Id $id
        if ($LASTEXITCODE) { throw 'Project creation failed' }
        Copy-Item -LiteralPath "$root/tests/animation.ss" -Destination "$project/main.ss"
        & "$root/moi.ps1" build "$project/main.ss" -Target $Abi
        if ($LASTEXITCODE) { throw 'Build failed' }
        if (((Invoke-MoiMotionAdb install --abi $Abi "$root/build/moi-$Abi.apk") -join ' ') -notmatch 'Success') {
            throw 'Install failed'
        }
        $installed = $true
        Invoke-MoiMotionAdb shell am start -W -n "$id/org.moi.scheme.MoiActivity"
        $appPid = (Invoke-MoiMotionAdb shell pidof $id).Trim()
    } else {
        & "$root/moi.ps1" build "$root/tests/animation.ss" -Target windows
        if ($LASTEXITCODE) { throw 'Build failed' }
        $env:SDL_VIDEODRIVER = 'dummy'
        $env:SDL_RENDER_DRIVER = 'software'
        $dir = "$root/build/windows/native"
        $proc = Start-Process -FilePath "$dir/moi.exe" -WorkingDirectory $dir -WindowStyle Hidden -PassThru `
            -RedirectStandardError "$work/motion.log" -RedirectStandardOutput "$work/motion.out"
    }
    $limit = (Get-Date).AddSeconds(20)
    do {
        Start-Sleep -Milliseconds 400
        $log = if ($Serial) { Invoke-MoiMotionAdb logcat -d "--pid=$appPid" -v raw }
               else { Get-Content "$work/motion.log","$work/motion.out" }
        if ($log -match 'Unhandled Scheme error') { break }
        if ($log -match 'PASS motion host' -and $log -match 'PASS interrupted slides' -and $log -match 'PASS standard and opt-in') {
            $log -match 'PASS interrupted slides|PASS motion host|PASS standard and opt-in'
            return
        }
    } while ((Get-Date) -lt $limit)
    $log | Select-Object -Last 15
    throw 'Motion host test did not finish'
} finally {
    $env:SDL_VIDEODRIVER = $driver
    $env:SDL_RENDER_DRIVER = $renderer
    if ($proc -and !$proc.HasExited) { $proc.Kill(); $proc.WaitForExit() }
    if ($installed) { Invoke-MoiMotionAdb uninstall $id }
    if (Test-Path -LiteralPath $project) {
        $actual = (Resolve-Path -LiteralPath $project).Path
        if ((Split-Path $actual) -eq $work -and (Split-Path $actual -Leaf) -eq "Motion-$token") {
            Remove-Item -LiteralPath $actual -Recurse -Force
        }
    }
}
