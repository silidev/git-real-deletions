function Invoke-GitColorMovedDiff {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$RepoPath,
        [Parameter(Mandatory)][string]$FromRef,
        [Parameter(Mandatory)][string]$ToRef,
        [string[]]$ExcludePath = @()
    )

    [Console]::OutputEncoding = [System.Text.UTF8Encoding]::new($false)
    $OutputEncoding = [System.Text.UTF8Encoding]::new($false)

    $gitArgs = @(
        '-C', $RepoPath,
        '-c', 'core.quotepath=false',
        '-c', 'color.diff.old=red',
        '-c', 'color.diff.new=green',
        '-c', 'color.diff.oldMoved=magenta',
        '-c', 'color.diff.newMoved=cyan',
        '-c', 'color.diff.oldMovedAlternative=blue',
        '-c', 'color.diff.newMovedAlternative=yellow',
        '-c', 'color.diff.oldMovedDimmed=dim magenta',
        '-c', 'color.diff.newMovedDimmed=dim cyan',
        '-c', 'color.diff.oldMovedAlternativeDimmed=dim blue',
        '-c', 'color.diff.newMovedAlternativeDimmed=dim yellow',
        'diff', '--color=always', '-M',
        '--color-moved=dimmed-zebra',
        '--color-moved-ws=allow-indentation-change',
        $FromRef, $ToRef
    )

    $cleanExcludes = @($ExcludePath | ForEach-Object {
        ($_ -replace '\\', '/').Trim() -replace '^\./+', '' -replace '/+$', ''
    } | Where-Object { $_ })
    if ($cleanExcludes.Count -gt 0) {
        $gitArgs += @('--', '.')
        foreach ($p in $cleanExcludes) {
            $gitArgs += ":(exclude)$p"
        }
    }

    $lines = & git @gitArgs
    if ($LASTEXITCODE -ne 0) {
        throw "git diff failed with exit code $LASTEXITCODE"
    }
    return ,([string[]]$lines)
}

function Parse-ColorMovedDiff {
    [CmdletBinding()]
    param(
        [AllowEmptyCollection()]
        [string[]]$Lines = @()
    )

    $ansiPattern = '\x1b\[[0-9;]*m'
    $files = [System.Collections.Generic.List[object]]::new()
    $currentFile = $null
    $currentHunk = $null

    foreach ($rawLine in $Lines) {
        if ($null -eq $rawLine) { continue }
        $plain = $rawLine -replace $ansiPattern, ''

        if ($plain -match '^diff --git a/(.+?) b/(.+)$') {
            $currentHunk = $null
            $currentFile = [ordered]@{
                oldPath          = $matches[1]
                newPath          = $matches[2]
                isRename         = $false
                isDeleted        = $false
                isNew            = $false
                hunks            = [System.Collections.Generic.List[object]]::new()
                realAdded        = 0
                realRemoved      = 0
                movedOld         = 0
                movedNew         = 0
                duplicateRemoved = 0
                onlyMoved        = $false
            }
            $files.Add($currentFile)
            continue
        }

        if (-not $currentFile) { continue }

        if ($plain -match '^rename from (.+)$') {
            $currentFile.isRename = $true
            $currentFile.oldPath = $matches[1]
            continue
        }
        if ($plain -match '^rename to (.+)$') {
            $currentFile.isRename = $true
            $currentFile.newPath = $matches[1]
            continue
        }
        if ($plain -match '^deleted file mode ') {
            $currentFile.isDeleted = $true
            continue
        }
        if ($plain -match '^new file mode ') {
            $currentFile.isNew = $true
            continue
        }
        if ($plain -match '^(index |--- |\+\+\+ |similarity index )') {
            continue
        }

        if ($plain -match '^@@ .+ @@') {
            $currentHunk = [ordered]@{
                header   = $plain
                lines    = [System.Collections.Generic.List[object]]::new()
                hasDel   = $false
                hasAdd   = $false
                hasMoved = $false
                hasDup   = $false
            }
            $currentFile.hunks.Add($currentHunk)
            continue
        }

        if (-not $currentHunk) { continue }

        $kind = 'context'
        if ($rawLine -match '^\x1b\[32m') {
            $kind = 'added'
            $currentFile.realAdded++
            $currentHunk.hasAdd = $true
        } elseif ($rawLine -match '^\x1b\[31m') {
            $kind = 'removed'
            $currentFile.realRemoved++
            $currentHunk.hasDel = $true
        } elseif ($rawLine -match '^\x1b\[(2;)?3[45]m') {
            $kind = 'moved-old'
            $currentFile.movedOld++
            $currentHunk.hasMoved = $true
        } elseif ($rawLine -match '^\x1b\[(2;)?3[36]m') {
            $kind = 'moved-new'
            $currentFile.movedNew++
            $currentHunk.hasMoved = $true
        }

        $currentHunk.lines.Add([ordered]@{
            kind        = $kind
            text        = $plain
            duplicateIn = $null
        })
    }

    foreach ($f in $files) {
        $f.onlyMoved = ($f.realAdded -eq 0 -and $f.realRemoved -eq 0 -and $f.duplicateRemoved -eq 0)
    }

    return ,$files.ToArray()
}
