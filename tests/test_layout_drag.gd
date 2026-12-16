extends SceneTree
## Real mouse input in the Layout step (events through Viewport.push_input, not direct method
## calls), and a ribbon that keeps its height and place on every step. Run with:
##   godot --headless --path . --script res://tests/test_layout_drag.gd

var failures := 0


func _init() -> void:
	for sz in [Vector2i(1440, 900), Vector2i(1920, 1080)]:
		root.size = sz
		var m: Node = load("res://scenes/main.tscn").instantiate()
		root.add_child(m)
		for i in 10:
			await process_frame
		root.size = sz
		for i in 4:
			await process_frame
		await _run(m, sz)
		m.set_mode("designer")
		m.show_step(0)
		root.remove_child(m)
		m.free()
		await process_frame
	await _run_artisan_fresh()
	print("FAILED: %d" % failures if failures else "All tests passed.")
	quit(1 if failures else 0)


func check(cond: bool, label: String) -> void:
	if cond:
		print("  ok  ", label)
	else:
		failures += 1
		printerr("  FAIL ", label)


func _move(at: Vector2, rel: Vector2, held: bool) -> void:
	var e := InputEventMouseMotion.new()
	e.position = at
	e.global_position = at
	e.relative = rel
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


## Press at `from`, move in steps to `to` with frames in between, release. focus_flicker drops
## the viewport's mouse focus mid-drag, as the OS window focus change on a first click does.
func _drag(from: Vector2, to: Vector2, focus_flicker: bool) -> void:
	_move(from, Vector2.ZERO, false)
	await process_frame
	_button(from, true)
	await process_frame
	if focus_flicker:
		root.notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_OUT)
		root.notification(Node.NOTIFICATION_WM_WINDOW_FOCUS_IN)
	var steps := 8
	for k in range(1, steps + 1):
		_move(from.lerp(to, float(k) / steps), (to - from) / steps, true)
		await process_frame
	_button(to, false)
	await process_frame


func _placement(b, idx: int) -> Variant:
	var sh: Variant = b.sheet()
	if sh == null:
		return null
	for pl in sh.placements:
		if pl.index == idx:
			return pl
	return null


func _run(m: Node, sz: Vector2i) -> void:
	var tag := "%dx%d" % [sz.x, sz.y]
	var c: DesignCanvas = m.canvas
	m.set_mode("artisan")
	m.show_step(0)
	c.project.shapes.append({"type": "line", "a": Vector2(4, 0), "b": Vector2(4, 8), "layer": 0})
	c.project.shapes.append({"type": "line", "a": Vector2(0, 4), "b": Vector2(8, 4), "layer": 0})
	c.shapes_changed.emit()
	c.refresh_pieces()
	for p in [Vector2(2, 2), Vector2(6, 2), Vector2(2, 6), Vector2(6, 6)]:
		c.assign_glass(p, m.library[0].id)

	# ---- ribbon: same rect and button position on every step ----
	var r = m.ribbon
	var ref_rect := Rect2()
	var ref_btn := Vector2.ZERO
	var ref_frame_y := 0.0
	var first := true
	for s in [0, 1, 2, 3, 4, 5, 6, 7, 8, 0]:
		m.show_step(s)
		for i in 3:
			await process_frame
		var rect: Rect2 = r.get_global_rect()
		# the ribbon has no tab row any more (tab_buttons stays empty): use its first tool button
		var btn: Vector2 = ((r.tab_buttons.values()[0] if not r.tab_buttons.is_empty() else r.item_buttons.values()[0]) as Control).global_position
		var tool: Control = r.tab_boxes[r.cur_tab]
		var fy: float = m.canvas_frame.global_position.y
		if first:
			ref_rect = rect
			ref_btn = btn
			ref_frame_y = fy
			first = false
		else:
			check(rect == ref_rect, "%s step %d: ribbon rect %s == %s" % [tag, s + 1, rect, ref_rect])
			check(btn == ref_btn, "%s step %d: first ribbon button at %s" % [tag, s + 1, btn])
			check(is_equal_approx(fy, ref_frame_y), "%s step %d: canvas frame top stays at %.0f" % [tag, s + 1, fy])
		check(tool.global_position.y == r.body.global_position.y, "%s step %d: tool row starts at the body top" % [tag, s + 1])

	# ---- layout drag through real input events ----
	m.show_step(3)
	for i in 4:
		await process_frame
	var lv: LayoutView = m.layout_view
	var b = lv._board
	check(lv.is_visible_in_tree() and b.sheet() != null, "%s: layout view up with a sheet" % tag)
	var xf: Transform2D = b.get_global_transform_with_canvas()
	for flicker in [false, true]:
		var pl: Dictionary = b.sheet().placements[0]
		var idx: int = pl.index
		var before: Vector2 = SheetLayout.bounds_of(pl.poly_world).position
		var from: Vector2 = xf * b.to_px(SheetLayout.bounds_of(pl.poly_world).get_center())
		_move(from, Vector2.ZERO, false)
		await process_frame
		check(root.gui_get_hovered_control() == b, "%s: the board is the control under a piece (nothing overlays it)" % tag)
		var to := from + Vector2(1.0, 0.75) * b.scale_px()
		await _drag(from, to, flicker)
		var now: Variant = _placement(b, idx)
		check(b.drag.is_empty(), "%s flicker=%s: drag ended on release" % [tag, flicker])
		check(now != null and SheetLayout.bounds_of(now.poly_world).position.distance_to(before + Vector2(1.0, 0.75)) < 0.2,
			"%s flicker=%s: piece moved by the drag (%s -> %s)" % [tag, flicker, before, SheetLayout.bounds_of(now.poly_world).position if now != null else "gone"])
	# Right-click via input sends a piece to the tray; then drag it back from the tray.
	var pl2: Dictionary = b.sheet().placements[0]
	var idx2: int = pl2.index
	var at: Vector2 = xf * b.to_px(SheetLayout.bounds_of(pl2.poly_world).get_center())
	var rc := InputEventMouseButton.new()
	rc.button_index = MOUSE_BUTTON_RIGHT
	rc.pressed = true
	rc.position = at
	rc.global_position = at
	root.push_input(rc)
	var rcu: InputEventMouseButton = rc.duplicate()
	rcu.pressed = false
	root.push_input(rcu)
	await process_frame
	check(lv.tray_all().has(idx2), "%s: right-click returns the piece to the tray" % tag)
	var tray_hit := Rect2()
	for t in b.tray_layout():
		if t.index == idx2:
			tray_hit = t.rect
	check(tray_hit.has_area(), "%s: piece drawn in the tray" % tag)
	var tray_from: Vector2 = xf * tray_hit.get_center()
	var target: Vector2 = xf * b.to_px(Vector2(6, 6))
	await _drag(tray_from, target, true)
	check(not lv.tray_all().has(idx2) and _placement(b, idx2) != null, "%s: dragged from the tray onto the sheet" % tag)
	m.show_step(0)
	await process_frame


## Artisan, as a player meets it: the Layout step was opened before any glass was assigned, so
## the manual layout (no auto-layout in Artisan) starts with every piece in the tray. Regression:
## there was no sheet, Board.refresh_bad() returned before queue_redraw(), so a piece lifted from
## the tray looked picked up but never followed the cursor, and it could not be dropped anywhere.
func _run_artisan_fresh() -> void:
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
	m.show_step(3)  # Layout first, with nothing to lay out yet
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
	check(lv.tray_all().size() == 4, "artisan fresh: all 4 pieces start in the tray (%d)" % lv.tray_all().size())
	check(b.sheet() != null and b.sheet().placements.is_empty(), "artisan fresh: an empty sheet is ready to drop on")
	var xf: Transform2D = b.get_global_transform_with_canvas()
	var t0: Dictionary = b.tray_layout()[0]
	var idx: int = t0.index
	var from: Vector2 = xf * (t0.rect as Rect2).get_center()
	var to: Vector2 = xf * b.to_px(Vector2(6, 6))
	var draws := [0]
	b.draw.connect(func() -> void: draws[0] += 1)
	_move(from, Vector2.ZERO, false)
	await process_frame
	_button(from, true)
	await process_frame
	check(not b.drag.is_empty() and b.drag.index == idx, "artisan fresh: tray piece lifted")
	var mid: Vector2 = from.lerp(to, 0.5)
	var d0: int = draws[0]
	for k in range(1, 5):
		_move(from.lerp(mid, k / 4.0), (mid - from) / 4.0, true)
		await process_frame
	var dp: Dictionary = b.drag_placement()
	var cur_in: Vector2 = b.to_in(xf.affine_inverse() * mid)
	check(draws[0] > d0, "artisan fresh: the board redraws while the piece is dragged (%d draws)" % (draws[0] - d0))
	check(SheetLayout.bounds_of(dp.poly_world).get_center().distance_to(cur_in) < 0.6,
		"artisan fresh: the lifted piece follows the cursor (%s vs %s)" % [SheetLayout.bounds_of(dp.poly_world).get_center(), cur_in])
	for k in range(1, 5):
		_move(mid.lerp(to, k / 4.0), (to - mid) / 4.0, true)
		await process_frame
	_button(to, false)
	await process_frame
	check(b.drag.is_empty() and _placement(b, idx) != null and not lv.tray_all().has(idx), "artisan fresh: dropped from the tray onto the sheet")
	# and a second one with the focus flicker (lost release path in Board._input)
	var t1: Dictionary = b.tray_layout()[0]
	await _drag(xf * (t1.rect as Rect2).get_center(), xf * b.to_px(Vector2(2.5, 2.5)), true)
	check(_placement(b, t1.index) != null, "artisan fresh: flicker drag from the tray lands on the sheet")
	m.set_mode("designer")
	m.show_step(0)
	root.remove_child(m)
	m.free()
	await process_frame
