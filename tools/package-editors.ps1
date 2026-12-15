#Requires -Version 7.4
# Stage from an allowlist so local SDK paths and generated code stay private.
param([switch]$Checkout)
$ErrorActionPreference = 'Stop'
$PSNativeCommandUseErrorActionPreference = $true
$root = Split-Path $PSScriptRoot
$vs = "$root/editors/vscode"
$version = (Get-Content "$vs/package.json" -Raw | ConvertFrom-Json).version
$work = "$root/build/editors/$([guid]::NewGuid().ToString('N'))"
$null = [IO.Directory]::CreateDirectory($work)
. "$root/tools/clean.ps1"
Invoke-MoiScratch {
    param($scratch)
    $code = "$scratch/vscode"
    $null = [IO.Directory]::CreateDirectory($code)
    foreach ($file in 'package.json','package-lock.json','extension.js','language-configuration.json',
                      'moi.tmLanguage.json','README.md','.vscodeignore') {
        Copy-Item -LiteralPath "$vs/$file" -Destination $code
    }
    Copy-Item -LiteralPath "$root/LICENSE","$root/assets/moi.png" -Destination $code
    $suffix = ''
    if ($Checkout) {
        $suffix = '-local'
        $sdk = if ($env:MOI_SDK) { [IO.Path]::GetFullPath($env:MOI_SDK) } else { "$HOME/.moi/sdk" }
        @{cli="$root/tools/moi.ps1";sdk=$sdk} | ConvertTo-Json | Set-Content "$code/local.json"
    }
    $vsix = "$work/moi-language-$version$suffix.vsix"
    Push-Location $code
    try {
        npm ci --no-audit --no-fund --ignore-scripts
        vsce package --out $vsix
    } finally { Pop-Location }
    $archive = [IO.Compression.ZipFile]::OpenRead($vsix)
    try {
        if (!$archive.GetEntry('extension/extension.js') -or
            !$archive.GetEntry('extension/node_modules/vscode-languageclient/node.js') -or
            ([bool]$archive.GetEntry('extension/local.json') -ne [bool]$Checkout)) {
            throw 'Incorrect VSIX contents'
        }
    } finally { $archive.Dispose() }
    "VS Code package $vsix"
    if ($Checkout) { return }
    $zed = "$scratch/moi-zed-$version"
    $archivePath = "$work/moi-zed-$version.zip"
    $null = [IO.Directory]::CreateDirectory($zed)
    foreach ($file in 'extension.toml','Cargo.toml','Cargo.lock','README.md','src','languages') {
        Copy-Item -LiteralPath "$root/editors/zed/$file" -Destination $zed -Recurse
    }
    Copy-Item -LiteralPath "$root/LICENSE" -Destination $zed
    if ((Get-Content "$zed/extension.toml") -notcontains "version = `"$version`"") { throw 'Zed version mismatch' }
    [IO.Compression.ZipFile]::CreateFromDirectory($zed, $archivePath, 'Optimal', $true)
    "Zed development extension $archivePath"
}
