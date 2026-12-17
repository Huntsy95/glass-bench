extends SceneTree
## Side panels (Properties, step panel): drag off to float, drop at an edge to dock, resize,
## hide from the ribbon, per-step state for the step panel.

var failures := 0
var m: Node


func _init() -> void:
	root.size = Vector2i(1440, 900)
	m = load("res://scenes/main.tscn").instantiate()
	root.add_child(m)
	for i in 12:
		await process_frame
	root.size = Vector2i(1440, 900)  # headless resets it while the scene starts
	for i in 4:
		await process_frame
	for k in ["panel_props", "panel_step2", "panel_step3", "panel_step4", "panel_pattern", "panel_guides"]:
		for f in ["side", "w", "rect", "hidden"]:
			m._save_setting("%s_%s" % [k, f], "")
	m.set_bench_preview(false, false)
	m.set_mode("designer")
	m.show_step(0)
	m.set_props_dock_collapsed(false, false)
	await _frames(3)
	var pm: PanelMover = m.props_mover
	var dock: Control = m.props_dock
	var canvas_frame: Control = m.canvas_frame
	check(pm.side == "left" and dock.get_parent() == pm.body and dock.get_index() < canvas_frame.get_index(), "Properties starts docked left of the canvas")
	var rb: Button = m.ribbon.item_buttons.get("panel_toggle")
	check(rb != null and rb.button_pressed, "ribbon Panel button is lit while the panel shows")
	# drag the title to the middle: it floats
	var grip: Control = pm.grip
	await _drag(grip.get_global_rect().get_center(), Vector2(500, 150))
	check(pm.side == "float" and dock.get_parent() == m.float_layer, "dragging the title pulls it off as a floating window")
	check(m._load_setting("panel_props_side", "") == "float", "floating is saved")
	var fr := dock.get_global_rect()
	# resize floating from the bottom-right corner
	await _drag(fr.end - Vector2(2, 2), Vector2(60, 40))
	check(dock.size.x > fr.size.x + 50.0, "floating panel resizes from its corner (%s -> %s)" % [fr.size, dock.size])
	# drop at the right edge: docks right of the canvas
	await _drag(grip.get_global_rect().get_center(), Vector2(1430, 300) - grip.get_global_rect().get_center())
	check(pm.side == "right" and dock.get_parent() == pm.body and dock.get_index() > canvas_frame.get_index(), "dropping at the right edge docks it right")
	await _frames(2)
	# resize docked right from its inner (left) edge
	var r0 := dock.get_global_rect()
	await _drag(Vector2(r0.position.x + 1, r0.get_center().y), Vector2(-80, 0))
	check(dock.size.x > r0.size.x + 70.0, "docked panel widens from its inner edge (%.0f -> %.0f)" % [r0.size.x, dock.size.x])
	# back to the left edge
	await _drag(grip.get_global_rect().get_center(), Vector2(10, 300) - grip.get_global_rect().get_center())
	check(pm.side == "left" and dock.get_index() < canvas_frame.get_index(), "dropping at the left edge docks it left")
	# hide / show from the ribbon
	m.ribbon_action("panel_toggle")
	await _frames(2)
	check(not dock.visible and not rb.button_pressed, "Panel button hides it and goes unlit")
	m.ribbon_action("panel_toggle")
	await _frames(2)
	check(dock.visible and rb.button_pressed, "and shows it again")
	# Trace guides: its own pop-out window, nothing to do with Properties
	m.ribbon_action("panel_toggle")
	await _frames(2)
	m.ribbon_action("trace_guides")
	await _frames(2)
	var tg: Button = m.ribbon.item_buttons.get("trace_guides")
	var gwin: Control = m.guide_card
	check(gwin.visible and gwin.get_parent() == m.float_layer and tg.button_pressed, "Trace guides opens its own floating window and lights its button")
	check(not dock.visible, "Properties stays hidden")
	check(not dock.is_ancestor_of(gwin), "the guide window is not inside Properties")
	var gpos := gwin.position
	await _drag(gwin.find_child("GuideHead", true, false).get_global_rect().get_center() + Vector2(-60, 0), Vector2(120, 60))
	check(gwin.position.distance_to(gpos) > 50.0, "the guide window can be dragged")
	m.ribbon_action("trace_guides")
	await _frames(2)
	check(not gwin.visible and not tg.button_pressed, "the button closes it again")
	m.ribbon_action("panel_toggle")
	await _frames(2)
	# collapsed strip still works
	m.set_props_dock_collapsed(true, false)
	await _frames(2)
	check(dock.size.x < 60.0, "collapse still makes a thin strip (%.0f)" % dock.size.x)
	m.set_props_dock_collapsed(false, false)
	# step panel keeps its own state per step
	m.show_step(1)
	await _frames(3)
	var sm: PanelMover = m.side_mover
	var side: Control = m.side_scroll
	check(side.visible and sm.side == "right" and not dock.visible, "Glass step shows its panel on the right")
	var rg: Button = m.ribbon.item_buttons.get("panel_toggle_g")
	check(rg != null and rg.button_pressed, "the Glass set has a lit Panel button too")
	await _drag(m.side_title.get_global_rect().get_center(), Vector2(10, 300) - m.side_title.get_global_rect().get_center())
	check(sm.side == "left" and side.get_index() < canvas_frame.get_index(), "Glass panel docks left")
	m.show_step(3)
	await _frames(3)
	check(sm.side == "right" and side.get_index() > canvas_frame.get_index(), "Layout panel keeps its own spot (right)")
	m.ribbon_action("panel_toggle_g")
	await _frames(2)
	check(not side.visible, "Layout panel hides from the ribbon")
	m.show_step(1)
	await _frames(2)
	check(side.visible and sm.side == "left", "back on Glass: shown, docked left")
	m.show_step(3)
	await _frames(2)
	check(not side.visible, "Layout remembers it is hidden")
	m.ribbon_action("panel_toggle_g")
	# Print pattern: a pop-out window on Glass, toggled from the ribbon
	m.show_step(1)
	await _frames(2)
	var pw: Control = m.pattern_card
	var pb: Button = m.ribbon.item_buttons.get("print_pattern")
	m.set_pattern_window(true)
	await _frames(2)
	check(pw.is_visible_in_tree() and pw.get_parent() == m.float_layer and pb.button_pressed, "Print pattern is a floating window on Glass, button lit")
	m.ribbon_action("print_pattern")
	await _frames(2)
	check(not pw.visible and not pb.button_pressed, "the ribbon button closes it")
	m.show_step(2)
	await _frames(2)
	check(m.step == 1 and pw.is_visible_in_tree(), "asking for the old Pattern step opens Glass with the window")
	check(not m.step_buttons[2].visible and m.step_buttons[3].text.begins_with("3 "), "no Pattern tab; Layout is now 3")
	m.show_step(3)
	await _frames(2)
	check(not pw.visible, "the window only shows on Glass")
	# floating Properties sticks under the 3D preview
	m.show_step(0)
	var bp: BenchPreview = m.set_bench_preview(true, false)
	await _frames(3)
	var br: Rect2 = bp.get_global_rect()
	var g0 := grip.get_global_rect().get_center()
	await _drag(g0, Vector2(500, 0))  # float it first
	pm.float_rect = Rect2(500, 300, 260, 400)
	pm.apply()
	await _frames(2)
	var dr := dock.get_global_rect()
	var want := Vector2(br.position.x + 5, br.end.y + PanelMover.STICK_GAP + 8)  # a few px off
	var gc := grip.get_global_rect().get_center()
	await _drag(gc, want - dr.position)
	dr = dock.get_global_rect()
	check(absf(dr.position.x - br.position.x) < 1.5 and absf(dr.position.y - (br.end.y + PanelMover.STICK_GAP)) < 1.5, "Properties snaps right under the 3D preview (%s vs %s)" % [dr, br])
	var far := PanelMover.stick_rect(Rect2(0, 0, 100, 100), [Rect2(600, 600, 100, 100)])
	check(far.position == Vector2.ZERO, "far windows do not pull")
	# anchor lock on the 3D preview
	bp.set_locked(true, false)
	var bpos := bp.position
	await _drag(bp.title_label.get_global_rect().get_center(), Vector2(-100, 80))
	check(bp.position == bpos and bp.edge_at(Vector2(1, 1)) == "", "anchored preview does not move or resize")
	bp.set_locked(false, false)
	m.set_bench_preview(false, false)
	# reset
	m.open_settings()
	m.settings_panel.hide()
	m.settings_panel.reset_settings()
	m.show_step(0)
	await _frames(3)
	check(pm.side == "left" and dock.visible, "Reset settings puts Properties back on the left")
	root.remove_child(m)
	m.free()
	print("FAILED: %d" % failures if failures else "All tests passed.")
	quit(1 if failures else 0)


func _frames(n := 2) -> void:
	for i in n:
		await process_frame


func _drag(from: Vector2, d: Vector2) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = true
	e.position = from
	e.global_position = from
	e.button_mask = MOUSE_BUTTON_MASK_LEFT
	root.push_input(e)
	await process_frame
	for i in range(1, 5):
		var mm := InputEventMouseMotion.new()
		mm.position = from + d * (i / 4.0)
		mm.global_position = mm.position
		mm.button_mask = MOUSE_BUTTON_MASK_LEFT
		root.push_input(mm)
		await process_frame
	var u := InputEventMouseButton.new()
	u.button_index = MOUSE_BUTTON_LEFT
	u.pressed = false
	u.position = from + d
	u.global_position = u.position
	root.push_input(u)
	await _frames(2)


func check(cond: bool, label: String) -> void:
	if cond:
		print("  ok  ", label)
	else:
		failures += 1
		print("  FAIL ", label)
