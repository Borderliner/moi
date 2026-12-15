# Project paths are relative to moi.json. Read configuration as data only.
function Get-MoiPinnedSdk($path) {
    if (!$path) { return }
    $dir = [IO.Path]::GetFullPath($path,$PWD.Path)
    if ([IO.File]::Exists($dir)) { $dir = [IO.Path]::GetDirectoryName($dir) }
    $pin = "$dir/.moi-version"
    if (![IO.File]::Exists($pin)) { return }
    $version = [IO.File]::ReadAllText($pin).Trim()
    if ($version -notmatch '^(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\z') {
        throw "Expected one stable SDK version in $pin"
    }
    $current = (Get-MoiSdkVersion).ToString()
    if ($version -eq $current) { return }
    $installed = "$sdk/moi/$version"
    if ([IO.File]::Exists("$root/.source-sha256") -and [IO.File]::Exists("$installed/.source-sha256") -and
        [IO.File]::Exists("$installed/tools/moi.ps1") -and [IO.File]::Exists("$installed/android/app/build.gradle") -and
        [IO.File]::ReadAllText("$installed/android/app/build.gradle").Contains("versionName '$version'")) {
        return "$installed/tools/moi.ps1"
    }
    throw "$pin requires moi $version, running $current. Set MOI_VERSION=$version and rerun the installer, or use the matching checkout."
}

function Test-MoiIdentity($name, $id) {
    if ($name -isnot [string] -or [string]::IsNullOrWhiteSpace($name) -or
        $name -match '[\x00-\x1f]' -or $name -match '^\s*[@?]') {
        throw 'Use a nonempty, single-line app name that does not start with @ or ?.'
    }
    if ($id -isnot [string] -or $id -cnotmatch '^[A-Za-z][A-Za-z0-9_]*(\.[A-Za-z][A-Za-z0-9_]*)+\z') {
        throw 'Use a dotted Android application ID such as com.example.counter.'
    }
}

function New-MoiProject($directory, $name, $id) {
    if (Test-Path -LiteralPath $directory) { throw "Already exists, leaving it untouched. $directory" }
    if (!$name) { $name = Split-Path $directory -Leaf }
    if (!$id) {
        $slug = $name.ToLowerInvariant() -replace '[^a-z0-9]', ''
        if (!$slug) { throw 'Supply -Id for a name without ASCII letters or numbers.' }
        $id = "org.example.app$slug"
    }
    Test-MoiIdentity $name $id
    $config = [ordered]@{name=$name; id=$id; version='0.1.0'; versionCode=1; androidIcon='icon.png'; windowsIcon='icon.ico'}
    $null = [IO.Directory]::CreateDirectory((Split-Path $directory))
    Copy-Item -LiteralPath "$PSScriptRoot/starter" -Destination $directory -Recurse
    $null = [IO.Directory]::CreateDirectory("$directory/assets")
    foreach ($ext in 'png','ico') {
        [IO.File]::Copy("$root/assets/moi.$ext", "$directory/icon.$ext", $false)
    }
    [IO.File]::WriteAllText("$directory/moi.json", ($config | ConvertTo-Json) + [char]10)
    "Created $directory ($id)"
    "$cli test `"$directory`""
    if ($IsLinux) { "$cli run `"$directory`" -Target linux" }
    elseif ($IsMacOS) { "$cli run `"$directory`" -Target macos" }
    elseif ($IsWindows) { "$cli run `"$directory`" -Target windows" }
    else { "$cli build `"$directory`"" }
}

function Test-MoiVersion($version) {
    $core = '(?:0|[1-9][0-9]*)'
    $part = "(?:$core|[0-9]*[A-Za-z-][A-Za-z0-9-]*)"
    $pattern = "^$core\.$core\.$core(?:-$part(?:\.$part)*)?(?:\+[A-Za-z0-9-]+(?:\.[A-Za-z0-9-]+)*)?\z"
    if ($version -isnot [string] -or $version -cnotmatch $pattern) {
        throw 'Use a SemVer version such as 1.2.0 or 1.2.0-rc.1.'
    }
}

function Test-MoiExecutable($name) {
    if ($name -isnot [string] -or $name -cnotmatch '^[A-Za-z0-9][A-Za-z0-9_-]{0,62}\z' -or
        $name -match '^(CON|PRN|AUX|NUL|COM[1-9]|LPT[1-9])$') {
        throw 'Use a Windows executable base name like MyApp, without .exe or a directory.'
    }
}

function Test-MoiVersionSettings($config) {
    if ($config.Contains('version')) { Test-MoiVersion $config.version }
    if ($config.Contains('versionCode') -and
        (($config.versionCode -isnot [long] -and $config.versionCode -isnot [int]) -or
         $config.versionCode -lt 1 -or $config.versionCode -gt 2100000000)) {
        throw 'versionCode must be an integer from 1 to 2100000000.'
    }
}

function Read-MoiProject($directory) {
    $file = Join-Path $directory 'moi.json'
    if (!(Test-Path -LiteralPath $file -PathType Leaf)) { throw "Missing $file" }
    $config = Get-Content -LiteralPath $file -Raw | ConvertFrom-Json -AsHashtable
    if ($config -isnot [Collections.IDictionary]) { throw "Expected a JSON object in $file" }
    foreach ($key in $config.Keys) {
        if ($key -cnotin 'name','id','androidIcon','windowsIcon','macosIcon','renderer','linkScheme','version','versionCode','executable','dependencies','androidReleaseExclude') { throw "Unknown setting '$key' in $file" }
    }
    if ($config.Contains('androidReleaseExclude')) {
        if ($config.androidReleaseExclude -isnot [array]) { throw 'androidReleaseExclude must be an array of asset patterns.' }
        foreach ($pattern in $config.androidReleaseExclude) {
            if ($pattern -isnot [string] -or !$pattern) { throw 'Expected a nonempty asset pattern.' }
            $null = [WildcardPattern]::new($pattern).IsMatch('')
        }
    }
    if ($config.Contains('renderer') -and ($config.renderer -isnot [string] -or
            $config.renderer -cnotin 'default','gpu','software')) {
        throw 'renderer must be default, gpu or software.'
    }
    if ($config.Contains('linkScheme') -and ($config.linkScheme -isnot [string] -or
            $config.linkScheme -cnotmatch '^[a-z][a-z0-9+.-]{1,62}\z' -or
            $config.linkScheme -in 'http','https','file','content','intent','javascript','data')) {
        throw 'linkScheme must be a lowercase custom URI scheme, such as moi-notes.'
    }
    Test-MoiIdentity $config.name $config.id
    Test-MoiVersionSettings $config
    if ($config.Contains('executable')) { Test-MoiExecutable $config.executable }
    foreach ($key in 'androidIcon','windowsIcon','macosIcon') {
        if (!$config.Contains($key)) { continue }
        $ext = if ($key -ne 'windowsIcon') { '.png' } else { '.ico' }
        $path = $config[$key]
        if ($path -isnot [string] -or [IO.Path]::GetExtension($path) -ne $ext) {
            throw "$key must name a $ext file"
        }
        $icon = [IO.Path]::GetFullPath($path, $directory)
        if (!(Test-Path -LiteralPath $icon -PathType Leaf)) { throw "Missing $key file $icon" }
        $config[$key] = $icon
    }
    return $config
}

function Write-MoiWindowsResources($config, $directory) {
    $null = [IO.Directory]::CreateDirectory($directory)
    $icon = if ($config.windowsIcon) { $config.windowsIcon } else { "$root/assets/moi.ico" }
    $dest = "$directory/moi.ico"
    if (!(Test-Path -LiteralPath $dest) -or
        (Get-FileHash -LiteralPath $dest).Hash -ne (Get-FileHash -LiteralPath $icon).Hash) {
        [IO.File]::Copy($icon, $dest, $true)
        [IO.File]::SetLastWriteTimeUtc($dest, [DateTime]::UtcNow)
    }
    Write-MoiDesktopTitle $config $directory
}

function Write-MoiDesktopTitle($config, $directory) {
    $null = [IO.Directory]::CreateDirectory($directory)
    # Keep arbitrary UTF-8 titles out of the CMake and compiler command lines.
    $bytes = [Text.Encoding]::UTF8.GetBytes($config.name)
    $encoded = ($bytes | ForEach-Object { '\x{0:x2}' -f $_ }) -join ''
    $header = '#define MOI_TITLE "' + $encoded + '"' + [char]10
    $file = "$directory/moi-title.h"
    if (!(Test-Path -LiteralPath $file) -or [IO.File]::ReadAllText($file) -cne $header) {
        [IO.File]::WriteAllText($file, $header)
    }
}

function Write-MoiAndroidResources($config, $directory) {
    $null = [IO.Directory]::CreateDirectory("$directory/res/mipmap")
    if ($config.androidIcon) {
        [IO.File]::Copy($config.androidIcon, "$directory/res/mipmap/moi_project.png", $true)
    }
    # Stable property order across pwsh processes keeps Gradle's content key stable.
    $metadata = [ordered]@{ id=$config.id; name=$config.name; customIcon=[bool]$config.androidIcon; renderer=$config.renderer }
    if ($config.version) { $metadata.version = $config.version }
    if ($config.versionCode) { $metadata.versionCode = $config.versionCode }
    if ($config.linkScheme) {
        $metadata.linkScheme = $config.linkScheme
        $base = [IO.File]::ReadAllText("$root/android/app/src/main/AndroidManifest.xml")
        $filter = @"
            <intent-filter>
                <action android:name="android.intent.action.VIEW" />
                <category android:name="android.intent.category.DEFAULT" />
                <category android:name="android.intent.category.BROWSABLE" />
                <data android:scheme="$($config.linkScheme)" />
            </intent-filter>
"@
        [IO.File]::WriteAllText("$directory/AndroidManifest.xml",
            $base.Replace("        </activity>", "$filter`n        </activity>"))
    }
    [IO.File]::WriteAllText("$directory/app.json", ($metadata | ConvertTo-Json))
}
