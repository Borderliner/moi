if ($args[0] -eq 'lsp') {
    & "$PSScriptRoot/tools/moi.ps1" @args
    exit $LASTEXITCODE
}
# Keep SDK and Visual Studio environment changes inside the build process.
& pwsh -NoLogo -NoProfile -File "$PSScriptRoot/tools/moi.ps1" @args
exit $LASTEXITCODE
