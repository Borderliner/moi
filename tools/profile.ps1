function Get-MoiPercentile([long[]]$Values, [double]$Fraction) {
    if (!$Values.Count) { return 0 }
    [Array]::Sort($Values)
    $Values[[int][Math]::Ceiling($Values.Length * $Fraction) - 1]
}

function Write-MoiProfile([string]$json) {
    if (!$json.StartsWith('{')) { throw "Cannot read profile. $json" }
    $data = ConvertFrom-Json -InputObject $json -AsHashtable
    if ($data.schema -ne 1 -or !$data.frames -or !$data.samples.Count) { throw 'No completed frames in this session.' }
    $path = $Output
    if (!$path) { $path = Join-Path $root "build/profiles/$buildTarget-$([guid]::NewGuid().ToString('N')).json" }
    $null = [IO.Directory]::CreateDirectory((Split-Path $path))
    [IO.File]::WriteAllText($path,$json)
    "Profile $buildTarget | $($data.frames) frames | last $($data.samples.Count) samples"
    'Startup   heap ready {0:N1} ms   first frame {1:N1} ms' -f ($data.heap_ready_us/1000), ($data.first_frame_us/1000)
    'Memory    process peak {0:N1} MiB   Chez {1:N1} MiB   Chez peak {2:N1} MiB' -f ($data.process_peak_kib/1024), ($data.chez_bytes/1MB), ($data.chez_peak_bytes/1MB)
    'GC        {0} collections   {1:N2} ms total' -f $data.gc_count, ($data.gc_us/1000)
    $indices = @{}
    for ($i = 0; $i -lt $data.columns.Count; $i++) { $indices[$data.columns[$i]] = $i }
    $views = $components = $gcMax = 0
    foreach ($row in $data.samples) {
        $views += $row[$indices.views]
        $components += $row[$indices.components]
        $gcMax = [Math]::Max([long]$gcMax,[long]$row[$indices.gc_us])
    }
    'Window    {0} view builds   {1} component builds   {2:N2} ms max GC per interval' -f $views,$components,($gcMax/1000)
    'Milliseconds          p50        p95        max'
    foreach ($key in 'frame','interval','update','view','layout','semantics','draw','present') {
        if (!$indices.ContainsKey("${key}_us")) { continue }
        $values = [long[]]@(foreach ($row in $data.samples) {
            if ($key -ne 'interval' -or $row[0] -gt 1) { $row[$indices["${key}_us"]] }
        })
        if (!$values.Count) { continue }
        $p50 = Get-MoiPercentile $values .50
        $p95 = Get-MoiPercentile $values .95
        '{0,-15}{1,10:N3} {2,10:N3} {3,10:N3}' -f $key,($p50/1000),($p95/1000),($values[-1]/1000)
    }
    "Trace $path"
}
