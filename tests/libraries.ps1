#Requires -Version 7.4
param([ValidateSet('windows','arm64-v8a','x86_64')][string]$Target='windows')
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot
$token = [guid]::NewGuid().ToString('N')
$id = "org.moi.packages.t$token"
$base = "$root/build/checks/Libraries $token"
$app = "$base/My App"
$null = [IO.Directory]::CreateDirectory("$app/tests")
$null = [IO.Directory]::CreateDirectory("$app/vendor")
function Invoke-LibraryCli {
    & "$root/moi.ps1" @args
    if ($LASTEXITCODE) { throw "Failed $args" }
}
$pins = @{}
$version = "1.0.0-test.$token"
foreach ($name in 'amount','tax') {
    $lib = "$base/$name"
    $null = [IO.Directory]::CreateDirectory("$lib/src")
    $spec = @{name=$name;version=$version}
    if ($name -eq 'amount') {
        '(library (amount) (export price) (import (chezscheme)) (define price 100))' | Set-Content "$lib/src/amount.sls"
    } else {
        $spec.requires = @{amount=$version}
        $null = [IO.Directory]::CreateDirectory("$lib/src/tax")
        '(library (tax total) (export total) (import (chezscheme) (amount)) (define total (+ price 17)))' | Set-Content "$lib/src/tax/total.sls"
    }
    $spec | ConvertTo-Json | Set-Content "$lib/moi-package.json"
    "fixture license for $name" | Set-Content "$lib/LICENSE"
    Invoke-LibraryCli package $lib --format library
    $file = "$name-$version.zip"
    Copy-Item -LiteralPath "$root/build/libraries/$file" -Destination "$app/vendor/$file"
    $pins[$name] = @{version=$version;source="vendor/$file";sha256=(Get-FileHash "$app/vendor/$file").Hash}
}
function Save-Project($deps) {
    @{ name='Libraries'; id=$id; version=$version; versionCode=1; dependencies=$deps } |
        ConvertTo-Json -Depth 4 | Set-Content "$app/moi.json"
}
function Assert-Rejected($deps, $pattern) {
    Save-Project $deps
    $output = & "$root/moi.ps1" deps $app 2>&1
    if (!$LASTEXITCODE -or !(($output -join ' ') -match $pattern)) { throw "Expected $pattern. Saw $output" }
}
Assert-Rejected @{tax=$pins.tax} 'requires amount'
$correct = $pins.amount.sha256
$pins.amount.sha256 = '0'*64
Assert-Rejected $pins 'hash mismatch'
$pins.amount.sha256 = $correct
$pins.amount.version = '1.0.1'
Assert-Rejected $pins 'Wrong package version'
$pins.amount.version = $version
$bad = "$app/bad.zip"
$z = [IO.Compression.ZipFile]::Open($bad,'Create')
try { $null = $z.CreateEntry('src/../../oops.sls') } finally { $z.Dispose() }
Assert-Rejected @{evil=@{version=$version;source='bad.zip';sha256=(Get-FileHash $bad).Hash}} 'namespace'
Save-Project $pins
'(import (chezscheme) (tax total)) (assert (= total 117))' | Set-Content "$app/tests/count.ss"
@'
(import (chezscheme) (tax total) (prefix (moi) m:))
(assert (= total 117))
(m:run 0 (lambda (s e) (+ 1 s)) (lambda (s) (m:clear total)))
'@ | Set-Content "$app/main.ss"
Invoke-LibraryCli deps $app
foreach ($part in 'amount.sls','tax/total.sls') {
    $digest = $pins[($part.Split('/')[0] -replace '\.sls$','')].sha256.ToLowerInvariant()
    $cached = "$root/build/editor-packages/$digest/$part"
    if (!(Test-Path -LiteralPath $cached)) { throw "Missing package source $part" }
}
Invoke-LibraryCli test $app
Invoke-LibraryCli check $app --target $Target
Invoke-LibraryCli build $app --release --target $Target
$notices = Get-Content "$root/build/release-$Target/assets/NOTICES.txt" -Raw
if (!$notices.Contains([IO.File]::ReadAllText("$root/LICENSE"))) {
    throw 'Missing moi framework license'
}
if (!$notices.Contains('fixture license for tax') -or !$notices.Contains('fixture license for amount')) {
    throw 'Missing package notices'
}
"PASS library packaging, dependency pins, traversal rejection, tests and $Target release in $app"
