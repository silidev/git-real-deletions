# git-real-deletions

Spot what was **truly deleted** in Git diffs — without drowning in noise from cross-file moves, renames, additions, context lines, or duplicate cleanups.

## Motivation

When organizing large Markdown vaults, documentation trees, or codebases, you constantly move paragraphs and sections from one file to another. Standard `git diff` and classic GUI diff tools only compare file-by-file, turning every cross-file move into a wall of fake deletions and fake additions. Even worse, when reviewing daily changes, **real accidental deletions** get buried under hundreds of harmless moved lines.

I built `git-real-deletions` so I can review daily changes in my personal knowledge base in seconds and immediately see **only what was genuinely deleted**.

## Features

- **Real deletions first:** Hides additions, cross-file moved blocks, context lines, and `@@` headers by default — toggle any of them back on with one click in the HTML report.
- **Cross-file move detection:** Uses Git's built-in `--color-moved=dimmed-zebra` engine (`-M --color-moved-ws=allow-indentation-change`) to detect text blocks relocated across different files.
- **Optional repo duplicate check (`-CheckRepoDuplicates`):** Detects deleted lines that still exist elsewhere in the current repository (e.g. when deleting an old duplicate note that was already merged earlier).
- **Optional path exclusions (`-ExcludePath`):** Skip specific folders or paths (comma-separated or repeated) and show a clear notice at the top of the report.
- **Incremental daily runs (`-StateFile` + `-OpenBrowser`):** Tracks the last checked commit and only opens the report in your browser when actual deletions occurred.

## Requirements

- Git (with `--color-moved` support)
- PowerShell 7 (`pwsh`)
- *Tested on Windows 10 with PowerShell 7 (`pwsh`) and Git.*

## Usage

Inspect a single commit:

```powershell
pwsh -NoProfile -File .\Get-RealDeletions.ps1 -RepoPath "C:\path\to\repo" -ToRef HEAD -OpenBrowser -AlwaysOpen
```

Inspect a commit range and check whether deleted lines already exist elsewhere in the repo:

```powershell
pwsh -NoProfile -File .\Get-RealDeletions.ps1 -RepoPath "C:\path\to\repo" -FromRef "HEAD~5" -ToRef "HEAD" -CheckRepoDuplicates -OpenBrowser -AlwaysOpen
```

Incremental run (compares from the last saved commit in `state.json` to `HEAD`, opens browser only if real deletions are found):

```powershell
pwsh -NoProfile -File .\Get-RealDeletions.ps1 -RepoPath "C:\path\to\repo" -StateFile "$env:LOCALAPPDATA\git-real-deletions\state.json" -CheckRepoDuplicates -OpenBrowser
```

### Daily Windows Task Scheduler Setup

Register a daily task (runs at the specified time, or immediately on next boot/login if the PC was off):

```powershell
pwsh -NoProfile -File .\scripts\Register-DailyTask.ps1 -TaskName "GitRealDeletions-Daily" -RepoPath "C:\path\to\repo" -Time "17:00" -StateFile "$env:LOCALAPPDATA\git-real-deletions\state.json" -OutputPath "$env:LOCALAPPDATA\git-real-deletions\latest.html" -CheckRepoDuplicates
```

## In Testing

- Added `-ExcludePath` support to exclude specific folders/paths from the diff report and display an exclusion notice in the header.
- Initial public release (`v0.1`) with cross-file move filtering, optional repo-wide duplicate detection, self-contained HTML viewer, and Windows Task Scheduler registration.

## More Tools
- Browse all my open-source developer, Windows & Antigravity tools at [silidev.github.io](https://silidev.github.io/).
