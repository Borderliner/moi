# Use the watcher's private channel for both local and Android sessions.
if ($Reset) { Send-MoiControl 'reset-inspector'; return }
if ($Pick) { Send-MoiControl 'pick' }
if ($Editor) {
    $timer = [Diagnostics.Stopwatch]::StartNew()
    do {
        $picked = Send-MoiControl 'selection' | ConvertFrom-Json
        if (!$picked.picking) { break }
        if ($timer.Elapsed.TotalSeconds -ge 60) {
            $null = Send-MoiControl 'reset-inspector'
            throw 'Selection timed out. Run inspect --pick again.'
        }
        Start-Sleep -Milliseconds 250
    } while ($true)
    $site = $picked.source
    if (!$site) { throw 'No mapped control selected. Pick a control created in a .moi source file.' }
    $file = Get-Item -LiteralPath $site.file
    if ($file.Extension -notin '.moi','.sls','.ss' -or $file.PSIsContainer -or
        $site.line -lt 1 -or $site.column -lt 1) { throw 'Invalid source location.' }
    $location = "$($file.FullName):$([int]$site.line):$([int]$site.column)"
    $location
    if ($Editor -eq 'zed') { & zed $location }
    else {
        $exe = "$env:LOCALAPPDATA/Programs/Microsoft VS Code/Code.exe"
        if (Test-Path -LiteralPath $exe) { & $exe --goto $location }
        else { & code --goto $location }
    }
    return
}
if ($Json) { Send-MoiControl 'visual'; return }
if (!$Pick) { Send-MoiControl 'inspect' }
