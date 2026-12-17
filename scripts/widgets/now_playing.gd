class_name NowPlaying
extends HBoxContainer
## "Now playing" pill: reads the Windows media session (Spotify or anything that reports to the
## system media controls) through PowerShell 5.1 + WinRT. No login, no web API.
## Polls every POLL_SEC with at most one powershell.exe at a time (killed after TIMEOUT_SEC).
## Hidden on non-Windows unless a test provider Callable (-> Dictionary) is injected.

const POLL_SEC := 3.0
const TIMEOUT_SEC := 5.0
const SCRIPT_RES := "res://scripts/widgets/now_playing.ps1"
const SCRIPT_USER := "user://now_playing.ps1"
## Copy of now_playing.ps1 kept in code: exported builds only pack resources, so the .ps1 file
## itself is missing from the .exe (tests check the two stay the same).
const SCRIPT_SRC := """# Glass Bench "Now playing": reads/controls the current Windows media session (Spotify, browsers, etc).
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
"""
const MAX_CHARS := 34

var provider := Callable()  ## test hook: returns a parsed Dictionary instead of spawning PowerShell
var info := {}
var enabled := false
var label: Label
var note: Label
var btns: Dictionary = {}
var _pid := -1
var _pipe: FileAccess
var _started := 0
var _timer: Timer
var _hover := false


static func is_supported() -> bool:
	return OS.get_name() == "Windows"


## Parses one line of script output. Always returns title/artist/album/status/app strings
## (all empty when the text is blank, garbage or not an object).
static func parse_line(text: String) -> Dictionary:
	var out := {"title": "", "artist": "", "album": "", "status": "", "app": ""}
	var lines := text.strip_edges().split("\n", false)
	for i in range(lines.size() - 1, -1, -1):
		var l := lines[i].strip_edges()
		if not l.begins_with("{"):
			continue
		var v: Variant = JSON.parse_string(l)
		if v is Dictionary:
			for k in out:
				out[k] = str(v.get(k, "")).strip_edges()
			return out
	return out


## "Artist - Title", or just whichever part exists, shortened with an ellipsis.
static func display_text(d: Dictionary, max_chars := MAX_CHARS) -> String:
	var t := String(d.get("title", ""))
	var a := String(d.get("artist", ""))
	var s := t if a.is_empty() else (a if t.is_empty() else "%s - %s" % [a, t])
	if s.length() > max_chars:
		s = s.substr(0, max_chars - 1).strip_edges() + "…"
	return s


func _init() -> void:
	name = "NowPlaying"
	add_theme_constant_override("separation", 1)
	visible = false
	note = Label.new()
	note.text = "♪"
	note.theme_type_variation = "DimLabel"
	note.add_theme_font_size_override("font_size", 12)
	add_child(note)
	label = Label.new()
	label.theme_type_variation = "DimLabel"
	label.add_theme_font_size_override("font_size", 12)
	label.mouse_filter = Control.MOUSE_FILTER_PASS
	add_child(label)
	for p in [["prev", "◀", "Previous track"], ["toggle", "▶", "Play / pause"], ["next", "▶▶", "Next track"]]:
		var b := Button.new()
		b.theme_type_variation = "HudToggle"
		b.text = p[1]
		b.tooltip_text = p[2]
		b.focus_mode = Control.FOCUS_NONE
		b.visible = false
		var cmd: String = p[0]
		b.pressed.connect(func() -> void: command(cmd))
		add_child(b)
		btns[cmd] = b
	mouse_entered.connect(_set_hover.bind(true))
	mouse_exited.connect(_set_hover.bind(false))
	for c in get_children():
		if c is Control and not c is Button:
			(c as Control).mouse_filter = Control.MOUSE_FILTER_PASS
	_timer = Timer.new()
	_timer.wait_time = POLL_SEC
	_timer.timeout.connect(poll)
	add_child(_timer)


func _set_hover(on: bool) -> void:
	_hover = on
	for b in btns.values():
		(b as Button).visible = on and not info.get("title", "").is_empty()


## Turns the widget on or off. Off, or unsupported without a provider, keeps it hidden.
func set_enabled(on: bool) -> void:
	enabled = on
	if on and (is_supported() or provider.is_valid()):
		if _timer.is_inside_tree():
			_timer.start()
		poll()
	else:
		_timer.stop()
		_kill()
		_apply({})


func poll() -> void:
	if not enabled:
		return
	if provider.is_valid():
		_apply(provider.call())
	elif is_supported():
		_spawn("poll")


func command(cmd: String) -> void:
	if provider.is_valid():
		_apply(provider.call(cmd) if provider.get_argument_count() > 0 else provider.call())
	elif is_supported() and _pid < 0:
		_spawn(cmd)


func _apply(d: Dictionary) -> void:
	info = parse_line(JSON.stringify(d))
	var t := String(info.get("title", ""))
	visible = enabled and not t.is_empty()
	label.text = display_text(info)
	label.tooltip_text = "%s\n%s\n%s" % [t, info.get("artist", ""), info.get("album", "")]
	(btns["toggle"] as Button).text = "❚❚" if info.get("status", "") == "Playing" else "▶"
	_set_hover(_hover)


func _spawn(cmd: String) -> void:
	if _pid >= 0:
		return  # one process at a time; _process reaps or kills it
	var path := ProjectSettings.globalize_path(SCRIPT_USER)
	var src := SCRIPT_SRC
	if src.is_empty():
		_apply({})
		return
	var f := FileAccess.open(SCRIPT_USER, FileAccess.WRITE)
	if f == null:
		return
	f.store_string(src)
	f.close()
	var r := OS.execute_with_pipe("powershell.exe", ["-NoProfile", "-NonInteractive", "-WindowStyle", "Hidden", "-ExecutionPolicy", "Bypass", "-File", path, cmd])
	if r.is_empty():
		_apply({})
		return
	_pipe = r["stdio"]
	_pid = int(r["pid"])
	_started = Time.get_ticks_msec()


func _process(_dt: float) -> void:
	if _pid < 0:
		return
	if not OS.is_process_running(_pid):
		var txt := _pipe.get_as_text() if _pipe else ""
		_pipe = null
		_pid = -1
		_apply(parse_line(txt))
	elif Time.get_ticks_msec() - _started > int(TIMEOUT_SEC * 1000.0):
		_kill()
		_apply({})


func _kill() -> void:
	if _pid >= 0:
		OS.kill(_pid)
	_pid = -1
	_pipe = null


func _exit_tree() -> void:
	_kill()
