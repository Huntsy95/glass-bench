extends SceneTree
## Layer manager flyout, layer reset, left Properties dock and the F4 stats overlay. Run with:
##   godot --headless --path . --script res://tests/test_layer_manager.gd

var failures := 0


func _init() -> void:
	root.size = Vector2i(1440, 900)
	var m: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(m)
	for i in 10:
		await process_frame
	root.size = Vector2i(1440, 900)
	for i in 4:
		await process_frame
	await _run(m)
	m.set_stats_overlay(false)
	m._save_setting("props_dock", "")
	print("FAILED: %d" % failures if failures else "All tests passed.")
	quit(1 if failures else 0)


func check(cond: bool, label: String) -> void:
	if cond:
		print("  ok  ", label)
	else:
		failures += 1
		printerr("  FAIL ", label)


func _key(code: Key) -> InputEventKey:
	var e := InputEventKey.new()
	e.keycode = code
	e.pressed = true
	return e


func _run(m: Node) -> void:
	var c: DesignCanvas = m.canvas
	var defaults := ProjectData.default_layers()
	check(m.get("ribbon") != null and m.layer_manager == null, "main built (layer manager is lazy)")
	if m.get("ribbon") == null:
		return

	# Layers are gone from the right panel; the ribbon has the wrench button.
	check(m.get("layers_box") == null, "no layer list in the side panel")
	var cfg: Button = m.ribbon.item_buttons.get("layer_panel")
	check(cfg != null and cfg.tooltip_text.begins_with("Configure layers") and not m.ribbon.item_buttons.has("layer_manager"), "ribbon has one Configure layers button (no wrench)")
	check(not cfg.button_pressed, "it is unlit while the layer menu is closed")
	m.open_layer_manager()
	await process_frame
	check(cfg.button_pressed, "lit while the layer menu is open")
	m.layer_manager.hide()
	await process_frame
	check(not cfg.button_pressed, "unlit again once it closes")
	check(m.has_method("open_layer_manager"), "main.open_layer_manager exists")

	# LAYER with no name opens the manager; one row per layer.
	m.run_command("LAYER")
	await process_frame
	var lm: LayerManager = m.layer_manager
	check(lm != null and lm.visible, "LAYER opens the layer manager")
	check(lm.row_count() == c.project.layers.size(), "one row per layer (%d)" % lm.row_count())
	m.run_command("LA")
	check(lm.visible, "LA alias keeps it open")

	# Add layer button
	var n0 := c.project.layers.size()
	(lm.find_child("AddLayer", true, false) as Button).pressed.emit()
	await process_frame
	await process_frame
	check(c.project.layers.size() == n0 + 1 and c.project.current_layer == n0, "Add layer adds a current layer")
	check(lm.row_count() == n0 + 1, "rows rebuild after add")

	# Row controls: visible, locked, cut, weight, line type, color, rename, current.
	var row: Control = lm.rows[0]
	(row.find_child("Visible", true, false) as Button).button_pressed = false
	check(not bool(c.project.layers[0].visible), "eye hides the layer")
	(row.find_child("Visible", true, false) as Button).button_pressed = true
	(row.find_child("Locked", true, false) as Button).button_pressed = true
	check(bool(c.project.layers[0].locked), "lock locks the layer")
	(row.find_child("Locked", true, false) as Button).button_pressed = false
	var cut := row.find_child("Cuts", true, false) as Button
	cut.button_pressed = not cut.button_pressed
	check(bool(c.project.layers[0].cuts) == cut.button_pressed, "Cut toggles the cut flag")
	var wo := row.find_child("Weight", true, false) as OptionButton
	wo.select(4)
	wo.item_selected.emit(4)
	check(is_equal_approx(float(c.project.layers[0].weight), ProjectData.WEIGHTS[4]), "weight option sets the line weight")
	var lo := row.find_child("Linetype", true, false) as OptionButton
	lo.select(1)
	lo.item_selected.emit(1)
	check(c.project.layers[0].linetype == ProjectData.LINETYPES[1], "line type option sets the line type")
	(row.find_child("Color", true, false) as ColorPickerButton).color_changed.emit(Color.MAGENTA)
	check(c.project.layers[0].color == Color.MAGENTA, "color picker sets the layer color")
	var ed := row.find_child("Name", true, false) as LineEdit
	ed.text = "Lead came"
	ed.text_submitted.emit("Lead came")
	check(c.project.layers[0].name == "Lead came", "Enter renames the layer")
	(row.find_child("Current", true, false) as Button).pressed.emit()
	check(c.project.current_layer == 0, "dot makes a layer current")

	# Reorder (drag drops call move_layer); shapes follow their layer.
	c.project.shapes.append({"type": "line", "a": Vector2(0, 0), "b": Vector2(1, 1), "layer": 1})
	var moved_name: String = c.project.layers[1].name
	check(lm.move_layer(1, 0), "move_layer reorders")
	check(c.project.layers[0].name == moved_name and int(c.project.shapes[-1].layer) == 0, "shape keeps its layer after reorder")
	await process_frame
	await process_frame
	var y0: float = lm.rows[0].get_global_rect().position.y + 1.0
	check(lm.slot_at(y0) == 0 and lm.slot_at(1.0e6) == lm.row_count() - 1, "slot_at maps pointer Y to a row")
	c.undo()
	check(c.project.layers[1].name == moved_name, "undo puts the order back")

	# Delete
	var n1 := c.project.layers.size()
	(lm.rows[n1 - 1].find_child("Delete", true, false) as Button).pressed.emit()
	check(c.project.layers.size() == n1 - 1, "trash deletes a layer")

	# Display tweaks, then Reset to defaults (asks first).
	c.line_width = 3.0
	c.snaps["intersection"] = false
	c.show_pieces = false
	(lm.find_child("ResetLayers", true, false) as Button).pressed.emit()
	check(lm.confirm.visible, "Reset asks first")
	lm.confirm.confirmed.emit()
	lm.confirm.hide()
	check(c.project.layers.size() >= defaults.size(), "reset keeps or restores every default layer")
	var match_all := true
	for k in defaults.size():
		var a: Dictionary = c.project.layers[k]
		var d: Dictionary = defaults[k]
		if a.name != d.name or a.color != d.color or not is_equal_approx(float(a.weight), float(d.weight)) or a.linetype != d.linetype or bool(a.cuts) != bool(d.cuts) or not a.visible or a.locked:
			match_all = false
	check(match_all, "default layers back to stock color, weight, type, cut, shown, unlocked")
	check(is_equal_approx(c.line_width, float(m._theme_dict(m.theme_id).get("line_width", 1.0))), "line width back to the theme's")
	check(c.snaps["intersection"] and c.show_pieces, "intersection snap and piece fill back on")
	c.undo()
	check(c.project.layers[0].name == "Lead came" or c.project.layers.any(func(l: Dictionary) -> bool: return l.name == "Lead came"), "Ctrl+Z undoes the layer reset")
	m.run_command("RESETLAYERS")
	check(c.project.layers[0].name == defaults[0].name and c.project.find_layer("Lead came") >= 0, "RESETLAYERS resets; custom layers stay after the defaults")
	lm.hide()

	# Left Properties dock: left of the canvas, collapses to a thin strip.
	var dock: Control = m.props_dock
	var frame := m.find_child("CanvasFrame", true, false) as Control
	check(dock.visible and dock.get_global_rect().position.x < frame.get_global_rect().position.x, "Properties dock sits left of the canvas")
	check(not m.side_scroll.visible, "right side panel hidden on Design")
	m.set_props_dock_collapsed(true)
	await process_frame
	await process_frame
	check(m.props_dock_collapsed() and dock.size.x < 60.0, "collapsed dock is a thin strip (%.0f px)" % dock.size.x)
	check(m._load_setting("props_dock", "") == "collapsed", "collapse is saved")
	m.set_props_dock_collapsed(false)
	m._save_setting("props_dock", "")
	m._props_dock_auto()
	check(not m.props_dock_collapsed(), "auto: open at 1440 px wide")
	root.size = Vector2i(1280, 720)
	await process_frame
	await process_frame
	check(m.props_dock_collapsed(), "auto: collapses on a small window")
	root.size = Vector2i(1440, 900)
	await process_frame
	await process_frame
	check(not m.props_dock_collapsed(), "auto: opens again when the window grows")

	# F4 stats overlay over the canvas's top-left, button in the status cluster, saved.
	m._unhandled_key_input(_key(KEY_F4))
	await process_frame
	var ov: StatsOverlay = m.stats_overlay
	check(ov.visible and m._load_setting("stats_overlay", "") == "true", "F4 shows the stats overlay and saves it")
	check(ov.mouse_filter == Control.MOUSE_FILTER_IGNORE, "overlay lets clicks through")
	check(ov.get_parent() == m.hud_layer and ov.position.x < 40.0 and ov.position.y < 40.0, "overlay sits top left of the canvas")
	var labels := ""
	for l in ov.find_children("*", "Label", true, false):
		labels += (l as Label).text + "|"
	check(labels.contains("Pieces:") and labels.contains("Foil"), "overlay lists panel stats")
	check((m.sb_buttons["stats"] as Button).button_pressed, "status button follows")
	(m.sb_buttons["stats"] as Button).button_pressed = false
	check(not ov.visible and m._load_setting("stats_overlay", "") == "false", "status button hides it")
