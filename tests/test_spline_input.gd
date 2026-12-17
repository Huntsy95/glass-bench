extends SceneTree
## Spline tool through real input (Viewport.push_input) in main.tscn: ribbon button, clicks with
## mouse moves and redraws in between, Enter / right-click / Esc, and the command line path.
## Regression: the preview used Array(_clicks), which aliases the typed array, so every redraw
## appended the hover point as a fit point, and finishing emptied the committed shape.
##   godot --headless --path . --script res://tests/test_spline_input.gd

var failures := 0
var m: Node
var c: DesignCanvas


func _init() -> void:
	root.size = Vector2i(1440, 900)
	m = load("res://scenes/main.tscn").instantiate()
	root.add_child(m)
	for i in 10:
		await process_frame
	root.size = Vector2i(1440, 900)
	for i in 6:
		await process_frame
	c = m.canvas
	m.set_mode("designer")
	m.show_step(0)
	m.set_bench_preview(false, false)  # the 3D preview window covers the top-right of the canvas
	for i in 3:
		await process_frame
	await _run()
	root.remove_child(m)
	m.free()
	print("FAILED: %d" % failures if failures else "All tests passed.")
	quit(1 if failures else 0)


func check(cond: bool, label: String) -> void:
	if cond:
		print("  ok  ", label)
	else:
		failures += 1
		printerr("  FAIL ", label)


func _frames(n := 3) -> void:
	for i in n:
		await process_frame


func _sp(p_in: Vector2) -> Vector2:
	return c.get_global_transform_with_canvas() * c.to_screen(p_in)


func _move(at: Vector2) -> void:
	var mm := InputEventMouseMotion.new()
	mm.position = at
	mm.global_position = at
	root.push_input(mm)
	await _frames(2)


func _click(at: Vector2, button := MOUSE_BUTTON_LEFT) -> void:
	for pr in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = button
		e.pressed = pr
		e.position = at
		e.global_position = at
		e.button_mask = (MOUSE_BUTTON_MASK_LEFT if button == MOUSE_BUTTON_LEFT else MOUSE_BUTTON_MASK_RIGHT) if pr else 0
		root.push_input(e)
		await _frames(2)


func _key(code: Key, uni := 0) -> void:
	for pr in [true, false]:
		var k := InputEventKey.new()
		k.keycode = code
		k.physical_keycode = code
		k.unicode = uni
		k.pressed = pr
		root.push_input(k)
		await _frames(2)


func _click_points(pts: Array) -> void:
	for p in pts:
		await _move(_sp(p))
		await _click(_sp(p))
	# hover somewhere else and let a few redraws happen: must not add fit points
	await _move(_sp(Vector2(9, 1)))
	await _frames(4)


func _splines() -> Array:
	var out := []
	for s in c.project.shapes:
		if s.type == "spline":
			out.append(s)
	return out


func _run() -> void:
	var pts := [Vector2(2, 2), Vector2(4, 5), Vector2(6, 3), Vector2(8, 6)]
	# ---- ribbon button, Enter finishes ----
	var btn: Control = m.ribbon.item_buttons["spline"]
	await _click(btn.get_global_rect().get_center())
	check(c.tool == "spline", "ribbon button picks the spline tool (%s)" % c.tool)
	await _click_points(pts)
	check(c._clicks.size() == 4, "4 clicks give 4 fit points, redraws add none (%d)" % c._clicks.size())
	check(c.project.shapes.is_empty(), "no lines are committed while clicking spline points")
	await _key(KEY_ENTER)
	var sps := _splines()
	check(c.project.shapes.size() == 1 and sps.size() == 1, "Enter commits exactly one spline shape")
	if sps.size() == 1:
		var ok: bool = sps[0].pts.size() == 4
		for i in mini(4, sps[0].pts.size()):
			ok = ok and Vector2(sps[0].pts[i]).is_equal_approx(pts[i])
		check(ok, "committed spline keeps the clicked fit points %s" % [sps[0].pts])
	check(c._clicks.is_empty() and c.tool == "spline", "tool stays on spline, ready for the next one")

	# ---- right-click finishes ----
	await _click_points([Vector2(1, 7), Vector2(3, 8), Vector2(5, 7)])
	await _click(_sp(Vector2(9, 1)), MOUSE_BUTTON_RIGHT)
	sps = _splines()
	check(sps.size() == 2 and sps[1].pts.size() == 3, "right-click commits a 3 point spline")

	# ---- Esc cancels ----
	await _click_points([Vector2(1, 1), Vector2(2, 3)])
	await _key(KEY_ESCAPE)
	check(_splines().size() == 2 and c._clicks.is_empty(), "Esc cancels the spline in progress")

	# ---- command line: S + Enter and SPL + Enter pick the spline tool ----
	m._pick_tool("line")
	await _frames()
	for word in ["s", "spl"]:
		m._pick_tool("line")
		await _frames()
		check(m.cmdline_on, "command line is on (default)")
		for ch in word:
			await _key(KEY_A + (ch.unicode_at(0) - 97) as Key, ch.unicode_at(0))
		await _key(KEY_ENTER)
		check(c.tool == "spline", "command line %s + Enter picks the spline tool (%s)" % [word.to_upper(), c.tool])
	await _click_points([Vector2(2, 1), Vector2(4, 2), Vector2(6, 1)])
	await _key(KEY_SPACE)
	sps = _splines()
	check(sps.size() == 3 and sps[2].pts.size() == 3, "Space commits a spline from the command line path")
	check(c.project.shapes.size() == 3, "only spline shapes were made (%d shapes)" % c.project.shapes.size())
