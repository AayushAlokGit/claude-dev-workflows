<#
  Verifies the worklog system is wired up correctly. Read-only - checks things
  exist and point where they should; changes nothing (the writability probe
  creates and deletes one temporary file).

  Run it from anywhere:
    powershell -NoProfile -File "<worklog root>\scripts\worklog-selfcheck.ps1"

  Every check names the file it looked at, so a failure says where to go next.
#>
$ErrorActionPreference = 'SilentlyContinue'
. (Join-Path $PSScriptRoot '..\lib\hooks-common.ps1')

$Worklog  = Get-WorklogRoot
$WorkRoot = Get-WorkRoot
$Settings = Join-Path $HOME '.claude\settings.json'
$Skills   = Join-Path $HOME '.claude\skills'
$Claude   = Join-Path $HOME '.claude.json'
$CfgPath  = Join-Path $WorkRoot 'workflows.config.json'

$pass = 0; $fail = 0
function Check($label, $ok, $detail) {
  if ($ok) { $script:pass++; $mark = '  OK  ' } else { $script:fail++; $mark = ' FAIL ' }
  Write-Output ("[{0}] {1}{2}" -f $mark, $label.PadRight(34), $detail)
}
# Optional pieces: reported, never counted as a failure.
function Info($label, $detail) {
  Write-Output ("[{0}] {1}{2}" -f ' INFO ', $label.PadRight(34), $detail)
}

Write-Output ""
Write-Output "Worklog self-check - $(Get-Date -Format 'ddd d MMM yyyy HH:mm')"
Write-Output ("Work root:    $WorkRoot")
Write-Output ("Worklog root: $Worklog")
Write-Output ("-" * 78)

# --- files -------------------------------------------------------------------
foreach ($s in 'worklog-append.ps1','worklog-context.ps1','worklog-session-facts.ps1','worklog-checkpoint-gate.ps1','worklog-record.ps1','worklog-statusline.ps1') {
  Check "script: $s" (Test-Path (Join-Path $Worklog "scripts\$s")) ''
}
Check "shared library" (Test-Path (Join-Path $Worklog 'lib\hooks-common.ps1')) 'lib\hooks-common.ps1'
Check "design doc" (Test-Path (Join-Path $Worklog 'DESIGN.md')) 'DESIGN.md'
Check "improvement log" (Test-Path (Join-Path $Worklog 'IMPROVEMENTS.md')) 'IMPROVEMENTS.md'

# --- config ------------------------------------------------------------------
$cfg = Get-WorkflowsConfig
if ($cfg) {
  $iv = if ($cfg.checkpointIntervalMinutes) { "checkpoint every $($cfg.checkpointIntervalMinutes) min" } else { 'no checkpointIntervalMinutes - default 60' }
  Check "config file" $true "workflows.config.json ($iv)"
} elseif (Test-Path $CfgPath) {
  Check "config file" $false "$CfgPath is not valid JSON (backslashes must be doubled)"
} else {
  Check "config file" $false "$CfgPath missing - run install.ps1 (scripts fall back to defaults)"
}

# --- hooks -------------------------------------------------------------------
# A user may have other hooks on the same event, so look through every command
# registered for it, not just the first.
$expected = [ordered]@{
  SessionStart = 'worklog-context.ps1'
  SessionEnd   = 'worklog-session-facts.ps1'
  PreCompact   = 'worklog-session-facts.ps1'
  Stop         = 'worklog-checkpoint-gate.ps1'
}
$sj = $null
try { $sj = Get-Content $Settings -Raw -Encoding utf8 | ConvertFrom-Json } catch {}
if (-not $sj) {
  Check "user settings readable" $false $Settings
} else {
  foreach ($e in $expected.Keys) {
    $want = $expected[$e]
    $ok   = $false
    foreach ($group in @($sj.hooks.$e)) {
      foreach ($h in @($group.hooks)) {
        $cmd = [string]$h.command
        if (-not $cmd) { continue }
        # Pull the script path out of the command line (quoted or bare) and
        # confirm it is THIS worklog's copy and exists - a hook left pointing
        # at an old or moved copy would run the wrong scripts silently.
        $m = [regex]::Match($cmd, '"([^"]+\.ps1)"')
        if (-not $m.Success) { $m = [regex]::Match($cmd, '(\S+\.ps1)') }
        if ($m.Success) {
          $p    = $m.Groups[1].Value
          $mine = Join-Path $Worklog "scripts\$want"
          if ($p -ieq $mine -and (Test-Path $p)) { $ok = $true }
        }
      }
    }
    Check "hook: $e" $ok $(if ($ok) { "registered, $want found" } else { "no command pointing at scripts\$want in this worklog - run install.ps1 -RegisterHooks" })
  }
  # Optional: another status line may already be in use.
  $sl = [string]$sj.statusLine.command
  if ($sl -and $sl.ToLower().Contains((Join-Path $Worklog 'scripts\worklog-statusline.ps1').ToLower())) {
    Check "status line (recording state)" $true 'worklog-statusline.ps1'
  } else {
    Info "status line (recording state)" $(if ($sl) { 'another status line is set - recording state shows only at session start' } else { 'not set - run install.ps1 -RegisterHooks' })
  }
}

# --- skills ------------------------------------------------------------------
foreach ($k in 'work-checkpoint','work-checkout','work-standup','work-sync-notion') {
  $f  = Join-Path $Skills "$k\SKILL.md"
  $ok = Test-Path $f
  $detail = ''
  # An installed skill that still holds placeholder tokens was copied, not installed.
  if ($ok -and ((Get-Content $f -Raw -Encoding utf8) -match '\{\{[A-Z_]+\}\}')) {
    $ok = $false; $detail = 'still contains unreplaced placeholders - re-run install.ps1'
  }
  Check "skill: $k" $ok $detail
}

# --- MCP servers -------------------------------------------------------------
# Deliberately NOT ConvertFrom-Json. PowerShell 5.1 treats JSON keys as
# case-insensitive and throws on .claude.json, which can hold project entries
# differing only by drive-letter case ("C:/..." and "c:/..."). Matching the
# server entry directly avoids parsing the whole file.
$raw = Get-Content $Claude -Raw -Encoding utf8
function Find-Mcp($name) {
  if (-not $raw) { return '' }
  $mm = [regex]::Match($raw, '(?i)"[^"]*' + $name + '[^"]*"\s*:\s*\{[^{}]*?"(?:url|command)"\s*:\s*"([^"]+)"')
  if ($mm.Success) { return $mm.Groups[1].Value }
  return ''
}
$atl = Find-Mcp 'atlassian'
Check "mcp server: atlassian" ([bool]$atl) $(if ($atl) { $atl } else { 'not configured - /work-standup needs it for titles and statuses' })
$ntn = Find-Mcp 'notion'
if ($ntn) { Check "mcp server: notion" $true $ntn }
else      { Info  "mcp server: notion" 'optional, not configured - only /work-sync-notion uses it' }
Write-Output "        (configured != authenticated - run /mcp to confirm the login."
Write-Output "         claude.ai connectors do not appear in .claude.json; /mcp lists them.)"

# --- writability -------------------------------------------------------------
# Probe in the worklog root itself, so the check does not create today's folder.
$probe = Join-Path $Worklog '.selfcheck'
try {
  Set-Content -Path $probe -Value 'x' -Encoding utf8 -ErrorAction Stop
  Remove-Item $probe -Force -ErrorAction Stop
  Check "worklog is writable" $true $Worklog
} catch {
  Check "worklog is writable" $false $_.Exception.Message
}

# --- today's state -----------------------------------------------------------
$date  = Get-Date -Format 'yyyy-MM-dd'
$inbox = Join-Path $Worklog "$date\inbox.md"
$daily = Join-Path $Worklog "daily\$date.md"
$sess  = @(Get-ChildItem (Join-Path $Worklog $date) -Filter 'session-*.md')
Write-Output ("-" * 78)
Write-Output ("Today: inbox {0} | session files {1} | consolidated {2}" -f `
  $(if (Test-Path $inbox) { 'yes' } else { 'not yet' }), $sess.Count,
  $(if (Test-Path $daily) { 'yes' } else { 'not yet - run /work-checkout' }))

$last = Get-ChildItem (Join-Path $Worklog 'daily') -Filter '*.md' | Sort-Object Name -Descending | Select-Object -First 1
if ($last) { Write-Output ("Most recent consolidated log: " + $last.BaseName) }

Write-Output ("-" * 78)
Write-Output ("$pass passed, $fail failed")
if ($fail -gt 0) { Write-Output "Something is wrong - see worklog\DESIGN.md for what each piece does." }
Write-Output ""
