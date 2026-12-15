# Package Windows host binaries from a prepared, pinned Chez build. Start
# with the verified source tarball, never a developer's working SDK tree.
#Requires -Version 7.4
param([Parameter(Mandatory)][string]$SourceZip, [Parameter(Mandatory)][string]$Output)
$ErrorActionPreference = 'Stop'
$PSNativeCommandUseErrorActionPreference = $true
if (!$IsWindows -or [Runtime.InteropServices.RuntimeInformation]::ProcessArchitecture -ne 'X64') {
    throw 'Build the Windows toolchain on Windows x64.'
}
if ($env:MOI_CACHE -eq 'off') { throw 'Enable caching to prepare framework libraries.' }
$root = Split-Path $PSScriptRoot
. "$root/tools/clean.ps1"
Invoke-MoiScratch {
    param($stage)
    $payload = "$stage/payload"
    $null = [IO.Directory]::CreateDirectory($payload)
    [IO.Compression.ZipFile]::ExtractToDirectory((Resolve-Path $SourceZip).Path,"$stage/source")
    $source = @(Get-ChildItem "$stage/source" -Directory)
    if ($source.Count -ne 1 -or $source[0].Name -notmatch '^moi-\d+\.\d+\.\d+$') { throw 'Unexpected source layout' }
    $src = $source[0].FullName
    if (Test-Path "$src/build") { throw 'Expected a clean source release' }
    $sdk = if ($env:MOI_SDK) { $env:MOI_SDK } else { "$HOME/.moi/sdk" }
    $package = (Get-Content "$src/tools/packages.json" -Raw | ConvertFrom-Json) | Where-Object path -eq 'csv10.4.1'
    $tar = "$sdk/moi-cache/csv10.4.1.tar.gz"
    if ((Get-FileHash $tar).Hash -ne $package.sha) { throw 'Check the pinned Chez archive' }
    & tar -xf $tar -C $payload
    $chez = "$payload/csv10.4.1"
    if (![IO.File]::Exists("$chez/build.bat")) { throw 'Unexpected Chez archive' }
    $files = @('ta6nt/bin/ta6nt/scheme.exe','ta6nt/bin/ta6nt/petite.exe',
               'ta6nt/bin/ta6nt/csv1041.dll','ta6nt/bin/ta6nt/csv1041.lib',
               'xc-tarm64le/s/xpatch','xc-ta6le/s/xpatch')
    foreach ($dir in 'ta6nt/boot/ta6nt','boot/tarm64le','boot/ta6le') {
        foreach ($name in 'petite.boot','scheme.boot','equates.h','scheme.h','gc-ocd.inc','gc-oce.inc','gc-par.inc','heapcheck.inc') {
            $files += "$dir/$name"
        }
    }
    foreach ($file in $files) {
        $null = [IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName("$chez/$file"))
        [IO.File]::Copy("$sdk/csv10.4.1/$file","$chez/$file")
    }
    Copy-Item "$src/LICENSE" "$payload/LICENSE"
    foreach ($target in 'windows','arm64-v8a','x86_64') {
        & pwsh -NoProfile -File "$src/tools/moi.ps1" prepare --release --target $target
        $libs = "$src/build/cache/release-$target/libs"
        if (@(Get-ChildItem $libs -Directory).Count -lt 10) { throw "Missing $target framework objects" }
    }
    [IO.Directory]::Move("$src/build/cache","$payload/cache")
    $zip = [IO.Path]::GetFullPath($Output,$PWD.Path)
    $null = [IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($zip))
    [IO.Compression.ZipFile]::CreateFromDirectory($payload,$zip)
    Get-FileHash -LiteralPath $zip
}
