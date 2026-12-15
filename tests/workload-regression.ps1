#Requires -Version 7.0
# Synthetic traces exercise the summary and regression checks without an SDK.
$ErrorActionPreference = 'Stop'
$root = Join-Path (Split-Path $PSScriptRoot) "build/checks/workload-$([guid]::NewGuid().ToString('N'))"
$summary = "$PSScriptRoot/workload-summary.ps1"
function Assert-Rejected($pattern) {
    try { & $summary $root -Budget "$root/limits.json" | Out-Null }
    catch {
        if ($_.Exception.Message -notmatch $pattern) { throw }
        return
    }
    throw "Expected an error matching $pattern"
}
foreach ($n in 1..3) {
    $dir = "$root/daybreak-gpu-$n"
    $null = [IO.Directory]::CreateDirectory($dir)
    $launch = if ($n -eq 1) { 1400 } else { 500 }
    "launch_ms=$launch","period_ns=10000000" | Set-Content "$dir/context.txt"
    'TOTAL PSS: 32768' | Set-Content "$dir/memory.txt"
    @('START 25000 75000 100000 65536','IDLE 4000000 40 20',
      'FRAME calendar 200000 10000 10000 9000 1 2 3 4 5 1 2 1024 0 0',
      'FRAME calendar 220000 20000 20000 0 1 2 3 4 5 0 0 3072 1 400',
      'FRAME dismiss 230000 10000 10000 8000 1 2 3 4 5 1 2 2048 0 0',
      'WAKE 500 4500','BACKEND gpu','DONE 3') | Set-Content "$dir/frames.log"
}
'{"daybreak/gpu/calendar":{"hz":100,"launch_ms":500,"polls_s":10,"p95_ms":20}}' | Set-Content "$root/limits.json"
$results = & $summary $root -Budget "$root/limits.json"
$row = $results | Where-Object workload -eq 'daybreak/gpu/calendar'
if ($row.runs -ne 3 -or $row.frame_ms -ne 10 -or $row.p95_ms -ne 20 -or
    $row.max_ms -ne 20 -or $row.app_fps -ne 66.667 -or
    $row.event_ms -ne 9 -or $row.gc_max_ms -ne .4 -or $row.slow_pct -ne 50 -or
    $row.peak_mib -ne 64 -or $row.idle_mib -ne 32 -or $row.kib_frame -ne 2 -or
    $row.wake_ms -ne .5 -or $row.wake_present_ms -ne 4.5 -or $row.cpu_pct -ne .5) {
    throw 'Incorrect release summary'
}
'{"daybreak/gpu/calendar":{"p95_ms":19}}' | Set-Content "$root/limits.json"
Assert-Rejected 'p95_ms measured'
'{"daybreak/gpu/calendar":{"max_ms":19}}' | Set-Content "$root/limits.json"
Assert-Rejected 'max_ms measured'
'{"daybreak/gpu/calendar":{"hz":120}}' | Set-Content "$root/limits.json"
Assert-Rejected 'hz measured'
'{"sona/gpu/library":{"p95_ms":50}}' | Set-Content "$root/limits.json"
Assert-Rejected 'three matching runs'
"launch_ms=500","period_ns=20000000" | Set-Content "$dir/context.txt"
Assert-Rejected 'Display rate changed'
$valid = Get-Content "$dir/frames.log"
$valid -replace 'BACKEND gpu','BACKEND direct3d11' | Set-Content "$dir/frames.log"
Assert-Rejected 'unexpected renderer'
$valid -replace '200000 10000 10000','200000 10000 0' | Set-Content "$dir/frames.log"
Assert-Rejected 'Invalid timing'
$valid | Set-Content "$dir/frames.log"
'DONE 7' | Add-Content "$dir/frames.log"
Assert-Rejected 'Incomplete samples'
$valid | Set-Content "$dir/frames.log"
$valid -replace '^IDLE ', "SYNC calendar 1 4 7`nIDLE " | Set-Content "$dir/frames.log"
Assert-Rejected 'Serialized frames'
foreach ($trial in Get-ChildItem $root -Directory) {
    "launch_ms=500","period_ns=10000000" | Set-Content "$trial/context.txt"
    $valid -replace '^IDLE ', "STARTUP 100 300 800`nSYNC calendar 1 4 7`nSYNC calendar 2 5 8`nSYNC dismiss 3 6 9`nIDLE " |
        Set-Content "$trial/frames.log"
}
$probe = & $summary $root | Where-Object workload -eq 'daybreak/gpu/calendar'
if ($probe.flush_us -ne 2 -or $probe.submit_us -ne 5 -or $probe.gpu_wait_us -ne 8 -or
    $probe.window_us -ne 200 -or $probe.renderer_us -ne 500) { throw 'Incorrect GPU or startup markers' }
'PASS release metrics, GPU probes, idle rates, budgets, missing workloads, refresh mismatch and truncated traces'
