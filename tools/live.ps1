# One local control channel per SDK checkout and target. Only the watcher
# exchanges files with the app, so two editors cannot interleave updates.
$hash = [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData([Text.Encoding]::UTF8.GetBytes($root)))
$pipeName = "moi-$($hash.Substring(0,16))-$buildTarget"
$desktop = $buildTarget -in 'windows','linux','macos'

function Send-MoiControl([string]$command) {
    $client = [IO.Pipes.NamedPipeClientStream]::new('.', $pipeName, 'InOut', 'CurrentUserOnly')
    try {
        try { $client.Connect(1500) }
        catch { throw "No running moi dev session for $buildTarget." }
        $writer = [IO.StreamWriter]::new($client)
        $reader = [IO.StreamReader]::new($client)
        $writer.WriteLine(($command | ConvertTo-Json -Compress))
        $writer.Flush()
        $line = $reader.ReadLine()
        if (!$line) { throw 'Development session disconnected.' }
        $answer = $line | ConvertFrom-Json -NoEnumerate
        if ($answer -like 'Error:*') { throw $answer }
        $answer
    } finally { $client.Dispose() }
}

function Start-MoiRepl {
    $mode = if ($RawScheme) { 'scheme' } else { 'eval' }
    if ($Expression) {
        $value = Send-MoiControl "$mode`n$Expression"
        if ($value -eq 'Incomplete') { throw 'Incomplete Scheme expression.' }
        $value.Substring(8)
        return
    }
    "moi REPL ($buildTarget). Use model, dispatch! and (ui-tree). Type ,quit to leave the app running."
    $buffer = ''
    while ($true) {
        if (![Console]::IsInputRedirected) {
            $prompt = if ($buffer) { '... ' } else { 'moi> ' }
            [Console]::Write($prompt)
        }
        $line = [Console]::ReadLine()
        if ($null -eq $line -or $line -eq ',quit') { break }
        if ($line -eq ',cancel') { $buffer = ''; continue }
        $buffer += $line + "`n"
        try {
            $answer = Send-MoiControl "$mode`n$buffer"
            if ($answer -eq 'Incomplete') { continue }
            $answer.Substring(8)
        } catch { Write-Warning $_ }
        $buffer = ''
    }
}

function Build-MoiUpdate($file) {
    $temp = Join-Path $session ([guid]::NewGuid().ToString('N'))
    $null = [IO.Directory]::CreateDirectory($temp)
    try {
        Invoke-MoiTool $scheme --script tools/live/compile.ss $patch "$session/core" $source $temp "$temp/project.so" | Out-Host
        $imports = @(Get-Content -LiteralPath "$temp/plugins.txt")
        if ($file -eq 'initial.so') {
            [IO.File]::AppendAllLines("$stage/modules.txt",[string[]]$imports)
        } else {
            $active = @(Get-Content "$work/modules.txt" | Where-Object { $_ -match '^(plugin|assets):' })
            if (($active -join ',') -cne ($imports -join ',')) {
                throw 'Rerun moi dev after changing native or asset package imports.'
            }
        }
        # Permissions depend on Android imports. Optional media backends depend on
        # application imports on both platforms, even with a shared host.
        foreach ($module in 'camera','network','playback') {
            if (($module -eq 'playback' -or !$desktop -or ($module -eq 'network' -and $buildTarget -in 'linux','macos')) -and [IO.File]::Exists("$temp/$module")) {
                if ($file -eq 'initial.so') {
                    [IO.File]::AppendAllText("$stage/modules.txt","$module`n")
                } elseif ((Get-Content "$work/modules.txt") -notcontains $module) {
                    throw "Rerun moi dev to include the new $module support."
                }
            }
        }
        [IO.File]::Move("$temp/project.so", "$session/$file", $true)
    } finally {
        if ((Split-Path (Resolve-Path -LiteralPath $temp).Path) -eq $session) {
            Remove-Item -LiteralPath $temp -Recurse -Force
        }
    }
}

function Initialize-MoiLive($stage) {
    # A running development session can import the database library at any time.
    [IO.File]::WriteAllText("$stage/modules.txt", $(if ($buildTarget -eq 'windows') { "database`nnetwork`n" } else { "database`n" }))
    $cache = Join-Path $session 'core'
    $null = [IO.Directory]::CreateDirectory($cache)
    Invoke-MoiTool $scheme --script tools/live/compile.ss $patch $cache host $stage "$assets/app.boot" "$boot/scheme.boot"
    [IO.File]::Copy("$boot/petite.boot", "$assets/petite.boot", $true)
    if ($patch -ne 'host') {
        # The target code is already inside app.boot. Future imports on the
        # build machine need Chez's corresponding host expansion objects.
        foreach ($object in Get-ChildItem -LiteralPath $cache -Recurse -Filter "*.$hostMachine") {
            [IO.File]::Copy($object.FullName, [IO.Path]::ChangeExtension($object.FullName, 'so'), $true)
        }
    }
    Build-MoiUpdate 'initial.so'
    [IO.File]::Copy("$session/initial.so", "$session/update.so")
}

function Get-MoiRevision {
    $base = Split-Path $source
    $paths = Get-ChildItem -LiteralPath $base -Recurse -File |
        Where-Object { $_.Extension -in '.moi','.sls','.ss','.sps','.scm' -and
            [IO.Path]::GetRelativePath($base,$_.FullName) -notmatch '(^|[\\/])(build|\.[^\\/]+)[\\/]' }
    ($paths | Sort-Object FullName | ForEach-Object {
        "$($_.FullName) $($_.Length) $($_.LastWriteTimeUtc.Ticks)"
    }) -join "`n"
}

function Invoke-MoiDevice($cmd) {
    $result = & $adb @device shell -T $cmd
    if ($LASTEXITCODE) { throw "Device command failed for $package." }
    $result -join "`n"
}

# Stream directly into the debug application's private directory. No
# network listener, shared storage, external executable or shell interpolation
# of project content is needed.
function Write-MoiDeviceFile($file) {
    $process = [Diagnostics.Process]::new()
    $process.StartInfo.FileName = $adb
    $process.StartInfo.UseShellExecute = $false
    $process.StartInfo.RedirectStandardInput = $true
    $cmd = "run-as $package sh -c 'cd files/moi-live && base64 -d > $file.tmp && mv $file.tmp $file'"
    foreach ($arg in $device + @('shell','-T',$cmd)) { $process.StartInfo.ArgumentList.Add($arg) }
    # Some Windows adb builds treat binary stdin as text and truncate at Ctrl-Z.
    $payload = [Convert]::ToBase64String([IO.File]::ReadAllBytes("$session/$file"))
    $process.StartInfo.StandardInputEncoding = [Text.Encoding]::ASCII
    try {
        $null = $process.Start()
        try { $process.StandardInput.WriteLine($payload) }
        finally { $process.StandardInput.Close() }
        $process.WaitForExit()
        if ($process.ExitCode) { throw "Could not transfer $file to $package." }
    } finally { $process.Dispose() }
}

function Read-MoiReply {
    $start = [Diagnostics.Stopwatch]::StartNew()
    do {
        if ($desktop) {
            if ([IO.File]::Exists("$session/reply")) {
                try {
                    $message = [IO.File]::ReadAllText("$session/reply")
                    [IO.File]::Delete("$session/reply")
                    return $message
                } catch [IO.IOException], [UnauthorizedAccessException] {
                    # The app can still hold the rename handle. Retry this
                    # reply within the original timeout, never the command.
                    Start-Sleep -Milliseconds 40
                    continue
                }
            }
            if ($appProcess.HasExited) { throw "Application exited ($($appProcess.ExitCode))." }
        } else {
            $message = Invoke-MoiDevice "run-as $package sh -c 'cd files/moi-live && if test -f reply; then cat reply && rm reply; fi'"
            if ($message) { return $message }
        }
        Start-Sleep -Milliseconds 40
    } while ($start.Elapsed.TotalSeconds -lt 20)
    throw 'No response from the app. Keep the development build in the foreground.'
}

function Invoke-MoiRequest($command) {
    if (!$desktop -and $command -in 'reload','restart') { Write-MoiDeviceFile 'update.so' }
    [IO.File]::WriteAllText("$session/request.tmp", $command)
    [IO.File]::Move("$session/request.tmp","$session/request",$true)
    if (!$desktop) { Write-MoiDeviceFile 'request' }
    Read-MoiReply
}

function Start-MoiDevelopment {
    $pipe = [IO.Pipes.NamedPipeServerStream]::new($pipeName, 'InOut', 1, 'Byte', 'Asynchronous, CurrentUserOnly')
    $session = Join-Path $work ([guid]::NewGuid().ToString('N'))
    $null = [IO.Directory]::CreateDirectory($session)
    $device = @()
    if ($Serial) { $device = @('-s',$Serial) }
    $package = "$($config.id).moi_dev"
    $appProcess = $null
    $started = $false
    try {
        $revision = Get-MoiRevision
        Build-MoiScheme
        if ($desktop) {
            if ($buildTarget -eq 'linux') { Build-MoiLinux }
            elseif ($buildTarget -eq 'macos') { Build-MoiMacOS }
            else { Build-MoiWindows }
            $env:MOI_LIVE_DIR = $session
            if (!$env:DAYBREAK_DATA) { $env:DAYBREAK_DATA = $session }
            $style = if ($profiling -and $env:MOI_PROFILE_HIDDEN -eq '1') { 'Hidden' } else { 'Normal' }
            $launch = @{FilePath="$work/native/moi$exeSuffix"; WorkingDirectory="$work/native"; PassThru=$true}
            if ($IsWindows) { $launch.WindowStyle = $style }
            $appProcess = Start-Process @launch
            "Development process $($appProcess.Id)"
        } else {
            Build-MoiAndroid
            Invoke-MoiTool $adb @device install -r "$work/dev.apk"
            Invoke-MoiTool $adb @device shell am force-stop $package
            $null = Invoke-MoiDevice "run-as $package sh -c 'mkdir -p files/moi-live && cd files/moi-live && rm -f request reply'"
            Write-MoiDeviceFile 'initial.so'
            Invoke-MoiTool $adb @device shell am start -W -n "$package/org.moi.scheme.MoiActivity"
        }
        $message = Read-MoiReply
        if ($message -ne 'Ready') { throw $message }
        $started = $true
        if ($profiling) {
            "Recording $buildTarget for $Seconds seconds"
            Start-Sleep -Seconds $Seconds
            $json = Invoke-MoiRequest 'profile'
            if ((Invoke-MoiRequest 'stop') -ne 'Stopped') { throw 'Could not stop the profiling session.' }
            $started = $false
            Write-MoiProfile $json
            return
        }
        $pending = $pipe.WaitForConnectionAsync()
        "Ready. Watching $(Split-Path $source) on $buildTarget. Use $cli restart -Target $buildTarget or $cli stop -Target $buildTarget."
        $check = [Diagnostics.Stopwatch]::StartNew()
        while ($true) {
            if ($pending.Wait(150)) {
                $reader = [IO.StreamReader]::new($pipe)
                $writer = [IO.StreamWriter]::new($pipe)
                try {
                    $read = $reader.ReadLineAsync()
                    if (!$read.Wait(2000)) { throw 'Incomplete command.' }
                    $command = $read.Result | ConvertFrom-Json
                    if ($command.StartsWith("scheme`n")) { $command = "eval`n" + $command.Substring(7) }
                    elseif ($command.StartsWith("eval`n")) {
                        if ($source.EndsWith('.moi')) { $command = "application`n" + $command.Substring(5) }
                    } elseif ($command -notin 'restart','stop','inspect','profile','pick','selection','visual','reset-inspector','close-preview' -and
                              $command -cnotmatch '^(speed|preview)\n') { throw 'Unknown command.' }
                    $message = Invoke-MoiRequest $command
                    $writer.WriteLine(($message | ConvertTo-Json -Compress))
                    $writer.Flush()
                    if ($message -eq 'Stopped') { $started = $false; break }
                } catch {
                    Write-Warning $_
                    if ($pipe.IsConnected) {
                        $writer.WriteLine(("Error: $_" | ConvertTo-Json -Compress))
                        $writer.Flush()
                    }
                } finally { $pipe.Disconnect() }
                $pending = $pipe.WaitForConnectionAsync()
            }
            if ($desktop -and $appProcess.HasExited) { $started = $false; break }
            if (!$desktop -and $check.Elapsed.TotalSeconds -ge 3) {
                if (!(Invoke-MoiDevice "pidof $package || true")) { $started = $false; break }
                $check.Restart()
            }
            try {
                $next = Get-MoiRevision
                if ($revision -eq $next) { continue }
                # Coalesce editor writes briefly. Compilation itself spans
                # larger multi-file saves, so recheck before swapping code.
                Start-Sleep -Milliseconds 40
                if ($next -ne (Get-MoiRevision)) { continue }
                $revision = $next
                Build-MoiUpdate 'update.so'
                if ($revision -ne (Get-MoiRevision)) { $revision = $null; continue }
                Invoke-MoiRequest 'reload'
            } catch { Write-Warning "Reload failed. $_" }
        }
    } finally {
        $pipe.Dispose()
        if ($started -or ($appProcess -and !$appProcess.HasExited)) {
            if ($desktop) {
                if (!$appProcess.WaitForExit(400)) {
                    if ($IsWindows) { $null = $appProcess.CloseMainWindow() }
                    else { $appProcess.Kill() }
                }
            }
            else { & $adb @device shell am force-stop $package }
        }
        if ($appProcess) {
            $null = $appProcess.WaitForExit(3000)
            $appProcess.Dispose()
        }
        if ((Split-Path (Resolve-Path -LiteralPath $session).Path) -eq $work) {
            Remove-Item -LiteralPath $session -Recurse -Force
        }
    }
}
