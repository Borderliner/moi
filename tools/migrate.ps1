# Always preview first. A conversion writes a sibling copy, never the source.
function Invoke-MoiMigration($path, $destination) {
    $PSNativeCommandUseErrorActionPreference = $false
    if (!$path -or !(Test-Path -LiteralPath $path)) { throw 'Pass a .moi or Scheme file or project directory to migrate.' }
    $item = Get-Item -LiteralPath $path
    if ($destination -and (Test-Path -LiteralPath $destination)) { throw "Already exists, leaving it untouched. $destination" }
    $single = !$item.PSIsContainer
    if ($single) {
        if ($item.Extension -notin '.moi','.ss','.sls','.sps','.scm') { throw 'Expected a .moi or Scheme source file.' }
        if ($destination -and [IO.Path]::GetExtension($destination) -cne '.moi') { throw 'Choose a .moi output file.' }
        $files = @($item)
    } else {
        if (!(Test-Path -LiteralPath "$path/moi.json" -PathType Leaf)) { throw "Missing $path/moi.json" }
        if ($destination -and [IO.Path]::GetRelativePath($path,$destination) -notmatch '^\.\.([\\/]|$)|^[A-Za-z]:') {
            throw 'Choose an output directory outside the project.'
        }
        $files = @(Get-ChildItem -LiteralPath $path -File -Recurse | Where-Object {
            !$_.LinkType -and [IO.Path]::GetRelativePath($path,$_.FullName) -notmatch '(^|[\\/])(build|dist|\.[^\\/]+)([\\/]|$)'
        })
    }
    $jobs = @()
    $review = $false
    $targets = @{}
    foreach ($file in $files) {
        $relative = if ($single) { $file.Name } else { [IO.Path]::GetRelativePath($path,$file.FullName) }
        $convert = $single -or ($file.Extension -in '.moi','.sls','.ss' -and $relative -notmatch '^assets[\\/]')
        if ($convert) {
            & $scheme --script tools/migrate.ss $file.FullName
            if ($LASTEXITCODE -eq 2) { $review = $true }
            elseif ($LASTEXITCODE) { throw "Cannot read $relative" }
            $relative = [IO.Path]::ChangeExtension($relative, '.moi')
        }
        if ($targets.ContainsKey($relative)) { throw "Conflicting output paths for $relative" }
        $targets[$relative] = $true
        $jobs += @{Source=$file.FullName; Relative=$relative; Convert=$convert}
    }
    if (!$destination) { 'Preview only. Use --output with a new path to create a copy.'; return }
    if ($review) { throw 'Resolve REVIEW items before converting. No output written.' }
    foreach ($job in $jobs) {
        $target = if ($single) { $destination } else { Join-Path $destination $job.Relative }
        $null = [IO.Directory]::CreateDirectory((Split-Path $target))
        if ($job.Convert) {
            Invoke-MoiTool $scheme --script tools/migrate.ss $job.Source $target | Out-Null
        } else {
            [IO.File]::Copy($job.Source, $target, $false)
        }
    }
    "Created $destination"
}
