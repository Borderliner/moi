# Windows PowerShell 5.1 or PowerShell 7. The Bash entry point supplies pwsh on Unix.
& {
    $ErrorActionPreference = 'Stop'
    $ProgressPreference = 'SilentlyContinue'
    $version = $env:MOI_VERSION
    if (!$version) {
        $latest = Invoke-RestMethod -Uri 'https://api.github.com/repos/Borderliner/moi/releases/latest'
        if ($latest.tag_name -notmatch '^v(\d+\.\d+\.\d+)\z') { throw 'Expected a stable moi release.' }
        $version = $Matches[1]
    }
    if ($version -notmatch '^(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\z') { throw 'Set MOI_VERSION to a stable version such as 0.33.0.' }
    $release = "https://github.com/Borderliner/moi/releases/download/v$version"
    $windows = $env:OS -eq 'Windows_NT'
    $sdk = if ($env:MOI_SDK) { $env:MOI_SDK } else { "$HOME/.moi/sdk" }
    $sdk = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($sdk)
    $base = Join-Path $sdk 'moi'
    $dest = Join-Path $base $version
    $bin = Join-Path $HOME '.moi/bin'
    $launcher = Join-Path $bin $(if ($windows) { 'moi.cmd' } else { 'moi' })
    $runtime = Join-Path $base 'pwsh-7.7.1'
    $stage = Join-Path $base ([guid]::NewGuid().ToString('N'))
    if ($windows -and $env:PROCESSOR_ARCHITECTURE -ne 'AMD64') { throw 'Use an x64 PowerShell session.' }
    if ((Test-Path -LiteralPath $launcher) -and
        ((Get-Item -LiteralPath $launcher -Force).LinkType -or
        !(Select-String -LiteralPath $launcher -SimpleMatch 'moi SDK launcher' -Quiet))) {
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
        $framework = $dest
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
            $framework = $source
        }
        $env:MOI_SDK = $sdk
        $binary = [regex]::Match([IO.File]::ReadAllText($manifest), '(?m)^([a-fA-F0-9]{64})  moi-sdk-windows-x64\.zip\r?$')
        if ($windows -and $binary.Success -and $env:MOI_FROM_SOURCE -ne '1' -and
            !(Test-Path -LiteralPath "$sdk/csv10.4.1")) {
            Get-MoiArchive "$release/moi-sdk-windows-x64.zip" 'moi-sdk-windows-x64.zip' $binary.Groups[1].Value
            $payload = "$stage/moi-sdk-windows-x64.zip.dir"
            foreach ($part in 'csv10.4.1/ta6nt/bin/ta6nt/scheme.exe','csv10.4.1/xc-ta6le/s/xpatch',
                               'csv10.4.1/xc-tarm64le/s/xpatch','cache/release-windows/libs') {
                if (!(Test-Path -LiteralPath "$payload/$part")) { throw "Missing $part in SDK archive." }
            }
            if (!(Test-Path -LiteralPath "$framework/build/cache")) {
                $null = [IO.Directory]::CreateDirectory("$framework/build")
                [IO.Directory]::Move("$payload/cache","$framework/build/cache")
            }
            [IO.Directory]::Move("$payload/csv10.4.1","$sdk/csv10.4.1")
        }
        if ($framework -ne $dest) { [IO.Directory]::Move($framework, $dest) }
        $selection = @()
        if ([version]$version -ge [version]'0.33.0') { $selection = @('--host-only') }
        foreach ($action in 'setup','prepare','doctor') {
            & pwsh -NoLogo -NoProfile -File "$dest/tools/moi.ps1" $action @selection
            if ($LASTEXITCODE) { throw "moi $action failed." }
        }
        if (!$selection.Count) {
            & pwsh -NoLogo -NoProfile -File "$dest/tools/moi.ps1" prepare -Target x86_64
            if ($LASTEXITCODE) { throw 'Could not prepare x86_64.' }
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
    if ($windows) {
        $lines = @(
            '@echo off'
            'rem moi SDK launcher'
            'setlocal'
            $(if ($sdk -eq (Join-Path $HOME '.moi\sdk')) {
                'for %%I in ("%~dp0..\sdk") do set "MOI_SDK=%%~fI"'
            } else {
                'set "MOI_SDK=' + $sdk.Replace('%','%%') + '"'
            })
            'if exist "%MOI_SDK%\moi\pwsh-7.7.1\pwsh.exe" set "PATH=%MOI_SDK%\moi\pwsh-7.7.1;%PATH%"'
            ('pwsh -NoLogo -NoProfile -File "%MOI_SDK%\moi\' + $version + '\tools\moi.ps1" %*')
            'exit /b %errorlevel%'
        )
        [IO.File]::WriteAllLines($launcher, [string[]]$lines, [Text.Encoding]::ASCII)
        if (!$env:MOI_NO_PATH) {
            $userPath = [Environment]::GetEnvironmentVariable('Path', 'User')
            if ($bin -notin ($userPath -split ';')) {
                [Environment]::SetEnvironmentVariable('Path', "$bin;$userPath", 'User')
            }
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
        if (!$env:MOI_NO_PATH) {
            # A subprocess cannot change its parent's environment. The Unix
            # install commands also source these snippets in the caller.
            function Add-MoiStartup($file, $line) {
                $marker = '# moi SDK launcher'
                if ((Test-Path -LiteralPath $file) -and
                    (Select-String -LiteralPath $file -SimpleMatch $marker -Quiet)) { return }
                $null = [IO.Directory]::CreateDirectory((Split-Path $file))
                [IO.File]::AppendAllText($file, "`n$marker`n$line`n")
            }
            $config = if ($env:XDG_CONFIG_HOME) { $env:XDG_CONFIG_HOME } else { "$HOME/.config" }
            $zdir = if ($env:ZDOTDIR) { $env:ZDOTDIR } else { $HOME }
            $login = @('.bash_profile','.bash_login','.profile') |
                Where-Object { Test-Path -LiteralPath "$HOME/$_" } | Select-Object -First 1
            if (!$login) { $login = '.profile' }
            Add-MoiStartup "$HOME/.moi/env" 'case ":$PATH:" in *":$HOME/.moi/bin:"*) ;; *) export PATH="$HOME/.moi/bin:$PATH" ;; esac'
            Add-MoiStartup "$HOME/.moi/env.fish" 'contains -- "$HOME/.moi/bin" $PATH; or set -gx PATH "$HOME/.moi/bin" $PATH'
            foreach ($file in "$HOME/.bashrc","$HOME/$login","$zdir/.zshrc") {
                Add-MoiStartup $file '[ ! -r "$HOME/.moi/env" ] || . "$HOME/.moi/env"'
            }
            Add-MoiStartup "$config/fish/conf.d/moi.fish" 'test -r "$HOME/.moi/env.fish"; and source "$HOME/.moi/env.fish"'
            Add-MoiStartup "$config/powershell/profile.ps1" 'if ("$HOME/.moi/bin" -cnotin ($env:PATH -split ":")) { $env:PATH = "$HOME/.moi/bin:$env:PATH" }'
        }
    }
    $sep = [IO.Path]::PathSeparator
    if (!$env:MOI_NO_PATH -and $bin -cnotin ($env:PATH -split $sep)) { $env:PATH = "$bin$sep$env:PATH" }
    Write-Host "Installed moi $version at $dest"
    Write-Host "Try $launcher new Counter"
}
