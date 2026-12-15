# Exercise the real source reader, including the original path and coordinates.
# Keep the fixture library objects warm across rejected forms.
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot
. "$root/tests/fixtures.ps1"
$machine = (Get-MoiHostProfile).machine
$sdk = if ($env:MOI_SDK) { $env:MOI_SDK } else { "$HOME/.moi/sdk" }
$scheme = "$sdk/csv10.4.1/$machine/bin/$machine/scheme"
if ($IsWindows) { $scheme += '.exe' }
$dir = Join-Path $root 'build/checks'
$work = Join-Path $dir ("language " + [guid]::NewGuid().ToString('N'))
$null = [IO.Directory]::CreateDirectory($work)
$file = "$work/bad.moi"
function Assert-Rejected($form, $pattern, $imports = '') {
    [IO.File]::WriteAllText($file, "(import $imports)`n(defn probe []`n  $form)`n")
    $log = & $scheme --script tools/test.ss $work $file scheme tests/language 2>&1 | Out-String
    if (!$LASTEXITCODE -or $log -notmatch $pattern) { throw "Expected $pattern from $form. $log" }
}
Push-Location $root
try {
    Assert-Rejected '(let () (define n 1) n)' 'bad.moi:3:12: use def or defn'
    Assert-Rejected '(let ([lambda 0]) lambda)' 'bad.moi:3:10: use fn'
    Assert-Rejected '(case-lambda [() 0])' 'bad.moi:3:4: use fn case'
    Assert-Rejected '(define-record-type item (fields id))' 'bad.moi:3:4: use defstruct'
    Assert-Rejected '(define-component (v x) x)' 'bad.moi:3:4: use defview'
    Assert-Rejected '(event-case msg [else 0])' 'bad.moi:3:4: use defevent'
    Assert-Rejected '(bad/declare x 1)' 'bad.moi:3:4: use def or defn' '(prefix (sample) bad/)'
    Assert-Rejected '(bad/f [x] x)' 'bad.moi:3:4: use fn' '(prefix (rename (sample) (anonymous f)) bad/)'
    Assert-Rejected '(make T [x 0])' 'bad.moi:3:4: use defmodel' '(rename (only (sample) schema) (schema make))'
    Assert-Rejected '(import (chezscheme))' 'use the import header'
    Assert-Rejected '1' 'use the application prelude' '(prefix (chezscheme) c/)'
    Assert-Rejected '1' 'duplicate namespace' '(prefix (shop) s/) (prefix (sample) s/)'
    Assert-Rejected '1' 'duplicate namespace' 'moi/ui shop/ui'
    Assert-Rejected '1' 'duplicate namespace' 'shop:store (prefix (sample) store/)'
    Assert-Rejected '1' 'application prelude' 'moi/private/language'
    Assert-Rejected '1' 'application prelude' '(open chezscheme)'
    Assert-Rejected '1' 'alias requires' '(open shop:products)'
    Assert-Rejected '1' 'alias requires' '(only shop:products current)'
    foreach ($path in 'shop:', 'shop::alias', 'shop:foo/bar', 'moi//ui', '/shop', 'moi/', 'moi.ui', ':name') {
        Assert-Rejected '1' 'expected a library path' $path
    }
    foreach ($alias in 's:', 's::') { Assert-Rejected '1' 'namespace ending in /' "(prefix (sample) $alias)" }
    Assert-Rejected 'task..id' 'bad.moi:3:3: expected a name'
    Assert-Rejected '(fn [(fields T [name n])] n)' 'field as name'
    Assert-Rejected '(fn [(fields Item missing)] 0)' 'unknown field' '(rename (only (shop) Product) (Product Item))'
    Assert-Rejected '(fn [(fields Item price [active? as price])] 0)' 'duplicate binding' '(rename (only (shop) Product) (Product Item))'
    'PASS moi diagnostics, imports, re-exports, aliases, rebinding and nested declarations'
    $views = '(prefix (rename (moi ui) (text title)) v/)'
    Assert-Rejected '(v/title "T" (font-size 12) (font-size 13))' 'duplicate property' $views
    Assert-Rejected '(v/card (v/spacer) (colour :primary))' 'unsupported property' $views
    Assert-Rejected '(v/column (options (gap 2) (gap 3)))' 'duplicate property' $views
    Assert-Rejected '(v/checkbox (checked #t))' 'missing required property on-change' $views
    Assert-Rejected '(v/icon-button :star (on-click))' 'expected .property value' $views
    Assert-Rejected '(v/row (v/title "A") (v/title "B"))' 'ambiguous sibling identity' $views
    Assert-Rejected '(v/column (v/each [x xs] (v/title x)))' 'expected .*key id' $views
    'PASS view properties, renamed constructors and missing stable keys'
} finally {
    Pop-Location
    if ((Split-Path (Resolve-Path -LiteralPath $work).Path) -eq $dir) {
        Remove-Item -LiteralPath $work -Recurse -Force
    }
}
