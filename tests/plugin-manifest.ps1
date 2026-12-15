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
$native.sdk.before = '11.0.0'
Reject-Manifest {Read-Fixture} 'requires moi'
$native.abi = 2
Reject-Manifest {Read-Fixture} 'unsupported native ABI'
'PASS plugin manifest bounds, ABI, permissions, source paths, target selection and role conflicts'

$native.abi = 1
$native.sdk.min = '0.22.0'
$native.sdk.before = '1.0.0'
$sdk = $work
$null = [IO.Directory]::CreateDirectory("$sdk/moi-cache")
$path = "$sdk/moi-cache/mock.zip"
$zip = [IO.Compression.ZipFile]::Open($path,'Create')
try {
    foreach ($member in 'headers/test.h','../escape.txt') {
        $out = $zip.CreateEntry($member).Open()
        try { $out.WriteByte(64) } finally { $out.Dispose() }
    }
} finally { $zip.Dispose() }
$archive = @{url='https://invalid.example/mock.zip';sha256=(Get-FileHash $path).Hash;files=@{'headers/test.h'='include/test.h'}}
$native.shared = @($archive)
$spec = Read-Fixture
Install-MoiArtifacts $spec.native 'windows-x64' "$work/first" "$work/runtime"
[IO.File]::Delete($path)
Install-MoiArtifacts $spec.native 'windows-x64' "$work/second" "$work/runtime"
if ([IO.File]::ReadAllText("$work/second/include/test.h") -ne '@' -or
    (Test-Path "$work/escape.txt") -or (Test-Path "$work/runtime")) { throw 'Incorrect archive selection' }
[IO.File]::WriteAllText("$sdk/moi-cache/artifacts/$($archive.sha256.ToLowerInvariant())",'corrupt')
Reject-Manifest {Get-MoiArtifact $archive} 'hash mismatch'
$archive.files = @{'../escape.txt'='include/test.h'}
Reject-Manifest {Read-Fixture} 'Invalid native member'
$archive.files = @{a='include/../test.h'}
Reject-Manifest {Read-Fixture} 'Invalid native member'
$native.Remove('shared')
$archive.files = @{a='runtime/libtest.so'}
$native.targets = @{'android-x86_64'=@{archives=@($archive);links=@('libtest.so','libtest.so')}}
Reject-Manifest {Read-Fixture} 'duplicate link'
$native.targets['android-x86_64'].links = @('libwrong.so')
Reject-Manifest {Read-Fixture} 'Unknown linked'
$native.targets = @{'windows-x64'=@{archives=@($archive);exports=@{'test.dll'=@('bad;command')}}}
$archive.files = @{a='runtime/test.dll'}
Reject-Manifest {Read-Fixture} 'Invalid export'
$native.targets['windows-x64'].exports['test.dll'] = @('ok')
foreach ($name in 'first','second') {
    @{name=$name;version='0.1.0';native=$native} | ConvertTo-Json -Depth 10 |
        Set-Content -LiteralPath "$work/$name.moi-package.json"
}
Reject-Manifest {Test-MoiPluginSet $work @('first','second') 'windows-x64'} 'Conflicting windows-x64/runtime/test.dll'
'PASS selective extraction, offline cache, corrupt archives and native conflicts'

$java = 'android/java/demo/plugin/Bridge.java'
$resource = 'android/res/raw/native_message.txt'
$windows = @{sources=@('windows/platform.cpp','windows/common.hpp');systemLibraries=@('winmm')}
$android = @{sources=@($java,$resource);systemLibraries=@('log','mediandk')}
$native.targets = @{'windows-x64'=$windows;'android-arm64-v8a'=$android}
$spec = Read-Fixture
foreach ($lib in 'log','../shell32','shell32;d3d11','-luser32','USER32') {
    $windows.systemLibraries = @($lib)
    Reject-Manifest {Read-Fixture} 'system library'
}
$windows.systemLibraries = @('winmm','winmm')
Reject-Manifest {Read-Fixture} 'duplicate'
$windows.systemLibraries = @('winmm')
foreach ($source in $java,'windows/foo.c','windows/test.ps1','../foo.cpp','android/foo.cpp') {
    $windows.sources = @($source)
    Reject-Manifest {Read-Fixture} 'Unsupported'
}
foreach ($bad in 'android/java/a/../B.java','android/res/values/styles.xml','android/res/raw/native_exec.exe','android/java/CON/X.java') {
    Reject-Manifest {Test-MoiNativePath "native/$bad"} 'Unsupported|executable'
}
$base = "$work/inputs"
foreach ($file in $spec.native.targets['windows-x64'].sources + $android.sources) {
    $null = [IO.Directory]::CreateDirectory((Split-Path "$base/$file"))
    [IO.File]::WriteAllText("$base/$file",'')
}
Reject-Manifest {Test-MoiNativeInventory $spec $base} 'Java package'
[IO.File]::WriteAllText("$base/$java",'package demo.plugin; public class Bridge {}')
Test-MoiNativeInventory $spec $base
$spec.name = 'other'
Reject-Manifest {Test-MoiNativeInventory $spec $base} 'Prefix Android'
$spec.name = 'native'
$spec.native.targets['android-arm64-v8a'].sources = @($java)
Reject-Manifest {Test-MoiNativeInventory $spec $base} 'Undeclared'
$spec.native.targets['android-arm64-v8a'].sources = @('android/res/raw/native_missing.txt')
Reject-Manifest {Test-MoiNativeInventory $spec $base} 'Missing'
$native.targets = @{'android-x86_64'=@{sources=@($java)}}
$native.Remove('role')
foreach ($name in 'first','second') {
    @{name=$name;version='0.1.0';native=$native} | ConvertTo-Json -Depth 10 |
        Set-Content -LiteralPath "$work/$name.moi-package.json"
}
Reject-Manifest {Test-MoiPluginSet $work @('first','second') 'android-x86_64'} 'Conflicting.*Bridge'
foreach ($key in 'macos-arm64','macos-x64') {
    $native.targets = @{$key=@{sources=@('macos/platform.m');systemLibraries=@('iconv')}}
    $null = Read-Fixture
    $native.targets[$key].sources = @($java)
    Reject-Manifest {Read-Fixture} 'Unsupported source'
    $native.targets[$key] = @{systemLibraries=@('winmm')}
    Reject-Manifest {Read-Fixture} 'Unsupported system'
    $native.targets[$key] = @{links=@('libmagic.so')}
    Reject-Manifest {Read-Fixture} 'source builds'
}
'PASS platform inputs, allowlisted system libraries, inventories and Java collisions'
