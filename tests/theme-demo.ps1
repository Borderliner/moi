#Requires -Version 7.4
# Start on the demo's Hello tab in Night mode. Leave it on the same tab and theme.
param([Parameter(Mandatory)][string]$Serial)
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot
$work = Join-Path $root 'build/checks/theme-demo'
$sdk = if ($env:MOI_SDK) { $env:MOI_SDK } else { "$HOME/.moi/sdk" }
$adb = "$sdk/android/platform-tools/adb.exe"
$xml = "/data/local/tmp/moi-$([guid]::NewGuid().ToString('N')).xml"
function Invoke-MoiThemeAdb {
    & $adb -s $Serial @args
    if ($LASTEXITCODE) { throw "ADB failed $args" }
}
function Get-MoiThemeState($theme) {
    $null = Invoke-MoiThemeAdb shell uiautomator dump $xml
    $raw = Invoke-MoiThemeAdb shell cat $xml
    $controls = ([xml]($raw -join '')).SelectNodes("//*[@package='org.moi.scheme' and @clickable='true']")
    $button = $controls | Where-Object { $_.text -like "$theme theme.*" }
    $greeting = $controls | Where-Object { $_.text -like 'Say hello to Chez Scheme. Taps *' }
    if (!$greeting -or $button.bounds -notmatch '^\[(\d+),(\d+)\]\[(\d+),(\d+)\]$') {
        throw "Expected the Hello view with the $theme theme button"
    }
    @{
        x = [int](([int]$Matches[1] + [int]$Matches[3]) / 2)
        y = [int](([int]$Matches[2] + [int]$Matches[4]) / 2)
        greeting = $greeting.text
        focused = $button.focused
    }
}
if ($Serial -notmatch '^emulator-\d+$' -or
    (Invoke-MoiThemeAdb emu avd name | Select-Object -First 1).Trim() -notin 'moiarm','moi30','moi16k') {
    throw 'Use a dedicated moi emulator'
}
Add-Type -AssemblyName System.Drawing
$null = [IO.Directory]::CreateDirectory($work)
try {
    $state = Get-MoiThemeState Night
    $greeting = $state.greeting
    $background = @{Day=0xf2f7f5; Contrast=0; Night=0x111b25}
    foreach ($theme in 'Day','Contrast','Night') {
        Invoke-MoiThemeAdb shell input tap $state.x $state.y
        $state = Get-MoiThemeState $theme
        if ($state.greeting -ne $greeting -or $state.focused -ne 'true') {
            throw "Lost focus or tap count in $theme"
        }
        $file = "$work/$($theme.ToLowerInvariant()).png"
        & $adb -s $Serial exec-out screencap -p > $file
        if ($LASTEXITCODE) { throw 'Android capture failed' }
        $frame = [Drawing.Bitmap]::new($file)
        try {
            $actual = $frame.GetPixel(10,[int]($frame.Height / 2)).ToArgb() -band 0xffffff
            if ($actual -ne $background[$theme]) { throw "Unexpected $theme background $actual" }
        } finally { $frame.Dispose() }
    }
    'PASS Android theme cycle, accessible focus, tap count and all three background colors'
} finally {
    Invoke-MoiThemeAdb shell rm -f $xml
}
