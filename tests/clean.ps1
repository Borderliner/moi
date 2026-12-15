# Test the CLI against an isolated SDK root with no tools or external dependencies.
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot
. "$root/tools/clean.ps1"
Invoke-MoiScratch {
    param($testRoot)
    $null = [IO.Directory]::CreateDirectory("$testRoot/tools")
    Copy-Item -LiteralPath "$root/tools/moi.ps1","$root/tools/clean.ps1" -Destination "$testRoot/tools"
    . "$testRoot/tools/clean.ps1"
    function Invoke-TestClean {
        $result = & pwsh -NoProfile -File "$testRoot/tools/moi.ps1" clean @args 2>&1 | Out-String
        if ($LASTEXITCODE) { throw $result }
        $result
    }
    function Assert-CleanRefused {
        $result = & pwsh -NoProfile -File "$testRoot/tools/moi.ps1" clean @args 2>&1 | Out-String
        if (!$LASTEXITCODE) { throw "Expected refusal for clean $args. $result" }
    }
    function Add-Fixture($relative) {
        $null = [IO.Directory]::CreateDirectory("$testRoot/$relative")
        [IO.File]::WriteAllText("$testRoot/$relative/file", 'data')
    }
    function Assert-Fixture($relative, $expected) {
        if ([IO.File]::Exists("$testRoot/$relative/file") -ne $expected) { throw "Unexpected state of $relative" }
    }
    $keep = 'build/release/org.moi.sona','build/distribution','build/workloads/foo','build/speed/run',
        'build/checks','build/scratch/manual','build/cache/other','build/unrelated','dist/v0.40.0','android/app/src'
    $outputs = 'build/windows','build/release-windows','build/dev-windows','build/linux','build/release-arm64-v8a',
        'build/macos','build/dev-macos','build/release-macos',
        'build/x86_64','build/host','android/app/build','android/app/.cxx','android/build',
        'build/scratch/0123456789abcdef0123456789abcdef'
    $caches = 'build/cache/windows','build/cache/release-arm64-v8a','build/cache/release-macos'
    foreach ($item in $keep + $outputs + $caches) { Add-Fixture $item }
    $preview = Invoke-TestClean --dry-run --target windows
    if ($preview -notmatch 'Would remove 3 files .*12 bytes' -or $preview -notmatch 'build/dev-windows') { throw $preview }
    Assert-CleanRefused ../outside
    Assert-CleanRefused --release
    Assert-CleanRefused --target unknown
    $lease = Open-MoiBuildLock
    try { Assert-CleanRefused } finally { $lease.Dispose() }
    $key = "$testRoot/android/app/build/test.jks"
    [IO.File]::WriteAllText($key, 'protected')
    try { Assert-CleanRefused } finally { [IO.File]::Delete($key) }

    $link = "$testRoot/android/app/build/link"
    $kind = if ($IsWindows) { 'Junction' } else { 'SymbolicLink' }
    $null = New-Item -ItemType $kind -Path $link -Target "$testRoot/dist"
    try { Assert-CleanRefused } finally { [IO.Directory]::Delete($link) }
    foreach ($item in $outputs) { Assert-Fixture $item $true }
    $mac = Invoke-TestClean --dry-run --target macos --cache
    if ($mac -notmatch 'Would remove 4 files .*16 bytes' -or $mac -notmatch 'build/cache/release-macos') { throw $mac }
    $null = Invoke-TestClean --target windows
    foreach ($item in $outputs) { Assert-Fixture $item (!$item.EndsWith('windows')) }
    $null = Invoke-TestClean
    foreach ($item in $outputs) { Assert-Fixture $item $false }
    foreach ($item in $caches) { Assert-Fixture $item $true }
    $null = Invoke-TestClean --cache --target arm64-v8a
    Assert-Fixture $caches[0] $true
    Assert-Fixture $caches[1] $false
    $null = Invoke-TestClean --cache
    Assert-Fixture $caches[0] $false
    if ((Invoke-TestClean --cache) -notmatch 'Removed 0 files') { throw 'Cleanup is not idempotent' }
    foreach ($item in $keep) { Assert-Fixture $item $true }
    $programs = "$testRoot/build/cache/windows/programs"
    foreach ($n in 1..19) {
        $dir = [IO.Directory]::CreateDirectory("$programs/$($n.ToString('X64'))")
        [IO.File]::WriteAllText("$dir/hashes", 'digest')
        [IO.File]::WriteAllText("$dir/0", 'program')
        if ($n -eq 1) { [IO.File]::WriteAllText("$dir/notes", 'keep') }
        $dir.LastWriteTimeUtc = [datetime]::UtcNow.AddDays(-20+$n)
    }
    $lease = Open-MoiBuildLock
    try { Limit-MoiProgramCache windows } finally { $lease.Dispose() }
    if (@(Get-ChildItem -LiteralPath $programs).Count -ne 19) { throw 'Eviction during a build' }
    Limit-MoiProgramCache windows
    if (@(Get-ChildItem -LiteralPath $programs).Count -ne 17 -or
        ![IO.File]::Exists("$programs/$((1).ToString('X64'))/notes") -or
        [IO.Directory]::Exists("$programs/$((2).ToString('X64'))") -or
        ![IO.File]::Exists("$programs/$((19).ToString('X64'))/0")) { throw 'Invalid program retention' }
    foreach ($fail in $false,$true) {
        try {
            Invoke-MoiScratch {
                param($work)
                [IO.File]::WriteAllText("$work/large.tmp", 'fixture')
                if ($fail) { throw 'simulated failure' }
            }
        } catch { if (!$fail -or $_.Exception.Message -ne 'simulated failure') { throw } }
        if (@(Get-ChildItem -LiteralPath "$testRoot/build/scratch" -Directory).Count -ne 1) { throw 'Scratch leak' }
    }
}
'PASS cleanup preview, target scope, cache, lock, links, credentials, scratch runs and preserved releases'
