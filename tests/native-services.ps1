#Requires -Version 7.0
param(
    [ValidateSet('windows','arm64-v8a','x86_64')][string]$Target = 'windows',
    [string]$Serial,
    [ValidateSet('files','database')][string]$Suite = 'files'
)
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot
$work = Join-Path $root "build/native-tests/$Suite-$Target-$([guid]::NewGuid().ToString('N'))"
$null = [IO.Directory]::CreateDirectory($work)
Copy-Item "$PSScriptRoot/services/probe.sls" $work
Copy-Item "$PSScriptRoot/services/$Suite.ss" "$work/main.ss"
$id = "org.moi.tests.$Suite"
@{id=$id;name="moi $Suite test"} | ConvertTo-Json | Set-Content "$work/moi.json"
& pwsh -NoLogo -NoProfile -File "$root/moi.ps1" build $work -Target $Target *> "$work/build.log"
if ($LASTEXITCODE) {
    Get-Content "$work/build.log" -Tail 16 | Out-Host
    throw "Failed to build $work"
}
if ($Target -eq 'windows') {
    $app = Start-Process -FilePath "$root/build/windows/native/moi.exe" -WindowStyle Hidden -PassThru `
        -WorkingDirectory $work -ArgumentList '--smoke' -RedirectStandardError "$work/report.log"
    if (!$app.WaitForExit(30000)) { $app.Kill(); throw "Probe timed out in $work" }
    $result = Get-Content "$work/report.log" -Raw
    if ($app.ExitCode -or $result -notmatch 'PASS native services') { throw "Probe failed in $work. $result" }
} else {
    $sdk = if ($env:MOI_SDK) { $env:MOI_SDK } else { "$HOME/.moi/sdk" }
    $adb = "$sdk/android/platform-tools/adb"
    if ($IsWindows) { $adb += '.exe' }
    if (!$Serial) { throw 'Pass -Serial for an unlocked test device.' }
    function Invoke-TestDevice {
        & $adb -s $Serial @args
        if ($LASTEXITCODE) { throw "adb failed ($args)" }
    }
    if (Invoke-TestDevice shell pm list packages $id | Where-Object { $_.Trim() -eq "package:$id" }) {
        throw "$id already installed"
    }
    Invoke-TestDevice install "$root/build/moi-$Target.apk"
    try {
        Invoke-TestDevice shell am start -W -n "$id/org.moi.scheme.MoiActivity" | Out-Null
        $watch = [Diagnostics.Stopwatch]::StartNew()
        do {
            Start-Sleep -Milliseconds 250
            $result = Invoke-TestDevice shell -T "run-as $id sh -c 'cat files/result 2>/dev/null || true'"
        } while (!$result -and $watch.Elapsed.TotalSeconds -lt 30)
        if ($result -ne 'PASS native services') { throw "Probe failed in $work. $result" }
    } finally { Invoke-TestDevice uninstall $id }
}
"PASS $Suite on $Target"
