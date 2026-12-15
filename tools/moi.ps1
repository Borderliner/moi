# Compatibility launcher for Windows checkouts, including older editor clients.
$ErrorActionPreference = 'Stop'
if ($env:OS -ne 'Windows_NT') {
    & "$PSScriptRoot/../moi" @args
    exit $LASTEXITCODE
}
$old = $env:MOI_SDK
try {
    $sdk = if ($old) { $old } else { "$HOME/.moi/sdk" }
    $env:MOI_SDK = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($sdk)
    $bin = "$env:MOI_SDK/csv10.4.1/ta6nt/bin/ta6nt"
    if (!(Test-Path -LiteralPath "$bin/scheme.exe") -or !(Test-Path -LiteralPath "$bin/moi-host-3.dll")) {
        & "$PSScriptRoot/bootstrap.ps1" | ForEach-Object { [Console]::Error.WriteLine($_) }
    }
    & "$bin/scheme.exe" --script "$PSScriptRoot/moi.ss" @args
    exit $LASTEXITCODE
} finally { $env:MOI_SDK = $old }
