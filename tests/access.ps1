#Requires -Version 7.0
param([switch]$Palette, [switch]$Sona, [switch]$Studio, [switch]$Reading, [switch]$Scroll, [switch]$Daybreak, [switch]$Folio, [switch]$Background)
# Exercise MSAA from a separate process against the exact Windows form build.
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot
$player = if ($Sona) { 'Sona' }
$sample = if ($Palette) { 'palette' } elseif ($player) { $player.ToLowerInvariant() } elseif ($Studio) { 'studio.moi' } elseif ($Reading) { 'reading.moi' } elseif ($Folio) { 'folio' } elseif ($Daybreak) { 'daybreak' } elseif ($Scroll) { 'list.moi' } else { 'form.moi' }
$probe = $env:MOI_SERVICE_PROBE
try {
    if ($Background) { $env:MOI_SERVICE_PROBE = '1' }
    $project = "$root/examples/$sample"
    if ($player) {
        # Only the accessibility fixture starts with a populated library.
        . "$root/tests/fixtures.ps1"
        Invoke-MoiScratch {
            param($fixture)
            $null = [IO.Directory]::CreateDirectory("$fixture/tests")
            foreach ($name in 'moi.json', 'icon.ico', 'icon.png', 'assets', $sample) {
                Copy-Item -LiteralPath "$project/$name" -Destination $fixture -Recurse -Force
            }
            Copy-Item -LiteralPath "$project/tests/fixtures" -Destination "$fixture/tests" -Recurse
            Copy-Item -Path "$project/tests/media/*" -Destination "$fixture/assets" -Recurse -Force
            Set-Content -LiteralPath "$fixture/main.moi" -Value @(
                '(import (sona app) (tests fixtures catalog))'
                '(run-sona (demo-deck))'
            )
            & "$root/moi.ps1" build $fixture -Target windows
            if ($LASTEXITCODE) { throw 'Sona fixture build failed' }
        }
    } else {
        & "$root/moi.ps1" build $project -Target windows
        if ($LASTEXITCODE) { throw 'Form build failed' }
    }
} finally {
    $env:MOI_SERVICE_PROBE = $probe
}
Add-Type -AssemblyName Accessibility
Add-Type -CompilerOptions '/nowarn:1701' -ReferencedAssemblies ([Accessibility.IAccessible].Assembly.Location) -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
using Accessibility;

public static class MoiAccessTest {
    [DllImport("oleacc.dll")]
    static extern int AccessibleObjectFromWindow(IntPtr hwnd, uint id, ref Guid riid,
                                                [MarshalAs(UnmanagedType.Interface)] out IAccessible acc);
    [DllImport("user32.dll")]
    public static extern bool PostMessage(IntPtr hwnd, uint msg, IntPtr wp, IntPtr lp);

    static IAccessible Client(IntPtr hwnd) {
        IAccessible acc;
        Guid guid = typeof(IAccessible).GUID;
        Marshal.ThrowExceptionForHR(AccessibleObjectFromWindow(hwnd, 0xfffffffc, ref guid, out acc));
        return acc;
    }
    public static string Read(IntPtr hwnd, bool fromEnd) {
        IAccessible acc = Client(hwnd);
        try {
            string s = "";
            int count = acc.accChildCount;
            for (int j = 0; j < count; j++) {
                int i = fromEnd ? count - j : j + 1;
                string row = "|" + acc.get_accName(i) + "/" + acc.get_accRole(i) + "/" + acc.get_accState(i);
                s = fromEnd ? row + s : s + row;
            }
            return s;
        } finally { Marshal.ReleaseComObject(acc); }
    }
    public static void SetValue(IntPtr hwnd, int index, string value) {
        IAccessible acc = Client(hwnd);
        try { acc.set_accValue(index, value); }
        finally { Marshal.ReleaseComObject(acc); }
    }
    public static void Activate(IntPtr hwnd, int index) {
        IAccessible acc = Client(hwnd);
        try { acc.accDoDefaultAction(index); }
        finally { Marshal.ReleaseComObject(acc); }
    }
}
'@
$dir = Join-Path $root 'build/windows/native'
$previous = $env:DAYBREAK_DATA
$priorStore = $env:FOLIO_STORE
if ($player) {
    $storeName = $player.ToUpperInvariant() + '_STORE'
    $priorPlayerStore = [Environment]::GetEnvironmentVariable($storeName)
}
$launch = @{}
try {
    if ($Daybreak) {
        $env:DAYBREAK_DATA = Join-Path $root "build/checks/list-$([guid]::NewGuid().ToString('N'))"
        $null = [IO.Directory]::CreateDirectory($env:DAYBREAK_DATA)
        $day = ([DateTime]::Today - [datetime]'1970-01-01').Days
        $tasks = foreach ($i in 1..96) { "($i ""Task $i"" $day #f 0 #f #f #f)" }
        [IO.File]::WriteAllText("$env:DAYBREAK_DATA/tasks.scm", "(daybreak-v1 97 #f plan ($tasks))")
    }
    if ($Folio) {
        $env:FOLIO_STORE = "Folio-Test-$([guid]::NewGuid().ToString('N'))"
        $launch.ArgumentList = @('--open','moi-folio://note/2')
    }
    if ($player) {
        [Environment]::SetEnvironmentVariable($storeName, "$player-Test-$([guid]::NewGuid().ToString('N'))")
        $launch.RedirectStandardError = Join-Path $root "build/windows/$sample-startup.log"
    }
    $proc = Start-Process -FilePath "$dir/moi.exe" -WorkingDirectory $dir -WindowStyle Hidden -PassThru @launch
} finally {
    if ($player) { [Environment]::SetEnvironmentVariable($storeName, $priorPlayerStore) }
    $env:FOLIO_STORE = $priorStore
    $env:DAYBREAK_DATA = $previous
}
function Wait-MoiForm($pattern, [switch]$FromEnd) {
    $limit = (Get-Date).AddSeconds(8)
    do {
        Start-Sleep -Milliseconds 120
        $proc.Refresh()
        if ($proc.HasExited) { throw 'The test form exited' }
        $window = $proc.MainWindowHandle
        if ($window) {
            if ($player -and $proc.MainWindowTitle -eq $player -and
                !(Select-String -Quiet -Pattern 'moi: first frame' -Path $launch.RedirectStandardError)) {
                throw "$player was visible before its first frame"
            }
            try { $text = [MoiAccessTest]::Read($window, $FromEnd.IsPresent) }
            catch { $text = $_.Exception.GetBaseException().ToString() }
            if ($text -match $pattern) { return $text }
        }
    } while ((Get-Date) -lt $limit)
    throw "Form did not match $pattern. Last tree $text"
}
function Send-MoiTestKey($message, $key, $flags) {
    if ($Background) {
        if ($message -eq 0x101) { return }
        $message = 0x801F
        $flags = 0
    }
    if (![MoiAccessTest]::PostMessage($proc.MainWindowHandle, $message, $key, $flags)) {
        throw 'Could not deliver a test key'
    }
}
function Invoke-MoiControl([string]$name) {
    $pattern = '\|' + [regex]::Escape($name)
    $snapshot = Wait-MoiForm $pattern
    $index = [regex]::Matches($snapshot.Substring(0, $snapshot.IndexOf("|$name")), '\|').Count + 1
    [MoiAccessTest]::Activate($proc.MainWindowHandle, $index)
}
try {
    if ($Palette) {
        $null = Wait-MoiForm '#58E8C4/.*Hue 165°/'
        Invoke-MoiControl '+15°/'
        $null = Wait-MoiForm '#58E8E8/.*Hue 180°/'
        Invoke-MoiControl '#116B6B/'
        $null = Wait-MoiForm 'P A L E T T E/[^|]*\|#116B6B/'
        'PASS native HSV conversion, palette rotation and accessible swatch selection'
        return
    }
    if ($player) {
        function Open-PlayerLibrary {
            Invoke-MoiControl 'Library/'
            $null = Wait-MoiForm 'Pin panel/.*Search library/.*Titles/.*Artists/.*Albums/.*Videos/'
        }
        $tree = Wait-MoiForm 'Seek in seconds/.*Play/.*Mute/'
        if ($tree -match 'Pin panel/') { throw 'Player started with the drawer open' }
        Invoke-MoiControl 'Switch to light mode/'
        $null = Wait-MoiForm 'Switch to dark mode/'
        Invoke-MoiControl 'Mute/'
        $null = Wait-MoiForm 'Unmute/'
        Invoke-MoiControl 'Like/'
        $null = Wait-MoiForm 'Unlike/'
        Open-PlayerLibrary
        Invoke-MoiControl 'Liked/'
        $liked = Wait-MoiForm 'Afterglow, Arden Vale, music/.*Queued, Afterglow/'
        if ($liked -match 'Night Drive,') { throw 'Liked list contains an unliked track' }
        Invoke-MoiControl 'Liked/'
        Invoke-MoiControl 'Albums/'
        Invoke-MoiControl 'Salt Air, 2 tracks/'
        $null = Wait-MoiForm 'Back to groups/.*Low Tide, Arden Vale, music/'
        Invoke-MoiControl 'Queue/'
        Invoke-MoiControl 'Options, Low Tide/'
        Invoke-MoiControl 'Remove from queue/'
        $queue = Wait-MoiForm 'Options, Afterglow/.*Options, Night Drive/'
        if ($queue -match 'Options, Low Tide/') { throw 'Track remained in queue' }
        Invoke-MoiControl 'Library/'
        Invoke-MoiControl 'Add to queue, Low Tide/'
        $null = Wait-MoiForm 'Queued, Low Tide/'
        Invoke-MoiControl 'Queued, Low Tide/'
        Invoke-MoiControl 'Play next/'
        Invoke-MoiControl 'Queue/'
        $null = Wait-MoiForm 'Options, Afterglow/.*Options, Low Tide/.*Options, Night Drive/'
        Invoke-MoiControl 'Pin panel/'
        $null = Wait-MoiForm 'Seek in seconds/.*Unpin panel/'
        Invoke-MoiControl 'Unpin panel/'
        Invoke-MoiControl 'Library/'
        Invoke-MoiControl 'Videos/'
        Invoke-MoiControl 'Orbit, Neon Atlas, video/'
        $null = Wait-MoiForm 'Pause/.*Unmute/.*Fullscreen/'
        Invoke-MoiControl 'Pause/'
        $null = Wait-MoiForm 'Play/.*Fullscreen/'
        Invoke-MoiControl 'Next/'
        $null = Wait-MoiForm 'Pause/.*Fullscreen/'
        Open-PlayerLibrary
        Invoke-MoiControl 'Titles/'
        Invoke-MoiControl 'Night Drive, Neon Atlas, music/'
        $music = Wait-MoiForm 'Night Drive, Neon Atlas/41/.*Pause/.*Unmute/'
        if ($music -match 'Fullscreen/') { throw 'Fullscreen remained after switching to audio' }
        Invoke-MoiControl 'Switch to dark mode/'
        $null = Wait-MoiForm 'Switch to light mode/'
        "PASS $player themes, playback, album browsing, queue edits, pinning and video to music transition"
        return
    }
    if ($Studio) {
        $null = Wait-MoiForm 'Next month/43/.*Rehearsal, .* 1, .*Rooms/43/'
        Invoke-MoiControl 'Next month/'
        $null = Wait-MoiForm 'Rehearsal, .* 2, '
        Invoke-MoiControl 'Rooms/'
        $null = Wait-MoiForm 'Loft/43/.*Garden/43/'
        Invoke-MoiControl 'Garden/'
        $notice = Wait-MoiForm 'Next month/43/.*Undo/43/'
        $undo = [regex]::Matches($notice.Substring(0, $notice.IndexOf('|Undo/')), '\|').Count + 1
        [MoiAccessTest]::Activate($proc.MainWindowHandle, $undo)
        # Read the transient toast first, before querying every day in the calendar.
        $null = Wait-MoiForm 'Restored/41/' -FromEnd
        Invoke-MoiControl 'Rooms/'
        Invoke-MoiControl 'Garden/'
        $null = Wait-MoiForm 'Next month/43/'
        Invoke-MoiControl 'Menu/'
        $drawer = Wait-MoiForm 'Review plan/43/.*Reset plan/43/.*Close menu/43/'
        if ($drawer -match 'Rooms/43/') { throw 'Drawer leaked the page navigation' }
        Start-Sleep -Milliseconds 350
        Invoke-MoiControl 'Review plan/'
        $sheet = Wait-MoiForm 'Garden/41/.*09:30/41/.*Done/43/'
        if ($sheet -match 'Rooms/43/') { throw 'Bottom sheet leaked the page navigation' }
        Start-Sleep -Milliseconds 350
        Invoke-MoiControl 'Done/'
        Invoke-MoiControl 'Menu/'
        Start-Sleep -Milliseconds 350
        Invoke-MoiControl 'Reset plan/'
        $null = Wait-MoiForm 'Keep plan/43/.*Reset/43/'
        Start-Sleep -Milliseconds 350
        Invoke-MoiControl 'Keep plan/'
        $null = Wait-MoiForm 'Menu/43/.*Schedule/43/'
        'PASS Studio calendar, navigation, grid selection, drawer, review sheet and reset dialog'
        return
    }
    if ($Reading) {
        $tree = Wait-MoiForm 'Dark theme/44/.*Pages/45/.*Minutes/45/.*8 of 30 pages/41/.*Read today/51/.*Daily goal/48/0.*Add a page/43/'
        $index = [regex]::Matches($tree.Substring(0, $tree.IndexOf('|Read today/')), '\|').Count + 1
        [MoiAccessTest]::SetValue($proc.MainWindowHandle, $index, '17')
        $null = Wait-MoiForm '17 of 30 pages/41/'
        Invoke-MoiControl 'Dark theme/'
        # FOCUSABLE (0x100000), CHECKED (0x10) and FOCUSED (4).
        $null = Wait-MoiForm 'Dark theme/44/1048596\b'
        Invoke-MoiControl 'Minutes/'
        $null = Wait-MoiForm 'Minutes/45/1048596\b.*15 of 60 minutes/41/'
        Invoke-MoiControl 'Add a minute/'
        $null = Wait-MoiForm '16 of 60 minutes/41/'
        Invoke-MoiControl 'Pages/'
        $null = Wait-MoiForm '17 of 30 pages/41/'
        'PASS Reading accessible roles, slider value, theme switch, unit selection and independent progress'
        return
    }
    if ($Folio) {
        $null = Wait-MoiForm 'Travel/43/.*Save/43/.*Title/42/'
        Start-Sleep -Milliseconds 400
        Invoke-MoiControl 'Travel/'
        $null = Wait-MoiForm 'Move to folder/41/'
        Invoke-MoiControl 'Home/'
        $null = Wait-MoiForm 'Home/43/.*Save/43/'
        Invoke-MoiControl 'Save/'
        $null = Wait-MoiForm 'A morning in Yazd, Home/43/'
        'PASS Folio loads a launch link, changes folders and saves on a worker'
        return
    }
    if ($Daybreak) {
        $null = Wait-MoiForm 'Edit Task 1,'
        Start-Sleep -Milliseconds 850
        Invoke-MoiControl 'Scroll down/'
        $null = Wait-MoiForm 'Scroll/16/\d+\|Task 2/'
        Invoke-MoiControl 'Scroll down/'
        $null = Wait-MoiForm 'Scroll/16/\d+\|Task 3/'
        Invoke-MoiControl 'Edit Task 3,'
        $panel = Wait-MoiForm 'Save changes/'
        if ($panel -notmatch 'Task name/42/1048580') { throw "Editor lost autofocus during entry $panel" }
        if ($panel -match 'Scroll/16/') { throw 'Task list remained accessible behind editor' }
        Invoke-MoiControl 'Close/'
        $null = Wait-MoiForm 'Scroll/16/\d+\|Task 3/'
        Invoke-MoiControl 'Open, 96/'
        $null = Wait-MoiForm 'Scroll/16/\d+\|Task 1/'
        'PASS Daybreak list paging, modal isolation, position restoration and filter reset'
        return
    }
    if ($Scroll) {
        $initial = Wait-MoiForm 'Choose a row/41/0\|Scroll/16/.*\|Row 0/43/'
        if ($initial -match 'Row 1000/') { throw 'Offscreen row exposed' }
        [MoiAccessTest]::Activate($proc.MainWindowHandle, 2)
        $null = Wait-MoiForm 'Choose a row/41/0\|Scroll/16/\d+\|Row [1-9]\d*/43/'
        $null = [MoiAccessTest]::PostMessage($proc.MainWindowHandle, 0x0007, 0, 0)
        Send-MoiTestKey 0x100 35 0x014F0001
        $last = Wait-MoiForm 'Row 9999/43/'
        if ($last -match 'Row 0/') { throw 'Stale accessibility bounds' }
        [MoiAccessTest]::Activate($proc.MainWindowHandle, ([regex]::Matches($last, '\|').Count - 1))
        $null = Wait-MoiForm 'Selected 9999/41/0'
        'PASS Windows list paging, End, accessibility range and activation'
        return
    }
    Wait-MoiForm 'Hello, moi\./41/0\|Your name/42/.*\|Add excitement/44/.*\|Reset/43/1$'
    [MoiAccessTest]::Activate($proc.MainWindowHandle, 3)
    Wait-MoiForm 'Hello, moi!.*\|Reset/43/1048576$'
    [MoiAccessTest]::Activate($proc.MainWindowHandle, 4)
    Wait-MoiForm 'Hello, moi\..*\|Reset/43/1$'
    # A hidden test window may never receive WM_SETFOCUS from the desktop.
    # Deliver it before the synthetic keyboard messages without stealing focus.
    if (![MoiAccessTest]::PostMessage($proc.MainWindowHandle, 0x0007, 0, 0)) {
        throw 'Could not deliver keyboard focus to the test window'
    }
    [MoiAccessTest]::Activate($proc.MainWindowHandle, 2)
    Wait-MoiForm 'Your name/42/1048580'
    Send-MoiTestKey 0x102 65 1
    Wait-MoiForm 'Hello, A\.'
    Send-MoiTestKey 0x100 9 0x000F0001
    Send-MoiTestKey 0x101 9 0xC00F0001
    Wait-MoiForm 'Add excitement/44/1048580'
    'PASS MSAA names, roles, state, activation, text input and Tab focus'
} finally {
    $proc.Refresh()
    if (!$proc.HasExited) {
        if ($proc.MainWindowHandle) { $null = [MoiAccessTest]::PostMessage($proc.MainWindowHandle, 16, 0, 0) }
        if (!$proc.WaitForExit(3000)) { $proc.Kill() }
    }
}
