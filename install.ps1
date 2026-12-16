& {
    $ErrorActionPreference = 'Stop'
    $ProgressPreference = 'SilentlyContinue'
    $version = $env:MOI_VERSION
    if (!$version) {
        $latest = Invoke-RestMethod -Uri 'https://api.github.com/repos/moi-meta/moi/releases/latest'
        if ($latest.tag_name -notmatch '^v(\d+\.\d+\.\d+)\z') { throw 'Expected a stable moi release.' }
        $version = $Matches[1]
    }
    if ($version -notmatch '^(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\z') { throw 'Set MOI_VERSION to a stable version such as 0.33.0.' }
    $release = "https://github.com/moi-meta/moi/releases/download/v$version"
    if ($env:OS -ne 'Windows_NT') { throw 'Use install.sh on Unix.' }
    $sdk = if ($env:MOI_SDK) { $env:MOI_SDK } else { "$HOME/.moi/sdk" }
    $sdk = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($sdk)
    $base = Join-Path $sdk 'moi'
    $dest = Join-Path $base $version
    $bin = Join-Path $HOME '.moi/bin'
    $launcher = Join-Path $bin 'moi.cmd'
    $stage = Join-Path $base ([guid]::NewGuid().ToString('N'))
    if ($env:PROCESSOR_ARCHITECTURE -ne 'AMD64') { throw 'Use an x64 PowerShell session.' }
    if ((Test-Path -LiteralPath $launcher) -and
        ((Get-Item -LiteralPath $launcher -Force).LinkType -or
        !(Select-String -LiteralPath $launcher -SimpleMatch 'moi SDK launcher' -Quiet))) {
        throw "An unrelated launcher already exists at $launcher."
    }
    function Get-MoiArchive($url, $name, $sha) {
        $file = Join-Path $stage $name
        Write-Host "Downloading $name"
        Invoke-WebRequest -UseBasicParsing -Uri $url -OutFile $file
        $stream = [IO.File]::OpenRead($file)
        $hash = [Security.Cryptography.SHA256]::Create()
        try { $actual = [BitConverter]::ToString($hash.ComputeHash($stream)).Replace('-', '') }
        finally { $stream.Dispose(); $hash.Dispose() }
        if ($actual -ne $sha) {
            throw "Checksum mismatch for $name"
        }
        [IO.Compression.ZipFile]::ExtractToDirectory($file, (Join-Path $stage "$name.dir"))
    }

    $oldSdk = $env:MOI_SDK
    $oldPath = $env:PATH
    $null = [IO.Directory]::CreateDirectory($stage)
    try {
        if ($PSVersionTable.PSVersion.Major -lt 6) { Add-Type -AssemblyName System.IO.Compression.FileSystem }
        $manifest = Join-Path $stage 'SHA256SUMS.txt'
        Invoke-WebRequest -UseBasicParsing -Uri "$release/SHA256SUMS.txt" -OutFile $manifest
        $digest = [regex]::Match([IO.File]::ReadAllText($manifest), '(?m)^([a-fA-F0-9]{64})  moi-source\.zip\r?$')
        if (!$digest.Success) { throw 'Missing moi-source.zip checksum in the release manifest.' }
        $sha = $digest.Groups[1].Value
        $framework = $dest
        if (Test-Path -LiteralPath $dest) {
            if ((Get-Item -LiteralPath $dest -Force).LinkType -or !(Test-Path -LiteralPath "$dest/tools/moi.ss") -or
                !(Test-Path -LiteralPath "$dest/.source-sha256") -or
                [IO.File]::ReadAllText("$dest/.source-sha256") -ne $sha) {
                throw "Leaving the unrecognized installation at $dest untouched."
            }
        } else {
            Get-MoiArchive "$release/moi-source.zip" 'moi-source.zip' $sha
            $source = "$stage/moi-source.zip.dir/moi-$version"
            if (!(Test-Path -LiteralPath "$source/tools/moi.ss")) { throw 'Unexpected SDK archive layout.' }
            [IO.File]::WriteAllText("$source/.source-sha256", $sha)
            $framework = $source
        }
        $env:MOI_SDK = $sdk
        $binary = [regex]::Match([IO.File]::ReadAllText($manifest), '(?m)^([a-fA-F0-9]{64})  moi-sdk-windows-x64\.zip\r?$')
        $bridge = if ([IO.File]::ReadAllText("$framework/moi.cmd").Contains('moi-host-3.dll')) { 'moi-host-3.dll' } else { 'moi-host-2.dll' }
        $chezBin = 'csv10.4.1/ta6nt/bin/ta6nt'
        $upgrade = (Test-Path -LiteralPath "$sdk/$chezBin/scheme.exe") -and !(Test-Path -LiteralPath "$sdk/$chezBin/$bridge")
        if ($binary.Success -and $env:MOI_FROM_SOURCE -ne '1' -and
            ($upgrade -or !(Test-Path -LiteralPath "$sdk/csv10.4.1"))) {
            Get-MoiArchive "$release/moi-sdk-windows-x64.zip" 'moi-sdk-windows-x64.zip' $binary.Groups[1].Value
            $payload = "$stage/moi-sdk-windows-x64.zip.dir"
            foreach ($part in 'csv10.4.1/ta6nt/bin/ta6nt/scheme.exe',"$chezBin/$bridge",'csv10.4.1/xc-ta6le/s/xpatch',
                               'csv10.4.1/xc-tarm64le/s/xpatch','cache/release-windows/libs') {
                if (!(Test-Path -LiteralPath "$payload/$part")) { throw "Missing $part in SDK archive." }
            }
            if (!(Test-Path -LiteralPath "$framework/build/cache")) {
                $null = [IO.Directory]::CreateDirectory("$framework/build")
                [IO.Directory]::Move("$payload/cache","$framework/build/cache")
            }
            if ($upgrade) {
                [IO.File]::Copy("$payload/$chezBin/$bridge","$sdk/$chezBin/$bridge")
            } else {
                [IO.Directory]::Move("$payload/csv10.4.1","$sdk/csv10.4.1")
            }
        }
        if ($framework -ne $dest) { [IO.Directory]::Move($framework, $dest) }
        foreach ($action in 'prepare','doctor') {
            & "$dest/moi.cmd" $action --host-only
            if ($LASTEXITCODE) { throw "moi $action failed." }
        }
    } finally {
        $env:MOI_SDK = $oldSdk
        $env:PATH = $oldPath
        $actual = (Resolve-Path -LiteralPath $stage).Path
        if ((Split-Path $actual) -eq (Resolve-Path -LiteralPath $base).Path -and
            (Split-Path $actual -Leaf) -match '^[a-f0-9]{32}$') {
            Remove-Item -LiteralPath $actual -Recurse -Force
        }
    }

    $null = [IO.Directory]::CreateDirectory($bin)
    $launcherSdk = if ($sdk -eq (Join-Path $HOME '.moi\sdk')) { '%USERPROFILE%\.moi\sdk' } else { $sdk.Replace('%','%%') }
    $lines = @(
        '@echo off'
        'rem moi SDK launcher'
        'setlocal'
        ('set "MOI_SDK=' + $launcherSdk + '"')
        ('"%MOI_SDK%\csv10.4.1\ta6nt\bin\ta6nt\scheme.exe" --script "%MOI_SDK%\moi\' + $version + '\tools\moi.ss" %*')
        'exit /b %errorlevel%'
    )
    [IO.File]::WriteAllLines($launcher, [string[]]$lines, [Text.Encoding]::ASCII)
    if (!$env:MOI_NO_PATH) {
        $userPath = [Environment]::GetEnvironmentVariable('Path', 'User')
        if ($bin -notin ($userPath -split ';')) {
            [Environment]::SetEnvironmentVariable('Path', "$bin;$userPath", 'User')
        }
    }
    $sep = [IO.Path]::PathSeparator
    if (!$env:MOI_NO_PATH -and $bin -cnotin ($env:PATH -split $sep)) { $env:PATH = "$bin$sep$env:PATH" }
    Write-Host "Installed moi $version at $dest"
    Write-Host "Try $launcher new Counter"
}
