extends SceneTree
## Hotkey captions on the header icons, hotkey tags on the bottom status buttons, and the
## redrawn trim / rotate / scale / chamfer icons. Run with:
##   godot --headless --path . --script res://tests/test_hotkey_labels.gd

var failures := 0


func _init() -> void:
	var m: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(m)
	for i in 10:
		await process_frame
	await _run(m)
	# the group letter stays on every variant (Rectangle: B, Circle: C, Line: L)
	var r = m.ribbon
	for pair in [["box", "box_center", "B"], ["box", "box_3p", "B"], ["circle", "circle_2p", "C"], ["line", "polyline", "L"]]:
		r._remember_variant(pair[0], pair[1])
		check(r.hotkey_of(pair[0]) == pair[2], "%s keeps its %s letter on %s (%s)" % [pair[0], pair[2], pair[1], r.hotkey_of(pair[0])])
		r._remember_variant(pair[0], pair[0])
	var hl: Label = r.hotkey_badges["box"]
	check(hl.position == Vector2(4, 1), "letter sits 1 px off the corner")
	m.apply_theme("workshop")
	print("FAILED: %d" % failures if failures else "All tests passed.")
	quit(1 if failures else 0)


func check(cond: bool, label: String) -> void:
	if cond:
		print("  ok  ", label)
	else:
		failures += 1
		printerr("  FAIL ", label)


func _key(code: Key, ctrl := false) -> InputEventKey:
	var e := InputEventKey.new()
	e.keycode = code
	e.pressed = true
	e.ctrl_pressed = ctrl
	return e


func _run(m: Node) -> void:
	# ---- header captions ----
	var help_b := m.find_child("HeaderHelp", true, false) as Button
	var gal_b := m.find_child("HeaderGallery", true, false) as Button
	var header := {"keyboard": help_b, "open": m.file_buttons.get("open"), "save": m.file_buttons.get("save")}
	var want := {"keyboard": "F1", "open": "Ctrl+O", "save": "Ctrl+S"}
	for id in want:
		var b: Button = header[id]
		check(b != null, "%s header button exists" % id)
		if b == null:
			continue
		var cap := b.get_node_or_null("HotkeyCaption") as Label
		check(cap != null and cap.text == want[id], "%s shows caption %s" % [id, want[id]])
		check(b.tooltip_text.contains("(%s)" % want[id]), "%s caption matches its tooltip" % id)
		if cap:
			check(cap.get_theme_constant("outline_size") > 0 and cap.get_theme_color("font_color") == Color.WHITE,
				"%s caption is white with a dark outline on a dark theme" % id)
			check(cap.position.x >= 18.0 and cap.position.x + cap.size.x <= b.size.x + 0.5,
				"%s caption sits beside the icon, inside the button" % id)
		check(is_equal_approx(b.size.y, gal_b.size.y), "%s keeps the header button height" % id)
	check(m.file_buttons["new_file"].get_node_or_null("HotkeyCaption") == null, "New has no caption (kept compact)")
	# The captions name real bindings (the handlers that react to the key).
	var src := (m.get_script() as GDScript).source_code
	check(src.contains("KEY_F1: _on_f1()"), "F1 is bound")
	check(src.contains("KEY_O: _on_open()"), "Ctrl+O is bound to open")
	check(src.contains("_on_save()") and src.contains("KEY_S:"), "Ctrl+S is bound to save")
	# Light theme: the caption turns ink so it reads on a pale button.
	m.apply_theme("daylight", false)
	for i in 3:
		await process_frame
	var cap_l := help_b.get_node("HotkeyCaption") as Label
	check(cap_l.get_theme_color("font_color").get_luminance() < 0.3, "caption turns dark on a light theme")
	m.apply_theme("workshop", false)
	for i in 3:
		await process_frame

	# ---- bottom status buttons ----
	var ref := Button.new()
	ref.theme_type_variation = "HudToggle"
	ref.text = "GRID"
	ref.toggle_mode = true
	m.sb_buttons["grid"].get_parent().add_child(ref)
	await process_frame
	var ref_icon := Button.new()
	ref_icon.theme_type_variation = "HudToggle"
	ref_icon.icon = m.sb_buttons["stats"].icon
	ref_icon.toggle_mode = true
	m.sb_buttons["grid"].get_parent().add_child(ref_icon)
	await process_frame
	var row_h: float = ref.get_combined_minimum_size().y
	var icon_h: float = ref_icon.get_combined_minimum_size().y
	var expect := {"grid": "F7", "gsnap": "F9", "ortho": "F8", "osnap": "F3", "axes": "X",
		"hud": "F12", "fill": "F6", "cmd": "Ctrl+9", "stats": "F4"}
	for k in expect:
		var b: Button = m.sb_buttons.get(k)
		check(b != null, "status button %s exists" % k)
		if b == null:
			continue
		var tag := b.get_node_or_null("HotkeyTag") as Label
		check(tag != null and tag.text == expect[k], "%s shows %s" % [k, expect[k]])
		check(b.tooltip_text.contains(expect[k]), "%s tag matches its tooltip" % k)
		check(is_equal_approx(b.get_combined_minimum_size().y, icon_h if b.text == "" else row_h), "%s keeps the row height" % k)
		if tag:
			check(tag.get_theme_font_size("font_size") < b.get_theme_font_size("font_size"), "%s tag is smaller than the word" % k)
			var word_w := b.get_theme_font("font").get_string_size(b.text, HORIZONTAL_ALIGNMENT_LEFT, -1, b.get_theme_font_size("font_size")).x
			check(tag.position.x >= word_w, "%s tag comes after the word" % k)
		# The key really flips this button.
		var parts := String(expect[k]).split("+")
		var code := OS.find_keycode_from_string(parts[-1])
		var was := b.button_pressed
		m._unhandled_key_input(_key(code, parts.size() > 1))
		for i in 2:
			await process_frame
		check(b.button_pressed != was, "%s key flips %s" % [expect[k], k])
		m._unhandled_key_input(_key(code, parts.size() > 1))
		for i in 2:
			await process_frame
		check(b.button_pressed == was, "%s key flips %s back" % [expect[k], k])
	ref.queue_free()
	ref_icon.queue_free()
	check(is_equal_approx(m.status_cluster.get_combined_minimum_size().y, m.status_cluster.size.y), "status cluster height unchanged")

	# ---- redrawn icons ----
	for id in ["trim", "rotate", "scale", "chamfer"]:
		var p := "res://assets/icons/%s.svg" % id
		check(FileAccess.file_exists(p) and FileAccess.file_exists(p + ".import"), "%s icon and import exist" % id)
		var tex := load(p) as Texture2D
		check(tex != null and tex.get_width() == 24 and tex.get_height() == 24, "%s icon imports at 24 px" % id)
		var svg := FileAccess.get_file_as_string(p).to_lower()
		check(svg.contains("#f2b84b") and not svg.contains("#dfe6ee"), "%s is a white silhouette with one accent touch (no gray)" % id)
		check(svg.contains("#ffffff") and svg.contains("#0e1117"), "%s keeps white fill and dark outline" % id)
