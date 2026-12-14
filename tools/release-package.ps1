#Requires -Version 7.4
# Export a signed tag instead of publishing files from the working directory.
[CmdletBinding()]
param([Parameter(Mandatory)][string]$Path, [Parameter(Mandatory)][string]$Repository,
      [Parameter(Mandatory)][string]$Version, [switch]$Publish)

$ErrorActionPreference = 'Stop'
$PSNativeCommandUseErrorActionPreference = $true
$root = Split-Path $PSScriptRoot
. "$PSScriptRoot/project.ps1"
. "$PSScriptRoot/libraries.ps1"
Test-MoiVersion $Version
if ($Repository -cnotmatch '^[A-Za-z0-9][A-Za-z0-9-]*/([a-z][a-z0-9-]*)$') { throw 'Expected owner/package' }
$name = $Repository.Split('/')[1]
Test-MoiLibraryName $name
$tag = "v$Version"
$work = "$root/build/publish/$([guid]::NewGuid().ToString('N'))"
$null = [IO.Directory]::CreateDirectory($work)
git -C $Path verify-tag $tag
git -C $Path archive --format=zip --output="$work/source.zip" "refs/tags/$tag"
[IO.Compression.ZipFile]::ExtractToDirectory("$work/source.zip","$work/src")
$spec = Read-MoiLibraryManifest ([IO.File]::ReadAllText("$work/src/moi-package.json"))
if ($spec.name -cne $name -or $spec.version -cne $Version) { throw 'Signed tag and package identity differ' }
New-MoiLibrary "$work/src" -Publish -Destination $work
$archive = "$work/$name-$Version.zip"
$checksum = "$archive.sha256"
if (!$Publish) { return }

$remote = gh api "repos/$Repository/git/ref/tags/$tag" --jq .object.sha
if (!$remote -or $remote -ne (git -C $Path rev-parse "refs/tags/$tag")) { throw 'Push the matching signed tag first.' }
$hash = (Get-FileHash $archive).Hash.ToLowerInvariant()
gpg --armor --detach-sign --output "$checksum.asc" $checksum
gpg --verify "$checksum.asc" $checksum
$artifacts = @($archive,$checksum,"$checksum.asc")
$flags = @()
if ($Version.Split('+')[0].Contains('-')) { $flags += '--prerelease' }
$notes = "Read the documentation and examples at https://github.com/$Repository/blob/$tag/README.md"
gh release create $tag -R $Repository --verify-tag --draft --title "$name $Version" --notes $notes @flags @artifacts
function Test-Upload([bool]$draft) {
    $release = gh release view $tag -R $Repository --json assets,isDraft,tagName,isPrerelease | ConvertFrom-Json
    if ($release.tagName -cne $tag -or $release.isDraft -ne $draft -or $release.assets.Count -ne 3 -or
        $release.isPrerelease -ne [bool]$flags.Count) { throw 'Unexpected release state' }
    foreach ($file in $artifacts) {
        $asset = @($release.assets | Where-Object name -CEQ (Split-Path $file -Leaf))
        if ($asset.Count -ne 1 -or $asset[0].state -ne 'uploaded' -or
            $asset[0].digest -ne "sha256:$((Get-FileHash $file).Hash)") { throw "Upload mismatch for $file" }
    }
}
Test-Upload $true
gh release edit $tag -R $Repository --draft=false
Test-Upload $false
"Verified github:$Repository@$Version --sha256 $hash"
