# Internal release check. Run in a new PowerShell 7 process from any directory.
# Demo signing stays separate from the CLI release path for app projects.
#Requires -Version 7.0
$ErrorActionPreference = 'Stop'
Set-Location (Split-Path $PSScriptRoot)
$sdk = if ($env:MOI_SDK) { $env:MOI_SDK } else { Join-Path $HOME '.moi/sdk' }
$env:JAVA_HOME = Join-Path $sdk 'jdk17.0.21_1'
$env:ANDROID_HOME = $env:ANDROID_SDK_ROOT = Join-Path $sdk 'android'
$env:GRADLE_USER_HOME = Join-Path $sdk 'gradle-home'
$tools = Join-Path $env:ANDROID_HOME 'build-tools/35.0.0'
$gradle = Join-Path $sdk 'gradle-8.11.1/bin/gradle.bat'
if (!(Test-Path $gradle)) { $gradle = 'android/gradlew.bat' }

function Get-MoiSigner($apk, [bool]$debuggable) {
    $info = & "$tools/aapt2.exe" dump badging $apk
    if ($LASTEXITCODE -or ($info -contains 'application-debuggable') -ne $debuggable) {
        throw "Unexpected debugger setting in $apk"
    }
    $cert = & "$tools/apksigner.bat" verify --print-certs $apk
    $digest = [regex]::Match(($cert -join [char]10), '(?m)^Signer #1 certificate SHA-256 digest: ([0-9a-f]{64})')
    if ($LASTEXITCODE -or !$digest.Success) { throw "Cannot verify signer of $apk" }
    return $digest.Groups[1].Value
}

$out = 'build/distribution'
New-Item $out -ItemType Directory -Force | Out-Null
$signer = $null
foreach ($abi in 'arm64-v8a','x86_64') {
    # Refresh the Scheme assets for this ABI before packaging either variant.
    pwsh -NoProfile -File tools/moi.ps1 build -Target $abi
    if ($LASTEXITCODE) { throw "Development build failed for $abi" }
    $debug = Get-MoiSigner "build/moi-$abi.apk" $true
    if (!$signer) { $signer = $debug }
    & $gradle -p android "-Pabi=$abi" :app:assembleRelease --console=plain
    if ($LASTEXITCODE) { throw "Distribution build failed for $abi" }
    $apk = 'android/app/build/outputs/apk/release/app-release.apk'
    if ($debug -ne $signer -or (Get-MoiSigner $apk $false) -ne $signer) {
        throw "Demo signing keys differ for $abi"
    }
    $zip = [IO.Compression.ZipFile]::OpenRead((Resolve-Path $apk))
    try {
        foreach ($asset in 'app.boot','petite.boot','NOTICES.txt','content/moi.png') {
            $stream = $zip.GetEntry("assets/$asset").Open()
            try {
                if ((Get-FileHash -InputStream $stream).Hash -ne (Get-FileHash "build/$abi/assets/$asset").Hash) {
                    throw "Stale $asset in $abi distribution"
                }
            } finally { $stream.Dispose() }
        }
    } finally { $zip.Dispose() }
    Copy-Item $apk "$out/moi-$abi.apk" -Force
}
pwsh -NoProfile -File tests/apks.ps1 -ApkDir $out
if ($LASTEXITCODE) { throw 'Distribution APK checks failed' }
