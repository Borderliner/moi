. "$PSScriptRoot/native-packages.ps1"
. "$PSScriptRoot/package-author.ps1"
. "$PSScriptRoot/package-assets.ps1"
. "$PSScriptRoot/registry.ps1"
. "$PSScriptRoot/resolve.ps1"
# The project pins every dependency, including those required by another one.
function Test-MoiLibraryName($name) {
    if ($name -isnot [string] -or $name -cnotmatch '^[a-z][a-z0-9-]{0,62}\z' -or
        $name -in 'moi','chezscheme','rnrs','scheme') { throw "Invalid package namespace $name" }
    Test-MoiExecutable $name
}

function Read-MoiLibraryManifest([string]$json) {
    $spec = $json | ConvertFrom-Json -AsHashtable -NoEnumerate
    if ($spec -isnot [Collections.IDictionary] -or
        ($spec.Keys | Where-Object { $_ -cnotin 'name','version','requires','native','assets' })) { throw 'Invalid moi-package.json' }
    Test-MoiLibraryName $spec.name
    Test-MoiVersion $spec.version
    if ($spec.Contains('requires')) {
        if ($spec.requires -isnot [Collections.IDictionary]) { throw 'Expected a map of required versions' }
        foreach ($dep in $spec.requires.psbase.Keys) {
            Test-MoiLibraryName $dep
            Test-MoiVersion $spec.requires[$dep]
        }
    }
    Test-MoiAssetList $spec
    if ($spec.Contains('native')) { Test-MoiNativeSpec $spec }
    return $spec
}

function Test-MoiLibraryFile($package, $file) {
    if ($file -cnotmatch "^src/$package(/[a-z][a-z0-9-]*)*\.sls\z") {
        throw "Expected a Scheme library under the $package namespace, found $file"
    }
    foreach ($segment in $file.Substring(4,$file.Length-8).Split('/')) { Test-MoiExecutable $segment }
}

function New-MoiLibrary($directory,[switch]$AsBytes,[switch]$Publish,[string]$Destination) {
    if (!$directory) { throw 'Pass a library directory' }
    $manifest = "$directory/moi-package.json"
    $spec = Read-MoiLibraryManifest ([IO.File]::ReadAllText($manifest))
    $source = Get-Item -LiteralPath "$directory/src" -Force
    if ($source.Attributes -band [IO.FileAttributes]::ReparsePoint) { throw 'Linked source directory' }
    $files = @('moi-package.json') + @(Get-MoiAssetSources $directory $spec)
    if ($Publish) {
        Test-MoiPublishFiles $directory $spec
        $files += 'README.md'
    }
    if (Test-Path -LiteralPath "$directory/LICENSE" -PathType Leaf) { $files += 'LICENSE' }
    $entries = @(Get-ChildItem -LiteralPath $source.FullName -Recurse -File -Force | Sort-Object FullName)
    if (!$entries.Count) { throw 'Library has no sources' }
    foreach ($entry in $entries) {
        $file = [IO.Path]::GetRelativePath($directory,$entry.FullName).Replace('\','/')
        Test-MoiLibraryFile $spec.name $file
        $files += $file
    }
    if ($spec.native) {
        if ($files -cnotcontains 'LICENSE') { throw 'Native packages need a LICENSE' }
        $folder = Get-Item -LiteralPath "$directory/native" -Force
        if ($folder.Attributes -band [IO.FileAttributes]::ReparsePoint) { throw 'Linked native directory' }
        foreach ($entry in Get-ChildItem -LiteralPath $folder.FullName -Recurse -File -Force | Sort-Object FullName) {
            $file = [IO.Path]::GetRelativePath($directory,$entry.FullName).Replace('\','/')
            Test-MoiNativePath $file
            $files += $file
        }
        Test-MoiNativeInventory $spec $folder.FullName
    }
    $dest = if ($Destination) { $Destination } else { "$root/build/libraries" }
    if ($Publish) {
        $files = [string[]]$files
        [Array]::Sort($files,[StringComparer]::Ordinal)
    }
    $null = [IO.Directory]::CreateDirectory($dest)
    $name = "$($spec.name)-$($spec.version).zip"
    $tmp = "$dest/$([guid]::NewGuid().ToString('N')).tmp"
    try {
        $zip = [IO.Compression.ZipFile]::Open($tmp, 'Create')
        try {
            $total = 0
            foreach ($file in $files) {
                $item = Get-Item -LiteralPath "$directory/$file" -Force
                $total += $item.Length
                if (($item.Attributes -band [IO.FileAttributes]::ReparsePoint) -or $total -gt 8MB -or $files.Count -gt 512) {
                    throw 'Use ordinary files, at most 512 entries and 8 MiB per library.'
                }
                $member = if ($Publish) {
                    $zip.CreateEntry($file,[IO.Compression.CompressionLevel]::NoCompression)
                } else { $zip.CreateEntry($file) }
                if ($Publish) { $member.ExternalAttributes = 0 }
                $member.LastWriteTime = [DateTimeOffset]'2000-01-01T00:00:00Z'
                $out = $member.Open()
                try { $out.Write([IO.File]::ReadAllBytes($item.FullName)) } finally { $out.Dispose() }
            }
        } finally { $zip.Dispose() }
        if ($AsBytes) { return ,([IO.File]::ReadAllBytes($tmp)) }
        if ($Publish) {
            # Normalize ZIP producer OS fields. These bounded archives never use ZIP64.
            $bytes = [IO.File]::ReadAllBytes($tmp)
            $offset = [BitConverter]::ToUInt32($bytes, $bytes.Length - 6)
            foreach ($file in $files) {
                if ([BitConverter]::ToUInt32($bytes,$offset) -ne 0x02014b50) { throw 'Unexpected ZIP layout' }
                $bytes[$offset + 5] = 0
                $offset += 46 + [BitConverter]::ToUInt16($bytes,$offset+28) +
                    [BitConverter]::ToUInt16($bytes,$offset+30) + [BitConverter]::ToUInt16($bytes,$offset+32)
            }
            [IO.File]::WriteAllBytes($tmp,$bytes)
            if ([IO.File]::Exists("$dest/$name") -and (Get-FileHash -LiteralPath $tmp).Hash -ne
                (Get-FileHash -LiteralPath "$dest/$name").Hash) {
                throw "Different archive already exists for $name. Bump the package version or choose another output directory."
            }
        }
        [IO.File]::Move($tmp,"$dest/$name",$true)
    } finally { [IO.File]::Delete($tmp) }
    "Built $dest/$name"
    $hash = (Get-FileHash -LiteralPath "$dest/$name").Hash.ToLowerInvariant()
    if ($Publish) { [IO.File]::WriteAllText("$dest/$name.sha256","$hash  $name" + [char]10) }
    "SHA256 $hash"
}

# SDK sources travel in the SDK itself. Pin content independently of host ZIP metadata.
function Get-MoiSourceDigest([byte[]]$bytes) {
    $zip = [IO.Compression.ZipArchive]::new([IO.MemoryStream]::new($bytes,$false),'Read')
    try {
        $names = [string[]]$zip.Entries.FullName
        [Array]::Sort($names,[StringComparer]::Ordinal)
        $index = [Text.StringBuilder]::new()
        foreach ($name in $names) {
            $data = Read-MoiZipEntry ($zip.GetEntry($name))
            $hash = [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($data)).ToLowerInvariant()
            $null = $index.Append("$name $hash").Append([char]10)
        }
        $data = [Text.Encoding]::UTF8.GetBytes($index.ToString())
        return [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($data)).ToLowerInvariant()
    } finally { $zip.Dispose() }
}

function Get-MoiSdkArchive($name,$version) {
    Test-MoiLibraryName $name
    Test-MoiVersion $version
    $dir = "$root/packages/$name/$version"
    if (![IO.File]::Exists("$dir/moi-package.json")) { throw "SDK package $name $version is unavailable. Check your moi SDK version." }
    return ,(New-MoiLibrary $dir -AsBytes)
}

function Get-MoiLibraryArchive($project, $pin) {
    if ($pin -isnot [Collections.IDictionary] -or ($pin.psbase.Keys | Where-Object { $_ -cnotin 'version','source','sha256','constraints','indirect','dev','testOnly' }) -or
        ($pin.Contains('dev') -and $pin.dev -isnot [bool]) -or
        ($pin.Contains('testOnly') -and $pin.testOnly -isnot [bool]) -or
        ($pin.Contains('indirect') -and $pin.indirect -isnot [bool]) -or
        $pin.source -isnot [string] -or !$pin.source -or
        $pin.sha256 -isnot [string] -or $pin.sha256 -notmatch '^[a-f0-9]{64}\z') {
        throw 'Pin each library with source, version and sha256.'
    }
    Test-MoiVersion $pin.version
    if ($pin.Contains('constraints')) {
        Test-MoiMap $pin.constraints @('sdk','targets') 'package constraints'
        Test-MoiBounds $pin.constraints.sdk $pin.constraints.targets
        if (!(Test-MoiCompatible $pin.constraints $null)) { throw "Incompatible moi SDK for $($pin.source)" }
    }
    $digest = $pin.sha256.ToLowerInvariant()
    if ($pin.source -cmatch '^sdk:([a-z][a-z0-9-]*)\z') {
        $bytes = Get-MoiSdkArchive $Matches[1] $pin.version
        if ((Get-MoiSourceDigest $bytes) -ne $digest) { throw "Library hash mismatch for $($pin.source) $($pin.version)" }
        return ,$bytes
    }
    if ($pin.source -match '^https://') {
        $cache = "$sdk/moi-cache/libraries"
        $null = [IO.Directory]::CreateDirectory($cache)
        $file = "$cache/$digest.zip"
        if (![IO.File]::Exists($file)) {
            $client = [Net.Http.HttpClient]::new()
            try {
                $client.MaxResponseContentBufferSize = 9MB
                $bytes = $client.GetByteArrayAsync([uri]$pin.source).GetAwaiter().GetResult()
                if ([Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($bytes)) -ne $digest) {
                    throw 'Downloaded library hash mismatch'
                }
                [IO.File]::WriteAllBytes($file,$bytes)
            } finally { $client.Dispose() }
        }
    } else {
        if ([IO.Path]::IsPathRooted($pin.source) -or $pin.source -match ':') {
            throw 'Use a project-relative ZIP or HTTPS source.'
        }
        $file = [IO.Path]::GetFullPath($pin.source,$project)
    }
    if ((Get-Item -LiteralPath $file).Length -gt 9MB) { throw 'Package archive too large' }
    $bytes = [IO.File]::ReadAllBytes($file)
    if ([Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($bytes)) -ne $digest) {
        throw "Library hash mismatch for $file"
    }
    return ,$bytes
}

function Read-MoiZipEntry($entry) {
    $stream = $entry.Open()
    try {
        $data = [byte[]]::new([int]$entry.Length)
        $stream.ReadExactly($data,0,$data.Length)
        if ($stream.ReadByte() -ne -1) { throw 'Incorrect package entry length' }
        return ,$data
    } finally { $stream.Dispose() }
}

function Expand-MoiLibraries($project, $pins, $directory, $platform = $null) {
    $null = [IO.Directory]::CreateDirectory($directory)
    if ($pins -isnot [Collections.IDictionary]) { throw 'Expected a dependency map' }
    foreach ($name in ($pins.psbase.Keys | Sort-Object)) {
        Test-MoiLibraryName $name
        if ((Test-Path -LiteralPath "$project/$name.sls") -or (Test-Path -LiteralPath "$project/$name")) {
            throw "Project already defines the $name namespace"
        }
        $pin = $pins[$name]
        $bytes = Get-MoiLibraryArchive $project $pin
        if ($platform -and $pin.constraints -and !(Test-MoiCompatible $pin.constraints $platform)) {
            throw "$name has no support for $platform"
        }
        $zip = [IO.Compression.ZipArchive]::new([IO.MemoryStream]::new($bytes, $false), 'Read')
        try {
            if ($zip.Entries.Count -gt 512) { throw 'Too many package entries' }
            $total = 0
            $count = 0
            $declared = @{}
            foreach ($entry in $zip.Entries) {
                $total += $entry.Length
                if ($total -gt 8MB) { throw 'Package too large' }
                if ($entry.FullName.StartsWith('assets/')) {
                    $asset = $entry.FullName.Substring(7)
                    Test-MoiAssetPath $asset
                    $declared[$asset] = $true
                    $dest = "$directory/.assets/$name/$asset"
                    $null = [IO.Directory]::CreateDirectory((Split-Path $dest))
                } elseif ($entry.FullName.StartsWith('native/')) {
                    Test-MoiNativePath $entry.FullName
                    $dest = "$directory/.native/$name/$($entry.FullName.Substring(7))"
                    $null = [IO.Directory]::CreateDirectory((Split-Path $dest))
                } elseif ($entry.FullName -cin 'moi-package.json','LICENSE','README.md') {
                    $dest = "$directory/$name.$($entry.FullName)"
                } else {
                    Test-MoiLibraryFile $name $entry.FullName
                    $dest = "$directory/$($entry.FullName.Substring(4))"
                    $null = [IO.Directory]::CreateDirectory((Split-Path $dest))
                    $count++
                }
                # Bound actual decompression by the declared length. Refuse duplicates.
                $data = Read-MoiZipEntry $entry
                $out = [IO.File]::Open($dest,'CreateNew')
                try { $out.Write($data) } finally { $out.Dispose() }
            }
            if (!$count) { throw 'Empty library' }
        } finally { $zip.Dispose() }
        $spec = Read-MoiLibraryManifest ([IO.File]::ReadAllText("$directory/$name.moi-package.json"))
        if ($spec.name -cne $name -or $spec.version -cne $pin.version) { throw "Wrong package version or identity for $name" }
        # Swatches 1.0.0 predates the 0.35 library rename. Adapt only its
        # verified build copy. The published sources and pin stay immutable.
        if ($pin.source -ceq 'sdk:swatches' -and $pin.version -ceq '1.0.0') {
            $legacy = "$directory/swatches.sls"
            [IO.File]::WriteAllText($legacy, [IO.File]::ReadAllText($legacy).Replace('(moi ui)', '(moi container)'))
        }
        if ($declared.Count -ne $spec.assets.Count -or ($spec.assets -and ($spec.assets | Where-Object { !$declared.Contains($_) }))) {
            throw "Missing or undeclared assets for $name"
        }
        $nativeDir = "$directory/.native/$name"
        if ($spec.native) {
            if (![IO.File]::Exists("$directory/$name.LICENSE") -or ![IO.Directory]::Exists($nativeDir)) {
                throw "Missing native sources or license for $name"
            }
            Test-MoiNativeInventory $spec $nativeDir
            if ($spec.native.permissions) { "$name requests $($spec.native.permissions -join ', ')" }
        } elseif ([IO.Directory]::Exists($nativeDir)) { throw "Undeclared native sources for $name" }
        foreach ($dep in $spec.requires.psbase.Keys) {
            if (!$pins.Contains($dep) -or $pins[$dep].version -cne $spec.requires[$dep]) { throw "$name requires $dep $($spec.requires[$dep])" }
        }
        "Verified $name $($spec.version)"
    }
    Test-MoiPluginSet $directory $pins.psbase.Keys $null
    # Retain only verified Scheme sources for offline go-to-definition.
    # Builds always read the pinned archives, never this editor cache.
    foreach ($name in $pins.psbase.Keys) {
        $pin = $pins[$name]
        if ($pin.source.StartsWith('sdk:')) { continue }
        $dest = "$root/build/editor-packages/$($pin.sha256.ToLowerInvariant())"
        if ([IO.Directory]::Exists($dest)) { continue }
        $stage = "$dest.$([guid]::NewGuid().ToString('N'))"
        $null = [IO.Directory]::CreateDirectory($stage)
        foreach ($part in "$name.sls",$name) {
            if (Test-Path -LiteralPath "$directory/$part") {
                Copy-Item -LiteralPath "$directory/$part" -Destination $stage -Recurse
            }
        }
        try { [IO.Directory]::Move($stage, $dest) }
        catch [IO.IOException] { if (![IO.Directory]::Exists($dest)) { throw } }
    }
}

# A project file doubles as the lock. Read the original JSON separately from
# Read-MoiProject, which expands paths for the build.
function Get-MoiArchivePin($project, $source, $digest) {
    if (!$source) { throw 'Specify a package name, ZIP or HTTPS URL.' }
    $github = $source -cmatch '^github:'
    if ($github) {
        $identity = $source.Split('/')[1]
        $source = Get-MoiGitHubSource $source
    }
    if ($source -match '^https://') {
        if (!$digest) { throw 'Specify --sha256 for an HTTPS package.' }
    } else {
        $path = [IO.Path]::GetFullPath($source, $PWD.Path)
        if (!(Test-Path -LiteralPath $path -PathType Leaf)) { throw "Missing library archive $path" }
        $source = [IO.Path]::GetRelativePath($project,$path).Replace('\','/')
        if (!$digest) { $digest = (Get-FileHash -LiteralPath $path).Hash }
    }
    $pin = [ordered]@{version='0.0.0';source=$source;sha256=$digest.ToLowerInvariant()}
    $spec = Read-MoiArchiveSpec $project $pin
    if ($github -and "$($spec.name)@$($spec.version)" -cne $identity) { throw "GitHub release does not match $identity" }
    $pin.version = $spec.version
    return @{name=$spec.name;pin=$pin}
}

function Set-MoiDependency($project, $operation, $source, $digest, $location, $platform, $devOnly=$false) {
    $file = Join-Path $project 'moi.json'
    $original = [IO.File]::ReadAllText($file)
    $null = Read-MoiProject $project
    $settings = $original | ConvertFrom-Json -AsHashtable
    if (!$settings.Contains('dependencies')) { $settings.dependencies = [ordered]@{} }
    $pins = $settings.dependencies
    if ($pins -isnot [Collections.IDictionary]) { throw 'Expected a dependency map' }
    $named = $source -cmatch '^[a-z][a-z0-9-]*(?:@[^/]+)?\z'
    $state = @{
        project=$project; pins=$pins; location=$location; platform=$platform
        selected=@{}; visiting=@{}; visited=@{}
        resolve=($operation -ne 'remove' -and ($named -or $location))
    }
    if ($operation -eq 'update' -and !$source) {
        if ($digest) { throw 'Specify a single package when using --sha256.' }
        $state.resolve = $true
        $state.index = Read-MoiRegistry $location
        $changed = $false
        foreach ($name in @($pins.psbase.Keys | Sort-Object)) {
            $old = $pins[$name]
            if ($old.indirect -or $old.version.Split('+')[0].Contains('-')) { continue }
            # Early SDK pins predate registry constraints. Only migrate those
            # if the index also identifies the original bundled release.
            if (!$old.constraints -and $old.source -cne "sdk:$name") { continue }
            # Require the old digest in this same index. Never switch publishers
            # just because a custom catalog happens to use a matching name.
            $found = $state.index.packages | Where-Object { $_.name -ceq $name -and $_.version -ceq $old.version }
            if (!$found -or (!$old.constraints -and $found.source -cne $old.source)) { continue }
            if ($found.sha256 -ne $old.sha256) { throw "Immutable release hash changed for $name $($old.version)" }
            $new = (Get-MoiRegistryPin $state $name $null).pin
            if ([semver]$new.version -le [semver]$old.version) { $state.selected.Remove($name); continue }
            if ($old.dev) { $new.dev = $true }
            $pins[$name] = $new
            $changed = $true
        }
        if (!$changed) { 'No eligible package updates'; return }
    } elseif ($operation -eq 'remove') {
        Test-MoiLibraryName $source
        if (!$pins.Contains($source)) { throw "No dependency named $source" }
        $pins.Remove($source)
    } else {
        $candidate = if ($named) { Get-MoiRegistryPin $state $source $digest }
                     else { Get-MoiArchivePin $project $source $digest }
        $name = $candidate.name
        if ($pins.Contains($name) -and $pins[$name].version -ceq $candidate.pin.version -and
            $pins[$name].sha256 -ne $candidate.pin.sha256) { throw "Immutable release hash changed for $name $($candidate.pin.version)" }
        if ($operation -eq 'add' -and $pins.Contains($name) -and !$pins[$name].indirect) { throw "Already pinned $name. Use moi update." }
        if ($operation -eq 'update' -and !$pins.Contains($name)) { throw "No dependency named $name. Use moi add." }
        if ($devOnly -or ($operation -eq 'update' -and $pins[$name].dev)) { $candidate.pin.dev = $true }
        $pins[$name] = $candidate.pin
    }
    $token = [guid]::NewGuid().ToString('N')
    $scratch = Join-Path $root "build/packages/$token"
    $temp = "$file.$token.tmp"
    try {
        Resolve-MoiDependencies $state
        Expand-MoiLibraries $project $pins $scratch $platform
        if ($platform) { Test-MoiPluginSet $scratch $pins.psbase.Keys $platform }
        if (!$pins.psbase.Count) { $settings.Remove('dependencies') }
        $json = ConvertTo-Json -InputObject $settings -Depth 32
        [IO.File]::WriteAllText($temp, $json + [char]10)
        if ([IO.File]::ReadAllText($file) -cne $original) { throw 'moi.json changed while resolving packages. Retry.' }
        [IO.File]::Move($temp,$file,$true)
        "Updated $file"
    } finally {
        [IO.File]::Delete($temp)
        if ((Test-Path -LiteralPath $scratch) -and
            (Resolve-Path -LiteralPath $scratch).Path -eq [IO.Path]::GetFullPath($scratch)) {
            Remove-Item -LiteralPath $scratch -Recurse -Force
        }
    }
}
