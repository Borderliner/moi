#Requires -Version 7.4
# Exercise the exact public byte stream used by both clients.
param([ValidateSet('zed','vscode')][string]$Client='vscode')
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot
$start = [Diagnostics.ProcessStartInfo]::new()
if (!$IsWindows) {
    $start.FileName = "$root/moi"
    $start.Arguments = 'lsp'
} else {
    $start.FileName = "$env:SystemRoot\System32\cmd.exe"
    if ($Client -eq 'zed') {
        $start.Environment['MOI_LAUNCHER'] = '"' + $root + '\moi.cmd"'
        $start.Arguments = '/d /v:off /c %MOI_LAUNCHER% lsp'
    } else {
        $start.Environment['MOI_LAUNCHER'] = "$root\moi.cmd"
        $start.Arguments = '/d /v:off /s /c ""%MOI_LAUNCHER%" lsp"'
    }
}
$start.UseShellExecute = $false
$start.CreateNoWindow = $true
$start.RedirectStandardInput = $start.RedirectStandardOutput = $true
$proc = [Diagnostics.Process]::Start($start)
$stream = $proc.StandardOutput.BaseStream
$script:nextId = 0
$reports = @{}
function Send-EditorMessage($method,$params,[switch]$Notify) {
    $msg = @{jsonrpc='2.0';method=$method;params=$params}
    if (!$Notify) { $msg.id = ++$script:nextId }
    $bytes = [Text.Encoding]::UTF8.GetBytes(($msg | ConvertTo-Json -Compress -Depth 20))
    $header = [Text.Encoding]::ASCII.GetBytes("Content-Length: $($bytes.Length)`r`n`r`n")
    $proc.StandardInput.BaseStream.Write($header)
    $proc.StandardInput.BaseStream.Write($bytes)
    $proc.StandardInput.BaseStream.Flush()
    if ($Notify) { return }
    do {
        $line = ''
        $one = [byte[]]::new(1)
        while (!$line.EndsWith("`r`n`r`n")) {
            if (!$stream.ReadAsync($one,0,1).WaitAsync([TimeSpan]::FromSeconds(15)).Result) {
                throw "No response to $method. Received $line"
            }
            $line += [char]$one[0]
            if ($line.Length -gt 150) { throw "Bad LSP header $line" }
        }
        if ($line -notmatch '^Content-Length: (\d+)') { throw $line }
        $reply = [byte[]]::new([int]$Matches[1])
        $stream.ReadExactly($reply)
        $result = [Text.Encoding]::UTF8.GetString($reply) | ConvertFrom-Json -Depth 30
        if ($result.error) { throw "$method $($result.error.message)" }
        if ($result.method -eq 'textDocument/publishDiagnostics') {
            $reports[$result.params.uri] = $result.params.diagnostics
        }
    } while ($result.id -ne $msg.id)
    $result.result
}
function Test-EditorRequest($method,$marker,$delta=0) {
    $i = $text.LastIndexOf($marker,[StringComparison]::Ordinal)
    if ($i -lt 0) { throw "Missing $marker" }
    $lines = $text.Substring(0,$i+$marker.Length+$delta).Split("`n")
    $position = @{line=$lines.Count-1;character=$lines[-1].Length}
    Send-EditorMessage $method @{textDocument=@{uri=$uri};position=$position;context=@{includeDeclaration=$true}}
}
function Set-EditorBuffer($value) {
    $script:text = $value
    $script:version++
    Send-EditorMessage textDocument/didChange @{textDocument=@{uri=$uri;version=$version};contentChanges=@(@{text=$value})} -Notify
}
try {
    $init = Send-EditorMessage initialize @{capabilities=@{}}
    if (!$init.capabilities.definitionProvider) { throw 'No navigation support' }
    Send-EditorMessage initialized @{} -Notify
    $uri = [uri]::new("$root/tests/language/editor آزمایش.moi").AbsoluteUri
    $text = "(import (prefix (rename (only (shop) total) (total sum)) s/) (sample))`r`n(defstruct Task [id title])`r`n(def t (Task 2 `"🍃`"))`r`n(list `"🍃`" t.title (s/sum 4) (twice 2))"
    $version = 1
    Send-EditorMessage textDocument/didOpen @{textDocument=@{uri=$uri;languageId='moi';version=1;text=$text}} -Notify
    $field = Test-EditorRequest textDocument/definition 't.title' -1
    if ($field.range.start.line -ne 1 -or $field.range.start.character -ne 20) { throw 'Wrong UTF-16 field definition' }
    $scheme = Test-EditorRequest textDocument/definition 'twice' -2
    if ($scheme.uri -notmatch 'sample.sls$') { throw 'Missing Scheme definition' }
    $hover = Test-EditorRequest textDocument/hover 's/sum' -1
    if ($hover.contents.value -notmatch 'Sum unit prices') { throw 'Missing docstring' }
    $sig = Test-EditorRequest textDocument/signatureHelp 's/sum '
    if ($sig.signatures.Count -ne 2) { throw 'Missing overload' }
    $refs = @(Test-EditorRequest textDocument/references 'twice' -1)
    if ($refs.Count -lt 2) { throw 'Missing cross-language references' }
    Set-EditorBuffer '(import moi moi/view moi/layout moi/files moi/canvas:draw moi/playback moi/async (open shop) (prefix (only (sample) twice) test/))'
    foreach ($path in 'moi','moi/view','moi/layout','moi/files','moi/canvas:draw','moi/playback','moi/async','shop','sample') {
        $marker = if ($path -eq 'moi') { '(import moi' } else { $path }
        $file = if ($path -eq 'shop') { 'shop.moi' } else { $path.Split(':')[0] + '.sls' }
        $dest = Test-EditorRequest textDocument/definition $marker -1
        $help = (Test-EditorRequest textDocument/hover $marker -1).contents.value
        if (!$dest.uri.EndsWith("/$file") -or $dest.range.start.character -ne 9 -or
            $help -notmatch 'library' -or $help -notmatch 'export') { throw "Missing module navigation or hover for $path" }
    }
    if ((Test-EditorRequest textDocument/definition 'test/') -or
        (Test-EditorRequest textDocument/definition 'twice').range.start.line -eq 0) {
        throw 'A prefix or selected name was treated as a module'
    }
    Set-EditorBuffer '(import (prefix (moi layout) layout/) missing moi/view'
    if ((Test-EditorRequest textDocument/definition 'missing') -or
        (Test-EditorRequest textDocument/definition 'moi layout').uri -notmatch '/moi/layout.sls$' -or
        (Test-EditorRequest textDocument/definition 'moi/view').uri -notmatch '/moi/view.sls$') {
        throw 'Expected independent module links inside an unfinished header'
    }
    Set-EditorBuffer "(import) (defstruct Task [id title]) (defview view [task] task."
    $choices = @(Test-EditorRequest textDocument/completion 'task.')
    if ($choices.label -notcontains 'title' -or $choices.label -notcontains 'id') { throw 'Incomplete receiver' }
    Set-EditorBuffer "(import) (defstruct Task [id]) (def x (Task 1)) (list `"🍃`" x.oops)"
    $null = Test-EditorRequest textDocument/hover 'x.oops'
    if ($reports[$uri][0].message -notmatch 'no field oops' -or
        $reports[$uri][0].range.start.character -ne $text.IndexOf('oops')) { throw 'Wrong field diagnostic' }
    Set-EditorBuffer '(import (prefix (moi view) view/)) (view/row :r 8 :center (view/button :b "Save" (quote (save)))) (view/scroll-view :s body)'
    $button = Test-EditorRequest textDocument/signatureHelp 'view/button '
    $row = Test-EditorRequest textDocument/signatureHelp 'view/row '
    $scroll = Test-EditorRequest textDocument/signatureHelp 'view/scroll-view '
    if ($button.signatures[0].label -notmatch 'key name message' -or
        $row.signatures[0].label -notmatch 'key gap align .*children' -or $scroll.signatures.Count -ne 2) {
        throw 'Missing fixed, variadic or overloaded UI constructor signature'
    }
    Set-EditorBuffer '(import (open moi/ui)) (text "Today")'
    if ((Test-EditorRequest textDocument/hover 'open').contents.value -notmatch 'without a namespace' -or
        (Test-EditorRequest textDocument/hover 'text').contents.value -notmatch 'text string') {
        throw 'Missing direct import documentation'
    }
    Set-EditorBuffer '(import moi/ui:widgets) (widgets/text "Title")'
    if ((Test-EditorRequest textDocument/hover 'widgets/text').contents.value -notmatch 'widgets/text string') {
        throw 'Missing alias documentation'
    }
    Set-EditorBuffer '(import moi/ui) (ui/text  "Title")'
    $hint = (Test-EditorRequest textDocument/hover 'ui/text' -2).contents.value
    if ($hint -notmatch 'ui/text string' -or $hint -notmatch 'font-size' -or
        $hint -notmatch 'Returns' -or $hint -notmatch 'Example' -or
        $hint -notmatch 'ui/text "Today"' -or $hint -match 'expansion|define-syntax|gensym') {
        throw "Expected public view documentation. $hint"
    }
    $expanded = Test-EditorRequest moi/expand 'ui/text'
    if ($expanded -notmatch 'label' -or $reports[$uri].Count) { throw 'Missing expansion or stale diagnostics' }
    $change = Test-EditorRequest textDocument/formatting 'ui/text'
    if ($change.newText -notmatch 'ui/text "Title"') { throw 'No format edit' }
    Set-EditorBuffer "(library (demo) (export a b c d e f) (import (moi) (shop)))`r`n"
    $headerEdit = Test-EditorRequest textDocument/formatting 'export'
    $wanted = "(library (demo)`r`n  (export`r`n    a b c d e`r`n    f)`r`n  (import`r`n    (moi)`r`n    (shop)))`r`n"
    if ($headerEdit.newText -cne $wanted) { throw 'Expected five exports and one import per line with CRLF' }
    Set-EditorBuffer $wanted
    if (Test-EditorRequest textDocument/formatting 'import') { throw 'Formatted headers produced further edits' }
    Set-EditorBuffer '(import (prefix (rename (moi ui) (button save)) v/) (prefix (moi view) view/)) (v/save "OK" (on-click (quote (ok)))) (view/button :save "OK" (quote (ok)))'
    $named = (Test-EditorRequest textDocument/hover 'v/save').contents.value
    $positional = (Test-EditorRequest textDocument/hover 'view/button').contents.value
    $sig = Test-EditorRequest textDocument/signatureHelp 'v/save "OK" '
    if ($named -notmatch 'v/save "Save"' -or $named -notmatch 'on-click message' -or
        $positional -notmatch 'view/button key name message' -or $positional -match 'on-click' -or
        $sig.activeParameter -ne 1 -or $sig.signatures[0].documentation.value -notmatch 'Returns') {
        throw "Wrong help for renamed views or positional controls. $named $positional"
    }
    Set-EditorBuffer '(import (prefix (moi ui) u/)) (u/field "Note" (value title) (on-change edit))'
    if ((Test-EditorRequest textDocument/hover 'on-change').contents.value -notmatch 'proposed text') {
        throw 'Field callback must explain its text argument'
    }
    Set-EditorBuffer '(import (prefix (moi ui) u/)) (u/checkbox (checked done?) (on-change msg))'
    if ((Test-EditorRequest textDocument/hover 'on-change').contents.value -notmatch 'toggled') {
        throw 'Checkbox must explain its event value'
    }
    Set-EditorBuffer '(import (prefix (moi ui) u/)) (u/column (options (gap 8)) (u/text title))'
    if ((Test-EditorRequest textDocument/hover 'gap').contents.value -notmatch 'spacing between') {
        throw 'Missing contextual layout option help'
    }
    Set-EditorBuffer '(import (prefix (moi ui) u/)) (let ([u/text (fn "Local formatter." [s] s)]) (u/text "hi"))'
    $local = (Test-EditorRequest textDocument/hover 'u/text').contents.value
    if ($local -notmatch 'Local formatter' -or $local -match 'font-size') { throw "Shadowed name. $local" }
    Set-EditorBuffer '(import moi/view moi/motion) (def place view/at) (def at place) (at 4 8 96 44 control)'
    $alias = (Test-EditorRequest textDocument/hover '(at' -1).contents.value
    $sig = Test-EditorRequest textDocument/signatureHelp '(at 4 '
    if ($alias -notmatch 'at x y width height el' -or $alias -notmatch 'positioned element' -or
        $alias -notmatch 'at 16 24' -or $sig.activeParameter -ne 1 -or
        (Test-EditorRequest textDocument/definition '(at').uri -ne $uri) { throw "Lost alias help or identity. $alias" }
    Set-EditorBuffer '(import moi/motion) (def at "My own instructions." motion/at) (at 0)'
    $own = (Test-EditorRequest textDocument/hover '(at').contents.value
    if ($own -notmatch 'at x\)' -or $own -notmatch 'My own instructions') { throw "Alias override. $own" }
    Set-EditorBuffer '(import) (def a b) (def b a) (a 1) (suppress-greeting #t)'
    $null = Test-EditorRequest textDocument/hover '(a'
    $greeting = (Test-EditorRequest textDocument/hover 'suppress-greeting').contents.value
    if ($greeting -notmatch 'suppress-greeting\)' -or $greeting -notmatch 'suppress-greeting flag' -or
        $greeting -notmatch 'banner' -or $greeting -notmatch 'Example') { throw "Missing Chez parameter. $greeting" }
    Set-EditorBuffer '(import moi/reactive moi/view) (defsignal clicks "Tap count." 0) (defcomputed twice (* 2 (reactive/get clicks))) (defmemo badge "Score." [title] (view/label :value title)) (badge "Score")'
    foreach ($macro in 'defsignal','defcomputed','defmemo') {
        if ((Test-EditorRequest textDocument/hover $macro -1).contents.value -notmatch 'Defines[\s\S]*Example') {
            throw "Missing declaration help for $macro"
        }
    }
    if ((Test-EditorRequest textDocument/hover 'clicks').contents.value -notmatch 'Tap count' -or
        (Test-EditorRequest textDocument/hover 'twice').contents.value -notmatch 'computed cell' -or
        (Test-EditorRequest textDocument/signatureHelp 'badge ').signatures[0].label -ne '(badge title)' -or
        (Test-EditorRequest textDocument/definition 'title').range.start.character -ne $text.IndexOf('title')) {
        throw 'Missing signal, computed or memoized declaration details'
    }
    Set-EditorBuffer '(import shop) (defsignal clicks "Taps." 0) (defcomputed twice (* 2 @clicks)) (list @twice @shop/selected.owner.name @cli)'
    $clickRefs = @(Test-EditorRequest textDocument/references '@clicks' -1)
    $clickItem = Test-EditorRequest textDocument/completion '@cli' | Where-Object label -eq 'clicks'
    if ((Test-EditorRequest textDocument/hover '@clicks' -1).contents.value -notmatch 'Taps' -or
        (Test-EditorRequest textDocument/definition '@twice' -1).range.start.character -ne $text.IndexOf('twice') -or
        (Test-EditorRequest textDocument/definition 'owner.name' -1).uri -notmatch '/shop.moi$' -or
        $clickRefs.Count -ne 2 -or $clickRefs[1].range.start.character -ne $text.LastIndexOf('clicks') -or
        $clickItem.textEdit.range.start.character -ne ($text.LastIndexOf('@cli') + 1)) {
        throw 'Missing signal read navigation, references or completion'
    }
    Set-EditorBuffer '(import moi/reactive moi/view) (def clicks (reactive/signal 0)) (view/memo :count clicks build) (view/run-viewport initial update page)'
    if ((Test-EditorRequest textDocument/hover 'reactive/signal').contents.value -notmatch 'reactive/update! clicks' -or
        (Test-EditorRequest textDocument/hover 'view/memo').contents.value -notmatch 'reactive/get clicks' -or
        (Test-EditorRequest textDocument/hover 'view/run-viewport').contents.value -notmatch 'model screen safe') {
        throw 'Missing signal, component or root layout guidance'
    }
    Set-EditorBuffer '(import) (defn scale "Adjust a quantity." case [[x] x] [[x y] (* x y)]) (scale 2 3)'
    $function = (Test-EditorRequest textDocument/hover 'scale').contents.value
    if ($function -notmatch 'scale x\)' -or $function -notmatch 'scale x y' -or
        $function -notmatch 'Adjust a quantity') { throw "Missing user arities. $function" }
    if ((Test-EditorRequest textDocument/hover 'defn').contents.value -notmatch 'Defines') {
        throw 'Missing language form reference'
    }
    Set-EditorBuffer '(import moi/files moi/playback moi/async moi/camera moi/http moi/database) (playback/seek! 12) (files/read-text root name) (async/perform-when path [id] [report stop] #f) (http/status res) (camera/status) database/sql-null'
    foreach ($case in @(
        @('playback/seek!', 'absolute position'), @('files/read-text', 'UTF-8'),
        @('async/perform-when', 'cancel'), @('http/status', 'HTTP status'),
        @('camera/status', 'pending'), @('database/sql-null', 'SQL NULL')
    )) {
        $doc = (Test-EditorRequest textDocument/hover $case[0]).contents.value
        if ($doc -notmatch $case[1] -or $doc -notmatch 'Returns' -or $doc -notmatch 'Example') {
            throw "Incomplete SDK help for $($case[0]). $doc"
        }
    }
    Set-EditorBuffer '(import (prefix (moi ui) u/)) (u/text (font-size x)) (quote (u/text x))'
    if ((Test-EditorRequest textDocument/hover 'font-size') -or (Test-EditorRequest textDocument/hover 'u/text')) {
        throw 'Unexpected hover on an ordinary call or quoted data'
    }
    Set-EditorBuffer '(import (prefix (moi ui) v/)) (v/tex'
    $choice = Test-EditorRequest textDocument/completion 'v/tex' | Where-Object label -eq 'v/text'
    if ($choice.documentation.value -notmatch 'v/text "Today"') { throw 'Missing documentation during completion' }
    Set-EditorBuffer '(import (prefix (only (moi ui) text) ui/)) (list 1 2 3)'
    $core = (Test-EditorRequest textDocument/hover 'list').contents.value
    $listSig = Test-EditorRequest textDocument/signatureHelp 'list 1 2 '
    if ($core -notmatch 'list value' -or $core -notmatch 'proper list' -or $core -notmatch 'Example' -or
        $listSig.activeParameter -ne 0 -or $listSig.signatures[0].documentation.value -notmatch 'proper list') {
        throw "Missing built-in reference. $core"
    }
    if ((Test-EditorRequest textDocument/definition 'list') -or (Test-EditorRequest textDocument/references 'list')) {
        throw 'A built-in should not point at a fabricated file'
    }
    foreach ($word in 'import','prefix','only') {
        $help = (Test-EditorRequest textDocument/hover $word -1).contents.value
        if ($help -notmatch "\($word import-set" -or $help -notmatch 'Effect' -or $help -notmatch 'Example') {
            throw "Missing header documentation for $word. $help"
        }
    }
    Set-EditorBuffer '(import (prefix (moi ui) ui/'
    if ((Test-EditorRequest textDocument/signatureHelp 'prefix ').signatures[0].label -ne '(prefix import-set prefix)') {
        throw 'Missing signature in incomplete import'
    }
    Set-EditorBuffer '(import (pref'
    $prefix = Test-EditorRequest textDocument/completion 'pref' | Where-Object label -eq 'prefix'
    if ($prefix.documentation.value -notmatch 'ui/text') { throw 'Missing import completion reference' }
    Set-EditorBuffer '(import (list tools) (prefix (only (moi ui) text) ui/))'
    if ((Test-EditorRequest textDocument/hover 'list') -or
        (Test-EditorRequest textDocument/hover 'text').contents.value -notmatch 'font-weight') {
        throw 'Confused a library name with a procedure or lost an import selector'
    }
    Set-EditorBuffer '(import) (let ([list (fn "Local constructor." [x] x)]) (list 1)) (prefix x) (quote (map x))'
    if ((Test-EditorRequest textDocument/hover 'list').contents.value -notmatch 'Local constructor' -or
        (Test-EditorRequest textDocument/hover 'prefix') -or (Test-EditorRequest textDocument/hover 'map')) {
        throw 'Unexpected Chez help for local binding, contextual keyword or quoted data'
    }
    Set-EditorBuffer '(import) (fil'
    $filter = Test-EditorRequest textDocument/completion 'fil' | Where-Object label -eq 'filter'
    if ($filter.documentation.value -notmatch 'filter even') { throw 'Missing built-in completion help' }
    # Opening an unchanged dependency must not queue diagnostics for every
    # tab ahead of hover. An unsaved library edit must still reach importers.
    Set-EditorBuffer '(import (open shop)) (total)'
    $null = Test-EditorRequest textDocument/hover 'total' -1
    $reports.Remove($uri)
    $shop = [uri]::new("$root/tests/language/shop.moi").AbsoluteUri
    $disk = [IO.File]::ReadAllText("$root/tests/language/shop.moi")
    Send-EditorMessage textDocument/didOpen @{textDocument=@{uri=$shop;languageId='moi';version=1;text=$disk}} -Notify
    if ((Test-EditorRequest textDocument/hover 'total' -1).contents.value -notmatch 'Sum unit prices' -or
        $reports.ContainsKey($uri)) { throw 'Opening an unchanged library invalidated its importer' }
    Send-EditorMessage textDocument/didChange @{textDocument=@{uri=$shop;version=2}
        contentChanges=@(@{text=$disk.Replace('Sum unit prices','Unsaved documentation')})} -Notify
    if ((Test-EditorRequest textDocument/hover 'total' -1).contents.value -notmatch 'Unsaved documentation' -or
        !$reports.ContainsKey($uri)) { throw 'Stale dependency after editing' }
    Send-EditorMessage textDocument/didClose @{textDocument=@{uri=$shop}} -Notify
    if ((Test-EditorRequest textDocument/hover 'total' -1).contents.value -notmatch 'Sum unit prices') {
        throw 'Stale dependency after closing without saving'
    }
    Send-EditorMessage textDocument/didClose @{textDocument=@{uri=$uri}} -Notify
    $null = Send-EditorMessage shutdown @{}
    Send-EditorMessage exit @{} -Notify
    if (!$proc.WaitForExit(5000) -or $proc.ExitCode) { throw 'Server shutdown failed' }
    'PASS stdio, Unicode, completion, diagnostics, hover, signatures, expansion, formatting and references'
} finally {
    if (!$proc.HasExited) { $proc.Kill($true) }
    $proc.Dispose()
}
