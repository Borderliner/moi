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
    if ($n.targets -isnot [Collections.IDictionary]) { throw 'Expected a native target map' }
    Test-MoiBounds $n.sdk @($n.targets.psbase.Keys)
    if (!(Test-MoiCompatible $n $null)) {
        throw "$($spec.name) requires moi >= $($n.sdk.min) and < $($n.sdk.before), found $(Get-MoiSdkVersion)"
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
    foreach ($key in $n.targets.psbase.Keys) {
        Test-MoiArtifacts $n $key $n.targets[$key]
    }
}

function Test-MoiNativePath($file) {
    if ($file -cmatch '^native/(?:macos/[a-z][a-z0-9_-]*\.m|windows/[a-z][a-z0-9_-]*\.(?:cpp|hpp)|android/java/(?:[a-z][a-z0-9_]*/)+[A-Z][a-zA-Z0-9_]*\.java|android/res/(?:(?:layout|xml)/[a-z][a-z0-9_]*\.xml|drawable/[a-z][a-z0-9_]*\.(?:xml|png|webp)|raw/[a-z][a-z0-9_]*\.(?:json|txt|bin|wav)))\z') {
        foreach ($part in $file.Split('/')) { Test-MoiExecutable ([IO.Path]::GetFileNameWithoutExtension($part)) }
        return
    }
    if ($file -cnotmatch '^native/(?:(?:windows|linux|macos|android)/)?[a-z][a-z0-9_-]*\.(?:c|h)\z') {
        throw "Unsupported native source $file"
    }
    Test-MoiExecutable ([IO.Path]::GetFileNameWithoutExtension($file))
}

function Test-MoiTargetInputs($target,$key) {
    $windows = $key -ceq 'windows-x64'
    $mac = $key -in 'macos-arm64','macos-x64'
    $allowed = if ($windows) {
        'advapi32','bcrypt','comdlg32','crypt32','d3d11','dwmapi','dxgi','gdi32','hid','ole32','oleaut32',
        'propsys','setupapi','shell32','shlwapi','user32','uuid','windowsapp','winhttp','winmm','ws2_32'
    } elseif ($mac) {
        'm','z','iconv','pthread'
    } elseif ($key -eq 'linux-x64') {
        'dl','m','pthread','rt','z'
    } else {
        'aaudio','android','camera2ndk','dl','EGL','GLESv2','GLESv3','jnigraphics','log','m','mediandk','OpenSLES','vulkan','z'
    }
    foreach ($field in 'sources','systemLibraries') {
        if (!$target.Contains($field)) { continue }
        if ($target[$field] -isnot [array]) { throw "Expected an array for $field" }
        $seen = @{}
        foreach ($item in $target[$field]) {
            if ($item -isnot [string] -or $seen.Contains($item)) { throw "Invalid or duplicate $field for $key" }
            $seen[$item] = $true
            if ($field -eq 'systemLibraries') {
                if ($item -cnotin $allowed) { throw "Unsupported system library $item for $key" }
            } else {
                Test-MoiNativePath "native/$item"
                if ($key -eq 'linux-x64' -or ($windows -and $item -cnotmatch '^windows/.*\.(cpp|hpp)\z') -or
                    ($mac -and $item -cnotmatch '^macos/.*\.m\z') -or
                    (!$windows -and !$mac -and $item -cnotmatch '^android/(java|res)/')) {
                    throw "Unsupported source $item for $key"
                }
            }
        }
    }
}

# Verify the same inventory when publishing locally and when reading a ZIP.
# C and header files retain ABI 1's implicit platform selection.
function Test-MoiNativeInventory($spec,$base) {
    $declared = @{}
    foreach ($target in $spec.native.targets.psbase.Values) {
        foreach ($file in $target.sources) {
            $declared[$file] = $true
            if (![IO.File]::Exists("$base/$file")) { throw "Missing native source $file" }
            if ($file.StartsWith('android/java/')) {
                $namespace = $file.Substring('android/java/'.Length) -replace '/[^/]+$',''
                $namespace = $namespace.Replace('/','.')
                $java = [IO.File]::ReadAllText("$base/$file")
                if ($namespace -cmatch '^(android|java|javax|org\.libsdl|org\.moi\.scheme)(\.|$)' -or
                    $java -cnotmatch ('(?m)^\s*package\s+' + [regex]::Escape($namespace) + '\s*;')) {
                    throw "Reserved or mismatched Java package for $file"
                }
            }
            if ($file.StartsWith('android/res/')) {
                $prefix = $spec.name.Replace('-','_') + '_'
                if (![IO.Path]::GetFileName($file).StartsWith($prefix,[StringComparison]::Ordinal)) {
                    throw "Prefix Android resources with $prefix"
                }
            }
        }
    }
    foreach ($part in Get-ChildItem -LiteralPath $base -Recurse -File -Force) {
        $file = [IO.Path]::GetRelativePath($base,$part.FullName).Replace('\','/')
        if ($file -cnotmatch '\.(c|h)\z' -and $file -cnotin $declared.psbase.Keys) {
            throw "Undeclared native source $file"
        }
    }
}

function Get-MoiPluginTarget($target) {
    if ($target -eq 'windows') { return 'windows-x64' }
    if ($target -eq 'linux') { return 'linux-x64' }
    if ($target -eq 'macos') {
        if (!$IsMacOS) { throw 'Select macOS packages on a native Mac.' }
        return (Get-MoiHostProfile).system
    }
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
            foreach ($file in $n.targets[$key].sources) {
                # Resource identity ignores the filename extension.
                $path = "$key/" + [IO.Path]::ChangeExtension($file,$null)
                if (!$file.StartsWith('android/')) { continue }
                if ($binaries.Contains($path)) { throw "Conflicting $path in $($binaries[$path]) and $name" }
                $binaries[$path] = $name
            }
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
    $platform = if ($target -in 'windows','linux','macos') { $target } else { 'android' }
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
        if ($n.role -eq 'playback') { [IO.File]::WriteAllText("$dest/playback.txt", $name) }
        $src = "$directory/.native/$name"
        $null = [IO.Directory]::CreateDirectory("$dest/$name")
        foreach ($part in $src,"$src/$platform") {
            if (Test-Path -LiteralPath $part) {
                foreach ($item in Get-ChildItem -LiteralPath $part -File) {
                    if ($item.Extension -cnotin '.c','.h') { continue }
                    [IO.File]::Copy($item.FullName, "$dest/$name/$($item.Name)", $false)
                }
            }
        }
        $inputs = $n.targets[$key]
        foreach ($file in $inputs.sources) {
            $output = if ($platform -in 'windows','macos') {
                "$dest/$name/$([IO.Path]::GetFileName($file))"
            } else { "$dest/.platform/$file" }
            $null = [IO.Directory]::CreateDirectory((Split-Path $output))
            [IO.File]::Copy("$src/$file",$output,$false)
        }
        if ($inputs.systemLibraries) {
            [IO.File]::WriteAllLines("$dest/$name/system.txt",[string[]]$inputs.systemLibraries)
        }
        if (!(Get-ChildItem -LiteralPath "$dest/$name" -File | Where-Object Extension -In '.c','.cpp','.m')) {
            throw "$name requires implementation sources for $key"
        }
        Install-MoiArtifacts $n $key "$dest/$name" "$dest/runtime/$target"
    }
    [IO.File]::WriteAllLines("$dest/packages.txt",[string[]]$names)
    [IO.File]::WriteAllLines("$dest/permissions.txt",[string[]]@($permissions | Sort-Object -Unique))
    $symbols = @($names | ForEach-Object { 'moi_' + $_.Replace('-','_') + '_plugin' })
    $registry = foreach ($symbol in $symbols) { "extern const MoiPluginV1 $symbol;" }
    $entries = ($symbols | ForEach-Object { "&$_" }) -join ', '
    [IO.File]::WriteAllLines("$dest/plugins.inc",[string[]](@($registry) + "static const MoiPluginV1 *const plugins[] = { $entries };"))
}
