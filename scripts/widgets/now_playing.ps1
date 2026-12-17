# Glass Bench "Now playing": reads/controls the current Windows media session (Spotify, browsers, etc).
# Usage: powershell -NoProfile -ExecutionPolicy Bypass -File now_playing.ps1 [poll|toggle|next|prev]
# Poll prints one JSON line: {"title","artist","album","status","app"}.
param([string]$Cmd = "poll")
$ErrorActionPreference = "Stop"
try {
  Add-Type -AssemblyName System.Runtime.WindowsRuntime
  $M = [Windows.Media.Control.GlobalSystemMediaTransportControlsSessionManager, Windows.Media.Control, ContentType = WindowsRuntime]
  $P = [Windows.Media.Control.GlobalSystemMediaTransportControlsSessionMediaProperties, Windows.Media.Control, ContentType = WindowsRuntime]
  $asTask = ([System.WindowsRuntimeSystemExtensions].GetMethods() | Where-Object {
      $_.Name -eq 'AsTask' -and $_.GetParameters().Count -eq 1 -and $_.GetParameters()[0].ParameterType.Name -eq 'IAsyncOperation`1' })[0]
  function Wait-Op($op, $type) {
    $t = $asTask.MakeGenericMethod($type).Invoke($null, @($op))
    [void]$t.Wait(4000)
    return $t.Result
  }
  $mgr = Wait-Op ($M::RequestAsync()) $M
  # Prefer a session that is playing (a browser tab playing Spotify) over the "current" one,
  # which Windows may leave on a paused app.
  $s = $null
  foreach ($c in $mgr.GetSessions()) {
    if ([string]$c.GetPlaybackInfo().PlaybackStatus -eq "Playing") { $s = $c; break }
  }
  if ($null -eq $s) { $s = $mgr.GetCurrentSession() }
  if ($null -eq $s) { Write-Output "{}"; exit 0 }
  switch ($Cmd) {
    "toggle" { [void](Wait-Op ($s.TryTogglePlayPauseAsync()) ([bool])); break }
    "next"   { [void](Wait-Op ($s.TrySkipNextAsync()) ([bool])); break }
    "prev"   { [void](Wait-Op ($s.TrySkipPreviousAsync()) ([bool])); break }
  }
  $p = Wait-Op ($s.TryGetMediaPropertiesAsync()) $P
  $o = [ordered]@{
    title  = [string]$p.Title
    artist = [string]$p.Artist
    album  = [string]$p.AlbumTitle
    status = [string]$s.GetPlaybackInfo().PlaybackStatus
    app    = [string]$s.SourceAppUserModelId
  }
  Write-Output ($o | ConvertTo-Json -Compress)
} catch {
  Write-Output "{}"
}
