# Exercise the real piped installer, substituting only its GitHub downloads.
$ErrorActionPreference = 'Stop'
if (!$env:MOI_TEST_HOME -or $HOME -ne $env:MOI_TEST_HOME -or $env:MOI_NO_PATH -ne '1') {
    throw 'Run this fixture through moi test --suite install.'
}
function Invoke-RestMethod($Uri) {
    if ($Uri -ne 'https://api.github.com/repos/moi-meta/moi/releases/latest') { throw "Unexpected URL $Uri" }
    @{tag_name='v4.3.2'}
}
function Invoke-WebRequest([switch]$UseBasicParsing, $Uri, $OutFile) {
    $file = Split-Path $Uri -Leaf
    if ($file -notin 'SHA256SUMS.txt','moi-source.zip','moi-sdk-windows-x64.zip' -or
        $Uri -ne "https://github.com/moi-meta/moi/releases/download/v4.3.2/$file") { throw "Unexpected URL $Uri" }
    Copy-Item -LiteralPath "$env:MOI_TEST_HOME/release/$file" -Destination $OutFile
}
Invoke-Expression (Get-Content -Raw -LiteralPath "$PSScriptRoot/../install.ps1")
