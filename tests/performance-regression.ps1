# Test the benchmark comparison without depending on runner speed or an emulator.
#Requires -Version 7.0
$ErrorActionPreference = 'Stop'
$baseline = [IO.Path]::GetTempFileName()
$candidate = [IO.Path]::GetTempFileName()
function Test-MoiComparison($change, $expected) {
    $test = Get-Content -Raw -LiteralPath $baseline | ConvertFrom-Json
    & $change $test
    $test | ConvertTo-Json -Depth 4 | Set-Content -LiteralPath $candidate
    try {
        & "$PSScriptRoot/compare-performance.ps1" $baseline $candidate 6>$null
    } catch {
        if ($expected -and $_.Exception.Message -like $expected) { return }
        throw
    }
    if ($expected) { throw "Comparison missed $expected" }
}
try {
    $samples = foreach ($i in 1..6) {
        @{android_ms=350; heap_ms=500; to_heap_ms=900; first_frame_ms=920; pss_kib=64000}
    }
    $report = @{profile='moi16k'; android='15'; abi='x86_64'; page_bytes=16384
                apk_bytes=5000000; samples=$samples}
    $report | ConvertTo-Json -Depth 4 | Set-Content -LiteralPath $baseline

    Test-MoiComparison { param($r) $r.samples[0].first_frame_ms = 3000 } $null
    Test-MoiComparison { param($r) $r.page_bytes = 4096 } 'Incompatible page_bytes'
    Test-MoiComparison { param($r) $r.apk_bytes = 5500000 } 'Regression in apk_bytes'
    Test-MoiComparison { param($r) $r.samples[0].first_frame_ms = $null } 'Invalid first_frame_ms'
    Test-MoiComparison { param($r) $r.samples[0].heap_ms = 910 } 'Invalid launch timestamps'
    Test-MoiComparison { param($r) foreach ($s in $r.samples) { $s.pss_kib = 75000 } } 'Regression in pss_kib'
    Test-MoiComparison { param($r) foreach ($s in $r.samples) { $s.first_frame_ms = 1300 } } 'Regression in first_frame_ms'
    # A faster heap can hide a new delay before Chez starts.
    Test-MoiComparison { param($r) foreach ($s in $r.samples) { $s.heap_ms = 300 } } 'Regression in before_chez_ms'
    foreach ($s in $samples) { $s.first_frame_ms = $null }
    $report | ConvertTo-Json -Depth 4 | Set-Content -LiteralPath $baseline
    Test-MoiComparison { param($r) foreach ($s in $r.samples) { $s.first_frame_ms = 930 } } $null
    Write-Host 'PASS Android performance comparison checks'
} finally {
    Remove-Item -LiteralPath $baseline, $candidate
}
