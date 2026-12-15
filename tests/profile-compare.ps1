#Requires -Version 7.0
param([Parameter(Mandatory)][string]$Baseline, [Parameter(Mandatory)][string]$Candidate,
      [ValidateSet('frame_us','interval_us','draw_us','layout_us','view_us','semantics_us',
                   'present_us','first_frame_us','process_peak_kib')][string]$Metric='draw_us',
      [ValidateRange(1,100)][int]$Percentile=95,
      [ValidateRange(1.0,100.0)][double]$MaxRatio=1.25, [string]$Pattern='*.json')
$ErrorActionPreference = 'Stop'
function Get-MoiPercentile([long[]]$Values, [double]$Fraction) {
    if (!$Values.Count) { return 0 }
    [Array]::Sort($Values)
    $Values[[int][Math]::Ceiling($Values.Length * $Fraction) - 1]
}
function Get-MoiTraceMetric($directory) {
    $values = @(foreach ($path in (Get-ChildItem -LiteralPath $directory -File -Filter $Pattern | Sort-Object Name)) {
        $trace = Get-Content -LiteralPath $path.FullName -Raw | ConvertFrom-Json
        if ($trace.schema -ne 1 -or !$trace.samples.Count) { throw "Invalid profile $path" }
        if ($Metric -in 'first_frame_us','process_peak_kib') {
            if ($trace.$Metric -le 0) { throw "Missing $Metric in $path" }
            $trace.$Metric
        } else {
            $i = [Array]::IndexOf($trace.columns, $Metric)
            if ($i -lt 0) { throw "Missing $Metric in $path" }
            $data = [long[]]@(foreach ($row in $trace.samples) {
                if ($row.Count -ne $trace.columns.Count -or $row[$i] -lt 0) { throw "Invalid row in $path" }
                if ($Metric -ne 'interval_us' -or $row[0] -gt 1) { $row[$i] }
            })
            if (!$data.Count) { throw "No samples for $Metric in $path" }
            Get-MoiPercentile $data ($Percentile/100.0)
        }
    })
    if ($values.Count -lt 3) { throw "Need at least three traces in $directory" }
    [Array]::Sort($values)
    ($values[[int][Math]::Floor(($values.Count-1)/2)] + $values[[int][Math]::Floor($values.Count/2)])/2.0
}
$before = Get-MoiTraceMetric $Baseline
$after = Get-MoiTraceMetric $Candidate
if ($before -le 0) { throw "No positive baseline for $Metric" }
"$Metric baseline $before candidate $after ratio $([Math]::Round($after/$before,3))"
if ($after -gt $before * $MaxRatio) { throw "Regression in $Metric" }
