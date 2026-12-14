#Requires -Version 7.4
param([switch]$Studio, [Parameter(Mandatory)][string]$Serial, [ValidateSet('x86_64','arm64-v8a')][string]$Target='x86_64')
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot
$work = Join-Path $root 'build/checks'
$sdk = if ($env:MOI_SDK) { $env:MOI_SDK } else { "$HOME/.moi/sdk" }
$adb = "$sdk/android/platform-tools/adb.exe"
$token = [guid]::NewGuid().ToString('N')
$example = if ($Studio) { 'studio' } else { 'reading' }
$id = "org.moi.controltest.t$token"
$project = Join-Path $work "Controls-$token"
$xml = "/data/local/tmp/moi-$token.xml"
$installed = $false
function Invoke-ControlAdb {
    & $adb -s $Serial @args
    if ($LASTEXITCODE) { throw "ADB failed $args" }
}
function Get-ControlNodes {
    $null = Invoke-ControlAdb shell uiautomator dump $xml
    $raw = Invoke-ControlAdb shell cat $xml
    ([xml]($raw -join '')).SelectNodes("//*[@package='$id' and (@text!='' or @content-desc!='')]")
}
function Find-ControlNode($label) {
    $limit = (Get-Date).AddSeconds(18)
    do {
        $items = @(Get-ControlNodes)
        $item = $items | Where-Object { $_.text -eq $label -or $_.'content-desc' -eq $label } | Select-Object -First 1
        if ($item) { return $item }
        Start-Sleep -Milliseconds 400
    } while ((Get-Date) -lt $limit)
    throw "Missing $label in $($items.text)"
}
function Select-ControlItem($label) {
    $item = Find-ControlNode $label
    if ($item.bounds -notmatch '^\[(\d+),(\d+)\]\[(\d+),(\d+)\]$') { throw 'No bounds' }
    $x = [int](([int]$Matches[1] + [int]$Matches[3]) / 2)
    $y = [int](([int]$Matches[2] + [int]$Matches[4]) / 2)
    Invoke-ControlAdb shell input tap $x $y
    Start-Sleep -Milliseconds 650
}
if ($Serial -notmatch '^emulator-\d+$' -or
    (Invoke-ControlAdb emu avd name | Select-Object -First 1).Trim() -notin 'moiarm','moi30','moi16k') {
    throw 'Use a dedicated moi emulator'
}
try {
    $null = [IO.Directory]::CreateDirectory($project)
    Copy-Item -LiteralPath "$root/examples/$example.moi" -Destination "$project/main.moi"
    [IO.File]::WriteAllText("$project/moi.json", (@{name=$example;id=$id} | ConvertTo-Json))
    & "$root/moi.ps1" build $project -Target $Target
    if ($LASTEXITCODE) { throw "$example build failed" }
    if (((Invoke-ControlAdb install "$root/build/moi-$Target.apk") -join ' ') -notmatch 'Success') { throw 'Install failed' }
    $installed = $true
    $null = Invoke-ControlAdb shell am start -W -n "$id/org.moi.scheme.MoiActivity"
    Start-Sleep -Seconds 2
    if ($Studio) {
        $null = Find-ControlNode 'Schedule'
        $month = (Get-ControlNodes).text | Where-Object { $_ -match '^[A-Za-z]+ [0-9]{4}$' }
        Select-ControlItem 'Next month'
        if (!$month -or (Get-ControlNodes).text -contains $month) { throw 'Calendar did not advance' }
        Select-ControlItem 'Menu'
        $null = Find-ControlNode 'Reset plan'
        if ((Get-ControlNodes).text -contains 'Rooms') { throw 'Drawer did not isolate content' }
        Invoke-ControlAdb shell input keyevent BACK
        $null = Find-ControlNode 'Rooms'
        Invoke-ControlAdb shell input keyevent MOVE_END
        if ((Find-ControlNode 'Room, Loft').class -ne 'android.widget.Spinner') { throw 'No combo box' }
        Select-ControlItem 'Room, Loft'
        Invoke-ControlAdb shell input keyevent MOVE_END
        Select-ControlItem 'Hall'
        $null = Find-ControlNode 'Room, Hall'
        Select-ControlItem 'Menu'
        Select-ControlItem 'Review plan'
        $null = Find-ControlNode 'Hall'
        $null = Find-ControlNode '09:30'
        # The dimmed page should cover the side gesture inset too.
        $shot = Join-Path $work "studio-$Target.png"
        & $adb -s $Serial exec-out screencap -p > $shot
        if ($LASTEXITCODE) { throw 'Screen capture failed' }
        Add-Type -AssemblyName System.Drawing
        $bitmap = [Drawing.Bitmap]::new($shot)
        try {
            $edge = $bitmap.GetPixel(2, [int]($bitmap.Height / 3))
            if ($edge.GetBrightness() -gt 0.8) { throw 'Sheet backdrop leaves a bright side gap' }
        } finally { $bitmap.Dispose() }
        Select-ControlItem 'Done'
        $null = Find-ControlNode 'Rooms'
        "PASS Studio $Target calendar, drawer isolation, Back, dropdown selection and sheet"
        return
    }
    $null = Find-ControlNode '8 of 30 pages'
    foreach ($pair in @(@('Dark theme','Switch'), @('Pages','RadioButton'),
                         @('Read today','SeekBar'), @('Daily goal','ProgressBar'))) {
        $item = Find-ControlNode $pair[0]
        if ($item.class -ne "android.widget.$($pair[1])") { throw "Wrong class for $($pair[0])" }
    }
    Select-ControlItem 'Dark theme'
    if ((Find-ControlNode 'Dark theme').checked -ne 'true') { throw 'Switch did not toggle' }
    Select-ControlItem 'Minutes'
    if ((Find-ControlNode 'Minutes').checked -ne 'true') { throw 'Radio did not change' }
    $null = Find-ControlNode '15 of 60 minutes'
    Select-ControlItem 'Read today'
    $null = Find-ControlNode '30 of 60 minutes'
    Invoke-ControlAdb shell input keyevent DPAD_RIGHT
    $null = Find-ControlNode '31 of 60 minutes'
    Select-ControlItem 'Pages'
    $null = Find-ControlNode '8 of 30 pages'
    "PASS Reading $Target roles, checked states, slider tap, keyboard and progress"
} finally {
    if ($installed) {
        Invoke-ControlAdb shell rm -f $xml
        Invoke-ControlAdb uninstall $id
    }
    if (Test-Path -LiteralPath $project) {
        $actual = (Resolve-Path -LiteralPath $project).Path
        if ((Split-Path $actual) -eq $work -and (Split-Path $actual -Leaf) -eq "Controls-$token") {
            Remove-Item -LiteralPath $actual -Recurse -Force
        }
    }
}
