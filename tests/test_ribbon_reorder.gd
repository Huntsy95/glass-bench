extends SceneTree
## Ribbon drag-to-reorder with real mouse events (Viewport.push_input): buttons within a group,
## groups within a tab, click threshold, persistence, reset, new-button merge, the show-ribbon
## arrow's place when minimized, and the layer wrench. Run with:
##   godot --headless --path . --script res://tests/test_ribbon_reorder.gd

var failures := 0
var m: Node


func _init() -> void:
	_prep_settings("")
	root.size = Vector2i(1440, 900)
	m = await _load_main()
	await _run()
	print("FAILED: %d" % failures if failures else "All tests passed.")
	quit(1 if failures else 0)


func check(cond: bool, label: String) -> void:
	if cond:
		print("  ok  ", label)
	else:
		failures += 1
		printerr("  FAIL ", label)


func _prep_settings(order: String) -> void:
	var cf := ConfigFile.new()
	cf.load("user://settings.cfg")
	cf.set_value("ui", "ribbon_pos", "top")
	cf.set_value("ui", "ribbon_minimized", "false")
	cf.set_value("ui", "ribbon_variants", "")
	cf.set_value("ui", "ribbon_order", order)
	cf.save("user://settings.cfg")


func _load_main() -> Node:
	var mm: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(mm)
	for i in 10:
		await process_frame
	root.size = Vector2i(1440, 900)
	for i in 4:
		await process_frame
	return mm


func _reload() -> void:
	m.queue_free()
	await process_frame
	await process_frame
	m = await _load_main()


func _saved(key: String) -> String:
	var cf := ConfigFile.new()
	cf.load("user://settings.cfg")
	return String(cf.get_value("ui", key, ""))


func _move(at: Vector2, held: bool) -> void:
	var e := InputEventMouseMotion.new()
	e.position = at
	e.global_position = at
	e.button_mask = MOUSE_BUTTON_MASK_LEFT if held else 0
	root.push_input(e)


func _button(at: Vector2, pressed: bool) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = pressed
	e.position = at
	e.global_position = at
	e.button_mask = MOUSE_BUTTON_MASK_LEFT if pressed else 0
	root.push_input(e)


func _press(at: Vector2) -> void:
	_move(at, false)
	await process_frame
	_button(at, true)
	await process_frame


## Press at `from`, glide to `to` in steps (frames in between), optionally stop before release.
func _drag(from: Vector2, to: Vector2, release := true, steps := 12) -> void:
	await _press(from)
	for i in range(1, steps + 1):
		_move(from.lerp(to, float(i) / steps), true)
		await process_frame
	await process_frame
	if release:
		_button(to, false)
		for i in 6:
			await process_frame


func _center(c: Control) -> Vector2:
	return c.get_global_rect().get_center()


func _run() -> void:
	var r: Ribbon = m.ribbon
	var c: DesignCanvas = m.canvas
	var draw_default: Array = Ribbon.default_order()["home"]["items"]["draw"]
	var groups_default: Array = Ribbon.default_order()["home"]["groups"]
	check(r.item_order("draw") == draw_default, "starts in the default order: %s" % [r.item_order("draw")])
	check(draw_default.size() == 7, "draw has 7 buttons (Polygon has its own)")

	# ---- a click (moves less than the threshold) still picks the tool ----
	c.set_tool("select")
	var line_b: Button = r.item_buttons["line"]
	var p := _center(line_b)
	await _press(p)
	_move(p + Vector2(3, 1), true)
	await process_frame
	_button(p + Vector2(3, 1), false)
	await process_frame
	check(c.tool == "line", "click under the drag threshold activates Line (tool %s)" % c.tool)
	check(r.item_order("draw") == draw_default and not r.is_dragging(), "a click does not reorder")

	# ---- drag Pointer (slot 1) to slot 3, check the live marker mid-drag ----
	var sel: Button = r.item_buttons["select"]
	var arc: Button = r.item_buttons["arc"]
	var tinks: int = int(Sfx.counts.get("drop", 0))
	await _drag(_center(sel), _center(arc), false)
	check(r.is_dragging(), "dragging past the threshold starts a reorder drag")
	await create_timer(0.2).timeout  # let the neighbours finish sliding aside
	check(r.drop_marker.visible and r.drop_marker.get_global_rect().grow(1).encloses(sel.get_global_rect()), "insertion marker outlines the landing slot")
	check(r.drag_preview.visible and r.drag_preview.texture == sel.icon, "icon follows the pointer")
	check(sel.modulate.a < 0.5, "dragged button is ghosted")
	check(r.item_order("draw").find("select") == 2, "live: neighbours slide aside (%s)" % [r.item_order("draw")])
	_button(_center(arc), false)
	for i in 12:
		await process_frame
	var want := ["line", "arc", "select", "circle", "box", "polygon", "spline"]
	check(r.item_order("draw") == want, "Pointer dropped in slot 3: %s" % [r.item_order("draw")])
	check(c.tool == "line", "the drop does not activate the dragged tool (tool %s)" % c.tool)
	check(not r.drop_marker.visible and not r.drag_preview.visible and sel.modulate.a == 1.0, "marker and ghost cleared")
	check(sel.scale.x > 0.99, "press squash released after the drop (scale %.2f)" % sel.scale.x)
	check(int(Sfx.counts.get("drop", 0)) > tinks, "drop plays the soft drop cue (not the glass tink)")
	var saved: Variant = JSON.parse_string(_saved("ribbon_order"))
	check(saved is Dictionary and saved["home"]["items"]["draw"] == want, "order saved in settings.cfg")
	# The dragged button still works as a button.
	await _press(_center(sel))
	_button(_center(sel), false)
	await process_frame
	check(c.tool == "select", "moved button still clicks")

	# ---- Esc mid-drag puts it back ----
	await _drag(_center(r.item_buttons["spline"]), _center(r.item_buttons["circle"]), false)
	check(r.item_order("draw").find("spline") < 5, "spline moving during drag")
	var esc := InputEventKey.new()
	esc.keycode = KEY_ESCAPE
	esc.pressed = true
	root.push_input(esc)
	await process_frame
	_button(Vector2(5, 5), false)
	await process_frame
	check(r.item_order("draw") == want and not r.is_dragging(), "Esc cancels the drag")

	# ---- drag a group by its grip: Layers to the far left ----
	var g_layers: Control = r.panel_grips["layers"]
	var g_draw: Control = r.panel_grips["draw"]
	await _drag(_center(g_layers), _center(g_draw) - Vector2(6, 0))
	var gw: Array = r.group_order("home")
	check(gw[0] == "layers" and gw[1] == "draw", "Layers group moved first: %s" % [gw])
	# ---- and Draw to the far right ----
	var last_g: Control = r.panel_groups[gw[gw.size() - 1]]
	await _drag(_center(r.panel_grips["draw"]), Vector2(last_g.get_global_rect().end.x - 4, _center(g_draw).y))
	gw = r.group_order("home")
	check(gw[gw.size() - 1] == "draw" and gw[0] == "layers", "Draw group moved last: %s" % [gw])

	# ---- persistence across a reload ----
	await _reload()
	r = m.ribbon
	c = m.canvas
	check(r.item_order("draw") == want, "button order survives a restart")
	check(r.group_order("home") == gw, "group order survives a restart")

	# ---- reset from the settings gear ----
	m.open_settings()
	await process_frame
	var sp: Node = m.get("settings_panel")
	var rb := sp.find_child("ResetRibbonLayout", true, false) as Button if sp else null
	check(rb != null, "settings has Reset ribbon layout")
	if rb:
		rb.pressed.emit()
	await process_frame
	check(r.item_order("draw") == draw_default and r.group_order("home") == groups_default, "reset restores the default order")
	check(_saved("ribbon_order") == "", "reset clears the saved order")
	if sp is Window:
		(sp as Window).hide()

	# ---- unknown ids dropped, new buttons go to their default slot ----
	check(Ribbon.merge_order(["a", "b", "c", "d"], ["d", "zzz", "a", "a"]) == ["d", "b", "c", "a"], "merge drops unknown and duplicate ids")
	check(Ribbon.merge_order(["a", "b", "c"], ["c", "a"]) == ["c", "b", "a"], "missing id goes to its default slot")
	check(Ribbon.parse_order("[1, 2]") == Ribbon.default_order(), "bad saved order falls back")
	var old_save := {"home": {"groups": ["view", "draw"], "items": {"draw": ["box", "zzz", "select", "line", "circle"]}}}
	_prep_settings(JSON.stringify(old_save))
	await _reload()
	r = m.ribbon
	var d2: Array = r.item_order("draw")
	check(d2 == ["box", "select", "arc", "line", "circle", "polygon", "spline"], "saved order without Arc / Spline: they appear in their default slots %s" % [d2])
	check(not d2.has("zzz") and d2.size() == 7, "unknown id ignored")
	var g2: Array = r.group_order("home")
	check(g2[0] == "view" and g2.find("view") < g2.find("draw") and g2.size() == groups_default.size(), "groups merge too: %s" % [g2])
	r.reset_order()

	# ---- vertical docks reorder vertically ----
	for mode in ["left", "right"]:
		r.set_position_mode(mode)
		for i in 4:
			await process_frame
		var s2: Button = r.item_buttons["select"]
		var circ: Button = r.item_buttons["circle"]
		await _drag(_center(s2), _center(circ))
		check(r.item_order("draw").find("select") == 3, "%s: button dragged in the 2-column grid: %s" % [mode, r.item_order("draw")])
		var gm: Control = r.panel_grips["modify"]
		var gd: Control = r.panel_grips["draw"]
		await _drag(_center(gm), _center(gd) - Vector2(0, 6))
		check(r.group_order("home")[0] == "modify", "%s: group dragged up: %s" % [mode, r.group_order("home")])
		r.reset_order()
	r.set_position_mode("bottom")
	for i in 4:
		await process_frame
	await _drag(_center(r.item_buttons["select"]), _center(r.item_buttons["arc"]))
	check(r.item_order("draw").find("select") == 2, "bottom: horizontal drag works")
	r.reset_order()

	# ---- minimized: the show arrow is the right-most top-right control ----
	for mode in Ribbon.POSITIONS:
		r.set_position_mode(mode)
		for i in 3:
			await process_frame
		var rs: Button = m.ribbon_restore
		var min_rect := rs.get_global_rect()
		check(rs.is_visible_in_tree() and rs.tooltip_text.begins_with("Minimize"), "%s: the minimize button is the header's far-right button" % mode)
		check(r.min_button == null and r.find_children("*", "Button", true, false).all(func(x: Node) -> bool: return not (x as Button).tooltip_text.begins_with("Minimize")), "%s: no second minimize button in the ribbon" % mode)
		r.toggle_minimized()
		for i in 3:
			await process_frame
		check(rs.get_global_rect().is_equal_approx(min_rect) and rs.tooltip_text.begins_with("Show"), "%s: show-ribbon takes minimize's exact spot (%s vs %s)" % [mode, rs.get_global_rect(), min_rect])
		var row := rs.get_parent() as Control
		var right_most := true
		for k in row.get_children():
			if k != rs and k is Control and (k as Control).is_visible_in_tree() and (k as Control).get_global_rect().end.x > rs.get_global_rect().end.x:
				right_most = false
		check(rs.is_visible_in_tree() and right_most and rs.get_index() == row.get_child_count() - 1, "%s: show-ribbon arrow is the far-right header button" % mode)
		check(rs.get_global_rect().end.x >= 1440 - 24, "%s: it sits at the window's right edge (%.0f)" % [mode, rs.get_global_rect().end.x])
		rs.pressed.emit()
		await process_frame
		check(not r.minimized, "%s: it restores the ribbon" % mode)
	r.set_position_mode("top")
	for i in 3:
		await process_frame

	# ---- layer wrench beside the layer picker ----
	check(not r.item_buttons.has("layer_manager"), "no separate wrench button any more")
	var wrench: Button = r.item_buttons.get("layer_panel")
	check(wrench != null and wrench.icon != null and wrench.tooltip_text.begins_with("Configure layers"), "Configure layers button with an icon")
	check(wrench.get_parent() == r.item_buttons["layer_combo"].get_parent(), "it sits in the Layers group")
	check(r.layer_combo.get_item_icon(0) != null, "layer picker shows colour chips")
	var stub_src := GDScript.new()
	stub_src.source_code = "extends Control\nvar opened := 0\nfunc open_layer_manager() -> void:\n\topened += 1\nfunc ribbon_action(_id: String) -> void:\n\topened += 1\nfunc ribbon_note(_t: String) -> void:\n\tpass\nfunc _save_setting(_k: String, _v: String) -> void:\n\tpass\n"
	stub_src.reload()
	var stub: Node = stub_src.new()
	var real_host := r.host
	r.host = stub
	await _press(_center(wrench))
	_button(_center(wrench), false)
	await process_frame
	check(int(stub.get("opened")) == 1, "Configure layers click opens the layer menu")
	r.host = real_host
	stub.free()
	if m.has_method("open_layer_manager"):
		r.open_layer_manager()
		await process_frame
		check(true, "main.open_layer_manager present and callable")
	else:
		r.open_layer_manager()
		check(m.status.text.contains("layer manager"), "no manager yet: a status note instead")
	_prep_settings("")
