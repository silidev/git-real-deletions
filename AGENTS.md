# AGENTS.md — git-real-deletions

- **Project Code:** `GRD`
- **Remote:** `https://github.com/silidev/git-real-deletions` (public repository)

## File Map

- `Get-RealDeletions.ps1`: CLI entrypoint; resolves `FromRef`/`ToRef` (or `StateFile`), invokes diff parser, optional duplicate checker, HTML renderer, and browser launch (`msedge.exe` or default handler).
- `lib/DiffParser.ps1`: `Invoke-GitColorMovedDiff` + `Parse-ColorMovedDiff` (parses `git diff --color=always -M --color-moved=dimmed-zebra --color-moved-ws=allow-indentation-change` ANSI output).
- `lib/DuplicateChecker.ps1`: `Build-RepoLineIndex` (skips binary & >2 MB files) + `Mark-RepoDuplicates` (reclassifies `removed` lines found in other tracked files to `duplicate`).
- `lib/HtmlRenderer.ps1`: `Render-RealDeletionsHtml` (self-contained dark-mode HTML, defaults to `hide-added hide-moved hide-context hide-duplicates`, `white-space: pre-wrap` on `.diff-line`).
- `scripts/Register-DailyTask.ps1`: Registers a Windows Scheduled Task (`conhost.exe --headless pwsh.exe ...`, `StartWhenAvailable = $true`, `Interactive`, `Limited`).
- `tests/RealDeletions.Tests.ps1`: Standalone unit tests (`Assert-Equals`).

## Rules & Verification

- `BEFORE` committing or pushing: verify zero personal paths, vault names, usernames, or private data exist anywhere in tracked/untracked files.
- `AFTER` code changes: run unit tests:
  ```powershell
  pwsh -NoProfile -File .\tests\RealDeletions.Tests.ps1
  ```
- Keep modules compact (`< 5 KB` target) and `README.md` strictly end-user focused.
