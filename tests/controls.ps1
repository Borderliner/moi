#Requires -Version 7.0
param([Parameter(Mandatory)][string]$Serial, [ValidateSet('x86_64','arm64-v8a')][string]$Target='x86_64')
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot
$work = Join-Path $root 'build/checks'
$sdk = if ($env:MOI_SDK) { $env:MOI_SDK } else { "$HOME/.moi/sdk" }
$adb = "$sdk/android/platform-tools/adb.exe"
$token = [guid]::NewGuid().ToString('N')
$id = "org.moi.readingtest.t$token"
$project = Join-Path $work "Reading-$token"
$xml = "/data/local/tmp/moi-$token.xml"
$installed = $false
function Invoke-ReadingAdb {
    & $adb -s $Serial @args
    if ($LASTEXITCODE) { throw "ADB failed $args" }
}
function Get-ReadingNodes {
    $null = Invoke-ReadingAdb shell uiautomator dump $xml
    $raw = Invoke-ReadingAdb shell cat $xml
    ([xml]($raw -join '')).SelectNodes("//*[@package='$id' and (@text!='' or @content-desc!='')]")
}
function Find-ReadingNode($label) {
    $limit = (Get-Date).AddSeconds(18)
    do {
        $items = @(Get-ReadingNodes)
        $item = $items | Where-Object { $_.text -eq $label -or $_.'content-desc' -eq $label } | Select-Object -First 1
        if ($item) { return $item }
        Start-Sleep -Milliseconds 400
    } while ((Get-Date) -lt $limit)
    throw "Missing $label in $($items.text)"
}
function Select-ReadingItem($label) {
    $item = Find-ReadingNode $label
    if ($item.bounds -notmatch '^\[(\d+),(\d+)\]\[(\d+),(\d+)\]$') { throw 'No bounds' }
    $x = [int](([int]$Matches[1] + [int]$Matches[3]) / 2)
    $y = [int](([int]$Matches[2] + [int]$Matches[4]) / 2)
    Invoke-ReadingAdb shell input tap $x $y
    Start-Sleep -Milliseconds 650
}
if ($Serial -notmatch '^emulator-\d+$' -or
    (Invoke-ReadingAdb emu avd name | Select-Object -First 1).Trim() -notin 'moiarm','moi30','moi16k') {
    throw 'Use a dedicated moi emulator'
}
try {
    $null = [IO.Directory]::CreateDirectory($project)
    Copy-Item -LiteralPath "$root/examples/reading.ss" -Destination "$project/main.ss"
    [IO.File]::WriteAllText("$project/moi.json", (@{name='Reading';id=$id} | ConvertTo-Json))
    & "$root/moi.ps1" build $project -Target $Target
    if ($LASTEXITCODE) { throw 'Reading build failed' }
    if (((Invoke-ReadingAdb install "$root/build/moi-$Target.apk") -join ' ') -notmatch 'Success') { throw 'Install failed' }
    $installed = $true
    $null = Invoke-ReadingAdb shell am start -W -n "$id/org.moi.scheme.MoiActivity"
    Start-Sleep -Seconds 2
    $null = Find-ReadingNode '8 of 30 pages'
    foreach ($pair in @(@('Dark theme','Switch'), @('Pages','RadioButton'),
                         @('Read today','SeekBar'), @('Daily goal','ProgressBar'))) {
        $item = Find-ReadingNode $pair[0]
        if ($item.class -ne "android.widget.$($pair[1])") { throw "Wrong class for $($pair[0])" }
    }
    Select-ReadingItem 'Dark theme'
    if ((Find-ReadingNode 'Dark theme').checked -ne 'true') { throw 'Switch did not toggle' }
    Select-ReadingItem 'Minutes'
    if ((Find-ReadingNode 'Minutes').checked -ne 'true') { throw 'Radio did not change' }
    $null = Find-ReadingNode '15 of 60 minutes'
    Select-ReadingItem 'Read today'
    $null = Find-ReadingNode '30 of 60 minutes'
    Invoke-ReadingAdb shell input keyevent DPAD_RIGHT
    $null = Find-ReadingNode '31 of 60 minutes'
    Select-ReadingItem 'Pages'
    $null = Find-ReadingNode '8 of 30 pages'
    "PASS Reading $Target roles, checked states, slider tap, keyboard and progress"
} finally {
    if ($installed) {
        Invoke-ReadingAdb shell rm -f $xml
        Invoke-ReadingAdb uninstall $id
    }
    if (Test-Path -LiteralPath $project) {
        $actual = (Resolve-Path -LiteralPath $project).Path
        if ((Split-Path $actual) -eq $work -and (Split-Path $actual -Leaf) -eq "Reading-$token") {
            Remove-Item -LiteralPath $actual -Recurse -Force
        }
    }
}
