# Compare edits in the same project and checkout. Keep logs and raw measurements.
#Requires -Version 7.4
param([ValidateSet('windows','arm64-v8a','x86_64')][string]$Target='arm64-v8a',
      [switch]$WarmFramework)
$ErrorActionPreference = 'Stop'
$PSNativeCommandUseErrorActionPreference = $true
$root = Split-Path $PSScriptRoot
. "$root/tools/host.ps1"
$profileInfo = Get-MoiHostProfile
$machine = $profileInfo.machine
if (!$IsWindows -and $Target -eq 'windows') { throw 'Use an Android target on this host.' }
$sdk = if ($env:MOI_SDK) { $env:MOI_SDK } else { "$HOME/.moi/sdk" }
$env:MOI_BUILD_TRACE = '1'
foreach ($name in 'MOI_KEYSTORE','MOI_KEY_ALIAS','MOI_STORE_PASSWORD','MOI_KEY_PASSWORD','MOI_LIBRARY_ROOT','MOI_NATIVE_NAMES') {
    [Environment]::SetEnvironmentVariable($name, $null, 'Process')
}
$out = "$root/build/speed/$([guid]::NewGuid().ToString('N').Substring(0,8))"
$null = [IO.Directory]::CreateDirectory($out)
. "$root/tools/clean.ps1"
Invoke-MoiScratch {
    param($scratch)
    $repo = "$scratch/source"
    $project = "$scratch/Counter"
    git -C $root archive --format zip -o "$scratch/source.zip" HEAD
    [IO.Compression.ZipFile]::ExtractToDirectory("$scratch/source.zip",$repo)
    $metrics = [ordered]@{host=$profileInfo.system; target=$Target; revision=(git -C $root rev-parse HEAD); prewarmed=$WarmFramework.IsPresent}
    function Measure-MoiCommand($name,[scriptblock]$command) {
        $timer = [Diagnostics.Stopwatch]::StartNew()
        try { & $command *> "$out/$name.log" }
        catch { Get-Content "$out/$name.log" -Tail 10; throw }
        $metrics[$name] = $timer.ElapsedMilliseconds
        "$name $($metrics[$name]) ms"
    }
    function Get-MoiBytes($dir) {
        (Get-ChildItem -LiteralPath $dir -File -Recurse | Measure-Object Length -Sum).Sum
    }
    Push-Location $repo
    try {
        & pwsh -NoProfile -File ./moi.ps1 new $project -Name Counter -Id org.moi.measure
        if ($WarmFramework) {
            Measure-MoiCommand prepare { & pwsh -NoProfile -File ./moi.ps1 prepare --release --target $Target }
        }
        $entry = "$project/main.moi"
        $original = [IO.File]::ReadAllText($entry)
        if (!$original.Contains('Add one')) { throw 'Starter changed. Update the benchmark edit.' }
        $build = { & pwsh -NoProfile -File ./moi.ps1 build $project --release --target $Target }
        Measure-MoiCommand first $build
        $boot = "$repo/build/release-$Target/assets/app.boot"
        $before = (Get-FileHash $boot).Hash
        $base = "$repo/build/release-$Target/assets/petite.boot"
        $petite = (Get-FileHash $base).Hash
        Measure-MoiCommand repeat $build
        if ($Target -ne 'windows' -and !(Select-String -LiteralPath "$out/repeat.log" -SimpleMatch 'Configuration cache entry reused' -Quiet)) {
            throw 'Unchanged Android configuration was not reused'
        }
        if (!(Select-String -LiteralPath "$out/repeat.log" -SimpleMatch 'Scheme libraries skipped' -Quiet)) {
            throw 'Unchanged build staged unused library objects'
        }
        if ((Get-FileHash $boot).Hash -ne $before -or !(Select-String -LiteralPath "$out/repeat.log" -SimpleMatch 'Reused Scheme boot files' -Quiet)) {
            throw 'No-change build did not reuse the original application'
        }
        [IO.File]::WriteAllText($entry,$original.Replace('Add one','Add 1'))
        Measure-MoiCommand edit $build
        if ((Get-FileHash $base).Hash -ne $petite -or !(Select-String -LiteralPath "$out/edit.log" -SimpleMatch 'Reused Petite boot' -Quiet)) {
            throw 'Entry edit did not reuse the target runtime'
        }
        if ((Get-FileHash $boot).Hash -eq $before -or !(Select-String -LiteralPath "$out/edit.log" -SimpleMatch 'compile 0' -Quiet)) {
            throw 'Entry edit failed to relink or rebuilt a library'
        }
        $metrics.cacheBytes = Get-MoiBytes "$repo/build/cache"
        $metrics.packageBytes = Get-MoiBytes "$repo/build/release/org.moi.measure"
        # Same compiler and core as moi dev. No device I/O, polling or drawing.
        $chez = "$sdk/csv10.4.1"
        $scheme = "$chez/$machine/bin/$machine/scheme"
        if ($IsWindows) { $scheme += '.exe' }
        else { $env:SCHEMEHEAPDIRS = "$chez/$machine/boot/$machine" }
        $targetMachine = @{windows='ta6nt';'arm64-v8a'='tarm64le';x86_64='ta6le'}[$Target]
        $patch = if ($targetMachine -eq $machine) { 'host' } else { "$chez/xc-$targetMachine/s/xpatch" }
        $bootDir = if ($Target -eq 'windows') { "$chez/$machine/boot/$machine" } else { "$chez/boot/$targetMachine" }
        $core = "$scratch/core"
        $null = [IO.Directory]::CreateDirectory($core)
        Measure-MoiCommand liveHost {
            & $scheme --script tools/live/compile.ss $patch $core host $scratch "$scratch/dev.boot" "$bootDir/scheme.boot"
        }
        if ($patch -ne 'host') {
            foreach ($o in Get-ChildItem -LiteralPath $core -Recurse -Filter "*.$machine") {
                [IO.File]::Copy($o.FullName,[IO.Path]::ChangeExtension($o.FullName,'so'),$true)
            }
        }
        foreach ($n in 0..3) {
            $dir = "$scratch/reload-$n"
            $null = [IO.Directory]::CreateDirectory($dir)
            [IO.File]::WriteAllText($entry,$original.Replace('Add one',"Add $n"))
            Measure-MoiCommand "reload$n" {
                & $scheme --script tools/live/compile.ss $patch $core $entry $dir "$dir/project.so"
            }
        }
        $metrics.reloadCompileMedian = ($metrics.reload1,$metrics.reload2,$metrics.reload3 | Sort-Object)[1]
        $metrics | ConvertTo-Json | Tee-Object "$out/results.json"
        "Measurements in $out"
    } finally { Pop-Location }
}
