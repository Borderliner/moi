#Requires -Version 7.0
param([switch]$Scroll)
# Exercise MSAA from a separate process against the exact Windows form build.
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot
$sample = if ($Scroll) { 'list' } else { 'form' }
& "$root/moi.ps1" build "$root/examples/$sample.ss" -Target windows
if ($LASTEXITCODE) { throw 'Form build failed' }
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
    public static string Read(IntPtr hwnd) {
        IAccessible acc = Client(hwnd);
        try {
            string s = "";
            for (int i = 1; i <= acc.accChildCount; i++) {
                s += "|" + acc.get_accName(i) + "/" + acc.get_accRole(i) + "/" + acc.get_accState(i);
            }
            return s;
        } finally { Marshal.ReleaseComObject(acc); }
    }
    public static void Activate(IntPtr hwnd, int index) {
        IAccessible acc = Client(hwnd);
        try { acc.accDoDefaultAction(index); }
        finally { Marshal.ReleaseComObject(acc); }
    }
}
'@
$dir = Join-Path $root 'build/windows/native'
$proc = Start-Process -FilePath "$dir/moi.exe" -WorkingDirectory $dir -WindowStyle Hidden -PassThru
function Wait-MoiForm($pattern) {
    $limit = (Get-Date).AddSeconds(8)
    do {
        Start-Sleep -Milliseconds 120
        $proc.Refresh()
        if ($proc.HasExited) { throw 'The test form exited' }
        $window = $proc.MainWindowHandle
        if ($window) {
            try { $text = [MoiAccessTest]::Read($window) }
            catch { $text = $_.Exception.GetBaseException().ToString() }
            if ($text -match $pattern) { return $text }
        }
    } while ((Get-Date) -lt $limit)
    throw "Form did not match $pattern. Last tree $text"
}
try {
    if ($Scroll) {
        $initial = Wait-MoiForm 'Choose a row/41/0\|Scroll/16/.*\|Row 0/43/'
        if ($initial -match 'Row 1000/') { throw 'Offscreen row exposed' }
        [MoiAccessTest]::Activate($proc.MainWindowHandle, 2)
        $null = Wait-MoiForm 'Choose a row/41/0\|Scroll/16/\d+\|Row [1-9]\d*/43/'
        $null = [MoiAccessTest]::PostMessage($proc.MainWindowHandle, 0x0007, 0, 0)
        $null = [MoiAccessTest]::PostMessage($proc.MainWindowHandle, 0x100, 35, 0x014F0001)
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
    $null = [MoiAccessTest]::PostMessage($proc.MainWindowHandle, 0x102, 65, 1)
    Wait-MoiForm 'Hello, A\.'
    $null = [MoiAccessTest]::PostMessage($proc.MainWindowHandle, 0x100, 9, 0x000F0001)
    $null = [MoiAccessTest]::PostMessage($proc.MainWindowHandle, 0x101, 9, 0xC00F0001)
    Wait-MoiForm 'Add excitement/44/1048580'
    'PASS MSAA names, roles, state, activation, text input and Tab focus'
} finally {
    $proc.Refresh()
    if (!$proc.HasExited) {
        if ($proc.MainWindowHandle) { $null = [MoiAccessTest]::PostMessage($proc.MainWindowHandle, 16, 0, 0) }
        if (!$proc.WaitForExit(3000)) { $proc.Kill() }
    }
}
