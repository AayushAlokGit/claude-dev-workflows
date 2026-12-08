<#
  Runs from the SessionStart hook. Prints the day's authoritative record so
  every session - in any repo - opens knowing the day.

  Precedence: once /work-eod has consolidated today, that log wins and
  the inbox is shown only for notes captured since. A consolidated inbox is a
  superseded draft - printing it beside the log invites acting on TODOs the
  checkout already reconciled or dropped.

  Scope: does nothing unless the session's working directory is at or under
  the work root. The hook is registered in user settings, so it would
  otherwise fire for every unrelated project on this machine.

  Opt-in: a session that is not recording (see worklog-record.ps1) gets only
  a notice telling the user how to start - no log is loaded into it. A
  session that is recording (e.g. resumed) is told where its log file is.
  Output is hook JSON: systemMessage is shown to the user, additionalContext
  goes to the assistant. The same shape is emitted for Claude Code and GitHub
  Copilot CLI, so the wording addresses "the assistant", never a product.
#>
$ErrorActionPreference = 'SilentlyContinue'
. (Join-Path $PSScriptRoot '..\lib\hooks-common.ps1')

$Root = Split-Path $PSScriptRoot -Parent          # <work root>\worklog

$hook = Read-HookInput
$cwd = Get-HookCwd $hook
if (-not $cwd) { $cwd = (Get-Location).Path }
if (-not (Test-WorkScope $cwd)) { exit 0 }

if (-not (Test-Path $Root)) { exit 0 }

$sid = Get-HookSessionId $hook
if (-not $sid) { exit 0 }      # no id, nothing can be recorded or named

Remove-StaleSessionState

function Write-HookResult([string]$UserMessage, [string]$ClaudeContext) {
  if (Test-CopilotHarness) {
    # Copilot CLI 1.0.118 (verified): only TOP-LEVEL additionalContext reaches
    # the model; hookSpecificOutput.additionalContext and plain stdout are ignored.
    [ordered]@{
      systemMessage     = $UserMessage
      additionalContext = $ClaudeContext
    } | ConvertTo-Json -Depth 5 -Compress
    return
  }
  [ordered]@{
    systemMessage      = $UserMessage
    hookSpecificOutput = [ordered]@{
      hookEventName     = 'SessionStart'
      additionalContext = $ClaudeContext
    }
  } | ConvertTo-Json -Depth 5 -Compress
}

$short     = Get-SessionShortId $sid
$recordCmd = "powershell -NoProfile -ExecutionPolicy Bypass -File `"$Root\scripts\worklog-record.ps1`" -SessionId $sid"

# Shared session context: the user's own notes for every in-scope session,
# recorded or not (e.g. which knowledge bases and tool repos to use). Read from
# contextFile in workflows.config.json, else <work root>\session-context.md.
# No file = nothing added. Capped so it cannot crowd the context window.
$sessionContext = ''
$cfg = Get-WorkflowsConfig
$ctxPath = if ($cfg -and $cfg.contextFile) { [string]$cfg.contextFile } else { 'session-context.md' }
if (-not [IO.Path]::IsPathRooted($ctxPath)) { $ctxPath = Join-Path (Get-WorkRoot) $ctxPath }
if (Test-Path $ctxPath -PathType Leaf) {
  $ctxLines = @(Get-Content $ctxPath -Encoding utf8 | Select-Object -First 150)
  if ($ctxLines.Count) {
    $sessionContext = "## Session context (from $ctxPath)`r`n" + ($ctxLines -join "`r`n") + "`r`n`r`n"
  }
}

if (-not (Test-SessionRecording $sid)) {
  Write-HookResult `
    ">>> WORKLOG: NOT RECORDING this session. Say ""record this session"" to start. <<<" `
    ($sessionContext + "Worklog: this session ($short, session id $sid) is NOT being recorded. If the user asks " +
     "the assistant to record it (e.g. ""record this session""), the assistant runs: $recordCmd " +
     "- and echoes its output line. Otherwise the assistant does not bring up the worklog, " +
     "and writes no worklog files for this session.")
  exit 0
}

# Recording (a resumed session, or one switched on earlier): refresh the
# marker so stale-state cleanup leaves it alone, and find its log file.
(Get-Item (Get-RecordingMarker $sid)).LastWriteTime = Get-Date
$logFile = Get-ChildItem (Join-Path $Root "*\session-$short.md") |
           Sort-Object FullName -Descending | Select-Object -First 1
$logPath = if ($logFile) { $logFile.FullName } else { '(no file yet - created at the first checkpoint)' }

# Watermark that /work-eod appends to the inbox when it consolidates.
$ConsolidatedMarker = '<!-- consolidated'

function Get-InboxEntriesSinceCheckout {
  <#
    Inbox lines captured after the day was consolidated. Prefers the checkout
    watermark; falls back to each entry's own HH:mm for inboxes written before
    the watermark existed.
  #>
  param([string]$Path, [datetime]$CheckoutTime)

  $lines = @(Get-Content $Path -Encoding utf8)
  if (-not $lines.Count) { return @() }

  # The LAST watermark wins: re-running checkout appends another one.
  $markerAt = -1
  for ($i = 0; $i -lt $lines.Count; $i++) {
    if ($lines[$i].TrimStart().StartsWith($ConsolidatedMarker)) { $markerAt = $i }
  }
  if ($markerAt -ge 0) {
    if ($markerAt -ge $lines.Count - 1) { return @() }
    return @($lines[($markerAt + 1)..($lines.Count - 1)])
  }

  # No watermark: keep entries stamped at or after the checkout, plus their
  # indented continuation lines.
  $kept = @()
  $keeping = $false
  foreach ($line in $lines) {
    if ($line -match '^\s*-\s') {
      $keeping = $false
      if ($line -match '\b(\d{1,2}):(\d{2})\b') {
        $entry = $CheckoutTime.Date.AddHours([int]$Matches[1]).AddMinutes([int]$Matches[2])
        if ($entry -ge $CheckoutTime) { $keeping = $true }
      }
      if ($keeping) { $kept += $line }
    }
    elseif ($keeping) { $kept += $line }
  }
  return $kept
}

$date = Get-Date -Format 'yyyy-MM-dd'
$out  = @()

$inbox = Join-Path (Join-Path $Root $date) 'inbox.md'
$today = Join-Path (Join-Path $Root 'daily') "$date.md"

if (Test-Path $today) {
  $log = Get-Item $today
  $out += "## Today's consolidated log ($date, checked out $($log.LastWriteTime.ToString('HH:mm')))"
  $out += "_This supersedes today's inbox - the TODOs below are the reconciled ones._"
  $out += ""
  $out += (Get-Content $log.FullName -Encoding utf8 | Select-Object -First 120)

  if (Test-Path $inbox) {
    $fresh = @(Get-InboxEntriesSinceCheckout -Path $inbox -CheckoutTime $log.LastWriteTime)
    if ($fresh.Count) {
      $out += ""
      $out += "## Inbox notes captured since checkout"
      $out += ($fresh | Select-Object -First 40)
    }
  }
}
else {
  if (Test-Path $inbox) {
    $out += "## Today's worklog inbox ($date)"
    $out += (Get-Content $inbox -Encoding utf8 | Select-Object -First 80)
  }

  # Most recent consolidated day, excluding today.
  $prev = Get-ChildItem (Join-Path $Root 'daily') -Filter '*.md' |
          Where-Object { $_.BaseName -lt $date } |
          Sort-Object Name -Descending | Select-Object -First 1
  if ($prev) {
    $out += ""
    $out += "## Most recent consolidated log ($($prev.BaseName))"
    $out += (Get-Content $prev.FullName -Encoding utf8 | Select-Object -First 100)
  }
}

$out += ""
$out += "_Worklog root: $Root - append ad-hoc notes with scripts\worklog-append.ps1_"
# Printed so /work-checkpoint can name this session's file even when the
# session id is not otherwise visible.
$out += "_This session IS being recorded. Worklog id: $short (session id $sid) - log file: $($logPath)_"

Write-HookResult ">>> WORKLOG: RECORDING this session ($short). Log: $logPath <<<" ($sessionContext + ($out -join "`r`n"))
exit 0
