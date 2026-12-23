<#
  Verifies the ticket workflow is wired up. Read-only - checks things exist
  and point where they should; changes nothing.

    powershell -NoProfile -ExecutionPolicy Bypass -File "<tickets vault>\_system\scripts\ticket-selfcheck.ps1"

  Every check names what it looked at, so a failure says where to go next.

  -Target claude (default) checks the Claude Code wiring (~\.claude);
  -Target copilot checks GitHub Copilot CLI (~\.copilot skills, instructions
  block, atlassian MCP via `copilot mcp list`); -Target both checks both.
#>
param([ValidateSet('claude','copilot','both')][string]$Target = 'claude')
$ErrorActionPreference = 'SilentlyContinue'

. (Join-Path $PSScriptRoot 'ticket-config.ps1')
$Vault    = Split-Path (Split-Path $PSScriptRoot -Parent) -Parent   # _system\scripts -> vault
$WorkRoot = Get-TicketWorkRoot
$ReposRoot = Get-TicketReposRoot -WorkRoot $WorkRoot
$System   = Join-Path $Vault '_system'
$Skills   = Join-Path $HOME '.claude\skills'
$Config   = Join-Path $HOME '.claude.json'
$found    = Get-TicketRepos -WorkRoot $WorkRoot
$Repos    = $found.Names

$pass = 0; $fail = 0
function Check($label, $ok, $detail) {
  if ($ok) { $script:pass++; $mark = '  OK  ' } else { $script:fail++; $mark = ' FAIL ' }
  Write-Output ("[{0}] {1}{2}" -f $mark, $label.PadRight(34), $detail)
}
function Info($label, $detail) { Write-Output ("[ info ] {0}{1}" -f $label.PadRight(34), $detail) }

Write-Output ""
Write-Output "Ticket workflow self-check - $(Get-Date -Format 'ddd d MMM yyyy HH:mm')"
Write-Output "Vault:     $Vault"
Write-Output "Work root: $WorkRoot"
Write-Output "Repos:     $ReposRoot"
Write-Output ("-" * 78)

# --- vault files -------------------------------------------------------------
foreach ($f in 'DESIGN.md', 'IMPROVEMENTS.md', 'INDEX.md', '_wiki\repos.md') {
  Check $f (Test-Path (Join-Path $Vault $f)) ''
}
foreach ($s in 'gather', 'digest', 'analyse', 'research', 'plan-writer', 'verify', 'retro') {
  Check "stage: $s" (Test-Path (Join-Path $System "stages\$s.md")) ''
}
foreach ($t in 'ticket', 'plan') {
  Check "template: $t" (Test-Path (Join-Path $System "templates\$t.md")) ''
}
# Every phase needs its result block in results.md.
$results = Join-Path $System 'results.md'
$rtxt = if (Test-Path $results) { [string](Get-Content $results -Raw -Encoding utf8) } else { '' }
$noBlock = @('gather', 'digest', 'analyse', 'research', 'plan', 'verify' | Where-Object { $rtxt -notmatch "(?m)^## $_\s*$" })
Check "results.md blocks" ($rtxt -and -not $noBlock.Count) $(if (-not $rtxt) { 'missing _system\results.md' } elseif ($noBlock.Count) { 'no block for: ' + ($noBlock -join ', ') } else { 'gather, digest, analyse, research, plan, verify' })
foreach ($s in 'ticket-research-trees.ps1', 'ticket-config.ps1', 'ticket-check-sources.ps1') {
  Check "script: $s" (Test-Path (Join-Path $System "scripts\$s")) ''
}

# Every stage the ticket-plan skill names must exist - catches a rename on one side only.
$planSkills = @()
if ($Target -ne 'copilot') { $planSkills += Join-Path $HOME '.claude\skills\ticket-plan\SKILL.md' }
if ($Target -ne 'claude')  { $planSkills += Join-Path $HOME '.copilot\skills\ticket-plan\SKILL.md' }
foreach ($ps in $planSkills) {
  if (-not (Test-Path $ps)) { continue }
  $txt = [string](Get-Content $ps -Raw -Encoding utf8)
  $named = @([regex]::Matches($txt, '<stage ([\w-]+)>') | ForEach-Object { $_.Groups[1].Value } | Where-Object { $_ -ne 'X' } | Sort-Object -Unique)
  $missing = @($named | Where-Object { -not (Test-Path (Join-Path $System "stages\$_.md")) })
  Check "skill -> stage files" ($named.Count -and -not $missing.Count) $(if ($missing.Count) { 'missing: ' + ($missing -join ', ') } else { "$ps : " + ($named -join ', ') })
}

# --- config ------------------------------------------------------------------
# No repos list is fine: repos are then found on disk under the repos root.
$cfgOk = (Test-Path $found.Path) -and ($found.Source -ne 'none')
$detail = if ($found.Source -like 'config*') { "$($Repos.Count) repos listed: $($Repos -join ', ')" }
          elseif ($Repos.Count) { "$($Repos.Count) repos found under ${ReposRoot}: $($Repos -join ', ')" }
          elseif (Test-Path $found.Path) { "no git repos under $ReposRoot yet" }
          else { "missing: $($found.Path)" }
Check "workflows.config.json" $cfgOk $detail
if ($found.Source -eq 'config (regex)') { Info "" "config is not valid JSON (unescaped backslash?) - repo names read by pattern" }

# --- skills ------------------------------------------------------------------
$Cop = Join-Path $HOME '.copilot'
$skillDirs = @()
if ($Target -ne 'copilot') { $skillDirs += $Skills }
if ($Target -ne 'claude')  { $skillDirs += (Join-Path $Cop 'skills') }
foreach ($sd in $skillDirs) {
  $tag = if ($sd -like "$Cop*") { 'copilot skill' } else { 'skill' }
  foreach ($k in 'ticket-plan', 'ticket-retro') {
    $p = Join-Path $sd "$k\SKILL.md"
    Check "${tag}: $k" (Test-Path $p) $(if (Test-Path $p) { '' } else { "missing: $p - run install.ps1" })
  }
}
if ($Target -ne 'claude') {
  # Copilot needs its own ticket-plan variant, not the Claude one.
  $cp = [string](Get-Content (Join-Path $Cop 'skills\ticket-plan\SKILL.md') -Raw -Encoding utf8)
  $variant = $cp -match 'GitHub Copilot CLI' -and $cp -notmatch '## 3. Run the phases'
  Check "copilot ticket-plan variant" $variant $(if ($variant) { 'copilot\skills\ticket-plan' } else { 'installed copy is the Claude one - re-run install.ps1 -Target copilot' })
  $iraw = [string](Get-Content (Join-Path $Cop 'copilot-instructions.md') -Raw -Encoding utf8)
  $iok  = $iraw.Contains('<!-- claude-dev-workflows:begin -->') -and $iraw.Contains($Vault)
  Check "copilot instructions block" $iok $(if ($iok) { "$Cop\copilot-instructions.md" } else { 'no block naming this vault - run install.ps1 -Target copilot' })
}

# --- placeholders ------------------------------------------------------------
# An installed file still holding an unfilled {{...}} placeholder means the installer skipped it or config.json lacked a value.
$scan = @(Get-ChildItem $System -Recurse -File -Include *.md, *.js) + @(Get-Item (Join-Path $Vault 'DESIGN.md')) +
        @(foreach ($sd in $skillDirs) { 'ticket-plan', 'ticket-retro' | ForEach-Object { Get-Item (Join-Path $sd "$_\SKILL.md") } })
$left = @($scan | Where-Object { $_ } | Where-Object { (Get-Content $_.FullName -Raw -Encoding utf8) -match '\{\{[A-Z_]+\}\}' } | ForEach-Object Name)
Check "no unfilled placeholders" (-not $left.Count) $(if ($left.Count) { 'still in: ' + ($left -join ', ') } else { '' })

# --- tools -------------------------------------------------------------------
$ff = [bool](Get-Command ffmpeg)
Check "ffmpeg" $ff $(if ($ff) { '' } else { 'video frames need it - winget install Gyan.FFmpeg' })
Check "git" ([bool](Get-Command git)) ''
Check "gh (for retros)" ([bool](Get-Command gh)) 'gh auth status to confirm login'

# --- research trees ----------------------------------------------------------
if (-not $Repos.Count) { Check "repos" $false "none found - clone a repo into $ReposRoot" }
foreach ($r in $Repos) {
  $tree = Join-Path $ReposRoot ".research\$r"
  if (Test-Path (Join-Path $tree '.git')) {
    $info = (& git -C $tree log -1 --format='%h %cs %D' 2>$null) -join ''
    Check "research tree: $r" $true "@ $info"
  } else {
    Check "research tree: $r" $false 'missing - run ticket-research-trees.ps1'
  }
}

# --- MCP ---------------------------------------------------------------------
# Regex, not ConvertFrom-Json: PS 5.1 chokes on .claude.json keys that differ only by case.
if ($Target -ne 'copilot') {
  $raw = Get-Content $Config -Raw -Encoding utf8
  $mm = [regex]::Match([string]$raw, '"atlassian"\s*:\s*\{[^{}]*?"url"\s*:\s*"([^"]+)"')
  Check "mcp server: atlassian" $mm.Success $(if ($mm.Success) { $mm.Groups[1].Value } else { 'not configured (or under another name)' })
  Write-Output "        (configured != authenticated - run /mcp to confirm the login)"
}
if ($Target -ne 'claude') {
  # `copilot mcp list` needs no login; fall back to mcp-config.json.
  $ml = ''
  if (Get-Command copilot) { $ml = (& copilot mcp list 2>$null) -join "`n" }
  if (-not $ml) { $ml = [string](Get-Content (Join-Path $Cop 'mcp-config.json') -Raw -Encoding utf8) }
  $atlOk = $ml -match '(?im)^\s*"?atlassian\b'
  Check "copilot mcp server: atlassian" $atlOk $(if ($atlOk) { 'listed by copilot mcp list' } else { 'not configured in Copilot (copilot mcp add)' })
  Write-Output "        (listed != authenticated - run /mcp inside Copilot to confirm the login)"
}

# --- optional: worklog link --------------------------------------------------
$append = Join-Path $WorkRoot 'worklog\scripts\worklog-append.ps1'
if (Test-Path $append) { Info "worklog link" "connected - plans append NOTE/TODO/BLOCKER via $append" }
else { Info "worklog link" "not installed (optional) - plans are not copied into a daily log" }

# --- state -------------------------------------------------------------------
$tickets = @(Get-ChildItem $Vault -Directory | Where-Object { $_.Name -match '^[A-Z][A-Z0-9]*-\d+$' })
$planned = @($tickets | Where-Object { Test-Path (Join-Path $_.FullName 'plan.md') })
$pending = $tickets.Count - $planned.Count
$indexed = [string](Get-Content (Join-Path $Vault 'INDEX.md') -Raw -Encoding utf8)
$unindexed = @($tickets | Where-Object { $indexed -notmatch [regex]::Escape("**$($_.Name)**") })
Write-Output ("-" * 78)
Write-Output ("Tickets: {0} folders | {1} with plan.md | {2} awaiting first plan | {3} missing from INDEX.md{4}" -f `
  $tickets.Count, $planned.Count, $pending, $unindexed.Count,
  $(if ($unindexed.Count) { ' (' + (($unindexed | ForEach-Object Name) -join ', ') + ')' } else { '' }))
Write-Output ("-" * 78)
Write-Output ("$pass passed, $fail failed")
if ($fail -gt 0) { Write-Output "Something is wrong - see DESIGN.md in the vault for what each piece does." }
Write-Output ""
