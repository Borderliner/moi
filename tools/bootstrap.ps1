# Windows source installation only. Release SDKs ship the compiler and host DLL.
$ErrorActionPreference = 'Stop'
$sdk = $env:MOI_SDK
$chez = "$sdk/csv10.4.1"
if (!(Test-Path -LiteralPath $chez)) {
    $source = (Get-Content "$PSScriptRoot/packages.json" -Raw | ConvertFrom-Json) | Where-Object path -eq csv10.4.1
    $cache = "$sdk/moi-cache"
    $null = [IO.Directory]::CreateDirectory($cache)
    $archive = "$cache/csv10.4.1.tar.gz"
    if (!(Test-Path -LiteralPath $archive)) {
        & curl.exe -fsSL --retry 3 $source.url -o $archive
        if ($LASTEXITCODE) { throw 'Cannot download Chez' }
    }
    # The source launcher runs under Windows PowerShell, including on hosts
    # where a parent shell has supplied a different module search path.
    $stream = [IO.File]::OpenRead($archive)
    $hash = [Security.Cryptography.SHA256]::Create()
    try { $actual = [BitConverter]::ToString($hash.ComputeHash($stream)).Replace('-', '') }
    finally { $stream.Dispose(); $hash.Dispose() }
    if ($actual -ne $source.sha) { throw 'Bad Chez checksum' }
    & tar.exe -xf $archive -C $sdk
    if ($LASTEXITCODE) { throw 'Cannot extract Chez' }
}
Push-Location -LiteralPath $chez
try {
    if (!(Test-Path -LiteralPath 'ta6nt/bin/ta6nt/scheme.exe')) {
        & cmd.exe /d /c 'build.bat ta6nt /only'
        if ($LASTEXITCODE) { throw 'Install Visual Studio with Desktop development with C++' }
    }
    $env:MOI_BRIDGE_SOURCE = "$PSScriptRoot\cli\host.c"
    & cmd.exe /d /c 'call c\vs.bat x86_amd64 >nul && cd ta6nt\bin\ta6nt && cl /nologo /O2 /LD /I..\..\..\zlib "%MOI_BRIDGE_SOURCE%" ..\..\..\zlib\adler32.c ..\..\..\zlib\crc32.c ..\..\..\zlib\deflate.c ..\..\..\zlib\inflate.c ..\..\..\zlib\inftrees.c ..\..\..\zlib\inffast.c ..\..\..\zlib\trees.c ..\..\..\zlib\zutil.c bcrypt.lib /Fe:moi-host-3.dll'
    if ($LASTEXITCODE) { throw 'Cannot build moi host adapter' }
} finally { Pop-Location }
