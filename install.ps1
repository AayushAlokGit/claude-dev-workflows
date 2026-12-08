<#
  Installs the worklog and ticket workflow for your team.

    powershell -NoProfile -ExecutionPolicy Bypass -File install.ps1 -Config my-config.json [-RegisterHooks] [-Only worklog|tickets] [-Target claude|copilot|both]

  What it does:
    1. Reads your config (copy config.example.json and fill it in).
    2. Copies worklog\ and tickets\ into your work root, filling in every
       {{PLACEHOLDER}} from the config.
    3. Copies the skills the same way: into ~\.claude\skills\ (Claude Code)
       and/or ~\.copilot\skills\ (GitHub Copilot CLI). For Copilot, a skill
       under copilot\skills\<name>\ replaces the shared one.
    4. Saves the config as <work root>\workflows.config.json; the scripts read
       it at runtime (repo list, checkpoint interval).
    5. Prints the hooks to register, or registers them with -RegisterHooks
       (backs up settings first). Claude: ~\.claude\settings.json. Copilot:
       ~\.copilot\hooks\worklog.json plus statusLine in ~\.copilot\settings.json.
    6. Copilot only: writes a marked block into ~\.copilot\copilot-instructions.md
       (how to record a session, take notes, where things live).

  -Target defaults to claude, which is exactly the behaviour before Copilot
  support existed.

  Safe to re-run to upgrade. System files (scripts, stages, skills) are
  overwritten. Files you own (INDEX.md, IMPROVEMENTS.md, _wiki\repos.md) are
  only written if they don't exist yet. Nothing is ever deleted: dated worklog
  folders, daily\, .state\ and ticket folders are left as they are.
#>
[CmdletBinding()]
param(
  [Parameter(Mandatory=$true)][string]$Config,
  [string]$ClaudeDir = (Join-Path $HOME '.claude'),
  [string]$CopilotDir = (Join-Path $HOME '.copilot'),
  [ValidateSet('all','worklog','tickets')][string]$Only = 'all',
  [ValidateSet('claude','copilot','both')][string]$Target = 'claude',
  [switch]$RegisterHooks
)

$ErrorActionPreference = 'Stop'
$Repo = $PSScriptRoot

# --- 1. config ---------------------------------------------------------------
$cfg = Get-Content $Config -Raw -Encoding utf8 | ConvertFrom-Json
foreach ($k in 'userName','workRoot','ticketPrefix') {
  if (-not $cfg.$k) { throw "config: '$k' is required (see config.example.json)" }
}
# repos is optional: without it, every git repo under reposRoot (or workRoot)
# is found at run time, so cloning a new repo needs no config change.
$repoNames = @($cfg.repos | Where-Object { $_ } | ForEach-Object { if ($_.name) { $_.name } else { [string]$_ } })

$WorkRoot    = $cfg.workRoot.TrimEnd('\','/')
if (-not (Test-Path $WorkRoot -PathType Container)) {
  throw "config: workRoot '$WorkRoot' does not exist - it should be the folder that already holds your repos"
}
# Optional reposRoot: repos may live outside the work root (e.g. worklog and
# tickets in a synced folder, repos cloned to a local folder).
$ReposRoot = if ($cfg.reposRoot) { $cfg.reposRoot.TrimEnd('\','/') } else { $WorkRoot }
if (-not (Test-Path $ReposRoot -PathType Container)) {
  throw "config: reposRoot '$ReposRoot' does not exist - it should be the folder that holds your repos"
}
$WorklogRoot = Join-Path $WorkRoot 'worklog'
$TicketsRoot = Join-Path $WorkRoot 'tickets'

function Get-Field($obj, $name) { if ($obj -and $obj.$name) { [string]$obj.$name } else { '' } }

$vars = [ordered]@{
  'USER_NAME'             = $cfg.userName
  'WORK_ROOT'             = $WorkRoot
  'WORKLOG_ROOT'          = $WorklogRoot
  'TICKETS_ROOT'          = $TicketsRoot
  'REPOS_ROOT'            = $ReposRoot
  'RESEARCH_ROOT'         = (Join-Path $ReposRoot '.research')
  'TICKETS_ROOT_JSON'     = (ConvertTo-Json -InputObject $TicketsRoot -Compress)
  'REPOS'                 = $(if ($repoNames.Count) { $repoNames -join ', ' } else { "every git repo under $ReposRoot" })
  'REPOS_JSON'            = $(if ($repoNames.Count) { ConvertTo-Json -InputObject $repoNames -Compress } else { '[]' })
  'TICKET_PREFIX'         = $cfg.ticketPrefix
  'TRACKER_SITE_URL'      = (Get-Field $cfg.tracker 'siteUrl')
  'TRACKER_CLOUD_ID'      = (Get-Field $cfg.tracker 'cloudId')
  'GITHUB_ORG'            = (Get-Field $cfg.github 'org')
  'NOTION_DATABASE_URL'   = (Get-Field $cfg.notion 'databaseUrl')
  'NOTION_DATA_SOURCE_ID' = (Get-Field $cfg.notion 'dataSourceId')
  'IMPACT_TERMS'          = $(if ($cfg.impactTerms) { $cfg.impactTerms } else { 'user, revenue or staff-time' })
}

if ($vars.TRACKER_CLOUD_ID -match '^[0-]+$') { Write-Warning 'tracker.cloudId looks like the example value - standup and ticket-plan will fail to reach JIRA' }

$targets = if ($Target -eq 'both') { @('claude','copilot') } else { @($Target) }
$skillRoots = @{ claude = (Join-Path $ClaudeDir 'skills'); copilot = (Join-Path $CopilotDir 'skills') }

# --- 2. copy with placeholders filled ----------------------------------------
$utf8 = New-Object System.Text.UTF8Encoding($false)
$leftovers = @{}

function Install-File($src, $dst) {
  $text = [IO.File]::ReadAllText($src, $utf8)
  foreach ($k in $vars.Keys) { $text = $text.Replace('{{' + $k + '}}', [string]$vars[$k]) }
  foreach ($m in [regex]::Matches($text, '\{\{[A-Z_]+\}\}')) { $script:leftovers[$m.Value] = $dst }
  $dir = Split-Path $dst
  if (-not (Test-Path $dir)) { New-Item -ItemType Directory -Force -Path $dir | Out-Null }
  [IO.File]::WriteAllText($dst, $text, $utf8)
}

# Files the user edits after install. Never overwritten on upgrade.
$userOwned = @('IMPROVEMENTS.md', 'INDEX.md', '_wiki\repos.md')

# Writes every file under $srcRoot into $dstRoot. Never deletes anything in
# $dstRoot, so data living next to the system files survives a re-install.
function Install-Tree($srcRoot, $dstRoot) {
  $written = 0; $kept = 0
  foreach ($f in Get-ChildItem $srcRoot -Recurse -File) {
    $rel = $f.FullName.Substring($srcRoot.Length).TrimStart('\','/')
    $dst = Join-Path $dstRoot $rel
    if (($userOwned -contains $rel) -and (Test-Path $dst)) { $kept++; continue }
    Install-File $f.FullName $dst
    $written++
  }
  Write-Output ("  {0,-40} {1} written{2}" -f $dstRoot, $written, $(if ($kept) { ", $kept of yours kept" } else { '' }))
}

# Skill source for a target: copilot\skills\<name> overrides skills\<name>
# where a harness-specific variant exists (e.g. ticket-plan has no Workflow
# tool in Copilot).
function Get-SkillSource($name, $t) {
  $variant = Join-Path $Repo "copilot\skills\$name"
  if ($t -eq 'copilot' -and (Test-Path $variant)) { return $variant }
  return (Join-Path $Repo "skills\$name")
}

$systems = if ($Only -eq 'all') { @('worklog','tickets') } else { @($Only) }
$skillSets = @{ worklog = @('work-checkpoint','work-eod','work-standup','work-sync-notion');
                tickets = @('ticket-plan','ticket-retro') }

Write-Output ''
Write-Output "Installing: $($systems -join ', ')  (for: $($targets -join ', '))"
foreach ($s in $systems) {
  $dst = if ($s -eq 'worklog') { $WorklogRoot } else { $TicketsRoot }
  Install-Tree (Join-Path $Repo $s) $dst
  # The plan writer reads this as its style bar at runtime.
  if ($s -eq 'tickets') { Install-File (Join-Path $Repo 'examples\plan.md') (Join-Path $TicketsRoot '_system\templates\example-plan.md') }
  foreach ($k in $skillSets[$s]) {
    foreach ($t in $targets) {
      Install-Tree (Get-SkillSource $k $t) (Join-Path $skillRoots[$t] $k)
    }
  }
}

# --- 3. runtime config ---------------------------------------------------------
$cfgOut = Join-Path $WorkRoot 'workflows.config.json'
[IO.File]::WriteAllText($cfgOut, (Get-Content $Config -Raw -Encoding utf8), $utf8)
Write-Output "  $cfgOut"

if ($leftovers.Count) {
  Write-Warning ("Unfilled placeholders: " + (($leftovers.Keys | Sort-Object) -join ', '))
}

# --- 4. hooks (worklog only) ---------------------------------------------------
$hookScripts = [ordered]@{
  SessionStart = 'worklog-context.ps1'
  SessionEnd   = 'worklog-session-facts.ps1'
  PreCompact   = 'worklog-session-facts.ps1'
  Stop         = 'worklog-checkpoint-gate.ps1'
}
function Get-HookCommand($script) {
  'powershell -NoProfile -ExecutionPolicy Bypass -File "' + (Join-Path $WorklogRoot "scripts\$script") + '"'
}
$slCmd = Get-HookCommand 'worklog-statusline.ps1'

# Adds statusLine to a settings file unless one is already set. Backs up first.
# Returns a one-line note.
function Add-StatusLine($settingsPath) {
  $settings = New-Object PSObject
  if (Test-Path $settingsPath) {
    try { $settings = Get-Content $settingsPath -Raw -Encoding utf8 | ConvertFrom-Json }
    catch { return "status line NOT changed - $settingsPath is not plain JSON; add statusLine by hand: $slCmd" }
    if (-not $settings) { $settings = New-Object PSObject }
  }
  if ($settings.statusLine) {
    if ($settings.statusLine.command -eq $slCmd) { return 'status line already set' }
    return "status line NOT changed (you already have one) - to see recording state, point it at: $slCmd"
  }
  if (Test-Path $settingsPath) { Copy-Item $settingsPath "$settingsPath.bak" -Force }
  $settings | Add-Member -NotePropertyName statusLine -NotePropertyValue ([pscustomobject]@{ type = 'command'; command = $slCmd })
  $dir = Split-Path $settingsPath
  if (-not (Test-Path $dir)) { New-Item -ItemType Directory -Force -Path $dir | Out-Null }
  [IO.File]::WriteAllText($settingsPath, ($settings | ConvertTo-Json -Depth 32), $utf8)
  return "status line added to $settingsPath"
}

if (($systems -contains 'worklog') -and ($targets -contains 'claude')) {
  if ($RegisterHooks) {
    $settingsPath = Join-Path $ClaudeDir 'settings.json'
    $settings = New-Object PSObject
    if (Test-Path $settingsPath) {
      Copy-Item $settingsPath "$settingsPath.bak" -Force
      $settings = Get-Content $settingsPath -Raw -Encoding utf8 | ConvertFrom-Json
    }
    if (-not $settings.hooks) { $settings | Add-Member -NotePropertyName hooks -NotePropertyValue (New-Object PSObject) }
    $added = 0
    foreach ($event in $hookScripts.Keys) {
      $cmd = Get-HookCommand $hookScripts[$event]
      $groups = @($settings.hooks.$event | Where-Object { $_ })
      # Skip if this exact command is already registered - re-running install must not duplicate hooks.
      $present = $groups | Where-Object { @($_.hooks | Where-Object { $_.command -eq $cmd }).Count }
      if ($present) { continue }
      $groups += [pscustomobject]@{ hooks = @([pscustomobject]@{ type = 'command'; command = $cmd }) }
      if ($settings.hooks.PSObject.Properties[$event]) { $settings.hooks.$event = $groups }
      else { $settings.hooks | Add-Member -NotePropertyName $event -NotePropertyValue $groups }
      $added++
    }
    # Status line: always shows whether this session is being recorded. Never
    # replaces a status line the user already has.
    $slNote = ''
    if (-not $settings.statusLine) {
      $settings | Add-Member -NotePropertyName statusLine -NotePropertyValue ([pscustomobject]@{ type = 'command'; command = $slCmd })
      $slNote = 'status line added'
    } elseif ($settings.statusLine.command -ne $slCmd) {
      $slNote = "status line NOT changed (you already have one) - to see recording state, point it at: $slCmd"
    } else { $slNote = 'status line already set' }

    [IO.File]::WriteAllText($settingsPath, ($settings | ConvertTo-Json -Depth 32), $utf8)
    Write-Output ''
    Write-Output "Hooks (Claude Code): $added added to $settingsPath$(if (Test-Path "$settingsPath.bak") { ' (backup: settings.json.bak)' })"
    Write-Output "       $slNote"
  } else {
    $snippet = [ordered]@{}
    foreach ($event in $hookScripts.Keys) {
      $snippet[$event] = @([ordered]@{ hooks = @([ordered]@{ type = 'command'; command = (Get-HookCommand $hookScripts[$event]) }) })
    }
    Write-Output ''
    Write-Output 'Hooks are NOT registered yet. Re-run with -RegisterHooks, or merge this into "hooks" in ~\.claude\settings.json:'
    Write-Output ($snippet | ConvertTo-Json -Depth 8)
  }
}

if (($systems -contains 'worklog') -and ($targets -contains 'copilot')) {
  # Copilot reads every ~\.copilot\hooks\*.json. This file is ours alone, so it
  # is rewritten whole; Claude event names make Copilot send Claude's field names.
  $h = [ordered]@{}
  foreach ($event in $hookScripts.Keys) {
    $h[$event] = @([ordered]@{ type = 'command'; powershell = (Get-HookCommand $hookScripts[$event]); timeoutSec = 30 })
  }
  $hookJson = [ordered]@{ version = 1; hooks = $h } | ConvertTo-Json -Depth 8
  $hookFile = Join-Path $CopilotDir 'hooks\worklog.json'
  if ($RegisterHooks) {
    $note = ''
    if ((Test-Path $hookFile) -and ([IO.File]::ReadAllText($hookFile, $utf8) -eq $hookJson)) {
      $note = 'already registered'
    } else {
      if (Test-Path $hookFile) { Copy-Item $hookFile "$hookFile.bak" -Force; $note = 'updated (backup: worklog.json.bak)' }
      else { $note = 'written' }
      $dir = Split-Path $hookFile
      if (-not (Test-Path $dir)) { New-Item -ItemType Directory -Force -Path $dir | Out-Null }
      [IO.File]::WriteAllText($hookFile, $hookJson, $utf8)
    }
    Write-Output ''
    Write-Output "Hooks (Copilot CLI): $hookFile $note"
    Write-Output ("       " + (Add-StatusLine (Join-Path $CopilotDir 'settings.json')))
  } else {
    Write-Output ''
    Write-Output "Copilot hooks are NOT registered yet. Re-run with -RegisterHooks, or save this as $hookFile :"
    Write-Output $hookJson
  }
}

# --- 5. Copilot personal instructions ------------------------------------------
# Copilot has no SessionStart-driven "record this session" convention of its
# own, so tell it in ~\.copilot\copilot-instructions.md. Only the block between
# the markers is ours; anything else in the file is left untouched.
if ($targets -contains 'copilot') {
  $begin = '<!-- claude-dev-workflows:begin -->'
  $end   = '<!-- claude-dev-workflows:end -->'
  $hasWorklog = Test-Path (Join-Path $WorklogRoot 'scripts\worklog-record.ps1')
  $hasTickets = Test-Path (Join-Path $TicketsRoot '_system\stages')
  $b = @()
  $b += $begin
  $b += '## Work workflows (written by claude-dev-workflows install.ps1 - edits inside this block are overwritten)'
  $b += ''
  $scope = "``$WorkRoot``"
  if ($ReposRoot -ne $WorkRoot) { $scope += " or ``$ReposRoot``" }
  $b += "These apply when working under $scope."
  if ($hasWorklog) {
    $b += ''
    $b += '### Worklog'
    $b += "- Worklog root: ``$WorklogRoot``. Consolidated days are in ``daily\<date>.md``; each ``<date>\`` folder holds ``inbox.md`` and one ``session-<id8>.md`` per recorded session."
    $b += '- Recording is opt-in per session. A SessionStart hook adds a "Worklog:" note to your context that names this session''s id.'
    $b += '- When the user says "record this session" (or similar), run the command below with the FULL session id from that note, and echo the line it prints. If no session id is in your context, say so and ask - never invent one:'
    $b += "  ``powershell -NoProfile -ExecutionPolicy Bypass -File ""$WorklogRoot\scripts\worklog-record.ps1"" -SessionId <session id>``"
    $b += '- When the user says "note that X" (also "TODO: X", "blocker: X"), append it to today''s inbox with the script below - never edit inbox.md directly. Re-read today''s inbox first to avoid duplicates, then echo the line the script prints:'
    $b += "  ``powershell -NoProfile -ExecutionPolicy Bypass -File ""$WorklogRoot\scripts\worklog-append.ps1"" -Type NOTE|TODO|DISCOVERED|BLOCKER -Text ""X"" [-Ticket ""$($cfg.ticketPrefix)-1234""] [-Repo ""<repo>""] [-SessionId ""<first 8 chars of session id>""]``"
    $b += '- When a hook says it is time for a worklog checkpoint, use the work-checkpoint skill, then carry on.'
    $b += '- Skills: /work-checkpoint, /work-eod, /work-standup, /work-sync-notion.'
  }
  if ($hasTickets) {
    $b += ''
    $b += '### Ticket workflow'
    $b += "- Vault: ``$TicketsRoot``. Each ticket has ``<KEY>\ticket.md`` and ``<KEY>\plan.md``; ``INDEX.md`` lists them; the procedure is in ``_system\stages\*.md``. Skills: /ticket-plan, /ticket-retro."
  }
  $b += ''
  $b += '### Tracker'
  $b += "- Use the ``atlassian`` MCP server (site $($vars.TRACKER_SITE_URL), cloudId ``$($vars.TRACKER_CLOUD_ID)``) READ-ONLY. It acts as $($cfg.userName): never comment, transition, edit or create issues without explicit approval of the exact text."
  $b += $end
  $block = $b -join "`r`n"

  $instr = Join-Path $CopilotDir 'copilot-instructions.md'
  $old = if (Test-Path $instr) { [IO.File]::ReadAllText($instr, $utf8) } else { '' }
  $pattern = [regex]::Escape($begin) + '.*?' + [regex]::Escape($end)
  if ([regex]::IsMatch($old, $pattern, 'Singleline')) {
    $new = [regex]::Replace($old, $pattern, { param($m) $block }, 'Singleline')
  } elseif ($old.Trim()) {
    $new = $old.TrimEnd() + "`r`n`r`n" + $block + "`r`n"
  } else {
    $new = $block + "`r`n"
  }
  Write-Output ''
  if ($new -ne $old) {
    if (Test-Path $instr) { Copy-Item $instr "$instr.bak" -Force }
    if (-not (Test-Path $CopilotDir)) { New-Item -ItemType Directory -Force -Path $CopilotDir | Out-Null }
    [IO.File]::WriteAllText($instr, $new, $utf8)
    Write-Output "Instructions (Copilot CLI): block written to $instr"
  } else {
    Write-Output "Instructions (Copilot CLI): $instr already up to date"
  }
}

# --- 6. next steps -------------------------------------------------------------
$tArg = if ($Target -ne 'claude') { " -Target $Target" } else { '' }
Write-Output ''
Write-Output 'Next:'
if ($targets -contains 'claude')  { Write-Output '  - Claude Code: restart it, then run /mcp and log in to Atlassian (and Notion if you use /work-sync-notion).' }
if ($targets -contains 'copilot') { Write-Output '  - Copilot CLI: restart it; check /skills, and /mcp for the atlassian server login.' }
if ($systems -contains 'worklog') { Write-Output "  - powershell -NoProfile -ExecutionPolicy Bypass -File `"$WorklogRoot\scripts\worklog-selfcheck.ps1`"$tArg" }
if ($systems -contains 'tickets') {
  Write-Output "  - powershell -NoProfile -ExecutionPolicy Bypass -File `"$TicketsRoot\_system\scripts\ticket-selfcheck.ps1`"$tArg"
  Write-Output "  - Fill in $TicketsRoot\_wiki\repos.md - the ticket workflow picks repos from it."
}
Write-Output ''
