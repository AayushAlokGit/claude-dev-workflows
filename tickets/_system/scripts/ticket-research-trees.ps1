<#
  Gives research agents an up-to-date, read-only copy of each repo.

  Working checkouts are usually parked on an old ticket branch (often one that
  already shipped), so researching them describes code that is not on main.
  This keeps one detached worktree per repo at origin/main under
  <work root>\.research\ and never touches the working checkouts or their
  branches. The leading dot keeps ripgrep and Glob from surfacing these copies
  in ordinary searches from the work root.

    powershell -NoProfile -File ticket-research-trees.ps1 [-Ticket PROJ-1234]

  Repos come from <work root>\workflows.config.json (repos[].name); -Repos
  overrides. Each repo's working checkout is expected at <work root>\<repo>.

  With -Ticket, also lists branches named after the ticket and how far each
  is ahead of main - a carried ticket's real state lives on its branch.
  -NoSync skips fetch and update: parallel ticket agents use it so they never
  run git fetch on the same repo at once. The skill syncs once, up front.
#>
[CmdletBinding()]
param(
  [string]$Ticket = '',
  [string[]]$Repos = @(),
  [switch]$NoSync
)

$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'ticket-config.ps1')
$WorkRoot = Get-TicketWorkRoot
$Research = Join-Path $WorkRoot '.research'

if (-not $Repos.Count) {
  $found = Get-TicketRepos -WorkRoot $WorkRoot
  $Repos = $found.Names
  if (-not $Repos.Count) { throw "ticket-research-trees: no repos - list them in $($found.Path) (repos[].name) or pass -Repos" }
  if ($found.Source -eq 'discovered') { Write-Output "(no repos in $($found.Path) - using git repos found in $WorkRoot)" }
}
if (-not (Test-Path $Research)) { New-Item -ItemType Directory -Force -Path $Research | Out-Null }

# git reports progress on stderr; PowerShell 5.1 would treat that as an error under 'Stop'.
function Invoke-Git { $ErrorActionPreference = 'Continue'; $o = & git.exe @args 2>&1; if ($LASTEXITCODE -ne 0) { throw "git $($args -join ' '): $o" }; $o }

foreach ($r in $Repos) {
  $repo = Join-Path $WorkRoot $r
  $tree = Join-Path $Research $r
  try {
    if (-not (Test-Path (Join-Path $repo '.git'))) { throw "no git checkout at $repo" }
    if (-not $NoSync) {
      Invoke-Git -C $repo fetch origin --prune --quiet | Out-Null
      if (Test-Path (Join-Path $tree '.git')) {
        Invoke-Git -C $tree checkout --detach --force origin/main --quiet | Out-Null
      } else {
        Invoke-Git -C $repo worktree prune | Out-Null   # clears a stale entry if the folder was deleted by hand
        Invoke-Git -C $repo worktree add --detach $tree origin/main | Out-Null
      }
    } elseif (-not (Test-Path (Join-Path $tree '.git'))) {
      throw "no research tree yet - run once without -NoSync"
    }
    $head = (Invoke-Git -C $tree log -1 --format='%h %cs %s') -join ''
    Write-Output ("{0,-17} {1}  (main: {2})" -f $r, $tree, $head)

    if ($Ticket) {
      # Case-insensitive: teams mix PROJ-1234 and proj-1234 in branch names.
      $branches = @(Invoke-Git -C $repo branch -a --ignore-case --list "*$Ticket*" --format='%(refname:short)') | Where-Object { $_ }
      foreach ($b in $branches) {
        $ahead = (Invoke-Git -C $repo rev-list --count "origin/main..$b") -join ''
        Write-Output ("{0,-17}   branch {1}  ({2} commits ahead of main)" -f '', $b, $ahead)
      }
      if (-not $branches.Count) { Write-Output ("{0,-17}   no branches matching *{1}*" -f '', $Ticket) }
    }
  } catch {
    Write-Output ("{0,-17} FAILED - {1}" -f $r, $_.Exception.Message)
  }
}
