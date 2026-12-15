#Requires -Version 7.4
param([ValidateSet('windows','arm64-v8a','x86_64')][string]$Target='windows')
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot
$work = "$root/build/checks/assets-$([guid]::NewGuid().ToString('N'))"
$app = "$work/Reader"
function Invoke-AssetCli {
    & "$root/moi.ps1" @args
    if ($LASTEXITCODE) { throw "Failed $args" }
}
Invoke-AssetCli new $app
foreach ($pkg in 'shapes','unused') {
    $dir = "$work/$pkg"
    $null = [IO.Directory]::CreateDirectory("$dir/src")
    $null = [IO.Directory]::CreateDirectory("$dir/assets/ui")
    "(library ($pkg) (export caption) (import (chezscheme)) (define caption ""$pkg""))" | Set-Content "$dir/src/$pkg.sls"
    'Sample' | Set-Content "$dir/README.md"
    'Test' | Set-Content "$dir/LICENSE"
    '<svg width="8" height="8" xmlns="http://www.w3.org/2000/svg"><circle cx="4" cy="4" r="3"/></svg>' | Set-Content "$dir/assets/ui/dot.svg"
    [IO.File]::WriteAllBytes("$dir/assets/font.ttf",[byte[]](0,1,2,255))
    'private' | Set-Content "$dir/assets/ignored.txt"
    $spec = @{name=$pkg; version='0.1.0'; assets=@('ui/dot.svg','font.ttf')}
    $spec | ConvertTo-Json | Set-Content "$dir/moi-package.json"
    Invoke-AssetCli publish $dir --output $work
    Invoke-AssetCli add "$work/$pkg-0.1.0.zip" --project $app
}
foreach ($bad in '../outside.svg','a\bad.png','aux.ttf','bad.exe','x:bad.ttf','.hidden.svg','empty//x.svg') {
    $spec.assets = @($bad)
    $spec | ConvertTo-Json | Set-Content "$dir/moi-package.json"
    $msg = & "$root/moi.ps1" publish $dir --output $work 2>&1
    if (!$LASTEXITCODE -or ($msg -join ' ') -notmatch 'asset path|executable base') { throw "Invalid asset accepted $bad" }
}
[IO.File]::WriteAllText("$app/main.moi",'(import (shapes) (prefix (moi container) container/))
(container/run 0 (fn [m e] m) (fn [m] (container/label :page caption)))')
$config = Get-Content "$app/moi.json" -Raw | ConvertFrom-Json
Invoke-AssetCli build $app --release --target $Target
$ext = if ($Target -eq 'windows') { '*-windows-x64.zip' } else { "*-$Target*.apk" }
$archive = Get-ChildItem "$root/build/release/$($config.id)" -Filter $ext | Sort-Object LastWriteTime -Descending | Select-Object -First 1
$zip = [IO.Compression.ZipFile]::OpenRead($archive.FullName)
try {
    $entries = @($zip.Entries | Where-Object FullName -match '(^|/)content/packages/')
    if ($entries.Count -ne 2) { throw "Wrong packaged entries $($entries.FullName)" }
    foreach ($asset in 'ui/dot.svg','font.ttf') {
        $entry = $entries | Where-Object FullName -like "*content/packages/shapes/$asset"
        $stream = $entry.Open()
        try {
            if ((Get-FileHash -InputStream $stream).Hash -ne (Get-FileHash "$work/shapes/assets/$asset").Hash) {
                throw "Incorrect asset $asset"
            }
        } finally { $stream.Dispose() }
    }
} finally { $zip.Dispose() }
if ((Get-Content "$root/build/release-$Target/modules.txt") -notcontains 'images') { throw 'Missing image decoder' }
"Package assets OK on $Target"
