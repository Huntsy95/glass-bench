extends SceneTree
## Compact ribbon, split-button variants, header icons and clock. Run with:
##   godot --headless --path . --script res://tests/test_ribbon.gd

var failures := 0


func _init() -> void:
	# A saved ribbon position is restored at startup.
	var cf := ConfigFile.new()
	cf.load("user://settings.cfg")
	cf.set_value("ui", "ribbon_pos", "left")
	cf.set_value("ui", "ribbon_variants", "")
	cf.save("user://settings.cfg")
	root.size = Vector2i(1440, 900)
	var m: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(m)
	for i in 10:
		await process_frame
	root.size = Vector2i(1440, 900)
	for i in 4:
		await process_frame
	await _run(m)
	print("FAILED: %d" % failures if failures else "All tests passed.")
	quit(1 if failures else 0)


func check(cond: bool, label: String) -> void:
	if cond:
		print("  ok  ", label)
	else:
		failures += 1
		printerr("  FAIL ", label)


func _run(m: Node) -> void:
	var r: Ribbon = m.ribbon
	var c: DesignCanvas = m.canvas
	check(r != null and r.is_inside_tree(), "ribbon exists")
	check(r.pos == "left" and m._load_setting("ribbon_pos", "") == "left", "saved ribbon_pos loads at startup")
	check(r.find_child("Pin", true, false) == null, "no dock or pin controls")
	var gear := 0
	for b in r.find_children("*", "Button", true, false):
		var tt: String = (b as Button).tooltip_text
		if tt.begins_with("Customize") or tt.begins_with("Pin") or tt.begins_with("Dock"):
			gear += 1
	check(gear == 0, "no customize / dock / pin buttons")

	# Every position builds, the canvas keeps most of the window, flyout works.
	for mode in Ribbon.POSITIONS:
		r.set_position_mode(mode)
		for i in 3:
			await process_frame
		var frame := m.find_child("CanvasFrame", true, false) as Control
		var share := frame.size.x * frame.size.y / (1440.0 * 900.0)
		var side_w: float = 304.0 + 10.0  # the right-hand side panel is not the ribbon's to give back
		var share_ex := frame.size.x * frame.size.y / ((1440.0 - side_w) * 900.0)
		check(r.pos == mode and r.get_parent() == r.holders[mode] and r.is_visible_in_tree(), "%s: ribbon placed and visible" % mode)
		check(share >= 0.65 and share_ex >= 0.75, "%s: canvas frame is %.0f%% of the window, %.0f%% of the area left of the side panel" % [mode, share * 100.0, share_ex * 100.0])
		check(m._load_setting("ribbon_pos", "") == mode, "%s: persisted" % mode)
		var hud: Rect2 = m.hud_layer.get_global_rect()
		check(frame.get_global_rect().encloses(hud) and not r.get_global_rect().intersects(m.cmd_box.get_global_rect()), "%s: overlay row not covered" % mode)
		if r.is_vertical():
			check(r.size.x <= 110 and r.size.y > 300, "%s: compact vertical strip (%.0f px wide)" % [mode, r.size.x])
		else:
			check(r.size.y <= 60 and r.size.x > 600, "%s: compact one row (%.0f px high)" % [mode, r.size.y])
		var ab := r.item_buttons["array"] as Button
		var menu := r.open_variants("array")
		await process_frame
		var bx := ab.get_global_rect()
		check(menu.visible and menu.item_count == 3, "%s: flyout opens" % mode)
		if mode == "left":
			check(menu.position.x >= int(bx.end.x), "left: flyout opens to the side")
		if mode == "right":
			check(menu.position.x + menu.size.x <= int(bx.position.x) + 2, "right: flyout opens to the side")
		menu.hide()
		r.select_tab("glass")
		check((r.tab_boxes["glass"] as Control).visible and not (r.tab_boxes["home"] as Control).visible, "%s: tab switch" % mode)
		r.select_tab("home")
	m.run_command("RIBBON BOTTOM")
	check(r.pos == "bottom", "RIBBON BOTTOM command")
	m.run_command("ribbon left")
	check(r.pos == "left", "RIBBON LEFT command")
	check(not m.run_command("ribbon sideways") and r.pos == "left", "bad RIBBON argument ignored")
	r.set_position_mode("top")

	r.choose_variant("trim", "extend")
	check(c.tool == "trim" and c.extend_mode and r.face_of("trim") == "extend", "Extend variant keeps the extend face")
	r.choose_variant("box", "nope")
	check(r.face_of("box") == "box", "unknown variant ignored")
	check(Ribbon.parse_variants("[1]") == Ribbon.default_variants(), "bad variants fall back to default")
	c.set_tool("select")

	(r.item_buttons["text"] as Button).pressed.emit()
	check(m.status.text.begins_with("Coming later"), "placeholder shows status")

	r.toggle_minimized()
	await process_frame
	await process_frame
	check(r.minimized and r.is_collapsed(), "minimize collapses")
	check(not r.holder.visible and m.ribbon_restore.is_visible_in_tree(), "minimized ribbon hides its row; header shows a restore arrow")
	m.ribbon_restore.pressed.emit()
	check(not r.minimized and not r.is_collapsed(), "restore expands")

	# Header icon buttons
	for id in ["new_file", "open", "save", "save_as", "export"]:
		var b: Button = m.file_buttons.get(id)
		check(b != null and b.is_visible_in_tree() and b.tooltip_text != "" and b.size.x <= 34, "header icon %s" % id)
	check((m.file_buttons["save_as"] as Button).tooltip_text.contains("Ctrl+Shift+S"), "save as tooltip has hotkey")
	check((m.file_buttons["new_file"] as Button).tooltip_text.contains("Ctrl+N"), "new tooltip has hotkey")
	check(m.get("font_option") == null and not "FONTS" in m, "font dropdown gone")
	check(m.theme.default_font != null and m.theme.default_font.resource_path.ends_with("SpaceGrotesk.ttf"), "Space Grotesk is the UI font")
	check(m.step_buttons[0].get_parent().get_parent() == m.settings_button.get_parent(), "steps share the header row (with the settings gear)")

	check(m.clock_label != null and m.clock_label.text != "", "clock label exists")
	var re := RegEx.create_from_string("^\\d{1,2}:\\d{2} (AM|PM)$")
	check(re.search(m.clock_label.text) != null, "clock text is 12-hour: " + m.clock_label.text)
	check(m.clock_text({"hour": 0, "minute": 5}) == "12:05 AM" and m.clock_text({"hour": 14, "minute": 47}) == "2:47 PM", "clock formatting")
	m.set_clock_visible(false)
	check(not m.clock_label.visible, "clock can be hidden")

	# restore defaults
	r.reset_layout()
	if r.minimized:
		r.toggle_minimized()
	m.set_clock_visible(true)
	check(r.face_of("array") == "array" and r.pos == "top" and not r.minimized, "defaults restored")
