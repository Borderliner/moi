$ErrorActionPreference = 'Stop'
. "$PSScriptRoot/../tools/host.ps1"
foreach ($hostName in 'windows','macos-arm64','macos-x64','linux') {
    $hostTools = @(Get-MoiPackages $hostName $null host)
    if ($hostTools.Count -ne 1 -or $hostTools[0].path -ne 'csv10.4.1') { throw "Host selection for $hostName" }
    $all = @(Get-MoiPackages $hostName)
    if ($all.path -notcontains 'android/platform-tools' -or $all.path -notcontains 'jdk17.0.21_1' -or
        $all.path -contains 'android/emulator') { throw "Android selection for $hostName" }
}
$desktop = @(Get-MoiPackages windows $null windows)
foreach ($arch in 'arm64','x64') {
    $mac = @(Get-MoiPackages "macos-$arch" $null macos)
    if ($mac.Count -ne 4 -or $mac.path -notcontains 'SDL3-3.4.22-macos' -or
        $mac.path -match 'android|gradle|jdk') { throw "macOS $arch desktop dependencies" }
}
$linux = @(Get-MoiPackages linux $null linux)
if ($linux.Count -ne 4 -or $linux.path -notcontains 'SDL3-3.4.22-linux' -or
    $linux.path -match 'android|gradle|jdk') { throw 'Linux desktop dependencies' }
if ($desktop.path -notcontains 'SDL3-3.4.22' -or $desktop.path -notcontains 'android/cmake/3.22.1' -or
    $desktop.path -match 'ndk|gradle|jdk|platform-tools|build-tools|/android$') { throw 'Desktop dependencies' }
$shader = @(Get-MoiPackages windows $null shaders)
if ($shader.Count -ne 1 -or $shader[0].path -notlike 'android/ndk/*') { throw 'Fragment shader dependencies' }
foreach ($name in 'moi30','moiarm','moi16k') {
    $avd = @(Get-MoiPackages windows $name)
    if ($avd.Count -ne 2 -or $avd.group -notcontains 'emulator' -or $avd.group -notcontains $name) {
        throw "Unexpected emulator dependencies for $name"
    }
}
'PASS host, desktop, shader and Android dependency selection'
