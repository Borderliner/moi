# Cleanup always belongs to this copy of moi, including an installed SDK.
# A project path, the caller's working directory and MOI_SDK are never targets.
function Resolve-MoiBuildPath([string]$Relative) {
    $base = Split-Path $PSScriptRoot
    if ($Relative -cnotmatch '^(build|android)(/[a-zA-Z0-9._-]+)*$') { throw "Invalid build path $Relative" }
    $path = $base
    foreach ($part in $Relative.Split('/')) {
        if ($part -in '.','..') { throw "Invalid build path $Relative" }
        $path = Join-Path $path $part
        $item = [IO.DirectoryInfo]::new($path)
        if ($item.Attributes -ne -1 -and ($item.Attributes -band [IO.FileAttributes]::ReparsePoint)) {
            throw "Refusing to follow a link at $path"
        }
    }
    $path
}

# Builds can share the workspace. A destructive cleanup must have exclusive access.
function Open-MoiBuildLock([switch]$Exclusive, [switch]$IfAvailable) {
    $path = Resolve-MoiBuildPath 'build/.moi.lock'
    $null = [IO.Directory]::CreateDirectory((Split-Path $path))
    $share = if ($Exclusive) { [IO.FileShare]::None } else { [IO.FileShare]::ReadWrite }
    try { [IO.File]::Open($path, 'OpenOrCreate', 'ReadWrite', $share) }
    catch [IO.IOException] {
        if ($IfAvailable) { return }
        throw "Cannot lock $path. Wait for active builds and cleanup to finish. $($_.Exception.Message)"
    }
}

function Get-MoiBuildTree([string]$Relative) {
    $path = Resolve-MoiBuildPath $Relative
    if (![IO.Directory]::Exists($path)) { return }
    $dir = [IO.DirectoryInfo]::new((Resolve-Path -LiteralPath $path).ProviderPath)
    if ($dir.FullName -cne $path) { throw "Unexpected cleanup path $path" }
    $bytes = 0L
    $files = 0
    $pending = [Collections.Generic.Stack[IO.DirectoryInfo]]::new()
    $pending.Push($dir)
    while ($pending.Count) {
        foreach ($item in $pending.Pop().EnumerateFileSystemInfos()) {
            if ($item.Attributes -band [IO.FileAttributes]::ReparsePoint) { throw "Refusing to follow a link at $($item.FullName)" }
            if ($item.Name -match '^(\.git|\.env(\..*)?)$|\.(jks|keystore|p12|pfx|pem|key)$') {
                throw "Protected file in build output at $($item.FullName)"
            }
            if ($item -is [IO.DirectoryInfo]) { $pending.Push($item) }
            else { $bytes += $item.Length; $files++ }
        }
    }
    [pscustomobject]@{Path=$Relative; Bytes=$bytes; Files=$files}
}

function Remove-MoiBuildTree([string]$Relative) {
    if ($Relative -cnotmatch '^(android/(app/(\.cxx|build)|build)|build/(scratch/[0-9a-f]{32}|(cache/)?(release-|dev-)?(windows|linux|macos|host|arm64-v8a|x86_64)))$') {
        throw "Unexpected cleanup target $Relative"
    }
    $path = Resolve-MoiBuildPath $Relative
    if ((Resolve-Path -LiteralPath $path).ProviderPath -cne $path) { throw "Unexpected cleanup path $path" }
    [IO.Directory]::Delete($path, $true)
}

# Use a private path for each run. Callers write durable results elsewhere.
function Invoke-MoiScratch([scriptblock]$Body) {
    $lease = Open-MoiBuildLock
    try {
        $relative = 'build/scratch/' + [guid]::NewGuid().ToString('N')
        $path = Resolve-MoiBuildPath $relative
        $null = [IO.Directory]::CreateDirectory($path)
        try { & $Body $path }
        finally {
            try {
                if (Get-MoiBuildTree $relative) { Remove-MoiBuildTree $relative }
            } catch { Write-Warning "Could not clean $path. $($_.Exception.Message)" }
        }
    } finally { $lease.Dispose() }
}

# Each edit can produce a new, complete boot image. Only prune recognized
# cache entries and never evict a file another compiler could be reading.
function Limit-MoiProgramCache([string]$Profile) {
    if ($Profile -cnotmatch '^(release-)?(windows|linux|macos|host|arm64-v8a|x86_64)$') { throw 'Unexpected cache profile' }
    $lease = Open-MoiBuildLock -Exclusive -IfAvailable
    if (!$lease) { return }
    try {
        $relative = "build/cache/$Profile/programs"
        $base = Resolve-MoiBuildPath $relative
        if (![IO.Directory]::Exists($base)) { return }
        $expired = [IO.DirectoryInfo]::new($base).EnumerateDirectories() |
            Where-Object Name -CMatch '^[A-F0-9]{64}$' |
            Sort-Object LastWriteTimeUtc -Descending | Select-Object -Skip 16
        foreach ($entry in $expired) {
            $path = Resolve-MoiBuildPath "$relative/$($entry.Name)"
            if ((Resolve-Path -LiteralPath $path).ProviderPath -cne $path) { throw "Unexpected cache path $path" }
            $files = @($entry.EnumerateFileSystemInfos())
            if ('hashes' -notin $files.Name -or ($files | Where-Object {
                $_ -isnot [IO.FileInfo] -or $_.Attributes -band [IO.FileAttributes]::ReparsePoint -or
                $_.Name -cnotmatch '^(hashes|[012])$'
            })) { continue }
            foreach ($file in $files) { $file.Delete() }
            $entry.Delete()
        }
    } finally { $lease.Dispose() }
}

function Invoke-MoiClean([string]$Target, [switch]$Cache, [switch]$DryRun) {
    $lease = $null
    try {
        if (!$DryRun) { $lease = Open-MoiBuildLock -Exclusive }
        $targets = if ($Target) { $Target.ToLowerInvariant() } else { 'windows','linux','macos','host','arm64-v8a','x86_64' }
        $plan = @(
            foreach ($platform in $targets) {
                foreach ($prefix in '','release-','dev-') {
                    Get-MoiBuildTree "build/$prefix$platform"
                    if ($Cache) { Get-MoiBuildTree "build/cache/$prefix$platform" }
                }
            }
            # Android intermediates are shared by both ABIs.
            if (!$Target) {
                foreach ($path in 'android/app/build','android/app/.cxx','android/build') { Get-MoiBuildTree $path }
                $scratch = Resolve-MoiBuildPath 'build/scratch'
                if ([IO.Directory]::Exists($scratch)) {
                    foreach ($run in [IO.DirectoryInfo]::new($scratch).EnumerateDirectories()) {
                        if ($run.Name -cmatch '^[0-9a-f]{32}$') { Get-MoiBuildTree "build/scratch/$($run.Name)" }
                    }
                }
            }
        )
        # Validate the entire selection before removing anything.
        $total = 0L
        $count = 0
        foreach ($entry in $plan) {
            if (!$DryRun) { Remove-MoiBuildTree $entry.Path }
            '{0,10:N2} MiB  {1}' -f ($entry.Bytes / 1MB), $entry.Path
            $total += $entry.Bytes
            $count += $entry.Files
        }
        $action = if ($DryRun) { 'Would remove' } else { 'Removed' }
        '{0} {1} files ({2:N2} MiB, {3} bytes)' -f $action,$count,($total / 1MB),$total
    } finally { if ($lease) { $lease.Dispose() } }
}
