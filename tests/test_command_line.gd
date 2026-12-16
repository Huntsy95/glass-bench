extends SceneTree
## Run: godot --headless --path . --script res://tests/test_command_line.gd

const Commands := preload("res://scripts/commands.gd")
var failures := 0


func check(cond: bool, label: String) -> void:
	if cond:
		print("  ok  ", label)
	else:
		failures += 1
		printerr("  FAIL ", label)


func _key(code: int, uni := 0) -> InputEventKey:
	var e := InputEventKey.new()
	e.keycode = code
	e.unicode = uni
	e.pressed = true
	return e


func _type(m: Node, text: String) -> void:
	for ch in text:
		var u := ch.unicode_at(0)
		m._unhandled_key_input(_key(u if ch != " " else KEY_SPACE, u))
	m._unhandled_key_input(_key(KEY_ENTER))


func _init() -> void:
	var cases := {"l": "line", "LINE": "line", "Rec": "box", "rectang": "box", "tr": "trim", "t": "trim",
		"ex": "extend", "mi": "mirror", "ro": "rotate", "q": "rotate", "ar": "array", "r": "array",
		"p": "polar", "arraypolar": "polar", "o": "offset", "v": "select", "e": "erase", "delete": "erase",
		"u": "undo", "redo": "redo", "z": "zoom", "?": "help", "Grid": "grid", "c": "circle", "a": "arc"}
	for k in cases:
		check(Commands.resolve(k)["cmd"] == cases[k], "%s -> %s" % [k, cases[k]])
	var r := Commands.resolve("  THEME Blueprint ")
	check(r["cmd"] == "theme" and r["args"] == ["blueprint"], "THEME arg lowercased")
	r = Commands.resolve("xyz")
	check(r["cmd"] == "" and r["word"] == "XYZ", "unknown command keeps word")
	check(Commands.resolve("")["cmd"] == "", "empty is not a command")

	var m: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(m)
	for i in 10: await process_frame
	var was: String = m._load_setting("cmdline", "true")
	m.set_cmdline(true)
	await process_frame
	check(m.cmd_box.is_visible_in_tree(), "command row visible when on")
	check(m.canvas.is_ancestor_of(m.cmd_box) == false and m.hud_layer.is_ancestor_of(m.cmd_box), "command row lives in the canvas overlay")
	check(m.cmd_panel.size.y < 34.0, "collapsed command line is one row (%.0f px)" % m.cmd_panel.size.y)
	check(m.cmd_hint_label.visible and m.cmd_hint_label.text.contains("F1"), "idle row shows a hint")
	_type(m, "l")
	check(m.canvas.tool == "line", "l + Enter selects line")
	check(m.cmd_buf == "", "buffer cleared after run")
	_type(m, "3,4")
	check(m.canvas._clicks.size() == 1, "typed point commits via command line")
	_type(m, "ex")
	check(m.canvas.tool == "trim" and m.canvas.extend_mode, "EX sets extend mode")
	_type(m, "t")
	check(m.canvas.tool == "trim" and not m.canvas.extend_mode, "T resets extend mode")
	m._unhandled_key_input(_key(KEY_ENTER))
	check(m.canvas.tool == "trim", "empty Enter repeats last")
	_type(m, "v")
	_type(m, "xyz")
	check(m.cmd_history.has("Unknown command \"XYZ\". Press F1 for help."), "unknown logged")
	_type(m, "theme blueprint")
	check(m.theme_id == "blueprint", "THEME blueprint")
	_type(m, "theme workshop")
	check(m.theme_id == "workshop", "THEME workshop")
	var ortho: bool = m.canvas.ortho
	_type(m, "ortho")
	check(m.canvas.ortho != ortho, "ORTHO toggles")
	_type(m, "ortho")
	m._unhandled_key_input(_key(KEY_L, 108))
	check(m.cmd_buf == "l", "letters buffer instead of hotkeys")
	m._unhandled_key_input(_key(KEY_ESCAPE))
	check(m.cmd_buf == "", "Esc clears buffer")
	# History: F2 and the chevron
	m._unhandled_key_input(_key(KEY_F2))
	await process_frame
	await process_frame
	check(m.cmd_expanded and m.cmd_hist_panel.visible, "F2 expands the history")
	check(m.cmd_hist_text.text.contains("Command: THEME BLUEPRINT"), "history lists earlier commands")
	check(m.cmd_box.size.y > m.cmd_panel.size.y + 40.0 and m.cmd_box.size.y < 260.0, "history grows upward, capped (%.0f px)" % m.cmd_box.size.y)
	check(is_equal_approx(m.cmd_box.position.y + m.cmd_box.size.y, m.hud_layer.size.y - 8.0), "command box stays on the bottom edge")
	m.cmd_expand_button.toggled.emit(false)
	check(not m.cmd_expanded and not m.cmd_hist_panel.visible, "chevron collapses the history")
	m._unhandled_key_input(_key(KEY_F2))
	m._unhandled_key_input(_key(KEY_F2))
	check(not m.cmd_expanded, "F2 again collapses")
	# Results show in the row
	m.ribbon_note("Saved 3 pages")
	check(m.status.visible and m.status.text == "Saved 3 pages" and not m.cmd_hint_label.visible, "last result replaces the hint")
	m._set_cmdline(false)
	await process_frame
	check(not m.cmd_box.visible, "row hidden when off")
	check(m.status_cluster.is_visible_in_tree(), "status cluster stays when the command line is off")
	check(m.status_float.visible and m.status_float.text == "Saved 3 pages", "status shows top-left when the row is off")
	m._unhandled_key_input(_key(KEY_L, 108))
	check(m.canvas.tool == "line", "off: hotkey L still works")
	m._unhandled_key_input(_key(KEY_9, 57).duplicate())
	m._set_cmdline(was == "true")
	print("FAILED: %d" % failures if failures else "All tests passed.")
	quit(1 if failures else 0)
