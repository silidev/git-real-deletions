function Build-RepoLineIndex {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$RepoPath
    )

    [Console]::OutputEncoding = [System.Text.UTF8Encoding]::new($false)
    $OutputEncoding = [System.Text.UTF8Encoding]::new($false)

    $relPaths = & git -C $RepoPath -c core.quotepath=false ls-files
    if ($LASTEXITCODE -ne 0) {
        throw "git ls-files failed with exit code $LASTEXITCODE"
    }

    $index = [System.Collections.Generic.Dictionary[string, System.Collections.Generic.List[string]]]::new()
    $maxBytes = 2MB

    foreach ($relPath in $relPaths) {
        if ([string]::IsNullOrWhiteSpace($relPath)) { continue }
        $fullPath = Join-Path $RepoPath ($relPath -replace '/', [IO.Path]::DirectorySeparatorChar)
        if (-not (Test-Path -LiteralPath $fullPath -PathType Leaf)) { continue }

        $info = [System.IO.FileInfo]::new($fullPath)
        if ($info.Length -eq 0 -or $info.Length -gt $maxBytes) { continue }

        # Skip binary files by checking first 512 bytes for NUL
        $fs = [System.IO.File]::OpenRead($fullPath)
        try {
            $buf = [byte[]]::new([Math]::Min(512, [int]$info.Length))
            $read = $fs.Read($buf, 0, $buf.Length)
            $isBinary = $false
            for ($i = 0; $i -lt $read; $i++) {
                if ($buf[$i] -eq 0) { $isBinary = $true; break }
            }
        } finally {
            $fs.Dispose()
        }
        if ($isBinary) { continue }

        foreach ($rawLine in [System.IO.File]::ReadLines($fullPath, [System.Text.Encoding]::UTF8)) {
            $trimmed = $rawLine.Trim()
            if ($trimmed.Length -eq 0) { continue }

            $paths = $null
            if (-not $index.TryGetValue($trimmed, [ref]$paths)) {
                $paths = [System.Collections.Generic.List[string]]::new(2)
                $paths.Add($relPath)
                $index[$trimmed] = $paths
            } elseif ($paths.Count -lt 2 -and -not $paths.Contains($relPath)) {
                $paths.Add($relPath)
            }
        }
    }

    return $index
}

function Mark-RepoDuplicates {
    [CmdletBinding()]
    param(
        [AllowEmptyCollection()][object[]]$Files = @(),
        [string]$RepoPath,
        [System.Collections.Generic.Dictionary[string, System.Collections.Generic.List[string]]]$LineIndex
    )

    if ($Files.Count -eq 0) { return ,$Files }
    if (-not $LineIndex) {
        if (-not $RepoPath) { throw "Either RepoPath or LineIndex must be provided." }
        $LineIndex = Build-RepoLineIndex -RepoPath $RepoPath
    }

    foreach ($f in $Files) {
        foreach ($h in $f.hunks) {
            $hasDel = $false
            $hasDup = $false
            foreach ($l in $h.lines) {
                if ($l.kind -eq 'removed') {
                    $content = if ($l.text.StartsWith('-')) { $l.text.Substring(1).Trim() } else { $l.text.Trim() }
                    $matchedPath = $null
                    $paths = $null
                    if ($content.Length -ge 1 -and $LineIndex.TryGetValue($content, [ref]$paths)) {
                        foreach ($p in $paths) {
                            if ($p -ne $f.oldPath -and $p -ne $f.newPath) {
                                $matchedPath = $p
                                break
                            }
                        }
                    }
                    if ($matchedPath) {
                        $l.kind = 'duplicate'
                        $l.duplicateIn = $matchedPath
                        $f.realRemoved--
                        $f.duplicateRemoved++
                        $hasDup = $true
                    } else {
                        $hasDel = $true
                    }
                } elseif ($l.kind -eq 'duplicate') {
                    $hasDup = $true
                }
            }
            $h.hasDel = $hasDel
            $h.hasDup = $hasDup
        }
        $f.onlyMoved = ($f.realAdded -eq 0 -and $f.realRemoved -eq 0 -and $f.duplicateRemoved -eq 0)
    }

    return ,$Files
}
