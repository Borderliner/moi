#Requires -Version 7.0
param(
    [Parameter(Mandatory,Position=0)][ValidateSet('x86_64','arm64-v8a','16k')][string]$Abi,
    [Alias('-prepare-only','prepare-only')][switch]$PrepareOnly,
    [Alias('-headless')][switch]$Headless
)
$ErrorActionPreference = 'Stop'
if (!$IsWindows) { throw 'The optional emulator profiles require Windows.' }
$sdk = if ($env:MOI_SDK) { [IO.Path]::GetFullPath($env:MOI_SDK,$PWD.Path) } else { "$HOME/.moi/sdk" }
$android = Join-Path $sdk 'android'
$name,$api,$tag,$port,$memory,$disk = switch ($Abi) {
    '16k'       { 'moi16k',35,'google_apis_ps16k',5584,3072,4096 }
    'x86_64'    { 'moi30',30,'default',5580,2048,2048 }
    # This Google APIs image includes Android's ARM64 translation layer.
    'arm64-v8a' { 'moiarm',30,'google_apis',5582,2048,2048 }
}
& pwsh -NoProfile -File "$PSScriptRoot/setup.ps1" -Emulator $name
if ($LASTEXITCODE) { throw "Cannot prepare $name" }
$userDir = Join-Path $android 'moi-user'
$avds = Join-Path $android 'avd'
$avd = Join-Path $avds "$name.avd"
$null = [IO.Directory]::CreateDirectory($userDir)
$null = [IO.Directory]::CreateDirectory($avd)
if (![IO.File]::Exists("$avds/$name.ini")) {
    [IO.File]::WriteAllLines("$avds/$name.ini",[string[]]@('avd.ini.encoding=UTF-8',"path=$avd","target=android-$api"))
}
if (![IO.File]::Exists("$avd/config.ini")) {
    $config = @"
AvdId=$name
avd.ini.displayname=$name
abi.type=x86_64
hw.cpu.arch=x86_64
hw.cpu.ncore=2
hw.ramSize=$memory
hw.lcd.height=1280
hw.lcd.width=720
hw.lcd.density=320
hw.keyboard=yes
hw.accelerometer=yes
hw.gpu.enabled=yes
hw.gpu.mode=swiftshader
hw.camera.back=none
hw.camera.front=none
hw.audioInput=no
hw.mainKeys=no
image.sysdir.1=system-images/android-$api/$tag/x86_64/
tag.id=$tag
disk.dataPartition.size=${disk}M
showDeviceFrame=no
vm.heapSize=256
"@
    [IO.File]::WriteAllText("$avd/config.ini",$config + [char]10)
}
"$name uses emulator-$port"
if ($PrepareOnly) { return }
$env:ANDROID_AVD_HOME = $avds
$env:ANDROID_USER_HOME = $env:ANDROID_EMULATOR_HOME = $userDir
$env:ANDROID_HOME = $env:ANDROID_SDK_ROOT = $android
$options = @('-avd',$name,'-port',$port,'-no-audio','-no-snapshot','-gpu','swiftshader','-no-boot-anim','-no-metrics')
if ($Headless) { $options += '-no-window' }
& "$android/emulator/emulator.exe" @options
exit $LASTEXITCODE
