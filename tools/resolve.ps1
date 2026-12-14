# Reconcile the entire graph in memory before Set-MoiDependency replaces moi.json.
function Get-MoiRegistryPin($context,$query,$digest) {
    if (!$context.index) { $context.index = Read-MoiRegistry $context.location }
    $entry = Find-MoiRelease $context.index $query $context.platform
    if ($digest -and $entry.sha256 -ne $digest) { throw "Library hash mismatch for $query" }
    $source = $entry.source
    if ([IO.Path]::IsPathRooted($source)) {
        $source = [IO.Path]::GetRelativePath($context.project,$source).Replace('\','/')
    }
    $pin = [ordered]@{
        version=$entry.version
        source=$source
        sha256=$entry.sha256
        constraints=[ordered]@{sdk=$entry.sdk;targets=$entry.targets}
    }
    $context.selected[$entry.name] = $entry
    return @{name=$entry.name;pin=$pin}
}

function Read-MoiArchiveSpec($project,$pin) {
    $bytes = Get-MoiLibraryArchive $project $pin
    $zip = [IO.Compression.ZipArchive]::new([IO.MemoryStream]::new($bytes,$false),'Read')
    try {
        $entry = $zip.GetEntry('moi-package.json')
        if (!$entry -or $entry.Length -gt 8MB) { throw 'Missing or oversized moi-package.json' }
        $data = Read-MoiZipEntry $entry
        return Read-MoiLibraryManifest ([Text.Encoding]::UTF8.GetString($data).TrimStart([char]0xfeff))
    } finally { $zip.Dispose() }
}

function Test-MoiRegistryMatch($entry,$spec) {
    $required = $spec.requires
    if (!$required) { $required = @{} }
    if ($entry.requires.psbase.Count -ne $required.psbase.Count) { throw "Registry dependencies differ for $($spec.name)" }
    foreach ($dep in $required.psbase.Keys) {
        if ($entry.requires[$dep] -cne $required[$dep]) { throw "Registry dependencies differ for $($spec.name)" }
    }
    if ($spec.native) {
        if ([version]$entry.sdk.min -lt [version]$spec.native.sdk.min -or
            [version]$entry.sdk.before -gt [version]$spec.native.sdk.before -or
            ($entry.targets | Where-Object { !$spec.native.targets.Contains($_) })) {
            throw "Registry overstates native compatibility for $($spec.name)"
        }
    }
}

function Visit-MoiDependency($state,$name,$wanted,$parent) {
    Test-MoiLibraryName $name
    if ($state.visiting.Contains($name)) { throw "Dependency cycle through $parent and $name" }
    if ($state.visiting.Count -ge 64) { throw 'Dependency chain exceeds 64 levels' }
    $pins = $state.pins
    $pin = $pins[$name]
    if ($wanted -and (!$pin -or $pin.version -cne $wanted)) {
        if (!$state.resolve -or $state.visited.Contains($name) -or ($pin -and !$pin.indirect)) {
            throw "$parent requires $name $wanted. Check existing pins and update dependent packages together."
        }
        $pin = (Get-MoiRegistryPin $state "$name@$wanted" $null).pin
        $pin.indirect = $true
        $pins[$name] = $pin
    }
    if ($state.visited.Contains($name)) { return }
    if ($state.visited.Count + $state.visiting.Count -ge 256) { throw 'Dependency graph exceeds 256 packages' }
    $state.visiting[$name] = $true
    $spec = Read-MoiArchiveSpec $state.project $pin
    if ($name -cne $spec.name -or $pin.version -cne $spec.version) { throw "Wrong package version or identity for $name" }
    if ($state.selected.Contains($name)) { Test-MoiRegistryMatch $state.selected[$name] $spec }
    foreach ($dep in $spec.requires.psbase.Keys) {
        Visit-MoiDependency $state $dep $spec.requires[$dep] $name
    }
    $state.visiting.Remove($name)
    $state.visited[$name] = @($spec.requires.psbase.Keys | Where-Object { $_ })
}

function Resolve-MoiDependencies($state) {
    $pins = $state.pins
    $roots = @($pins.psbase.Keys | Where-Object { !$pins[$_].indirect } | Sort-Object)
    foreach ($name in $roots) { Visit-MoiDependency $state $name $null $null }
    # Reachability from any application root wins, even for an explicitly
    # installed test package. Recompute the closure after every graph edit.
    $runtime = @{}
    $pending = [Collections.Generic.Stack[string]]::new()
    foreach ($name in $roots) { if (!$pins[$name].dev) { $pending.Push($name) } }
    while ($pending.Count) {
        $name = $pending.Pop()
        if ($runtime.Contains($name)) { continue }
        $runtime[$name] = $true
        foreach ($child in $state.visited[$name]) { $pending.Push($child) }
    }
    foreach ($name in @($pins.psbase.Keys)) {
        if (!$state.visited.Contains($name)) { $pins.Remove($name) }
        elseif (!$runtime.Contains($name)) { $pins[$name].testOnly = $true }
        else { $pins[$name].Remove('testOnly') }
    }
}
