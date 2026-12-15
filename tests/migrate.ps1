$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot
$base = Join-Path $root 'build/checks'
$work = Join-Path $base ("migration " + [guid]::NewGuid().ToString('N'))
$source = "$work/before"
$dest = "$work/after"
function Invoke-MigrationCli {
    & "$root/moi.ps1" @args
    if ($LASTEXITCODE) { throw "Failed command $args" }
}
try {
    $null = [IO.Directory]::CreateDirectory("$source/tests")
    $null = [IO.Directory]::CreateDirectory("$source/assets")
    '{"id":"org.example.migration","name":"Migration"}' | Set-Content "$source/moi.json"
    @'
(import (chezscheme) (prefix (moi ui) ui:) (counter))
;; Keep this comment, including (define) and ui:label.
(ui:define-component (view c)
  (ui:label 'value (format "é ui:label ~a" (counter-count c))))
(ui:run (make-counter) update view)
'@ | Set-Content "$source/main.ss"
    Copy-Item -LiteralPath "$root/tests/live/counter.sls" -Destination "$source/counter.sls"
    @'
(import (chezscheme) (counter))
(define n 3)
(define (value) (counter-count (update (make-counter) '(increment))))
(assert (= (value) 1))
(assert (equal? '(define lambda) (list 'define 'lambda)))
(assert (= 4 ((case-lambda [() 0] [(x) (+ x 1)]) ((lambda (v) v) n))))
'@ | Set-Content "$source/tests/model.ss"
    'not Scheme' | Set-Content "$source/assets/payload.ss"
    @'
(library (colors)
  (export palette)
  (import (prefix (moi theme) t/) (prefix (moi canvas) draw/))
  ;; t/day stays in comments, strings and quoted data.
  (def palette (list t/day draw/rectangle "t/day" 't/day)))
'@ | Set-Content "$source/colors.moi"
    $digest = (Get-FileHash "$source/main.ss").Hash
    $preview = Invoke-MigrationCli migrate $source | Out-String
    if ($preview -notmatch 'defview' -or $preview -notmatch 'defevent' -or (Test-Path "$source/main.moi")) {
        throw "Unexpected preview $preview"
    }
    Invoke-MigrationCli migrate $source --output $dest
    $out = [IO.File]::ReadAllText("$dest/main.moi")
    if ((Get-FileHash "$source/main.ss").Hash -ne $digest -or
        !$out.Contains('(import moi/view (open counter))') -or !$out.Contains('(view/run ') -or
        !(Test-Path "$dest/assets/payload.ss") -or $out -cnotmatch 'é ui:label' -or
        $out -cnotmatch 'including \(define\) and ui:label') {
        throw 'Migration changed the original, an asset, a string or a comment'
    }
    Invoke-MigrationCli test $dest
    Invoke-MigrationCli check $dest
    $colors = Get-Content "$dest/colors.moi" -Raw
    if (!$colors.Contains('(import moi/theme moi/canvas:draw)') -or
        !$colors.Contains('(list theme/day draw/rectangle "t/day" ''t/day)') -or
        !$colors.Contains(';; t/day stays')) { throw $colors }
    Invoke-MigrationCli migrate "$dest/colors.moi" --output "$work/again.moi"
    if ((Get-Content "$work/again.moi" -Raw) -cne $colors) { throw 'Repeated migration changed the file' }
    '(import (prefix (app theme) t/) moi/theme)' | Set-Content "$work/conflict.moi"
    $conflict = & "$root/moi.ps1" migrate "$work/conflict.moi" --output "$work/conflict-out.moi" 2>&1 | Out-String
    if (!$LASTEXITCODE -or $conflict -notmatch 'duplicate namespace' -or (Test-Path "$work/conflict-out.moi")) {
        throw "Expected a namespace conflict. $conflict"
    }
    foreach ($pair in @(
        '(prefix (moi views) ui/) (prefix (moi ui) host/)',
        '(prefix (moi ui) ui/) (prefix (moi container) container/)')) {
        $stem = if ($pair.Contains('views')) { 'old' } else { 'current' }
        $runner = if ($stem -eq 'old') { 'host/run' } else { 'container/run' }
        "(import (chezscheme) $pair) ($runner 0 (lambda (m e) m) (lambda (m) (ui/text `"Hi`")))" |
            Set-Content "$work/$stem.ss"
        Invoke-MigrationCli migrate "$work/$stem.ss" --output "$work/$stem.moi"
        $result = Get-Content "$work/$stem.moi" -Raw
        if (!$result.Contains('(import moi/ui moi/view)') -or
            !$result.Contains('(view/run ') -or !$result.Contains('(ui/text ')) { throw $result }
        Invoke-MigrationCli check "$work/$stem.moi"
    }
    & "$root/moi.ps1" migrate $source --output $dest *> $null
    if (!$LASTEXITCODE) { throw 'Overwrote previous output' }
    '(import (chezscheme)) (define-record-type item (fields (mutable name)))' | Set-Content "$source/unsafe.ss"
    $review = & "$root/moi.ps1" migrate "$source/unsafe.ss" --output "$work/unsafe.moi" 2>&1 | Out-String
    if (!$LASTEXITCODE -or $review -notmatch 'REVIEW' -or (Test-Path "$work/unsafe.moi")) {
        throw "Ambiguous conversion $review"
    }
    'PASS migration preview, conversion, comments, Unicode, assets, safety and review'
} finally {
    if ((Split-Path (Resolve-Path -LiteralPath $work).Path) -eq $base) {
        Remove-Item -LiteralPath $work -Recurse -Force
    }
}
