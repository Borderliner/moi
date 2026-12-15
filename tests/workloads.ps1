#Requires -Version 7.4
# Start in a fresh pwsh. Only the disposable SDK copy includes the recorder.
param(
    [ValidateSet('windows','arm64-v8a','x86_64')][string]$Target = 'windows',
    [string]$Serial, [ValidateRange(1,20)][int]$Runs = 5, [switch]$CompareRenderers, [switch]$Battery,
    [ValidateSet('daybreak','folio','sona')][string[]]$App = @('daybreak','folio','sona'),
    [switch]$SyncProbe, [switch]$SystemTrace
)
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot
$work = Join-Path $root "build/workloads/$([guid]::NewGuid().ToString('N').Substring(0,8))"
$null = [IO.Directory]::CreateDirectory($work)
$phone = $Target -ne 'windows'
if ($SystemTrace -and (!$phone -or $Battery -or $SyncProbe)) { throw 'Use -SystemTrace with ordinary Android workloads.' }
if ($SyncProbe) {
    if ($Battery -or $CompareRenderers) { throw 'Use -SyncProbe alone for serialized Sona frames.' }
    $App = @('sona')
}
if ($Battery) {
    if (!$phone -or $CompareRenderers) { throw 'Use -Battery alone on an unlocked Android device.' }
    $App = @('daybreak')
    $Runs = 1
}
$sdk = if ($env:MOI_SDK) { $env:MOI_SDK } else { "$HOME/.moi/sdk" }
$adb = "$sdk/android/platform-tools/adb"
function Invoke-Device {
    & $adb -s $Serial @args
    if ($LASTEXITCODE) { throw "ADB failed ($args)" }
}
function Set-FixtureText($path, $from, $to) {
    $text = [IO.File]::ReadAllText($path)
    if (!$text.Contains($from)) { throw "Outdated fixture in $path, missing $from" }
    [IO.File]::WriteAllText($path, $text.Replace($from,$to))
}
if ($phone) {
    if (!$Serial) { throw 'Use -Serial with an unlocked test device.' }
    if ($Target -notin (Invoke-Device shell getprop ro.product.cpu.abilist).Split(',')) { throw 'Unsupported ABI' }
}
"Workload results in $work"
function Initialize-WorkloadSdk {
    # Work from tracked paths, including local edits. No changes to the SDK being tested.
    $paths = git -C $root ls-files android native scheme tools packages assets LICENSE UNICODE-LICENSE.txt moi.ps1
    if ($LASTEXITCODE) { throw 'Run this test in a git checkout.' }
    foreach ($path in $paths) {
        $null = [IO.Directory]::CreateDirectory((Split-Path "$copy/$path"))
        [IO.File]::Copy("$root/$path", "$copy/$path")
    }
    Copy-Item "$PSScriptRoot/workloads/trace.sls" "$copy/tools/production/moi/private/"
    Copy-Item "$PSScriptRoot/workloads/metrics.h" "$copy/native/"
    $main = "$copy/native/main.c"
    Set-FixtureText $main 'static int handled;' 'static int handled;
#include "metrics.h"'
    Set-FixtureText $main 'BIND(moi_log);' 'BIND(bench_section); BIND(bench_clock); BIND(bench_emit); BIND(bench_quit); BIND(bench_snapshot); BIND(bench_idle); BIND(bench_swipe); BIND(moi_log);'
    Set-FixtureText $main 'SDL_AddEventWatch(lifecycle, NULL);' 'bench_init = bench_clock(0); SDL_AddEventWatch(lifecycle, NULL);'
    Set-FixtureText $main 'const char *choice = SDL_GetHint' 'bench_window = bench_clock(0); const char *choice = SDL_GetHint'
    Set-FixtureText $main 'moi_canvas_init(window, renderer);' 'bench_renderer = bench_clock(0); moi_canvas_init(window, renderer);'
    if ($phone) {
        Set-FixtureText "$copy/native/CMakeLists.txt" 'main PRIVATE log)' 'main PRIVATE log android)'
        Set-FixtureText "$copy/android/app/src/main/AndroidManifest.xml" '<activity android:name=' '<profileable android:shell="true"/>
        <activity android:name='
    }
    Set-FixtureText $main 'while (SDL_PollEvent(&e)) {' 'while (SDL_PollEvent(&e)) {
        if (bench_received(&e)) return 5;'
    Set-FixtureText $main 'bool ok = SDL_RenderPresent(renderer);' 'bench_readback();
    bench_section("moi present");
    bool ok = SDL_RenderPresent(renderer);
    bench_section("");
    if (ok && probe_dispatch && !probe_present) probe_present = SDL_GetPerformanceCounter();'
    Set-FixtureText $main 'int main(int argc, char **argv) {' 'int main(int argc, char **argv) {
    bench_start = SDL_GetPerformanceCounter();'
    Set-FixtureText $main 'Sscheme_init(fatal_chez);' 'bench_chez = bench_clock(0); Sscheme_init(fatal_chez);'
    Set-FixtureText $main 'Sbuild_heap(NULL, register_api);' 'Sbuild_heap(NULL, register_api); bench_heap = bench_clock(0);'
    Set-FixtureText $main 'presented = true;' 'presented = true; bench_frame = bench_clock(0);'
    Set-FixtureText $main 'SDL_Log("moi: cannot show window: %s", SDL_GetError());' 'SDL_Log("moi: cannot show window: %s", SDL_GetError());
        else bench_shown();'

    if ($SyncProbe) {
        Set-FixtureText $main '#include "metrics.h"' '#define BENCH_SYNC
#include "metrics.h"'
        Set-FixtureText $main 'bool ok = SDL_RenderPresent(renderer);' 'SDL_GPUDevice *device = SDL_GetGPURendererDevice(renderer);
    Uint64 a = bench_clock(0);
    if (!device || !SDL_FlushRenderer(renderer)) abort();
    Uint64 b = bench_clock(0);
    bool ok = SDL_RenderPresent(renderer);
    Uint64 c = bench_clock(0);
    if (!ok || !SDL_WaitForGPUIdle(device)) abort();
    bench_flush = b - a;
    bench_submit = c - b;
    bench_wait = bench_clock(0) - c;'
        Set-FixtureText "$copy/tools/production/moi/private/trace.sls" '(set! previous now)' '(note! (format "SYNC ~a ~a ~a ~a" phase (sample 9) (sample 10) (sample 11)))
        (set! previous now)'
    }
    if ($Battery) {
        $java = "$copy/android/app/src/main/java/org/moi/scheme"
        Copy-Item "$PSScriptRoot/workloads/IdleSampler.java" $java
        Set-FixtureText "$java/MoiActivity.java" 'super.onCreate(state);' 'super.onCreate(state); new IdleSampler(this);'
        Set-FixtureText $main 'static void moi_wait(int ms) {' 'static SDL_AtomicInt cap, waits;
JNIEXPORT jint JNICALL Java_org_moi_scheme_IdleSampler_waitLimit(JNIEnv *env, jclass cls, jint limit) {
    (void)env; (void)cls;
    if (limit) {
        SDL_SetAtomicInt(&cap, limit);
        SDL_SetAtomicInt(&waits, 0);
    }
    return SDL_GetAtomicInt(&waits);
}
static void moi_wait(int ms) {
    int limit = SDL_GetAtomicInt(&cap);
    if (limit) ms = SDL_min(ms, limit);
    SDL_AddAtomicInt(&waits, 1);'
    }
}

function Invoke-BatteryTrial($id) {
    Invoke-Device shell am start -W -n "$id/org.moi.scheme.MoiActivity"
    $file = "/sdcard/Android/data/$id/files/idle.csv"
    Start-Sleep -Seconds 4
    $pidText = Invoke-Device shell pidof $id
    if (!(Invoke-Device logcat -d "--pid=$pidText" 'SDL/APP:I' '*:S' | Select-String 'moi: first frame')) {
        throw 'Daybreak failed to start'
    }
    'Unplug USB, keep Daybreak in focus and reconnect after Complete (about 4.5 minutes).'
    $timeout = [Diagnostics.Stopwatch]::StartNew()
    while ($timeout.Elapsed.TotalMinutes -lt 15) {
        Start-Sleep -Seconds 4
        if ((& $adb devices) -notcontains "$Serial`tdevice") { continue }
        $last = Invoke-Device shell tail -1 $file
        if ($last -and $last -notmatch '^(interval|[0-9]),') {
            Invoke-Device pull $file "$work/idle.log"
            if ($last -ne 'Complete') { throw $last }
            Get-Content "$work/idle.log" | Select-Object -SkipLast 1 | Set-Content "$work/idle.csv"
            "PASS battery samples in $work/idle.csv"
            return
        }
    }
    throw "Battery trial timed out. If disconnected, reconnect and uninstall $id."
}

function New-Workload($name, $id, $renderers) {
    $project = "$scratch/$name"
    $null = [IO.Directory]::CreateDirectory($project)
    $source = "$root/examples/$name"
    $cfg = Get-Content "$source/moi.json" -Raw | ConvertFrom-Json -AsHashtable
    $cfg.id = $id
    $cfg.version = '0.1.0'
    $cfg.versionCode = 1
    $cfg.executable = 'Workload'
    $cfg.Remove('linkScheme')
    $cfg | ConvertTo-Json -Depth 10 | Set-Content "$project/moi.json"
    foreach ($part in 'assets','day','folio','sona','icon.png','icon.ico') {
        if (Test-Path "$source/$part") { Copy-Item "$source/$part" $project -Recurse }
    }
    Copy-Item "$PSScriptRoot/workloads/$name.ss" "$project/main.ss"
    if ($Battery) { Set-FixtureText "$project/main.ss" "(m:with-effects s (m:after 'open .35))" 's' }
    if ($name -eq 'folio') {
        $null = [IO.Directory]::CreateDirectory("$project/bench")
        '(library (bench scroll) (export offset) (import (chezscheme)) (define offset (make-parameter 0)))' |
            Set-Content "$project/bench/scroll.sls"
        $view = "$project/folio/view.moi"
        Set-FixtureText $view '(open folio/model)' '(open bench/scroll) (open folio/model)'
        Set-FixtureText $view "(view/memo 'notes items" "(view/memo 'notes (cons (offset) items)"
        $list = "(view/lazy-column 'notes (list->vector items) note-id card 106)"
        Set-FixtureText $view $list "(view/scroll-to (offset) (offset) $list)"
    }
    if ($name -eq 'sona') {
        $null = [IO.Directory]::CreateDirectory("$project/tests")
        Copy-Item "$source/tests/fixtures" "$project/tests" -Recurse
        Copy-Item "$source/tests/media/*" "$project/assets" -Recurse -Force
        Set-FixtureText "$project/sona/app.moi" '(export run-sona)' '(export run-sona update)'
        Set-FixtureText "$project/sona/app.moi" '(canvas/window-size! 1040 762)' '(canvas/window-size! 390 720)'
    }
    foreach ($r in $renderers) {
        $options = if ($r -ne 'app') { @('-Renderer',$r) } else { @() }
        & pwsh -NoProfile -File "$copy/moi.ps1" build $project -Target $Target -Release @options *> "$work/$name-$r.log"
        if ($LASTEXITCODE) { Get-Content "$work/$name-$r.log" -Tail 16; throw "Failed to build $name" }
        $base = "$copy/build/release/$id"
        if ($phone) { Copy-Item "$base/$id-0.1.0-$Target.apk" "$scratch/$name/$r.apk" }
        else { [IO.Compression.ZipFile]::ExtractToDirectory("$base/Workload-0.1.0-windows-x64.zip","$scratch/$name/$r") }
    }
}
function Invoke-SystemTrace($id, $name, $dir) {
    # Separate run so tracing, shell input and the extra views cannot affect budgets.
    $trial = 'moi-' + [guid]::NewGuid().ToString('N')
    $config = "/data/misc/perfetto-configs/$trial.cfg"
    $trace = "/data/misc/perfetto-traces/$trial.pftrace"
    @"
buffers { size_kb: 32768 fill_policy: RING_BUFFER }
duration_ms: 9000
data_sources { config { name: "android.surfaceflinger.frametimeline" } }
data_sources { config { name: "linux.ftrace" ftrace_config {
    atrace_categories: "gfx" atrace_categories: "view" atrace_categories: "input"
    atrace_apps: "$id"
} } }
"@ | Set-Content "$dir/trace.cfg" -Encoding ascii
    Invoke-Device shell am force-stop $id
    try {
        Invoke-Device push "$dir/trace.cfg" $config
        Invoke-Device shell perfetto --background-wait --txt -c $config -o $trace
        $time = [Diagnostics.Stopwatch]::StartNew()
        Invoke-Device shell am start -W -n "$id/org.moi.scheme.MoiActivity"
        $pidText = Invoke-Device shell pidof $id
        if ($name -eq 'daybreak') {
            # Wait for the scripted calendar to finish. Only tap our focused window.
            for ($n=0; $n -lt 30; ++$n) {
                if (Invoke-Device logcat -d "--pid=$pidText" 'SDL/APP:I' '*:S' | Select-String 'moi: first frame') { break }
                Start-Sleep -Milliseconds 100
            }
            if ($n -eq 30) { throw 'Daybreak never presented' }
            Start-Sleep -Milliseconds 2050
            $size = Invoke-Device shell wm size | Select-Object -Last 1
            if ($size -notmatch '(\d+)x(\d+)') { throw 'Missing screen size' }
            $x = [int]([double]$Matches[1]*.32)
            $y = [int]([double]$Matches[2]*.12)
            Invoke-Device shell "dumpsys window | grep mCurrentFocus | grep -F '$id/' && input tap $x $y"
        }
        Start-Sleep -Milliseconds ([math]::Max(0, 9600 - $time.ElapsedMilliseconds))
        Invoke-Device pull $trace "$dir/system.pftrace"
        if ($name -eq 'daybreak' -and !(Invoke-Device logcat -d "--pid=$pidText" 'SDL/APP:I' '*:S' |
            Select-String 'WORKLOAD FRAME touch ')) { throw 'Calendar touch did not reach a frame' }
    } finally { Invoke-Device shell rm -f $trace $config }
}

function Invoke-AndroidWorkload($id, $name, $dir) {
    $null = Invoke-Device shell am force-stop $id
    $marker = [guid]::NewGuid().ToString('N')
    $launch = Invoke-Device shell "log -t MoiTrial $marker; am start -W -n $id/org.moi.scheme.MoiActivity"
    if (!($launch -match 'LaunchState: COLD')) { throw "Expected a cold start, got $launch" }
    $processId = (Invoke-Device shell pidof $id).Trim()
    $period = Invoke-Device shell 'dumpsys SurfaceFlinger --latency | head -1'
    if ($period -notmatch '^[1-9]\d*$') { throw 'Cannot determine display refresh period' }
    $launch | Set-Content "$dir/launch.txt"
    if ($name -eq 'daybreak') {
        Start-Sleep -Milliseconds 2600
        Invoke-Device shell dumpsys meminfo -s $processId | Set-Content "$dir/memory.txt"
        # A charging phone reports net device charge, not the app's energy.
        Invoke-Device shell 'dumpsys battery | sed -n "1,20p"' | Select-String 'Charge counter:|USB powered:' |
            Set-Content "$dir/battery.txt"
        Start-Sleep -Milliseconds 1750
        Invoke-Device shell 'dumpsys battery | sed -n "1,20p"' | Select-String 'Charge counter:|USB powered:' |
            Add-Content "$dir/battery.txt"
    }
    for ($i=0; $i -lt 40; ++$i) {
        Start-Sleep -Milliseconds 400
        $log = Invoke-Device logcat -d "--pid=$processId" -v epoch 'SDL/APP:V' '*:S'
        if ($log -match 'WORKLOAD DONE|Unhandled Scheme error|Chez initialization or execution failed') { break }
    }
    $log | Set-Content "$dir/app.log"
    if ($log -match 'Snapshot failed|Unhandled Scheme error|Chez initialization or execution failed') {
        throw "Workload error, inspect $dir/app.log"
    }
    if ($name -eq 'daybreak') {
        Invoke-Device pull "/sdcard/Android/data/$id/files/calendar.png" "$dir/calendar.png"
    }
    if (!($log -match 'WORKLOAD DONE')) { throw "No completed workload in $dir" }
    Invoke-Device pull "/sdcard/Android/data/$id/files/frames.log" "$dir/frames.log"
    $mark = (Invoke-Device logcat -d -v epoch 'MoiTrial:I' '*:S' | Where-Object { $_ -match $marker })
    $first = ($log | Where-Object { $_ -match 'moi: first frame' } | Select-Object -First 1)
    if (!$mark -or !$first) { throw 'Missing launch or first present marker' }
    $ms = [math]::Round(1000 * ([double]$first.Trim().Split(' ')[0] - [double]$mark.Trim().Split(' ')[0]))
    "launch_ms=$ms","period_ns=$period" | Set-Content "$dir/context.txt"
}
function Invoke-DesktopWorkload($exe, $name, $dir) {
    $p = Start-Process $exe -WindowStyle Hidden -WorkingDirectory $dir -PassThru
    try {
        if ($name -eq 'daybreak') {
            Start-Sleep -Milliseconds 3600
            $p.Refresh()
            "Working set KiB: $([math]::Round($p.WorkingSet64 / 1024))" | Set-Content "$dir/memory.txt"
        }
        if (!$p.WaitForExit(20000) -or $p.ExitCode) { throw "Workload failed in $dir" }
        $visible = Get-Content "$dir/frames.log" | Where-Object { $_ -match '^VISIBLE ' }
        if (!$visible -or $visible -notmatch '^VISIBLE ([1-9]\d*)$') { throw 'No first visible frame' }
        "launch_ms=$($Matches[1])" | Set-Content "$dir/context.txt"
    } finally { if (!$p.HasExited) { $p.Kill() } }
}

. "$root/tests/fixtures.ps1"
Invoke-MoiScratch {
    param($scratch)
    $copy = "$scratch/sdk"
    Initialize-WorkloadSdk
    $env:MOI_KEY_ALIAS = $env:MOI_KEYSTORE = $env:MOI_STORE_PASSWORD = $env:MOI_KEY_PASSWORD = $null
    $key = "$scratch/test.p12"
    try {
        if ($phone) {
            $env:MOI_KEY_ALIAS = 'test'
            $env:MOI_KEYSTORE = $key
            $env:MOI_STORE_PASSWORD = [guid]::NewGuid().ToString('N')
            & "$sdk/jdk17.0.21_1/bin/keytool" -genkeypair -keyalg RSA -keysize 2048 -alias test -dname 'CN=Temporary' -validity 2 -keystore $key -storepass:env MOI_STORE_PASSWORD
            if ($LASTEXITCODE) { throw 'Cannot generate disposable key' }
        }
        # Finish compilation before timing. A compiler or linker competing for
        # desktop CPU made cold start measurements unusually noisy.
        $choices = @{}
        foreach ($name in $App) {
            $choices[$name] = if ($CompareRenderers -and $name -eq 'daybreak') { 'default','gpu' } else { 'app' }
            New-Workload $name "org.moi.bench.$name" $choices[$name]
        }
        foreach ($name in $App) {
            $id = "org.moi.bench.$name"
            $renderers = $choices[$name]
            $installed = $false
            try {
                if ($phone) {
                    if ((Invoke-Device shell pm list packages -u $id) -contains "package:$id") { throw "$id already installed" }
                }
                foreach ($n in 1..$Runs) {
                    if ($n -gt 1 -and $renderers.Count -gt 1) { [array]::Reverse($renderers) }
                    foreach ($r in $renderers) {
                        $dir = "$work/$name-$r-$n"
                        $null = [IO.Directory]::CreateDirectory($dir)
                        if ($phone) {
                            if (!$installed -or $renderers.Count -gt 1) {
                                Invoke-Device install -r "$scratch/$name/$r.apk"
                                $installed = $true
                            }
                            if ($Battery) { Invoke-BatteryTrial $id; continue }
                            Invoke-AndroidWorkload $id $name $dir
                        } else { Invoke-DesktopWorkload "$scratch/$name/$r/Workload.exe" $name $dir }
                        $rows = Get-Content "$dir/frames.log"
                        if ($name -eq 'daybreak' -and !($rows -match '^WAKE ')) { throw 'Idle SDL probe not presented' }
                        if ($r -eq 'gpu' -and 'BACKEND gpu' -notin $rows) { throw 'GPU fallback' }
                        if ($rows[-1] -notmatch '^DONE (\d+)$' -or [int]$Matches[1] -lt 2 -or
                            @($rows -match '^FRAME ').Count -ne [int]$Matches[1]) { throw "Incomplete trace $dir" }
                        "PASS $name $r $n $($rows[0]) $($rows[-1])"
                        if ($SystemTrace -and $n -eq $Runs) { Invoke-SystemTrace $id $name $dir }
                    }
                }
            } finally { if ($installed) { Invoke-Device uninstall $id } }
        }
    } finally {
        if ($phone -and (Test-Path $key)) { Remove-Item -LiteralPath $key }
        $env:MOI_KEY_ALIAS = $env:MOI_KEYSTORE = $env:MOI_STORE_PASSWORD = $null
    }
}
