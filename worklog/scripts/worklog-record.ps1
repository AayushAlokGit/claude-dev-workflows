<#
  Turns worklog recording on for one session. Recording is opt-in: until this
  runs, the facts and checkpoint hooks ignore the session.

    powershell -NoProfile -ExecutionPolicy Bypass -File "<worklog root>\scripts\worklog-record.ps1" -SessionId <session uuid>

  Creates <worklog>\.state\recording-<short id> and today's session file if
  they do not exist. Safe to run again: it only reports that recording is on.
  Run by Claude when the user says "record this session", and by
  /work-checkpoint before it writes.
#>
param(
  [Parameter(Mandatory = $true)][string]$SessionId
)
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot '..\lib\hooks-common.ps1')

$Root   = Get-WorklogRoot
$short  = Get-SessionShortId $SessionId
$marker = Get-RecordingMarker $SessionId
$date   = Get-Date -Format 'yyyy-MM-dd'
$file   = Join-Path (Join-Path $Root $date) "session-$short.md"

$already = Test-Path $marker
$stateDir = Split-Path $marker -Parent
if (-not (Test-Path $stateDir)) { New-Item -ItemType Directory -Force -Path $stateDir | Out-Null }
Set-Content -Path $marker -Value (Get-Date).ToString('o') -Encoding utf8

if (-not (Test-Path $file)) {
  $dir = Split-Path $file -Parent
  if (-not (Test-Path $dir)) { New-Item -ItemType Directory -Force -Path $dir | Out-Null }
  Set-Content -Path $file -Value "# Session $short`r`n" -Encoding utf8
}

if ($already) { Write-Output "Worklog: already recording session $short - $file" }
else          { Write-Output "Worklog: now recording session $short - $file" }
