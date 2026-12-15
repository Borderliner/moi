#Requires -Version 7.0
# Run through the repository's moi.ps1 so build variables stay in this process.
[CmdletBinding()]
param(
    [Parameter(Position=0)]
    [ValidateSet('help','setup','doctor','prepare','clean','new','migrate','fmt','lint','lsp','publish','search','info','check','build','package','deps','add','update','remove','run','test','dev','profile','restart','stop','inspect','preview','repl')]
    [string]$Action = 'help',
    [Parameter(Position=1)][string]$Path,
    [Alias('-registry')][string]$Registry,
    [Alias('-check')][switch]$Check,
    [Alias('-dry-run','dry-run')][switch]$DryRun,
    [Alias('-cache')][switch]$Cache,
    [Alias('-dev')][switch]$Dev,
    [Alias('-json')][switch]$Json,
    [Alias('-kind')][ValidateSet('scheme','ui','native')][string]$Kind,
    [Alias('-project','Project')][string]$ProjectPath,
    [Alias('-sha256')][string]$Sha256,
    [Alias('-format')][ValidateSet('apk','aab','library')][string]$Format,
    [Alias('-release')][switch]$Release,
    [Alias('-host-only','host-only')][switch]$HostOnly,
    [Alias('-target')][ValidateSet('windows','linux','macos','arm64-v8a','x86_64')][string]$Target = 'arm64-v8a',
    [ValidateSet('default','gpu','software')][string]$Renderer,
    [Alias('-seconds')][ValidateRange(1,3600)][int]$Seconds = 5,
    [Alias('-output')][string]$Output,
    [Alias('-serial')][string]$Serial,
    [string]$Name,
    [Alias('-pick')][switch]$Pick,
    [Alias('-site')][ValidateSet('call','definition','painter')][string]$Site,
    [Alias('-editor')][ValidateSet('code','zed')][string]$Editor,
    [Alias('-reset')][switch]$Reset,
    [Alias('-expression')][string]$Expression,
    [Alias('-speed')][ValidateRange(0.01,1.0)][double]$Speed,
    [Alias('-width')][ValidateRange(1,8192)][int]$Width,
    [Alias('-height')][ValidateRange(1,8192)][int]$Height,
    [Alias('-theme')][ValidateSet('day','night','high-contrast')][string]$Theme,
    [Alias('-radius')][ValidateRange(0,8192)][double]$Radius,
    [Alias('-font-size','font-size','-fontsize')][ValidateRange(1,1024)][double]$FontSize,
    [Alias('-disabled')][switch]$Disabled,
    [Alias('-selected')][switch]$Selected,
    [Alias('-restore')][switch]$Restore,
    [Alias('-scheme','Scheme')][switch]$RawScheme,
    [string]$Id
)
$ErrorActionPreference = 'Stop'
$cli = if (Test-Path -LiteralPath "$PSScriptRoot/../.source-sha256") { 'moi' } else { './moi.ps1' }
if ($Action -eq 'help') {
    $usage = @'
moi • Chez Scheme and SDL3

  ./moi.ps1 setup [--host-only | --target windows|linux|macos|arm64-v8a|x86_64]
  ./moi.ps1 doctor [--host-only | --target windows|linux|macos|arm64-v8a|x86_64]
  ./moi.ps1 prepare [--host-only | --target windows|linux|macos|arm64-v8a|x86_64] [--release]
  ./moi.ps1 clean [--dry-run] [--cache] [--target windows|linux|macos|arm64-v8a|x86_64]
  ./moi.ps1 new Counter [-Name "Tap Counter"] [-Id com.example.counter]
  ./moi.ps1 new counter.moi
  ./moi.ps1 migrate project-or-file [--output new-path]
  ./moi.ps1 lsp
  ./moi.ps1 fmt [project|file.moi] [--check]
  ./moi.ps1 lint [project|file.moi] [--check]
  ./moi.ps1 new package-name --kind scheme|ui|native
  ./moi.ps1 publish package-name [--output directory]
  ./moi.ps1 search [query] [--target ...] [--registry file-or-https] [--json]
  ./moi.ps1 info package[@version] [--target ...] [--registry file-or-https] [--json]
  ./moi.ps1 add github:owner/package-name@1.2.3 --sha256 HEX
  ./moi.ps1 check [project|entry.moi|entry.ss] [-Target ...]
  ./moi.ps1 test [project]
  ./moi.ps1 update [--project MyApp] [--registry file-or-https]
  ./moi.ps1 add package[@version] --dev   Pin for tests only
  ./moi.ps1 add|update package[@version]|path/to/library.zip|https://... [--project MyApp] [--sha256 HEX] [--registry file-or-https] [--target ...]
  ./moi.ps1 remove library [--project MyApp]
  ./moi.ps1 deps MyApp
  ./moi.ps1 package MyLibrary --format library
  ./moi.ps1 build [project|entry.moi|entry.ss] [-Target windows|linux|macos|arm64-v8a|x86_64] [-Renderer default|gpu|software]
  ./moi.ps1 build MyApp --release [--target windows|linux|macos|arm64-v8a|x86_64]
  ./moi.ps1 package MyApp --format aab [--target arm64-v8a|x86_64]
  ./moi.ps1 run [project|entry.moi|entry.ss] [-Target ...] [-Renderer ...] [-Serial DEVICE_ID]
  ./moi.ps1 dev [project|entry.moi|entry.ss] [-Target ...] [-Renderer ...] [-Serial DEVICE_ID]
  ./moi.ps1 profile [project|entry.moi|entry.ss] [--target ...] [--seconds 5] [--output trace.json]
  ./moi.ps1 restart|stop [-Target ...]
  ./moi.ps1 inspect [-Target ...] [--pick [--editor code|zed] [--site call|definition|painter] | --json | --output report.html | --speed 0.25 | --reset]
  ./moi.ps1 preview [-Target ...] [--expression FORM] [--width N --height N --theme day|night|high-contrast]
                    [--radius N --font-size N --disabled --selected | --restore | --reset]
  ./moi.ps1 repl [-Target ...] [-Expression '(+ 1 2)'] [--scheme]

The default target is arm64-v8a. Omit the entry file for the mascot demo.
'@
    $usage.Replace('./moi.ps1', $cli)
    return
}

$root = Split-Path $PSScriptRoot
. "$PSScriptRoot/clean.ps1"
if ($Action -eq 'clean') {
    foreach ($key in $PSBoundParameters.Keys) {
        if ($key -notin 'Action','DryRun','Cache','Target') { throw "Unexpected clean argument $key. Run moi help." }
    }
    $selection = if ($PSBoundParameters.ContainsKey('Target')) { $Target }
    Invoke-MoiClean -Target $selection -Cache:$Cache -DryRun:$DryRun
    return
}
if ($DryRun -or $Cache) { throw 'Use --dry-run and --cache with clean.' }
if ($Check -and $Action -notin 'fmt','lint') { throw 'Use --check with fmt or lint.' }
if ($RawScheme -and $Action -ne 'repl') { throw 'Use --scheme with repl.' }
. "$PSScriptRoot/project.ps1"
. "$PSScriptRoot/libraries.ps1"
. "$PSScriptRoot/host.ps1"
$profileInfo = Get-MoiHostProfile
$hostMachine = $profileInfo.machine
$exeSuffix = if ($IsWindows) { '.exe' } else { '' }
$batSuffix = if ($IsWindows) { '.bat' } else { '' }
$sep = [IO.Path]::PathSeparator
if ($Action -eq 'package') {
    if (!$Format -or ($Format -ne 'library' -and $Target -in 'windows','linux','macos')) {
        throw 'Use --format library or specify apk or aab with an Android target.'
    }
    $Release = $true
} elseif ($Format) { throw 'Use --format with package.' }
if ($Action -ne 'new' -and ($Name -or $Id)) { throw 'Edit moi.json to change an existing project.' }
$buildTarget = $Target.ToLowerInvariant()
if ($HostOnly -and ($Action -notin 'setup','prepare','doctor' -or $PSBoundParameters.ContainsKey('Target'))) {
    throw 'Use --host-only with setup, prepare or doctor, without --target.'
}
if (!$IsMacOS -and $buildTarget -eq 'macos' -and $Action -notin 'search','info','add','update','deps') {
    throw 'macOS desktop builds require a Mac running native PowerShell.'
}
if (!$IsLinux -and $buildTarget -eq 'linux' -and $Action -notin 'search','info','add','update','deps') {
    throw 'Linux desktop builds require a Linux x64 host. On Windows run moi inside WSL 2.'
}
if (!$IsWindows -and $buildTarget -eq 'windows' -and $Action -in 'setup','doctor') {
    throw 'Windows desktop builds require a Windows x64 host.'
}
$benchmark = if ($env:MOI_RENDER_BENCHMARK -eq '1') { 'ON' } else { 'OFF' }
$sdk = if ($env:MOI_SDK) { [IO.Path]::GetFullPath($env:MOI_SDK, $PWD.Path) } else { "$HOME/.moi/sdk" }
$pinPath = switch ($Action) {
    { $_ -in 'build','package','test','check','dev','run','profile','deps','publish','migrate' } { $Path }
    { $_ -in 'fmt','lint' } { if ($Path) { $Path } else { $PWD.Path } }
    { $_ -in 'add','remove','update' } { if ($ProjectPath) { $ProjectPath } else { $PWD.Path } }
}
$pinned = Get-MoiPinnedSdk $pinPath
if ($pinned) {
    & $pinned @PSBoundParameters
    exit $LASTEXITCODE
}
$android = "$sdk/android"
$chez = "$sdk/csv10.4.1"
$sdl = if ($buildTarget -in 'linux','macos') { "$sdk/SDL3-3.4.22-$buildTarget" } else { "$sdk/SDL3-3.4.22" }
$scheme = "$chez/$hostMachine/bin/$hostMachine/scheme$exeSuffix"
$tools = "$android/build-tools/35.0.0"
$cmake = "$android/cmake/3.22.1/bin"
$adb = "$android/platform-tools/adb$exeSuffix"
$env:MOI_SDK = $sdk
$env:JAVA_HOME = "$sdk/jdk17.0.21_1"
if ($IsMacOS) { $env:JAVA_HOME += '/Contents/Home' }
$env:ANDROID_HOME = $env:ANDROID_SDK_ROOT = $android
$env:GRADLE_USER_HOME = "$sdk/gradle-home"
$env:PATH = "$env:JAVA_HOME/bin$sep$cmake$sep$env:PATH"

function Invoke-MoiTool {
    # No named parameters here. Tool flags such as Gradle's -p must pass through.
    $program = $args[0]
    $arguments = @($args | Select-Object -Skip 1)
    & $program @arguments
    if ($LASTEXITCODE) {
        if ($program -eq $scheme -and $project) {
            throw "Scheme command failed. For missing libraries, check imports and run moi add <package> in $project. See docs/libraries.md for migration."
        }
        throw "$program exited with status $LASTEXITCODE"
    }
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

function Initialize-MoiTools($profile) {
    foreach ($package in Get-MoiPackages $profileInfo.system $null $profile) {
        if (![IO.Directory]::Exists("$sdk/$($package.path)")) {
            Invoke-MoiTool pwsh -NoProfile -File "$PSScriptRoot/setup.ps1" -Profile $profile
            return
        }
    }
}

function Test-MoiSetup($profile) {
    $missing = @()
    $files = @()
    if ($profile -ne 'host') {
        $files += "$sdk/sqlite-amalgamation-3550000/sqlite3.c","$sdk/SDL3_image-3.4.10/CMakeLists.txt"
        if ($profile -eq 'macos') {
            $files += "$sdl/CMakeLists.txt"
            Get-Command cmake,ninja,xcrun,ditto,codesign,iconutil,sips,plutil | Select-Object -ExpandProperty Source
            Invoke-MoiTool xcrun --find clang
        } elseif ($profile -eq 'linux') {
            $files += "$sdl/CMakeLists.txt"
            Get-Command cmake,ninja,pkg-config,tar | Select-Object -ExpandProperty Source
            Invoke-MoiTool pkg-config --print-errors --exists pangocairo pangoft2 gio-2.0 atk atk-bridge-2.0 liblz4 zlib
        } else { $files += "$cmake/cmake$exeSuffix","$cmake/ninja$exeSuffix" }
        if ($IsWindows) { $files += "$sdl/lib/x64/SDL3.dll" }
    }
    if ($profile -eq 'all') {
        $files += "$sdl/android/SDL3-3.4.22.aar","$env:JAVA_HOME/bin/javac$exeSuffix",
                  "$android/platforms/android-35/android.jar","$tools/apksigner$batSuffix",
                  "$android/ndk/28.2.13676358/source.properties",$adb
    }
    if ($IsWindows) { $files += "$chez/build.bat" }
    else { $files += "$chez/configure" }
    foreach ($file in $files) {
        if (Test-Path -LiteralPath $file -PathType Leaf) { "OK      $file" }
        else { "MISSING $file"; $missing += $file }
    }
    if ($missing) { throw 'Missing build tools. See the setup instructions in README.md.' }
    if ($profile -eq 'host' -and [IO.File]::Exists($scheme)) { Invoke-MoiTool $scheme --version; return }
    if ($IsWindows) { Initialize-MoiVisualStudio }
    else { Get-Command cc,make -ErrorAction Stop | Select-Object -ExpandProperty Source }
    if ($profile -notin 'host','linux','macos') { Invoke-MoiTool "$cmake/cmake$exeSuffix" --version }
    if ($profile -eq 'all') {
        Invoke-MoiTool "$env:JAVA_HOME/bin/java$exeSuffix" -version
        Invoke-MoiTool $adb devices -l
    }
}

function Initialize-MoiChez {
    Push-Location -LiteralPath $chez
    try {
        if (!(Test-Path $scheme) -or !(Test-Path "$chez/$hostMachine/boot/$hostMachine/scheme.boot")) {
            if ($IsWindows) { Invoke-MoiTool cmd.exe /d /c 'build.bat ta6nt /only' }
            else {
                Invoke-MoiTool ./configure "-m=$hostMachine" --disable-x11 --disable-curses
                Invoke-MoiTool make
            }
        }
        if ($patch -ne 'host' -and (!(Test-Path $patch) -or !(Test-Path "$boot/petite.boot") -or
                !(Test-Path "$boot/scheme.h") -or !(Test-Path "$boot/equates.h"))) {
            if ($IsWindows) {
                Initialize-MoiVisualStudio
                Invoke-MoiTool "$chez/zuo.exe" . bootquick $machine
            } else { Invoke-MoiTool make bootquick "XM=$machine" }
        }
        if (!$IsWindows) { $env:SCHEMEHEAPDIRS = "$chez/$hostMachine/boot/$hostMachine" }
    } finally { Pop-Location }
}

function Invoke-MoiSuite($suite, [string[]]$directories) {
    $base = Join-Path $root 'build/suites'
    $temp = Join-Path $base ([guid]::NewGuid().ToString('N'))
    $null = [IO.Directory]::CreateDirectory($temp)
    try {
        Invoke-MoiTool $scheme --script tools/test.ss $temp $suite @directories
    } finally {
        if ((Split-Path (Resolve-Path -LiteralPath $temp).Path) -eq $base) {
            Remove-Item -LiteralPath $temp -Recurse -Force
        }
    }
}

function Build-MoiScheme {
    . "$PSScriptRoot/cache.ps1"
    $stage = Join-Path $work ([guid]::NewGuid().ToString('N'))
    $null = [IO.Directory]::CreateDirectory($stage)
    try {
        $compile = @('--script', "$PSScriptRoot/compile.ss", $patch, $source, "$stage/program.so")
        if ($Action -eq 'check') {
            Invoke-MoiCompile ($compile + "$stage/app.boot")
            "Checked $source ($buildTarget)"
            return
        }
        $null = [IO.Directory]::CreateDirectory($assets)
        if ($development) {
            Initialize-MoiLive $stage
        } else {
            $mode = @()
            if ($Release) {
                $idHash = [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData([Text.Encoding]::UTF8.GetBytes($config.id)))
                $mode = @('production', $buildTarget, $config.id, $appVersion, "reports-$idHash")
            }
            Invoke-MoiCompile ($compile + @("$assets/app.boot","$boot/petite.boot","$assets/petite.boot") + $mode)
            if ($Action -eq 'prepare') { return }
        }
        [IO.File]::Copy("$stage/modules.txt", "$work/modules.txt", $true)
        if ($buildTarget -ne 'host') { Write-MoiPlugins $work $libraryDir $buildTarget }
        $sdlNotice = if ($buildTarget -in 'windows','linux','macos') { "$sdl/LICENSE.txt" } else { "$sdl/android/LICENSE.txt" }
        $licenses = foreach ($file in "$root/LICENSE","$chez/NOTICE","$chez/LICENSE",$sdlNotice,
                                     "$chez/lz4/lib/LICENSE","$chez/zlib/LICENSE","$root/UNICODE-LICENSE.txt") {
            [IO.File]::ReadAllText($file)
        }
        if ($env:MOI_LIBRARY_ROOT) {
            foreach ($notice in (Get-ChildItem -LiteralPath $env:MOI_LIBRARY_ROOT -Filter '*.LICENSE' | Sort-Object Name)) {
                $licenses += $notice.BaseName + [char]10 + [IO.File]::ReadAllText($notice.FullName)
            }
        }
        if (Test-Path -LiteralPath "$work/plugins/packages.txt") {
            foreach ($notice in (Get-ChildItem -LiteralPath "$work/plugins" -Filter '*.txt' -Recurse -File |
                Where-Object { $_.Directory.Name -eq 'notice' } | Sort-Object FullName)) {
                $licenses += [IO.File]::ReadAllText($notice.FullName)
            }
        }
        # Select optional decoders from packaged assets, including live projects.
        if (((Get-MoiActiveAssets $work $libraryDir) -match '\.(svg|gif)$') -or
            ($project -and (Test-Path -LiteralPath "$project/assets" -PathType Container) -and
            (Get-ChildItem -LiteralPath "$project/assets" -Recurse -File |
                Where-Object Extension -In '.svg','.gif' | Select-Object -First 1))) {
            $img = "$sdk/SDL3_image-3.4.10"
            if (!(Test-Path -LiteralPath "$img/LICENSE.txt")) { throw 'Run moi setup for SVG and GIF support.' }
            Add-Content -LiteralPath "$work/modules.txt" -Value 'images'
            $licenses = @($licenses) + [IO.File]::ReadAllText("$img/LICENSE.txt")
            foreach ($header in 'nanosvg.h','nanosvgrast.h') {
                $notice = [IO.File]::ReadAllText("$img/src/$header")
                $licenses += $notice.Substring(0, $notice.IndexOf('*/') + 2)
            }
            $licenses += (Get-Content -LiteralPath "$img/src/IMG_gif.c" | Where-Object { $_ -match '^/\* \|' }) -join [Environment]::NewLine
        }
        if ((Get-Content "$work/modules.txt") -contains 'database') {
            $licenses = @($licenses) + 'SQLite 3.55.0 is in the public domain. https://sqlite.org/copyright.html'
        }
        if ($buildTarget -notin 'windows','linux','macos' -and (Get-Content "$work/modules.txt") -contains 'network') {
            $licenses = @($licenses) + @(
                'OkHttp and Okio, Square, Inc. https://square.github.io/okhttp/',
                'Kotlin standard library, JetBrains. https://kotlinlang.org/',
                'AndroidX, The Android Open Source Project. https://developer.android.com/jetpack/androidx',
                'Apache License 2.0. See META-INF/androidx/annotation/annotation/LICENSE.txt in this APK.'
            )
        }
        [IO.File]::WriteAllText("$assets/NOTICES.txt", ($licenses -join "`n`n"))
    } finally {
        $actual = (Resolve-Path -LiteralPath $stage).Path
        if ((Split-Path $actual) -eq $work -and (Split-Path $actual -Leaf) -match '^[a-f0-9]{32}$') {
            Remove-Item -LiteralPath $actual -Recurse -Force
        }
    }
}

# Compile project fragment shaders on the host. Ship the bytecode only.
function Build-MoiShaders($directory) {
    if (!$project -or !(Test-Path -LiteralPath "$project/shaders" -PathType Container)) { return }
    $base = Get-Item -LiteralPath "$project/shaders"
    if ($base.Attributes -band [IO.FileAttributes]::ReparsePoint) { throw 'Linked shader directory' }
    $hostName = if ($IsWindows) { 'windows' } elseif ($IsLinux) { 'linux' } else { 'darwin' }
    $compiler = "$android/ndk/28.2.13676358/shader-tools/$hostName-x86_64/glslc$exeSuffix"
    if ($buildTarget -eq 'linux') { $compiler = 'glslc' }
    $null = [IO.Directory]::CreateDirectory("$directory/shaders")
    foreach ($file in Get-ChildItem -LiteralPath $base.FullName -File) {
        $metal = $file.Extension -eq '.metal'
        if ($metal -ne ($buildTarget -eq 'macos')) { continue }
        if (!$metal -and $file.Extension -notin '.hlsl','.frag') { continue }
        if ($file.Attributes -band [IO.FileAttributes]::ReparsePoint) { throw "Linked shader $file" }
        $dx = $file.Extension -eq '.hlsl'
        if ($dx -and $buildTarget -ne 'windows') { continue }
        $suffix = if ($metal) { 'metallib' } elseif ($dx) { 'dxil' } else { 'spv' }
        $name = "shaders/$($file.BaseName).$suffix"
        $dest = "$directory/$name"
        if (Test-Path -LiteralPath $dest) { throw "Shader conflicts with packaged asset $name" }
        if ($metal) {
            Invoke-MoiScratch {
                param($scratch)
                Invoke-MoiTool xcrun -sdk macosx metal -c $file.FullName -o "$scratch/shader.air" | Out-Host
                Invoke-MoiTool xcrun -sdk macosx metallib "$scratch/shader.air" -o $dest | Out-Host
            }
        } elseif ($dx) {
            $dxc = "$env:WindowsSdkVerBinPath/x64/dxc.exe"
            if (!(Test-Path -LiteralPath $dxc)) { throw 'Install Windows SDK DXC to compile .hlsl shaders.' }
            Invoke-MoiTool $dxc -T ps_6_0 -E main -Qstrip_debug -Qstrip_reflect -Fo $dest $file.FullName | Out-Host
        } else {
            if ($buildTarget -eq 'windows' -and ![IO.File]::Exists($compiler)) { Initialize-MoiTools shaders | Out-Host }
            Invoke-MoiTool $compiler -fshader-stage=fragment -O -o $dest $file.FullName | Out-Host
        }
        if ((Get-Item -LiteralPath $dest).Length -gt 1MB) { throw "Compiled shader exceeds 1 MiB (file $name)" }
        "content/$name"
    }
}

# Only project assets are public. Keep them separate from boot files and
# replace the complete generated tree when switching projects or ABIs.
function Copy-MoiContent($output) {
    $directory = [IO.Path]::GetFullPath("$work/$output/content")
    $expected = [IO.Path]::GetFullPath("$root/build/$outputName/$output/content")
    if ($output -notin 'assets','native' -or $directory -ne $expected) { throw 'Invalid content path' }
    foreach ($path in "$root/build",$work,"$work/$output",$directory) {
        if ((Test-Path -LiteralPath $path) -and
            ((Get-Item -LiteralPath $path -Force).Attributes -band [IO.FileAttributes]::ReparsePoint)) {
            throw "Refusing linked output directory $path"
        }
    }
    if (Test-Path -LiteralPath $directory) {
        if ((Resolve-Path -LiteralPath $directory).Path -ne $expected) { throw 'Unexpected content directory' }
        Remove-Item -LiteralPath $directory -Recurse -Force
    }
    if ($project -and (Test-Path -LiteralPath "$project/assets" -PathType Container)) {
        $base = (Get-Item -LiteralPath "$project/assets")
        if ($base.Attributes -band [IO.FileAttributes]::ReparsePoint) { throw 'Linked assets directory' }
        foreach ($entry in Get-ChildItem -LiteralPath $base.FullName -Recurse) {
            if ($entry.Attributes -band [IO.FileAttributes]::ReparsePoint) { throw "Linked asset $entry" }
            if ($entry.PSIsContainer) { continue }
            $name = [IO.Path]::GetRelativePath($base.FullName, $entry.FullName).Replace('\','/')
            if ($name -match '(^|/)\.') { continue }
            if ($Release -and $buildTarget -notin 'windows','linux','macos' -and $config.androidReleaseExclude) {
                $skip = $false
                foreach ($pattern in $config.androidReleaseExclude) {
                    if ($name -clike $pattern) { $skip = $true; break }
                }
                if ($skip) { continue }
            }
            $null = [IO.Directory]::CreateDirectory((Split-Path "$directory/$name"))
            [IO.File]::Copy($entry.FullName, "$directory/$name")
            "content/$name"
        }
    } elseif (!$project -and [IO.Path]::GetFullPath($source) -eq [IO.Path]::GetFullPath("$root/examples/hello.moi")) {
        $null = [IO.Directory]::CreateDirectory($directory)
        [IO.File]::Copy("$root/assets/moi.png", "$directory/moi.png")
        'content/moi.png'
    }
    Copy-MoiPackageAssets $directory $work $libraryDir
    Build-MoiShaders $directory
}

. "$PSScriptRoot/linux.ps1"
. "$PSScriptRoot/macos.ps1"

function Build-MoiWindows {
    $native = "$work/native"
    $serviceProbe = if ($env:MOI_SERVICE_PROBE -eq '1') { 'ON' } else { 'OFF' }
    $modules = Get-Content "$work/modules.txt"
    $camera = if ($development -or $modules -contains 'camera') { 'ON' } else { 'OFF' }
    $gamepad = if ($development -or $modules -contains 'gamepad') { 'ON' } else { 'OFF' }
    $images = if ($modules -contains 'images') { 'ON' } else { 'OFF' }
    $playback = if ($modules -contains 'playback') { 'ON' } else { 'OFF' }
    $network = if ($modules -contains 'network') { 'ON' } else { 'OFF' }
    $database = if ($modules -contains 'database') { 'ON' } else { 'OFF' }
    $pluginDir = if (Test-Path -LiteralPath "$work/plugins/packages.txt") { "$work/plugins".Replace('\','/') } else { '' }
    $metrics = if ($development) { 'ON' } else { 'OFF' }
    $production = if ($Release) { 'ON' } else { 'OFF' }
    Write-MoiWindowsResources $config "$work/resources"
    $options = @("-DCHEZ_ROOT=$($chez.Replace('\','/'))","-DSDL3_DIR=$($sdl.Replace('\','/'))/cmake",
        "-DMOI_RENDERER=$Renderer","-DMOI_PLUGIN_DIR=$pluginDir","-DMOI_DEVELOPMENT=$metrics",
        "-DMOI_PRODUCTION=$production","-DMOI_RENDER_BENCHMARK=$benchmark","-DMOI_DATABASE=$database",
        "-DMOI_CAMERA=$camera","-DMOI_GAMEPAD=$gamepad",
        "-DMOI_PLAYBACK=$playback","-DMOI_NETWORK=$network","-DMOI_IMAGES=$images","-DMOI_SERVICE_PROBE=$serviceProbe")
    # Ninja owns the dependency check. Any uncertainty, shader compiler use
    # or plugin regeneration takes the full Visual Studio and CMake path.
    $stamp = "$native/moi-config.txt"
    $signature = @($root,$cmake,$env:CL,$env:_CL_,$env:LINK) + $options -join [char]10
    $ready = $false
    if (!$pluginDir -and $env:MOI_CACHE -ne 'off' -and (!$project -or ![IO.Directory]::Exists("$project/shaders")) -and
        [IO.File]::Exists($stamp) -and [IO.File]::ReadAllText($stamp) -ceq $signature -and
        [IO.File]::Exists("$native/build.ninja") -and [IO.File]::Exists("$native/moi.exe") -and
        [IO.File]::Exists("$native/SDL3.dll") -and [IO.File]::Exists("$native/csv1041.dll") -and
        (!$Release -or [IO.File]::Exists("$native/moi.pdb"))) {
        $dryRun = & "$cmake/ninja.exe" -C $native -n
        $ready = !$LASTEXITCODE -and $dryRun -contains 'ninja: no work to do.'
    }
    if (!$ready) {
        if ([IO.File]::Exists($stamp)) { [IO.File]::Delete($stamp) }
        Initialize-MoiVisualStudio
        Invoke-MoiTool "$cmake/cmake.exe" -S "$root/native" -B $native -G Ninja '-DCMAKE_BUILD_TYPE=Release' @options
        Invoke-MoiTool "$cmake/cmake.exe" --build $native
        [IO.File]::WriteAllText($stamp,$signature)
    } elseif ($env:MOI_BUILD_TRACE) { 'Ninja confirmed Windows native outputs are current' }
    $files = 'app.boot','petite.boot','NOTICES.txt'
    foreach ($file in $files) { [IO.File]::Copy("$assets/$file", "$native/$file", $true) }
    $files += @(Copy-MoiContent 'native')
    $list = "$work/plugin-dlls.txt"
    if ([IO.File]::Exists($list)) {
        foreach ($dll in [IO.File]::ReadAllLines($list)) {
            if ($dll -cmatch '^[A-Za-z][A-Za-z0-9_+-]*\.dll\z' -and $dll -notin 'SDL3.dll','csv1041.dll') {
                [IO.File]::Delete("$native/$dll")
            }
        }
    }
    $dlls = @()
    if ([IO.Directory]::Exists("$work/plugins/runtime/windows")) {
        foreach ($dll in Get-ChildItem -LiteralPath "$work/plugins/runtime/windows" -Filter '*.dll' -File) {
            [IO.File]::Copy($dll.FullName, "$native/$($dll.Name)", $true)
            $dlls += $dll.Name
        }
    }
    [IO.File]::WriteAllLines($list,[string[]]$dlls)
    $files += $dlls
    if ($development) { return }
    $zipPath = "$root/build/moi-windows-x64.zip"
    $exe = 'moi'
    if ($Release) {
        $exe = if ($config.executable) { $config.executable } else { $config.id.Split('.')[-1] }
        Test-MoiExecutable $exe
        $zipPath = "$releaseDir/$exe-$appVersion-windows-x64.zip"
        # Keep the PDB private alongside the package for postmortem debugging.
        [IO.File]::Copy("$native/moi.pdb", "$releaseDir/$exe-$appVersion-windows-x64.pdb", $true)
    }
    $files += 'SDL3.dll','csv1041.dll'
    $reuseZip = $Release -and $env:MOI_CACHE -ne 'off'
    if ($reuseZip) {
        . "$PSScriptRoot/cache.ps1"
        $stampPath = "$work/windows-zip.txt"
        $inputs = foreach ($file in $files) {
            $file
            Get-MoiFileDigest "$native/$file"
        }
        $signature = Get-MoiDigest (@('zip-v1',"$exe.exe",(Get-MoiFileDigest "$native/moi.exe")) + $inputs)
        if ([IO.File]::Exists($stampPath) -and [IO.File]::Exists($zipPath) -and
            [IO.File]::ReadAllText($stampPath) -ceq ($signature + (Get-MoiFileDigest $zipPath))) {
            if ($env:MOI_BUILD_TRACE) { 'Reused verified Windows archive' }
            "Built $zipPath"
            return
        }
    }
    $zip = [IO.Compression.ZipArchive]::new([IO.File]::Create($zipPath), 'Create')
    try {
        $null = [IO.Compression.ZipFileExtensions]::CreateEntryFromFile($zip, "$native/moi.exe", "$exe.exe")
        foreach ($file in $files) {
            $null = [IO.Compression.ZipFileExtensions]::CreateEntryFromFile($zip, "$native/$file", $file)
        }
    } finally { $zip.Dispose() }
    if ($reuseZip) { [IO.File]::WriteAllText($stampPath, $signature + (Get-MoiFileDigest $zipPath)) }
    if ($Release) { "Built $zipPath"; return }
    "Built $native/moi.exe"
    if ($Action -eq 'run') { Invoke-MoiTool "$native/moi.exe" }
}

function Build-MoiAndroid {
    $content = @(Copy-MoiContent 'assets')
    $gradle = "$sdk/gradle-8.11.1/bin/gradle$batSuffix"
    if (!(Test-Path $gradle)) { $gradle = "$root/android/gradlew$batSuffix" }
    $options = @("-Pabi=$buildTarget", "-PmoiRenderer=$Renderer", "-PmoiBenchmark=$benchmark")
    if ($development) { $options += '-PmoiLive=true' }
    if ($env:MOI_SERVICE_PROBE -eq '1') { $options += '-PmoiServiceProbe=ON' }
    if ($project) {
        Write-MoiAndroidResources $config "$work/resources"
        $options += '-PmoiProject=true'
    }
    $permissions = @()
    if ([IO.File]::Exists("$work/plugins/permissions.txt")) {
        $permissions = @(Get-Content -LiteralPath "$work/plugins/permissions.txt")
        $options += '-PmoiPlugins=true'
    }
    $network = (Get-Content "$work/modules.txt") -contains 'network'
    if ($network -or $permissions.Count) {
        $options += '-PmoiPermissions=true'
        $manifest = if ($project -and $config.linkScheme) { "$work/resources/AndroidManifest.xml" }
                    else { "$root/android/app/src/main/AndroidManifest.xml" }
        if ($network) { $permissions += 'android.permission.INTERNET' }
        $lines = foreach ($permission in $permissions | Sort-Object -Unique) {
            '    <uses-permission android:name="' + $permission + '" />'
        }
        $entry = if ($network) { '    <application android:networkSecurityConfig="@xml/moi_network" ' }
                 else { '    <application ' }
        $manifestText = [IO.File]::ReadAllText($manifest).Replace('    <application ', (($lines -join [char]10) + [char]10 + $entry))
        [IO.File]::WriteAllText("$work/network-manifest.xml",$manifestText)
    }
    $bundle = $Format -eq 'aab'
    $outputs = "$root/android/app/build/outputs"
    $prefix = ''
    if ($Release) {
        $options += '-PmoiProduction=true'
        if ($bundle) {
            $task = ':app:bundleRelease'
            $packageFile = "$outputs/bundle/release/app-release.aab"
            $prefix = 'base/'
        } else {
            $task = ':app:assembleRelease'
            $packageFile = "$outputs/apk/release/app-release-unsigned.apk"
        }
    } else {
        $task = ':app:assembleDebug'
        $packageFile = "$outputs/apk/debug/app-debug.apk"
    }
    if ($Release -and $env:MOI_CACHE -ne 'off') { $options += '--configuration-cache' }
    Invoke-MoiTool $gradle -p "$root/android" @options $task --console=plain
    $zip = [IO.Compression.ZipFile]::OpenRead($packageFile)
    try {
        if ($bundle -and (!$zip.GetEntry('BundleConfig.pb') -or !$zip.GetEntry('base/manifest/AndroidManifest.xml'))) {
            throw 'Invalid Android app bundle'
        }
        foreach ($file in @('app.boot','petite.boot','NOTICES.txt') + $content) {
            $stream = $zip.GetEntry("${prefix}assets/$file").Open()
            try {
                if ((Get-FileHash -InputStream $stream).Hash -ne (Get-FileHash -LiteralPath "$assets/$file").Hash) {
                    throw "Stale $file in Android package"
                }
            } finally { $stream.Dispose() }
        }
        $expected = @('libmain.so','libSDL3.so')
        if ([IO.Directory]::Exists("$work/plugins/runtime/$buildTarget")) {
            $expected += @(Get-ChildItem -LiteralPath "$work/plugins/runtime/$buildTarget" -File -Name)
        }
        foreach ($lib in $expected) {
            if (!$zip.GetEntry("${prefix}lib/$buildTarget/$lib")) { throw "Missing $lib for $buildTarget" }
        }
    } finally { $zip.Dispose() }
    if ($Release) { Publish-MoiAndroidFile $packageFile $bundle; return }
    $apk = $packageFile
    Invoke-MoiTool "$tools/apksigner$batSuffix" verify $apk
    Invoke-MoiTool "$tools/zipalign$exeSuffix" -c -P 16 4 $apk
    $output = if ($development) { "$work/dev.apk" } else { "$root/build/moi-$buildTarget.apk" }
    [IO.File]::Copy($apk, $output, $true)
    "Built $output"
    if ($Action -eq 'run') {
        $flags = @()
        if ($Serial) { $flags = @('-s', $Serial) }
        Invoke-MoiTool $adb @flags install -r $output
        Invoke-MoiTool $adb @flags shell am start -W -n "$($config.id)/org.moi.scheme.MoiActivity"
    }
}

if ($Dev -and $Action -ne 'add') { throw 'Use --dev with add to install a test dependency.' }
if ($Registry -and $Action -notin 'search','info','add','update') { throw 'Use --registry with search, info, add or update.' }
if (!$Registry) { $Registry = $env:MOI_REGISTRY }
$platform = if ($PSBoundParameters.ContainsKey('Target')) { Get-MoiPluginTarget $buildTarget }
if ($Action -in 'search','info') {
    Show-MoiRegistry $Action $Path $Registry $platform $Json.IsPresent
    return
}
if ($Json -and $Action -ne 'inspect') { throw 'Use --json with inspect, search or info.' }
if ($Kind -and $Action -ne 'new') { throw 'Use --kind with new.' }
if ($Action -in 'add','update','remove') {
    if (!$ProjectPath) { $ProjectPath = $PWD.Path }
    $ProjectPath = [IO.Path]::GetFullPath($ProjectPath, $PWD.Path)
    Set-MoiDependency $ProjectPath $Action $Path $Sha256 $Registry $platform $Dev.IsPresent
    return
}
if ($Action -in 'fmt','lint','lsp','migrate' -and ![IO.File]::Exists($scheme)) {
    if (![IO.Directory]::Exists($chez)) { throw 'Run moi setup --host-only first.' }
    $patch = 'host'
    # Keep compiler bootstrap output out of the byte-framed LSP stream.
    Initialize-MoiChez | Out-Null
}
if ($Action -eq 'lsp') {
    # Inherit the editor's byte streams. PowerShell's pipeline would
    # transcode Content-Length frames and buffer partial lines.
    $start = [Diagnostics.ProcessStartInfo]::new($scheme)
    $start.UseShellExecute = $false
    $start.WorkingDirectory = $root
    if (!$IsWindows) { $start.Environment['SCHEMEHEAPDIRS'] = "$chez/$hostMachine/boot/$hostMachine" }
    foreach ($arg in '--libdirs','scheme','--script','tools/editor.ss','lsp') {
        $start.ArgumentList.Add($arg)
    }
    $server = [Diagnostics.Process]::Start($start)
    $server.WaitForExit()
    exit $server.ExitCode
}
if ($Action -in 'fmt','lint') {
    $source = if ($Path) { [IO.Path]::GetFullPath($Path, $PWD.Path) } else { $PWD.Path }
    Set-Location -LiteralPath $root
    if (!$IsWindows) { $env:SCHEMEHEAPDIRS = "$chez/$hostMachine/boot/$hostMachine" }
    $mode = if ($Check) { 'check' } else { 'write' }
    & $scheme --libdirs scheme --script tools/editor.ss $Action $source $mode
    exit $LASTEXITCODE
}
if ($ProjectPath -or $Sha256) { throw 'Use --project and --sha256 with package editing commands.' }
if ($Output) { $Output = [IO.Path]::GetFullPath($Output, $PWD.Path) }
if ($Path) { $Path = [IO.Path]::TrimEndingDirectorySeparator([IO.Path]::GetFullPath($Path, $PWD.Path)) }
if ($Action -eq 'publish') {
    if (!$Path) { throw 'Pass a package directory.' }
    if (!$Output) { $Output = "$root/build/publish" }
    New-MoiLibrary $Path -Publish -Destination $Output
    return
}
Set-Location -LiteralPath $root
if ($Action -eq 'migrate') {
    . "$PSScriptRoot/migrate.ps1"
    Invoke-MoiMigration $Path $Output
    return
}
if ($Action -in 'setup','doctor') {
    $selection = if ($HostOnly) { 'host' }
        elseif ($buildTarget -in 'windows','linux','macos') { $buildTarget }
        elseif ($Action -eq 'doctor' -and !$PSBoundParameters.ContainsKey('Target') -and ![IO.File]::Exists($adb)) {
            'Android tools deferred. Run moi setup to provision them now.'
            'host'
        } else { 'all' }
    if ($Action -eq 'setup') { Invoke-MoiTool pwsh -NoProfile -File "$PSScriptRoot/setup.ps1" -Profile $selection }
    else { Test-MoiSetup $selection }
    return
}
if ($Action -eq 'new') {
    if (!$Path) { throw 'Provide a destination, e.g. ./moi.ps1 new Counter' }
    if ($Kind) {
        if ($Name -or $Id) { throw 'Use the package namespace as the directory name.' }
        New-MoiPackageProject $Path $Kind
        return
    }
    if ([IO.Path]::GetExtension($Path) -notin @('.moi','.ss','.scm','.sps')) {
        New-MoiProject $Path $Name $Id
        return
    }
    if ($Name -or $Id) { throw 'Use a directory to create a project with an app name and ID.' }
    if (Test-Path -LiteralPath $Path) { throw "Already exists, leaving it untouched. $Path" }
    $null = [IO.Directory]::CreateDirectory((Split-Path $Path))
    $template = if ([IO.Path]::GetExtension($Path) -eq '.moi') { 'examples/minimal.moi' } else { 'tools/templates/minimal.ss' }
    [IO.File]::Copy("$root/$template", $Path, $false)
    "Created $Path"
    return
}

if ($Action -eq 'package' -and $Format -eq 'library') { New-MoiLibrary $Path; return }
$profiling = $Action -eq 'profile'
$development = $Action -eq 'dev' -or ($profiling -and $Path)
if ($development -or $Action -in 'restart','stop','inspect','preview','repl','profile') {
    . "$PSScriptRoot/live.ps1"
    if ($profiling) {
        . "$PSScriptRoot/profile.ps1"
        if (!$Path) { Write-MoiProfile (Send-MoiControl 'profile'); return }
    }
    if ($Action -in 'inspect','preview') {
        $options = $PSBoundParameters
        . "$PSScriptRoot/inspect.ps1"; return
    }
    if ($Action -eq 'repl') { Start-MoiRepl; return }
    if (!$development) { Send-MoiControl $Action.ToLowerInvariant(); return }
}
$project = $null
if ($Path -and (Test-Path -LiteralPath $Path -PathType Container)) {
    $project = $Path
} elseif ($Path -and (Split-Path $Path -Leaf) -in 'main.moi','main.ss' -and
          (Test-Path -LiteralPath (Join-Path (Split-Path $Path) 'moi.json'))) {
    $project = Split-Path $Path
}
if ($project) {
    $config = Read-MoiProject $project
    if ($Path -eq $project) {
        $Path = Join-Path $project 'main.moi'
        if (!(Test-Path -LiteralPath $Path -PathType Leaf)) { $Path = Join-Path $project 'main.ss' }
        elseif (Test-Path -LiteralPath "$project/main.ss" -PathType Leaf) {
            throw 'Both main.moi and main.ss exist. Pass the intended entry file explicitly.'
        }
    }
} else {
    $config = @{name='moi'; id='org.moi.scheme'}
}
if ($Release -and $Action -ne 'prepare') {
    if ($Action -notin 'build','package' -or !$project) { throw 'Use a project directory for a release build.' }
    if ($buildTarget -notin 'windows','linux','macos') {
        . "$PSScriptRoot/distribution.ps1"
        $signing = Get-MoiSigning
        # Older projects used the framework defaults. Keep the same upgrade path.
        $gradleConfig = [IO.File]::ReadAllText("$root/android/app/build.gradle")
        if (!$config.version) { $config.version = [regex]::Match($gradleConfig, "versionName '([^']+)'").Groups[1].Value }
        if (!$config.versionCode) { $config.versionCode = [int][regex]::Match($gradleConfig, 'versionCode (\d+)').Groups[1].Value }
        Test-MoiVersionSettings $config
    }
    if ($benchmark -eq 'ON' -or $env:MOI_SERVICE_PROBE -eq '1') { throw 'Disable test probes for release builds.' }
    $releaseDir = "$root/build/release/$($config.id)"
    $appVersion = if ($config.version) { $config.version } else { '0.1.0' }
    $null = [IO.Directory]::CreateDirectory($releaseDir)
}
if (!$Renderer) { $Renderer = if ($config.renderer) { $config.renderer } else { 'default' } }
$Renderer = $Renderer.ToLowerInvariant()
if ($HostOnly -or $Action -eq 'test' -or ($Action -eq 'check' -and !$PSBoundParameters.ContainsKey('Target'))) {
    $buildTarget = if ($IsWindows) { 'windows' } else { 'host' }
}
if ($buildTarget -eq 'windows' -and !$IsWindows) { throw 'Windows desktop builds require a Windows x64 host.' }
$machine = @{host=$hostMachine; windows='ta6nt'; linux='ta6le'; macos=$hostMachine; 'arm64-v8a'='tarm64le'; x86_64='ta6le'}[$buildTarget]
$boot = if ($buildTarget -in 'windows','linux','macos','host') { "$chez/$hostMachine/boot/$hostMachine" } else { "$chez/boot/$machine" }
$patch = if ($machine -eq $hostMachine) { 'host' } else { "$chez/xc-$machine/s/xpatch" }
$env:MOI_ASSET_NAMES = $null
$env:MOI_NATIVE_NAMES = $null
$env:MOI_LIBRARY_ROOT = $null
$libraryDir = $null
$script:writtenProfile = $null
$buildLease = Open-MoiBuildLock
try {
    if ($config.Contains('dependencies') -and $Action -notin 'test','deps') {
        foreach ($name in @($config.dependencies.psbase.Keys)) {
            $pin = $config.dependencies[$name]
            if ($pin.testOnly -is [bool] -and $pin.testOnly) { $config.dependencies.Remove($name) }
        }
        if (!$config.dependencies.psbase.Count) { $config.Remove('dependencies') }
    }
    if ($config.Contains('dependencies')) {
        $libraryDir = Join-Path $root "build/packages/$([guid]::NewGuid().ToString('N'))"
        $platform = if ($buildTarget -ne 'host') { Get-MoiPluginTarget $buildTarget }
        Expand-MoiLibraries $project $config.dependencies $libraryDir $platform
        $env:MOI_LIBRARY_ROOT = $libraryDir
        if ([IO.Directory]::Exists("$libraryDir/.assets")) {
            $env:MOI_ASSET_NAMES = (Get-ChildItem -LiteralPath "$libraryDir/.assets" -Directory | Sort-Object Name).Name -join ' '
        }
        if ([IO.Directory]::Exists("$libraryDir/.native")) {
            $env:MOI_NATIVE_NAMES = (Get-ChildItem -LiteralPath "$libraryDir/.native" -Directory | Sort-Object Name).Name -join ' '
        }
    }
    if ($Action -eq 'deps') {
        if (!$project) { throw 'Pass a project directory to deps.' }
        if (!$libraryDir) { 'No dependencies' }
        else { Test-MoiPluginSet $libraryDir $config.dependencies.psbase.Keys (Get-MoiPluginTarget $buildTarget) }
        return
    }
    if ($Action -in 'build','run','package' -or $development) {
        if ($Path -and ![IO.File]::Exists($Path)) { throw "Missing Scheme entry file $Path" }
        if ($buildTarget -in 'windows','linux','macos') { Initialize-MoiTools $buildTarget }
        else { Initialize-MoiTools all }
    }
    Initialize-MoiChez
    if ($Action -eq 'prepare') {
        if ($Release) {
            if ($Path -or $HostOnly) { throw 'Use prepare --release --target TARGET without a project.' }
            $source = "$root/tools/prebuild.ss"
            $outputName = "release-$buildTarget"
            $work = Join-Path $root "build/$outputName"
            $assets = "$work/prebuild"
            $appVersion = (Get-MoiSdkVersion).ToString()
            Build-MoiScheme
        }
        "Ready $boot"
        return
    }
    if ($Action -eq 'test') {
        if ($Path) {
            if (!$project) { throw 'Pass a project directory to test.' }
            $suites = @(Get-ChildItem -LiteralPath "$project/tests" -File |
                Where-Object Extension -in '.ss','.moi' | Sort-Object Name)
            if (!$suites) { throw "No .moi or .ss tests in $project/tests" }
            foreach ($suite in $suites) {
                $dirs = @('scheme',$project)
                if ($env:MOI_LIBRARY_ROOT) { $dirs += $env:MOI_LIBRARY_ROOT }
                Invoke-MoiSuite $suite.FullName $dirs
            }
            return
        }
        foreach ($suite in 'services','runtime','syntax','bindings','layout','motion','theme','ui','views','scroll','unicode','editor','editor-tools','navigation','async','json','reactive','components','controls') {
            Invoke-MoiTool $scheme --libdirs "tests/mocks${sep}scheme" --script "tests/$suite.ss"
        }
        Invoke-MoiTool $scheme --libdirs "tools/live${sep}scheme" --script tests/changes.ss
        Invoke-MoiTool $scheme --libdirs "tools/live${sep}scheme" --script tests/picker.ss
        Invoke-MoiSuite tests/demo.ss @('tests/mocks','scheme','examples')
        Invoke-MoiSuite tests/language/main.moi @('scheme','tests/language')
        Invoke-MoiSuite examples/tasks/tests/parity.moi @('scheme','examples/tasks')
        Invoke-MoiSuite examples/sona/tests/queue.moi @('scheme','examples/sona')
        Invoke-MoiTool pwsh -NoProfile -File tests/language.ps1
        Invoke-MoiTool pwsh -NoProfile -File tests/lsp.ps1
        Invoke-MoiTool pwsh -NoProfile -File tests/clean.ps1
        Invoke-MoiTool pwsh -NoProfile -File tests/build-cache.ps1
        Invoke-MoiTool pwsh -NoProfile -File tests/sdk-profiles.ps1
        Invoke-MoiTool pwsh -NoProfile -File tests/sdk-pin.ps1
        Invoke-MoiTool pwsh -NoProfile -File tests/performance-regression.ps1
        Invoke-MoiTool pwsh -NoProfile -File tests/profile-regression.ps1
        Invoke-MoiTool pwsh -NoProfile -File tests/workload-regression.ps1
        return
    }
    $source = if ($Path) { $Path } else { "$root/examples/hello.moi" }
    if (!(Test-Path -LiteralPath $source -PathType Leaf)) { throw "Missing Scheme entry file $source" }
    $outputName = if ($development) { "dev-$buildTarget" } elseif ($Release) { "release-$buildTarget" } else { $buildTarget }
    $work = Join-Path $root "build/$outputName"
    $assets = "$work/assets"
    if ($development) { Start-MoiDevelopment; return }
    "Compiling $source ($buildTarget)"
    Build-MoiScheme
    if ($Action -eq 'check') { return }
    if ($buildTarget -eq 'windows') { Build-MoiWindows }
    elseif ($buildTarget -eq 'linux') { Build-MoiLinux }
    elseif ($buildTarget -eq 'macos') { Build-MoiMacOS }
    else { Build-MoiAndroid }
} finally {
    $buildLease.Dispose()
    if ($script:writtenProfile) {
        try { Limit-MoiProgramCache $script:writtenProfile }
        catch { Write-Verbose "Skipping automatic cache cleanup. $($_.Exception.Message)" }
    }
    if ($libraryDir -and (Test-Path -LiteralPath $libraryDir)) {
        $actual = (Resolve-Path -LiteralPath $libraryDir).Path
        if ((Split-Path $actual) -eq (Join-Path $root 'build/packages') -and (Split-Path $actual -Leaf) -match '^[a-f0-9]{32}$') {
            Remove-Item -LiteralPath $actual -Recurse -Force
        }
    }
}
