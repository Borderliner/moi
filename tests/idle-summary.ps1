# Whole-device estimate using trapezoidal integration between samples.
param([Parameter(Mandatory)][string]$Path)
$ErrorActionPreference = 'Stop'
$rows = Import-Csv -LiteralPath $Path
if (($rows.interval | Select-Object -Unique) -join ',' -ne '0,1,2,3') { throw 'Expected four ordered intervals' }
foreach ($i in 0..3) {
    $part = @($rows | Where-Object interval -eq "$i")
    $cap = @(100,500,500,100)[$i]
    $last = $part[-1]
    if ($part[0].elapsed_ms -ne '0' -or [int]$last.elapsed_ms -lt 60000 -or [int]$last.waits -le 0) {
        throw "Incomplete interval $i"
    }
    $energy = 0.0
    $previous = $null
    foreach ($row in $part) {
        $ms = [int]$row.elapsed_ms
        $power = -[double]$row.current_uA * [int]$row.voltage_mV / 1e6
        if ($row.limit_ms -ne "$cap" -or [int]$row.current_uA -eq [int]::MinValue -or [int]$row.voltage_mV -le 0) {
            throw "Unsupported reading in interval $i"
        }
        if ($null -ne $previous) {
            $dt = $ms - $previous
            if ($dt -le 0 -or $dt -gt 5000) { throw "Sampling gap in interval $i" }
            $energy += ($previousPower + $power) * 0.5 * $dt
        }
        $previousPower = $power
        $previous = $ms
    }
    [pscustomobject]@{
        interval=$i; limit_ms=$cap; duration_ms=$ms; waits=[int]$last.waits
        mean_mW=[math]::Round($energy / $ms, 1); energy_mWh=[math]::Round($energy / 3600000, 2)
    }
}
