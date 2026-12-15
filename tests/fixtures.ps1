# Test-only host detection and disposable scratch directories.
function Get-MoiHostProfile {
    $arch = [Runtime.InteropServices.RuntimeInformation]::ProcessArchitecture.ToString().ToLowerInvariant()
    if ($IsWindows -and $arch -eq 'x64') { return @{system='windows'; machine='ta6nt'} }
    if ($IsLinux -and $arch -eq 'x64') { return @{system='linux'; machine='ta6le'} }
    if ($IsMacOS -and $arch -in 'arm64','x64') {
        return @{system="macos-$arch"; machine=$(if ($arch -eq 'arm64') {'tarm64osx'} else {'ta6osx'})}
    }
    throw "Unsupported build host. Use Windows x64, Linux x64 or macOS x64/arm64."
}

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
