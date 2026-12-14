#Requires -Version 7.4
# Start a new PowerShell process. Android uses only the disposable package below.
param(
    [ValidateSet('windows','arm64-v8a','x86_64')][string]$Target = 'windows',
    [string]$Serial, [ValidateRange(1,30)][int]$Runs = 5
)
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot
$work = Join-Path $root "build/renderer/$Target-$([guid]::NewGuid().ToString('N'))"
$null = [IO.Directory]::CreateDirectory($work)
"Renderer results in $work"
$project = Join-Path $work 'Daybreak'
$null = [IO.Directory]::CreateDirectory($project)
foreach ($part in 'day','assets') { Copy-Item "$root/examples/daybreak/$part" $project -Recurse }
Copy-Item "$PSScriptRoot/renderer-profile.ss" "$project/main.ss"
$id = 'org.moi.bench.render'
$pins = (Get-Content "$root/examples/daybreak/moi.json" -Raw | ConvertFrom-Json).dependencies
@{id=$id;name='moi renderer benchmark';dependencies=$pins} | ConvertTo-Json -Depth 10 | Set-Content "$project/moi.json"
$sdk = if ($env:MOI_SDK) { $env:MOI_SDK } else { "$HOME/.moi/sdk" }
$adb = "$sdk/android/platform-tools/adb"
if ($IsWindows) { $adb += '.exe' }
$android = $Target -ne 'windows'
function Invoke-MoiAdb {
    & $adb -s $Serial @args
    if ($LASTEXITCODE) { throw "adb failed ($args)" }
}
if ($android) {
    if (!$Serial) { throw 'Pass -Serial for an unlocked test device.' }
    if (Invoke-MoiAdb shell pm list packages $id | Where-Object { $_.Trim() -eq "package:$id" }) {
        throw "$id is already installed. Refusing to overwrite it."
    }
    Invoke-MoiAdb shell getprop ro.product.model | Set-Content "$work/device.txt"
}
$env:MOI_RENDER_BENCHMARK = '1'
$env:SDL_RENDER_DRIVER = $null
$backends = 'default','gpu'
foreach ($r in $backends) {
    if (!$android -and $r -eq 'gpu') { continue }
    & pwsh -NoLogo -NoProfile -File "$root/moi.ps1" build $project -Target $Target -Renderer $r *> "$work/build-$r.log"
    if ($LASTEXITCODE) { Get-Content "$work/build-$r.log" -Tail 16; throw "Build failed on $r." }
    if ($android) { Copy-Item "$root/build/moi-$Target.apk" "$work/$r.apk" }
    else { Expand-Archive "$root/build/moi-windows-x64.zip" "$work/windows" }
}
$installed = $false
try {
    for ($i = 1; $i -le $Runs; ++$i) {
        if ($i -gt 1) { [array]::Reverse($backends) }
        foreach ($r in $backends) {
            $dir = "$work/$i-$r"
            $null = [IO.Directory]::CreateDirectory($dir)
            if ($android) {
                Invoke-MoiAdb install -r "$work/$r.apk"
                $installed = $true
                Invoke-MoiAdb shell am force-stop $id
                Invoke-MoiAdb shell am start -W -n "$id/org.moi.scheme.MoiActivity" | Set-Content "$dir/launch.txt"
                $appPid = (Invoke-MoiAdb shell pidof $id).Trim()
                if ($appPid -notmatch '^\d+$') { throw 'No benchmark process.' }
                for ($poll=0; $poll -lt 30; ++$poll) {
                    Start-Sleep -Seconds 1
                    $log = (Invoke-MoiAdb logcat -d "--pid=$appPid" -s SDL/APP:V) -join [Environment]::NewLine
                    if ($log -match 'BENCH DONE|Unhandled Scheme error') { break }
                }
                $log | Set-Content "$dir/render.log"
                foreach ($name in 'calendar','editor') {
                    & $adb -s $Serial exec-out run-as $id cat "files/$name.png" > "$dir/$name.png"
                    if ($LASTEXITCODE) { throw "Missing $name.png" }
                }
            } else {
                $env:MOI_RENDERER = $r
                $p = Start-Process "$work/windows/moi.exe" -WindowStyle Hidden -PassThru -WorkingDirectory $dir -RedirectStandardError "$dir/render.log"
                if (!$p.WaitForExit(30000)) { $p.Kill(); throw "Timed out on $r" }
                if ($p.ExitCode) { throw "Process failed in $dir" }
                $log = Get-Content -Raw "$dir/render.log"
            }
            if ($log -notmatch 'BENCH DONE' -or $log -match 'capture failed' -or
                $log -notmatch 'moi: BENCH (\S+) ([\d.]+) (\d+)') { throw "Incomplete run in $dir" }
            $row = [ordered]@{run=$i;requested=$r;backend=$Matches[1];startup_ms=$Matches[2];peak_kib=$Matches[3]}
            if ($r -eq 'gpu' -and $row.backend -ne 'gpu') { throw "GPU unavailable. Inspect $dir/render.log" }
            if ($row.peak_kib -eq '0') { throw 'Peak memory unavailable.' }
            $n = 0
            foreach ($phase in 'calendar_open','calendar_close','editor_open','editor_close') {
                if ($log -notmatch "moi: PHASE $n (\d+) ([\d.]+) ([\d.]+) ([\d.]+)") { throw "Missing $phase" }
                $row["$($phase)_frames"] = $Matches[1]
                $row["$($phase)_median"] = $Matches[2]
                $row["$($phase)_p95"] = $Matches[3]
                $row["$($phase)_max"] = $Matches[4]
                ++$n
            }
            foreach ($name in 'calendar','editor') {
                $img = [IO.File]::ReadAllBytes("$dir/$name.png")
                if ($img.Length -lt 3000 -or $img[0] -ne 137) { throw "Invalid $name in $dir" }
            }
            [pscustomobject]$row | Export-Csv -Append "$work/frames.csv"
            "PASS $i $($row.backend) startup $($row.startup_ms) ms peak $($row.peak_kib) KiB"
        }
    }
} finally {
    if ($installed) { Invoke-MoiAdb uninstall $id }
}
