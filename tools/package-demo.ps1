# Internal distribution check. Run from a fresh PowerShell process on Windows.
# Stage the mascot as a project so it takes the production path on both hosts.
#Requires -Version 7.0
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot
Set-Location $root
$sdk = if ($env:MOI_SDK) { $env:MOI_SDK } else { Join-Path $HOME '.moi/sdk' }
$env:JAVA_HOME = Join-Path $sdk 'jdk17.0.21_1'
$env:ANDROID_HOME = $env:ANDROID_SDK_ROOT = Join-Path $sdk 'android'
$env:GRADLE_USER_HOME = Join-Path $sdk 'gradle-home'
$tools = Join-Path $env:ANDROID_HOME 'build-tools/35.0.0'
$out = 'build/distribution'
$null = [IO.Directory]::CreateDirectory($out)
. "$root/tools/clean.ps1"
Invoke-MoiScratch {
    param($project)
    $null = [IO.Directory]::CreateDirectory("$project/assets")
    Copy-Item examples/hello.moi "$project/main.moi"
    Copy-Item examples/demo "$project/demo" -Recurse
    Copy-Item assets/moi.png "$project/assets/moi.png"
    $gradleConfig = Get-Content android/app/build.gradle -Raw
    $version = [regex]::Match($gradleConfig, "versionName '([^']+)'").Groups[1].Value
    $code = [int][regex]::Match($gradleConfig, 'versionCode (\d+)').Groups[1].Value
    $id = 'org.moi.scheme'
    @{name='moi'; id=$id; executable='moi'; version=$version; versionCode=$code} |
        ConvertTo-Json | Set-Content "$project/moi.json"

    function Build-Mascot($target) {
        & pwsh -NoProfile -File tools/moi.ps1 build $project -Target $target -Release
        if ($LASTEXITCODE) { throw "Production build failed for $target" }
    }
    function Test-MascotAssets($file, $target, $prefix) {
        $zip = [IO.Compression.ZipFile]::OpenRead((Resolve-Path $file))
        $folder = if ($target -eq 'windows') { 'native' } else { 'assets' }
        try {
            foreach ($asset in 'app.boot','petite.boot','NOTICES.txt','content/moi.png') {
                $entry = $zip.GetEntry("$prefix$asset")
                if (!$entry.Length) { throw "Missing $asset for $target" }
                $stream = $entry.Open()
                try {
                    if ((Get-FileHash -InputStream $stream).Hash -ne (Get-FileHash "build/release-$target/$folder/$asset").Hash) {
                        throw "Stale $asset for $target"
                    }
                } finally { $stream.Dispose() }
            }
        } finally { $zip.Dispose() }
    }

    # A developer's private project signing settings must never sign the demo.
    $env:MOI_KEY_ALIAS = $env:MOI_KEYSTORE = $env:MOI_STORE_PASSWORD = $env:MOI_KEY_PASSWORD = $null
    Build-Mascot windows
    $windows = "build/release/$id/moi-$version-windows-x64.zip"
    Test-MascotAssets $windows windows ''
    # Keep a distribution copy independent of the next desktop build.
    Copy-Item $windows "$out/moi-windows-x64.zip" -Force
    Copy-Item $windows "build/moi-windows-x64.zip" -Force

    # Retain the demo's Gradle debug certificate across upgrades. Ask Gradle to
    # initialize its standard test key on a fresh machine, without building an APK.
    $userHome = if ($env:ANDROID_USER_HOME) { $env:ANDROID_USER_HOME } else { "$HOME/.android" }
    $store = Join-Path $userHome 'debug.keystore'
    if (!(Test-Path -LiteralPath $store)) {
        $gradle = Join-Path $sdk 'gradle-8.11.1/bin/gradle.bat'
        if (!(Test-Path $gradle)) { $gradle = 'android/gradlew.bat' }
        & $gradle -p android :app:validateSigningDebug --console=plain
        if ($LASTEXITCODE -or !(Test-Path -LiteralPath $store)) { throw 'Cannot initialize the Android demo key' }
    }
    try {
        $env:MOI_KEYSTORE = (Resolve-Path -LiteralPath $store).Path
        $env:MOI_KEY_ALIAS = 'androiddebugkey'
        $env:MOI_STORE_PASSWORD = 'android'
        & "$env:JAVA_HOME/bin/keytool" -exportcert -alias $env:MOI_KEY_ALIAS -keystore $store -storepass:env MOI_STORE_PASSWORD -file "$project/demo.der"
        if ($LASTEXITCODE) { throw 'Cannot read Android demo certificate' }
        $digest = (Get-FileHash "$project/demo.der").Hash
        foreach ($abi in 'arm64-v8a','x86_64') {
            Build-Mascot $abi
            $file = "build/release/$id/$id-$version-$abi.apk"
            Test-MascotAssets $file $abi 'assets/'
            $cert = & "$tools/apksigner.bat" verify --print-certs $file
            if ($LASTEXITCODE -or !($cert -match "certificate SHA-256 digest: $digest")) {
                throw "Unexpected demo certificate for $abi"
            }
            Copy-Item $file "$out/moi-$abi.apk" -Force
        }
    } finally {
        $env:MOI_KEY_ALIAS = $env:MOI_KEYSTORE = $env:MOI_STORE_PASSWORD = $null
    }
    pwsh -NoProfile -File tests/apks.ps1 -ApkDir $out
    if ($LASTEXITCODE) { throw 'Distribution APK checks failed' }
}
