# Run in a disposable SDK. Use the actual installer, substituting only the
# two GitHub release downloads so the test also works before publishing.
$ErrorActionPreference = 'Stop'
$env:MOI_VERSION = $null
if (!$env:MOI_SDK -or (Test-Path -LiteralPath "$env:MOI_SDK/moi")) {
    throw 'Set MOI_SDK to a test directory without an existing moi installation.'
}
if (!$env:MOI_TEST_HOME -or $HOME -ne $env:MOI_TEST_HOME) {
    # Keep launchers and profiles out of the developer's account.
    $env:MOI_TEST_HOME = Join-Path $env:MOI_SDK 'installer home'
    $null = [IO.Directory]::CreateDirectory($env:MOI_TEST_HOME)
    $env:HOME = $env:USERPROFILE = $env:MOI_TEST_HOME
    $env:XDG_CONFIG_HOME = "$env:HOME/.config"
    $env:ZDOTDIR = $env:HOME
    & pwsh -NoProfile -File $PSCommandPath
    exit $LASTEXITCODE
}
if ($IsWindows) { $env:MOI_NO_PATH = '1' }
$repo = Split-Path $PSScriptRoot
$hadAndroid = [IO.Directory]::Exists("$env:MOI_SDK/android/ndk")
$installer = Get-Content -Raw -LiteralPath "$repo/install.ps1"
$version = '4.3.2'
function Invoke-RestMethod($Uri) {
    if ($Uri -ne 'https://api.github.com/repos/Borderliner/moi/releases/latest') { throw "Unexpected URL $Uri" }
    @{tag_name="v$script:version"}
}
$fixture = Join-Path $env:MOI_SDK 'test release'
$null = [IO.Directory]::CreateDirectory($fixture)
git -C $repo archive --format=zip "--prefix=moi-$version/" "--output=$fixture/moi-source.zip" HEAD
if ($LASTEXITCODE) { throw 'git archive failed.' }
function Invoke-WebRequest([switch]$UseBasicParsing, $Uri, $OutFile) {
    $file = Split-Path $Uri -Leaf
    if ($file -notin 'SHA256SUMS.txt','moi-source.zip','moi-sdk-windows-x64.zip' -or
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
if ($env:MOI_TEST_PREBUILT) {
    $asset = 'moi-sdk-windows-x64.zip'
    Copy-Item -LiteralPath $env:MOI_TEST_PREBUILT -Destination "$fixture/$asset"
    $manifest = [IO.File]::ReadAllText("$fixture/SHA256SUMS.txt")
    ('0' * 64 + "  $asset") | Add-Content "$fixture/SHA256SUMS.txt" -Encoding ASCII
    try { Invoke-Expression $installer; throw 'Accepted a corrupt SDK' }
    catch { if ($_.Exception.Message -notlike "*Checksum mismatch for $asset*") { throw } }
    if (Test-Path "$env:MOI_SDK/csv10.4.1") { throw 'Installed a corrupt SDK' }
    ($manifest + (Get-FileHash "$fixture/$asset").Hash + "  $asset") |
        Set-Content "$fixture/SHA256SUMS.txt" -Encoding ASCII
    $env:MOI_VERSION = $version
}
$watch = [Diagnostics.Stopwatch]::StartNew()
Invoke-Expression $installer
"Host installation $($watch.ElapsedMilliseconds) ms"
$bytes = (Get-ChildItem "$env:MOI_SDK/csv10.4.1","$env:MOI_SDK/moi" -Recurse -File | Measure-Object Length -Sum).Sum
"Host and framework $bytes bytes"
if ($env:MOI_TEST_PREBUILT) {
    if (!(Test-Path "$env:MOI_SDK/moi/$version/build/cache/release-windows/libs")) { throw 'Missing framework cache' }
    if (Test-Path "$env:MOI_SDK/moi-cache/csv10.4.1.tar.gz") { throw 'Downloaded Chez despite a prebuild' }
}
Invoke-Expression $installer
if (!$hadAndroid -and [IO.Directory]::Exists("$env:MOI_SDK/android/ndk")) { throw 'Unexpected Android download' }
'PASS repeat install'
$command = Join-Path $HOME '.moi/bin/moi'
if ($env:OS -eq 'Windows_NT') { $command += '.cmd' }
if (!(Test-Path -LiteralPath $command)) { throw 'Launcher missing.' }
if (!$IsWindows) {
    if ((Get-Command moi).Source -ne $command) { throw 'Current PATH missing moi.' }
    foreach ($profilePath in '.bashrc','.profile','.zshrc','.config/fish/conf.d/moi.fish','.config/powershell/profile.ps1') {
        if (@(Select-String -LiteralPath "$HOME/$profilePath" -SimpleMatch '# moi SDK launcher').Count -ne 1) {
            throw "Expected one startup entry in $profilePath"
        }
    }
}
Push-Location -LiteralPath $fixture
try {
    $env:MOI_SDK = $null
    & $command new Counter -Name 'Tap Counter'
    if ($LASTEXITCODE) { throw 'Project generation failed.' }
    & $command test Counter
    if ($LASTEXITCODE) { throw 'Project tests failed.' }
    if ($env:MOI_TEST_PREBUILT) {
        $env:MOI_BUILD_TRACE = '1'
        foreach ($target in 'windows','arm64-v8a','x86_64') {
            $lines = & $command prepare --release --target $target
            if ($LASTEXITCODE -or !($lines -match 'reused [1-9]\d+, compile 0')) { throw "Cold $target framework: $lines" }
        }
        & $command build Counter --release --target windows
        if ($LASTEXITCODE) { throw 'First Windows release build failed.' }
        if (Test-Path "$env:MOI_TEST_HOME/../android/ndk") { throw 'Desktop build downloaded the NDK.' }
    }
    foreach ($target in 'arm64-v8a','x86_64') {
        & $command check Counter -Target $target
        if ($LASTEXITCODE) { throw "Compiler check failed for $target." }
    }
    'PASS installed launcher with external project and both Android ABIs'
} finally { Pop-Location }
