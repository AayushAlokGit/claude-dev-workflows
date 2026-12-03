<#
  Runs from the SessionStart hook. Prints the day's authoritative record so
  every session - in any repo - opens knowing the day.

  Precedence: once /work-checkout has consolidated today, that log wins and
  the inbox is shown only for notes captured since. A consolidated inbox is a
  superseded draft - printing it beside the log invites acting on TODOs the
  checkout already reconciled or dropped.

  Scope: does nothing unless the session's working directory is at or under
  the work root. The hook is registered in user settings, so it would
  otherwise fire for every unrelated project on this machine.
#>
$ErrorActionPreference = 'SilentlyContinue'
. (Join-Path $PSScriptRoot '..\lib\hooks-common.ps1')

$Root = Split-Path $PSScriptRoot -Parent          # <work root>\worklog

$hook = Read-HookInput
$cwd = if ($hook -and $hook.cwd) { $hook.cwd } else { (Get-Location).Path }
if (-not (Test-WorkScope $cwd)) { exit 0 }

if (-not (Test-Path $Root)) { exit 0 }

# Watermark that /work-checkout appends to the inbox when it consolidates.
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

if (-not $out.Count) { exit 0 }

$out += ""
$out += "_Worklog root: $Root - append ad-hoc notes with scripts\worklog-append.ps1_"
# Printed so /work-checkpoint can name this session's file even when the
# session id is not otherwise visible.
if ($hook -and $hook.session_id) {
  $out += "_This session's worklog id: $(Get-SessionShortId $hook.session_id)_"
}
Write-Output ($out -join "`r`n")
exit 0
