#Requires -Version 7.0
param([Parameter(Mandatory)][string]$Serial, [ValidateSet('x86_64','arm64-v8a')][string]$Target='x86_64')
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot
$work = Join-Path $root 'build/checks'
$sdk = if ($env:MOI_SDK) { $env:MOI_SDK } else { "$HOME/.moi/sdk" }
$adb = "$sdk/android/platform-tools/adb.exe"
$token = [guid]::NewGuid().ToString('N')
$id = "org.moi.foliotest.t$token"
$project = Join-Path $work "Folio-$token"
$xml = "/data/local/tmp/moi-$token.xml"
$installed = $false
function Invoke-FolioAdb {
    & $adb -s $Serial @args
    if ($LASTEXITCODE) { throw "ADB failed $args" }
}
function Get-FolioNodes {
    $null = Invoke-FolioAdb shell uiautomator dump $xml
    $raw = Invoke-FolioAdb shell cat $xml
    ([xml]($raw -join '')).SelectNodes("//*[@package='$id' and (@text!='' or @content-desc!='')]")
}
function Find-FolioNode($label) {
    $limit = (Get-Date).AddSeconds(18)
    do {
        $items = @(Get-FolioNodes)
        $item = $items | Where-Object { $_.text -eq $label -or $_.'content-desc' -eq $label } | Select-Object -First 1
        if ($item) { return $item }
        Start-Sleep -Milliseconds 400
    } while ((Get-Date) -lt $limit)
    throw "Missing $label in $($items.text)"
}
function Select-FolioItem($label) {
    $item = Find-FolioNode $label
    if ($item.bounds -notmatch '^\[(\d+),(\d+)\]\[(\d+),(\d+)\]$') { throw 'No bounds' }
    $x = [int](([int]$Matches[1] + [int]$Matches[3]) / 2)
    $y = [int](([int]$Matches[2] + [int]$Matches[4]) / 2)
    Invoke-FolioAdb shell input tap $x $y
    Start-Sleep -Milliseconds 650
}
function Restart-Folio {
    Invoke-FolioAdb shell am force-stop $id
    $null = Invoke-FolioAdb shell am start -W -n "$id/org.moi.scheme.MoiActivity"
    Start-Sleep -Milliseconds 1600
}

if ($Serial -notmatch '^emulator-\d+$' -or
    (Invoke-FolioAdb emu avd name | Select-Object -First 1).Trim() -notin 'moiarm','moi30','moi16k') {
    throw 'Use a dedicated moi emulator'
}
try {
    Copy-Item -LiteralPath "$root/examples/folio" -Destination $project -Recurse
    $config = Get-Content "$project/moi.json" -Raw | ConvertFrom-Json -AsHashtable
    $config.id = $id
    [IO.File]::WriteAllText("$project/moi.json", ($config | ConvertTo-Json -Depth 10))
    & "$root/moi.ps1" build $project -Target $Target
    if ($LASTEXITCODE) { throw 'Folio build failed' }
    if (((Invoke-FolioAdb install "$root/build/moi-$Target.apk") -join ' ') -notmatch 'Success') { throw 'Install failed' }
    $installed = $true
    $null = Invoke-FolioAdb shell am start -W -a android.intent.action.VIEW -d 'moi-folio://note/2' -p $id
    Start-Sleep -Seconds 2
    Select-FolioItem 'A morning in Yazd'
    Invoke-FolioAdb shell input keyevent MOVE_END
    Invoke-FolioAdb shell input text Again
    Start-Sleep -Milliseconds 900
    $null = Find-FolioNode 'A morning in YazdAgain'
    Restart-Folio
    $null = Find-FolioNode 'A morning in YazdAgain'
    Select-FolioItem 'Back'
    Select-FolioItem 'Keep editing'
    Select-FolioItem 'Travel'
    $null = Find-FolioNode 'Move to folder'
    Select-FolioItem 'Home'
    Select-FolioItem 'Save'
    $null = Find-FolioNode 'A morning in YazdAgain, Home'
    Restart-Folio
    $null = Find-FolioNode 'A morning in YazdAgain, Home'
    Select-FolioItem 'Search'
    Select-FolioItem 'Search your notes'
    Invoke-FolioAdb shell input text Yazd
    Start-Sleep -Milliseconds 900
    $null = Find-FolioNode 'A morning in YazdAgain, Home'
    if ((Get-FolioNodes).text -contains 'Notes on color, Studio') { throw 'Search did not filter notes' }
    Select-FolioItem 'Clear Search your notes'
    $null = Find-FolioNode 'Notes on color, Studio'
    "PASS Folio $Target deep link, draft recovery, dialog, sheet, SQLite save, process restart, search and clear"
} finally {
    if ($installed) {
        Invoke-FolioAdb shell rm -f $xml
        Invoke-FolioAdb uninstall $id
    }
    if (Test-Path -LiteralPath $project) {
        $actual = (Resolve-Path -LiteralPath $project).Path
        if ((Split-Path $actual) -eq $work -and (Split-Path $actual -Leaf) -eq "Folio-$token") {
            Remove-Item -LiteralPath $actual -Recurse -Force
        }
    }
}
