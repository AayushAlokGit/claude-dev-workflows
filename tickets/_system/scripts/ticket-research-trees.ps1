<#
  Gives research agents an up-to-date, read-only copy of each repo.

  Working checkouts are usually parked on an old ticket branch (often one that
  already shipped), so researching them describes code that is not on main.
  This keeps one detached worktree per repo at origin/main under
  <work root>\.research\ and never touches the working checkouts or their
  branches. The leading dot keeps ripgrep and Glob from surfacing these copies
  in ordinary searches from the work root.

    powershell -NoProfile -ExecutionPolicy Bypass -File ticket-research-trees.ps1

  Repos come from <work root>\workflows.config.json (repos[].name); -Repos
  overrides. Each repo's working checkout is expected at <work root>\<repo>.

  A repo with git submodules (.gitmodules) also gets every submodule filled
  in, recursively, each at its own remote default branch - a plain worktree
  leaves submodule folders empty.
  -NoSync skips fetch and update: parallel ticket agents use it so they never
  run git fetch on the same repo at once. The skill syncs once, up front.
#>
[CmdletBinding()]
param(
  [string[]]$Repos = @(),
  [switch]$NoSync
)

$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'ticket-config.ps1')
$WorkRoot = Get-TicketWorkRoot
$ReposRoot = Get-TicketReposRoot -WorkRoot $WorkRoot
$Research = Join-Path $ReposRoot '.research'

if (-not $Repos.Count) {
  $found = Get-TicketRepos -WorkRoot $WorkRoot
  $Repos = $found.Names
  if (-not $Repos.Count) { throw "ticket-research-trees: no repos - list them in $($found.Path) (repos[].name) or pass -Repos" }
  if ($found.Source -eq 'discovered') { Write-Output "(no repos in $($found.Path) - using git repos found in $ReposRoot)" }
}
if (-not (Test-Path $Research)) { New-Item -ItemType Directory -Force -Path $Research | Out-Null }

# git reports progress on stderr; PowerShell 5.1 would treat that as an error under 'Stop'.
function Invoke-Git { $ErrorActionPreference = 'Continue'; $o = & git.exe @args 2>&1; if ($LASTEXITCODE -ne 0) { throw "git $($args -join ' '): $o" }; $o }

# The repo's default branch on origin (origin/HEAD), e.g. origin/develop;
# origin/main or origin/master when origin/HEAD is not set.
function Get-MainRef($repo) {
  $ErrorActionPreference = 'Continue'
  $h = (& git.exe -C $repo symbolic-ref --short refs/remotes/origin/HEAD 2>$null) -join ''
  if ($LASTEXITCODE -eq 0 -and $h) { return $h.Trim() }
  foreach ($c in 'origin/main', 'origin/master', 'origin/develop') {
    & git.exe -C $repo rev-parse --verify --quiet "$c^{commit}" 2>$null | Out-Null
    if ($LASTEXITCODE -eq 0) { return $c }
  }
  return 'origin/main'
}

$ok = @()
foreach ($r in $Repos) {
  $repo = Join-Path $ReposRoot $r
  $tree = Join-Path $Research $r
  try {
    if (-not (Test-Path (Join-Path $repo '.git'))) { throw "no git checkout at $repo" }
    $main = Get-MainRef $repo
    if (-not $NoSync) {
      Invoke-Git -C $repo fetch origin --prune --quiet | Out-Null
      $main = Get-MainRef $repo
      if (Test-Path (Join-Path $tree '.git')) {
        Invoke-Git -C $tree checkout --detach --force $main --quiet | Out-Null
      } else {
        Invoke-Git -C $repo worktree prune | Out-Null   # clears a stale entry if the folder was deleted by hand
        Invoke-Git -C $repo worktree add --detach $tree $main | Out-Null
      }
    } elseif (-not (Test-Path (Join-Path $tree '.git'))) {
      throw "no research tree yet - run once without -NoSync"
    }
    $head = (Invoke-Git -C $tree log -1 --format='%h %cs %s') -join ''
    Write-Output ("{0,-17} {1}  ({2}: {3})" -f $r, $tree, $main, $head)
    $ok += $r

    # Submodules: fill them in at each one's own default branch. A failure is
    # reported but does not drop the parent repo.
    if (-not $NoSync -and (Test-Path (Join-Path $tree '.gitmodules'))) {
      try {
        Invoke-Git -C $tree submodule update --init --recursive --remote --force --quiet | Out-Null
        $subs = @(Invoke-Git -C $tree submodule status --recursive) | Where-Object { $_ }
        Write-Output ("{0,-17}   {1} submodules at their default branches" -f '', $subs.Count)
      } catch {
        Write-Output ("{0,-17}   FAILED submodules - {1}" -f '', $_.Exception.Message)
      }
    }
  } catch {
    Write-Output ("{0,-17} FAILED - {1}" -f $r, $_.Exception.Message)
  }
}

# One line for /ticket-plan: the repos research can use, passed to the workflow as args.repos.
Write-Output ("REPOS: " + (ConvertTo-Json -InputObject @($ok) -Compress))
