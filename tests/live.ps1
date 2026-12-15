#Requires -Version 7.0
param(
    [ValidateSet('windows','arm64-v8a','x86_64')][string]$Target = 'windows',
    [string]$Serial,
    [switch]$Library,
    [switch]$Network,
    [switch]$Application,
    [switch]$Cinema,
    [switch]$MeasurePaint
)
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot
$work = Join-Path $root "build/live-tests/$([guid]::NewGuid().ToString('N'))"
$null = [IO.Directory]::CreateDirectory($work)
Copy-Item -LiteralPath "$PSScriptRoot/live" -Destination "$work/project" -Recurse
if ($Network) {
    $entry = "$work/project/main.ss"
    [IO.File]::WriteAllText($entry, [IO.File]::ReadAllText($entry).Replace('(import ',
        '(import (prefix (moi websocket) ws:) (prefix (moi http) http:) '))
}
if ($Cinema) {
    $entry = "$work/project/main.ss"
    [IO.File]::WriteAllText($entry, [IO.File]::ReadAllText($entry).Replace('(import ',
        '(import (prefix (mpv) cinema:) '))
}
$id = 'org.moi.tests.live'
$metadata = @{id=$id;name='Live test'}
if ($Library) {
    $lib = "$work/library"
    $null = [IO.Directory]::CreateDirectory("$lib/src")
    @{name='addon';version='1.0.0'} | ConvertTo-Json | Set-Content "$lib/moi-package.json"
    '(library (addon) (export value) (import (chezscheme)) (define value 37))' | Set-Content "$lib/src/addon.sls"
    $archive = "$work/project/dependency.zip"
    [IO.Compression.ZipFile]::CreateFromDirectory($lib, $archive)
    $metadata.dependencies = @{addon=@{source='dependency.zip';version='1.0.0';sha256=(Get-FileHash $archive).Hash}}
    $entry = "$work/project/main.ss"
    [IO.File]::WriteAllText($entry, [IO.File]::ReadAllText($entry).Replace('(import ',
        '(import (prefix (addon) ext:) ').Replace('(define path','(assert (= 37 ext:value)) (define path'))
}
$metadata | ConvertTo-Json -Depth 4 | Set-Content "$work/project/moi.json"
if ($Cinema) { & "$root/moi.ps1" add mpv --project "$work/project" }
$project = "$work/project"
if ($Application) {
    & "$root/moi.ps1" migrate $project --output "$work/application"
    if ($LASTEXITCODE) { throw 'Fixture migration failed' }
    $project = "$work/application"
    $file = "$project/main.moi"
    [IO.File]::WriteAllText($file,[IO.File]::ReadAllText($file).Replace('(counter-count state)','state.count'))
}
$id += '.moi_dev'
$desktop = $Target -eq 'windows'
$flags = @()
function Invoke-TestDevice {
    & $adb -s $Serial @args
    if ($LASTEXITCODE) { throw "adb failed ($args)" }
}
if ($desktop) {
    $env:MOI_TEST_REPORT = "$work/report"
    Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
public static class MoiLiveTest {
    [DllImport("user32.dll")]
    public static extern bool PostMessage(IntPtr hwnd, uint msg, IntPtr wp, IntPtr lp);
}
'@
} else {
    $sdk = if ($env:MOI_SDK) { $env:MOI_SDK } else { "$HOME/.moi/sdk" }
    $adb = "$sdk/android/platform-tools/adb"
    if ($IsWindows) { $adb += '.exe' }
    if (!$Serial) { throw 'Pass -Serial for an unlocked test device.' }
    if (Invoke-TestDevice shell pm list packages $id | Where-Object { $_.Trim() -eq "package:$id" }) {
        throw "$id already installed"
    }
    $flags = @('-Serial', $Serial)
}
function Wait-LiveTest($label, $probe, $seconds = 14) {
    $watch = [Diagnostics.Stopwatch]::StartNew()
    do {
        if (& $probe) { "PASS $label"; return }
        if ($watcher.HasExited) { break }
        Start-Sleep -Milliseconds 140
    } while ($watch.Elapsed.TotalSeconds -lt $seconds)
    Get-Content "$work/watch.log","$work/error.log" -Tail 10 | Out-Host
    throw "Failed $label. See $work"
}
function Get-LiveReport {
    if ($desktop) {
        # The painter replaces this file. Don't pin the previous file while
        # polling or race the short window between creation and close.
        try {
            $stream = [IO.File]::Open("$work/report", 'Open', 'Read', 'ReadWrite,Delete')
            try { return [IO.StreamReader]::new($stream).ReadToEnd() }
            finally { $stream.Dispose() }
        } catch [IO.IOException], [UnauthorizedAccessException] { return }
    }
    Invoke-TestDevice shell -T "run-as $id sh -c 'cat files/report 2>/dev/null || true'"
}
function Send-TestTap {
    if ($desktop) {
        $app.Refresh()
        foreach ($code in 513,514) {
            if (![MoiLiveTest]::PostMessage($app.MainWindowHandle,$code,514-$code,0x00780064)) {
                throw 'No application window'
            }
        }
    } else {
        $size = Invoke-TestDevice shell wm size | Select-Object -Last 1
        if ($size -notmatch '(\d+)x(\d+)') { throw 'Missing screen size' }
        Invoke-TestDevice shell input tap ([int]($Matches[1]/2)) ([int]($Matches[2]/2))
    }
}
function Invoke-LiveCommand {
    & pwsh -NoLogo -NoProfile -File "$root/moi.ps1" @args -Target $Target
    if ($LASTEXITCODE) { throw "Failed command $args" }
}
$start = [Diagnostics.ProcessStartInfo]::new()
$start.FileName = 'pwsh'
$start.UseShellExecute = $false
foreach ($item in @('-NoLogo','-NoProfile','-File',"$root/moi.ps1",'dev',$project,'-Target',$Target) + $flags) {
    $start.ArgumentList.Add($item)
}
$start.RedirectStandardOutput = $start.RedirectStandardError = $true
$watcher = [Diagnostics.Process]::Start($start)
$log = [IO.File]::Open("$work/watch.log",'Create','Write','Read')
$errors = [IO.File]::Open("$work/error.log",'Create','Write','Read')
$outputTask = $watcher.StandardOutput.BaseStream.CopyToAsync($log, 1024)
$errorTask = $watcher.StandardError.BaseStream.CopyToAsync($errors, 1024)
$ready = $false
try {
    Wait-LiveTest 'launch' {
        $log.Flush()
        (Get-Content "$work/watch.log" -Raw) -match 'Ready. Watching'
    } 180
    $ready = $true
    if ($desktop) {
        if ((Get-Content "$work/watch.log" -Raw) -notmatch 'Development process (\d+)') { throw 'Missing process ID' }
        $app = Get-Process -Id $Matches[1]
    } else { $original = Invoke-TestDevice shell pidof $id }
    Wait-LiveTest 'initial view' { (Get-LiveReport) -match '^First 0 ' }
    if ($MeasurePaint) {
        $entry = if ($Application) { "$project/main.moi" } else { "$project/main.ss" }
        $originalText = [IO.File]::ReadAllText($entry)
        $samples = foreach ($n in 1..5) {
            $label = "Trial$n"
            $source = $originalText.Replace('First', $label)
            $clock = [Diagnostics.Stopwatch]::StartNew()
            [IO.File]::WriteAllText($entry, $source)
            while ((Get-LiveReport) -notmatch "^$label 0 ") {
                if ($watcher.HasExited -or $clock.Elapsed.TotalSeconds -gt 15) { throw "No paint for $label in $work" }
                Start-Sleep -Milliseconds 5
            }
            $clock.ElapsedMilliseconds
        }
        "Save to painter (ms) $samples. Median $(($samples | Sort-Object)[2])"
        return
    }
    if (!$desktop) {
        $permissions = Invoke-TestDevice shell dumpsys package $id
        if ([bool]($permissions -match 'android.permission.INTERNET') -ne $Network.IsPresent) {
            throw 'Unexpected Internet permission in development app'
        }
        'PASS live network permission follows imports'
    }
    $modules = Get-Content -LiteralPath "$root/build/dev-$Target/modules.txt"
    # The cinema library imports playback. A plain project needs neither.
    if (($modules -contains 'playback') -ne $Cinema.IsPresent) { throw 'Unexpected live playback dependency' }
    if (($modules -contains 'plugin:mpv') -ne $Cinema.IsPresent) { throw 'Unexpected live cinema dependency' }
    if ($desktop -and (Test-Path -LiteralPath "$root/build/dev-windows/native/libmpv-2.dll") -ne $Cinema.IsPresent) {
        throw 'Development DLL does not match the cinema import'
    }
    if ($Cinema) {
        $idle = Invoke-LiveCommand repl --scheme -Expression '(import (prefix (mpv) v:)) (not (v:player-action))'
        if ($idle.Trim() -ne '#t') { throw "Missing live cinema API. $idle" }
        'PASS optional cinema bridge in the development REPL'
    }
    if ($Network) {
        $client = Invoke-LiveCommand repl --scheme -Expression '(import (prefix (moi websocket) ws:)) (procedure? ws:perform)'
        if ($client.Trim() -ne '#t') { throw "Missing live WebSocket client. $client" }
    }
    if ($Application) {
        if (!$desktop) {
            Wait-LiveTest 'test window has focus' {
                (Invoke-TestDevice shell dumpsys window) -match "mCurrentFocus=.*$([regex]::Escape($id))/"
            }
        }
        Invoke-LiveCommand inspect --pick
        Send-TestTap
        $snapshot = Invoke-LiveCommand inspect --json | ConvertFrom-Json
        $hit = $snapshot.nodes | Where-Object id -eq $snapshot.selection
        if (!$hit -or $hit.role -ne 'button' -or $snapshot.picking -or
            $snapshot.region -ne 'counter' -or $hit.regions[0].key -ne 'counter' -or
            $hit.bounds[2] -le 0 -or $hit.width.weight -le 0 -or
            [IO.Path]::GetFullPath($hit.source.file) -ne [IO.Path]::GetFullPath($file) -or $hit.source.line -lt 1 -or
            !(Get-Content $file)[$hit.source.line-1].Substring($hit.source.column-1).StartsWith('view/button') -or
            (Get-LiveReport) -notmatch '^First 0 ') { throw "Invalid pick. $($snapshot | ConvertTo-Json -Depth 6)" }
        Invoke-LiveCommand inspect --reset
        'PASS on-screen selection, constraints and original source without dispatch'
        $example = '(import moi/view (open counter)) (defview sample [s] (view/button :sample (number->string s.count) (quote (increment)))) (sample (make-counter))'
        Invoke-LiveCommand preview --expression $example --theme night --width 320 --height 480
        Invoke-LiveCommand preview --selected --radius 0 --font-size 21
        Send-TestTap
        $trial = Invoke-LiveCommand inspect --json | ConvertFrom-Json
        if (!$trial.preview -or $trial.previewError -or !$trial.preview.selected -or
            $trial.preview.theme -ne 'night' -or $trial.preview.radius -ne 0 -or
            $trial.preview.fontSize -ne 21 -or $trial.preview.width -ne 320 -or $trial.preview.height -ne 480) {
            throw "Unexpected preview. $($trial | ConvertTo-Json -Depth 5)"
        }
        $bad = & "$root/moi.ps1" preview -Target $Target --expression '(error (quote sample) "invalid sample")' 2>&1 | Out-String
        if (!$LASTEXITCODE -or $bad -notmatch 'invalid sample') { throw "Missing preview error. $bad" }
        Invoke-LiveCommand preview --restore --theme high-contrast
        $trial = Invoke-LiveCommand inspect --json | ConvertFrom-Json
        if ($trial.preview.selected -or $trial.preview.theme -ne 'high-contrast') { throw 'Preview edits persisted' }
        if ($desktop) {
            foreach ($code in 256,257) {
                if (![MoiLiveTest]::PostMessage($app.MainWindowHandle,$code,27,0x00010001)) { throw 'No window' }
            }
        } else { Invoke-TestDevice shell input keyevent KEYCODE_ESCAPE }
        if ((Invoke-LiveCommand inspect --json | ConvertFrom-Json).preview) { throw 'Escape did not close preview' }
        Invoke-LiveCommand preview --expression $example
        Invoke-LiveCommand preview --reset
        Invoke-LiveCommand inspect --speed 0.1
        $startTime = [Diagnostics.Stopwatch]::StartNew()
        $slow = Invoke-LiveCommand inspect --json | ConvertFrom-Json
        Start-Sleep -Milliseconds 250
        Invoke-LiveCommand inspect --speed 0.1
        $elapsed = (Invoke-LiveCommand inspect --json | ConvertFrom-Json).motionSeconds - $slow.motionSeconds
        if ($slow.speed -ne 0.1 -or $elapsed -le 0 -or $elapsed -gt $startTime.Elapsed.TotalSeconds * 0.2 -or
            $slow.preview -or (Get-LiveReport) -notmatch '^First 0 ') { throw "Unexpected preview reset or clock rate. $elapsed" }
        Invoke-LiveCommand inspect --reset
        'PASS preview isolation, failed edit recovery, style reset and slow motion'
    }
    Send-TestTap
    Wait-LiveTest 'first update' { (Get-LiveReport) -match '^First 1 \d+ #t' }
    $key = (Get-LiveReport).Split(' ')[2]
    $summary = Invoke-LiveCommand profile --output "$work/trace.json"
    $trace = Get-Content "$work/trace.json" -Raw | ConvertFrom-Json
    if (!($summary -match 'first frame') -or $trace.frames -lt 2 -or $trace.samples.Count -gt 360) {
        throw 'Missing profile from live session'
    }
    'PASS live profile with no restart'
    $tree = (Invoke-LiveCommand inspect) -join "`n"
    if ($tree -notmatch "#$key button increment .First 1. \[[-0-9. ]+\] focused") {
        throw "Unexpected live tree $tree"
    }
    "PASS inspector key, bounds and focus"
    $prelude = if ($Application) { '' } else { '(import (moi syntax))' }
    $docs = Invoke-LiveCommand repl -Expression ($prelude + '(defn bump "Increment." [n] (+ n 1)) (list (doc bump) (bump 2))')
    if ($docs.Trim() -ne '("Increment." 3)') { throw "Cannot inspect syntax bindings. $docs" }
    $invalid = Invoke-LiveCommand repl --scheme -Expression '(map (lambda (x) (guard (e [(syntax-violation? e) #t]) (expand x (environment (quote (chezscheme)) (quote (moi syntax)))) #f)) (quote ((fn case [(x) x] [(y) y]) (fn [(vector x x)] x))))'
    if ($invalid.Trim() -ne '(#t #t)') { throw "Invalid syntax accepted. $invalid" }
    'PASS opt-in REPL documentation and expansion diagnostics'
    if ($Application) {
        $bad = & "$root/moi.ps1" repl -Target $Target -Expression '(let () (define n 0) n)' 2>&1 | Out-String
        if (!$LASTEXITCODE -or $bad -notmatch 'use def or defn') { throw "Missing application error. $bad" }
        $null = Invoke-LiveCommand repl --scheme -Expression '(define delta 7)'
        $observed = Invoke-LiveCommand repl -Expression "(import (open counter)) (def delta 40) (+ model.count delta)"
        if ((Invoke-LiveCommand repl --scheme -Expression 'delta').Trim() -ne '7') { throw 'Console bindings leaked' }
        'PASS application diagnostics, fields and isolated Scheme console'
    } else {
        $observed = Invoke-LiveCommand repl -Expression "(import (counter)) (define delta 40) (+ (counter-count model) delta)"
    }
    if ($observed.Trim() -ne '41') { throw "Cannot inspect application bindings. $observed" }
    if ($tree -notmatch 'computed increment runs=1 time=\d+us inputs=\((\d+)\)' -or
        $tree -notmatch 'signal badge runs=0') { throw "Missing dependency graph. $tree" }
    $reactive = if ($Application) { '(import moi/reactive)' } else { '(import (prefix (moi reactive) reactive/))' }
    Invoke-LiveCommand repl -Expression "$reactive (reactive/set-value! badge `"!`")" | Out-Null
    Wait-LiveTest 'signal-only update preserves model and focus' { (Get-LiveReport) -eq "First 1! $key #t" }
    $runs = Invoke-LiveCommand repl --scheme -Expression "(map (lambda (c) (list (cdr (assq 'name c)) (cdr (assq 'runs c)))) (ui-graph))"
    if ($runs -notmatch '\(increment 2\)' -or $runs -notmatch '\(view 1\)') {
        throw "Unexpected component build counts. $runs"
    }
    $raw = Invoke-LiveCommand inspect --json
    $raw | Set-Content "$work/visual.json"
    $state = $raw | ConvertFrom-Json
    $signal = ($state.graph | Where-Object name -eq 'badge').id
    $reader = $state.graph | Where-Object name -eq 'increment'
    $timeline = $state.timeline
    $changes = foreach ($frame in $timeline.changes) { foreach ($item in $frame) { $item } }
    $update = $changes | Where-Object kind -eq 'model'
    $rebuild = $changes | Where-Object kind -eq 'rebuild'
    if (!$signal -or $reader.dependencies -notcontains $signal -or $timeline.columns -notcontains 'update_us' -or
        $timeline.samples.Count -ne $timeline.changes.Count -or $update.event -notcontains 'increment' -or
        $update.fields -notcontains 'count' -or $rebuild.id -notcontains $reader.id -or
        $rebuild.inputs -notcontains $signal -or !($changes | Where-Object kind -eq 'write') -or
        (Get-Content "$work/trace.json" -Raw) -match 'badge|increment|First 1') {
        throw "Missing or leaked rebuild history. $raw"
    }
    'PASS frame history connects model fields and changed signal versions to actual builds'
    Invoke-LiveCommand inspect --output "$work/timeline.html"
    $html = [IO.File]::ReadAllText("$work/timeline.html")
    if ($html -match '__MOI_|First 1!' -or $html -notmatch 'atob\("([A-Za-z0-9+/=]+)"\)') {
        throw 'Expected an embedded report with isolated snapshot data'
    }
    $embedded = [Text.Encoding]::UTF8.GetString([Convert]::FromBase64String($Matches[1])) | ConvertFrom-Json
    if ($embedded.nodes[0].name -ne 'First 1!' -or $embedded.timeline.samples.Count -lt 2) {
        throw 'Report does not contain the live tree and timeline'
    }
    'PASS self-contained HTML inspector report'
    Invoke-LiveCommand repl -Expression '(reactive/set-value! badge "")' | Out-Null
    Wait-LiveTest 'component timing, inputs and selective rebuilds' { (Get-LiveReport) -eq "First 1 $key #t" }
    $answers = @('(error ''live "expected-test-condition")','(+ delta',' 2)',',quit') |
        & pwsh -NoLogo -NoProfile -File "$root/moi.ps1" repl -Target $Target
    if ($LASTEXITCODE -or !($answers -match 'expected-test-condition') -or !($answers -match '^42$')) {
        throw "REPL did not recover. $answers"
    }
    "PASS interactive multiline REPL, imports, definitions and error recovery"
    if ($desktop) {
        # An exclusive reader can briefly block opening a newly renamed request.
        # A shared reader can allow the read but prevent the delete.
        $session = (Invoke-LiveCommand repl -Expression '(display (getenv "MOI_LIVE_DIR"))').Trim()
        if ((Split-Path $session) -ne (Join-Path $root 'build/dev-windows') -or
            (Split-Path $session -Leaf) -notmatch '^[0-9a-f]{32}$') { throw 'Unexpected test session' }
        $next = 40
        foreach ($share in 'None','Read') {
            $handle = [IO.File]::Open("$session/request",'CreateNew','Write',$share)
            try {
                $mode = if ($Application) { 'application' } else { 'eval' }
                $handle.Write([Text.Encoding]::UTF8.GetBytes("$mode`n(set! delta (+ delta 1)) delta"))
                $handle.Flush()
                Start-Sleep -Milliseconds 420
                if (Test-Path -LiteralPath "$session/reply") { throw "Premature reply with $share lock" }
            } finally { $handle.Dispose() }
            Wait-LiveTest "recovered from $share lock" { Test-Path -LiteralPath "$session/reply" }
            $answer = [IO.File]::ReadAllText("$session/reply").Trim()
            [IO.File]::Delete("$session/reply")
            ++$next
            if ($answer -ne "Result: $next" -or (Test-Path -LiteralPath "$session/request")) {
                throw "Expected one evaluation after $share lock, got $answer"
            }
        }
        $answers = @((1..25 | ForEach-Object { '(set! delta (+ 1 delta)) delta' })) + ',quit' |
            & pwsh -NoLogo -NoProfile -File "$root/moi.ps1" repl -Target windows
        if ($LASTEXITCODE -or (($answers -match '^\d+$') -join ',') -ne ((43..67) -join ',')) {
            throw "Lost, duplicated or reordered REPL requests. $answers"
        }
        'PASS rapid REPL requests run once in order'
    }
    $model = if ($Application) { "$project/counter.moi" } else { "$project/counter.sls" }
    $view = if ($Application) { "$project/main.moi" } else { "$project/main.ss" }
    $text = [IO.File]::ReadAllText($model)
    if ($Application) { [IO.File]::WriteAllText($model,$text.Replace('(def badge','(define badge')) }
    else { [IO.File]::WriteAllText($model,$text + '(') }
    Wait-LiveTest 'syntax diagnostic with source' {
        $errors.Flush(); $log.Flush()
        (Get-Content "$work/error.log" -Raw) -match 'counter\.(sls|moi)' -and
            (Get-Content "$work/watch.log" -Raw) -match 'Reload failed'
    }
    Send-TestTap
    Wait-LiveTest 'previous code still runs' { (Get-LiveReport) -eq "First 2 $key #t" }
    $text = $text.Replace('state) 1','state) 10')
    [IO.File]::WriteAllText($model,$text)
    [IO.File]::WriteAllText($view,[IO.File]::ReadAllText($view).Replace('First','Second'))
    Wait-LiveTest 'record migration, keyed focus and view swap' { (Get-LiveReport) -eq "Second 2 $key #t" }
    Send-TestTap
    Wait-LiveTest 'new reducer' { (Get-LiveReport) -eq "Second 12 $key #t" }
    [IO.File]::WriteAllText($model,$text.Replace('[count 0]', '[count 3] [extra #f]'))
    Wait-LiveTest 'incompatible shape offers restart' {
        $log.Flush()
        (Get-Content "$work/watch.log" -Raw) -match 'incompatible model, run moi restart'
    }
    Send-TestTap
    Wait-LiveTest 'incompatible update leaves live model intact' { (Get-LiveReport) -eq "Second 22 $key #t" }
    Invoke-LiveCommand restart
    Wait-LiveTest 'explicit fresh model and tree' { (Get-LiveReport) -match '^Second 3 \d+ #f' }
    $answer = Invoke-LiveCommand repl -Expression "(cdr (assq 'key (ui-tree)))"
    if ($answer.Trim() -ne 'increment') { throw "Missing UI tree. $answer" }
    Invoke-LiveCommand repl -Expression "(dispatch! '(increment))" | Out-Null
    Wait-LiveTest 'dispatch through the live event queue' { (Get-LiveReport) -match '^Second 13 ' }
    if ($Application) {
        $editor = [IO.File]::ReadAllText("$PSScriptRoot/live-views.moi")
        [IO.File]::WriteAllText($view,$editor)
        # A new frame can replace the file between two reads. Capture the
        # ID and progress from the same reports that passed the assertions.
        $sample = @{}
        Wait-LiveTest 'select text in a keyed field' {
            if ((Get-LiveReport) -match '^Editor 0 (\d+) #t t 0$') {
                $sample.id = $Matches[1]
                return $true
            }
        }
        $fieldId = $sample.id
        $controls = (Invoke-LiveCommand inspect --json | ConvertFrom-Json).nodes
        $field = $controls | Where-Object id -eq $fieldId
        $site = $field.source
        $definition = $field.definition
        $painter = $field.painter
        $lines = Get-Content $view
        if ($field.component -ne 'editor' -or $field.path[-1] -ne '1' -or
            !$site -or !$lines[$site.line-1].Substring($site.column-1).StartsWith('editor)') -or
            !$painter -or !$lines[$painter.line-1].Substring($painter.column-1).StartsWith('report [') -or
            !$definition -or !$lines[$definition.line-1].Substring($definition.column-1).StartsWith('ui/field')) {
            throw "Lost component call or shorthand definition. $($field | ConvertTo-Json -Depth 6)"
        }
        'PASS keyed component call and shorthand definition after reload'
        [IO.File]::WriteAllText($view,$editor.Replace('def revision 0','def revision 1'))
        Wait-LiveTest 'reload inserts and reorders while retaining selection' {
            if ((Get-LiveReport) -match "^Editor 1 $fieldId #t t (\d+)$") {
                $sample.progress = [int]$Matches[1]
                return $sample.progress -gt 100 -and $sample.progress -lt 30000
            }
        }
        [IO.File]::WriteAllText($view,$editor.Replace('def revision 0','def revision 2'))
        Wait-LiveTest 'reload deletes a sibling without resetting focus, selection or motion' {
            (Get-LiveReport) -match "^Editor 2 $fieldId #t t (\d+)$" -and
                [int]$Matches[1] -gt $sample.progress -and [int]$Matches[1] -lt 30000
        }
    }
    if ($desktop) {
        if ($app.HasExited) { throw 'Lost desktop process' }
    } elseif ($original -ne (Invoke-TestDevice shell pidof $id)) { throw 'Android process changed' }
    "PASS same $Target process"
    Invoke-LiveCommand stop
    $ready = $false
    if (!$watcher.WaitForExit(10000) -or $watcher.ExitCode) { throw 'Watcher did not exit cleanly' }
} finally {
    if ($ready) { try { Invoke-LiveCommand stop } catch { Write-Warning $_ } }
    if (!$watcher.WaitForExit(5000)) { $watcher.Kill($true) }
    $outputTask.Wait(); $errorTask.Wait()
    $log.Dispose(); $errors.Dispose(); $watcher.Dispose()
    if (!$desktop -and (Invoke-TestDevice shell pm list packages $id | Where-Object { $_.Trim() -eq "package:$id" })) {
        Invoke-TestDevice uninstall $id
    }
}
