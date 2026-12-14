#Requires -Version 7.0
param([string]$Serial)
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot
$work = Join-Path $root 'build/checks'
$token = [guid]::NewGuid().ToString('N')
$id = "org.moi.linktest.t$token"
$project = Join-Path $work "Links-$token"
$sdk = if ($env:MOI_SDK) { $env:MOI_SDK } else { "$HOME/.moi/sdk" }
$adb = "$sdk/android/platform-tools/adb.exe"
$installed = $false
$proc = $null
$driver = $env:SDL_VIDEODRIVER
$renderer = $env:SDL_RENDER_DRIVER
function Invoke-MoiLinkAdb {
    & $adb -s $Serial @args
    if ($LASTEXITCODE) { throw "ADB failed $args" }
}
function Start-MoiLink($n) {
    $out = Invoke-MoiLinkAdb shell am start -W -a android.intent.action.VIEW -d "moi-test://note/$n" -p $id
    if (!($out -match 'Status: ok')) { throw "Unable to resolve link $n" }
}
function Wait-MoiLink($n) {
    $deadline = (Get-Date).AddSeconds(20)
    do {
        Start-Sleep -Milliseconds 400
        $log = if ($Serial) { Invoke-MoiLinkAdb logcat -d "--pid=$appPid" -v raw }
               else { Get-Content "$work/link.err","$work/link.out" }
        $seen = @($log -match "moi: link received $n$")
        if ($seen.Count -eq 1) { return }
        if ($seen.Count -gt 1) { throw "Duplicate delivery $n" }
    } while ((Get-Date) -lt $deadline)
    $log | Select-Object -Last 12
    throw "Link $n did not arrive"
}
try {
    if ($Serial -and ($Serial -notmatch '^emulator-\d+$' -or
        (Invoke-MoiLinkAdb emu avd name | Select-Object -First 1).Trim() -notin 'moiarm','moi30','moi16k')) {
        throw 'Use a dedicated moi emulator'
    }
    & "$root/moi.ps1" new $project -Name 'moi link test' -Id $id
    if ($LASTEXITCODE) { throw 'New project failed' }
    $config = Get-Content "$project/moi.json" -Raw | ConvertFrom-Json -AsHashtable
    $config.linkScheme = 'https'
    [IO.File]::WriteAllText("$project/moi.json", ($config | ConvertTo-Json))
    & "$root/moi.ps1" check $project *> $null
    if (!$LASTEXITCODE) { throw 'Accepted a web scheme as custom protocol' }
    $config.linkScheme = 'moi-test'
    [IO.File]::WriteAllText("$project/moi.json", ($config | ConvertTo-Json))
    [IO.File]::WriteAllText("$project/main.ss", @'
(import (chezscheme) (prefix (moi) m:) (prefix (moi navigation) n:))
(define (update x event)
  (when (eq? (car event) 'open-url)
    (let ([path (n:link-parts "moi-test" (cadr event))])
      (assert (and path (equal? (car path) "note")))
      (m:log-line (string-append "link received " (cadr path)))))
  x)
(m:run 0 update (lambda (x) (m:clear #x123456)))
'@)
    $target = if ($Serial) { 'x86_64' } else { 'windows' }
    & "$root/moi.ps1" build "$project/main.ss" -Target $target
    if ($LASTEXITCODE) { throw 'Build failed' }
    if ($Serial) {
        if (((Invoke-MoiLinkAdb install "$root/build/moi-x86_64.apk") -join ' ') -notmatch 'Success') { throw 'Install failed' }
        $installed = $true
        Start-MoiLink 41
        $appPid = (Invoke-MoiLinkAdb shell pidof $id).Trim()
        Wait-MoiLink 41
        Start-MoiLink 42
        Wait-MoiLink 42
        Wait-MoiLink 41
        if ((Invoke-MoiLinkAdb shell pidof $id).Trim() -ne $appPid) { throw 'Unexpected restart' }
        'PASS Android cold and running deep links in the same process'
    } else {
        $env:SDL_VIDEODRIVER = 'dummy'
        $env:SDL_RENDER_DRIVER = 'software'
        $dir = "$root/build/windows/native"
        $opt = @{ FilePath="$dir/moi.exe"; WorkingDirectory=$dir; WindowStyle='Hidden'; PassThru=$true
                  ArgumentList=@('--open','moi-test://note/41')
                  RedirectStandardError="$work/link.err"; RedirectStandardOutput="$work/link.out" }
        $proc = Start-Process @opt
        Wait-MoiLink 41
        'PASS Windows --open deep link'
    }
} finally {
    $env:SDL_VIDEODRIVER = $driver
    $env:SDL_RENDER_DRIVER = $renderer
    if ($proc -and !$proc.HasExited) { $proc.Kill(); $proc.WaitForExit() }
    if ($installed) { Invoke-MoiLinkAdb uninstall $id }
    if (Test-Path -LiteralPath $project) {
        $actual = (Resolve-Path -LiteralPath $project).Path
        if ((Split-Path $actual) -eq $work -and (Split-Path $actual -Leaf) -eq "Links-$token") {
            Remove-Item -LiteralPath $actual -Recurse -Force
        }
    }
}
