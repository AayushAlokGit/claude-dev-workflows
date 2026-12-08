<#
  Appends one line to today's worklog inbox.
  Shared across parallel sessions, so the write takes an exclusive file
  lock and retries rather than clobbering a concurrent writer.

  Example:
    powershell -NoProfile -ExecutionPolicy Bypass -File "<worklog>\scripts\worklog-append.ps1" `
      -Type TODO -Text "Check the nightly import handles the new CSV format" `
      -Ticket "PROJ-1234" -Repo "api" -SessionId "1a2b3c4d"
#>
[CmdletBinding()]
param(
  [Parameter(Mandatory=$true)][ValidateSet('TODO','NOTE','DISCOVERED','BLOCKER')][string]$Type,
  [Parameter(Mandatory=$true)][string]$Text,
  [string]$Ticket = '',
  [string]$Repo = '',
  [string]$SessionId = '',
  [string]$Date = ''
)

$ErrorActionPreference = 'Stop'
$Root = Split-Path $PSScriptRoot -Parent   # worklog\ - scripts live in worklog\scripts

if (-not $Date) { $Date = Get-Date -Format 'yyyy-MM-dd' }
$dir = Join-Path $Root $Date
if (-not (Test-Path $dir)) { New-Item -ItemType Directory -Force -Path $dir | Out-Null }
$file = Join-Path $dir 'inbox.md'

if (-not (Test-Path $file)) {
  $pretty = ([datetime]::ParseExact($Date,'yyyy-MM-dd',$null)).ToString('ddd d MMM yyyy')
  $header = "# Inbox - $pretty`r`n`r`nAd-hoc notes and TODOs captured during sessions.`r`n`r`n"
  # CreateNew, not Set-Content: two first-writers of the day can both see "no
  # file", and an overwrite would truncate the other's entry. CreateNew fails
  # for the loser, who then just appends below the winner's header.
  try {
    $fs = [System.IO.File]::Open($file, [System.IO.FileMode]::CreateNew, [System.IO.FileAccess]::Write, [System.IO.FileShare]::None)
    $bytes = (New-Object System.Text.UTF8Encoding($false)).GetBytes($header)
    $fs.Write($bytes, 0, $bytes.Length); $fs.Close()
  } catch [System.IO.IOException] { }
}

# TODOs get a checkbox so they arrive in Notion as tickable boxes.
$time = Get-Date -Format 'HH:mm'
$box  = if ($Type -eq 'TODO') { '- [ ] ' } else { '- ' }
$tick = if ($Ticket) { "$Ticket - " } else { '' }
$line = "$box**$Type** $time - $tick$Text"

$meta = @()
if ($Repo)      { $meta += $Repo }
if ($SessionId) { $meta += "session $SessionId" }
if ($meta.Count) { $line += "`r`n      _" + ($meta -join ' - ') + "_" }

# Exclusive lock (FileShare.None) + retry: a concurrent writer gets an
# IOException, waits 50 ms and tries again, so no line is ever lost.
$attempt = 0
while ($true) {
  try {
    $fs = [System.IO.File]::Open($file, [System.IO.FileMode]::Append, [System.IO.FileAccess]::Write, [System.IO.FileShare]::None)
    $sw = New-Object System.IO.StreamWriter($fs, (New-Object System.Text.UTF8Encoding($false)))
    $sw.WriteLine($line)
    $sw.Flush(); $sw.Close(); $fs.Close()
    break
  } catch [System.IO.IOException] {
    $attempt++
    if ($attempt -gt 60) { throw "worklog-append: could not lock $file after 60 attempts" }
    Start-Sleep -Milliseconds 50
  }
}

# Echo the written line so a silent failure is impossible.
Write-Output $line
