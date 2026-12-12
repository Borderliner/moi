#Requires -Version 7.0
param([ValidateSet('moi16k','moi30','moiarm')][string]$Emulator)
$ErrorActionPreference = 'Stop'
$sdk = if ($env:MOI_SDK) { [IO.Path]::GetFullPath($env:MOI_SDK, $PWD.Path) } else { "$HOME/Lab/SDK" }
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
        & curl.exe --fail --location --retry 3 --output $inputFile $package.url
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
        $flags = @()
        if ($package.strip) { $flags = @('--strip-components','1') }
        & tar.exe -xf $archive -C $stage @flags
        if ($LASTEXITCODE) { throw "Extraction failed for $archive" }
        $null = [IO.Directory]::CreateDirectory((Split-Path $target))
        [IO.Directory]::Move($stage, $target)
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

foreach ($package in (Get-Content "$PSScriptRoot/packages.json" -Raw | ConvertFrom-Json)) {
    if ($Emulator) {
        if ($package.group -notin @('emulator', $Emulator)) { continue }
    } elseif ($package.group) { continue }
    Install-MoiDependency $package
}
