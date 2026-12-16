extends SceneTree
## Compact ribbon, split-button variants, header icons and clock. Run with:
##   godot --headless --path . --script res://tests/test_ribbon.gd

var failures := 0


func _init() -> void:
	# Old customize / dock / pin settings must be ignored and reset to the default scheme.
	var cf := ConfigFile.new()
	cf.load("user://settings.cfg")
	cf.set_value("ui", "ribbon_dock", "left")
	cf.set_value("ui", "ribbon_pinned", "false")
	cf.set_value("ui", "ribbon_layout", "{\"hidden\":[\"trim\"],\"order\":[]}")
	cf.set_value("ui", "ribbon_variants", "")
	cf.save("user://settings.cfg")
	root.size = Vector2i(1440, 900)
	var m: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(m)
	for i in 10:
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
	check(not Ribbon.ENABLE_CUSTOMIZE, "customize is archived")
	check(r.dock == "top" and r.pinned and (r.tool_buttons["trim"] as Button).visible, "saved dock / pin / layout ignored")
	check(m._load_setting("ribbon_dock", "") == "top" and m._load_setting("ribbon_pinned", "") == "true" and m._load_setting("ribbon_layout", "x") == "", "old ribbon settings reset to defaults")
	check(r.dock_menu == null and r.pin_button == null, "no dock or pin controls")
	var gear := 0
	for b in r.find_children("*", "Button", true, false):
		if (b as Button).tooltip_text.begins_with("Customize"):
			gear += 1
	check(gear == 0, "no customize gear")
	r.open_customize()
	check(r.customize_dialog == null, "customize code path is off")

	# Compact size
	check(r.size.y <= 70.0, "ribbon height %d <= 70 at 1440x900" % int(r.size.y))
	var labelled := 0
	for id in ["select", "line", "arc", "circle", "box", "trim", "array", "fillet", "erase", "grid"]:
		var b := r.item_buttons[id] as Button
		if b.icon != null and b.text != "":
			labelled += 1
		if b.size.x > 40 or b.size.y > 40:
			labelled += 1
	check(labelled == 0, "tool buttons are small icons without labels")
	check((r.item_buttons["array"] as Button).tooltip_text.contains("(R)"), "tooltip shows the hotkey")
	check((r.item_buttons["erase"] as Button).icon == Ribbon.icon("trash"), "erase uses the trash icon")

	# Tools
	check(r.tool_buttons.has("line") and r.tool_buttons.has("trim") and m.tool_buttons.has("line"), "tool buttons shared with main")
	(r.tool_buttons["line"] as Button).pressed.emit()
	check(c.tool == "line", "clicking Line sets the line tool")
	check((r.tool_buttons["line"] as Button).button_pressed, "Line button shows as active")
	c.set_tool("select")
	await process_frame
	check((r.tool_buttons["select"] as Button).button_pressed and not (r.tool_buttons["line"] as Button).button_pressed, "tool_changed syncs buttons")

	# Split button: Array -> polar
	var arr := r.item_buttons["array"] as Button
	check(arr.get_node_or_null("Badge") != null, "Array has a + badge")
	check(r.item_buttons["mirror"].get_node_or_null("Badge") == null, "Mirror has no badge")
	c.project.shapes.append({"type": "box", "a": Vector2(1, 1), "b": Vector2(2, 2)})
	c.selection.append(c.project.shapes.size() - 1)
	var pm := r.open_variants("array")
	check(pm.visible and pm.item_count == 3, "Array variants menu opens with 3 options")
	check(pm.get_item_text(1).begins_with("Array: polar"), "menu lists polar array")
	pm.id_pressed.emit(1)
	check(c.tool == "polar", "picking polar sets the polar tool (%s)" % c.tool)
	check(r.face_of("array") == "polar" and arr.icon == Ribbon.icon("polar"), "Array button now shows polar")
	check(arr.button_pressed, "group button is active")
	check(m._load_setting("ribbon_variants", "").contains("\"array\":\"polar\""), "variant persisted")
	check(Ribbon.parse_variants(m._load_setting("ribbon_variants", ""))["array"] == "polar", "variant roundtrip")
	c.set_tool("select")
	c.selection.append(c.project.shapes.size() - 1)
	arr.pressed.emit()
	check(c.tool == "polar", "clicking the Array button reuses polar")
	c.set_tool("select")
	c.project.shapes.pop_back()
	c.selection.clear()
	# Right-click opens the menu too
	pm.hide()
	var rc := InputEventMouseButton.new()
	rc.button_index = MOUSE_BUTTON_RIGHT
	rc.pressed = true
	(r.item_buttons["fillet"] as Button).gui_input.emit(rc)
	check(pm.visible and r.variant_menu_group == "fillet", "right-click opens the Fillet menu")
	pm.id_pressed.emit(1)
	check(c.tool == "chamfer" and r.face_of("fillet") == "chamfer", "Chamfer picked from Fillet menu")
	check(m.opt_rows["chamfer"].visible, "chamfer shows its distance row")
	# Hotkeys update the face
	c.set_tool("fillet")
	check(r.face_of("fillet") == "fillet", "F (fillet) puts the fillet face back")
	r.choose_variant("circle", "circle_3p")
	check(c.tool == "circle_3p" and r.face_of("circle") == "circle_3p", "circle 3-point variant")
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
	check(not r.top_holder.visible and m.ribbon_restore.is_visible_in_tree(), "minimized ribbon hides its row; header shows a restore arrow")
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
	check(r.face_of("array") == "array" and r.dock == "top" and not r.minimized, "defaults restored")
