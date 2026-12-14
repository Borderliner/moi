# Use the watcher's private channel for both local and Android sessions.
if ($Action -eq 'inspect' -and ($Output -or $Json)) {
    if ($Pick -or $Editor -or $Reset -or $Speed -or ($Json -and $Output)) {
        throw 'Use --json or --output on its own with inspect.'
    }
    if ($Json) { Send-MoiControl 'visual'; return }
    if ([IO.Path]::GetExtension($Output) -ne '.html') { throw 'Choose an .html file for the inspector report.' }
    $snapshot = Send-MoiControl 'visual'
    $encoded = [Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes($snapshot))
    $template = [IO.File]::ReadAllText("$PSScriptRoot/live/inspector.html")
    $html = $template.Replace('__MOI_TARGET__',$buildTarget).Replace('__MOI_SNAPSHOT__',$encoded)
    $null = [IO.Directory]::CreateDirectory((Split-Path $Output))
    [IO.File]::WriteAllText($Output,$html)
    "Inspector report $Output"
    return
}
if ($Action -eq 'preview') {
    if ($Reset) { Send-MoiControl 'close-preview'; return }
    $request = @{}
    foreach ($key in 'expression','width','height','radius','fontSize') {
        if ($options.ContainsKey($key)) { $request[$key] = $options[$key] }
    }
    if ($Theme) { $request.theme = $Theme.ToLowerInvariant() }
    if ($Disabled) { $request.disabled = $true }
    if ($Selected) { $request.selected = $true }
    if ($Restore) { $request.restore = $true }
    Send-MoiControl ("preview" + [char]10 + ($request | ConvertTo-Json -Compress))
    return
}
if ($Speed) {
    Send-MoiControl ("speed" + [char]10 + ($Speed | ConvertTo-Json -Compress))
    return
}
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
if (!$Pick) { Send-MoiControl 'inspect' }
