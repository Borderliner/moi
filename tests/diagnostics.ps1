#Requires -Version 7.4
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot
$token = [guid]::NewGuid().ToString('N')
$id = "org.moi.reports.t$token"
$project = "$root/build/checks/reports-$token"
$null = [IO.Directory]::CreateDirectory($project)
@{ name='Reports'; id=$id; version='3.2.1'; executable='Report' } | ConvertTo-Json | Set-Content "$project/moi.json"
@'
(import (chezscheme) (prefix (moi) m:) (prefix (moi diagnostics) d:))
(define previous (d:last-failure))
(define (update s e)
  (cond [(not previous)
         (if (eq? (car e) 'start)
             (m:with-effects s (m:dispatch '(fixture "event-secret")))
             (error 'private "message-secret"))]
        [(eq? (car e) 'start)
         (d:clear-failure!)
         (assert (not (d:last-failure)))
         (call-with-output-file "result.txt" (lambda (p) (display previous p)))
         1]
        [else (+ 1 s)]))
(m:run 0 update (lambda (s) (m:clear #x111b25)))
'@ | Set-Content "$project/main.ss"
& "$root/moi.ps1" build $project --release --target windows
if ($LASTEXITCODE) { throw 'Build failed' }
[IO.Compression.ZipFile]::ExtractToDirectory("$root/build/release/$id/Report-3.2.1-windows-x64.zip", "$project/app")
$env:SDL_VIDEODRIVER = 'dummy'
$env:SDL_RENDER_DRIVER = 'software'
foreach ($n in 1,2) {
    $p = Start-Process -FilePath "$project/app/Report.exe" -WindowStyle Hidden -WorkingDirectory $project -ArgumentList '--smoke' -PassThru -RedirectStandardError "$project/run$n.log"
    if (!$p.WaitForExit(20000)) { $p.Kill(); throw "Timeout $project" }
    if ($p.ExitCode -ne (2 - $n)) { throw "Unexpected exit $($p.ExitCode) on launch $n in $project" }
}
foreach ($file in 'run1.log','result.txt') {
    $text = Get-Content "$project/$file" -Raw
    if ($text -match 'secret|fixture|private' -or $text -notmatch 'during update' -or
        !$text.Contains($id) -or !$text.Contains('3.2.1') -or !$text.Contains('windows')) {
        throw "Unexpected failure data in $project/$file"
    }
}
"PASS redacted failure saved across restart, read and cleared from the app in $project"
