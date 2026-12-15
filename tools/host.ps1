# Shared by the SDK installer and build CLI.
function Get-MoiHostProfile {
    $arch = [Runtime.InteropServices.RuntimeInformation]::ProcessArchitecture.ToString().ToLowerInvariant()
    if ($IsWindows -and $arch -eq 'x64') { return @{system='windows'; machine='ta6nt'} }
    if ($IsLinux -and $arch -eq 'x64') { return @{system='linux'; machine='ta6le'} }
    if ($IsMacOS -and $arch -in 'arm64','x64') {
        return @{system="macos-$arch"; machine=$(if ($arch -eq 'arm64') {'tarm64osx'} else {'ta6osx'})}
    }
    throw "Unsupported build host. Use Windows x64, Linux x64 or macOS x64/arm64."
}

function Get-MoiPackages($system, $emulator, $profile = 'all') {
    $packages = Get-Content "$PSScriptRoot/packages.json" -Raw | ConvertFrom-Json
    foreach ($package in $packages) {
        if ($package.system -and $package.system -notin $system,$system.Split('-')[0]) { continue }
        if ($emulator) {
            if ($package.group -notin 'emulator',$emulator) { continue }
        } elseif ($profile -in 'linux','macos') {
            if ($package.path -notin 'csv10.4.1',"SDL3-3.4.22-$profile",'SDL3_image-3.4.10','sqlite-amalgamation-3550000') { continue }
        } elseif ($package.group) { continue }
        elseif ($profile -eq 'host' -and $package.path -ne 'csv10.4.1') { continue }
        elseif ($profile -eq 'shaders' -and !$package.path.StartsWith('android/ndk/')) { continue }
        elseif ($profile -eq 'windows' -and $package.path -notin 'csv10.4.1','SDL3-3.4.22',
                'SDL3_image-3.4.10','sqlite-amalgamation-3550000','android/cmake/3.22.1') { continue }
        $package
    }
}
