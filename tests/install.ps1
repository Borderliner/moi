# Run in a disposable SDK. Use the actual installer, substituting only the
# two GitHub release downloads so the test also works before publishing.
$ErrorActionPreference = 'Stop'
if (!$env:MOI_SDK -or (Test-Path -LiteralPath "$env:MOI_SDK/moi")) {
    throw 'Set MOI_SDK to a test directory without an existing moi installation.'
}
$env:MOI_NO_PATH = '1'
$repo = Split-Path $PSScriptRoot
$installer = Get-Content -Raw -LiteralPath "$repo/install.ps1"
$version = [regex]::Match($installer, "version = '([0-9.]+)'").Groups[1].Value
$fixture = Join-Path $env:MOI_SDK 'test release'
$null = [IO.Directory]::CreateDirectory($fixture)
git -C $repo archive --format=zip "--prefix=moi-$version/" "--output=$fixture/moi-source.zip" HEAD
if ($LASTEXITCODE) { throw 'git archive failed.' }
function Invoke-WebRequest([switch]$UseBasicParsing, $Uri, $OutFile) {
    $file = Split-Path $Uri -Leaf
    if ($file -notin 'SHA256SUMS.txt','moi-source.zip' -or
        $Uri -ne "https://github.com/Borderliner/moi/releases/download/v$version/$file") { throw "Unexpected URL $Uri" }
    Copy-Item -LiteralPath "$fixture/$file" -Destination $OutFile
}

('0' * 64 + '  moi-source.zip') | Set-Content "$fixture/SHA256SUMS.txt" -Encoding ASCII
try {
    Invoke-Expression $installer
    throw 'Accepted an invalid checksum.'
} catch {
    if ($_.Exception.Message -notlike '*Checksum mismatch for moi-source.zip*') { throw }
}
if (Test-Path "$env:MOI_SDK/moi/$version") { throw 'Installed a corrupt archive.' }
'PASS corrupt archive rejected'
(Get-FileHash "$fixture/moi-source.zip").Hash + '  moi-source.zip' |
    Set-Content "$fixture/SHA256SUMS.txt" -Encoding ASCII
Invoke-Expression $installer
Invoke-Expression $installer
'PASS repeat install'
$command = Join-Path $env:MOI_SDK 'moi/bin/moi'
if ($env:OS -eq 'Windows_NT') { $command += '.cmd' }
Push-Location -LiteralPath $fixture
try {
    $env:MOI_SDK = $null
    & $command new Counter -Name 'Tap Counter'
    if ($LASTEXITCODE) { throw 'Project generation failed.' }
    & $command test Counter
    if ($LASTEXITCODE) { throw 'Project tests failed.' }
    foreach ($target in 'arm64-v8a','x86_64') {
        & $command check Counter -Target $target
        if ($LASTEXITCODE) { throw "Compiler check failed for $target." }
    }
    'PASS installed launcher with external project and both Android ABIs'
} finally { Pop-Location }
