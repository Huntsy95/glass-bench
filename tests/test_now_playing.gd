extends SceneTree
## godot --headless --path . --script res://tests/test_now_playing.gd

var failures := 0


func check(cond: bool, label: String) -> void:
	if cond:
		print("  ok  ", label)
	else:
		failures += 1
		printerr("  FAIL ", label)


func _init() -> void:
	var d := NowPlaying.parse_line('{"title":"Song","artist":"Band","album":"LP","status":"Playing","app":"Spotify.exe"}\r\n')
	check(d.title == "Song" and d.artist == "Band" and d.status == "Playing" and d.app == "Spotify.exe", "parse_line valid")
	check(NowPlaying.parse_line("").title == "" and NowPlaying.parse_line("{}").status == "", "parse_line empty")
	check(NowPlaying.parse_line("garbage {{ not json").title == "", "parse_line garbage")
	check(NowPlaying.parse_line("[1,2]").title == "" and NowPlaying.parse_line('noise\n{"title":"X"}').title == "X", "parse_line array / noisy lines")
	check(NowPlaying.display_text({"title": "T", "artist": "A"}) == "A - T", "display text")
	check(NowPlaying.display_text({"title": "x".repeat(80)}).length() == NowPlaying.MAX_CHARS, "display truncates")

	var m: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(m)
	for i in 10:
		await process_frame
	var np: NowPlaying = m.now_playing
	check(np != null and np.get_parent() == m.clock_label.get_parent(), "pill mounted in the status cluster")
	check(np.get_index() == m.clock_label.get_index() - 1, "pill sits before the clock")
	check(not np.visible, "hidden by default")
	if not NowPlaying.is_supported():
		m.set_now_playing(true)
		check(not np.visible, "hides itself on non-Windows without provider")
	np.provider = func(_c = "") -> Dictionary: return {"title": "Song", "artist": "Band", "status": "Playing"}
	m.set_now_playing(true)
	await process_frame
	check(np.visible and np.label.text == "Band - Song", "fake provider shows the pill")
	check(np.btns["toggle"].text != "▶", "pause glyph while playing")
	var cf := ConfigFile.new()
	cf.load("user://settings.cfg")
	check(String(cf.get_value("ui", "now_playing", "")) == "true", "setting persists")
	var p := SettingsPanel.new()
	p.setup(m)
	await process_frame
	check(p.checks.has("now_playing") and p.checks["now_playing"].button_pressed, "settings checkbox reflects it")
	p.checks["now_playing"].disabled = false
	p.checks["now_playing"].button_pressed = false
	check(not np.visible and m._load_setting("now_playing", "") == "false", "checkbox off hides and saves")
	if not NowPlaying.is_supported():
		check(p.checks["now_playing"].text.contains("Windows only"), "setting labelled (Windows only)")
	m.set_now_playing(false)
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://settings.cfg"))
	check(NowPlaying.SCRIPT_SRC == FileAccess.get_file_as_string(NowPlaying.SCRIPT_RES), "the script copy in code matches now_playing.ps1 (exported .exe has no .ps1 file)")
	check(NowPlaying.SCRIPT_SRC.contains("GetSessions()") and NowPlaying.SCRIPT_SRC.contains('"Playing"'), "prefers a playing session (browser tabs)")
	print("FAILED: %d" % failures if failures else "All tests passed.")
	quit(1 if failures else 0)
