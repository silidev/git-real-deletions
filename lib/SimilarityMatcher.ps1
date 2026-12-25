function Get-LineTrigrams {
    param([string]$Text)
    $set = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::Ordinal)
    if ([string]::IsNullOrEmpty($Text)) { return $set }
    $padded = "  $Text  "
    for ($i = 0; $i -le $padded.Length - 3; $i++) {
        [void]$set.Add($padded.Substring($i, 3))
    }
    return $set
}

function Get-TextSimilarity {
    param(
        [System.Collections.Generic.HashSet[string]]$SetA,
        [System.Collections.Generic.HashSet[string]]$SetB
    )
    if ($SetA.Count -eq 0 -or $SetB.Count -eq 0) { return 0.0 }
    $smaller = if ($SetA.Count -le $SetB.Count) { $SetA } else { $SetB }
    $larger = if ($SetA.Count -le $SetB.Count) { $SetB } else { $SetA }
    $common = 0
    foreach ($g in $smaller) {
        if ($larger.Contains($g)) { $common++ }
    }
    return (2.0 * $common) / ($SetA.Count + $SetB.Count)
}

function Split-DiffTokens {
    param([string]$Text)
    if ([string]::IsNullOrEmpty($Text)) { return @() }
    # Split into words, whitespace runs, and single punctuation/symbol chars
    return [regex]::Matches($Text, '\p{L}+\p{N}*|\p{N}+|\s+|[^\p{L}\p{N}\s]') | ForEach-Object { $_.Value }
}

function Get-InlineTokenDiff {
    param(
        [string]$OldText,
        [string]$NewText
    )
    $a = @(Split-DiffTokens -Text $OldText)
    $b = @(Split-DiffTokens -Text $NewText)
    $m = $a.Count
    $n = $b.Count

    # Guard against quadratic blowup on very long lines
    if ($m -eq 0 -and $n -eq 0) { return @() }
    if (($m * $n) -gt 40000) {
        return @(
            @{ op = 'del'; text = $OldText },
            @{ op = 'add'; text = $NewText }
        )
    }

    # Trim common prefix and suffix to keep LCS table tiny
    $prefix = 0
    while ($prefix -lt $m -and $prefix -lt $n -and $a[$prefix] -ceq $b[$prefix]) { $prefix++ }
    $suffix = 0
    while ($suffix -lt ($m - $prefix) -and $suffix -lt ($n - $prefix) -and $a[$m - 1 - $suffix] -ceq $b[$n - 1 - $suffix]) { $suffix++ }

    $ops = [System.Collections.Generic.List[object]]::new()
    if ($prefix -gt 0) {
        $ops.Add(@{ op = 'eq'; text = (-join $a[0..($prefix - 1)]) })
    }

    $ma = $m - $prefix - $suffix
    $nb = $n - $prefix - $suffix
    if ($ma -gt 0 -or $nb -gt 0) {
        $dp = New-Object 'int[,]' ($ma + 1), ($nb + 1)
        for ($i = $ma - 1; $i -ge 0; $i--) {
            for ($j = $nb - 1; $j -ge 0; $j--) {
                if ($a[$prefix + $i] -ceq $b[$prefix + $j]) {
                    $dp[$i, $j] = $dp[($i + 1), ($j + 1)] + 1
                } else {
                    $dp[$i, $j] = [Math]::Max($dp[($i + 1), $j], $dp[$i, ($j + 1)])
                }
            }
        }
        $i = 0; $j = 0
        while ($i -lt $ma -and $j -lt $nb) {
            if ($a[$prefix + $i] -ceq $b[$prefix + $j]) {
                $ops.Add(@{ op = 'eq'; text = $a[$prefix + $i] })
                $i++; $j++
            } elseif ($dp[($i + 1), $j] -ge $dp[$i, ($j + 1)]) {
                $ops.Add(@{ op = 'del'; text = $a[$prefix + $i] })
                $i++
            } else {
                $ops.Add(@{ op = 'add'; text = $b[$prefix + $j] })
                $j++
            }
        }
        while ($i -lt $ma) { $ops.Add(@{ op = 'del'; text = $a[$prefix + $i] }); $i++ }
        while ($j -lt $nb) { $ops.Add(@{ op = 'add'; text = $b[$prefix + $j] }); $j++ }
    }

    if ($suffix -gt 0) {
        $ops.Add(@{ op = 'eq'; text = (-join $a[($m - $suffix)..($m - 1)]) })
    }

    # Coalesce adjacent operations of the same type
    $merged = [System.Collections.Generic.List[object]]::new()
    foreach ($seg in $ops) {
        if ($merged.Count -gt 0 -and $merged[$merged.Count - 1].op -eq $seg.op) {
            $merged[$merged.Count - 1].text += $seg.text
        } else {
            $merged.Add(@{ op = $seg.op; text = $seg.text })
        }
    }
    return ,$merged.ToArray()
}

function Match-SimilarLines {
    [CmdletBinding()]
    param(
        [AllowEmptyCollection()][object[]]$Files = @(),
        [double]$Threshold = 0.72,
        [int]$MinLength = 8
    )

    $removed = [System.Collections.Generic.List[object]]::new()
    $added = [System.Collections.Generic.List[object]]::new()

    for ($fi = 0; $fi -lt $Files.Count; $fi++) {
        $f = $Files[$fi]
        if (-not $f.Contains('modifiedCount')) { $f['modifiedCount'] = 0 }
        foreach ($h in $f.hunks) {
            if (-not $h.Contains('hasMod')) { $h['hasMod'] = $false }
            foreach ($l in $h.lines) {
                if ($l.kind -eq 'removed') {
                    $content = if ($l.text.StartsWith('-')) { $l.text.Substring(1).Trim() } else { $l.text.Trim() }
                    if ($content.Length -ge $MinLength) {
                        $removed.Add([pscustomobject]@{ fileIdx = $fi; file = $f; hunk = $h; line = $l; text = $content; grams = (Get-LineTrigrams -Text $content.ToLowerInvariant()); matched = $false })
                    }
                } elseif ($l.kind -eq 'added') {
                    $content = if ($l.text.StartsWith('+')) { $l.text.Substring(1).Trim() } else { $l.text.Trim() }
                    if ($content.Length -ge $MinLength) {
                        $added.Add([pscustomobject]@{ fileIdx = $fi; file = $f; hunk = $h; line = $l; text = $content; grams = (Get-LineTrigrams -Text $content.ToLowerInvariant()); used = $false })
                    }
                }
            }
        }
    }

    if ($removed.Count -eq 0 -or $added.Count -eq 0) { return ,$Files }

    # Pass 1: same-file matches; Pass 2: cross-file near-moves
    $candidates = [System.Collections.Generic.List[object]]::new()
    foreach ($sameFileOnly in @($true, $false)) {
        $candidates.Clear()
        foreach ($r in $removed) {
            if ($r.matched) { continue }
            foreach ($a in $added) {
                if ($a.used) { continue }
                if ($sameFileOnly -and $r.fileIdx -ne $a.fileIdx) { continue }
                if (-not $sameFileOnly -and $r.fileIdx -eq $a.fileIdx) { continue }
                $lenRatio = [Math]::Min($r.text.Length, $a.text.Length) / [double][Math]::Max($r.text.Length, $a.text.Length)
                if ($lenRatio -lt ($Threshold * 0.6)) { continue }
                $score = Get-TextSimilarity -SetA $r.grams -SetB $a.grams
                if ($score -ge $Threshold) {
                    $candidates.Add([pscustomobject]@{ r = $r; a = $a; score = $score })
                }
            }
        }
        foreach ($pair in ($candidates | Sort-Object -Property score -Descending)) {
            if ($pair.r.matched -or $pair.a.used) { continue }
            $pair.r.matched = $true
            $pair.a.used = $true
            $pair.r.line.kind = 'modified'
            $pair.r.line['similarity'] = [Math]::Round($pair.score, 2)
            $pair.r.line['inlineDiff'] = Get-InlineTokenDiff -OldText $pair.r.text -NewText $pair.a.text
            if ($pair.r.fileIdx -ne $pair.a.fileIdx) {
                $pair.r.line['movedToPath'] = $pair.a.file.newPath
            }
            $pair.r.file.realRemoved--
            $pair.r.file.modifiedCount++
            $pair.r.hunk.hasMod = $true
        }
    }

    foreach ($f in $Files) {
        foreach ($h in $f.hunks) {
            $hasDel = $false
            foreach ($l in $h.lines) {
                if ($l.kind -eq 'removed') { $hasDel = $true; break }
            }
            $h.hasDel = $hasDel
        }
        $f.onlyMoved = ($f.realAdded -eq 0 -and $f.realRemoved -eq 0 -and $f.duplicateRemoved -eq 0 -and $f.modifiedCount -eq 0)
    }

    return ,$Files
}
