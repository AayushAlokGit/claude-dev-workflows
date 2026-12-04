<#
  Runs from the Stop hook, after every reply. Almost always exits immediately -
  it only asks for a checkpoint when enough time has passed AND real work has
  happened since the last one.

  State lives in worklog\.state\checkpoint-<session>.json, per session, so
  parallel sessions keep independent cadences and never race.

  Gates, in order of cost - cheapest first:
    1. stop_hook_active   - already inside a Stop hook; never recurse
    2. scope              - session must be at or under the work root
    2b. opt-in            - session must be recording (worklog-record.ps1)
    3. interval           - checkpointIntervalMinutes since the last checkpoint
    4. evidence of work   - new commits, or uncommitted changes

  The interval comes from checkpointIntervalMinutes in
  <work root>\workflows.config.json (default 60). See IMPROVEMENTS.md before
  changing it - the right value is an empirical question, not a guess.
#>
$DefaultIntervalMinutes = 60

$ErrorActionPreference = 'Continue'
. (Join-Path $PSScriptRoot '..\lib\hooks-common.ps1')

$Root = Split-Path $PSScriptRoot -Parent          # <work root>\worklog

$hook = Read-HookInput
if (-not $hook) { exit 0 }

# 1. Never recurse into ourselves.
if ($hook.stop_hook_active -eq $true -or $hook.stopHookActive -eq $true) { exit 0 }

$cwd = Get-HookCwd $hook
$sid = Get-HookSessionId $hook
if (-not $cwd -or -not (Test-Path $cwd)) { exit 0 }

# 2. Only sessions under the work root.
if (-not (Test-WorkScope $cwd)) { exit 0 }

# 2b. Opt-in: never ask an unrecorded session for a checkpoint.
if (-not (Test-SessionRecording $sid)) { exit 0 }

# Read the interval only after the cheap gates, so unrelated sessions never
# pay for a file read. A missing or non-positive value falls back to the default.
$IntervalMinutes = $DefaultIntervalMinutes
$cfg = Get-WorkflowsConfig
if ($cfg -and $cfg.checkpointIntervalMinutes) {
  $n = 0
  if ([int]::TryParse([string]$cfg.checkpointIntervalMinutes, [ref]$n) -and $n -gt 0) { $IntervalMinutes = $n }
}

$short = Get-SessionShortId $sid
$stateDir = Join-Path $Root '.state'
if (-not (Test-Path $stateDir)) { New-Item -ItemType Directory -Force -Path $stateDir | Out-Null }
$stateFile = Join-Path $stateDir "checkpoint-$short.json"

$now = Get-Date
$state = $null
if (Test-Path $stateFile) {
  try { $state = Get-Content $stateFile -Raw -Encoding utf8 | ConvertFrom-Json } catch { $state = $null }
}

# 3. Interval. A session with no prior checkpoint starts its clock now rather
#    than firing immediately - the first minutes of a session have nothing to say.
if (-not $state) {
  [ordered]@{ lastRun = $now.ToString('o'); lastSha = '' } |
    ConvertTo-Json | Set-Content $stateFile -Encoding utf8
  exit 0
}

$lastRun = try { [datetime]::Parse($state.lastRun) } catch { $now }
if (($now - $lastRun).TotalMinutes -lt $IntervalMinutes) { exit 0 }

# 4. Evidence of work. In a repo, require commits or uncommitted changes.
#    Outside a repo there is no signal, so time alone decides - better to ask
#    occasionally than to stay silent because we cannot see the work.
Push-Location $cwd
$inRepo = (& git rev-parse --is-inside-work-tree 2>$null) -eq 'true'
$headSha = ''
$worked  = $true
if ($inRepo) {
  $headSha = (& git rev-parse HEAD 2>$null)
  $dirty   = @(& git status --porcelain 2>$null).Count
  $worked  = ($dirty -gt 0) -or ($headSha -and $headSha -ne $state.lastSha)
}
Pop-Location

# Deliberately do NOT update lastRun when there is no evidence - so the moment
# work does appear, the checkpoint fires rather than waiting another interval.
if (-not $worked) { exit 0 }

[ordered]@{ lastRun = $now.ToString('o'); lastSha = $headSha } |
  ConvertTo-Json | Set-Content $stateFile -Encoding utf8

$mins   = [int](($now - $lastRun).TotalMinutes)
$reason = "About $mins minutes of work since the last worklog checkpoint. " +
          "Invoke the work-checkpoint skill now: update the per-ticket " +
          "block(s) in this session's worklog file for what has been done " +
          "since, making sure Next: reflects the real next step. This " +
          "session's id is $sid. Keep it brief, then carry on with what you " +
          "were doing. If nothing meaningful has happened, say so in one " +
          "line and write nothing."

if (Test-CopilotHarness) {
  # GitHub Copilot CLI: the classic Claude Stop shape - "block" the stop and
  # hand the reason back to the model. Verified on Copilot CLI 1.0.118: this
  # continues the turn; hookSpecificOutput.continueWorking is ignored there.
  $out = [ordered]@{ decision = 'block'; reason = $reason }
} else {
  $out = [ordered]@{
    hookSpecificOutput = [ordered]@{
      hookEventName         = 'Stop'
      continueWorking       = $true
      continueWorkingReason = $reason
    }
  }
}
$out | ConvertTo-Json -Depth 5 -Compress
exit 0
