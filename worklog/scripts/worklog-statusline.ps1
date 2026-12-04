<#
  Status line (Claude Code and GitHub Copilot CLI): shows, for the whole
  session, whether this session is being recorded to the worklog - and if so,
  which file it writes to; if not, how to start. Pinned under the prompt, so
  it is always visible, unlike the one-off SessionStart notice.

  Registered as "statusLine" in ~\.claude\settings.json (and, for Copilot,
  ~\.copilot\settings.json) by install.ps1 -RegisterHooks, only when no other
  status line is set. Outside the work root it prints nothing.

  Must be fast and must never fail: it runs on every status refresh.
#>
$ErrorActionPreference = 'SilentlyContinue'
. (Join-Path $PSScriptRoot '..\lib\hooks-common.ps1')

# Claude Code sends workspace.current_dir + session_id; GitHub Copilot CLI's
# status JSON may use cwd / sessionId (unverified) - accept any of them, and
# fall back to the current directory, which is the session's for both.
$in  = Read-HookInput
if (-not $in) { exit 0 }
$cwd = Get-HookCwd $in
if (-not $cwd) { $cwd = (Get-Location).Path }
$sid = Get-HookSessionId $in
if (-not $sid -or -not (Test-WorkScope $cwd)) { exit 0 }

$e      = [char]27
$bold   = "$e[1m"
$green  = "$e[1;97;42m"     # bold white on green
$yellow = "$e[1;30;43m"     # bold black on yellow
$reset  = "$e[0m"

$short = Get-SessionShortId $sid
if (Test-SessionRecording $sid) {
  $root = Get-WorklogRoot
  $file = Join-Path $root ("{0}\session-{1}.md" -f (Get-Date -Format 'yyyy-MM-dd'), $short)
  if (-not (Test-Path $file)) {
    # Resumed from an earlier day: point at the newest file for this session.
    $f = Get-ChildItem (Join-Path $root "*\session-$short.md") | Sort-Object FullName -Descending | Select-Object -First 1
    if ($f) { $file = $f.FullName }
  }
  Write-Output ("{0} WORKLOG: RECORDING {1} {2}session {3}{4} - {5}" -f $green, $reset, $bold, $short, $reset, $file)
} else {
  Write-Output ("{0} WORKLOG: NOT RECORDING {1} {2}Say ""record this session"" to start.{3}" -f $yellow, $reset, $bold, $reset)
}
exit 0
