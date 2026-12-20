[CmdletBinding()]
param(
    [string]$TaskName = 'GitRealDeletions-Daily',
    [Parameter(Mandatory)][string]$RepoPath,
    [string]$Time = '17:00',
    [string]$StateFile,
    [string]$OutputPath,
    [switch]$CheckRepoDuplicates,
    [string[]]$ExcludePath = @()
)

$ErrorActionPreference = 'Stop'

$repoRoot = Split-Path -Parent $PSScriptRoot
$entryScript = Join-Path $repoRoot 'Get-RealDeletions.ps1'
if (-not (Test-Path -LiteralPath $entryScript -PathType Leaf)) {
    throw "Entry script not found: $entryScript"
}

$pwshCandidates = @(
    (Join-Path $env:LOCALAPPDATA 'Microsoft\WindowsApps\pwsh.exe'),
    (Get-Command pwsh -ErrorAction SilentlyContinue).Source
) | Where-Object { $_ -and (Test-Path -LiteralPath $_) }

$pwshExe = $pwshCandidates | Select-Object -First 1
if (-not $pwshExe) {
    throw 'PowerShell 7 (pwsh.exe) not found.'
}

$argParts = @(
    '--headless',
    """$pwshExe""",
    '-NoProfile',
    '-NonInteractive',
    '-ExecutionPolicy', 'Bypass',
    '-File', """$entryScript""",
    '-RepoPath', """$RepoPath""",
    '-OpenBrowser'
)
if ($StateFile) { $argParts += @('-StateFile', """$StateFile""") }
if ($OutputPath) { $argParts += @('-OutputPath', """$OutputPath""") }
if ($CheckRepoDuplicates) { $argParts += '-CheckRepoDuplicates' }
$cleanExcludes = @($ExcludePath | ForEach-Object { $_ -split ',' } | ForEach-Object { $_.Trim() } | Where-Object { $_ })
if ($cleanExcludes.Count -gt 0) { $argParts += @('-ExcludePath', """$($cleanExcludes -join ',')""") }

$action = New-ScheduledTaskAction -Execute 'C:\Windows\System32\conhost.exe' -Argument ($argParts -join ' ') -WorkingDirectory $repoRoot
$trigger = New-ScheduledTaskTrigger -Daily -At $Time
$principal = New-ScheduledTaskPrincipal -UserId $env:USERNAME -LogonType Interactive -RunLevel Limited
$settings = New-ScheduledTaskSettingsSet `
    -StartWhenAvailable `
    -AllowStartIfOnBatteries `
    -DontStopIfGoingOnBatteries `
    -ExecutionTimeLimit (New-TimeSpan -Minutes 10) `
    -MultipleInstances IgnoreNew

Register-ScheduledTask -TaskName $TaskName -Action $action -Trigger $trigger -Principal $principal -Settings $settings -Force | Out-Null
Write-Output "Registered scheduled task '\$TaskName' daily at $Time (StartWhenAvailable = true)."
