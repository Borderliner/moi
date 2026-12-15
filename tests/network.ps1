#Requires -Version 7.0
param(
    [ValidateSet('windows','linux','arm64-v8a','x86_64')][string]$Target = 'windows',
    [string]$Serial
)
$ErrorActionPreference = 'Stop'
if (!('MoiLoopback' -as [type])) { Add-Type -Path "$PSScriptRoot/services/Loopback.cs" }
$server = [MoiLoopback]::new()
$port = "tcp:$($server.Port)"
$mapped = $false
try {
    if ($Target -notin 'windows','linux') {
        $sdk = if ($env:MOI_SDK) { $env:MOI_SDK } else { "$HOME/.moi/sdk" }
        $adb = "$sdk/android/platform-tools/adb"
        if ($IsWindows) { $adb += '.exe' }
        if ($Serial -notmatch '^emulator-\d+$' -or
            (& $adb -s $Serial shell getprop ro.kernel.qemu) -ne '1') { throw 'Use an emulator' }
        & $adb -s $Serial reverse --no-rebind $port $port
        if ($LASTEXITCODE) { throw 'Could not forward the test port' }
        $mapped = $true
    }
    & "$PSScriptRoot/native-services.ps1" -Suite network -Port $server.Port -Target $Target -Serial $Serial
    if ($server.Handshakes -lt 2) { throw 'Expected both HTTPS and WSS handshakes' }
    "PASS $Target HTTP, binary and JSON echo, redirects, limits, timeout, untrusted TLS and ordered WebSocket messages"
} finally {
    if ($mapped) { & $adb -s $Serial reverse --remove $port }
    $server.Dispose()
}
