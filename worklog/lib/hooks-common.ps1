<#
  Shared helpers for the hook scripts across the work workflows. The same
  scripts serve Claude Code and GitHub Copilot CLI (see Get-HookSessionId).

  Hooks are registered in user settings (~\.claude\settings.json, or
  ~\.copilot\hooks\worklog.json for Copilot), so they fire
  for EVERY session on this machine, including unrelated projects. Every hook
  must therefore check its own scope. That check lives here so it is written
  once and behaves identically everywhere.

  Lives at worklog\lib\ so the whole system stays under one folder. Usage from
  a script in worklog\scripts\:

      . (Join-Path $PSScriptRoot '..\lib\hooks-common.ps1')

      $hook = Read-HookInput
      if (-not $hook) { exit 0 }
      if (-not (Test-WorkScope $hook.cwd)) { exit 0 }

  Adjust the relative path to match where the calling script sits.
#>

# Hook stdout must be UTF-8. Windows PowerShell 5.1 otherwise writes in the
# console's legacy code page: characters it cannot map (e.g. the arrows in
# session-context.md) come out as 0x1A, a raw control character that makes the
# JSON payload invalid, so the harness discards it. No BOM.
try { [Console]::OutputEncoding = New-Object System.Text.UTF8Encoding $false } catch { }
$OutputEncoding = New-Object System.Text.UTF8Encoding $false

# The work root - two levels up from worklog\lib. Derived from this file's own
# location, so moving the whole folder needs no edits anywhere.
function Get-WorkRoot {
    Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
}

# <work root>\worklog
function Get-WorklogRoot {
    Split-Path $PSScriptRoot -Parent
}

# Where the repos live: reposRoot from workflows.config.json, or the work root
# when it is not set. Lets the worklog/tickets data stay in one place (e.g. a
# synced folder) while repos are cloned somewhere else.
function Get-ReposRoot {
    $cfg = Get-WorkflowsConfig
    if ($cfg -and $cfg.reposRoot) { return ([string]$cfg.reposRoot).TrimEnd('\', '/') }
    return (Get-WorkRoot)
}

# True when $Path is $Base itself or anything beneath it. Compares whole path
# segments, not a bare prefix: a sibling folder such as "acme-archive" next to
# "acme" starts with the same characters but is not inside it.
function Test-UnderPath {
    param([string]$Path, [string]$Base)

    if (-not $Path -or -not $Base) { return $false }

    $sep   = [IO.Path]::DirectorySeparatorChar
    $base  = $Base.Replace('/', $sep).TrimEnd($sep)
    # Hook payloads may use forward slashes; normalise before comparing.
    $norm  = $Path.Replace('/', $sep).TrimEnd($sep)

    return ($norm -eq $base) -or
           $norm.StartsWith($base + $sep, [StringComparison]::OrdinalIgnoreCase)
}

<#
  True when $Path is at or under the work root, or at or under the repos root
  (reposRoot in workflows.config.json, when set).
#>
function Test-WorkScope {
    param([string]$Path)

    if (-not $Path) { return $false }
    if (Test-UnderPath $Path (Get-WorkRoot)) { return $true }
    $repos = Get-ReposRoot
    return ($repos -ne (Get-WorkRoot)) -and (Test-UnderPath $Path $repos)
}

<#
  Reads the hook's JSON payload from stdin. Returns $null on empty or malformed
  input so the caller can exit quietly - a hook must never fail the session it
  is attached to.
#>
function Read-HookInput {
    try {
        $raw = [Console]::In.ReadToEnd()
        if (-not $raw) { return $null }
        return $raw | ConvertFrom-Json
    } catch {
        return $null
    }
}

<#
  Field access that works for both harnesses. Claude Code sends snake_case
  (session_id, cwd, hook_event_name). GitHub Copilot CLI sends the same names
  to hooks registered under Claude event names, but camelCase (sessionId,
  hookEventName) elsewhere, so accept either. Never throws.
#>
function Get-HookSessionId {
    param($Hook)
    if (-not $Hook) { return '' }
    foreach ($k in 'session_id', 'sessionId') {
        $v = [string]$Hook.$k
        if ($v) { return $v }
    }
    return ''
}

function Get-HookCwd {
    param($Hook)
    if (-not $Hook) { return '' }
    if ($Hook.workspace -and $Hook.workspace.current_dir) { return [string]$Hook.workspace.current_dir }
    foreach ($k in 'cwd', 'workingDirectory') {
        $v = [string]$Hook.$k
        if ($v) { return $v }
    }
    return ''
}

function Get-HookEventName {
    param($Hook)
    if (-not $Hook) { return '' }
    foreach ($k in 'hook_event_name', 'hookEventName') {
        $v = [string]$Hook.$k
        if ($v) { return $v }
    }
    return ''
}

# True inside a GitHub Copilot CLI hook (Copilot sets COPILOT_CLI=1).
function Test-CopilotHarness {
    return ($env:COPILOT_CLI -eq '1')
}

<#
  Short, filename-safe form of a session id, used to name per-session files.
#>
function Get-SessionShortId {
    param([string]$SessionId)

    if (-not $SessionId) { return 'unknown' }
    return $SessionId.Substring(0, [Math]::Min(8, $SessionId.Length))
}

<#
  Recording is opt-in, per session. A session is recorded only once its marker
  <worklog>\.state\recording-<short id> exists; worklog-record.ps1 creates it
  when the user asks ("record this session", or /work-checkpoint). Without the
  marker the facts and checkpoint hooks do nothing, so a work root as broad as
  the Desktop does not fill the log with every quick unrelated session.

  A resumed session keeps its session id, so its marker - and its recording -
  carry over.
#>
function Get-RecordingMarker {
    param([string]$SessionId)
    Join-Path (Join-Path (Get-WorklogRoot) '.state') ('recording-' + (Get-SessionShortId $SessionId))
}

function Test-SessionRecording {
    param([string]$SessionId)
    if (-not $SessionId) { return $false }
    return (Test-Path (Get-RecordingMarker $SessionId))
}

<#
  Removes per-session state (recording markers, checkpoint timers) untouched
  for $Days days. Called once per session start - cheap, and keeps .state from
  growing forever. A recorded session that is resumed refreshes its marker.
#>
function Remove-StaleSessionState {
    param([int]$Days = 14)
    $dir = Join-Path (Get-WorklogRoot) '.state'
    if (-not (Test-Path $dir)) { return }
    $cut = (Get-Date).AddDays(-$Days)
    Get-ChildItem $dir -File -ErrorAction SilentlyContinue |
        Where-Object { $_.LastWriteTime -lt $cut } |
        Remove-Item -Force -ErrorAction SilentlyContinue
}

<#
  Reads <work root>\workflows.config.json (written by install.ps1, same shape
  as config.example.json). Returns $null when the file is missing or not valid
  JSON, so every caller must fall back to a default - config is a convenience,
  never a reason for a hook to fail.
#>
function Get-WorkflowsConfig {
    $path = Join-Path (Get-WorkRoot) 'workflows.config.json'
    if (-not (Test-Path $path)) { return $null }
    try {
        return (Get-Content $path -Raw -Encoding utf8 | ConvertFrom-Json)
    } catch {
        return $null
    }
}
