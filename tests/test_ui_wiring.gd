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
	check(m.step_buttons.size() == 9 and not m.step_buttons[3].disabled, "9 steps, Layout always enabled")
	check(m.mode != "designer" or m.step_buttons[4].disabled, "Cut disabled in Designer mode")
	m.step_buttons[1].pressed.emit()
	await process_frame
	var gp := _find(m, "GlassPicker") as Control
	check(gp != null and gp.is_visible_in_tree(), "Glass step shows the picker")
	check(not m.opt_box.visible and not m.design_nodes[0].visible, "design panel hidden in Glass step")
	(m.ribbon.tool_buttons["glass"] as Button).pressed.emit()
	check(c.tool == "glass", "ribbon Assign glass sets glass tool")
	m.step_buttons[0].pressed.emit()
	check(not gp.is_visible_in_tree() and c.tool == "select", "Design step returns to the normal panel")
	m.step_buttons[1].pressed.emit()
	check(m.step == 1 and gp.is_visible_in_tree(), "Glass step button shows the picker")
	m.step_buttons[0].pressed.emit()
	check(m.step == 0, "Design step button returns to Design")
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
	check(m.step == 1 and m.pattern_card.is_visible_in_tree(), "PLOT command opens Glass with the Print pattern window")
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
	check(m.step == 1 and m.pattern_card.is_visible_in_tree(), "Ctrl+P opens the Print pattern window")
	m.show_step(0)
	(m.file_buttons["export"] as Button).pressed.emit()
	check(m.step == 1 and m.pattern_card.is_visible_in_tree(), "Export icon opens the Print pattern window")
	m.show_step(0)
	# Shift+F10 no longer cycles fonts; the FONT command just names the font
	var th: String = m.theme_id
	m._unhandled_key_input(_key(KEY_F10, false, true))
	check(m.theme.default_font.resource_path.ends_with("SpaceGrotesk.ttf"), "Shift+F10 keeps Space Grotesk")
	m.apply_theme(th)
	# Layer manager (wrench / LAYER): Add layer carries an icon
	var lm: LayerManager = m.open_layer_manager()
	var add_b := lm.find_child("AddLayer", true, false) as Button
	check(add_b != null and (add_b.icon != null or add_b.text == "+"), "Add layer is an icon button")
	lm.hide()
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
	lm = m.open_layer_manager()
	await process_frame
	for b in lm.rows_box.find_children("*", "BaseButton", true, false):
		if (b as Control).focus_mode != Control.FOCUS_NONE:
			bad += 1
	check(bad == 0, "layer row buttons have no focus")
	lm.hide()
	await _test_overlay_layout(m)
	await _test_controls_overlay(m)
	# Undo of rescale re-syncs the size fields
	m.run_command("RESCALE 2")
	check(is_equal_approx(m.width_spin.value, 16.0), "rescale updates width field")
	m.run_command("UNDO")
	check(is_equal_approx(m.width_spin.value, c.project.width_in), "undo re-syncs width field (%s)" % m.width_spin.value)


## Command row and status cluster float over the canvas; the canvas frame takes the height.
func _test_overlay_layout(m: Node) -> void:
	m.set_cmdline(true)
	m.set_cmd_history(false)
	root.size = Vector2i(1440, 900)
	for i in 4:
		await process_frame
	var frame := m.canvas.get_parent() as Control
	check(frame.name == "CanvasFrame" and m.hud_layer.get_parent() == frame, "overlay layer sits on the canvas frame")
	check(m.hud_layer.mouse_filter == Control.MOUSE_FILTER_IGNORE and m.cmd_box.mouse_filter == Control.MOUSE_FILTER_IGNORE, "overlay passes mouse to the canvas")
	check(m.find_child("StatusPanel", true, false) == null and m.get("cmd_hist_labels") == null, "old status bar and command panel rows are gone")
	var header_h: float = (m.settings_button.get_parent() as Control).size.y
	var rib_h: float = m.ribbon.holder.size.y if m.ribbon.holder.visible else 0.0
	var avail := 900.0 - header_h - rib_h
	check(frame.size.y >= 0.8 * avail, "canvas frame fills the height (%.0f of %.0f)" % [frame.size.y, avail])
	check(m.cmd_panel.size.y < 34.0, "command row is one text row (%.0f px)" % m.cmd_panel.size.y)
	var hr: Rect2 = m.hud_layer.get_global_rect()
	var cr: Rect2 = m.cmd_box.get_global_rect()
	var sr: Rect2 = m.status_cluster.get_global_rect()
	check(hr.encloses(cr) and hr.encloses(sr), "overlays inside the canvas")
	check(not cr.intersects(sr), "command row and cluster do not overlap")
	check(cr.end.y > hr.end.y - 20.0 and sr.end.y > hr.end.y - 20.0, "overlays hug the bottom edge")
	var mid := Rect2(hr.position + hr.size * 0.25, hr.size * 0.5)
	check(not mid.intersects(cr) and not mid.intersects(sr), "overlays keep off the canvas center")
	var bg: Color = (m.cmd_panel.get_theme_stylebox("panel") as StyleBoxFlat).bg_color
	check(bg.a >= 0.5 and bg.a <= 0.75, "command row is translucent (a=%.2f)" % bg.a)
	m._unhandled_key_input(_key(KEY_F2))
	for i in 2:
		await process_frame
	check(m.cmd_hist_panel.visible and m.cmd_box.size.y > 60.0, "F2 expands the history")
	m._unhandled_key_input(_key(KEY_F2))
	await process_frame
	check(not m.cmd_hist_panel.visible, "F2 collapses the history")
	# Status toggles still drive the canvas
	var c: DesignCanvas = m.canvas
	for pair in [["ortho", "ortho"], ["osnap", "snap_enabled"], ["axes", "show_axes"], ["fill", "show_pieces"], ["hud", "show_hud"]]:
		var was: bool = c.get(pair[1])
		(m.sb_buttons[pair[0]] as Button).button_pressed = not was
		check(c.get(pair[1]) == (not was), "%s toggle flips canvas.%s" % [pair[0], pair[1]])
		(m.sb_buttons[pair[0]] as Button).button_pressed = was
	var g: bool = c.snaps["grid"]
	(m.sb_buttons["gsnap"] as Button).button_pressed = not g
	check(c.snaps["grid"] == (not g), "SNAP toggle flips grid snap")
	(m.sb_buttons["gsnap"] as Button).button_pressed = g
	m._unhandled_key_input(_key(KEY_F8))
	check(m.sb_buttons["ortho"].button_pressed == c.ortho, "F8 syncs the ORTHO toggle")
	m._unhandled_key_input(_key(KEY_F8))
	(m.sb_buttons["grid"] as Button).button_pressed = false
	check(c.grid_mode == "off", "GRID toggle hides the grid")
	(m.sb_buttons["grid"] as Button).button_pressed = true
	check(c.grid_mode != "off", "GRID toggle shows the grid")
	check(m.layer_label.text != "" and m.clock_label.get_parent().get_parent() == m.status_cluster, "cluster shows layer and clock")
	m._unhandled_key_input(_key(KEY_9, true))
	check(not m.cmd_box.visible and m.status_cluster.visible, "Ctrl+9 hides only the command row")
	m._unhandled_key_input(_key(KEY_9, true))
	check(m.cmd_box.visible, "Ctrl+9 brings it back")
	root.size = Vector2i(1440, 900)
	for i in 4:
		await process_frame
	# NUMBERS command toggles the piece-number overlay; RIBBON keeps the canvas big
	var nb: bool = c.show_numbers
	m.run_command("NUMBERS")
	check(c.show_numbers == not nb, "NUMBERS command toggles piece numbers")
	m.run_command("num")
	check(c.show_numbers == nb, "NUM toggles it back")
	for mode in ["left", "right", "bottom", "top"]:
		m.run_command("RIBBON " + mode.to_upper())
		for i in 3:
			await process_frame
		var fr := m.find_child("CanvasFrame", true, false) as Control
		check(fr.size.x * fr.size.y >= 0.75 * (1440.0 - 314.0) * 900.0, "ribbon %s: canvas frame keeps 75%% of the area left of the side panel" % mode)
	# Settings gear and public setters
	check(m.settings_button != null and m.settings_button.is_visible_in_tree(), "settings gear in the header")
	check(m.get("theme_option") == null, "theme dropdown left the header")
	m.set_clock(false)
	check(not m.clock_label.visible, "set_clock(false) hides the clock")
	m.set_clock(true)
	m.open_settings()
	await process_frame
	if ResourceLoader.exists("res://scripts/ui/settings_panel.gd"):
		check(m.settings_panel != null and m.settings_panel.visible, "gear opens the settings popover")
		if m.settings_panel:
			m.settings_panel.hide()


func _test_controls_overlay(m: Node) -> void:
	m._unhandled_key_input(_key(KEY_F1))
	check(m.kb_overlay.visible and m.blur_backdrop.visible, "F1 opens the overlay over the backdrop")
	check(m.blur_backdrop.material is ShaderMaterial, "backdrop uses the blur shader")
	check(m.kb_overlay.get_index() > m.blur_backdrop.get_index(), "overlay above the backdrop")
	await create_timer(0.3).timeout
	check(m.backdrop_amount > 0.99 and is_equal_approx(m.kb_overlay.scale.x, 1.0), "blur and pop-in finish")
	var esc := _key(KEY_ESCAPE)
	m.kb_overlay._input(esc)
	check(m.kb_overlay.closing, "Esc starts the close animation")
	await create_timer(0.3).timeout
	check(not m.kb_overlay.visible and not m.blur_backdrop.visible and m.backdrop_amount < 0.01, "Esc closes overlay and backdrop")
	m.run_command("HELP")
	check(m.kb_overlay.visible, "HELP opens the overlay")
	m.kb_overlay.full_list_requested.emit()
	check(m.controls_dialog.visible, "Full list opens the text controls")
	m.controls_dialog.hide()
	await create_timer(0.3).timeout
	check(not m.kb_overlay.visible, "overlay closed after Full list")
