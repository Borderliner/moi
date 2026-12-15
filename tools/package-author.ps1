# Local scaffolding and publication. Only the author chooses a license and upload destination.
function New-MoiPackageProject($directory,$kind) {
    if (Test-Path -LiteralPath $directory) { throw "Already exists, leaving it untouched. $directory" }
    $name = Split-Path $directory -Leaf
    Test-MoiLibraryName $name
    $spec = [ordered]@{name=$name;version='0.1.0'}
    $null = [IO.Directory]::CreateDirectory("$directory/src")
    $code = @'
(library (@name)
  (export greeting)
  (import (chezscheme))
  (define (greeting name)
    (string-append "Hello, " name "!")))
'@
    if ($kind -eq 'ui') {
        $code = @'
(library (@name)
  (export greeting)
  (import (chezscheme)
          (prefix (moi view) view/))
  (define (greeting key name)
    (view/label key (string-append "Hello, " name "!"))))
'@
    } elseif ($kind -eq 'native') {
        $spec.native = [ordered]@{
            abi=1; sdk=[ordered]@{min=(Get-MoiSdkVersion).ToString();before='1.0.0'}
            targets=[ordered]@{'windows-x64'=@{};'linux-x64'=@{};'macos-arm64'=@{};'macos-x64'=@{};'android-arm64-v8a'=@{};'android-x86_64'=@{}}
            permissions=@()
        }
        $code = @'
(library (@name)
  (export platform-name)
  (import (chezscheme))
  (define platform-name (foreign-procedure "@symbol_platform_name" () string)))
'@
        $c = @'
#include "moi_plugin.h"

static void start(SDL_Window *window) {
    (void)window;
    moi_plugin_bind("@symbol_platform_name", (void *)SDL_GetPlatform);
}
const MoiPluginV1 moi_@symbol_plugin = { .init = start };
'@
        $null = [IO.Directory]::CreateDirectory("$directory/native")
        [IO.File]::WriteAllText("$directory/native/plugin.c", $c.Replace('@symbol',$name.Replace('-','_')) + [char]10)
    }
    $code = $code.Replace('@symbol',$name.Replace('-','_')).Replace('@name',$name)
    [IO.File]::WriteAllText("$directory/src/$name.sls", $code + [char]10)
    [IO.File]::WriteAllText("$directory/moi-package.json", ($spec | ConvertTo-Json -Depth 8) + [char]10)
    [IO.File]::WriteAllLines("$directory/README.md", [string[]]@("# $name",'',"Import ($name) in a moi application."))
    [IO.File]::WriteAllLines("$directory/LICENSE", [string[]]@('Choose a license before publishing.'))
    "Created $kind package in $directory. Edit LICENSE and README.md before publishing."
}

function Get-MoiGitHubSource([string]$source) {
    if ($source -cnotmatch '^github:([A-Za-z0-9][A-Za-z0-9-]{0,38})/([a-z][a-z0-9-]{0,62})@([^/]+)\z') {
        throw 'Use github:owner/package-name@1.2.3 and --sha256 HEX'
    }
    $owner,$name,$version = $Matches[1],$Matches[2],$Matches[3]
    Test-MoiLibraryName $name
    Test-MoiVersion $version
    $asset = [uri]::EscapeDataString("$name-$version.zip")
    return "https://github.com/$owner/$name/releases/download/v$([uri]::EscapeDataString($version))/$asset"
}

function Test-MoiPublishFiles($directory,$spec) {
    foreach ($file in 'README.md','LICENSE') {
        $path = "$directory/$file"
        if (![IO.File]::Exists($path) -or ((Get-Item -LiteralPath $path -Force).Attributes -band [IO.FileAttributes]::ReparsePoint) -or
            (Get-Item -LiteralPath $path).Length -gt 8MB -or [string]::IsNullOrWhiteSpace([IO.File]::ReadAllText($path))) {
            throw "Supply a nonempty $file before publishing."
        }
    }
    if ([IO.File]::ReadAllText("$directory/LICENSE").Contains('Choose a license before publishing.')) {
        throw 'Replace the placeholder LICENSE with your distribution terms.'
    }
    if ($spec.requires -and $spec.requires.Contains($spec.name)) { throw 'A package cannot depend on itself.' }
    if ($spec.native) {
        foreach ($target in $spec.native.targets.psbase.Keys) {
            $os = $target.Split('-')[0]
            $sources = @()
            foreach ($folder in "$directory/native","$directory/native/$os") {
                if ([IO.Directory]::Exists($folder)) { $sources += @(Get-ChildItem -LiteralPath $folder -File -Name) }
            }
            $sources = @($sources -cmatch '\.(c|h)\z') + @($spec.native.targets[$target].sources)
            if (!($sources -cmatch '\.(c|cpp)\z') -or ($sources | Group-Object | Where-Object Count -gt 1)) {
                throw "Provide distinct native sources for $target."
            }
        }
    }
}
