#Requires -Version 7.0
# Run through the repository's moi.ps1 so build variables stay in this process.
[CmdletBinding()]
param(
    [Parameter(Position=0)]
    [ValidateSet('help','setup','doctor','prepare','new','check','build','run','test')]
    [string]$Action = 'help',
    [Parameter(Position=1)][string]$Path,
    [ValidateSet('windows','arm64-v8a','x86_64')][string]$Target = 'arm64-v8a',
    [string]$Serial
)
$ErrorActionPreference = 'Stop'
if ($Action -eq 'help') {
    @'
moi • Chez Scheme and SDL3

  ./moi.ps1 setup
  ./moi.ps1 doctor
  ./moi.ps1 new counter.ss
  ./moi.ps1 check [entry.ss]
  ./moi.ps1 test
  ./moi.ps1 build [entry.ss] [-Target windows|arm64-v8a|x86_64]
  ./moi.ps1 run [entry.ss] [-Target ...] [-Serial DEVICE_ID]

The default target is arm64-v8a. Omit the entry file for the mascot demo.
'@
    return
}

$root = Split-Path $PSScriptRoot
$target = $Target.ToLowerInvariant()
$sdk = if ($env:MOI_SDK) { [IO.Path]::GetFullPath($env:MOI_SDK, $PWD.Path) } else { "$HOME/Lab/SDK" }
$android = "$sdk/android"
$chez = "$sdk/csv10.4.1"
$sdl = "$sdk/SDL3-3.4.22"
$scheme = "$chez/ta6nt/bin/ta6nt/scheme.exe"
$tools = "$android/build-tools/35.0.0"
$cmake = "$android/cmake/3.22.1/bin"
$adb = "$android/platform-tools/adb.exe"
$env:MOI_SDK = $sdk
$env:JAVA_HOME = "$sdk/jdk17.0.21_1"
$env:ANDROID_HOME = $env:ANDROID_SDK_ROOT = $android
$env:GRADLE_USER_HOME = "$sdk/gradle-home"
$env:Path = "$env:JAVA_HOME/bin;$cmake;$env:Path"

function Invoke-MoiTool {
    # No named parameters here. Tool flags such as Gradle's -p must pass through.
    $program = $args[0]
    $arguments = @($args | Select-Object -Skip 1)
    & $program @arguments
    if ($LASTEXITCODE) { throw "$program exited with status $LASTEXITCODE" }
}

function Initialize-MoiVisualStudio {
    Push-Location -LiteralPath $chez
    try {
        $vars = & cmd.exe /d /c 'call c\vs.bat x86_amd64 >nul && set'
        if ($LASTEXITCODE) { throw 'Install Visual Studio with the C++ desktop workload.' }
        foreach ($line in $vars) {
            if ($line -match '^([^=]+)=(.*)$') {
                [Environment]::SetEnvironmentVariable($Matches[1], $Matches[2], 'Process')
            }
        }
        if (!(Get-Command cl.exe -ErrorAction SilentlyContinue)) { throw 'Missing MSVC x64 compiler' }
    } finally { Pop-Location }
}

function Test-MoiSetup {
    $missing = @()
    foreach ($file in "$chez/build.bat","$sdl/android/SDL3-3.4.22.aar","$sdl/lib/x64/SDL3.dll",
             "$env:JAVA_HOME/bin/javac.exe","$android/platforms/android-35/android.jar",
             "$tools/apksigner.bat","$android/ndk/28.2.13676358/source.properties",
             "$cmake/cmake.exe","$cmake/ninja.exe",$adb) {
        if (Test-Path -LiteralPath $file -PathType Leaf) { "OK      $file" }
        else { "MISSING $file"; $missing += $file }
    }
    if ($missing) { throw 'Missing build tools. See the setup instructions in README.md.' }
    Initialize-MoiVisualStudio
    Invoke-MoiTool "$env:JAVA_HOME/bin/java.exe" -version
    Invoke-MoiTool "$cmake/cmake.exe" --version
    Invoke-MoiTool $adb devices -l
}

function Initialize-MoiChez {
    Push-Location -LiteralPath $chez
    try {
        if (!(Test-Path $scheme) -or !(Test-Path "$chez/ta6nt/boot/ta6nt/scheme.boot")) {
            Invoke-MoiTool cmd.exe /d /c 'build.bat ta6nt /only'
        }
        if ($target -ne 'windows' -and (!(Test-Path $patch) -or !(Test-Path "$boot/petite.boot") -or
                !(Test-Path "$boot/scheme.h") -or !(Test-Path "$boot/equates.h"))) {
            Initialize-MoiVisualStudio
            Invoke-MoiTool "$chez/zuo.exe" . bootquick $machine
        }
    } finally { Pop-Location }
}

function Build-MoiScheme {
    # Never reuse library objects across two different applications or ABIs.
    $stage = Join-Path $work ([guid]::NewGuid().ToString('N'))
    $null = [IO.Directory]::CreateDirectory($stage)
    try {
        $compile = @('--script', "$PSScriptRoot/compile.ss", $patch, $source, "$stage/program.so")
        if ($Action -eq 'check') {
            Invoke-MoiTool $scheme @compile "$stage/app.boot"
            "Checked $source ($target)"
            return
        }
        $null = [IO.Directory]::CreateDirectory($assets)
        Invoke-MoiTool $scheme @compile "$assets/app.boot" "$boot/petite.boot" "$assets/petite.boot"
        $licenses = foreach ($file in "$chez/NOTICE","$chez/LICENSE","$sdl/LICENSE.txt",
                                     "$chez/lz4/lib/LICENSE","$chez/zlib/LICENSE") {
            [IO.File]::ReadAllText($file)
        }
        [IO.File]::WriteAllText("$assets/NOTICES.txt", ($licenses -join "`n`n"))
    } finally {
        $actual = (Resolve-Path -LiteralPath $stage).Path
        if ((Split-Path $actual) -eq $work -and (Split-Path $actual -Leaf) -match '^[a-f0-9]{32}$') {
            Remove-Item -LiteralPath $actual -Recurse -Force
        }
    }
}

function Build-MoiWindows {
    Initialize-MoiVisualStudio
    $native = "$work/native"
    Invoke-MoiTool "$cmake/cmake.exe" -S "$root/native" -B $native -G Ninja '-DCMAKE_BUILD_TYPE=Release' `
        "-DCHEZ_ROOT=$($chez.Replace('\','/'))" "-DSDL3_DIR=$($sdl.Replace('\','/'))/cmake"
    Invoke-MoiTool "$cmake/cmake.exe" --build $native
    $files = 'app.boot','petite.boot','NOTICES.txt'
    foreach ($file in $files) { [IO.File]::Copy("$assets/$file", "$native/$file", $true) }
    $zip = [IO.Compression.ZipArchive]::new(
        [IO.File]::Create("$root/build/moi-windows-x64.zip"), 'Create')
    try {
        foreach ($file in $files + @('moi.exe','SDL3.dll','csv1041.dll')) {
            $null = [IO.Compression.ZipFileExtensions]::CreateEntryFromFile($zip, "$native/$file", $file)
        }
    } finally { $zip.Dispose() }
    "Built $native/moi.exe"
    if ($Action -eq 'run') { Invoke-MoiTool "$native/moi.exe" }
}

function Build-MoiAndroid {
    $gradle = "$sdk/gradle-8.11.1/bin/gradle.bat"
    if (!(Test-Path $gradle)) { $gradle = "$root/android/gradlew.bat" }
    Invoke-MoiTool $gradle -p "$root/android" "-Pabi=$target" :app:assembleDebug --console=plain
    $apk = "$root/android/app/build/outputs/apk/debug/app-debug.apk"
    $zip = [IO.Compression.ZipFile]::OpenRead($apk)
    try {
        foreach ($file in 'app.boot','petite.boot','NOTICES.txt') {
            $stream = $zip.GetEntry("assets/$file").Open()
            try {
                if ((Get-FileHash -InputStream $stream).Hash -ne (Get-FileHash -LiteralPath "$assets/$file").Hash) {
                    throw "Stale $file in APK"
                }
            } finally { $stream.Dispose() }
        }
        foreach ($lib in 'libmain.so','libSDL3.so') {
            if (!$zip.GetEntry("lib/$target/$lib")) { throw "Missing $lib for $target" }
        }
    } finally { $zip.Dispose() }
    Invoke-MoiTool "$tools/apksigner.bat" verify $apk
    Invoke-MoiTool "$tools/zipalign.exe" -c -P 16 4 $apk
    $output = "$root/build/moi-$target.apk"
    [IO.File]::Copy($apk, $output, $true)
    "Built $output"
    if ($Action -eq 'run') {
        $flags = @()
        if ($Serial) { $flags = @('-s', $Serial) }
        Invoke-MoiTool $adb @flags install -r $output
        Invoke-MoiTool $adb @flags shell am start -W -n org.moi.scheme/.MoiActivity
    }
}

if ($Path) { $Path = [IO.Path]::GetFullPath($Path, $PWD.Path) }
Set-Location -LiteralPath $root
if ($Action -eq 'setup') { Invoke-MoiTool pwsh -NoProfile -File "$PSScriptRoot/setup.ps1"; return }
if ($Action -eq 'doctor') { Test-MoiSetup; return }
if ($Action -eq 'new') {
    if (!$Path) { throw 'Provide a new file path, e.g. ./moi.ps1 new counter.ss' }
    $null = [IO.Directory]::CreateDirectory((Split-Path $Path))
    [IO.File]::Copy("$root/examples/minimal.ss", $Path, $false)
    "Created $Path"
    return
}

if ($Action -eq 'test' -or ($Action -eq 'check' -and !$PSBoundParameters.ContainsKey('Target'))) {
    $target = 'windows'
}
$machine = @{windows='ta6nt'; 'arm64-v8a'='tarm64le'; x86_64='ta6le'}[$target]
$boot = if ($target -eq 'windows') { "$chez/ta6nt/boot/ta6nt" } else { "$chez/boot/$machine" }
$patch = if ($target -eq 'windows') { 'host' } else { "$chez/xc-$machine/s/xpatch" }
Initialize-MoiChez
if ($Action -eq 'prepare') { "Ready $boot"; return }
if ($Action -eq 'test') {
    foreach ($suite in 'services','runtime') {
        Invoke-MoiTool $scheme --libdirs 'tests/mocks;scheme' --script "tests/$suite.ss"
    }
    Invoke-MoiTool pwsh -NoProfile -File tests/performance-regression.ps1
    return
}
$source = if ($Path) { $Path } else { "$root/examples/hello.ss" }
if (!(Test-Path -LiteralPath $source -PathType Leaf)) { throw "Missing Scheme entry file $source" }
$work = Join-Path $root "build/$target"
$assets = "$work/assets"
Build-MoiScheme
if ($Action -eq 'check') { return }
if ($target -eq 'windows') { Build-MoiWindows } else { Build-MoiAndroid }
