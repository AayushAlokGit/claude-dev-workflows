<#
  Runs from the SessionEnd / PreCompact hooks. Records only facts a script
  can get right - repo, branch, commits, changed files. No interpretation.
  Writes to a per-session file, so it never races another session.

  Scope: does nothing unless the session's working directory is at or under
  the work root. The hook is registered in user settings, so it would
  otherwise fire for every unrelated project on this machine.
#>
$ErrorActionPreference = 'Continue'
. (Join-Path $PSScriptRoot '..\lib\hooks-common.ps1')

$Root = Split-Path $PSScriptRoot -Parent          # <work root>\worklog

$hook = Read-HookInput
if (-not $hook) { exit 0 }
$cwd   = Get-HookCwd $hook
$sid   = Get-HookSessionId $hook
$event = Get-HookEventName $hook
if (-not $cwd -or -not (Test-Path $cwd)) { exit 0 }
if (-not (Test-WorkScope $cwd)) { exit 0 }
# Opt-in: only sessions the user chose to record (see worklog-record.ps1).
if (-not (Test-SessionRecording $sid)) { exit 0 }

$short = Get-SessionShortId $sid
$date  = Get-Date -Format 'yyyy-MM-dd'
$dir   = Join-Path $Root $date
if (-not (Test-Path $dir)) { New-Item -ItemType Directory -Force -Path $dir | Out-Null }
$file  = Join-Path $dir "session-$short.md"

Push-Location $cwd
$inRepo = (& git rev-parse --is-inside-work-tree 2>$null) -eq 'true'
if ($inRepo) {
  $repoRoot = (& git rev-parse --show-toplevel 2>$null)
  $repo     = if ($repoRoot) { Split-Path $repoRoot -Leaf } else { Split-Path $cwd -Leaf }
  $branch   = (& git rev-parse --abbrev-ref HEAD 2>$null)
  $commits  = @(& git --no-pager log --since=midnight --pretty=format:'%h %s' 2>$null)
  $dirty    = @(& git status --porcelain 2>$null).Count
} else {
  $repo = Split-Path $cwd -Leaf; $branch = ''; $commits = @(); $dirty = 0
}
Pop-Location

if (-not (Test-Path $file)) {
  Set-Content -Path $file -Value "# Session $short`r`n" -Encoding utf8
}

$lines = @()
$lines += ""
$lines += "## Facts - $(Get-Date -Format 'HH:mm') ($event)"
$repoLine = "- repo: $repo"
if ($branch) { $repoLine += " - branch ``$branch``" }
$lines += $repoLine
if ($commits.Count) {
  $lines += "- commits today:"
  foreach ($c in $commits) { $lines += "  - ``$c``" }
} else {
  $lines += "- commits today: none"
}
if ($dirty -gt 0) { $lines += "- uncommitted files: $dirty" }

Add-Content -Path $file -Value ($lines -join "`r`n") -Encoding utf8
exit 0
