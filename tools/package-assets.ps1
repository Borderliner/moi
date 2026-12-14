# Names stay portable across ZIP, Android assets and Windows filesystems.
function Test-MoiAssetPath($name) {
    if ($name -isnot [string] -or $name.Length -gt 144 -or
        $name -cnotmatch '^([a-z0-9][a-z0-9_-]*/)*[a-z0-9][a-z0-9_-]*\.(svg|png|gif|jpg|jpeg|webp|ttf|otf|woff2|json|txt|md|csv|wav|ogg|mp3|flac|bin)\z') {
        throw "Invalid package asset path $name"
    }
    foreach ($part in $name.Split('/')) { Test-MoiExecutable ($part.Split('.')[0]) }
}

function Test-MoiAssetList($spec) {
    if (!$spec.Contains('assets')) { return }
    if ($spec.assets -isnot [array] -or !$spec.assets.Count -or $spec.assets.Count -gt 512) {
        throw 'Declare assets as a nonempty array of file names.'
    }
    $seen = @{}
    foreach ($name in $spec.assets) {
        Test-MoiAssetPath $name
        if ($seen.Contains($name)) { throw "Duplicate package asset $name" }
        $seen[$name] = $true
    }
}

function Get-MoiAssetSources($directory,$spec) {
    foreach ($name in $spec.assets) {
        $path = $directory
        foreach ($part in "assets/$name".Split('/')) {
            $path = "$path/$part"
            $item = Get-Item -LiteralPath $path -Force -ErrorAction Stop
            if ($item.Name -cne $part -or $item.Attributes -band [IO.FileAttributes]::ReparsePoint) {
                throw "Linked or incorrectly cased package asset $path"
            }
        }
        if ($item.PSIsContainer) { throw "Expected asset file $path" }
        "assets/$name"
    }
}

function Get-MoiActiveAssets($work,$libraryDir) {
    if (!$libraryDir) { return }
    foreach ($line in Get-Content -LiteralPath "$work/modules.txt") {
        if (!$line.StartsWith('assets:')) { continue }
        $package = $line.Substring(7)
        Test-MoiLibraryName $package
        $spec = Read-MoiLibraryManifest ([IO.File]::ReadAllText("$libraryDir/$package.moi-package.json"))
        foreach ($name in $spec.assets) { "$package/$name" }
    }
}

function Copy-MoiPackageAssets($directory,$work,$libraryDir) {
    foreach ($name in Get-MoiActiveAssets $work $libraryDir) {
        $dest = "$directory/packages/$name"
        if ([IO.File]::Exists($dest)) { throw "Conflicting package asset packages/$name" }
        $null = [IO.Directory]::CreateDirectory((Split-Path $dest))
        [IO.File]::Copy("$libraryDir/.assets/$name",$dest)
        "content/packages/$name"
    }
}
