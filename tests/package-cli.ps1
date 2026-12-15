#Requires -Version 7.4
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot
$token = [guid]::NewGuid().ToString('N')
$work = "$root/build/checks/editing $token"
$app = "$work/Reader App"
function Invoke-PackageCli {
    & "$root/moi.ps1" @args
    if ($LASTEXITCODE) { throw "Failed $args" }
}
function Assert-PinError($pattern) {
    $old = [IO.File]::ReadAllText("$app/moi.json")
    $message = & "$root/moi.ps1" @args 2>&1
    if (!$LASTEXITCODE -or ($message -join ' ') -notmatch $pattern -or
        $old -cne [IO.File]::ReadAllText("$app/moi.json")) { throw "Expected $pattern, saw $message" }
}
Invoke-PackageCli new $app
foreach ($item in 'amount','tax','newer') {
    $name = if ($item -eq 'newer') { 'amount' } else { $item }
    $version = if ($item -eq 'newer') { "1.1.0-test.$token" } else { "1.0.0-test.$token" }
    $spec = @{name=$name;version=$version}
    if ($name -eq 'tax') { $spec.requires = @{amount=$version} }
    $null = [IO.Directory]::CreateDirectory("$work/$item/src")
    "(library ($name) (export) (import (chezscheme)))" | Set-Content "$work/$item/src/$name.sls"
    $spec | ConvertTo-Json | Set-Content "$work/$item/moi-package.json"
    Invoke-PackageCli package "$work/$item" --format library
    Copy-Item -LiteralPath "$root/build/libraries/$name-$version.zip" -Destination "$work/$item.zip"
}
Assert-PinError 'requires amount' add "$work/tax.zip" --project $app
Assert-PinError 'hash mismatch' add "$work/amount.zip" --project $app --sha256 ('0'*64)
Invoke-PackageCli add "$work/amount.zip" --project $app
Push-Location -LiteralPath $app
try {
    Invoke-PackageCli add ../tax.zip
    Assert-PinError 'requires amount' remove amount
    Assert-PinError 'requires amount' update ../newer.zip
    Invoke-PackageCli remove tax
    Invoke-PackageCli update ../newer.zip
    $state = Get-Content moi.json -Raw | ConvertFrom-Json
    if ($state.dependencies.amount.version -ne $version -or
        $state.dependencies.amount.sha256 -ne (Get-FileHash ../newer.zip).Hash -or
        $state.dependencies.amount.source -cne '../newer.zip' -or
        $state.androidIcon -cne 'icon.png') { throw 'Incorrect project settings' }
    Invoke-PackageCli remove amount
    Assert-PinError 'hash mismatch' add mpv --sha256 ('0'*64)
    Invoke-PackageCli add mpv@1.0.0
    Invoke-PackageCli deps . --target windows
    $state = Get-Content moi.json -Raw | ConvertFrom-Json
    if ($state.dependencies.mpv.source -ne 'sdk:mpv' -or
        $state.dependencies.mpv.sha256 -ne '19696ff2196913bfc7631577a4f8b66a45c33aa0b4d6a9a294d99fbfae9d69e5') {
        throw 'SDK package pin mismatch'
    }
    Invoke-PackageCli update mpv
    $media = (Get-Content moi.json -Raw | ConvertFrom-Json).dependencies.mpv
    if ($media.source -cne 'https://github.com/moi-meta/mpv/releases/download/v2.1.0/mpv-2.1.0.zip' -or
        $media.version -cne '2.1.0' -or 'linux-x64' -notin $media.constraints.targets) { throw 'Playback provider upgrade failed' }
    Invoke-PackageCli deps . --target linux
    Invoke-PackageCli remove mpv
    if ((Get-Content moi.json -Raw | ConvertFrom-Json).dependencies) { throw 'Pin still present' }
} finally { Pop-Location }
'PASS package edits, upgrades, relative paths and rollback'
