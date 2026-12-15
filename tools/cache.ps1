# Stages are private to a build. Share only complete, digest-checked sets of
# Chez objects. A dependency's object identity matters as well as its source:
# a recompile can allocate new Chez bindings for otherwise identical code.
function Get-MoiDigest([string[]]$Parts) {
    $data = [Text.Encoding]::UTF8.GetBytes(($Parts -join [char]0))
    [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($data))
}

function Get-MoiFileDigest($File) {
    $stream = [IO.File]::OpenRead([IO.Path]::GetFullPath($File,$root))
    try { [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($stream)) }
    finally { $stream.Dispose() }
}

function Restore-MoiObjects($Directory, [string[]]$Files) {
    if (![IO.File]::Exists("$Directory/hashes")) { return }
    $hashes = [IO.File]::ReadAllLines("$Directory/hashes")
    if ($hashes.Length -ne $Files.Length) { return }
    for ($i=0; $i -lt $Files.Count; $i++) {
        if (![IO.File]::Exists("$Directory/$i") -or
            (Get-MoiFileDigest "$Directory/$i") -cne $hashes[$i]) { return }
    }
    for ($i=0; $i -lt $Files.Count; $i++) {
        [IO.File]::Copy("$Directory/$i", $Files[$i], $true)
    }
    Get-MoiDigest $hashes
}

function Save-MoiObjects($Directory, [string[]]$Files) {
    $temp = "$Directory.$([guid]::NewGuid().ToString('N'))"
    $null = [IO.Directory]::CreateDirectory($temp)
    $hashes = for ($i=0; $i -lt $Files.Count; $i++) {
        [IO.File]::Copy($Files[$i], "$temp/$i")
        Get-MoiFileDigest "$temp/$i"
    }
    [IO.File]::WriteAllLines("$temp/hashes", [string[]]$hashes)
    # Keep damaged or superseded entries out of the active cache.
    if ([IO.Directory]::Exists($Directory)) {
        [IO.Directory]::Move($Directory,"$Directory.bad.$([guid]::NewGuid().ToString('N'))")
    }
    [IO.Directory]::Move($temp,$Directory)
    Get-MoiDigest $hashes
}

function Invoke-MoiWorkers($Nodes, $Arguments) {
    # Give each missing node to one worker only when all its missing imports
    # are on the same worker. The final compiler handles joins after the wait.
    if ($Nodes.Count -lt 2 -or $env:MOI_JOBS -eq '1' -or [Environment]::ProcessorCount -lt 2) { return }
    $owners = [hashtable]::new([StringComparer]::Ordinal)
    $groups = @(@{forms=@();size=0}, @{forms=@();size=0})
    foreach ($node in $Nodes) {
        $group = $null
        foreach ($dep in $node.deps) {
            if (!$owners.ContainsKey($dep)) { continue }
            if ($null -ne $group -and $group -ne $owners[$dep]) { $group = -1; break }
            $group = $owners[$dep]
        }
        if ($null -eq $group) { $group = [int]($groups[0].size -gt $groups[1].size) }
        $owners[$node.id] = $group
        if ($group -lt 0) { continue }
        $groups[$group].size += [IO.FileInfo]::new($node.source).Length
        $groups[$group].forms += "(only ($($node.id.Replace('/',' '))))"
    }
    if (!$groups[1].size) { return }
    $running = @()
    try {
        for ($i=0; $i -lt 2; $i++) {
            $dir = "$stage/job-$i"
            $null = [IO.Directory]::CreateDirectory($dir)
            [IO.File]::WriteAllText("$dir/imports.ss", "(import (chezscheme) $($groups[$i].forms -join ' '))")
            $start = [Diagnostics.ProcessStartInfo]::new($scheme)
            $start.UseShellExecute = $false
            $start.WorkingDirectory = $root
            $start.Environment['MOI_COMPILE_UNIT'] = "$dir/imports.ss"
            foreach ($arg in $Arguments) { $start.ArgumentList.Add($arg) }
            $running += [Diagnostics.Process]::Start($start)
        }
    } finally {
        foreach ($job in $running) { $job.WaitForExit() }
    }
    foreach ($job in $running) {
        if ($job.ExitCode) { throw 'A library compiler failed. See the Scheme diagnostic above.' }
    }
    if ($env:MOI_BUILD_TRACE) { "Parallel libraries $($groups[0].forms.Count) + $($groups[1].forms.Count)" }
}

function Invoke-MoiCompile([string[]]$Arguments) {
    $env:MOI_COMPILE_UNIT = $null
    if ($env:MOI_CACHE -ne 'off') {
        Invoke-MoiTool $scheme --libdirs scheme --script tools/plan.ss @($Arguments[2..($Arguments.Length-1)])
    }
    if (![IO.File]::Exists("$stage/plan.json")) {
        if ($env:MOI_BUILD_TRACE) { 'Scheme cache bypassed' }
        Invoke-MoiTool $scheme @Arguments
        return
    }
    $plan = [IO.File]::ReadAllText("$stage/plan.json") | ConvertFrom-Json -AsHashtable -NoEnumerate
    $cache = "$root/build/cache/$outputName"
    $inputs = @($scheme,"$chez/$hostMachine/boot/$hostMachine/scheme.boot","$boot/petite.boot",
        'tools/plan.ss','tools/compile-settings.ss','tools/compile.ss','tools/gui.ss',
        'tools/package-imports.ss','tools/language.ss','scheme/moi/private/vocabulary.ss')
    if ($IsWindows) { $inputs += "$chez/$hostMachine/bin/$hostMachine/csv1041.dll" }
    if ($patch -ne 'host') { $inputs += $patch }
    $digests = foreach ($file in $inputs) { Get-MoiFileDigest $file }
    $profile = Get-MoiDigest (@('1',$hostMachine,$outputName,$machine) + $digests)
    $projectKey = Get-MoiDigest @($source,$env:MOI_NATIVE_NAMES,($config.dependencies | ConvertTo-Json -Compress -Depth 40))
    $built = [hashtable]::new([StringComparer]::Ordinal)
    $missing = @()
    $entryHash = Get-MoiFileDigest $source
    foreach ($node in $plan) {
        $node.source = [IO.Path]::GetFullPath($node.source,$root)
        $scope = if ([IO.Path]::GetRelativePath($stage,$node.object) -match '^app[\\/]') { $projectKey } else { 'framework' }
        $node.hash = Get-MoiFileDigest $node.source
        $node.input = Get-MoiDigest @($profile,$scope,$node.id,$node.hash)
    }
    # The complete program depends on source and compiler inputs. A hit
    # consumes only the verified linked files, so leave library objects on disk.
    $entryKey = Get-MoiDigest (@($profile,$projectKey,$entryHash) + @($plan | ForEach-Object { $_.input }))
    $program = @("$stage/modules.txt")
    $base = "$cache/petite/$profile"
    $reuseBase = $false
    if ($Action -ne 'check') {
        $program += "$assets/app.boot"
        if ($Release) {
            # Petite depends on the compiler profile and target, never the app.
            $reuseBase = Restore-MoiObjects $base @("$assets/petite.boot")
            if ($reuseBase) {
                $Arguments[6] = ''
                if ($env:MOI_BUILD_TRACE) { 'Reused Petite boot' }
            }
        } else { $program += "$assets/petite.boot" }
    }
    $result = "$cache/programs/$entryKey"
    $link = $Action -notin 'check','prepare'
    if ($link -and (!$Release -or $reuseBase) -and (Restore-MoiObjects $result $program)) {
        if ($env:MOI_BUILD_TRACE) {
            "Scheme libraries skipped $($plan.Count), compile 0"
            'Reused Scheme boot files'
        }
        return
    }
    foreach ($node in $plan) {
        $node.files = @($node.object,[IO.Path]::ChangeExtension($node.object,'wpo'))
        if ($patch -ne 'host') { $node.files += [IO.Path]::ChangeExtension($node.object,$hostMachine) }
        $null = [IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($node.object))
        $deps = @($node.deps | ForEach-Object { if ($built.ContainsKey($_)) { $built[$_] } })
        if ($deps.Count -eq $node.deps.Count) {
            $node.key = Get-MoiDigest (@($node.input) + $deps)
            $identity = Restore-MoiObjects "$cache/libs/$($node.key)" $node.files
            if ($identity) { $built[$node.id] = $node.key + $identity; continue }
        }
        $missing += $node
    }
    if ($env:MOI_BUILD_TRACE) { "Scheme libraries reused $($built.Count), compile $($missing.Count)" }
    Invoke-MoiWorkers $missing $Arguments
    Invoke-MoiTool $scheme @Arguments
    if ($entryHash -ne (Get-MoiFileDigest $source)) { throw 'Entry changed during compilation. Retry the build.' }
    foreach ($node in $plan) {
        if ($node.hash -ne (Get-MoiFileDigest $node.source)) { throw "Changed during compilation: $($node.source). Retry the build." }
    }
    foreach ($node in $missing) {
        $deps = @($node.deps | ForEach-Object { $built[$_] })
        $key = Get-MoiDigest (@($node.input) + $deps)
        $built[$node.id] = $key + (Save-MoiObjects "$cache/libs/$key" $node.files)
    }
    if ($Release -and $Action -ne 'check' -and !$reuseBase) {
        $null = Save-MoiObjects $base @("$assets/petite.boot")
    }
    if ($link) {
        $null = Save-MoiObjects $result $program
        $script:writtenProfile = $outputName
    }
}
