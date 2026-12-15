#Requires -Version 7.4
param([ValidateSet('windows','arm64-v8a','x86_64')][string]$Target = 'windows')
# Reuse the same native build directory across changes in Scheme imports.
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot
$project = "$root/build/checks/devices-$([guid]::NewGuid().ToString('N'))"
$null = [IO.Directory]::CreateDirectory($project)
$id = 'org.moi.probe.devices'
@{id=$id;name='Devices';executable='Devices';version='0.1.0';versionCode=1} |
    ConvertTo-Json | Set-Content -LiteralPath "$project/moi.json"
$desktop = $Target -eq 'windows'
$env:MOI_KEY_ALIAS = $env:MOI_KEYSTORE = $env:MOI_STORE_PASSWORD = $env:MOI_KEY_PASSWORD = $null
foreach ($module in 'camera','gamepad','neither') {
    $import = if ($module -ne 'neither') { "(prefix (moi $module) $module/)" } else { '' }
    @"
(import (prefix (moi container) container/) $import)
(container/run 0 (fn [model event] model) (fn [model] (container/label :title "Probe")))
"@ | Set-Content -LiteralPath "$project/main.moi"
    & pwsh -NoLogo -NoProfile -File "$root/moi.ps1" build $project --target $Target --release
    if ($LASTEXITCODE) { throw "Cannot build $module for $Target" }
    $name = if ($desktop) { 'Devices-0.1.0-windows-x64.zip' } else { "$id-0.1.0-$Target-unsigned.apk" }
    $path = "$root/build/release/$id/$name"
    $bundle = [IO.Compression.ZipFile]::OpenRead($path)
    try {
        $binary = if ($desktop) { 'Devices.exe' } else { "lib/$Target/libmain.so" }
        $inputStream = $bundle.GetEntry($binary).Open()
        $bytes = [IO.MemoryStream]::new()
        try {
            $inputStream.CopyTo($bytes)
            $symbols = [Text.Encoding]::ASCII.GetString($bytes.ToArray())
        } finally { $inputStream.Dispose(); $bytes.Dispose() }
        if ($symbols.Contains('moi_camera_count') -ne ($module -eq 'camera') -or
            $symbols.Contains('moi_pad_count') -ne ($module -eq 'gamepad') -or
            !$symbols.Contains('moi_clipboard_read')) { throw "Incorrect native selection for $module" }
    } finally { $bundle.Dispose() }
    if (!$desktop) {
        $sdk = if ($env:MOI_SDK) { $env:MOI_SDK } else { "$HOME/.moi/sdk" }
        $permissions = & "$sdk/android/build-tools/35.0.0/aapt2" dump permissions $path
        if ($LASTEXITCODE -or [bool]($permissions -match 'android\.permission\.CAMERA') -ne ($module -eq 'camera')) {
            throw "Incorrect camera permission for $module"
        }
    }
    "PASS $Target release with $module"
}
