# Windows resource generator. Render each scale from the waveform geometry.
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Drawing
$root = Split-Path $PSScriptRoot
function New-SonaIcon([int]$size) {
    $scale = 8
    $pixels = $size * $scale
    $big = [Drawing.Bitmap]::new($pixels, $pixels)
    $g = [Drawing.Graphics]::FromImage($big)
    $g.ScaleTransform($pixels/256, $pixels/256)
    $path = [Drawing.Drawing2D.GraphicsPath]::new()
    $path.AddArc(0,0,118,118,180,90)
    $path.AddArc(138,0,118,118,270,90)
    $path.AddArc(138,138,118,118,0,90)
    $path.AddArc(0,138,118,118,90,90)
    $path.CloseFigure()
    $brush = [Drawing.Drawing2D.LinearGradientBrush]::new(
        [Drawing.Rectangle]::new(-1,-1,258,258), [Drawing.Color]::FromArgb(255,176,112),
        [Drawing.Color]::FromArgb(252,81,69), [single]69)
    $g.FillPath($brush, $path)
    $pen = [Drawing.Pen]::new([Drawing.Color]::FromArgb(30,18,26),19)
    $pen.StartCap = $pen.EndCap = 'Round'
    $g.TranslateTransform(128,128)
    $g.RotateTransform(20)
    foreach ($k in -2..2) {
        $h = @(16,54,78,54,16)[$k+2]
        $g.DrawLine($pen,$k*31,-$h,$k*31,$h)
    }
    $g.Dispose()
    $pen.Dispose()
    $brush.Dispose()
    $path.Dispose()
    $bitmap = [Drawing.Bitmap]::new($size,$size)
    $g = [Drawing.Graphics]::FromImage($bitmap)
    $g.InterpolationMode = 'HighQualityBicubic'
    $g.PixelOffsetMode = 'Half'
    $wrap = [Drawing.Imaging.ImageAttributes]::new()
    $wrap.SetWrapMode('TileFlipXY')
    $g.DrawImage($big,[Drawing.Rectangle]::new(0,0,$size,$size),0,0,$pixels,$pixels,'Pixel',$wrap)
    $g.Dispose()
    $wrap.Dispose()
    $big.Dispose()
    $out = [IO.MemoryStream]::new()
    $bitmap.Save($out,[Drawing.Imaging.ImageFormat]::Png)
    $bitmap.Dispose()
    $out.Dispose()
    return ,$out.ToArray()
}

[IO.File]::WriteAllBytes("$root/icon.png", (New-SonaIcon 512))
$sizes = 16,20,24,28,32,36,40,44,48,56,60,64,72,80,96,128,256
$images = foreach ($size in $sizes) { New-SonaIcon $size }
$ico = [IO.BinaryWriter]::new([IO.File]::Create("$root/icon.ico"))
try {
    $ico.Write([byte[]]@(0,0,1,0,$sizes.Count,0))
    $offset = 6 + 16 * $sizes.Count
    for ($i=0; $i -lt $images.Count; $i++) {
        $dim = $sizes[$i] % 256
        $ico.Write([byte[]]@($dim,$dim,0,0,1,0,32,0))
        $ico.Write([int]$images[$i].Length)
        $ico.Write([int]$offset)
        $offset += $images[$i].Length
    }
    foreach ($bytes in $images) { $ico.Write([byte[]]$bytes) }
} finally { $ico.Dispose() }
