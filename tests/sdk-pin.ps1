$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot
. "$root/tools/project.ps1"
. "$root/tools/libraries.ps1"
$project = "$root/build/checks/pin $([guid]::NewGuid().ToString('N'))"
$null = [IO.Directory]::CreateDirectory($project)
'{"name":"Pin","id":"org.moi.pin"}' | Set-Content "$project/moi.json"
$version = (Get-MoiSdkVersion).ToString()
$version | Set-Content "$project/.moi-version"
& pwsh -NoProfile -File "$root/tools/moi.ps1" deps $project
if ($LASTEXITCODE) { throw 'Rejected compatible SDK pin' }
foreach ($bad in '../other','01.1.1','0.1.0-beta.1','v0.1.0','0.0.0') {
    $bad | Set-Content "$project/.moi-version"
    $log = & pwsh -NoProfile -File "$root/tools/moi.ps1" deps $project 2>&1 | Out-String
    if (!$LASTEXITCODE -or $log -notmatch 'stable SDK version|requires moi') { throw "Unexpected pin result for $bad. $log" }
}
# An installed launcher can select a second installed SDK without downloading.
$sdk = $project
$root = "$project/current"
$candidate = "$sdk/moi/0.0.0"
foreach ($folder in $root,$candidate) {
    $null = [IO.Directory]::CreateDirectory("$folder/tools")
    'fixture' | Set-Content "$folder/.source-sha256"
}
$null = [IO.Directory]::CreateDirectory("$candidate/android/app")
"versionName '0.0.0'" | Set-Content "$candidate/android/app/build.gradle"
'fixture' | Set-Content "$candidate/tools/moi.ps1"
if ((Get-MoiPinnedSdk "$project/moi.json") -ne "$candidate/tools/moi.ps1") { throw 'Version selection failed' }
'PASS exact SDK pins, missing releases, invalid values and installed version selection'
