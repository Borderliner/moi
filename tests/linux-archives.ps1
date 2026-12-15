#Requires -Version 7.4
param([Parameter(Mandatory)][string]$Work)
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot/../tools/native-artifacts.ps1"
$sdk = "$Work/archive-test"
$cache = "$sdk/moi-cache"
$null = [IO.Directory]::CreateDirectory($cache)
Set-Content "$cache/header.h" '/* probe */'
$null = New-Item -ItemType SymbolicLink -Path "$cache/alias.h" -Target "$cache/header.h"
tar -czf "$cache/input.tar.gz" -C $cache header.h alias.h
if ($LASTEXITCODE) { throw 'Cannot prepare archive' }
$archive = @{
    url = 'https://example.invalid/input.tar.gz'
    sha256 = (Get-FileHash "$cache/input.tar.gz").Hash
    files = @{'header.h'='include/probe.h'}
}
Expand-MoiArtifact $archive $sdk "$sdk/lib" linux-x64
if ((Get-Content "$sdk/include/probe.h") -cne '/* probe */') { throw 'Incorrect Linux header' }
foreach ($key in 'alias.h','absent.h') {
    $archive.files = @{$key='include/invalid.h'}
    try { Expand-MoiArtifact $archive $sdk "$sdk/lib" linux-x64 }
    catch {
        if ($_.Exception.Message -match 'Invalid or duplicate native member|Missing native archive member') { continue }
        throw
    }
    throw "Accepted $key"
}
'PASS pinned tar.gz members and rejected links'
