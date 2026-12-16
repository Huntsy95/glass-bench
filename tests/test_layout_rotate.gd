extends SceneTree
## Layout step: Q / E (5 degrees, Shift 1) and the mouse wheel turn a held piece about the
## cursor, through real events (Viewport.push_input). Run with:
##   godot --headless --path . --script res://tests/test_layout_rotate.gd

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
	m.set_mode("designer")
	m.show_step(0)
	root.remove_child(m)
	m.free()
	await process_frame
	await _run_artisan_tray()
	print("FAILED: %d" % failures if failures else "All tests passed.")
	quit(1 if failures else 0)


func check(cond: bool, label: String) -> void:
	if cond:
		print("  ok  ", label)
	else:
		failures += 1
		printerr("  FAIL ", label)


func _move(at: Vector2, held: bool) -> void:
	var e := InputEventMouseMotion.new()
	e.position = at
	e.global_position = at
	e.button_mask = MOUSE_BUTTON_MASK_LEFT if held else 0
	root.push_input(e)


func _button(at: Vector2, idx: MouseButton, pressed: bool, held: bool, shift := false) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = idx
	e.pressed = pressed
	e.position = at
	e.global_position = at
	e.shift_pressed = shift
	e.button_mask = MOUSE_BUTTON_MASK_LEFT if held else 0
	root.push_input(e)


func _wheel(at: Vector2, up: bool, held: bool, shift := false) -> void:
	var b := MOUSE_BUTTON_WHEEL_UP if up else MOUSE_BUTTON_WHEEL_DOWN
	_button(at, b, true, held, shift)
	_button(at, b, false, held, shift)


func _key(code: Key, shift := false) -> void:
	var e := InputEventKey.new()
	e.keycode = code
	e.physical_keycode = code
	e.pressed = true
	e.shift_pressed = shift
	root.push_input(e)
	var u: InputEventKey = e.duplicate()
	u.pressed = false
	root.push_input(u)


func _placement(b, idx: int) -> Variant:
	for pl in b.sheet().placements:
		if pl.index == idx:
			return pl
	return null


## Signed turn in degrees (-180, 180].
func _sdeg(d: float) -> float:
	return d - 360.0 if d > 180.0 else d


func _run(m: Node) -> void:
	var c: DesignCanvas = m.canvas
	m.set_mode("artisan")
	m.show_step(0)
	c.project.shapes.append({"type": "line", "a": Vector2(4, 0), "b": Vector2(4, 8), "layer": 0})
	c.project.shapes.append({"type": "line", "a": Vector2(0, 4), "b": Vector2(8, 4), "layer": 0})
	c.shapes_changed.emit()
	c.refresh_pieces()
	for p in [Vector2(2, 2), Vector2(6, 2), Vector2(2, 6), Vector2(6, 6)]:
		c.assign_glass(p, m.library[0].id)
	m.show_step(3)
	for i in 4:
		await process_frame
	var lv: LayoutView = m.layout_view
	var b = lv._board
	var saved_step: float = lv.rotate_step
	lv.set_rotate_step(LayoutView.ROTATE_STEP_DEG, false)
	check(lv.rotate_step == 5.0 and LayoutView.ROTATE_FINE_DEG == 1.0, "default step 5, fine 1")
	var hint: Label = lv.find_child("Hint", true, false)
	check(hint != null and "Q/E or wheel rotate (Shift = 1°)" in hint.text, "hint mentions Q/E and wheel")
	check(lv.is_visible_in_tree() and b.sheet() != null, "layout view up with a sheet")
	var xf: Transform2D = b.get_global_transform_with_canvas()
	var pl: Dictionary = b.sheet().placements[0]
	var idx: int = pl.index
	var start_rot := SheetLayout.rot_deg(pl.xform)
	# grab a point well inside the piece
	var grab_in: Vector2 = GlassAssign.interior_point(pl.poly_world)
	var at: Vector2 = xf * b.to_px(grab_in)
	_move(at, false)
	await process_frame
	_button(at, MOUSE_BUTTON_LEFT, true, true)
	await process_frame
	at += Vector2(20, 10)
	_move(at, true)
	await process_frame
	check(not b.drag.is_empty() and b.drag.index == idx, "piece lifted (hovered %s, board %s)" % [root.gui_get_hovered_control(), b])
	var tool_before: String = c.tool
	var expect := start_rot
	var steps := [[KEY_E, false, 5.0], [KEY_E, true, 1.0], [KEY_Q, false, -5.0], [KEY_Q, true, -1.0], [KEY_Q, false, -5.0],
		["wheel_down", false, 5.0], ["wheel_up", false, -5.0], ["wheel_down", true, 1.0], ["wheel_down", true, 1.0], [KEY_E, false, 5.0]]
	for s in steps:
		var dp: Dictionary = b.drag_placement()
		var local: Vector2 = dp.xform.affine_inverse() * b.to_in(b.get_global_transform_with_canvas().affine_inverse() * at)
		if s[0] is String:
			_wheel(at, s[0] == "wheel_up", true, s[1])
		else:
			_key(s[0], s[1])
		await process_frame
		expect = SheetLayout.rot_of(expect + s[2])
		var now: Dictionary = b.drag_placement()
		var name := "%s%s" % ["Shift+" if s[1] else "", s[0] if s[0] is String else OS.get_keycode_string(s[0])]
		check(not b.drag.is_empty(), "%s: still dragging" % name)
		check(is_equal_approx(lv.rot_of(idx), expect) and is_equal_approx(SheetLayout.rot_deg(now.xform), expect),
			"%s: turned to %.0f (got %.3f)" % [name, expect, SheetLayout.rot_deg(now.xform)])
		var cur_in: Vector2 = b.to_in(b.get_global_transform_with_canvas().affine_inverse() * at)
		check((now.xform * local).distance_to(cur_in) < 0.01, "%s: the held spot stays under the cursor (%.4f in)" % [name, (now.xform * local).distance_to(cur_in)])
		check(Geometry2D.is_point_in_polygon(cur_in, now.poly_world), "%s: cursor still over the piece" % name)
	check(c.tool == tool_before, "Q in Layout does not pick the design Rotate tool (%s)" % c.tool)
	check(is_equal_approx(expect, SheetLayout.rot_of(start_rot + 2.0)), "net turn +2 degrees")
	# move on and release: the piece keeps the turn and sits under the release point
	at += Vector2(15, 5)
	_move(at, true)
	await process_frame
	_button(at, MOUSE_BUTTON_LEFT, false, false)
	await process_frame
	check(b.drag.is_empty(), "drag ended on release")
	var placed: Variant = _placement(b, idx)
	check(placed != null, "piece placed on the sheet")
	if placed == null:
		return
	var cur: Vector2 = b.to_in(xf.affine_inverse() * at)
	check(is_equal_approx(SheetLayout.rot_deg(placed.xform), expect), "placed with the 2-degree turn")
	check(Geometry2D.is_point_in_polygon(cur, placed.poly_world), "dropped piece is under the cursor")
	check(not JobSummary.grain_ok(placed), "grain scoring sees the off-grain turn")
	# grain alignment in the summary drops below 100
	var js := JobSummary.build(lv.layout(), lv.stats(), {})
	check(float(js.get("grain_alignment_pct", 100.0)) < 100.0, "job summary grain alignment %.0f%% < 100" % float(js.get("grain_alignment_pct", 0.0)))
	# not dragging: hover + wheel does not turn; hover + Shift+Q x2 turns back, about the cursor
	_move(at, false)
	await process_frame
	_wheel(at, false, false)
	await process_frame
	check(is_equal_approx(SheetLayout.rot_deg(_placement(b, idx).xform), expect), "wheel without a held piece does not turn it")
	check(b.hover == idx, "piece hovered")
	var local2: Vector2 = _placement(b, idx).xform.affine_inverse() * cur
	for k in 2:
		_key(KEY_Q, true)
		await process_frame
	var back: Dictionary = _placement(b, idx)
	check(is_equal_approx(SheetLayout.rot_deg(back.xform), start_rot), "Shift+Q x2 on the hovered piece turns it back to %.0f" % start_rot)
	check((back.xform * local2).distance_to(cur) < 0.01, "hover turn pivots on the cursor")
	check(JobSummary.grain_ok(back), "grain aligned again")
	check(c.tool == tool_before, "Q (not dragging) does not leak to the design tools")
	# R still turns 180
	_key(KEY_R)
	await process_frame
	check(is_equal_approx(SheetLayout.rot_deg(_placement(b, idx).xform), SheetLayout.rot_of(start_rot + 180.0)), "R still turns 180")
	check(JobSummary.grain_ok(_placement(b, idx)), "180 keeps the grain")
	# step setting: 15 degrees per E
	lv._step_spin.value = 15.0
	check(lv.rotate_step == 15.0, "Rotate step box sets the step")
	_key(KEY_E)
	await process_frame
	check(is_equal_approx(SheetLayout.rot_deg(_placement(b, idx).xform), SheetLayout.rot_of(start_rot + 195.0)), "E uses the 15-degree step")
	lv.set_rotate_step(saved_step)
	# SheetLayout: bool turns stay compatible, free turns keep the bbox min at pos
	var sq := PackedVector2Array([Vector2(0, 0), Vector2(2, 0), Vector2(2, 1), Vector2(0, 1)])
	var p180 := SheetLayout.make_placement(0, sq, Vector2(3, 3), true)
	check(SheetLayout.is_rot180(p180.xform) and SheetLayout.bounds_of(p180.poly_world).position.is_equal_approx(Vector2(3, 3)), "rot180 bool placement unchanged")
	var p30 := SheetLayout.make_placement(0, sq, Vector2(3, 3), 30.0)
	check(SheetLayout.bounds_of(p30.poly_world).position.is_equal_approx(Vector2(3, 3)) and is_equal_approx(SheetLayout.rot_deg(p30.xform), 30.0), "30-degree placement: bbox at pos, angle read back")
	check(is_equal_approx(SheetLayout.rot_of(-5.0), 355.0) and SheetLayout.rot_of(360.0) == 0.0, "angles normalize to [0, 360)")
	m.show_step(0)
	await process_frame


## Artisan with the Layout step opened before glass was assigned: pieces start in the tray of a
## manual layout. Q / E / wheel on a piece lifted from the tray must turn it (and show it).
func _run_artisan_tray() -> void:
	root.size = Vector2i(1440, 900)
	var m: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(m)
	for i in 10:
		await process_frame
	root.size = Vector2i(1440, 900)
	for i in 4:
		await process_frame
	var c: DesignCanvas = m.canvas
	m.set_mode("artisan")
	m.show_step(3)
	for i in 3:
		await process_frame
	m.show_step(0)
	c.project.shapes.append({"type": "line", "a": Vector2(4, 0), "b": Vector2(4, 8), "layer": 0})
	c.project.shapes.append({"type": "line", "a": Vector2(0, 4), "b": Vector2(8, 4), "layer": 0})
	c.shapes_changed.emit()
	c.refresh_pieces()
	for p in [Vector2(2, 2), Vector2(6, 2), Vector2(2, 6), Vector2(6, 6)]:
		c.assign_glass(p, m.library[0].id)
	m.show_step(3)
	for i in 4:
		await process_frame
	var lv: LayoutView = m.layout_view
	var b = lv._board
	var saved_step: float = lv.rotate_step
	lv.set_rotate_step(LayoutView.ROTATE_STEP_DEG, false)
	check(lv.tray_all().size() == 4 and b.sheet() != null, "artisan tray: pieces in the tray, a sheet to drop on")
	var xf: Transform2D = b.get_global_transform_with_canvas()
	var t0: Dictionary = b.tray_layout()[0]
	var idx: int = t0.index
	var at: Vector2 = xf * (t0.rect as Rect2).get_center()
	_move(at, false)
	await process_frame
	_button(at, MOUSE_BUTTON_LEFT, true, true)
	await process_frame
	at = xf * b.to_px(Vector2(6, 6))
	_move(at, true)
	await process_frame
	check(not b.drag.is_empty() and b.drag.index == idx, "artisan tray: piece lifted from the tray")
	var draws := [0]
	b.draw.connect(func() -> void: draws[0] += 1)
	var expect := 0.0
	for s in [[KEY_E, false, 5.0], [KEY_E, false, 5.0], [KEY_Q, true, -1.0], ["wheel_down", false, 5.0], ["wheel_up", true, -1.0]]:
		var d0: int = draws[0]
		if s[0] is String:
			_wheel(at, s[0] == "wheel_up", true, s[1])
		else:
			_key(s[0], s[1])
		await process_frame
		await process_frame
		expect = SheetLayout.rot_of(expect + s[2])
		var name := "%s%s" % ["Shift+" if s[1] else "", s[0] if s[0] is String else OS.get_keycode_string(s[0])]
		check(is_equal_approx(SheetLayout.rot_deg(b.drag_placement().xform), expect), "artisan tray %s: lifted piece turned to %.0f (got %.2f)" % [name, expect, SheetLayout.rot_deg(b.drag_placement().xform)])
		check(draws[0] > d0, "artisan tray %s: the turn is drawn" % name)
	check(c.tool == "select", "artisan tray: Q did not pick the design Rotate tool (%s)" % c.tool)
	_button(at, MOUSE_BUTTON_LEFT, false, false)
	await process_frame
	var placed: Variant = _placement(b, idx)
	check(placed != null and is_equal_approx(SheetLayout.rot_deg(placed.xform), expect), "artisan tray: dropped on the sheet with the %.0f degree turn" % expect)
	# hover + E (not dragging) turns the placed piece
	_move(at, false)
	await process_frame
	_key(KEY_E)
	await process_frame
	placed = _placement(b, idx)
	check(placed != null and is_equal_approx(SheetLayout.rot_deg(placed.xform), SheetLayout.rot_of(expect + 5.0)), "artisan tray: E on the hovered placed piece turns it")
	lv.set_rotate_step(saved_step)
	m.set_mode("designer")
	m.show_step(0)
	root.remove_child(m)
	m.free()
	await process_frame
