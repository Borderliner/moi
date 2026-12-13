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

function Get-MoiPackages($system, $emulator) {
    $packages = Get-Content "$PSScriptRoot/packages.json" -Raw | ConvertFrom-Json
    foreach ($package in $packages) {
        if ($package.system -and $package.system -notin $system,$system.Split('-')[0]) { continue }
        if ($emulator) {
            if ($package.group -notin 'emulator',$emulator) { continue }
        } elseif ($package.group) { continue }
        $package
    }
}
