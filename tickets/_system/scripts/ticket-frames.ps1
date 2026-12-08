<#
  Turns a screen recording into still frames an agent can look at.
  Claude cannot watch video, so an attachment that is only a recording is
  otherwise skipped without anyone noticing.

  Takes a frame on every scene change (a new screen, a sheet opening) and at
  least every -MaxGap seconds on static stretches, then thins evenly to
  -MaxFrames. File names carry the timestamp, so a plan can cite "0m24s".

    powershell -NoProfile -ExecutionPolicy Bypass -File ticket-frames.ps1 -Video "<ticket>\raw\bug.mov"

  Output: <video dir>\frames\<video name>\f01-0m24s.jpg ...  (one line printed per frame)
#>
[CmdletBinding()]
param(
  [Parameter(Mandatory=$true)][string]$Video,
  [string]$OutDir = '',
  [int]$MaxFrames = 40,
  [int]$MaxGap = 8,
  [double]$Scene = 0.08
)

$ErrorActionPreference = 'Stop'
if (-not (Get-Command ffmpeg -ErrorAction SilentlyContinue)) { throw 'ticket-frames: ffmpeg not on PATH (winget install Gyan.FFmpeg)' }
$Video = (Resolve-Path $Video).Path
$name  = [IO.Path]::GetFileNameWithoutExtension($Video)
if (-not $OutDir) { $OutDir = Join-Path (Join-Path (Split-Path $Video) 'frames') $name }
if (Test-Path $OutDir) { Remove-Item (Join-Path $OutDir '*') -Force } else { New-Item -ItemType Directory -Force -Path $OutDir | Out-Null }

# Scene change OR first frame OR MaxGap seconds since the last kept frame.
$select = "select='gt(scene\,$Scene)+isnan(prev_selected_t)+gte(t-prev_selected_t\,$MaxGap)',showinfo,scale='min(1280\,iw)':-2"
$tmp = Join-Path $OutDir 'raw-%04d.jpg'
# ffmpeg logs to stderr; PowerShell 5.1 would treat that as a terminating error under 'Stop'.
$ErrorActionPreference = 'Continue'
$log = & ffmpeg -hide_banner -nostdin -i $Video -vf $select -fps_mode vfr -q:v 3 $tmp 2>&1 | Out-String
$ErrorActionPreference = 'Stop'
if ($LASTEXITCODE -ne 0) { throw "ticket-frames: ffmpeg failed on $Video`n$($log.Substring([math]::Max(0, $log.Length - 800)))" }

# showinfo logs one pts_time per kept frame, in output order.
$times = [regex]::Matches($log, 'pts_time:([\d.]+)') | ForEach-Object { [double]$_.Groups[1].Value }
$files = @(Get-ChildItem $OutDir -Filter 'raw-*.jpg' | Sort-Object Name)
if (-not $files.Count) { throw "ticket-frames: ffmpeg produced no frames for $Video" }

# Thin evenly rather than truncate, so the end of the recording survives.
$keep = @{}
if ($files.Count -le $MaxFrames) { 0..($files.Count - 1) | ForEach-Object { $keep[$_] = $true } }
else { 0..($MaxFrames - 1) | ForEach-Object { $keep[[int][math]::Round($_ * ($files.Count - 1) / ($MaxFrames - 1))] = $true } }

$n = 0
for ($i = 0; $i -lt $files.Count; $i++) {
  if (-not $keep[$i]) { Remove-Item $files[$i].FullName -Force; continue }
  $n++
  $t = if ($i -lt $times.Count) { $times[$i] } else { 0 }
  $stamp = '{0}m{1:00}s' -f [int][math]::Floor($t / 60), [int][math]::Floor($t % 60)
  $final = Join-Path $OutDir ('f{0:00}-{1}.jpg' -f $n, $stamp)
  Move-Item $files[$i].FullName $final -Force
  Write-Output $final
}
if ($files.Count -gt $MaxFrames) { Write-Output "(thinned $($files.Count) candidate frames to $MaxFrames)" }
