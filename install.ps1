<#
  Installs the worklog and ticket workflow for your team.

    powershell -NoProfile -ExecutionPolicy Bypass -File install.ps1 -Config my-config.json [-RegisterHooks] [-Only worklog|tickets]

  What it does:
    1. Reads your config (copy config.example.json and fill it in).
    2. Copies worklog\ and tickets\ into your work root, filling in every
       {{PLACEHOLDER}} from the config.
    3. Copies the skills into ~\.claude\skills\ the same way.
    4. Saves the config as <work root>\workflows.config.json; the scripts read
       it at runtime (repo list, checkpoint interval).
    5. Prints the hooks to register, or registers them with -RegisterHooks
       (backs up settings.json first).

  Safe to re-run to upgrade. System files (scripts, stages, skills) are
  overwritten. Files you own (INDEX.md, IMPROVEMENTS.md, _wiki\repos.md) are
  only written if they don't exist yet.
#>
[CmdletBinding()]
param(
  [Parameter(Mandatory=$true)][string]$Config,
  [string]$ClaudeDir = (Join-Path $HOME '.claude'),
  [ValidateSet('all','worklog','tickets')][string]$Only = 'all',
  [switch]$RegisterHooks
)

$ErrorActionPreference = 'Stop'
$Repo = $PSScriptRoot

# --- 1. config ---------------------------------------------------------------
$cfg = Get-Content $Config -Raw -Encoding utf8 | ConvertFrom-Json
foreach ($k in 'userName','workRoot','repos','ticketPrefix') {
  if (-not $cfg.$k) { throw "config: '$k' is required (see config.example.json)" }
}
$repoNames = @($cfg.repos | ForEach-Object { if ($_.name) { $_.name } else { [string]$_ } })
if (-not $repoNames.Count) { throw "config: 'repos' needs at least one repo" }

$WorkRoot    = $cfg.workRoot.TrimEnd('\','/')
if (-not (Test-Path $WorkRoot -PathType Container)) {
  throw "config: workRoot '$WorkRoot' does not exist - it should be the folder that already holds your repos"
}
$WorklogRoot = Join-Path $WorkRoot 'worklog'
$TicketsRoot = Join-Path $WorkRoot 'tickets'

function Get-Field($obj, $name) { if ($obj -and $obj.$name) { [string]$obj.$name } else { '' } }

$vars = [ordered]@{
  'USER_NAME'             = $cfg.userName
  'WORK_ROOT'             = $WorkRoot
  'WORKLOG_ROOT'          = $WorklogRoot
  'TICKETS_ROOT'          = $TicketsRoot
  'RESEARCH_ROOT'         = (Join-Path $WorkRoot '.research')
  'TICKETS_ROOT_JSON'     = (ConvertTo-Json -InputObject $TicketsRoot -Compress)
  'REPOS'                 = ($repoNames -join ', ')
  'REPOS_JSON'            = (ConvertTo-Json -InputObject $repoNames -Compress)
  'TICKET_PREFIX'         = $cfg.ticketPrefix
  'TRACKER_SITE_URL'      = (Get-Field $cfg.tracker 'siteUrl')
  'TRACKER_CLOUD_ID'      = (Get-Field $cfg.tracker 'cloudId')
  'GITHUB_ORG'            = (Get-Field $cfg.github 'org')
  'NOTION_DATABASE_URL'   = (Get-Field $cfg.notion 'databaseUrl')
  'NOTION_DATA_SOURCE_ID' = (Get-Field $cfg.notion 'dataSourceId')
  'IMPACT_TERMS'          = $(if ($cfg.impactTerms) { $cfg.impactTerms } else { 'user, revenue or staff-time' })
}

if ($vars.TRACKER_CLOUD_ID -match '^[0-]+$') { Write-Warning 'tracker.cloudId looks like the example value - standup and ticket-plan will fail to reach JIRA' }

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

$systems = if ($Only -eq 'all') { @('worklog','tickets') } else { @($Only) }
$skillSets = @{ worklog = @('work-checkpoint','work-checkout','work-standup','work-sync-notion');
                tickets = @('ticket-plan','ticket-retro') }

Write-Output ''
Write-Output "Installing: $($systems -join ', ')"
foreach ($s in $systems) {
  $dst = if ($s -eq 'worklog') { $WorklogRoot } else { $TicketsRoot }
  Install-Tree (Join-Path $Repo $s) $dst
  # The plan writer reads this as its style bar at runtime.
  if ($s -eq 'tickets') { Install-File (Join-Path $Repo 'examples\plan.md') (Join-Path $TicketsRoot '_system\templates\example-plan.md') }
  foreach ($k in $skillSets[$s]) {
    Install-Tree (Join-Path $Repo "skills\$k") (Join-Path $ClaudeDir "skills\$k")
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
if ($systems -contains 'worklog') {
  $hookScripts = [ordered]@{
    SessionStart = 'worklog-context.ps1'
    SessionEnd   = 'worklog-session-facts.ps1'
    PreCompact   = 'worklog-session-facts.ps1'
    Stop         = 'worklog-checkpoint-gate.ps1'
  }
  function Get-HookCommand($script) {
    'powershell -NoProfile -ExecutionPolicy Bypass -File "' + (Join-Path $WorklogRoot "scripts\$script") + '"'
  }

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
    $slCmd = Get-HookCommand 'worklog-statusline.ps1'
    $slNote = ''
    if (-not $settings.statusLine) {
      $settings | Add-Member -NotePropertyName statusLine -NotePropertyValue ([pscustomobject]@{ type = 'command'; command = $slCmd })
      $slNote = 'status line added'
    } elseif ($settings.statusLine.command -ne $slCmd) {
      $slNote = "status line NOT changed (you already have one) - to see recording state, point it at: $slCmd"
    } else { $slNote = 'status line already set' }

    [IO.File]::WriteAllText($settingsPath, ($settings | ConvertTo-Json -Depth 32), $utf8)
    Write-Output ''
    Write-Output "Hooks: $added added to $settingsPath$(if (Test-Path "$settingsPath.bak") { ' (backup: settings.json.bak)' })"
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

# --- 5. next steps -------------------------------------------------------------
Write-Output ''
Write-Output 'Next:'
Write-Output '  1. Restart Claude Code so it loads the hooks and skills.'
Write-Output '  2. Run /mcp and log in to Atlassian (and Notion if you use /work-sync-notion).'
if ($systems -contains 'worklog') { Write-Output "  3. powershell -NoProfile -File `"$WorklogRoot\scripts\worklog-selfcheck.ps1`"" }
if ($systems -contains 'tickets') {
  Write-Output "  4. powershell -NoProfile -File `"$TicketsRoot\_system\scripts\ticket-selfcheck.ps1`""
  Write-Output "  5. Fill in $TicketsRoot\_wiki\repos.md - the ticket workflow picks repos from it."
}
Write-Output ''
