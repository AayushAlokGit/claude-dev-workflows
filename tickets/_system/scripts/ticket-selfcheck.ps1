<#
  Verifies the ticket workflow is wired up. Read-only - checks things exist
  and point where they should; changes nothing.

    powershell -NoProfile -File "<tickets vault>\_system\scripts\ticket-selfcheck.ps1"

  Every check names what it looked at, so a failure says where to go next.
#>
$ErrorActionPreference = 'SilentlyContinue'

. (Join-Path $PSScriptRoot 'ticket-config.ps1')
$Vault    = Split-Path (Split-Path $PSScriptRoot -Parent) -Parent   # _system\scripts -> vault
$WorkRoot = Get-TicketWorkRoot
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
Write-Output ("-" * 78)

# --- vault files -------------------------------------------------------------
foreach ($f in 'DESIGN.md', 'IMPROVEMENTS.md', 'INDEX.md', '_wiki\repos.md') {
  Check $f (Test-Path (Join-Path $Vault $f)) ''
}
foreach ($s in 'intake', 'research', 'plan-writer', 'verify', 'retro') {
  Check "stage: $s" (Test-Path (Join-Path $System "stages\$s.md")) ''
}
foreach ($t in 'ticket', 'plan') {
  Check "template: $t" (Test-Path (Join-Path $System "templates\$t.md")) ''
}
Check "workflow script" (Test-Path (Join-Path $System 'workflow\ticket-plans.js')) 'workflow\ticket-plans.js'
foreach ($s in 'ticket-frames.ps1', 'ticket-research-trees.ps1', 'ticket-config.ps1') {
  Check "script: $s" (Test-Path (Join-Path $System "scripts\$s")) ''
}

# Every stage file the workflow names must exist - catches a rename on one side only.
$js = Get-Content (Join-Path $System 'workflow\ticket-plans.js') -Raw -Encoding utf8
$named = [regex]::Matches([string]$js, "STAGE\('([\w-]+)'\)") | ForEach-Object { $_.Groups[1].Value } | Sort-Object -Unique
$missing = @($named | Where-Object { -not (Test-Path (Join-Path $System "stages\$_.md")) })
Check "workflow -> stage files" ($named.Count -and -not $missing.Count) $(if ($missing.Count) { 'missing: ' + ($missing -join ', ') } else { ($named -join ', ') })

# --- config ------------------------------------------------------------------
$cfgOk = $found.Source -like 'config*'
Check "workflows.config.json" $cfgOk $(if ($cfgOk) { "$($Repos.Count) repos: $($Repos -join ', ')" } elseif ($Repos.Count) { "missing - using repos found on disk: $($Repos -join ', ')" } else { "missing: $($found.Path)" })
if ($found.Source -eq 'config (regex)') { Info "" "config is not valid JSON (unescaped backslash?) - repo names read by pattern" }

# --- skills ------------------------------------------------------------------
foreach ($k in 'ticket-plan', 'ticket-retro') {
  $p = Join-Path $Skills "$k\SKILL.md"
  Check "skill: $k" (Test-Path $p) $(if (Test-Path $p) { '' } else { "missing: $p - run install.ps1" })
}

# --- placeholders ------------------------------------------------------------
# An installed file still holding an unfilled {{...}} placeholder means the installer skipped it or config.json lacked a value.
$scan = @(Get-ChildItem $System -Recurse -File -Include *.md, *.js) + @(Get-Item (Join-Path $Vault 'DESIGN.md')) +
        @('ticket-plan', 'ticket-retro' | ForEach-Object { Get-Item (Join-Path $Skills "$_\SKILL.md") })
$left = @($scan | Where-Object { $_ } | Where-Object { (Get-Content $_.FullName -Raw -Encoding utf8) -match '\{\{[A-Z_]+\}\}' } | ForEach-Object Name)
Check "no unfilled placeholders" (-not $left.Count) $(if ($left.Count) { 'still in: ' + ($left -join ', ') } else { '' })

# --- tools -------------------------------------------------------------------
$ff = [bool](Get-Command ffmpeg)
Check "ffmpeg" $ff $(if ($ff) { '' } else { 'video frames need it - winget install Gyan.FFmpeg' })
Check "git" ([bool](Get-Command git)) ''
Check "gh (for retros)" ([bool](Get-Command gh)) 'gh auth status to confirm login'

# --- research trees ----------------------------------------------------------
if (-not $Repos.Count) { Check "repos" $false 'none configured or found - fill workflows.config.json' }
foreach ($r in $Repos) {
  $tree = Join-Path $WorkRoot ".research\$r"
  if (Test-Path (Join-Path $tree '.git')) {
    $info = (& git -C $tree log -1 --format='%h %cs' 2>$null) -join ''
    Check "research tree: $r" $true "main @ $info"
  } else {
    Check "research tree: $r" $false 'missing - run ticket-research-trees.ps1'
  }
}

# --- MCP ---------------------------------------------------------------------
# Regex, not ConvertFrom-Json: PS 5.1 chokes on .claude.json keys that differ only by case.
$raw = Get-Content $Config -Raw -Encoding utf8
$mm = [regex]::Match([string]$raw, '"atlassian"\s*:\s*\{[^{}]*?"url"\s*:\s*"([^"]+)"')
Check "mcp server: atlassian" $mm.Success $(if ($mm.Success) { $mm.Groups[1].Value } else { 'not configured (or under another name)' })
Write-Output "        (configured != authenticated - run /mcp to confirm the login)"

# --- optional: worklog link --------------------------------------------------
$append = Join-Path $WorkRoot 'worklog\scripts\worklog-append.ps1'
if (Test-Path $append) { Info "worklog link" "connected - plans append NOTE/TODO/BLOCKER via $append" }
else { Info "worklog link" "not installed (optional) - plans are not copied into a daily log" }

# --- state -------------------------------------------------------------------
$tickets = @(Get-ChildItem $Vault -Directory | Where-Object { $_.Name -match '^[A-Z][A-Z0-9]*-\d+$' })
$planned = @($tickets | Where-Object { Test-Path (Join-Path $_.FullName 'plan.md') })
$legacy  = @($tickets | Where-Object { -not (Test-Path (Join-Path $_.FullName 'plan.md')) })
$indexed = [string](Get-Content (Join-Path $Vault 'INDEX.md') -Raw -Encoding utf8)
$unindexed = @($tickets | Where-Object { $indexed -notmatch [regex]::Escape("**$($_.Name)**") })
Write-Output ("-" * 78)
Write-Output ("Tickets: {0} folders | {1} with plan.md | {2} legacy | {3} missing from INDEX.md{4}" -f `
  $tickets.Count, $planned.Count, $legacy.Count, $unindexed.Count,
  $(if ($unindexed.Count) { ' (' + (($unindexed | ForEach-Object Name) -join ', ') + ')' } else { '' }))
Write-Output ("-" * 78)
Write-Output ("$pass passed, $fail failed")
if ($fail -gt 0) { Write-Output "Something is wrong - see DESIGN.md in the vault for what each piece does." }
Write-Output ""
