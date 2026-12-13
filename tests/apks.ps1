#Requires -Version 7.0
param([string]$ApkDir = (Join-Path (Split-Path $PSScriptRoot) 'build'), [switch]$Legacy)
$ErrorActionPreference = 'Stop'
$sdk = if ($env:MOI_SDK) { $env:MOI_SDK } else { "$HOME/.moi/sdk" }
$tools = Join-Path $sdk 'android/build-tools/35.0.0'
$env:JAVA_HOME = Join-Path $sdk 'jdk17.0.21_1'
if ($IsMacOS) { $env:JAVA_HOME += '/Contents/Home' }
$signer = if ($IsWindows) { "$tools/apksigner.bat" } else { "$tools/apksigner" }

function Test-MoiElf([IO.Compression.ZipArchiveEntry]$Entry, [int]$Machine) {
    $stream = $Entry.Open()
    $memory = [IO.MemoryStream]::new()
    try {
        $stream.CopyTo($memory)
        $bytes = $memory.ToArray()
    } finally {
        $stream.Dispose()
        $memory.Dispose()
    }
    # ELF64 little-endian. Require a valid program header table before
    # looking up any PT_LOAD offsets, addresses or segment alignments.
    if ($bytes.Length -lt 64 -or [BitConverter]::ToUInt32($bytes, 0) -ne 0x464c457f -or
        $bytes[4] -ne 2 -or $bytes[5] -ne 1 -or [BitConverter]::ToUInt16($bytes, 18) -ne $Machine) {
        throw "Unexpected ELF machine or encoding in $($Entry.FullName)"
    }
    $offset = [BitConverter]::ToUInt64($bytes, 32)
    $stride = [int][BitConverter]::ToUInt16($bytes, 54)
    $count = [int][BitConverter]::ToUInt16($bytes, 56)
    if ($stride -lt 56 -or $offset -gt $bytes.Length -or $offset + [long]$stride * $count -gt $bytes.Length) {
        throw "Invalid ELF header table in $($Entry.FullName)"
    }
    $loads = 0
    for ($i = 0; $i -lt $count; $i++) {
        $at = [int]$offset + $stride * $i
        if ([BitConverter]::ToUInt32($bytes, $at) -ne 1) { continue }
        $file = [BitConverter]::ToUInt64($bytes, $at + 8)
        $address = [BitConverter]::ToUInt64($bytes, $at + 16)
        $alignment = [BitConverter]::ToUInt64($bytes, $at + 48)
        if ($alignment -lt 16384 -or $file % 16384 -ne $address % 16384) {
            throw "LOAD segment in $($Entry.FullName) does not support 16 KiB pages"
        }
        $loads++
    }
    if (!$loads) { throw "No LOAD segments in $($Entry.FullName)" }
    "16 KiB aligned $($Entry.FullName)"
}

foreach ($abi in 'arm64-v8a','x86_64') {
    $name = if ($Legacy) { "moi-legacy-$abi.apk" } else { "moi-$abi.apk" }
    $apk = (Resolve-Path -LiteralPath (Join-Path $ApkDir $name)).Path
    & $signer verify $apk
    if ($LASTEXITCODE) { throw "Invalid signature on $apk" }
    & "$tools/zipalign" -c -P 16 4 $apk
    if ($LASTEXITCODE) { throw "Incorrect ZIP alignment on $apk" }
    $metadata = & "$tools/aapt2" dump permissions $apk
    if ($LASTEXITCODE -or $metadata -cnotcontains 'package: org.moi.scheme' -or
        $metadata -match 'ACTIVITY_RECOGNITION|android.permission.(CAMERA|INTERNET)') {
        throw "Unexpected demo package or permissions in $apk"
    }
    $bundle = [IO.Compression.ZipFile]::OpenRead($apk)
    try {
        foreach ($file in "lib/$abi/libmain.so","lib/$abi/libSDL3.so",'assets/app.boot','assets/petite.boot') {
            if (!$bundle.GetEntry($file).Length) { throw "Missing or empty $file in $apk" }
        }
        foreach ($entry in $bundle.Entries) {
            if (!$entry.FullName.EndsWith('.so')) { continue }
            if (!$entry.FullName.StartsWith("lib/$abi/")) { throw "Unexpected ABI in $($entry.FullName)" }
            Test-MoiElf $entry $(if ($abi -eq 'arm64-v8a') { 183 } else { 62 })
        }
    } finally {
        $bundle.Dispose()
    }
    "PASS $name $((Get-Item -LiteralPath $apk).Length) $((Get-FileHash -LiteralPath $apk).Hash.ToLowerInvariant())"
}
