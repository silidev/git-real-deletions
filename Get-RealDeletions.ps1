[CmdletBinding()]
param(
    [string]$RepoPath = '.',
    [string]$FromRef,
    [string]$ToRef = 'HEAD',
    [string]$StateFile,
    [switch]$CheckRepoDuplicates,
    [string[]]$ExcludePath = @(),
    [string]$OutputPath = (Join-Path ([IO.Path]::GetTempPath()) 'git-real-deletions.html'),
    [switch]$OpenBrowser,
    [switch]$AlwaysOpen
)

$ErrorActionPreference = 'Stop'

. (Join-Path $PSScriptRoot 'lib\DiffParser.ps1')
. (Join-Path $PSScriptRoot 'lib\DuplicateChecker.ps1')
. (Join-Path $PSScriptRoot 'lib\SimilarityMatcher.ps1')
. (Join-Path $PSScriptRoot 'lib\HtmlRenderer.ps1')

$resolvedRepo = (Resolve-Path -LiteralPath $RepoPath).Path
$toSha = (& git -C $resolvedRepo rev-parse --verify $ToRef 2>$null)
if ($LASTEXITCODE -ne 0 -or [string]::IsNullOrWhiteSpace($toSha)) {
    throw "Could not resolve ToRef '$ToRef' in '$resolvedRepo'."
}
$toSha = $toSha.Trim()

$resolvedFrom = $FromRef
if ([string]::IsNullOrWhiteSpace($resolvedFrom) -and $StateFile -and (Test-Path -LiteralPath $StateFile -PathType Leaf)) {
    try {
        $state = Get-Content -LiteralPath $StateFile -Raw -Encoding UTF8 | ConvertFrom-Json
        if ($state.lastCommit) {
            $null = & git -C $resolvedRepo rev-parse --verify "$($state.lastCommit)^{commit}" 2>$null
            if ($LASTEXITCODE -eq 0) { $resolvedFrom = $state.lastCommit }
        }
    } catch { }
}
if ([string]::IsNullOrWhiteSpace($resolvedFrom)) {
    $resolvedFrom = "$toSha~1"
}

$fromSha = (& git -C $resolvedRepo rev-parse --verify $resolvedFrom 2>$null)
if ($LASTEXITCODE -ne 0 -or [string]::IsNullOrWhiteSpace($fromSha)) {
    throw "Could not resolve FromRef '$resolvedFrom' in '$resolvedRepo'."
}
$fromSha = $fromSha.Trim()

function Save-RunState {
    param([string]$Path, [string]$CommitSha)
    if ([string]::IsNullOrWhiteSpace($Path)) { return }
    $dir = Split-Path -Parent $Path
    if ($dir -and -not (Test-Path -LiteralPath $dir)) {
        New-Item -ItemType Directory -Force -Path $dir | Out-Null
    }
    $payload = [ordered]@{
        lastCommit = $CommitSha
        lastRunUtc = (Get-Date).ToUniversalTime().ToString('o')
    } | ConvertTo-Json
    [System.IO.File]::WriteAllText($Path, $payload, [System.Text.UTF8Encoding]::new($false))
}

if ($fromSha -eq $toSha) {
    Save-RunState -Path $StateFile -CommitSha $toSha
    Write-Output "No new commits since last run ($($toSha.Substring(0,7)))."
    exit 0
}

$normalizedExcludes = @($ExcludePath | ForEach-Object { $_ -split ',' } | ForEach-Object { $_.Trim() } | Where-Object { $_ })
$rawLines = Invoke-GitColorMovedDiff -RepoPath $resolvedRepo -FromRef $fromSha -ToRef $toSha -ExcludePath $normalizedExcludes
$files = Parse-ColorMovedDiff -Lines $rawLines
if ($CheckRepoDuplicates) {
    $files = Mark-RepoDuplicates -Files $files -RepoPath $resolvedRepo
}
$files = Match-SimilarLines -Files $files

$repoName = Split-Path -Leaf $resolvedRepo
$shortFrom = $fromSha.Substring(0, 7)
$shortTo = $toSha.Substring(0, 7)
$title = "Git Real Deletions: $repoName ($shortFrom..$shortTo)"
$subtitle = (& git -C $resolvedRepo log -1 --format=%s $toSha)
$html = Render-RealDeletionsHtml -Files $files -Title $title -Subtitle $subtitle -ExcludedPaths $normalizedExcludes

$outDir = Split-Path -Parent $OutputPath
if ($outDir -and -not (Test-Path -LiteralPath $outDir)) {
    New-Item -ItemType Directory -Force -Path $outDir | Out-Null
}
[System.IO.File]::WriteAllText($OutputPath, $html, [System.Text.UTF8Encoding]::new($false))
Save-RunState -Path $StateFile -CommitSha $toSha

$totalDel = 0; $totalMod = 0; $totalDup = 0; $totalMov = 0; $totalAdd = 0
foreach ($f in $files) {
    $totalDel += $f.realRemoved
    $totalMod += $f.modifiedCount
    $totalDup += $f.duplicateRemoved
    $totalMov += $f.movedOld
    $totalAdd += $f.realAdded
}

Write-Output "RealRemoved: $totalDel | Modified: $totalMod | DuplicateRemoved: $totalDup | Moved: $totalMov | Added: $totalAdd | Output: $OutputPath"

if ($OpenBrowser -and ($totalDel -gt 0 -or $AlwaysOpen)) {
    $uri = ([System.Uri]::new((Resolve-Path -LiteralPath $OutputPath).Path)).AbsoluteUri
    $edge = @(
        'C:\Program Files (x86)\Microsoft\Edge\Application\msedge.exe',
        'C:\Program Files\Microsoft\Edge\Application\msedge.exe'
    ) | Where-Object { Test-Path -LiteralPath $_ } | Select-Object -First 1

    if ($edge) {
        Start-Process -FilePath $edge -ArgumentList $uri
    } else {
        Start-Process -FilePath $OutputPath
    }
}
