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
	m._set_cmdline(true)
	check(m.cmd_panel.visible, "panel visible when on")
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
	m._set_cmdline(false)
	check(not m.cmd_panel.visible, "panel hidden when off")
	m._unhandled_key_input(_key(KEY_L, 108))
	check(m.canvas.tool == "line", "off: hotkey L still works")
	m._unhandled_key_input(_key(KEY_9, 57).duplicate())
	m._set_cmdline(was == "true")
	print("FAILED: %d" % failures if failures else "All tests passed.")
	quit(1 if failures else 0)
