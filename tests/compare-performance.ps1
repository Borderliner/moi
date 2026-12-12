# Compare reports made on the same device under similar load.
param(
    [Parameter(Mandatory)][string]$Baseline,
    [Parameter(Mandatory)][string]$Candidate
)
$ErrorActionPreference = 'Stop'
$before = Get-Content -Raw -LiteralPath $Baseline | ConvertFrom-Json
$after = Get-Content -Raw -LiteralPath $Candidate | ConvertFrom-Json
foreach ($key in 'profile','android','abi','page_bytes') {
    if (!$before.$key -or $before.$key -ne $after.$key) { throw "Incompatible $key" }
}
if ($before.samples.Count -lt 5 -or $before.samples.Count -ne $after.samples.Count) {
    throw 'Use an equal number of launches, at least five per build'
}
foreach ($report in $before, $after) {
    foreach ($sample in $report.samples) {
        if ($null -eq $sample.heap_ms -or $null -eq $sample.to_heap_ms -or
            $sample.heap_ms -gt $sample.to_heap_ms -or
            ($null -ne $sample.first_frame_ms -and $sample.first_frame_ms -lt $sample.to_heap_ms)) {
            throw 'Invalid launch timestamps'
        }
        # Derive this per launch so 0.1.2 reports work without conversion.
        $sample | Add-Member -Force NoteProperty before_chez_ms ($sample.to_heap_ms - $sample.heap_ms)
    }
}
function Get-MoiMedian($report, $key) {
    $values = @($report.samples | ForEach-Object {
        if ($null -eq $_.$key -or $_.$key -lt 0) { throw "Invalid $key" }
        [double]$_.$key
    } | Sort-Object)
    $middle = [int][math]::Floor($values.Count / 2)
    if ($values.Count % 2) { return $values[$middle] }
    return ($values[$middle - 1] + $values[$middle]) / 2
}
$failures = @()
foreach ($key in 'apk_bytes','pss_kib','android_ms','before_chez_ms','heap_ms','to_heap_ms','first_frame_ms') {
    if ($key -eq 'apk_bytes') {
        $old = [long]$before.apk_bytes
        $new = [long]$after.apk_bytes
        if ($old -le 0 -or $new -le 0) { throw 'Invalid APK size' }
        $margin = $old * .05
    } else {
        # Through 0.1.1 the demo did not report the first frame.
        if ($key -eq 'first_frame_ms' -and
            !($before.samples | Where-Object { $null -ne $_.first_frame_ms })) { continue }
        $old = Get-MoiMedian $before $key
        $new = Get-MoiMedian $after $key
        $margin = if ($key -eq 'pss_kib') { [math]::Max(2048.0, $old * .10) }
                  else { [math]::Max(100.0, $old * .25) }
    }
    Write-Host "$key  $old -> $new"
    if ($new -gt $old + $margin) { $failures += $key }
}
if ($failures) { throw "Regression in $($failures -join ', ')" }
