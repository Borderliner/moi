#Requires -Version 7.4
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot
$dir = "$root/build/checks/author $([guid]::NewGuid().ToString('N'))"
$null = [IO.Directory]::CreateDirectory($dir)
function Invoke-AuthorCli {
    & "$root/moi.ps1" @args
    if ($LASTEXITCODE) { throw "Failed $args" }
}
function Reject-AuthorCli($pattern) {
    $msg = & "$root/moi.ps1" @args 2>&1
    if (!$LASTEXITCODE -or ($msg -join ' ') -notmatch $pattern) { throw "Expected $pattern, got $msg" }
}
$env:MOI_SDK = "$dir/sdk"
$cache = "$env:MOI_SDK/moi-cache/libraries"
$null = [IO.Directory]::CreateDirectory($cache)
Invoke-AuthorCli new "$dir/Test"
foreach ($kind in 'scheme','ui','native') {
    $name = "hello-$kind"
    $pkg = "$dir/$name"
    $file = "$name-0.1.0.zip"
    $zip = "$dir/out/$file"
    Invoke-AuthorCli new $pkg --kind $kind
    Reject-AuthorCli 'Already exists' new $pkg --kind $kind
    Reject-AuthorCli 'placeholder' publish $pkg --output "$dir/out"
    'Test license' | Set-Content "$pkg/LICENSE"
    'private' | Set-Content "$pkg/ignored.txt"
    Invoke-AuthorCli publish $pkg --output "$dir/out"
    (Get-Item "$pkg/LICENSE").LastWriteTime = [datetime]'2020-03-04'
    Invoke-AuthorCli publish $pkg --output "$dir/out"
    $hash = (Get-FileHash $zip).Hash.ToLowerInvariant()
    if ([IO.File]::ReadAllText("$zip.sha256").Trim() -cne "$hash  $file") { throw 'Incorrect digest' }
    $archive = [IO.Compression.ZipFile]::OpenRead($zip)
    try {
        foreach ($member in 'README.md','LICENSE','moi-package.json',"src/$name.sls") {
            if (!$archive.GetEntry($member)) { throw "Missing $member" }
        }
        if ($archive.GetEntry('ignored.txt') -or ($kind -eq 'native') -ne [bool]$archive.GetEntry('native/plugin.c')) {
            throw 'Unexpected publication contents'
        }
    } finally { $archive.Dispose() }
    'Change' | Add-Content "$pkg/README.md"
    Reject-AuthorCli 'Different archive' publish $pkg --output "$dir/out"
    if ($kind -eq 'scheme') {
        Invoke-AuthorCli add $zip --project "$dir/Test"
    } else {
        Copy-Item $zip "$cache/$hash.zip"
        $https = "https://github.com/owner/$name/releases/download/v0.1.0/$file"
        $url = if ($kind -eq 'ui') { $https } else { "github:owner/$name@0.1.0" }
        Reject-AuthorCli 'sha256' add $url --project "$dir/Test"
        Reject-AuthorCli 'does not match' add "github:owner/$name@1.2.3" --project "$dir/Test" --sha256 $hash
        Invoke-AuthorCli add $url --project "$dir/Test" --sha256 $hash
        $meta = Get-Content "$dir/Test/moi.json" -Raw | ConvertFrom-Json
        if ($meta.dependencies.$name.source -cne $https) { throw 'Unexpected pin source' }
    }
}
Invoke-AuthorCli deps "$dir/Test"
'PASS templates, reproducible archives, immutable outputs, GitHub identities, offline HTTPS and local installation'
