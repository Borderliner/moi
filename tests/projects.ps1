#Requires -Version 7.0
# Build from a path with spaces. Leave demo builds to the following suites.
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot
$work = Join-Path $root 'build/checks'
$sdk = if ($env:MOI_SDK) { $env:MOI_SDK } else { "$HOME/.moi/sdk" }
$aapt = "$sdk/android/build-tools/35.0.0/aapt2.exe"
$project = Join-Path $work ("Starter " + [guid]::NewGuid().ToString('N'))

function Invoke-MoiCheck {
    & "$root/moi.ps1" @args
    if ($LASTEXITCODE) { throw "Failed moi command $args" }
}

try {
    Invoke-MoiCheck new $project -Name 'Taps & Time' -Id com.example.counter
    foreach ($path in 'main.moi','app/model.moi','tests/model.moi') {
        if (!(Test-Path -LiteralPath "$project/$path")) { throw "Missing $path" }
    }
    Invoke-MoiCheck fmt $project --check
    $starter = [IO.File]::ReadAllText("$project/main.moi")
    foreach ($form in '(prefix (moi ui) ui/)', '(prefix (moi container) container/)', '(ui/button ', '(container/run ') {
        if (!$starter.Contains($form)) { throw "Missing application convention $form" }
    }
    foreach ($extension in 'moi','ss','scm','sps') {
        $script = "$project/Sketch.$extension"
        Invoke-MoiCheck new $script
        $template = if ($extension -eq 'moi') { 'examples/minimal.moi' } else { 'tools/templates/minimal.ss' }
        if ((Get-FileHash $script).Hash -ne (Get-FileHash "$root/$template").Hash) {
            throw "Incorrect single-file template for .$extension"
        }
        Invoke-MoiCheck check $script
    }
    $file = "$project/moi.json"
    $original = Get-Content -LiteralPath $file -Raw
    . "$root/tools/project.ps1"
    $cfg = Read-MoiProject $project
    if ($cfg.version -cne '0.1.0' -or $cfg.versionCode -ne 1) { throw 'Incorrect starter version' }
    foreach ($bad in '1','1.2','01.1.1','0.2.0-01','1.1.1+','1.0.0-rc..4',7) {
        try { Test-MoiVersion $bad } catch { continue }
        throw "Accepted invalid version $bad"
    }
    foreach ($bad in '1',0,1.5,2100000001) {
        try { Test-MoiVersionSettings @{versionCode=$bad} } catch { continue }
        throw "Accepted invalid versionCode $bad"
    }
    $original = $original.Replace('0.1.0','2.3.4-rc.2+test.1')
    [IO.File]::WriteAllText($file, $original)
    & "$root/moi.ps1" new $project *> $null
    if (!$LASTEXITCODE -or (Get-Content -LiteralPath $file -Raw) -cne $original) {
        throw 'Overwrote an existing project'
    }
    $original.Replace('com.example.counter', 'not-an-id') | Set-Content -LiteralPath $file
    & "$root/moi.ps1" check $project *> $null
    if (!$LASTEXITCODE) { throw 'Accepted an invalid app ID' }
    [IO.File]::WriteAllText($file, $original)
    Invoke-MoiCheck test $project
    Invoke-MoiCheck check $project
    $null = [IO.Directory]::CreateDirectory("$project/assets/art")
    Copy-Item -LiteralPath "$project/icon.png" -Destination "$project/assets/art/robot.png"
    Invoke-MoiCheck build $project -Target windows
    $zip = [IO.Compression.ZipFile]::OpenRead("$root/build/moi-windows-x64.zip")
    try {
        if (!$zip.GetEntry('content/art/robot.png')) { throw 'Missing Windows project image' }
    } finally { $zip.Dispose() }
    $exe = "$root/build/windows/native/moi.exe"
    if (![Text.Encoding]::UTF8.GetString([IO.File]::ReadAllBytes($exe)).Contains('Taps & Time')) {
        throw 'Wrong Windows title'
    }
    Push-Location -LiteralPath $project
    try {
        $env:SDL_VIDEODRIVER = 'dummy'
        $env:SDL_RENDER_DRIVER = 'software'
        & $exe --smoke
        if ($LASTEXITCODE -or !(Test-Path frame-2.png)) { throw 'Windows starter failed' }
    } finally { Pop-Location }

    Invoke-MoiCheck build "$project/main.moi" -Target x86_64
    $manifest = & $aapt dump xmltree "$root/build/moi-x86_64.apk" --file AndroidManifest.xml
    if ($LASTEXITCODE -or $manifest -match 'android.intent.action.VIEW') {
        throw 'A default project registered for deep links'
    }
    $metadata = & $aapt dump badging "$root/build/moi-x86_64.apk"
    if ($LASTEXITCODE -or $metadata[0] -notlike "*name='com.example.counter'*" -or
        $metadata[0] -notlike "*versionCode='1' versionName='2.3.4-rc.2+test.1'*" -or
        $metadata -notcontains "application-label:'Taps & Time'" -or
        !($metadata -match 'application-icon-.*moi_project.png') -or
        !($metadata -match "launchable-activity: name='org.moi.scheme.MoiActivity'")) {
        throw 'Incorrect starter APK metadata'
    }
    if (Get-ChildItem -LiteralPath $project -Recurse -File -Include '*.so','*.wpo') {
        throw 'Compiler outputs leaked into project'
    }
    'PASS project generation, model tests, configuration and packaging'
} finally {
    if (Test-Path -LiteralPath $project) {
        $actual = (Resolve-Path -LiteralPath $project).Path
        if ((Split-Path $actual) -eq $work -and (Split-Path $actual -Leaf) -match '^Starter [a-f0-9]{32}$') {
            Remove-Item -LiteralPath $actual -Recurse -Force
        }
    }
}
