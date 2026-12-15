# Select members explicitly. Archive paths are never used as output paths.
function Test-MoiArtifacts($native,$key,$target) {
    $win = $key -eq 'windows-x64'
    $linuxTarget = $key -eq 'linux-x64'
    Test-MoiMap $target @('archives','links','exports','sources','systemLibraries') "native target $key"
    Test-MoiTargetInputs $target $key
    if ($key -in 'macos-arm64','macos-x64' -and
        ($target.Contains('archives') -or $target.Contains('links') -or $target.Contains('exports'))) {
        throw 'macOS plugins support source builds and shared headers only.'
    }
    $destinations = @{}
    foreach ($list in 'shared','archives') {
        $group = if ($list -eq 'shared') { $native } else { $target }
        if (!$group.Contains($list)) { continue }
        if ($group[$list] -isnot [array]) { throw "Use an array for $list" }
        foreach ($archive in $group[$list]) {
            Test-MoiMap $archive @('url','sha256','files') 'native archive'
            if ($archive.url -isnot [string] -or $archive.url -cnotmatch '^https://[^\s?#]+[.](zip|7z|tar\.gz)\z' -or
                $archive.sha256 -isnot [string] -or $archive.sha256 -notmatch '^[a-f0-9]{64}\z' -or
                $archive.files -isnot [Collections.IDictionary] -or !$archive.files.psbase.Count) {
                throw 'Expected an HTTPS archive, SHA-256 and member map'
            }
            if ($archive.url.EndsWith('.7z') -and !$win) { throw '7z requires a Windows target' }
            if ($archive.url.EndsWith('.tar.gz') -and !$linuxTarget) { throw 'tar.gz requires a Linux target' }
            foreach ($member in $archive.files.psbase.Keys) {
                $out = $archive.files[$member]
                if ($member -cnotmatch '^(?:[A-Za-z0-9_][A-Za-z0-9.#+_-]*/)*[A-Za-z0-9_][A-Za-z0-9.#+_-]*\z' -or
                    $out -isnot [string] -or $out -cnotmatch '^(?:include/(?:[A-Za-z0-9_-]+/)*[A-Za-z0-9_-]+\.h|notice/[A-Za-z0-9_-]+\.txt|runtime/[A-Za-z0-9_+.-]+\.(?:dll|so(?:\.\d+)*))\z') {
                    throw "Invalid native member or destination $member -> $out"
                }
                if ($out.StartsWith('runtime/')) {
                    $lib = $out.Substring(8)
                    if ($list -eq 'shared' -or $lib -in 'SDL3.dll','csv1041.dll','libSDL3.so','libmain.so' -or
                        ($win -and $lib -cnotmatch '^[A-Za-z][A-Za-z0-9_+-]*\.dll\z') -or
                        ($linuxTarget -and ($lib -cnotmatch '^lib[A-Za-z0-9_+-]+\.so(?:\.[0-9]+)*\z' -or $lib -match '^lib(SDL3|main)\.so\.')) -or
                        (!$win -and !$linuxTarget -and $lib -cnotmatch '^lib[A-Za-z0-9_+-]+\.so\z')) {
                        throw "Invalid or reserved library $lib for $key"
                    }
                }
                foreach ($part in $out.Split('/')) {
                    if ($part -match '^(CON|PRN|AUX|NUL|COM[1-9]|LPT[1-9])(\.|$)') { throw 'Reserved file name' }
                }
                if ($destinations.Contains($out)) { throw "Duplicate native destination $out" }
                $destinations[$out] = $true
            }
        }
    }
    if ($target.Contains('links') -and ($win -or $target.links -isnot [array])) { throw 'Use an Android or Linux links array' }
    $linked = @{}
    foreach ($lib in $target.links) {
        if ($lib -isnot [string] -or $linked.Contains($lib)) { throw "Invalid or duplicate link $lib" }
        $linked[$lib] = $true
        if ($destinations.psbase.Keys -cnotcontains "runtime/$lib") { throw "Unknown linked library $lib" }
    }
    if ($target.Contains('exports')) {
        if (!$win -or $target.exports -isnot [Collections.IDictionary]) { throw 'Use a Windows exports map' }
        foreach ($lib in $target.exports.psbase.Keys) {
            $symbols = $target.exports[$lib]
            if ($destinations.psbase.Keys -cnotcontains "runtime/$lib" -or $symbols -isnot [array] -or !$symbols.Count) { throw "Invalid exports for $lib" }
            foreach ($symbol in $symbols) {
                if ($symbol -isnot [string] -or $symbol -cnotmatch '^[A-Za-z_][A-Za-z0-9_]*\z') { throw "Invalid export $symbol" }
            }
        }
    }
}

function Get-MoiArtifact($archive) {
    $cache = Join-Path $sdk 'moi-cache'
    $null = [IO.Directory]::CreateDirectory("$cache/artifacts")
    $hash = $archive.sha256.ToLowerInvariant()
    $file = "$cache/artifacts/$hash"
    if (![IO.File]::Exists($file)) {
        $temp = "$file.$([guid]::NewGuid().ToString('N')).tmp"
        try {
            # Reuse matching archives from SDK setup before fetching anything.
            $leaf = [IO.Path]::GetFileName(([uri]$archive.url).AbsolutePath)
            if ($leaf -cmatch '^[A-Za-z0-9][A-Za-z0-9._-]+$' -and [IO.File]::Exists("$cache/$leaf") -and
                (Get-FileHash -LiteralPath "$cache/$leaf").Hash -eq $hash) {
                [IO.File]::Copy("$cache/$leaf",$temp)
            } else {
                $client = [Net.Http.HttpClient]::new()
                try {
                    $client.MaxResponseContentBufferSize = 256MB
                    $data = $client.GetByteArrayAsync([uri]$archive.url).GetAwaiter().GetResult()
                    [IO.File]::WriteAllBytes($temp,$data)
                } finally { $client.Dispose() }
            }
            if ((Get-FileHash -LiteralPath $temp).Hash -ne $hash) { throw "Native archive hash mismatch for $($archive.url)" }
            [IO.File]::Move($temp,$file,$true)
        } finally { [IO.File]::Delete($temp) }
    }
    if ((Get-Item -LiteralPath $file).Length -gt 256MB -or (Get-FileHash -LiteralPath $file).Hash -ne $hash) {
        throw "Native archive hash mismatch. Remove the corrupt cache file $file and retry."
    }
    return $file
}

function Copy-MoiBoundedStream($inputStream,$dest,$max) {
    $buffer = [byte[]]::new(65536)
    $out = [IO.File]::Open($dest,'CreateNew')
    try {
        while (($length = $inputStream.Read($buffer,0,$buffer.Length)) -gt 0) {
            if ($out.Length + $length -gt $max) { throw "Oversized native member $dest" }
            $out.Write($buffer,0,$length)
        }
        if (!$out.Length) { throw "Empty native member $dest" }
    } finally { $out.Dispose() }
}

function Expand-MoiArtifact($archive,$dir,$runtime,$target) {
    $file = Get-MoiArtifact $archive
    if ($archive.url.EndsWith('.tar.gz')) {
        $inputFile = [IO.File]::OpenRead($file)
        $gzip = [IO.Compression.GZipStream]::new($inputFile, [IO.Compression.CompressionMode]::Decompress)
        $reader = [System.Formats.Tar.TarReader]::new($gzip)
        $found = [Collections.Generic.HashSet[string]]::new([StringComparer]::Ordinal)
        try {
            # Only stream regular members into validated destinations. Never extract archive paths or links.
            while ($entry = $reader.GetNextEntry()) {
                if ($entry.Name -cnotin $archive.files.psbase.Keys) { continue }
                $relative = $archive.files[$entry.Name]
                $binary = $relative.StartsWith('runtime/')
                $limit = if ($binary) { 256MB } else { 8MB }
                if ($entry.EntryType -notin 'RegularFile','V7RegularFile' -or $entry.Length -gt $limit -or !$found.Add($entry.Name)) {
                    throw "Invalid or duplicate native member $($entry.Name)"
                }
                $dst = if ($binary) { "$runtime/$($relative.Substring(8))" } else { "$dir/$relative" }
                $null = [IO.Directory]::CreateDirectory((Split-Path $dst))
                Copy-MoiBoundedStream $entry.DataStream $dst $entry.Length
                if ((Get-Item -LiteralPath $dst).Length -ne $entry.Length) { throw "Truncated member $($entry.Name)" }
                if ($binary) { Test-MoiLibraryMachine $dst $target }
            }
            if ($found.Count -ne $archive.files.psbase.Count) { throw 'Missing native archive member' }
        } finally { $reader.Dispose(); $gzip.Dispose(); $inputFile.Dispose() }
        return
    }
    $zip = $null
    if ($archive.url.EndsWith('.zip')) { $zip = [IO.Compression.ZipFile]::OpenRead($file) }
    try {
        foreach ($src in $archive.files.psbase.Keys) {
            $relative = $archive.files[$src]
            $binary = $relative.StartsWith('runtime/')
            $dst = if ($binary) { "$runtime/$($relative.Substring(8))" } else { "$dir/$relative" }
            $null = [IO.Directory]::CreateDirectory((Split-Path $dst))
            $limit = if ($binary) { 256MB } else { 8MB }
            if ($zip) {
                $entries = @($zip.Entries | Where-Object { $_.FullName -ceq $src })
                if ($entries.Count -ne 1 -or $entries[0].Length -gt $limit) { throw "Missing, duplicate or oversized native member $src" }
                $stream = $entries[0].Open()
                try { Copy-MoiBoundedStream $stream $dst $entries[0].Length } finally { $stream.Dispose() }
                if ((Get-Item -LiteralPath $dst).Length -ne $entries[0].Length) { throw "Truncated member $src" }
            } else {
                # Read one literal member on stdout. tar never writes to the filesystem.
                $info = [Diagnostics.ProcessStartInfo]::new('tar.exe')
                $info.UseShellExecute = $false
                $info.CreateNoWindow = $true
                $info.RedirectStandardOutput = $true
                foreach ($arg in '-xOf',$file,$src) { $info.ArgumentList.Add($arg) }
                $proc = [Diagnostics.Process]::Start($info)
                try {
                    Copy-MoiBoundedStream $proc.StandardOutput.BaseStream $dst $limit
                    $proc.WaitForExit()
                    if ($proc.ExitCode) { throw "Cannot extract $src from $file" }
                } finally {
                    if (!$proc.HasExited) { $proc.Kill() }
                    $proc.Dispose()
                }
            }
            if ($binary) { Test-MoiLibraryMachine $dst $target }
        }
    } finally { if ($zip) { $zip.Dispose() } }
}

function Test-MoiLibraryMachine($path,$target) {
    $reader = [IO.BinaryReader]::new([IO.File]::OpenRead($path))
    try {
        if ($target -eq 'windows-x64') {
            if ($reader.ReadUInt16() -ne 0x5a4d) { throw "Expected a Windows DLL at $path" }
            $reader.BaseStream.Position = 60
            $reader.BaseStream.Position = $reader.ReadUInt32()
            if ($reader.ReadUInt32() -ne 0x4550 -or $reader.ReadUInt16() -ne 0x8664) { throw "Expected an x64 DLL at $path" }
        } else {
            $machine = if ($target -eq 'android-arm64-v8a') { 183 } else { 62 }
            if ($reader.ReadUInt32() -ne 0x464c457f -or $reader.ReadUInt16() -ne 0x0102) { throw "Expected a 64-bit ELF library at $path" }
            $reader.BaseStream.Position = 16
            if ($reader.ReadUInt16() -ne 3 -or $reader.ReadUInt16() -ne $machine) { throw "Wrong ELF machine for $target at $path" }
        }
    } finally { $reader.Dispose() }
}

function Install-MoiArtifacts($n,$key,$dir,$runtime) {
    $target = $n.targets[$key]
    foreach ($archive in @($n.shared) + @($target.archives)) {
        if ($archive) { Expand-MoiArtifact $archive $dir $runtime $key }
    }
    if ($target.links) { [IO.File]::WriteAllLines("$dir/links.txt",[string[]]$target.links) }
    if ($target.exports) {
        foreach ($lib in $target.exports.psbase.Keys) {
            [IO.File]::WriteAllLines("$dir/$lib.def",[string[]](@("LIBRARY $lib",'EXPORTS') + $target.exports[$lib]))
        }
    }
}
