#Requires -Version 7.4
param([ValidateSet('windows','arm64-v8a','x86_64')][string]$Target='windows',[switch]$Build)
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot
$work = "$root/build/checks/registry $([guid]::NewGuid().ToString('N'))"
$project = "$work/Reader"
$location = "$work/registry-v1.json"
$env:MOI_REGISTRY = $null
function Invoke-RegistryCli {
    & "$root/moi.ps1" @args
    if ($LASTEXITCODE) { throw "Failed $args" }
}
function Assert-RegistryFailure($pattern) {
    $old = [IO.File]::ReadAllText("$project/moi.json")
    $msg = & "$root/moi.ps1" @args 2>&1
    if (!$LASTEXITCODE -or ($msg -join ' ') -notmatch $pattern -or
        $old -cne [IO.File]::ReadAllText("$project/moi.json")) { throw "Expected $pattern with rollback, got $msg" }
}
function Read-State { (Get-Content "$project/moi.json" -Raw | ConvertFrom-Json -AsHashtable).dependencies }
function Write-Index($items) {
    @{schema=1;packages=$items} | ConvertTo-Json -Depth 10 | Set-Content -LiteralPath $location
}
function New-RegistryFixture($name,$version,$requires) {
    $dir = "$work/$name-$version"
    $null = [IO.Directory]::CreateDirectory("$dir/src")
    "Fixture $name" | Set-Content "$dir/README.md"
    'Test license' | Set-Content "$dir/LICENSE"
    $spec = @{name=$name;version=$version;requires=$requires}
    $spec | ConvertTo-Json | Set-Content "$dir/moi-package.json"
    $body = if ($name -eq 'story') {
        '(library (story) (export caption) (import (chezscheme) (words)) (define caption (string-append "Story " edition)))'
    } else {
        '(library (' + $name + ') (export edition) (import (chezscheme)) (define edition "' + $version + '"))'
    }
    $body | Set-Content "$dir/src/$name.sls"
    Invoke-RegistryCli publish $dir --output $work | Out-Host
    $source = "$name-$version.zip"
    return @{
        name=$name;version=$version;summary="Read a $name";requires=$requires
        source=$source;sha256=(Get-FileHash "$work/$source").Hash.ToLowerInvariant()
        repository="https://example.org/$name";documentation="https://example.org/docs/$name";license='Test'
        sdk=@{min='0.24.0';before='1.0.0'};targets=@('android-x86_64','android-arm64-v8a','windows-x64')
    }
}
function Build-Offline($entryFile = "main.ss") {
    $env:MOI_REGISTRY = "$work/deleted.json"
    try {
        $command = if ($Build) { 'build' } else { 'check' }
        Invoke-RegistryCli $command "$project/$entryFile" --target $Target
    } finally { $env:MOI_REGISTRY = $null }
}

Invoke-RegistryCli new $project
foreach ($entry in (Get-Content "$root/packages/registry-v1.json" -Raw | ConvertFrom-Json).packages) {
    Invoke-RegistryCli add "$($entry.name)@$($entry.version)" --project $project --target $Target
    Invoke-RegistryCli remove $entry.name --project $project
    if (Read-State) { throw 'SDK catalog installation left orphan pins' }
}
$hits = Invoke-RegistryCli search color --target $Target --json | ConvertFrom-Json
if (($hits | ForEach-Object { "$($_.name)@$($_.version)" }) -join ',' -cne
    'spectrum@1.0.1,spectrum@1.0.0,swatches@2.0.0,swatches@1.0.0') { throw 'Incorrect SDK discovery' }
$detail = Invoke-RegistryCli info swatches@1.0.0 --json | ConvertFrom-Json
if ($detail.requires.spectrum -ne '1.0.0') { throw 'Missing SDK requirement' }
Invoke-RegistryCli add swatches@1.0.0 --project $project --target $Target
$starter = [IO.File]::ReadAllBytes("$project/main.moi")
try {
    Copy-Item -LiteralPath "$root/examples/palette/main.moi" -Destination "$project/main.moi" -Force
    Build-Offline 'main.moi'
    if ((Read-State).spectrum.source -cne 'sdk:spectrum') { throw 'Build changed a legacy pin' }
    Invoke-RegistryCli update swatches --project $project --target $Target
    $pins = Read-State
    if (!$pins.spectrum.indirect -or $pins.spectrum.version -cne '1.0.1' -or
        $pins.swatches.version -cne '2.0.0' -or $pins.swatches.source -notlike 'https://github.com/moi-meta/swatches/*') {
        throw 'Swatches and its native dependency must upgrade together'
    }
    Build-Offline 'main.moi'
} finally {
    [IO.File]::WriteAllBytes("$project/main.moi", $starter)
}
Invoke-RegistryCli add spectrum --project $project
Invoke-RegistryCli remove swatches --project $project
if (!(Read-State).spectrum -or (Read-State).spectrum.indirect) { throw 'Lost direct dependency' }
Invoke-RegistryCli remove spectrum --project $project

# SDK pins that predate the registry carry only source, version and digest.
$bundled = (Get-Content "$root/packages/registry-v1.json" -Raw | ConvertFrom-Json -AsHashtable).packages |
    Where-Object { $_.source -ceq 'sdk:spectrum' -and $_.version -ceq '1.0.0' }
$upgrade = New-RegistryFixture spectrum 1.1.0 @{}
$original = Get-Content "$project/moi.json" -Raw | ConvertFrom-Json -AsHashtable
$original.dependencies = @{spectrum=@{source='sdk:spectrum';version='1.0.0';sha256=$bundled.sha256}}
$original | ConvertTo-Json -Depth 10 | Set-Content "$project/moi.json"
$bundled.sha256 = 'a' * 64
Write-Index @($bundled,$upgrade)
Assert-RegistryFailure 'Immutable release' update --project $project --registry $location
$bundled.sha256 = $original.dependencies.spectrum.sha256
Write-Index @($bundled,$upgrade)
Invoke-RegistryCli update --project $project --registry $location
if ((Read-State).spectrum.version -cne '1.1.0') { throw 'Legacy SDK pin was skipped' }
Invoke-RegistryCli remove spectrum --project $project

$entries = @(
    New-RegistryFixture words 1.0.0 @{}
    New-RegistryFixture words 1.1.0 @{}
    New-RegistryFixture story 1.0.0 @{words='1.0.0'}
    New-RegistryFixture story 1.1.0 @{words='1.1.0'}
    New-RegistryFixture story 2.0.0-rc.1 @{words='1.1.0'}
    New-RegistryFixture alpha 1.0.0 @{beta='1.0.0'}
    New-RegistryFixture beta 1.0.0 @{alpha='1.0.0'}
)
Write-Index $entries
$env:MOI_REGISTRY = $location
$found = Invoke-RegistryCli info story --json | ConvertFrom-Json
if ($found.version -ne '1.1.0') { throw 'Defaulted to a prerelease or stale package' }
$env:MOI_REGISTRY = $null
$flags = @('--registry',$location,'--project',$project,'--target',$Target)
Assert-RegistryFailure 'cycle' add alpha @flags
Invoke-RegistryCli add story@1.0.0 --dev @flags
$state = Read-State
if (!$state.story.dev -or !$state.story.testOnly -or !$state.words.testOnly) { throw 'Test closure missing' }
Invoke-RegistryCli add words@1.0.0 @flags
if ((Read-State).words.testOnly) { throw 'Direct dependency incorrectly excluded' }
Invoke-RegistryCli update story@1.0.0 @flags
if (!(Read-State).story.dev) { throw 'Update lost test scope' }
Invoke-RegistryCli remove story --project $project
Invoke-RegistryCli remove words --project $project
Invoke-RegistryCli add words@1.0.0 --dev @flags
Invoke-RegistryCli add story@1.0.0 @flags
if ((Read-State).words.testOnly) { throw 'A production root needs this test dependency' }
Invoke-RegistryCli remove story --project $project
if (!(Read-State).words.testOnly) { throw 'Removing a shared root must restore test scope' }
$archive = "$work/words-1.0.0.zip"
[IO.File]::Move($archive,"$archive.saved")
try {
    Build-Offline 'main.moi'
    $result = & "$root/moi.ps1" test $project 2>&1
    if (!$LASTEXITCODE -or ($result -join ' ') -notmatch 'words-1.0.0.zip') { throw 'Test must still require the archive' }
} finally { [IO.File]::Move("$archive.saved",$archive) }
Invoke-RegistryCli remove words --project $project
Invoke-RegistryCli add story@1.0.0 @flags
$state = Read-State
if ($state.words.source -ne '../words-1.0.0.zip' -or !$state.words.indirect) { throw 'Wrong relative pin' }
Assert-RegistryFailure 'requires words' remove words --project $project
[IO.File]::WriteAllText("$project/main.ss",'(import (chezscheme) (story) (prefix (moi container) container/))
(container/run 0 (lambda (m event) m) (lambda (m) (container/label (quote page) caption)))')
Build-Offline
$hash = $entries[2].sha256
$entries[2].sha256 = 'f' * 64
Write-Index $entries
Assert-RegistryFailure 'Immutable release' update story@1.0.0 @flags
$entries[2].sha256 = $hash
$entries[3].requires.words = '1.0.0'
Write-Index $entries
Assert-RegistryFailure 'Registry dependencies differ' update story @flags
Assert-RegistryFailure 'Registry dependencies differ' update @flags
$entries[3].requires.words = '1.1.0'
Write-Index $entries
Invoke-RegistryCli update @flags
$state = Read-State
if ($state.words.version -ne '1.1.0' -or $state.story.version -ne '1.1.0') { throw 'Incomplete upgrade' }
Build-Offline
Invoke-RegistryCli remove story --project $project
if (Read-State) { throw 'Orphaned dependencies' }
Invoke-RegistryCli add words@1.0.0 --dev @flags
Invoke-RegistryCli add story@1.0.0 @flags
Invoke-RegistryCli update @flags
$all = Read-State
if ($all.story.version -ne '1.1.0' -or $all.words.version -ne '1.1.0' -or !$all.words.dev -or $all.words.testOnly) {
    throw 'Batch update lost the shared test pin'
}
Invoke-RegistryCli remove story --project $project
Invoke-RegistryCli remove words --project $project
Invoke-RegistryCli add words@1.0.0 @flags
Assert-RegistryFailure 'requires words' add story @flags
Invoke-RegistryCli remove words --project $project
Write-Index ($entries + $entries[0])
Assert-RegistryFailure 'Duplicate registry release' add story @flags
$entries[1].source = '../unsafe.zip'
Write-Index $entries
Assert-RegistryFailure 'adjacent package ZIPs' add story @flags
$entries[1].source = 'words-1.1.0.zip'
$entries[1].sdk.min = '0.99.0'
Write-Index $entries
Assert-RegistryFailure 'No compatible release' add story @flags
$entries[1].sdk.min = '0.24.0'
$entries[1].targets = if ($Target -eq 'windows') { ,@('android-arm64-v8a') } else { ,@('windows-x64') }
Write-Index $entries
Assert-RegistryFailure 'No compatible release' add story @flags
Build-Offline 'main.moi'
"PASS discovery, installation, offline builds, upgrades, conflict rollback and removal on $Target"
