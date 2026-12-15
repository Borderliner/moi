#Requires -Version 7.0
param([Parameter(Mandatory)][string]$Serial, [ValidateSet('x86_64','arm64-v8a')][string]$Target='x86_64')
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot
$work = Join-Path $root 'build/checks'
$sdk = if ($env:MOI_SDK) { $env:MOI_SDK } else { "$HOME/.moi/sdk" }
$adb = "$sdk/android/platform-tools/adb.exe"
$token = [guid]::NewGuid().ToString('N')
$id = "org.moi.palettetest.t$token"
$project = Join-Path $work "Palette-$token"
$xml = "/data/local/tmp/moi-$token.xml"
$installed = $false
function Invoke-PaletteAdb {
    & $adb -s $Serial @args
    if ($LASTEXITCODE) { throw "ADB failed $args" }
}
function Get-PaletteNodes {
    $null = Invoke-PaletteAdb shell uiautomator dump $xml
    $raw = Invoke-PaletteAdb shell cat $xml
    ([xml]($raw -join '')).SelectNodes("//*[@package='$id' and (@text!='' or @content-desc!='')]")
}
function Find-PaletteNode($label) {
    $limit = (Get-Date).AddSeconds(18)
    do {
        $items = @(Get-PaletteNodes)
        $item = $items | Where-Object { $_.text -eq $label -or $_.'content-desc' -eq $label } | Select-Object -First 1
        if ($item) { return $item }
        Start-Sleep -Milliseconds 400
    } while ((Get-Date) -lt $limit)
    throw "Missing $label in $($items.text)"
}
function Select-PaletteItem($label) {
    $item = Find-PaletteNode $label
    if ($item.bounds -notmatch '^\[(\d+),(\d+)\]\[(\d+),(\d+)\]$') { throw 'No bounds' }
    $x = [int](([int]$Matches[1] + [int]$Matches[3]) / 2)
    $y = [int](([int]$Matches[2] + [int]$Matches[4]) / 2)
    Invoke-PaletteAdb shell input tap $x $y
    Start-Sleep -Milliseconds 650
}
function Restart-Palette {
    Invoke-PaletteAdb shell am force-stop $id
    $null = Invoke-PaletteAdb shell am start -W -n "$id/org.moi.scheme.MoiActivity"
    Start-Sleep -Milliseconds 1600
}

if ($Serial -notmatch '^emulator-\d+$' -or
    (Invoke-PaletteAdb emu avd name | Select-Object -First 1).Trim() -notin 'moiarm','moi30','moi16k') {
    throw 'Use a dedicated moi emulator'
}
try {
    Copy-Item -LiteralPath "$root/examples/palette" -Destination $project -Recurse
    $config = Get-Content "$project/moi.json" -Raw | ConvertFrom-Json -AsHashtable
    $config.id = $id
    $config.Remove('dependencies')
    [IO.File]::WriteAllText("$project/moi.json", ($config | ConvertTo-Json))
    & "$root/moi.ps1" add swatches@2.0.0 --project $project --target $Target
    if ($LASTEXITCODE) { throw 'Swatches installation failed' }
    $pins = (Get-Content "$project/moi.json" -Raw | ConvertFrom-Json).dependencies
    if ($pins.spectrum.version -ne '1.0.1' -or !$pins.spectrum.indirect) { throw 'Missing transitive Spectrum pin' }
    $env:MOI_REGISTRY = "$project/absent.json"
    & "$root/moi.ps1" build $project -Target $Target
    if ($LASTEXITCODE) { throw 'Palette build failed' }
    if (((Invoke-PaletteAdb install "$root/build/moi-$Target.apk") -join ' ') -notmatch 'Success') { throw 'Install failed' }
    $installed = $true
    Restart-Palette
    $null = Find-PaletteNode '#58E8C4'
    Select-PaletteItem '+15°'
    $null = Find-PaletteNode 'Hue 180°'
    Select-PaletteItem '#116B6B'
    Select-PaletteItem 'Copy hex'
    $null = Find-PaletteNode 'Copied'
    $selected = @(Get-PaletteNodes | Where-Object { $_.text -eq '#116B6B' })
    if ($selected.Count -ne 2 -or 'true' -notin $selected.selected) { throw 'Swatch selection failed' }
    "PASS published Spectrum and Swatches in Palette on $Target"
} finally {
    if ($installed) {
        Invoke-PaletteAdb shell rm -f $xml
        Invoke-PaletteAdb uninstall $id
    }
    if (Test-Path -LiteralPath $project) {
        $actual = (Resolve-Path -LiteralPath $project).Path
        if ((Split-Path $actual) -eq $work -and (Split-Path $actual -Leaf) -eq "Palette-$token") {
            Remove-Item -LiteralPath $actual -Recurse -Force
        }
    }
}
