# Read secrets only from the caller's environment. Keep them out of the
# Scheme compiler, Gradle and the command line. This CLI runs in a child pwsh.
function Get-MoiSigning {
    $signing = @{}
    foreach ($key in 'MOI_KEYSTORE','MOI_KEY_ALIAS','MOI_STORE_PASSWORD','MOI_KEY_PASSWORD') {
        $value = [Environment]::GetEnvironmentVariable($key)
        if ($value) { $signing[$key] = $value }
        [Environment]::SetEnvironmentVariable($key, $null)
    }
    if (!$signing.Count) { return }
    if (!$signing.MOI_KEYSTORE -or !$signing.MOI_KEY_ALIAS -or !$signing.MOI_STORE_PASSWORD) {
        throw 'Supply MOI_KEYSTORE, MOI_KEY_ALIAS and MOI_STORE_PASSWORD together.'
    }
    if (![IO.Path]::IsPathFullyQualified($signing.MOI_KEYSTORE) -or
        !(Test-Path -LiteralPath $signing.MOI_KEYSTORE -PathType Leaf)) {
        throw 'Set MOI_KEYSTORE to the absolute path of your app key store.'
    }
    if (!$signing.MOI_KEY_PASSWORD) { $signing.MOI_KEY_PASSWORD = $signing.MOI_STORE_PASSWORD }
    return $signing
}

function Invoke-MoiSigning($file, $signing, [bool]$bundle) {
    $env:MOI_STORE_PASSWORD = $signing.MOI_STORE_PASSWORD
    $env:MOI_KEY_PASSWORD = $signing.MOI_KEY_PASSWORD
    try {
        if ($bundle) {
            $signed = "$work/signed.aab"
            $signer = "$env:JAVA_HOME/bin/jarsigner$exeSuffix"
            Invoke-MoiTool $signer -keystore $signing.MOI_KEYSTORE '-storepass:env' MOI_STORE_PASSWORD '-keypass:env' MOI_KEY_PASSWORD -signedjar $signed $file $signing.MOI_KEY_ALIAS
        } else {
            $signed = "$work/signed.apk"
            Invoke-MoiTool "$tools/apksigner$batSuffix" sign --ks $signing.MOI_KEYSTORE --ks-key-alias $signing.MOI_KEY_ALIAS --ks-pass env:MOI_STORE_PASSWORD --key-pass env:MOI_KEY_PASSWORD --v4-signing-enabled false --out $signed $file
        }
    } finally { $env:MOI_STORE_PASSWORD = $env:MOI_KEY_PASSWORD = $null }
}

function Publish-MoiAndroidFile($file, [bool]$bundle) {
    $ext = if ($bundle) { 'aab' } else { 'apk' }
    $label = "$($config.id)-$appVersion-$buildTarget"
    if ($signing) {
        Invoke-MoiSigning $file $signing $bundle
        $file = "$work/signed.$ext"
        if ($bundle) {
            Invoke-MoiTool "$env:JAVA_HOME/bin/jarsigner$exeSuffix" -verify $file
            $archive = [IO.Compression.ZipFile]::OpenRead($file)
            try {
                if (!($archive.Entries.FullName -match '^META-INF/[^/]+\.(RSA|DSA|EC)$')) { throw 'No signing certificate in bundle' }
            } finally { $archive.Dispose() }
        } else { Invoke-MoiTool "$tools/apksigner$batSuffix" verify --print-certs $file }
    } else {
        $label += '-unsigned'
        Write-Warning 'Unsigned project release. Configure an application signing key before distribution.'
    }
    if (!$bundle) {
        Invoke-MoiTool "$tools/zipalign$exeSuffix" -c -P 16 4 $file
        $info = & "$tools/aapt2$exeSuffix" dump badging $file
        if ($LASTEXITCODE -or $info -contains 'application-debuggable' -or
            !$info[0].StartsWith("package: name='$($config.id)' versionCode='$($config.versionCode)' versionName='$appVersion'")) {
            throw 'Unexpected release APK metadata'
        }
        [IO.File]::Copy("$root/android/app/build/outputs/native-debug-symbols/release/native-debug-symbols.zip",
                        "$releaseDir/$label-symbols.zip", $true)
    }
    $destination = "$releaseDir/$label.$ext"
    [IO.File]::Copy($file, $destination, $true)
    "Built $destination"
}
