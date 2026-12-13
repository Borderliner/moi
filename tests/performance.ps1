# Run on a dedicated Android emulator. A physical phone needs explicit opt-in.
param(
    [Parameter(Mandatory)][string]$Serial,
    [Parameter(Mandatory)][ValidateSet("arm64-v8a","x86_64")][string]$Abi,
    [Parameter(Mandatory)][string]$ApkDir,
    [Parameter(Mandatory)][string]$OutFile,
    [ValidateRange(1,30)][int]$Runs = 5,
    [switch]$Physical
)
$ErrorActionPreference = 'Stop'
$sdk = if ($env:MOI_SDK) { $env:MOI_SDK } else { Join-Path $HOME '.moi/sdk' }
$adb = Join-Path $sdk 'android/platform-tools/adb.exe'
$apk = Join-Path $ApkDir "moi-$Abi.apk"
$package = 'org.moi.scheme'
function Invoke-MoiDevice {
    $result = & $adb -s $Serial @args
    if ($LASTEXITCODE) { throw "ADB failed ($args)" }
    return ($result -join [Environment]::NewLine).Trim()
}
function Get-MoiStamp($log, $marker) {
    $m = [regex]::Matches($log, "(?m)^\s*(\d+)\.(\d{3})\s+.*" + [regex]::Escape($marker))
    if (!$m.Count) { throw "Missing $marker" }
    return [long]$m[-1].Groups[1].Value * 1000 + [long]$m[-1].Groups[2].Value
}
if ((Invoke-MoiDevice shell getprop sys.boot_completed) -ne '1') { throw 'Android is still booting' }
$emulated = (Invoke-MoiDevice shell getprop ro.kernel.qemu) -eq '1'
if ($emulated) {
    $profile = (Invoke-MoiDevice emu avd name).Split([char]10)[0].Trim()
    if ($profile -notin @('moi30','moiarm','moi16k')) { throw 'Use a moi test emulator' }
} elseif ($Physical) {
    $profile = 'physical'
} else { throw 'Pass -Physical to install and restart the demo on a phone' }
if ($Abi -notin (Invoke-MoiDevice shell getprop ro.product.cpu.abilist).Split(',')) { throw 'Unsupported ABI' }
# Alternating builds on a dedicated AVD requires allowing debug APK downgrades.
$install = if ($emulated) { Invoke-MoiDevice install -r -d $apk } else { Invoke-MoiDevice install -r $apk }
if ($install -notmatch 'Success') { throw 'APK could not be installed' }
$machine = if ($Abi -eq 'x86_64') {'ta6le'} else {'tarm64le'}
$results = foreach ($iteration in 1..$Runs) {
    $null = Invoke-MoiDevice shell am force-stop $package
    $launch = Invoke-MoiDevice shell "log -t MoiBench start; am start -W -n $package/.MoiActivity"
    if ($launch -notmatch 'Status: ok' -or $launch -notmatch 'LaunchState: COLD' -or
        $launch -notmatch 'TotalTime:\s*(\d+)') { throw $launch }
    $android = [int]$Matches[1]
    $processId = Invoke-MoiDevice shell pidof $package
    $deadline = (Get-Date).AddSeconds(60)
    do {
        $log = Invoke-MoiDevice logcat -d "--pid=$processId" -v epoch 'SDL/APP:V' '*:S'
        if ($log -match 'Unhandled Scheme error|Chez initialization or execution failed' -or
            (Invoke-MoiDevice shell "pidof $package || true") -ne $processId) {
            throw "Launch failed for $machine`n$log"
        }
        if ((Get-Date) -gt $deadline) { throw "Timed out waiting for $machine" }
        if ($log -match 'moi: (after GC: 42|first frame)') { break }
        Start-Sleep -Milliseconds 150
    } while ($true)
    if (!$log.Contains("($machine)")) { throw $log }
    $start = Get-MoiStamp (Invoke-MoiDevice logcat -d -v epoch 'MoiBench:I' '*:S') 'MoiBench: start'
    $heap = Get-MoiStamp $log 'moi: heap ready'
    $init = Get-MoiStamp $log 'moi: starting Chez'
    $frame = if ($log.Contains('moi: first frame')) { (Get-MoiStamp $log 'moi: first frame') - $start }
    if ($init -lt $start -or $heap -lt $init -or
        ($null -ne $frame -and $frame -lt ($heap - $start))) { throw 'Invalid startup timestamps' }
    Start-Sleep -Seconds 1
    $memory = Invoke-MoiDevice shell dumpsys meminfo -s $processId
    if ($memory -notmatch 'TOTAL PSS:\s*(\d+)') { throw $memory }
    $sample = [ordered]@{android_ms=$android; heap_ms=$heap-$init; to_heap_ms=$heap-$start
                         first_frame_ms=$frame; pss_kib=[int]$Matches[1]}
    Write-Host ($sample | ConvertTo-Json -Compress)
    $sample
}
$report = [ordered]@{profile=$profile; abi=$Abi; android=(Invoke-MoiDevice shell getprop ro.build.version.release)
    page_bytes=[int](Invoke-MoiDevice shell getconf PAGE_SIZE); apk_bytes=(Get-Item $apk).Length
    sha256=(Get-FileHash $apk).Hash.ToLowerInvariant(); samples=@($results)}
$report | ConvertTo-Json -Depth 4 | Set-Content -LiteralPath $OutFile -Encoding utf8
