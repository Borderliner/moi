#Requires -Version 7.4
param([ValidateSet('arm64-v8a','x86_64')][string]$Target='arm64-v8a', [string]$Serial)
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot
$token = [guid]::NewGuid().ToString('N')
$id = "org.moi.production.t$token"
$project = "$root/build/checks/release-$token"
$sdk = if ($env:MOI_SDK) { $env:MOI_SDK } else { "$HOME/.moi/sdk" }
$env:JAVA_HOME = "$sdk/jdk17.0.21_1"
if ($IsMacOS) { $env:JAVA_HOME += '/Contents/Home' }
$android = "$sdk/android"
$signer = "$android/build-tools/35.0.0/apksigner"
if ($IsWindows) { $signer += '.bat' }
$keytool = "$env:JAVA_HOME/bin/keytool"
$base = "$root/build/release/$id/$id-2.0.3-$Target"
$env:MOI_KEY_ALIAS = $env:MOI_KEYSTORE = $env:MOI_STORE_PASSWORD = $env:MOI_KEY_PASSWORD = $null
function Invoke-TestBuild {
    & "$root/moi.ps1" @args
    if ($LASTEXITCODE) { throw "Unexpected failure building $args" }
}
function Test-Archive([string]$file, [string]$prefix) {
    $z = [IO.Compression.ZipFile]::OpenRead($file)
    try {
        $names = $z.Entries.FullName
        if (!$z.GetEntry("${prefix}assets/app.boot") -or !$z.GetEntry("${prefix}lib/$Target/libmain.so") -or
            ($names -match '(initial\.so|scheme\.boot|\.jks|\.p12|moi\.json|\.moi|\.sls)$')) {
            throw "Unexpected release content in $file"
        }
        if (!$prefix) {
            foreach ($asset in 'assets/app.boot','assets/petite.boot') {
                $entry = $z.GetEntry($asset)
                if (!$entry.Length -or $entry.Length -ne $entry.CompressedLength) {
                    throw "Expected a stored Chez boot image in $file ($asset)"
                }
            }
        }
    } finally { $z.Dispose() }
}
Invoke-TestBuild new $project -Name 'First App' -Id $id
$app = Get-Content "$project/moi.json" -Raw | ConvertFrom-Json -AsHashtable
$app.version = '2.0.3'
$app.versionCode = 116
$app | ConvertTo-Json | Set-Content "$project/moi.json"
Invoke-TestBuild build $project --release --target $Target
if (!(Test-Path -LiteralPath "$base-unsigned.apk")) { throw 'Unsigned build missing' }
& $signer verify "$base-unsigned.apk" *> $null
if (!$LASTEXITCODE) { throw 'A key was used without asking' }
$env:MOI_KEY_ALIAS = 'test'
& "$root/moi.ps1" build $project --release --target $Target *> $null
if (!$LASTEXITCODE) { throw 'Accepted incomplete signing options' }
$env:MOI_KEYSTORE = "$project/temporary.p12"
$env:MOI_STORE_PASSWORD = [guid]::NewGuid().ToString('N')
try {
    & $keytool -genkeypair -keyalg RSA -keysize 2048 -alias test -dname 'CN=Temporary' -validity 2 -keystore $env:MOI_KEYSTORE -storepass:env MOI_STORE_PASSWORD
    if ($LASTEXITCODE) { throw 'Cannot generate temporary application key' }
    & $keytool -exportcert -alias test -keystore $env:MOI_KEYSTORE -storepass:env MOI_STORE_PASSWORD -file "$project/cert.der"
    if ($LASTEXITCODE) { throw 'Cannot read test certificate' }
    $digest = (Get-FileHash "$project/cert.der").Hash
    # Same task graph and CLI flags, but changed external configuration.
    $app.versionCode = 117
    $app | ConvertTo-Json | Set-Content "$project/moi.json"
    Invoke-TestBuild build $project --release --target $Target
    $badging = & "$android/build-tools/35.0.0/aapt" dump badging "$base.apk"
    if ($LASTEXITCODE -or $badging[0] -notlike "*name='$id' versionCode='117'*") {
        throw 'Stale package metadata after a versionCode change'
    }
    $info = & $signer verify --print-certs "$base.apk"
    if ($LASTEXITCODE -or !($info -match $digest)) { throw 'Wrong APK certificate' }
    Test-Archive "$base.apk" ''
    Invoke-TestBuild package $project --format aab --target $Target
    Test-Archive "$base.aab" 'base/'
    $cert = & $keytool -printcert -jarfile "$base.aab"
    if ($LASTEXITCODE -or !(($cert -join '').Replace(':','') -match $digest)) { throw 'Wrong AAB certificate' }
    if (!(Test-Path "$base-symbols.zip")) { throw 'Missing symbols' }
} finally {
    if (Test-Path -LiteralPath "$project/temporary.p12") { Remove-Item -LiteralPath "$project/temporary.p12" }
    $env:MOI_KEY_ALIAS = $env:MOI_KEYSTORE = $env:MOI_STORE_PASSWORD = $null
}
if ($Serial) {
    $adb = "$android/platform-tools/adb"
    function Invoke-Emulator {
        & $adb -s $Serial @args
        if ($LASTEXITCODE) { throw "Emulator failed $args" }
    }
    if ($Serial -notmatch '^emulator-\d+$' -or
        (Invoke-Emulator emu avd name | Select-Object -First 1).Trim() -ne 'moi16k') {
        throw 'Use the dedicated moi16k emulator'
    }
    Invoke-Emulator install "$base.apk"
    try {
        $null = Invoke-Emulator shell am start -W -n "$id/org.moi.scheme.MoiActivity"
        $appPid = (Invoke-Emulator shell pidof $id).Trim()
        $deadline = (Get-Date).AddSeconds(30)
        do {
            Start-Sleep -Milliseconds 400
            $lines = Invoke-Emulator logcat -d "--pid=$appPid"
        } until ($lines -match 'moi: first frame' -or (Get-Date) -ge $deadline)
        if (!($lines -match 'moi: first frame')) { throw 'Release failed to draw' }
    } finally { Invoke-Emulator uninstall $id }
}
"PASS $Target unsigned and app-signed release, APK, AAB, version and native symbols in $base"
