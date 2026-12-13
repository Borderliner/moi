# Windows integration. Use -RequireGPU on a machine with a supported driver.
#Requires -Version 7.0
param([switch]$RequireGPU)
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot
$work = Join-Path $root "build/checks/render-$([guid]::NewGuid().ToString('N'))"
$null = [IO.Directory]::CreateDirectory("$work/assets/art")
Copy-Item "$root/assets/moi.png" "$work/assets/art/robot.png"
Copy-Item "$env:WINDIR/Fonts/arial.ttf" "$work/assets/test.ttf"
Copy-Item "$root/tests/viewport.ss" "$work/main.ss"
$project = @{name='Renderer'; id='org.moi.renderer'; renderer='bogus'}
$project | ConvertTo-Json | Set-Content "$work/moi.json"
& "$root/moi.ps1" check $work *> $null
if (!$LASTEXITCODE) { throw 'Accepted an unknown renderer.' }
$project.renderer = 'gpu'
$project | ConvertTo-Json | Set-Content "$work/moi.json"
& "$root/moi.ps1" build $work -Target windows
if ($LASTEXITCODE) { throw 'Renderer build failed.' }
Add-Type -AssemblyName System.Drawing
function Test-MoiRender($name, $choice, $expected, [switch]$Loss) {
    $dir = "$work/$name"
    $null = [IO.Directory]::CreateDirectory($dir)
    $env:MOI_RENDERER = $choice
    $flags = @('--smoke')
    if ($Loss) { $flags += '--device-lost' }
    # The first readback must use the requested width, including on SDL GPU.
    $env:MOI_TEST_WIDE = '1'
    $p = Start-Process "$root/build/windows/native/moi.exe" -WindowStyle Hidden -PassThru -WorkingDirectory $dir -ArgumentList $flags -RedirectStandardError "$dir/render.log"
    if (!$p.WaitForExit(30000)) { $p.Kill(); throw "Timed out on $name" }
    $log = Get-Content "$dir/render.log" -Raw
    if ($p.ExitCode -or $log -notmatch $expected -or $log -match 'Capture failed|Unhandled Scheme error') { throw $log }
    if ($RequireGPU -and $name -eq 'selected' -and $log -notmatch 'image effects gpu') { throw $log }
    foreach ($n in 0..2) {
        $bitmap = [Drawing.Bitmap]::new("$dir/frame-$n.png")
        try {
            $s = $bitmap.Width / 512.0
            if ($bitmap.GetPixel([int](88*$s),[int](234*$s)).G -lt 180 -or
                $bitmap.GetPixel([int](22*$s),[int](35*$s)).R -lt 185) {
                throw "Image or gradient missing in $name frame $n"
            }
            $gray = $bitmap.GetPixel([int](40*$s),[int](612*$s))
            $negative = $bitmap.GetPixel([int](136*$s),[int](612*$s))
            $original = $bitmap.GetPixel([int](232*$s),[int](612*$s))
            foreach ($channel in 'R','G','B') {
                if ([Math]::Abs($gray.$channel - 220) -gt 1 -or
                    [Math]::Abs($negative.$channel + $original.$channel - 255) -gt 1) {
                    throw "Filter or state restoration failed on $name frame $n"
                }
            }
        } finally { $bitmap.Dispose() }
    }
    "PASS $name"
}
$env:SDL_RENDER_DRIVER = $null
$env:SDL_VIDEODRIVER = $null
Test-MoiRender 'selected' $null $(if ($RequireGPU) { 'renderer gpu' } else { 'renderer ' })
Test-MoiRender 'recover' 'gpu' 'recovered on software' -Loss
Test-MoiRender 'software' 'software' 'renderer software'
$env:SDL_GPU_DRIVER = 'unavailable'
$env:SDL_VIDEODRIVER = 'dummy'
Test-MoiRender 'unavailable' 'gpu' '(?s)GPU unavailable.*renderer software'
