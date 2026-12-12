# Keep SDK and Visual Studio environment changes inside the build process.
& pwsh -NoLogo -NoProfile -File "$PSScriptRoot/tools/moi.ps1" @args
exit $LASTEXITCODE
