# An index is read only for discovery and explicit dependency edits. A build
# always uses the complete pins in moi.json, even when a registry is configured.
function Test-MoiRegistryUrl($url) {
    $uri = $null
    if ($url -isnot [string] -or $url -cnotmatch '^https://[^\s\\]+\z' -or
        ![uri]::TryCreate($url,[UriKind]::Absolute,[ref]$uri) -or !$uri.Host -or $uri.UserInfo -or $uri.Fragment) {
        throw 'Registry URLs must use HTTPS without credentials or fragments.'
    }
}

function Test-MoiBounds($sdkRange, $targets) {
    Test-MoiMap $sdkRange @('min','before') 'SDK range'
    foreach ($v in $sdkRange.min,$sdkRange.before) {
        Test-MoiVersion $v
        if ($v -notmatch '^\d+\.\d+\.\d+\z') { throw 'SDK bounds require three numeric components.' }
    }
    if ([version]$sdkRange.min -ge [version]$sdkRange.before) { throw 'Empty SDK range' }
    if ($targets -isnot [array] -or !$targets.Count) { throw 'Expected a nonempty target array' }
    $seen = @{}
    foreach ($target in $targets) {
        if ($target -isnot [string] -or $target -cnotin 'windows-x64','linux-x64','macos-arm64','macos-x64','android-x86_64','android-arm64-v8a' -or $seen.Contains($target)) {
            throw "Invalid or duplicate package target $target"
        }
        $seen[$target] = $true
    }
}

function Get-MoiSdkVersion {
    if (!$script:moiSdkVersion) {
        $script:moiSdkVersion = [version][regex]::Match([IO.File]::ReadAllText("$root/android/app/build.gradle"),"versionName '([^']+)'").Groups[1].Value
    }
    return $script:moiSdkVersion
}

function Test-MoiCompatible($entry,$platform) {
    $v = Get-MoiSdkVersion
    return ($v -ge [version]$entry.sdk.min -and $v -lt [version]$entry.sdk.before -and
            (!$platform -or $platform -cin $entry.targets))
}

function Read-MoiRegistry($location) {
    if (!$location) { $location = "$root/packages/registry-v1.json" }
    $remote = $location -match '^https://'
    if ($remote) {
        Test-MoiRegistryUrl $location
        $client = [Net.Http.HttpClient]::new()
        try {
            $client.MaxResponseContentBufferSize = 4MB
            $bytes = $client.GetByteArrayAsync([uri]$location).GetAwaiter().GetResult()
        } finally { $client.Dispose() }
    } else {
        $location = [IO.Path]::GetFullPath($location,$PWD.Path)
        if (![IO.File]::Exists($location)) { throw "Registry file not found at $location" }
        if ((Get-Item -LiteralPath $location).Length -gt 4MB) { throw 'Registry limit is 4 MiB' }
        $bytes = [IO.File]::ReadAllBytes($location)
    }
    $index = [Text.UTF8Encoding]::new($false,$true).GetString($bytes).TrimStart([char]0xfeff) |
        ConvertFrom-Json -AsHashtable -NoEnumerate -Depth 16
    Test-MoiMap $index @('schema','packages') 'registry'
    if ($index.schema -isnot [long] -or $index.schema -ne 1 -or $index.packages -isnot [array]) {
        throw 'Expected registry schema 1 with a packages array.'
    }
    $seen = [Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
    foreach ($item in $index.packages) {
        Test-MoiMap $item @('name','version','summary','source','sha256','license','documentation','repository','sdk','targets','requires') 'registry entry'
        Test-MoiLibraryName $item.name
        Test-MoiVersion $item.version
        $key = "$($item.name)@$($item.version)"
        if (!$seen.Add($key)) { throw "Duplicate registry release $key" }
        foreach ($field in 'summary','license') {
            if ($item[$field] -isnot [string] -or [string]::IsNullOrWhiteSpace($item[$field]) -or
                $item[$field] -match '[\p{Cc}\p{Cf}]' -or $item[$field].Length -gt 512) { throw "Invalid $field for $key" }
        }
        Test-MoiRegistryUrl $item.documentation
        Test-MoiRegistryUrl $item.repository
        Test-MoiBounds $item.sdk $item.targets
        if ($item.requires -isnot [Collections.IDictionary]) { throw "Missing requires map for $key" }
        foreach ($child in $item.requires.psbase.Keys) {
            Test-MoiLibraryName $child
            Test-MoiVersion $item.requires[$child]
        }
        if ($item.sha256 -isnot [string] -or $item.sha256 -cnotmatch '^[a-f0-9]{64}\z' -or $item.source -isnot [string]) {
            throw "Invalid source or SHA-256 for $key"
        }
        if ($item.source -cmatch '^https://') {
            Test-MoiRegistryUrl $item.source
        } elseif ($item.source -cne "sdk:$($item.name)") {
            if ($remote -or $item.source -cne "$($item.name)-$($item.version).zip") {
                throw "Use HTTPS or a matching SDK source for $key. Local registries can also reference adjacent package ZIPs."
            }
            $item.source = Join-Path (Split-Path $location) $item.source
        }
    }
    return $index
}

function Find-MoiRelease($index, $query, $platform) {
    $parts = $query.Split('@',2)
    Test-MoiLibraryName $parts[0]
    if ($parts.Count -eq 2) { Test-MoiVersion $parts[1] }
    $found = $index.packages | Where-Object {
        $_.name -ceq $parts[0] -and (Test-MoiCompatible $_ $platform) -and
        (($parts.Count -eq 2 -and $_.version -ceq $parts[1]) -or
         ($parts.Count -eq 1 -and $_.version -cmatch '^\d+\.\d+\.\d+(?:\+.*)?\z'))
    } | Sort-Object @{Expression={ [semver]$_.version };Descending=$true},version | Select-Object -First 1
    if (!$found) {
        throw "No compatible release for $query with moi $(Get-MoiSdkVersion) $platform. Check the registry, version and target."
    }
    return $found
}

function Show-MoiRegistry($action,$query,$location,$platform,[bool]$json) {
    $index = Read-MoiRegistry $location
    if ($action -eq 'info') {
        if (!$query) { throw 'Use moi info name or name@version.' }
        $item = Find-MoiRelease $index $query $platform
        if ($json) { ConvertTo-Json -InputObject $item -Depth 8; return }
        "$($item.name)@$($item.version)  $($item.summary)"
        "moi >= $($item.sdk.min) and < $($item.sdk.before)  |  $($item.targets -join ', ')"
        "License  $($item.license)"
        "Docs     $($item.documentation)"
        "Source   $($item.repository)"
        "Package  $($item.source)"
        "SHA-256  $($item.sha256)"
        foreach ($name in $item.requires.psbase.Keys) { "Requires $name@$($item.requires[$name])" }
    } else {
        $items = @($index.packages | Where-Object {
            (Test-MoiCompatible $_ $platform) -and
            (!$query -or "$($_.name) $($_.version) $($_.summary)".Contains($query,[StringComparison]::OrdinalIgnoreCase))
        } | Sort-Object name,@{Expression={ [semver]$_.version };Descending=$true})
        if ($json) { ConvertTo-Json -InputObject $items -Depth 8; return }
        if (!$items.Count) { 'No matching packages.' }
        foreach ($item in $items) { "$($item.name)@$($item.version)  $($item.summary)" }
    }
}
