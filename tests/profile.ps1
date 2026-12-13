#Requires -Version 7.4
param([ValidateSet('windows','arm64-v8a','x86_64')][string]$Target='windows', [string]$Serial)
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot
$token = [guid]::NewGuid().ToString('N')
$id = "org.moi.profiling.t$token"
$project = "$root/build/checks/profile-$token"
$null = [IO.Directory]::CreateDirectory($project)
@{ name='Profile'; id=$id } | ConvertTo-Json | Set-Content "$project/moi.json"
Copy-Item "$root/tests/profile.ss" "$project/main.ss"
$env:MOI_PROFILE_HIDDEN = '1'
$flags = @()
if ($Target -ne 'windows') {
    $sdk = if ($env:MOI_SDK) { $env:MOI_SDK } else { "$HOME/.moi/sdk" }
    $adb = "$sdk/android/platform-tools/adb"
    if ($Serial -notmatch '^emulator-\d+$' -or
        (& $adb -s $Serial emu avd name | Select-Object -First 1).Trim() -ne 'moi16k') {
        throw 'Use the dedicated moi16k emulator'
    }
    $flags = @('-Serial',$Serial)
}
try {
    & "$root/moi.ps1" profile $project --target $Target --seconds 5 --output "$project/trace.json" @flags
    if ($LASTEXITCODE) { throw 'Profile failed' }
    $text = Get-Content "$project/trace.json" -Raw
    $trace = $text | ConvertFrom-Json
    if ($trace.schema -ne 1 -or $trace.frames -lt 6 -or $trace.samples.Count -gt 360 -or
        $trace.heap_ready_us -le 0 -or $trace.first_frame_us -lt $trace.heap_ready_us -or
        $trace.process_peak_kib -le 0 -or $trace.chez_bytes -le 0 -or $trace.chez_peak_bytes -lt $trace.chez_bytes -or
        $trace.gc_count -lt 1 -or $trace.gc_us -le 0 -or $text.Contains('private fixture')) {
        throw "Unexpected profile metadata in $project"
    }
    $totals = @{}
    $previous = 0
    foreach ($sample in $trace.samples) {
        if ($sample.Length -ne $trace.columns.Count -or $sample[1] -le $previous) { throw 'Invalid sample' }
        $previous = $sample[1]
        for ($i=0; $i -lt $sample.Length; $i++) {
            if ($sample[$i] -lt 0) { throw 'Negative duration' }
            $totals[$trace.columns[$i]] += $sample[$i]
        }
    }
    foreach ($key in 'frame_us','interval_us','layout_us','view_us','draw_us','present_us','semantics_us','gc_us') {
        if (!$totals[$key]) { throw "Missing $key in $project" }
    }
    if ($totals.views -lt 6 -or $totals.components -ne 1) { throw "Wrong rebuild counts in $project" }
    "PASS $Target profiling and GC, $($totals.views) views and one memoized child in $project"
} finally {
    if ($Target -ne 'windows') { & $adb -s $Serial uninstall "$id.moi_dev" | Out-Null }
}
