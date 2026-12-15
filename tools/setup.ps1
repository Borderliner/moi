#Requires -Version 7.0
param([ValidateSet('moi16k','moi30','moiarm')][string]$Emulator,
      [ValidateSet('all','host','windows','linux','macos','shaders')][string]$Profile = 'all')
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

foreach ($package in Get-MoiPackages $profileInfo.system $Emulator $Profile) {
    Install-MoiDependency $package
}
