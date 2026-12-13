# Exercise the comparison on fixed data regardless of the host's speed.
#Requires -Version 7.0
$ErrorActionPreference = 'Stop'
$root = Join-Path (Split-Path $PSScriptRoot) "build/checks/traces-$([guid]::NewGuid().ToString('N'))"
foreach ($kind in 'baseline','same','slow') {
    $null = [IO.Directory]::CreateDirectory("$root/$kind")
    foreach ($n in 1..3) {
        $us = if ($kind -eq 'slow') { 200 } elseif ($n -eq 1) { 400 } else { 100 }
        @{schema=1; columns=@('frame','draw_us'); samples=@(@(1,10),@(2,$us),@(3,20))} |
            ConvertTo-Json -Depth 4 | Set-Content "$root/$kind/$n.json"
    }
}
$check = "$PSScriptRoot/profile-compare.ps1"
& $check "$root/baseline" "$root/same"
try { & $check "$root/baseline" "$root/slow" }
catch {
    if ($_ -notmatch 'Regression in draw_us') { throw }
    'PASS frame comparison ignores isolated outliers and detects sustained regressions'
    return
}
throw 'Missed synthetic drawing regression'
