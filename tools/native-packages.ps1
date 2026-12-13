. "$PSScriptRoot/native-artifacts.ps1"
# Package metadata is data. All build commands and paths are owned by the SDK.
function Test-MoiMap($map, [string[]]$keys, $label) {
    if ($map -isnot [Collections.IDictionary] -or
        ($map.psbase.Keys | Where-Object { $_ -cnotin $keys })) {
        throw "Invalid $label. Allowed fields: $($keys -join ', ')"
    }
}

function Test-MoiNativeSpec($spec) {
    $n = $spec.native
    Test-MoiMap $n @('abi','sdk','targets','permissions','role','shared') 'native manifest'
    if ($n.abi -isnot [long] -or $n.abi -ne 1) { throw "$($spec.name) requires unsupported native ABI. Expected 1." }
    Test-MoiMap $n.sdk @('min','before') 'SDK range'
    foreach ($v in $n.sdk.min,$n.sdk.before) {
        Test-MoiVersion $v
        if ($v -notmatch '^\d+\.\d+\.\d+$') { throw 'SDK bounds require three numeric components.' }
    }
    $version = [regex]::Match([IO.File]::ReadAllText("$root/android/app/build.gradle"),"versionName '([^']+)'").Groups[1].Value
    if ([version]$version -lt [version]$n.sdk.min -or [version]$version -ge [version]$n.sdk.before) {
        throw "$($spec.name) requires moi >= $($n.sdk.min) and < $($n.sdk.before), found $version"
    }
    if ($n.Contains('role') -and $n.role -cne 'playback') { throw 'Unknown native plugin role' }
    if ($n.Contains('permissions')) {
        if ($n.permissions -isnot [array]) { throw 'Expected an array of Android permissions' }
        foreach ($permission in $n.permissions) {
            if ($permission -isnot [string] -or $permission -cnotmatch '^android\.permission\.[A-Z][A-Z0-9_]*\z') {
                throw "Invalid Android permission $permission"
            }
        }
    }
    Test-MoiMap $n.targets @('windows-x64','android-arm64-v8a','android-x86_64') 'native targets'
    if (!$n.targets.psbase.Count) { throw 'Specify at least one native target' }
    foreach ($key in $n.targets.psbase.Keys) {
        Test-MoiArtifacts $n $key $n.targets[$key]
    }
}

function Test-MoiNativePath($file) {
    if ($file -cnotmatch '^native/(?:windows/|android/)?[a-z][a-z0-9_-]*\.(?:c|h)\z') {
        throw "Unsupported native source $file"
    }
    Test-MoiExecutable ([IO.Path]::GetFileNameWithoutExtension($file))
}

function Get-MoiPluginTarget($target) {
    if ($target -eq 'windows') { return 'windows-x64' }
    return "android-$target"
}

function Test-MoiPluginSet($directory, $names, $target) {
    $roles = @{}
    $binaries = @{}
    foreach ($name in $names) {
        $spec = Read-MoiLibraryManifest ([IO.File]::ReadAllText("$directory/$name.moi-package.json"))
        if (!$spec.native) { continue }
        $n = $spec.native
        if ($target -and !$n.targets.Contains($target)) { throw "$name has no support for $target" }
        foreach ($key in $n.targets.psbase.Keys) {
            if ($target -and $key -ne $target) { continue }
            foreach ($archive in $n.targets[$key].archives) {
                foreach ($out in $archive.files.psbase.Values) {
                    if (!$out.StartsWith('runtime/')) { continue }
                    $path = "$key/$out"
                    if ($binaries.Contains($path)) { throw "Conflicting $path in $($binaries[$path]) and $name" }
                    $binaries[$path] = $name
                }
            }
        }
        if ($n.role) {
            if ($roles.Contains($n.role)) { throw "Conflicting $($n.role) plugins $($roles[$n.role]) and $name" }
            $roles[$n.role] = $name
        }
    }
}

function Write-MoiPlugins($work, $directory, $target) {
    $dest = "$work/plugins"
    if (Test-Path -LiteralPath $dest) {
        $resolved = (Resolve-Path -LiteralPath $dest).Path
        if ((Split-Path $resolved) -ne [IO.Path]::GetFullPath($work) -or
            (Split-Path $resolved -Leaf) -ne 'plugins' -or
            ((Get-Item -LiteralPath $resolved).Attributes -band [IO.FileAttributes]::ReparsePoint)) {
            throw 'Unexpected plugin output path'
        }
        Remove-Item -LiteralPath $resolved -Recurse -Force
    }
    $names = @(Get-Content -LiteralPath "$work/modules.txt" | Where-Object { $_.StartsWith('plugin:') } |
        ForEach-Object { $_.Substring(7) } | Sort-Object -Unique)
    if (!$names.Count) { return }
    $platform = if ($target -eq 'windows') { 'windows' } else { 'android' }
    $key = Get-MoiPluginTarget $target
    Test-MoiPluginSet $directory $names $key
    $permissions = @()
    $null = [IO.Directory]::CreateDirectory($dest)
    foreach ($name in $names) {
        Test-MoiLibraryName $name
        $spec = Read-MoiLibraryManifest ([IO.File]::ReadAllText("$directory/$name.moi-package.json"))
        $n = $spec.native
        if ($n.permissions) { $permissions += $n.permissions }
        if ($n.role -eq 'playback' -and (Get-Content "$work/modules.txt") -notcontains 'playback') {
            throw "$name must import (moi playback) to provide playback"
        }
        $src = "$directory/.native/$name"
        $null = [IO.Directory]::CreateDirectory("$dest/$name")
        foreach ($part in $src,"$src/$platform") {
            if (Test-Path -LiteralPath $part) {
                foreach ($item in Get-ChildItem -LiteralPath $part -File) {
                    [IO.File]::Copy($item.FullName, "$dest/$name/$($item.Name)", $false)
                }
            }
        }
        if (!(Get-ChildItem -LiteralPath "$dest/$name" -Filter '*.c')) { throw "$name requires implementation sources for $key" }
        Install-MoiArtifacts $n $key "$dest/$name" "$dest/runtime/$target"
    }
    [IO.File]::WriteAllLines("$dest/packages.txt",[string[]]$names)
    [IO.File]::WriteAllLines("$dest/permissions.txt",[string[]]@($permissions | Sort-Object -Unique))
    $symbols = @($names | ForEach-Object { 'moi_' + $_.Replace('-','_') + '_plugin' })
    $registry = foreach ($symbol in $symbols) { "extern const MoiPluginV1 $symbol;" }
    $entries = ($symbols | ForEach-Object { "&$_" }) -join ', '
    [IO.File]::WriteAllLines("$dest/plugins.inc",[string[]](@($registry) + "static const MoiPluginV1 *const plugins[] = { $entries };"))
}
