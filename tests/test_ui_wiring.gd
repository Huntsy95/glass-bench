extends SceneTree
## Wiring checks for glass / pattern steps, fillet, hotkeys. Run with:
##   godot --headless --path . --script res://tests/test_ui_wiring.gd

var failures := 0


func _init() -> void:
	var m: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(m)
	for i in 10:
		await process_frame
	await _run(m)
	# Restore settings defaults.
	m.apply_theme("workshop")
	m.ribbon.reset_layout()
	if m.ribbon.minimized:
		m.ribbon.toggle_minimized()
	m._set_cmdline(true)
	print("FAILED: %d" % failures if failures else "All tests passed.")
	quit(1 if failures else 0)


func check(cond: bool, label: String) -> void:
	if cond:
		print("  ok  ", label)
	else:
		failures += 1
		printerr("  FAIL ", label)


func _key(code: Key, ctrl := false, shift := false) -> InputEventKey:
	var e := InputEventKey.new()
	e.keycode = code
	e.pressed = true
	e.ctrl_pressed = ctrl
	e.shift_pressed = shift
	return e


func _find(n: Node, cls: String) -> Node:
	if n.get_class() == cls or (n.get_script() and n.get_script().get_global_name() == cls):
		return n
	for c in n.get_children():
		var r := _find(c, cls)
		if r:
			return r
	return null


func _run(m: Node) -> void:
	var c: DesignCanvas = m.canvas
	m._set_cmdline(true)
	# Glass step
	check(m.step_buttons[1].disabled == false and m.step_buttons[2].disabled == false, "steps 2 and 3 enabled")
	m.step_buttons[1].pressed.emit()
	await process_frame
	var gp := _find(m, "GlassPicker") as Control
	check(gp != null and gp.is_visible_in_tree(), "Glass step shows the picker")
	check(not m.opt_box.visible and not m.design_nodes[0].visible, "design panel hidden in Glass step")
	(m.ribbon.tool_buttons["glass"] as Button).pressed.emit()
	check(c.tool == "glass", "ribbon Assign glass sets glass tool")
	m.step_buttons[0].pressed.emit()
	check(not gp.is_visible_in_tree() and c.tool == "select", "Design step returns to the normal panel")
	m.ribbon._pick_tab("glass")
	check(m.step == 1 and gp.is_visible_in_tree(), "ribbon Glass tab shows the picker")
	m.ribbon._pick_tab("home")
	check(m.step == 0, "ribbon Home tab returns to Design")
	# Pattern step
	m.step_buttons[2].pressed.emit()
	await process_frame
	check((m.pat["pages"] as Label).text == "1 page", "Pattern step: 8x8 Letter is 1 page")
	(m.pat["paper"] as OptionButton).select(0)
	c.project.shapes.append({"type": "box", "a": Vector2(1, 1), "b": Vector2(5, 5)})
	c.refresh_pieces()
	var n: int = m.export_pattern("/tmp/uiwiring_test.pdf", "pdf")
	check(n == 1 and FileAccess.file_exists("/tmp/uiwiring_test.pdf"), "export PDF writes a file")
	n = m.export_pattern("/tmp/uiwiring_test.svg", "svg")
	check(n == 1 and FileAccess.file_exists("/tmp/uiwiring_test.svg") and m.status.text.begins_with("Saved 1 page"), "export SVG writes a file")
	c.project.shapes.clear()
	c.refresh_pieces()
	m.run_command("PLOT")
	check(m.step == 2, "PLOT command opens the pattern step")
	m.step_buttons[0].pressed.emit()
	# Fillet (reset variants so the Fillet button shows fillet)
	m.ribbon.reset_layout()
	(m.ribbon.tool_buttons["fillet"] as Button).pressed.emit()
	check(c.tool == "fillet" and m.opt_rows["fillet"].visible and m.opt_box.visible, "ribbon fillet sets tool and shows radius row")
	((m.opt_rows["fillet"] as Control).get_child(1) as SpinBox).value = 0.5
	check(is_equal_approx(c.fillet_radius, 0.5), "radius spinbox sets fillet_radius")
	check(m.ribbon.tool_buttons.has("spline"), "spline is a tool button")
	c.set_tool("select")
	# Ctrl+0
	var was: bool = m.ribbon.minimized
	m._unhandled_key_input(_key(KEY_0, true))
	check(m.ribbon.minimized != was, "Ctrl+0 toggles minimize")
	m._unhandled_key_input(_key(KEY_0, true))
	check(m.ribbon.minimized == was, "Ctrl+0 toggles back")
	# Ctrl+N asks before starting a new panel; Ctrl+P opens the print step
	m._unhandled_key_input(_key(KEY_N, true))
	check(m.new_dialog != null and m.new_dialog.visible, "Ctrl+N opens the new-panel prompt")
	m.new_dialog.hide()
	m._unhandled_key_input(_key(KEY_P, true))
	check(m.step == 2, "Ctrl+P opens the print pattern step")
	m.show_step(0)
	(m.file_buttons["export"] as Button).pressed.emit()
	check(m.step == 2, "Export icon opens the print pattern step")
	m.show_step(0)
	# Shift+F10 no longer cycles fonts; the FONT command just names the font
	var th: String = m.theme_id
	m._unhandled_key_input(_key(KEY_F10, false, true))
	check(m.theme.default_font.resource_path.ends_with("SpaceGrotesk.ttf"), "Shift+F10 keeps Space Grotesk")
	m.apply_theme(th)
	# Header icons: Add layer is an icon, Move here is short
	var add_b := m.find_child("AddLayer", true, false) as Button
	check(add_b != null and (add_b.icon != null or add_b.text == "+"), "Add layer is an icon button")
	# Area tool Enter with command line on
	c.set_tool("area")
	c.click_at(Vector2(0, 0), false, true)
	c.click_at(Vector2(2, 0), false, true)
	c.click_at(Vector2(2, 3), false, true)
	m._unhandled_key_input(_key(KEY_ENTER))
	check(not c.measure_result().is_empty(), "Enter in Area tool reaches the canvas with cmdline on")
	c.set_tool("select")
	# F10 cycling through custom
	m.apply_theme("workshop")
	var ids: Array = m.Themes.ids()
	for i in ids.size() + 1:
		m._unhandled_key_input(_key(KEY_F10))
	check(m.custom_popup == null or not m.custom_popup.visible, "F10 cycling never opens the custom popup")
	# Layer buttons / info panel never take focus
	await process_frame
	var bad := 0
	for b in m.layers_box.find_children("*", "BaseButton", true, false):
		if (b as Control).focus_mode != Control.FOCUS_NONE:
			bad += 1
	check(bad == 0, "layer row buttons have no focus")
	# Undo of rescale re-syncs the size fields
	m.run_command("RESCALE 2")
	check(is_equal_approx(m.width_spin.value, 16.0), "rescale updates width field")
	m.run_command("UNDO")
	check(is_equal_approx(m.width_spin.value, c.project.width_in), "undo re-syncs width field (%s)" % m.width_spin.value)
