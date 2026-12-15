#Requires -Version 7.0
param([Parameter(Mandatory)][string]$Serial, [switch]$ExpectKeyboard, [switch]$Viewport, [switch]$Scroll, [switch]$Editor)
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot
$sdk = if ($env:MOI_SDK) { $env:MOI_SDK } else { "$HOME/.moi/sdk" }
$adb = "$sdk/android/platform-tools/adb.exe"
$work = Join-Path $root 'build/checks'
$token = [guid]::NewGuid().ToString('N')
$project = Join-Path $work "Form-$token"
$id = "org.moi.formtest.t$token"
$xml = "/data/local/tmp/moi-$token.xml"

function Invoke-MoiAdb {
    & $adb -s $Serial @args
    if ($LASTEXITCODE) { throw "ADB failed $args" }
}
function Get-MoiFormNodes {
    $null = Invoke-MoiAdb shell uiautomator dump $xml
    $raw = Invoke-MoiAdb shell cat $xml
    ([xml]($raw -join '')).SelectNodes("//*[@package='$id' and (@text!='' or @content-desc!='')]")
}
function Get-MoiCenter($node) {
    if ($node.bounds -notmatch '^\[(\d+),(\d+)\]\[(\d+),(\d+)\]$') { throw 'No bounds' }
    [int](([int]$Matches[1] + [int]$Matches[3]) / 2)
    [int](([int]$Matches[2] + [int]$Matches[4]) / 2)
}
if ($Serial -notmatch '^emulator-\d+$' -or
    (Invoke-MoiAdb emu avd name | Select-Object -First 1).Trim() -notin 'moiarm','moi30','moi16k') {
    throw 'Use a dedicated moi emulator'
}
$installed = $false
try {
    & "$root/moi.ps1" new $project -Name 'moi form test' -Id $id
    if ($LASTEXITCODE) { throw 'Project creation failed' }
    $sample = if ($Editor) { 'editor' } elseif ($Scroll) { 'list' } else { 'form' }
    Copy-Item -LiteralPath "$root/examples/$sample.moi" -Destination "$project/main.moi"
    if ($Viewport) {
        # Opt into the same window and IME behavior as an edge-to-edge editor.
        $source = [IO.File]::ReadAllText("$project/main.moi")
        $source = $source.Replace('(container/run ', '(container/system-bars! #t #t)' + [char]10 + '(container/run ')
        [IO.File]::WriteAllText("$project/main.moi", $source)
    }
    & "$root/moi.ps1" build "$project/main.moi" -Target x86_64
    if ($LASTEXITCODE) { throw 'Build failed' }
    if (((Invoke-MoiAdb install "$root/build/moi-x86_64.apk") -join ' ') -notmatch 'Success') { throw 'Install failed' }
    $installed = $true
    Invoke-MoiAdb shell am start -W -n "$id/org.moi.scheme.MoiActivity"
    Start-Sleep -Seconds 3
    $initial = @(Get-MoiFormNodes)
    if ($Editor) {
        $fields = @($initial | Where-Object class -eq 'android.widget.EditText')
        if ($fields.Count -ne 4 -or $fields[3].password -ne 'true') {
            throw "Incorrect field tree $($initial.'content-desc')"
        }
        foreach ($i in 0..3) {
            $point = @(Get-MoiCenter $fields[$i])
            Invoke-MoiAdb shell input tap @point
            Start-Sleep -Milliseconds 900
            $info = (Invoke-MoiAdb shell dumpsys input_method) -join [char]10
            if ($info -notmatch 'mCurrentEditorInfo:\s+inputType=0x([0-9a-f]+)') {
                throw 'Missing Android IME field information'
            }
            $type = [convert]::ToInt32($Matches[1],16)
            $mode = $type -band 0xfff
            if (($i -eq 0 -and ($type -band 0x20000) -eq 0) -or
                ($i -eq 1 -and $mode -ne 0x21) -or ($i -eq 2 -and ($type -band 15) -ne 2) -or
                ($i -eq 3 -and $mode -ne 0x81)) {
                throw "Incorrect keyboard for field $i, input type $type"
            }
            if ($i -eq 1 -or $i -eq 3) {
                Invoke-MoiAdb shell input text Example
                Start-Sleep -Milliseconds 450
                $changed = @(Get-MoiFormNodes | Where-Object focused -eq 'true')
                if ($changed.Count -ne 1) { throw "Field $i scrolled out of view" }
                if ($i -eq 1 -and $changed[0].'content-desc' -notmatch 'Include @') {
                    throw 'Email error missing from the field description'
                }
                if ($i -eq 3 -and ($changed[0].text -ne ('•' * 7) -or $changed[0].password -ne 'true')) {
                    throw 'Password field did not mask its value'
                }
            }
            Invoke-MoiAdb shell input keyevent BACK
            Start-Sleep -Milliseconds 800
            $fields = @(Get-MoiFormNodes | Where-Object class -eq 'android.widget.EditText')
        }
        'PASS Android editor modes, validation and password redaction'
        return
    }
    if ($Scroll) {
        if ($initial[1].scrollable -ne 'true' -or $initial[2].text -ne 'Row 0' -or
            $initial.Count -gt 40 -or $initial[-1].text -ne '10,000 rows') {
            throw "Incorrect list snapshot $($initial.text)"
        }
        $from = @(Get-MoiCenter $initial[-3])
        $to = @(Get-MoiCenter $initial[2])
        Invoke-MoiAdb shell input swipe @from @to 360
        Start-Sleep -Seconds 2
        $moved = @(Get-MoiFormNodes)
        if ($moved[0].text -ne 'Choose a row' -or $moved[2].text -notmatch '^Row [1-9]') {
            throw "Drag failed or activated a row $($moved.text)"
        }
        Invoke-MoiAdb shell input keyevent MOVE_END
        Start-Sleep -Milliseconds 500
        $last = @(Get-MoiFormNodes)
        if ($last[-2].text -ne 'Row 9999' -or $last.text -contains 'Row 0') {
            throw "Incorrect end of list $($last.text)"
        }
        $tap = @(Get-MoiCenter $last[-2])
        Invoke-MoiAdb shell input tap @tap
        if ((Get-MoiFormNodes)[0].text -ne 'Selected 9999') { throw 'Last item did not activate' }
        'PASS Android list swipe, End, accessibility range and activation'
        return
    }
    if ($initial.Count -ne 4 -or $initial[1].'content-desc' -ne 'Your name' -or
        $initial[2].class -ne 'android.widget.CheckBox' -or $initial[3].enabled -ne 'false') {
        throw 'Incorrect Android accessibility tree'
    }
    $field = @(Get-MoiCenter $initial[1])
    Invoke-MoiAdb shell input tap @field
    Start-Sleep -Seconds 1
    Invoke-MoiAdb shell input text Test
    Start-Sleep -Milliseconds 600
    $typing = @(Get-MoiFormNodes)
    if ($typing[0].text -ne 'Hello, Test.' -or $typing[1].focused -ne 'true') { throw 'Text entry failed' }
    if ($ExpectKeyboard -and (Get-MoiCenter $typing[3])[1] -ge (Get-MoiCenter $initial[3])[1]) {
        throw 'Keyboard did not shrink the available area'
    }
    if ($ExpectKeyboard -and $Viewport) {
        Invoke-MoiAdb shell input keyevent BACK
        Start-Sleep -Seconds 1
        $closed = @(Get-MoiFormNodes)
        if ($closed[3].bounds -ne $initial[3].bounds) {
            throw "Keyboard space was not restored. Initial $($initial[3].bounds), editing $($typing[3].bounds), after Back $($closed[3].bounds)"
        }
        Invoke-MoiAdb shell input tap @field
        Start-Sleep -Seconds 1
        $reopened = @(Get-MoiFormNodes)
        if ($reopened[3].bounds -ne $typing[3].bounds -or $reopened[1].text -ne 'Test') {
            throw 'Tapping a focused field did not reopen the keyboard with its contents intact'
        }
    }
    Invoke-MoiAdb shell input keyevent TAB
    Start-Sleep -Milliseconds 500
    Invoke-MoiAdb shell input keyevent SPACE
    Start-Sleep -Milliseconds 600
    $checked = @(Get-MoiFormNodes)
    if ($checked[0].text -ne 'Hello, Test!' -or $checked[2].checked -ne 'true') { throw 'Checkbox failed' }
    $button = @(Get-MoiCenter $checked[3])
    Invoke-MoiAdb shell input swipe @button 80 110 250
    if ((Get-MoiFormNodes)[0].text -ne 'Hello, Test!') { throw 'Drag activated Reset' }
    Invoke-MoiAdb shell input tap @button
    if ((Get-MoiFormNodes)[0].text -ne 'Hello, moi.') { throw 'Tap failed' }
    'PASS Android roles, keyboard, editing, focus, checkbox, drag and reset'
} finally {
    if ($installed) {
        Invoke-MoiAdb shell rm -f $xml
        Invoke-MoiAdb uninstall $id
    }
    if (Test-Path -LiteralPath $project) {
        $actual = (Resolve-Path -LiteralPath $project).Path
        if ((Split-Path $actual) -eq $work -and (Split-Path $actual -Leaf) -eq "Form-$token") {
            Remove-Item -LiteralPath $actual -Recurse -Force
        }
    }
}
