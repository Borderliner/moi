#Requires -Version 7.0
# Report the median of each run's nearest-rank percentiles. Keep display
# cadence, actual work, deliberate timer gaps and response times distinct.
param([Parameter(Mandatory)][string]$Directory, [double]$Hertz = 60,
      [string]$Budget, [string]$OutFile)
$ErrorActionPreference = 'Stop'
if (!($Hertz -gt 0 -and $Hertz -le 1000)) { throw 'Invalid refresh rate' }
function Get-Quantile($values, $p = .5) {
    $sorted = @($values | Sort-Object)
    if (!$sorted.Count) { throw 'Empty measurement' }
    $sorted[[math]::Ceiling($p * $sorted.Count) - 1]
}
$trials = foreach ($dir in Get-ChildItem -LiteralPath $Directory -Directory) {
    if ($dir.Name -notmatch '^(daybreak|folio|sona)-(default|gpu|app)-(\d+)$') { continue }
    $app = $Matches[1]
    $kind = $Matches[2]
    $rows = Get-Content "$dir/frames.log"
    $context = Get-Content "$dir/context.txt" -Raw | ConvertFrom-StringData
    $period = if ($context.period_ns) { [double]$context.period_ns / 1000 } else { 1000000 / $Hertz }
    if ($period -le 0 -or [double]$context.launch_ms -le 0) { throw "Invalid context in $dir" }
    $hz = [math]::Round(1000000 / $period,1)
    if ($rows[0] -notmatch '^START (\d+) (\d+) (\d+) (\d+)$') { throw "Missing launch in $dir" }
    $init,$heap,$present,$peak = 1..4 | ForEach-Object { [double]$Matches[$_] }
    $sdl = $window = $rendererTime = $null
    $startup = ($rows -match '^STARTUP ') -join ''
    if ($startup) {
        if ($startup -notmatch '^STARTUP (\d+) (\d+) (\d+)$') { throw "Invalid startup markers in $dir" }
        $sdl = [double]$Matches[1]
        $window = [double]$Matches[2] - $sdl
        $rendererTime = [double]$Matches[3] - [double]$Matches[2]
        if ($window -lt 0 -or $rendererTime -lt 0 -or [double]$Matches[3] -gt $init) { throw "Invalid startup markers in $dir" }
    }
    if ($heap -lt $init -or $heap -gt $present -or $peak -le 0) { throw "Invalid startup in $dir" }
    $renderer = ($rows -match '^BACKEND ' -replace '^BACKEND ','') -join ''
    if (!$renderer -or ($kind -eq 'gpu' -and $renderer -ne 'gpu') -or
        ($kind -eq 'default' -and $renderer -eq 'gpu')) { throw "Missing or unexpected renderer in $dir" }
    $idle = $idleCpu = $wake = $response = $memory = $null
    if ($app -eq 'daybreak') {
        $line = ($rows -match '^IDLE ')[0]
        if ($line -notmatch '^IDLE (\d+) (\d+) (\d+)$' -or [double]$Matches[1] -lt 3000000) { throw "Missing idle sample $dir" }
        $idle = 1000000 * [double]$Matches[2] / [double]$Matches[1]
        $idleCpu = 100000 * [double]$Matches[3] / [double]$Matches[1]
        $mem = Get-Content "$dir/memory.txt" -Raw
        if ($mem -notmatch '(?:TOTAL PSS|Working set KiB):\s*(\d+)') { throw "Missing memory $dir" }
        $memory = [double]$Matches[1]/1024
        $probe = ($rows -match '^WAKE ') -join ''
        if ($probe -match '^WAKE (\d+) (\d+)$') {
            $wake = [double]$Matches[1] / 1000
            $response = [double]$Matches[2] / 1000
        } else { throw "Missing wake sample $dir" }
    }
    $frames = @($rows -match '^FRAME ' | ConvertFrom-Csv -Delimiter ' ' -Header @(
        'tag','phase','time','gap','work','event','view','layout','semantics','draw',
        'present','views','components','bytes','gc','pause'))
    if ($rows[-1] -ne "DONE $($frames.Count)" -or !$frames.Count) { throw "Incomplete samples in $dir" }
    $sync = @($rows -match '^SYNC ' | ConvertFrom-Csv -Delimiter ' ' -Header 'tag','phase','flush','submit','wait')
    if ($sync.Count -and $Budget) { throw 'Serialized frames cannot be compared against normal budgets' }
    if ($sync.Count -and $sync.Count -ne $frames.Count) { throw "Incomplete GPU probe in $dir" }
    $expected = switch ($app) { daybreak { 'calendar','dismiss' } folio { 'scroll','tab','search' } sona { 'library','dismiss' } }
    # Older Sona traces stop after the paused video exercise.
    if ($app -eq 'sona' -and ($frames.phase -match '-scroll$')) {
        $expected += 'titles-scroll','queue-scroll'
        if ('swipe' -in $frames.phase) { $expected += 'swipe' }
    }
    foreach ($phase in $expected) {
        $part = @($frames | Where-Object phase -eq $phase)
        $probe = @($sync | Where-Object phase -eq $phase)
        if ($sync.Count -and $probe.Count -ne $part.Count) { throw "Incomplete GPU probe for $phase in $dir" }
        $events = @($part | Where-Object { [double]$_.event -gt 0 })
        if (!$events.Count) { throw "No response for $phase in $dir" }
        $work = @($part | ForEach-Object { [double]$_.work })
        $over = @($work | Where-Object { $_ -gt $period * 1.5 }).Count
        $bytes = ($part | Measure-Object bytes -Sum).Sum
        $duration = ($part | Measure-Object gap -Sum).Sum
        if ($duration -le 0 -or ($work | Measure-Object -Minimum).Minimum -le 0) { throw "Invalid timing for $phase in $dir" }
        $gc = ($part | Measure-Object pause -Maximum).Maximum
        [pscustomobject][ordered]@{
            key="$app/$renderer/$phase"; hz=$hz; frames=$part.Count
            launch_ms=[double]$context.launch_ms; native_ms=$present/1000; chez_ms=($heap-$init)/1000
            sdl_us=$sdl; window_us=$window; renderer_us=$rendererTime
            flush_us=if ($probe.Count) { Get-Quantile @($probe | ForEach-Object { [double]$_.flush }) .95 }
            submit_us=if ($probe.Count) { Get-Quantile @($probe | ForEach-Object { [double]$_.submit }) .95 }
            gpu_wait_us=if ($probe.Count) { Get-Quantile @($probe | ForEach-Object { [double]$_.wait }) .95 }
            peak_mib=$peak/1024; idle_mib=$memory; polls_s=$idle; cpu_pct=$idleCpu
            wake_ms=$wake; wake_present_ms=$response
            frame_ms=(Get-Quantile $work)/1000; p95_ms=(Get-Quantile $work .95)/1000
            max_ms=($work | Measure-Object -Maximum).Maximum/1000
            app_fps=1000000*$part.Count/$duration
            slow_pct=100*$over/$part.Count
            event_ms=(Get-Quantile @($events | ForEach-Object { [double]$_.event }))/1000
            layout_us=(Get-Quantile @($part | ForEach-Object { [double]$_.layout }) .95)
            semantics_us=(Get-Quantile @($part | ForEach-Object { [double]$_.semantics }) .95)
            draw_us=(Get-Quantile @($part | ForEach-Object { [double]$_.draw }) .95)
            present_us=(Get-Quantile @($part | ForEach-Object { [double]$_.present }) .95)
            kib_frame=$bytes/1024/$part.Count; mib_s=$bytes*1000000/1048576/$duration
            gc_count=($part | Measure-Object gc -Sum).Sum; gc_max_ms=$gc/1000
        }
    }
}
if (!$trials) { throw 'No workload samples' }
$report = foreach ($group in $trials | Group-Object key) {
    $summary = [ordered]@{workload=$group.Name; runs=$group.Count}
    if (@($group.Group | Where-Object { $null -ne $_.gpu_wait_us }).Count -notin 0,$group.Count) {
        throw 'Cannot mix serialized and ordinary frames'
    }
    if (@($group.Group.hz | Select-Object -Unique).Count -ne 1) { throw "Display rate changed for $($group.Name)" }
    foreach ($prop in $group.Group[0].PSObject.Properties.Name | Select-Object -Skip 1) {
        if ($null -eq $group.Group[0].$prop) { $summary[$prop] = $null }
        else { $summary[$prop] = [math]::Round((Get-Quantile $group.Group.$prop),3) }
    }
    [pscustomobject]$summary
}
if ($OutFile) { $report | Export-Csv -LiteralPath $OutFile }
$report
if ($Budget) {
    $limits = Get-Content $Budget -Raw | ConvertFrom-Json -AsHashtable
    foreach ($key in $limits.Keys) {
        $match = @($report | Where-Object workload -eq $key)
        if ($match.Count -ne 1 -or $match[0].runs -lt 3) { throw "Need at least three matching runs of $key" }
        foreach ($metric in $limits[$key].Keys) {
            $actual = $match[0].$metric
            $limit = $limits[$key][$metric]
            if ($null -eq $actual -or $actual -gt $limit -or ($metric -eq 'hz' -and $actual -ne $limit)) {
                throw "$key $metric measured $actual, expected $limit"
            }
        }
    }
}
