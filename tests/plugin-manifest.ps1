#Requires -Version 7.4
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot
. "$root/tools/project.ps1"
. "$root/tools/libraries.ps1"
$work = "$root/build/checks/manifest-$([guid]::NewGuid().ToString('N'))"
$null = [IO.Directory]::CreateDirectory($work)
function Reject-Manifest([scriptblock]$test, $pattern) {
    try { & $test } catch { if ($_ -match $pattern) { return }; throw }
    throw "Accepted malformed input, expected $pattern"
}
$native = @{abi=1;sdk=@{min='0.22.0';before='1.0.0'};targets=@{'windows-x64'=@{}};role='playback'}
foreach ($name in 'first','second') {
    @{name=$name;version='0.1.0';native=$native} | ConvertTo-Json -Depth 8 |
        Set-Content -LiteralPath "$work/$name.moi-package.json"
}
Test-MoiPluginSet $work @('first') 'windows-x64'
Reject-Manifest {Test-MoiPluginSet $work @('first','second') 'windows-x64'} 'Conflicting playback'
Reject-Manifest {Test-MoiPluginSet $work @('first') 'android-x86_64'} 'no support'
foreach ($file in 'native/start.ps1','native/../bad.c','native/CMakeLists.txt','native/android/a.c.c','native/android/../../a.h') {
    Reject-Manifest {Test-MoiNativePath $file} 'Unsupported native'
}
function Read-Fixture {
    Read-MoiLibraryManifest (@{name='native';version='1.0.0';native=$native} | ConvertTo-Json -Depth 9)
}
$native.permissions = @('android.permission.INTERNET" />')
Reject-Manifest {Read-Fixture} 'permission'
$native.permissions = @('android.permission.VIBRATE')
$native.targets['windows-x64'].script = 'install'
Reject-Manifest {Read-Fixture} 'native target'
$native.targets['windows-x64'].Remove('script')
$native.sdk.min = '10.0.0'
Reject-Manifest {Read-Fixture} 'requires moi'
$native.abi = 2
Reject-Manifest {Read-Fixture} 'unsupported native ABI'
'PASS plugin manifest bounds, ABI, permissions, source paths, target selection and role conflicts'
