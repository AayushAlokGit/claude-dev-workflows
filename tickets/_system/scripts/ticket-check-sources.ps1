<#
  Checks that gather gave every source file an owner. It lists the files itself
  (jira-attachments\ or raw\, and inputs\ with subfolders) and looks for each
  one in the Gather part of the context gathering log in research\context.md,
  on a line that names its owner (an arrow, then "gather" or "agent <id>"). Plain code,
  and it does not trust gather's own list, so a gap can't be talked away.

    powershell -NoProfile -ExecutionPolicy Bypass -File ticket-check-sources.ps1 -Ticket "<vault>\<KEY>"

  Prints one line per file without an owner ("<path>: not given to any digest"),
  or "OK: <n> files, all assigned". Loom links have no file and are not checked.
  Exit code 0 either way; 2 if the log cannot be found.
#>
param([Parameter(Mandatory)][string]$Ticket)

$ctx = Join-Path $Ticket 'research\context.md'
if (-not (Test-Path -LiteralPath $ctx)) { Write-Output "ERROR: no $ctx - gather did not start the log"; exit 2 }
$lines = Get-Content -LiteralPath $ctx -Encoding utf8
$start = ($lines | Select-String -Pattern '^\*\*Gather:\*\*' | Select-Object -First 1).LineNumber
if (-not $start) { Write-Output "ERROR: $ctx has no '**Gather:**' log section"; exit 2 }
$gather = @()
foreach ($l in $lines[$start..($lines.Count - 1)]) {
  if ($l -match '^\*\*\w+:\*\*' -or $l -match '^## ') { break }
  if ($l -match "($([char]0x2192)|->)\s*\S") { $gather += $l.Replace('\', '/').ToLowerInvariant() }
}

$root = (Resolve-Path -LiteralPath $Ticket).Path
$files = foreach ($dir in 'jira-attachments', 'raw', 'inputs') {
  $d = Join-Path $root $dir
  if (Test-Path -LiteralPath $d) { Get-ChildItem -LiteralPath $d -Recurse -File }
}
$files = @($files)
$missing = @(foreach ($f in $files) {
  $rel = $f.FullName.Substring($root.Length + 1).Replace('\', '/')
  $key = $rel.ToLowerInvariant()
  if (-not ($gather | Where-Object { $_.Contains($key) })) { $rel }
})
if ($missing.Count) { $missing | ForEach-Object { Write-Output "${_}: not given to any digest" } }
else { Write-Output "OK: $($files.Count) files, all assigned" }
exit 0
