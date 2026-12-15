#Requires -Version 7.4
# Inspect the actual ZIP rather than an intermediate CMake executable.
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot
$token = [guid]::NewGuid().ToString('N')
$id = "org.moi.production.t$token"
$project = "$root/build/checks/win-$token"
& "$root/moi.ps1" new $project -Name 'Archive' -Id $id
if ($LASTEXITCODE) { throw 'New project failed' }
. "$root/tools/project.ps1"
foreach ($bad in '../abc','NUL','a.exe','COM1','...','a/b','a.b','',3) {
    try { Test-MoiExecutable $bad } catch { continue }
    throw "Accepted unsafe executable $bad"
}
$app = Get-Content "$project/moi.json" -Raw | ConvertFrom-Json -AsHashtable
$app.executable = 'Archive'
$app.version = '1.2.3-beta.1'
$app | ConvertTo-Json | Set-Content "$project/moi.json"
# Catch stdout failures both during boot and at the Scheme greeting.
$file = "$project/main.moi"
$entry = Get-Content -LiteralPath $file
$entry = $entry -replace '^\(view/run ', '(display "app started") (flush-output-port) (view/run '
$entry | Set-Content -LiteralPath $file
& "$root/moi.ps1" build $project --release --target windows
if ($LASTEXITCODE) { throw 'Release failed' }
$env:MOI_BUILD_TRACE = '1'
$repeat = & "$root/moi.ps1" build $project --release --target windows
if ($LASTEXITCODE -or $repeat -notcontains 'Reused Scheme boot files' -or
    $repeat -notcontains 'Reused verified Windows archive' -or
    $repeat -notcontains 'Ninja confirmed Windows native outputs are current') {
    throw "Unexpected work on a repeat release build: $repeat"
}
$base = "$root/build/release/$id/Archive-1.2.3-beta.1-windows-x64"
if (!(Test-Path "$base.pdb")) { throw 'Missing private symbols' }
# Corruption and content-only changes must each force a fresh archive,
# even if the native executable and both boot images are unchanged.
[IO.File]::WriteAllText("$base.zip",'damaged')
$repair = & "$root/moi.ps1" build $project --release --target windows
if ($LASTEXITCODE -or $repair -contains 'Reused verified Windows archive') { throw 'Reused damaged ZIP' }
$null = [IO.Directory]::CreateDirectory("$project/assets")
[IO.File]::WriteAllText("$project/assets/note.txt",'new asset')
$changed = & "$root/moi.ps1" build $project --release --target windows
if ($LASTEXITCODE -or $changed -contains 'Reused verified Windows archive') { throw 'Missed asset edit' }
$dest = "$project/unpacked"
[IO.Compression.ZipFile]::ExtractToDirectory("$base.zip", $dest)
if ([IO.File]::ReadAllText("$dest/content/note.txt") -ne 'new asset') { throw 'Missing asset' }
$exe = "$dest/Archive.exe"
$bytes = [IO.File]::ReadAllBytes($exe)
$pe = [BitConverter]::ToInt32($bytes, 60)
if ([BitConverter]::ToUInt16($bytes, $pe + 24 + 68) -ne 2) { throw 'Expected GUI subsystem' }
if (Get-ChildItem -LiteralPath $dest -Recurse -File | Where-Object Name -Match '(^moi\.exe$|\.pdb$|\.ss$|\.sls$|^scheme\.boot$|^initial\.so$)') {
    throw 'Unexpected development or debugging files in release'
}
$env:SDL_VIDEODRIVER = 'dummy'
$env:SDL_RENDER_DRIVER = 'software'
$p = Start-Process -FilePath $exe -WindowStyle Hidden -WorkingDirectory $project -ArgumentList '--smoke' -PassThru
if (!$p.WaitForExit(20000)) { $p.Kill(); throw 'Desktop release timed out' }
if ($p.ExitCode -or !(Test-Path "$project/frame-2.png")) { throw 'Desktop release failed' }
"PASS Windows release packaging, GUI subsystem, private symbols and execution in $project"
