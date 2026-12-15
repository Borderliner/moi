#Requires -Version 7.0
param(
    [ValidateSet('windows','linux','macos','arm64-v8a','x86_64')][string]$Target = 'windows',
    [string]$Serial,
    [int]$Port,
    [switch]$BuildOnly,
    [ValidateSet('files','database','camera','peripherals','network','workers','playback','cinema','plugin','provider')][string]$Suite = 'files'
)
$ErrorActionPreference = 'Stop'
if ($BuildOnly -and $Suite -ne 'plugin') { throw 'BuildOnly checks the plugin release fixture' }
$root = Split-Path $PSScriptRoot
$results = Join-Path $root "build/native-tests/$Suite-$Target-$([guid]::NewGuid().ToString('N'))"
$null = [IO.Directory]::CreateDirectory($results)
. "$root/tools/clean.ps1"
Invoke-MoiScratch {
    param($work)
    Copy-Item "$PSScriptRoot/services/probe.sls" $work
    Copy-Item "$PSScriptRoot/services/$Suite.ss" "$work/main.ss"
    if ($Suite -eq 'cinema') {
        $env:MOI_SERVICE_PROBE = '1'
        $null = [IO.Directory]::CreateDirectory("$work/assets")
        Copy-Item "$PSScriptRoot/services/cinema.mkv" "$work/assets"
    }
    if ($Suite -eq 'playback') {
        $null = [IO.Directory]::CreateDirectory("$work/assets")
        Copy-Item "$PSScriptRoot/services/playback.mp4" "$work/assets"
        if ($Target -in 'windows','linux') { Copy-Item "$PSScriptRoot/services/cover.mp3" $work }
    }
    if ($Suite -eq 'network') {
        if ($Port -lt 1 -or $Port -gt 65535) { throw 'Use tests/network.ps1 to start the loopback fixture' }
        [IO.File]::WriteAllText("$work/main.ss", [IO.File]::ReadAllText("$work/main.ss").Replace('@PORT@', "$Port"))
    }
    $id = "org.moi.tests.$Suite"
    if ($Suite -eq 'peripherals') {
        $env:MOI_SERVICE_PROBE = '1'
        if ($Target -eq 'windows') { $env:SDL_VIDEO_DRIVER = 'dummy' }
    }
    if ($Suite -eq 'camera' -and $Target -eq 'windows') {
        $env:MOI_SERVICE_PROBE = '1'
        $env:SDL_CAMERA_DRIVER = 'dummy'
    }
    @{id=$id;name="moi $Suite test"} | ConvertTo-Json | Set-Content "$work/moi.json"

    if ($Target -eq 'linux' -and $Suite -eq 'playback') {
        $source = [IO.File]::ReadAllText("$work/main.ss")
        [IO.File]::WriteAllText("$work/main.ss", $source.Replace('(import (chezscheme)', '(import (chezscheme) (mpv)'))
    }
    if ($Suite -eq 'cinema' -or ($Target -eq 'linux' -and $Suite -eq 'playback')) { & "$root/moi.ps1" add mpv --project $work }
    if ($Suite -eq 'provider') {
        $pkg = "$work/fixture"
        foreach ($dir in "$pkg/src","$pkg/native","$work/assets") { $null = [IO.Directory]::CreateDirectory($dir) }
        'fixture' | Set-Content "$work/assets/clip.bin"
        $version = "1.0.0-test.$([guid]::NewGuid().ToString('N'))"
        @{name='test-provider';version=$version;native=@{
            abi=1;role='playback';sdk=@{min='0.36.0';before='1.0.0'}
            targets=@{'linux-x64'=@{};'windows-x64'=@{};'android-arm64-v8a'=@{};'android-x86_64'=@{}}
        }} | ConvertTo-Json -Depth 6 | Set-Content "$pkg/moi-package.json"
        'Provider test notice' | Set-Content "$pkg/LICENSE"
        Copy-Item "$PSScriptRoot/services/provider.c" "$pkg/native/plugin.c"
        Copy-Item "$PSScriptRoot/services/provider.sls" "$pkg/src/test-provider.sls"
        & "$root/moi.ps1" package $pkg --format library
        if ($LASTEXITCODE) { throw 'Failed to package playback provider' }
        & "$root/moi.ps1" add "$root/build/libraries/test-provider-$version.zip" --project $work
        if ($LASTEXITCODE) { throw 'Failed to install playback provider' }
    }
    if ($Suite -eq 'plugin') {
        $package = "$work/fixture"
        foreach ($dir in 'src','native/windows','native/linux','native/macos','native/android/java/demo/plugin','native/android/res/raw') {
            $null = [IO.Directory]::CreateDirectory("$package/$dir")
        }
        $bridge = @{sources=@('android/java/demo/plugin/Bridge.java','android/res/raw/test_plugin_message.txt')
                    systemLibraries=@('log')}
        $version = "1.0.0-test.$([guid]::NewGuid().ToString('N'))"
        @{
            name='test-plugin'; version=$version
            native=@{
                abi=1; sdk=@{min='0.22.0';before='1.0.0'}
                targets=@{'windows-x64'=@{sources=@('windows/platform.cpp');systemLibraries=@('winmm')}
                          'linux-x64'=@{systemLibraries=@('m')}
                          'macos-arm64'=@{sources=@('macos/platform.m');systemLibraries=@('m')}
                          'macos-x64'=@{sources=@('macos/platform.m');systemLibraries=@('m')}
                          'android-arm64-v8a'=$bridge;'android-x86_64'=$bridge}
                permissions=@('android.permission.VIBRATE')
            }
        } | ConvertTo-Json -Depth 6 | Set-Content "$package/moi-package.json"
        'Plugin test fixture notice' | Set-Content "$package/LICENSE"
        '(library (test-plugin) (export answer) (import (chezscheme)) (define answer (foreign-procedure "test_plugin_answer" (int) int)))' |
            Set-Content "$package/src/test-plugin.sls"
        @'
#include "moi_plugin.h"
extern int add_two(int);
static void start(SDL_Window *window) {
    if (window) moi_plugin_bind("test_plugin_answer", (void *)add_two);
}
const MoiPluginV1 moi_test_plugin_plugin = { .init = start };
'@ | Set-Content "$package/native/plugin.c"
        @'
#include <windows.h>
#include <timeapi.h>
#include "moi_plugin.h"
extern "C" int add_two(int n) {
    (void)timeGetTime();
    return n + 2;
}
'@ | Set-Content "$package/native/windows/platform.cpp"
        'int add_two(int n) { return n + 2; }' | Set-Content "$package/native/linux/platform.c"
        '#import <Foundation/Foundation.h>', 'int add_two(int n) { return n + (int)[@"ok" length]; }' |
            Set-Content "$package/native/macos/platform.m"
        @'
#include <android/log.h>
int add_two(int n) {
    __android_log_write(ANDROID_LOG_DEBUG, "test-plugin", "bridge");
    return n + 2;
}
'@ | Set-Content "$package/native/android/platform.c"
        @'
package demo.plugin;
public final class Bridge {
    public static int message() { return org.moi.scheme.R.raw.test_plugin_message; }
}
'@ | Set-Content "$package/native/android/java/demo/plugin/Bridge.java"
        'Plugin resource' | Set-Content "$package/native/android/res/raw/test_plugin_message.txt"
        & "$root/moi.ps1" package $package --format library
        if ($LASTEXITCODE) { throw 'Failed to package native fixture' }
        & "$root/moi.ps1" add "$root/build/libraries/test-plugin-$version.zip" --project $work
        if ($LASTEXITCODE) { throw 'Failed to install native fixture' }
    }
    $flags = @()
    if ($Target -in 'linux','macos' -and !$env:MOI_SERVICE_PROBE) {
        $flags += '--release'
    } elseif ($BuildOnly) {
        $flags += '--release'
        $env:MOI_KEY_ALIAS = $env:MOI_KEYSTORE = $env:MOI_STORE_PASSWORD = $env:MOI_KEY_PASSWORD = $null
    }
    & pwsh -NoLogo -NoProfile -File "$root/moi.ps1" build $work -Target $Target @flags *> "$results/build.log"
    if ($LASTEXITCODE) {
        Get-Content "$results/build.log" -Tail 16 | Out-Host
        throw "Failed to build $results"
    }
    if ($Target -eq 'macos') {
        . "$root/tools/host.ps1"
        $system = (Get-MoiHostProfile).system
        $bundle = "$root/build/release/$id/$Suite-0.1.0-$system.zip"
        & ditto -x -k $bundle $work
        if ($LASTEXITCODE) { throw "Cannot extract $bundle" }
        if (!$BuildOnly) {
            Push-Location $work
            try {
                $result = & "$work/$Suite.app/Contents/MacOS/$Suite" --smoke 2>&1 | Out-String
                if ($LASTEXITCODE -or $result -notmatch 'PASS native services') { throw "Probe failed in $results. $result" }
            } finally { Pop-Location }
        }
        "PASS $Suite on $system"
        return
    }
    if ($Target -eq 'linux') {
        $exe = "$root/build/linux/native/moi"
        if ($flags -contains '--release') {
            $bundle = "$root/build/release/$id/$Suite-0.1.0-linux-x64.tar.gz"
            & tar -xzf $bundle -C $work
            if ($LASTEXITCODE) { throw "Cannot extract $bundle" }
            $exe = "$work/$Suite"
        }
        if ($BuildOnly) {
            if (!(Test-Path "$root/build/release-linux/plugins/test-plugin/platform.c")) {
                throw 'Missing Linux plugin inputs'
            }
            "PASS plugin release inputs on $Target"
            return
        }
        Push-Location $work
        try {
            $result = & timeout 40 $exe --smoke 2>&1 | Out-String
            if ($LASTEXITCODE -or $result -notmatch 'PASS native services') { throw "Probe failed in $results. $result" }
        } finally { Pop-Location }
        "PASS $Suite on Linux x64"
        return
    }
    if ($BuildOnly) {
        $plugins = "$root/build/release-$Target/plugins"
        if ($Target -eq 'windows') {
            if (!(Test-Path "$plugins/test-plugin/platform.cpp") -or (Test-Path "$plugins/.platform")) {
                throw 'Unexpected Windows plugin inputs'
            }
        } else {
            $file = Get-ChildItem "$root/build/release/$id" -Filter "*-$Target-unsigned.apk" |
                Sort-Object LastWriteTime -Descending | Select-Object -First 1
            $zip = [IO.Compression.ZipFile]::OpenRead($file.FullName)
            try {
                # aapt2 may shorten resource filenames in a release APK.
                $sdk = if ($env:MOI_SDK) { $env:MOI_SDK } else { "$HOME/.moi/sdk" }
                $resources = & "$sdk/android/build-tools/35.0.0/aapt2" dump resources $file.FullName
                if ($LASTEXITCODE -or !($resources -match 'raw/test_plugin_message$') -or
                    (Test-Path "$plugins/test-plugin/platform.cpp")) {
                    throw 'Unexpected Android plugin inputs'
                }
                $bridgeFound = $false
                foreach ($dex in $zip.Entries | Where-Object FullName -Match '^classes\d*\.dex$') {
                    $stream = [IO.StreamReader]::new($dex.Open(),[Text.Encoding]::ASCII)
                    try { $bridgeFound = $bridgeFound -or $stream.ReadToEnd().Contains('Ldemo/plugin/Bridge;') }
                    finally { $stream.Dispose() }
                }
                if (!$bridgeFound) { throw 'Java plugin bridge missing from APK' }
            } finally { $zip.Dispose() }
        }
        "PASS plugin release inputs on $Target"
        return
    }
    if ($Target -eq 'windows') {
        $app = Start-Process -FilePath "$root/build/windows/native/moi.exe" -WindowStyle Hidden -PassThru `
            -WorkingDirectory $work -ArgumentList '--smoke' -RedirectStandardError "$results/report.log"
        if (!$app.WaitForExit(30000)) { $app.Kill(); throw "Probe timed out in $results" }
        $result = Get-Content "$results/report.log" -Raw
        if ($app.ExitCode -or $result -notmatch 'PASS native services') { throw "Probe failed in $results. $result" }
    } else {
        $sdk = if ($env:MOI_SDK) { $env:MOI_SDK } else { "$HOME/.moi/sdk" }
        $aapt = "$sdk/android/build-tools/35.0.0/aapt2"
        if ($IsWindows) { $aapt += '.exe' }
        $permissions = & $aapt dump permissions "$root/build/moi-$Target.apk"
        if ($LASTEXITCODE -or ([bool]($permissions -match 'android.permission.CAMERA') -ne ($Suite -eq 'camera'))) {
            throw "Unexpected camera permission set in $Suite"
        }
        if ([bool]($permissions -match 'android.permission.INTERNET') -ne ($Suite -eq 'network')) {
            throw "Unexpected network permission set in $Suite"
        }
        if ($Suite -eq 'plugin' -and !($permissions -match 'android.permission.VIBRATE')) {
            throw 'Missing plugin permission'
        }
        $adb = "$sdk/android/platform-tools/adb"
        if ($IsWindows) { $adb += '.exe' }
        if (!$Serial) { throw 'Pass -Serial for an unlocked test device.' }
        function Invoke-TestDevice {
            & $adb -s $Serial @args
            if ($LASTEXITCODE) { throw "adb failed ($args)" }
        }
        if (Invoke-TestDevice shell pm list packages $id | Where-Object { $_.Trim() -eq "package:$id" }) {
            throw "$id already installed"
        }
        if ($Suite -in 'camera','peripherals' -and (Invoke-TestDevice shell getprop ro.kernel.qemu) -ne '1') {
            throw 'Use a disposable emulator with synthetic cameras and an isolated clipboard.'
        }
        function Wait-TestFile($name) {
            $watch = [Diagnostics.Stopwatch]::StartNew()
            do {
                Start-Sleep -Milliseconds 250
                $result = Invoke-TestDevice shell -T "run-as $id sh -c 'cat files/$name 2>/dev/null || true'"
                if (!$result -and $name -ne 'result') {
                    $failure = Invoke-TestDevice shell -T "run-as $id sh -c 'cat files/result 2>/dev/null || true'"
                    if ($failure) { throw "Probe failed. $failure" }
                }
            } while (!$result -and $watch.Elapsed.TotalSeconds -lt 28)
            if (!$result) { throw "Timeout waiting for $name in $work" }
            $result
        }
        Invoke-TestDevice install "$root/build/moi-$Target.apk"
        try {
            if ($Suite -eq 'camera') { Invoke-TestDevice shell pm grant $id android.permission.CAMERA }
            Invoke-TestDevice shell am start -W -n "$id/org.moi.scheme.MoiActivity" | Out-Null
            if ($Suite -eq 'camera') {
                $null = Wait-TestFile preview
                Invoke-TestDevice shell input keyevent KEYCODE_HOME
                $null = Wait-TestFile paused
                Invoke-TestDevice shell am start -W -n "$id/org.moi.scheme.MoiActivity" | Out-Null
            }
            $result = Wait-TestFile result
            if ($result -ne 'PASS native services') { throw "Probe failed in $results. $result" }
            if ($Suite -eq 'camera') {
                "PASS preview, PNG save, suspend and resume"
                Invoke-TestDevice shell am force-stop $id
                Invoke-TestDevice shell pm revoke $id android.permission.CAMERA
                Invoke-TestDevice shell pm set-permission-flags $id android.permission.CAMERA user-set user-fixed
                Invoke-TestDevice shell run-as $id mv files/result files/deny
                Invoke-TestDevice shell am start -W -n "$id/org.moi.scheme.MoiActivity" | Out-Null
                $result = Wait-TestFile result
                if ($result -ne 'PASS native services') { throw "Denial handling failed. $result" }
                "PASS camera permission denied"
            }
        } finally { Invoke-TestDevice uninstall $id }
    }
    "PASS $Suite on $Target"
}
