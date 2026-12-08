<#
  Verifies the worklog system is wired up correctly. Read-only - checks things
  exist and point where they should; changes nothing (the writability probe
  creates and deletes one temporary file).

  Run it from anywhere:
    powershell -NoProfile -ExecutionPolicy Bypass -File "<worklog root>\scripts\worklog-selfcheck.ps1"

  Every check names the file it looked at, so a failure says where to go next.

  -Target claude (default) checks the Claude Code wiring (~\.claude);
  -Target copilot checks the GitHub Copilot CLI wiring (~\.copilot: skills,
  hooks\worklog.json, statusLine, instructions block, MCP via
  `copilot mcp list`); -Target both checks both.
#>
param([ValidateSet('claude','copilot','both')][string]$Target = 'claude')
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
Write-Output ("Repos root:   $(Get-ReposRoot)")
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

$expected = [ordered]@{
  SessionStart = 'worklog-context.ps1'
  SessionEnd   = 'worklog-session-facts.ps1'
  PreCompact   = 'worklog-session-facts.ps1'
  Stop         = 'worklog-checkpoint-gate.ps1'
}
# True when a hook command line runs THIS worklog's copy of $want, and it
# exists - a hook left pointing at an old or moved copy would run the wrong
# scripts silently.
function Test-HookCommand([string]$cmd, [string]$want) {
  if (-not $cmd) { return $false }
  $m = [regex]::Match($cmd, '"([^"]+\.ps1)"')
  if (-not $m.Success) { $m = [regex]::Match($cmd, '(\S+\.ps1)') }
  if (-not $m.Success) { return $false }
  $p = $m.Groups[1].Value
  return (($p -ieq (Join-Path $Worklog "scripts\$want")) -and (Test-Path $p))
}
function Test-SkillFile($label, $f) {
  $ok = Test-Path $f
  $detail = $(if ($ok) { '' } else { "missing: $f - run install.ps1" })
  # An installed skill that still holds placeholder tokens was copied, not installed.
  if ($ok -and ((Get-Content $f -Raw -Encoding utf8) -match '\{\{[A-Z_]+\}\}')) {
    $ok = $false; $detail = 'still contains unreplaced placeholders - re-run install.ps1'
  }
  Check $label $ok $detail
}

if ($Target -ne 'copilot') {
Write-Output "--- Claude Code ($HOME\.claude)"
# --- hooks -------------------------------------------------------------------
# A user may have other hooks on the same event, so look through every command
# registered for it, not just the first.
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
        if (Test-HookCommand ([string]$h.command) $want) { $ok = $true }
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
foreach ($k in 'work-checkpoint','work-eod','work-standup','work-sync-notion') {
  Test-SkillFile "skill: $k" (Join-Path $Skills "$k\SKILL.md")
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
}

# --- GitHub Copilot CLI ------------------------------------------------------
if ($Target -ne 'claude') {
  $Cop = Join-Path $HOME '.copilot'
  Write-Output "--- GitHub Copilot CLI ($Cop)"

  # Hooks: ~\.copilot\hooks\*.json, plus inline "hooks" in settings.json.
  # Commands may sit under powershell / command / bash keys.
  $csj = $null
  $csPath = Join-Path $Cop 'settings.json'
  if (Test-Path $csPath) { try { $csj = Get-Content $csPath -Raw -Encoding utf8 | ConvertFrom-Json } catch {} }
  $hookDocs = @()
  foreach ($hf in @(Get-ChildItem (Join-Path $Cop 'hooks') -Filter '*.json' -File)) {
    try { $hookDocs += (Get-Content $hf.FullName -Raw -Encoding utf8 | ConvertFrom-Json) } catch { Info "hooks file unreadable" $hf.FullName }
  }
  if ($csj -and $csj.hooks) { $hookDocs += [pscustomobject]@{ hooks = $csj.hooks } }
  foreach ($e in $expected.Keys) {
    $want = $expected[$e]; $ok = $false
    foreach ($d in $hookDocs) {
      foreach ($h in @($d.hooks.$e)) {
        foreach ($c in @($h.powershell, $h.command, $h.bash) + @($h.hooks | ForEach-Object { $_.command })) {
          if (Test-HookCommand ([string]$c) $want) { $ok = $true }
        }
      }
    }
    Check "copilot hook: $e" $ok $(if ($ok) { "registered, $want found" } else { "no hook in $Cop\hooks\*.json pointing at scripts\$want - run install.ps1 -Target copilot -RegisterHooks" })
  }

  $csl = if ($csj -and $csj.statusLine) { [string]$csj.statusLine.command } else { '' }
  if ($csl -and $csl.ToLower().Contains((Join-Path $Worklog 'scripts\worklog-statusline.ps1').ToLower())) {
    Check "copilot status line" $true 'worklog-statusline.ps1 (stdin shape unverified - see DESIGN.md)'
  } else {
    Info "copilot status line" $(if ($csl) { 'another status line is set' } elseif (Test-Path $csPath) { "not set in $csPath" } else { "$csPath missing - run install.ps1 -Target copilot -RegisterHooks" })
  }

  foreach ($k in 'work-checkpoint','work-eod','work-standup','work-sync-notion') {
    Test-SkillFile "copilot skill: $k" (Join-Path $Cop "skills\$k\SKILL.md")
  }

  $instr = Join-Path $Cop 'copilot-instructions.md'
  $iraw  = [string](Get-Content $instr -Raw -Encoding utf8)
  $iok   = $iraw.Contains('<!-- claude-dev-workflows:begin -->') -and $iraw.Contains("$Worklog\scripts\worklog-record.ps1")
  Check "copilot instructions block" $iok $(if ($iok) { $instr } else { "no worklog block in $instr - run install.ps1 -Target copilot" })

  # `copilot mcp list` needs no login; fall back to mcp-config.json.
  $ml = ''
  if (Get-Command copilot) { $ml = (& copilot mcp list 2>$null) -join "`n" }
  if (-not $ml) { $ml = [string](Get-Content (Join-Path $Cop 'mcp-config.json') -Raw -Encoding utf8) }
  $atlOk = $ml -match '(?im)^\s*"?atlassian\b'
  Check "copilot mcp server: atlassian" $atlOk $(if ($atlOk) { 'listed by copilot mcp list' } else { 'not configured - /work-standup needs it (copilot mcp add)' })
  if ($ml -match '(?im)^\s*"?notion') { Check "copilot mcp server: notion" $true '' }
  else { Info "copilot mcp server: notion" 'optional, not configured - only /work-sync-notion uses it' }
  Write-Output "        (listed != authenticated - run /mcp inside Copilot to confirm the login)"
}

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
  $(if (Test-Path $daily) { 'yes' } else { 'not yet - run /work-eod' }))

$last = Get-ChildItem (Join-Path $Worklog 'daily') -Filter '*.md' | Sort-Object Name -Descending | Select-Object -First 1
if ($last) { Write-Output ("Most recent consolidated log: " + $last.BaseName) }

Write-Output ("-" * 78)
Write-Output ("$pass passed, $fail failed")
if ($fail -gt 0) { Write-Output "Something is wrong - see worklog\DESIGN.md for what each piece does." }
Write-Output ""
