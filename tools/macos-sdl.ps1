# Compile a static SDL for the same architecture as the native Chez host.
#Requires -Version 7.4
$ErrorActionPreference = 'Stop'
$PSNativeCommandUseErrorActionPreference = $true
if (!$IsMacOS) { throw 'Build macOS applications on a Mac.' }
. "$PSScriptRoot/host.ps1"
$profile = Get-MoiHostProfile
$sdk = if ($env:MOI_SDK) { $env:MOI_SDK } else { "$HOME/.moi/sdk" }
$prefix = "$sdk/$($profile.system)/SDL3-3.4.22"
if ([IO.File]::Exists("$prefix/lib/cmake/SDL3/SDL3Config.cmake")) { return }
$arch = if ($profile.system -eq 'macos-arm64') { 'arm64' } else { 'x86_64' }
& cmake -S "$sdk/SDL3-3.4.22-macos" -B "$prefix/build" -G Ninja '-DCMAKE_BUILD_TYPE=Release' `
    "-DCMAKE_INSTALL_PREFIX=$prefix" '-DCMAKE_INSTALL_LIBDIR=lib' "-DCMAKE_OSX_ARCHITECTURES=$arch" `
    '-DSDL_STATIC=ON' '-DSDL_SHARED=OFF' '-DSDL_TEST_LIBRARY=OFF' '-DSDL_TESTS=OFF'
& cmake --build "$prefix/build"
& cmake --install "$prefix/build"
