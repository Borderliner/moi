# Windows PowerShell 5.1 or PowerShell 7. The Bash entry point supplies pwsh on Unix.
& {
    $ErrorActionPreference = 'Stop'
    $ProgressPreference = 'SilentlyContinue'
    $version = '0.7.0'
    $release = "https://github.com/Borderliner/moi/releases/download/v$version"
    $windows = $env:OS -eq 'Windows_NT'
    $sdk = if ($env:MOI_SDK) { $env:MOI_SDK } else { "$HOME/Lab/SDK" }
    $sdk = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($sdk)
    $base = Join-Path $sdk 'moi'
    $dest = Join-Path $base $version
    $bin = if ($windows -or $env:MOI_NO_PATH) { Join-Path $base 'bin' } else { "$HOME/.local/bin" }
    $launcher = Join-Path $bin $(if ($windows) { 'moi.cmd' } else { 'moi' })
    $runtime = Join-Path $base 'pwsh-7.7.1'
    $stage = Join-Path $base ([guid]::NewGuid().ToString('N'))
    if ($windows -and $env:PROCESSOR_ARCHITECTURE -ne 'AMD64') { throw 'Use an x64 PowerShell session.' }
    if ((Test-Path -LiteralPath $launcher) -and
        !(Select-String -LiteralPath $launcher -SimpleMatch 'moi SDK launcher' -Quiet)) {
        throw "An unrelated launcher already exists at $launcher."
    }
    function Get-MoiArchive($url, $name, $sha) {
        $file = Join-Path $stage $name
        Write-Host "Downloading $name"
        Invoke-WebRequest -UseBasicParsing -Uri $url -OutFile $file
        if ((Get-FileHash -LiteralPath $file -Algorithm SHA256).Hash -ne $sha) {
            throw "Checksum mismatch for $name"
        }
        [IO.Compression.ZipFile]::ExtractToDirectory($file, (Join-Path $stage "$name.dir"))
    }

    $oldSdk = $env:MOI_SDK
    $oldPath = $env:PATH
    $null = [IO.Directory]::CreateDirectory($stage)
    try {
        if ($PSVersionTable.PSVersion.Major -lt 6) { Add-Type -AssemblyName System.IO.Compression.FileSystem }
        if (!(Get-Command pwsh -CommandType Application -ErrorAction SilentlyContinue)) {
            if (!$windows) { throw 'Use install.sh on Unix.' }
            if (!(Test-Path -LiteralPath "$runtime/pwsh.exe")) {
                Get-MoiArchive 'https://github.com/PowerShell/PowerShell/releases/download/v7.7.1/PowerShell-7.7.1-win-x64.zip' 'pwsh.zip' '8f4c3878c8da9a5a599c23294fd585ab3c4269a4ec140cf18b7904cdca132a48'
                [IO.Directory]::Move("$stage/pwsh.zip.dir", $runtime)
            }
            $env:PATH = "$runtime;$oldPath"
        }
        $manifest = Join-Path $stage 'SHA256SUMS.txt'
        Invoke-WebRequest -UseBasicParsing -Uri "$release/SHA256SUMS.txt" -OutFile $manifest
        $digest = [regex]::Match([IO.File]::ReadAllText($manifest), '(?m)^([a-fA-F0-9]{64})  moi-source\.zip\r?$')
        if (!$digest.Success) { throw 'Missing moi-source.zip checksum in the release manifest.' }
        $sha = $digest.Groups[1].Value
        if (Test-Path -LiteralPath $dest) {
            if (!(Test-Path -LiteralPath "$dest/.source-sha256") -or
                [IO.File]::ReadAllText("$dest/.source-sha256") -ne $sha) {
                throw "Leaving the unrecognized installation at $dest untouched."
            }
        } else {
            Get-MoiArchive "$release/moi-source.zip" 'moi-source.zip' $sha
            $source = "$stage/moi-source.zip.dir/moi-$version"
            if (!(Test-Path -LiteralPath "$source/tools/moi.ps1")) { throw 'Unexpected SDK archive layout.' }
            [IO.File]::WriteAllText("$source/.source-sha256", $sha)
            [IO.Directory]::Move($source, $dest)
        }
        $env:MOI_SDK = $sdk
        foreach ($action in 'setup','doctor','prepare') {
            & pwsh -NoLogo -NoProfile -File "$dest/tools/moi.ps1" $action
            if ($LASTEXITCODE) { throw "moi $action failed." }
        }
        & pwsh -NoLogo -NoProfile -File "$dest/tools/moi.ps1" prepare -Target x86_64
        if ($LASTEXITCODE) { throw 'Could not prepare x86_64.' }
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
    if ($windows) {
        $lines = @(
            '@echo off'
            'rem moi SDK launcher'
            'setlocal'
            'for %%I in ("%~dp0..\..") do set "MOI_SDK=%%~fI"'
            'if exist "%~dp0..\pwsh-7.7.1\pwsh.exe" set "PATH=%~dp0..\pwsh-7.7.1;%PATH%"'
            ('pwsh -NoLogo -NoProfile -File "%~dp0..\' + $version + '\tools\moi.ps1" %*')
            'exit /b %errorlevel%'
        )
        [IO.File]::WriteAllLines($launcher, [string[]]$lines, [Text.Encoding]::ASCII)
        if (!$env:MOI_NO_PATH) {
            $userPath = [Environment]::GetEnvironmentVariable('Path', 'User')
            if ($bin -notin ($userPath -split ';')) {
                [Environment]::SetEnvironmentVariable('Path', "$bin;$userPath", 'User')
            }
            if ($bin -notin ($env:PATH -split ';')) { $env:PATH = "$bin;$env:PATH" }
        }
    } else {
        $lines = @(
            '#!/bin/sh'
            '# moi SDK launcher'
            ("export MOI_SDK='" + $sdk.Replace("'", "'\''") + "'")
            'if [ -x "$MOI_SDK/moi/pwsh-7.7.1/pwsh" ]; then export PATH="$MOI_SDK/moi/pwsh-7.7.1:$PATH"; fi'
            ('exec pwsh -NoLogo -NoProfile -File "$MOI_SDK/moi/' + $version + '/tools/moi.ps1" "$@"')
        )
        [IO.File]::WriteAllLines($launcher, [string[]]$lines)
        & chmod +x $launcher
        if ($LASTEXITCODE) { throw "Could not make $launcher executable." }
        if (!$env:MOI_NO_PATH -and $bin -notin ($env:PATH -split ':')) {
            Write-Host 'Add moi to your shell with export PATH="$HOME/.local/bin:$PATH"'
        }
    }
    Write-Host "Installed moi $version at $dest"
    Write-Host "Try $launcher new Counter"
}
