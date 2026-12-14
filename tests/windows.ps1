# Exercise the extracted Windows bundle without opening a desktop window.
#Requires -Version 7.4
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot
Set-Location $root
$sdk = if ($env:MOI_SDK) { $env:MOI_SDK } else { "$HOME/.moi/sdk" }
$chez = "$sdk/csv10.4.1/ta6nt/bin/ta6nt/scheme.exe"
$dest = "$root/build/checks/windows"
$dir = "$dest/$([guid]::NewGuid().ToString('N'))"
$null = [IO.Directory]::CreateDirectory($dir)

function Invoke-CheckTool {
    $cmd, $arguments = $args
    & $cmd @arguments
    if ($LASTEXITCODE) { throw "Failed $cmd $arguments" }
}
function Invoke-Bundle($status) {
    $start = [Diagnostics.ProcessStartInfo]::new("$dir/moi.exe", '--smoke')
    $start.WorkingDirectory = $dir
    $start.UseShellExecute = $false
    $start.CreateNoWindow = $true
    $start.RedirectStandardOutput = $start.RedirectStandardError = $true
    $start.Environment['SDL_VIDEODRIVER'] = 'dummy'
    $start.Environment['SDL_RENDER_DRIVER'] = 'software'
    $proc = [Diagnostics.Process]::Start($start)
    $out = $proc.StandardOutput.ReadToEndAsync()
    $err = $proc.StandardError.ReadToEndAsync()
    if (!$proc.WaitForExit(20000)) { $proc.Kill(); throw 'Desktop smoke test timed out' }
    $log = $out.Result + $err.Result
    if ($proc.ExitCode -ne $status) { throw "Unexpected exit $($proc.ExitCode). $log" }
    $log
}

Invoke-CheckTool pwsh -NoProfile -File tools/moi.ps1 new "$dir/starter.ss"
if ([IO.File]::ReadAllText("$dir/starter.ss").Replace([string][char]13,'') -cne
    [IO.File]::ReadAllText("$root/tools/templates/minimal.ss").Replace([string][char]13,'')) {
    throw 'Wrong starter content'
}
Invoke-CheckTool pwsh -NoProfile -File tools/moi.ps1 build --target windows
[IO.Compression.ZipFile]::ExtractToDirectory("$root/build/moi-windows-x64.zip",$dir)
$log = Invoke-Bundle 0
[IO.File]::WriteAllText("$dest/run.log",$log)
foreach ($line in 'heap ready','before GC: 42','after GC: 42','first frame','taps: 1','motion','stopped') {
    if ([regex]::Matches($log,[regex]::Escape("moi: $line")).Count -ne 1) { throw "Expected one $line. $log" }
}
$hashes = foreach ($i in 0..2) {
    $file = "$dir/frame-$i.png"
    if ([Convert]::ToHexString([IO.File]::ReadAllBytes($file),0,4) -ne '89504E47') { throw 'Invalid PNG frame' }
    $name = @('greeting','taps','motion')[$i]
    Copy-Item $file "$dest/$name.png" -Force
    (Get-FileHash $file).Hash
}
if (@($hashes | Sort-Object -Unique).Count -ne 3) { throw 'Expected three distinct frames' }
# Only change the extracted test copy.
[IO.File]::Delete("$dir/app.boot")
$missing = Invoke-Bundle 1
if (!$missing.Contains('cannot read app.boot')) { throw $missing }
Invoke-CheckTool $chez --script tools/compile.ss host "$root/tests/failure.ss" "$dir/failure.so" "$dir/app.boot"
$failure = Invoke-Bundle 1
if (!$failure.Contains('Unhandled Scheme error') -or !$failure.Contains('draw probe failed')) { throw $failure }
[IO.File]::WriteAllBytes("$dir/petite.boot",[byte[]]@())
$empty = Invoke-Bundle 1
if (!$empty.Contains('empty boot asset: petite.boot')) { throw $empty }
[IO.File]::WriteAllText("$dest/diagnostics.log",$missing + $failure + $empty)
foreach ($suite in 'services','runtime') {
    Invoke-CheckTool $chez --libdirs 'tests/mocks;scheme' --script "tests/$suite.ss"
}
"PASS Windows bundle, software frames, startup failures and mocked services in $dest"
