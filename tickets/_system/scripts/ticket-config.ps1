<#
  Shared helper for the ticket scripts. Dot-source it:

    . (Join-Path $PSScriptRoot 'ticket-config.ps1')

  Answers three questions: where is the work root, where do the repos live,
  and which repos are there. The repo list comes from
  <work root>\workflows.config.json (repos[].name), the same file the installer
  writes from config.json. Repos live under reposRoot from that file, or under
  the work root when it is not set. The ticket system must install without the
  worklog system, so this does not reuse the worklog's hook library.
#>

function Get-TicketWorkRoot {
  # tickets\_system\scripts -> tickets\_system -> tickets -> work root
  Split-Path (Split-Path (Split-Path $PSScriptRoot -Parent) -Parent) -Parent
}

# reposRoot from workflows.config.json, else the work root.
function Get-TicketReposRoot {
  param([string]$WorkRoot = (Get-TicketWorkRoot))
  $path = Join-Path $WorkRoot 'workflows.config.json'
  if (Test-Path $path) {
    $raw = Get-Content $path -Raw -Encoding utf8
    try {
      $cfg = $raw | ConvertFrom-Json
      if ($cfg.reposRoot) { return ([string]$cfg.reposRoot).TrimEnd('\', '/') }
    } catch {
      # Hand-edited with single backslashes: still readable by regex.
      $m = [regex]::Match($raw, '"reposRoot"\s*:\s*"([^"]+)"')
      if ($m.Success) { return $m.Groups[1].Value.Replace('\\', '\').TrimEnd('\', '/') }
    }
  }
  return $WorkRoot
}

# Returns @{ Names = string[]; Source = 'config' | 'config (regex)' | 'discovered' | 'none'; Path = config path }
function Get-TicketRepos {
  param([string]$WorkRoot = (Get-TicketWorkRoot))
  $path = Join-Path $WorkRoot 'workflows.config.json'
  $names = @(); $source = 'none'

  if (Test-Path $path) {
    $raw = Get-Content $path -Raw -Encoding utf8
    try {
      $cfg = $raw | ConvertFrom-Json
      $names = @($cfg.repos | ForEach-Object { $_.name } | Where-Object { $_ })
      $source = 'config'
    } catch {
      # A hand-edited file with an unescaped Windows path ("C:\Users\...") is not
      # valid JSON. The repo names are still readable, so don't fail over it.
      $block = [regex]::Match($raw, '"repos"\s*:\s*\[(.*?)\]', 'Singleline')
      if ($block.Success) {
        $names = @([regex]::Matches($block.Groups[1].Value, '"name"\s*:\s*"([^"]+)"') | ForEach-Object { $_.Groups[1].Value })
        $source = 'config (regex)'
      }
    }
  }

  # No config (or no repos in it): use every git repo directly under the repos root.
  if (-not $names.Count) {
    $names = @(Get-ChildItem (Get-TicketReposRoot -WorkRoot $WorkRoot) -Directory -ErrorAction SilentlyContinue |
      Where-Object { $_.Name -notlike '.*' -and (Test-Path (Join-Path $_.FullName '.git')) } |
      ForEach-Object { $_.Name })
    if ($names.Count) { $source = 'discovered' }
  }

  [pscustomobject]@{ Names = $names; Source = $source; Path = $path }
}
