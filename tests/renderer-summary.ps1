param([Parameter(Mandatory)][string]$Directory, [switch]$Workloads)
$ErrorActionPreference = 'Stop'
if (!$Workloads) {
    $rows = Import-Csv "$Directory/frames.csv"
    foreach ($kind in 'default','gpu') {
        $trials = @($rows | Where-Object requested -eq $kind)
        if (!$trials -or @($trials.backend | Select-Object -Unique).Count -ne 1) { throw "Missing or inconsistent results for $kind" }
        $summary = [ordered]@{backend=$trials[0].backend; runs=$trials.Count}
        foreach ($key in $trials[0].PSObject.Properties.Name | Select-Object -Skip 3) {
            $sorted = @($trials | ForEach-Object { [double]$_.$key } | Sort-Object)
            $summary[$key] = ($sorted[[math]::Floor(($sorted.Count-1)/2)] + $sorted[[math]::Floor($sorted.Count/2)]) / 2
        }
        [pscustomobject]$summary
    }
}
if (!$IsWindows) { return }
Add-Type -AssemblyName System.Drawing
$refs = @('System.Drawing.Common','System.Drawing.Primitives') + @(Get-ChildItem "$PSHOME/System.Private.Windows*.dll" | Select-Object -ExpandProperty FullName)
Add-Type -ReferencedAssemblies $refs -TypeDefinition @'
using System;
using System.Drawing;
public static class CompareFrames {
    public static string Measure(string file1, string file2) {
        using var a = new Bitmap(file1);
        using var b = new Bitmap(file2);
        if (a.Size != b.Size) throw new Exception("Different screen sizes");
        long diff = 0, changed = 0;
        for (int y=0;y<a.Height;y++)
            for (int x=0;x<a.Width;x++) {
                Color p=a.GetPixel(x,y), q=b.GetPixel(x,y);
                int r=Math.Abs(p.R-q.R), g=Math.Abs(p.G-q.G), blue=Math.Abs(p.B-q.B);
                diff+=r+g+blue;
                if (Math.Max(Math.Max(r,g),blue)>8) ++changed;
            }
        double count = a.Width * a.Height;
        return $"{a.Width}x{a.Height}   mean RGB error {diff/(count*3):F4}   pixels over 8 levels {changed/count:P3}";
    }
}
'@
if ($Workloads) {
    $files = @(Get-ChildItem -Path "$Directory/daybreak-default-*/calendar.png")
    if (!$files.Count) { throw 'No paired Daybreak captures' }
    foreach ($file in $files) {
        $n = $file.Directory.Name.Split('-')[-1]
        $result = [CompareFrames]::Measure($file.FullName, "$Directory/daybreak-gpu-$n/calendar.png")
        Write-Host "$n calendar   $result"
    }
    return
}
foreach ($run in $rows | Where-Object requested -eq 'default') {
    $n = $run.run
    foreach ($name in 'calendar','editor') {
        $result = [CompareFrames]::Measure("$Directory/$n-default/$name.png", "$Directory/$n-gpu/$name.png")
        Write-Host "$n $name   $result"
    }
}
