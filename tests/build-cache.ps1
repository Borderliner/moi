# Test dependency invalidation with equal-size edits and restored file times.
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot
$project = "$root/build/checks/cache $([guid]::NewGuid().ToString('N'))"
$null = [IO.Directory]::CreateDirectory($project)
$env:MOI_BUILD_TRACE = '1'
$env:MOI_CACHE = $null
function Test-Compile($pattern, [switch]$Fails) {
    $log = & pwsh -NoProfile -File "$root/tools/moi.ps1" check $project 2>&1 | Out-String
    if (($LASTEXITCODE -ne 0) -ne $Fails.IsPresent -or $log -notmatch $pattern) {
        throw "Expected $pattern from compiler. $log"
    }
}
'{"id":"org.moi.cache","name":"Cache"}' | Set-Content "$project/moi.json"
'(import (chezscheme) (left) (right)) (assert (= value offset))' | Set-Content "$project/main.ss"
'(library (left) (export value) (import (chezscheme) (syntax-helper)) (define value (sample)))' |
    Set-Content "$project/left.sls"
'(library (right) (export offset) (import (chezscheme)) (define offset 1))' | Set-Content "$project/right.sls"
$macro = "$project/syntax-helper.sls"
$code = '(library (syntax-helper) (export sample) (import (chezscheme)) (define-syntax sample (syntax-rules () [(_) 1])))'
[IO.File]::WriteAllText($macro,$code)
$stamp = [IO.File]::GetLastWriteTimeUtc($macro)
Push-Location -LiteralPath $project
try {
    Test-Compile 'reused 0, compile 3'
    Test-Compile 'reused 3, compile 0'
    [IO.File]::WriteAllText($macro,$code.Replace('_) 1','_) z'))
    [IO.File]::SetLastWriteTimeUtc($macro,$stamp)
    Test-Compile 'reused 1, compile 2' -Fails
    [IO.File]::WriteAllText($macro,$code.Replace('_) 1','_) 2'))
    [IO.File]::SetLastWriteTimeUtc($macro,$stamp)
    Test-Compile 'reused 1, compile 2'
    Test-Compile 'reused 3, compile 0'
    $env:MOI_CACHE = 'off'
    Test-Compile 'cache bypassed'
    $env:MOI_CACHE = $null
    ('(import (chezscheme)) (include "' + $project.Replace('\','/') + '/part.ss")') | Set-Content "$project/main.ss"
    '(void)' | Set-Content "$project/part.ss"
    Test-Compile 'cache bypassed'
} finally { Pop-Location }
. "$root/tools/project.ps1"
. "$root/tools/libraries.ps1"
$plugin = "$project/vendor/fixture"
New-MoiPackageProject $plugin native
'MIT fixture' | Set-Content "$plugin/LICENSE"
'(import (chezscheme) (fixture)) (platform-name)' | Set-Content "$project/main.ss"
foreach ($revision in 1,2) {
    # Keep the Scheme wrapper identical, changing only the pinned native code.
    "// revision $revision" | Add-Content "$plugin/native/plugin.c"
    New-MoiLibrary $plugin -Publish -Destination "$project/v$revision"
    $name = "v$revision/fixture-0.1.0.zip"
    $pin = @{version='0.1.0';source=$name;sha256=(Get-FileHash "$project/$name").Hash.ToLowerInvariant()}
    @{id='org.moi.cache';name='Cache';dependencies=@{fixture=$pin}} |
        ConvertTo-Json -Depth 8 | Set-Content "$project/moi.json"
    Test-Compile 'reused 0, compile 1'
    Test-Compile 'reused 1, compile 0'
}
. "$root/tools/cache.ps1"
$entry = "$project/cache"
$file = "$project/object"
[IO.File]::WriteAllText($file,'initial')
$null = Save-MoiObjects $entry @($file)
[IO.File]::WriteAllText("$entry/0",'corrupt')
if (Restore-MoiObjects $entry @($file)) { throw 'Restored corrupt object' }
if ([IO.File]::ReadAllText($file) -ne 'initial') { throw 'Overwrote known good file' }
'PASS cold and warm builds, macros, native pins, failed build recovery, bypass and damaged objects'
