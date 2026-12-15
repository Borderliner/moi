# Use the watcher's private channel for both local and Android sessions.
if ($Action -eq 'inspect' -and ($Output -or $Json)) {
    if ($Pick -or $Editor -or $Site -or $Reset -or $Speed -or ($Json -and $Output)) {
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
if ($Editor -or $Site) {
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
    $locationKind = if ($Site) { $Site.ToLowerInvariant() } else { 'source' }
    $destination = $picked.$locationKind
    if (!$destination) { throw "No mapped $locationKind for this selection. Try inspect --json." }
    $file = Get-Item -LiteralPath $destination.file
    if ($file.Extension -notin '.moi','.sls','.ss' -or $file.PSIsContainer -or
        $destination.line -lt 1 -or $destination.column -lt 1) { throw 'Invalid source location.' }
    $location = "$($file.FullName):$([int]$destination.line):$([int]$destination.column)"
    $location
    if (!$Editor) { return }
    $code = "$env:LOCALAPPDATA/Programs/Microsoft VS Code/Code.exe"
    if ($Editor -eq 'code' -and (!$IsWindows -or !(Test-Path -LiteralPath $code))) {
        & code --goto $location
        return
    }
    # A cold editor launch can outlive inspect. Pass paths with spaces as
    # one argument and avoid waiting for the user to close the editor.
    $exe = if ($Editor -eq 'zed') { (Get-Command zed -CommandType Application | Select-Object -First 1).Source } else { $code }
    $start = [Diagnostics.ProcessStartInfo]::new($exe)
    $start.UseShellExecute = $true
    if ($Editor -eq 'code') { $start.ArgumentList.Add('--goto') }
    $start.ArgumentList.Add($location)
    [Diagnostics.Process]::Start($start).Dispose()
    return
}
if (!$Pick) { Send-MoiControl 'inspect' }
