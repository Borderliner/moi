#Requires -Version 7.4
param([string]$Archives, [string]$Registry, [string[]]$Targets = @('windows','arm64-v8a','x86_64'))
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot
$work = "$root/build/checks/eco-$([guid]::NewGuid().ToString('N'))"
$app = "$work/Reader"
function Invoke-EcosystemCli {
    & "$root/moi.ps1" @args
    if ($LASTEXITCODE) { throw "Failed $args" }
}
Invoke-EcosystemCli new $app
Copy-Item "$PSScriptRoot/ecosystem/main.moi" -Destination $app -Force
Copy-Item "$PSScriptRoot/ecosystem/check.moi" -Destination "$app/tests"
foreach ($name in 'moi-test','moi-forms','moi-icons','moi-i18n','moi-charts','moi-markdown') {
    $version = if ($name -in 'moi-charts','moi-markdown') { '0.1.0-preview.1' } else { '0.1.0' }
    $source = if ($Archives) { "$Archives/$name-$version.zip" } else { "$name@$version" }
    $opts = @('--project',$app)
    if ($name -eq 'moi-test') { $opts += '--dev' }
    if ($Registry) { $opts += '--registry',$Registry }
    Invoke-EcosystemCli add $source @opts
}
$env:MOI_REGISTRY = "$work/no-index.json"
Invoke-EcosystemCli test $app
foreach ($target in $Targets) {
    $log = Invoke-EcosystemCli build $app --release --target $target | Tee-Object -FilePath "$work/$target.log"
    if ($log -match 'Verified moi-test') { throw 'Test package reached production build' }
    $file = ($log | Where-Object { $_ -match '^Built .+\.(zip|apk)$' } | Select-Object -Last 1).Substring(6)
    $zip = [IO.Compression.ZipFile]::OpenRead($file)
    try {
        $icons = @($zip.Entries | Where-Object FullName -like '*content/packages/moi-icons/*.svg')
        if ($icons.Count -ne 32) { throw 'Missing icon assets' }
        $notice = $zip.Entries | Where-Object FullName -like '*NOTICES.txt' | Select-Object -First 1
        $reader = [IO.StreamReader]::new($notice.Open())
        try { $text = $reader.ReadToEnd() } finally { $reader.Dispose() }
        if ($text -match '(?m)^moi-test\r?$' -or $text -notmatch '(?m)^moi-icons\r?$') { throw 'Unexpected release notices' }
    } finally { $zip.Dispose() }
    if ($target -eq 'windows') {
        $dir = "$work/run"
        [IO.Compression.ZipFile]::ExtractToDirectory($file,$dir)
        $env:SDL_VIDEODRIVER = 'dummy'
        $proc = Start-Process -FilePath "$dir/appreader.exe" -WorkingDirectory $dir -WindowStyle Hidden -ArgumentList '--smoke' -PassThru
        if (!$proc.WaitForExit(30000)) { $proc.Kill(); throw 'Smoke timeout' }
        if ($proc.ExitCode -or !(Test-Path "$dir/frame-2.png")) { throw 'Smoke failed' }
    }
    "Verified ecosystem release on $target in $work"
}
