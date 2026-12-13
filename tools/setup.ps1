#Requires -Version 7.0
param([ValidateSet('moi16k','moi30','moiarm')][string]$Emulator,
      [ValidateSet('windows','android')][string]$Cinema)
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot/host.ps1"
$profileInfo = Get-MoiHostProfile
if ($Emulator -and !$IsWindows) { throw 'The optional emulator profiles require Windows.' }
$curl = if ($IsWindows) { 'curl.exe' } else { 'curl' }
$sdk = if ($env:MOI_SDK) { [IO.Path]::GetFullPath($env:MOI_SDK, $PWD.Path) } else { "$HOME/.moi/sdk" }
$cache = Join-Path $sdk 'moi-cache'
$null = [IO.Directory]::CreateDirectory($cache)

function Install-MoiDependency($package) {
    $target = Join-Path $sdk $package.path
    if (Test-Path -LiteralPath $target -PathType Container) {
        "Keeping $target"
        return
    }
    $archive = Join-Path $cache ([IO.Path]::GetFileName($package.url))
    $inputFile = $archive
    if (!(Test-Path -LiteralPath $archive)) {
        $inputFile = "$archive.partial"
        & $curl --fail --location --retry 3 --output $inputFile $package.url
        if ($LASTEXITCODE) { throw "Download failed for $($package.url)" }
    }
    # Android publishes SHA-1 for these pinned repository packages.
    $algorithm = if ($package.sha.Length -eq 40) { 'SHA1' } else { 'SHA256' }
    if ((Get-FileHash -LiteralPath $inputFile -Algorithm $algorithm).Hash -ne $package.sha) {
        throw "Checksum mismatch for $inputFile. Stopping before extraction."
    }
    if ($inputFile -ne $archive) { [IO.File]::Move($inputFile, $archive) }
    $stage = Join-Path $cache ([guid]::NewGuid().ToString('N'))
    $null = [IO.Directory]::CreateDirectory($stage)
    try {
        if (!$IsWindows -and ($archive.EndsWith('.zip') -or $archive.EndsWith('.aar'))) {
            & unzip -q $archive -d $stage
        } else {
            & tar -xf $archive -C $stage
        }
        if ($LASTEXITCODE) { throw "Extraction failed for $archive" }
        $folder = $stage
        if ($package.strip) {
            $entries = @(Get-ChildItem -LiteralPath $stage -Force | Where-Object Name -ne '__MACOSX')
            if ($entries.Count -ne 1 -or !$entries[0].PSIsContainer) { throw "Unexpected layout in $archive" }
            $folder = $entries[0].FullName
        }
        $null = [IO.Directory]::CreateDirectory((Split-Path $target))
        [IO.Directory]::Move($folder, $target)
        "Installed $target"
    } finally {
        if (Test-Path -LiteralPath $stage) {
            $actual = (Resolve-Path -LiteralPath $stage).Path
            if ((Split-Path $actual) -eq (Resolve-Path -LiteralPath $cache).Path -and
                (Split-Path $actual -Leaf) -match '^[a-f0-9]{32}$') {
                Remove-Item -LiteralPath $actual -Recurse -Force
            }
        }
    }
}

# Media codecs are optional and installed only for (moi cinema) projects.
if ($Cinema) {
    Install-MoiDependency @{
        path='mpv-0.41.0'; strip=$true
        url='https://github.com/mpv-player/mpv/archive/refs/tags/v0.41.0.zip'
        sha='7a37ded4ae1655528525c008736e3abd2f0f360e94140107d62185d056a20c46'
    }
    if ($Cinema -eq 'windows') {
        Install-MoiDependency @{
            path='mpv-windows-20261210'; strip=$false
            url='https://github.com/shinchiro/mpv-winbuild-cmake/releases/download/20261210/mpv-dev-x86_64-20261210-git-afd386480c.7z'
            sha='9f7cb0c52e4e1297aa5ab2e33fe59273b81646a8d93b9361042d8d4c875d3af5'
        }
    } else {
        $hashes = @{
            'arm64-v8a'='eb39891cf973fced3d84a418fa6ac8c95104add122a9e7048bcdf4b27cf01b12'
            'x86_64'='0ae4ddc84dbe4e37992e27440b8411458fa4a986780bd93456fd96a6a2f26ce9'
        }
        foreach ($abi in $hashes.Keys) {
            Install-MoiDependency @{
                path="libmpvkt-0.3.0-$abi"; strip=$false
                url="https://github.com/yuroyami/libmpv-kotlin-multiplatform/releases/download/v0.3.0/libmpvkt-natives-$abi.zip"
                sha=$hashes[$abi]
            }
        }
    }
    return
}

foreach ($package in Get-MoiPackages $profileInfo.system $Emulator) {
    Install-MoiDependency $package
}
