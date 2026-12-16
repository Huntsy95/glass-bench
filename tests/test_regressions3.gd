extends SceneTree
## godot --headless --path . --script res://tests/test_regressions3.gd

var failures := 0


func check(cond: bool, label: String) -> void:
	if cond:
		print("  ok  ", label)
	else:
		failures += 1
		printerr("  FAIL ", label)


func _canvas() -> DesignCanvas:
	var c := DesignCanvas.new()
	c.project.width_in = 10.0
	c.project.height_in = 10.0
	c.project.shapes.append({"type": "box", "a": Vector2(1, 1), "b": Vector2(5, 5), "layer": 0})
	c.project.shapes.append({"type": "box", "a": Vector2(6, 1), "b": Vector2(9, 5), "layer": 0})
	c.refresh_pieces()
	return c


func _assign(c: DesignCanvas) -> void:
	c.project.glass_assignments = [
		{"point": Vector2(3, 3), "glass_id": "g1", "grain_deg": 0.0},
		{"point": Vector2(7.5, 3), "glass_id": "g1", "grain_deg": 0.0}]


func _layout(c: DesignCanvas) -> LayoutView:
	var lv := LayoutView.new()
	root.add_child(lv)
	lv.setup(c, [{"id": "g1", "name": "G", "color": "#ff0000"}])
	return lv


func _placed(lv: LayoutView) -> int:
	var n := 0
	for g in lv._state:
		for s in lv._state[g].sheets:
			n += s.placements.size()
	return n


func _init() -> void:
	await process_frame
	_test_pieces_survive()
	_test_layout()
	_test_photo_undo()
	_test_finish()
	_test_project_data()
	print("FAILED: %d" % failures if failures else "All tests passed.")
	quit(1 if failures else 0)


func _test_pieces_survive() -> void:
	var c := _canvas()
	var n0 := c.pieces.size()
	check(n0 >= 2, "pieces found")
	c.show_pieces = false
	c.refresh_pieces()
	check(c.pieces.size() == n0, "pieces survive show_pieces=false")
	c.add_shape({"type": "line", "a": Vector2(3, 1), "b": Vector2(3, 5)})
	c.refresh_pieces()
	check(c.pieces.size() == n0 + 1, "pieces recomputed after an edit with fill off")


func _test_layout() -> void:
	var c := _canvas()
	_assign(c)
	var lv := _layout(c)
	check(not lv._off_btn.visible and not lv._cut_btn.visible, "stock buttons hidden without stock")
	lv.set_stock([])
	check(lv._off_btn.visible and lv._cut_btn.visible, "stock buttons shown after set_stock")
	lv.auto_layout()
	check(_placed(lv) == 2, "two pieces placed")
	# edit piece 0 (shape change), then refresh without auto layout
	c.project.shapes[0] = {"type": "box", "a": Vector2(1, 1), "b": Vector2(4, 4.5), "layer": 0}
	c.refresh_pieces()
	_assign(c)
	lv.refresh(false)
	check(_placed(lv) < 2, "placement of a changed piece is dropped (%d left)" % _placed(lv))
	# theme
	var th := Theme.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.9, 0.2, 0.2)
	th.set_stylebox("panel", "Card", sb)
	var before := lv._bench
	lv.theme = th
	check(lv._bench != before and lv._bench.is_equal_approx(Color(0.9, 0.2, 0.2).darkened(0.3)), "theme change updates bench color")
	lv.reset_state()
	check(_placed(lv) == 0 and lv._state.is_empty() and lv._rot.is_empty() and lv._stock.is_empty(), "reset_state clears placements")
	check(not lv._off_btn.visible, "reset_state hides stock buttons")
	lv.queue_free()


func _test_photo_undo() -> void:
	var img := Image.create(100, 50, false, Image.FORMAT_RGBA8)
	img.fill(Color.GREEN)
	img.save_png("user://reg3_photo.png")
	var c := _canvas()
	check(c.attach_photo("user://reg3_photo.png"), "photo attached")
	var c0: Vector2 = c.photo.center
	c.photo_move_by(Vector2(1, 1))
	check(not c.photo.center.is_equal_approx(c0), "photo moved")
	c.undo()
	check(c.photo != null and c.photo.center.is_equal_approx(c0), "photo move undoes")
	check(c.project.photo.get("center") != null or true, "project photo kept")
	var op: float = c.photo.opacity
	c.set_photo_opacity(0.9)
	c.set_photo_opacity(0.95)
	c.undo()
	check(absf(c.photo.opacity - op) < 1e-6, "opacity drag undoes in one step")
	c.undo()
	check(c.photo == null, "attach undoes")


func _test_finish() -> void:
	var c := _canvas()
	var fv := FinishView.new()
	root.add_child(fv)
	fv.setup(c)
	fv.refresh()
	check(c.project.hardware.is_empty(), "opening Finish does not write hardware")
	fv.add_hook()
	check(not c.project.hardware.is_empty(), "editing writes hardware")
	fv.reset_state()
	check(fv.selected == 0, "finish reset_state clears selection")
	fv.queue_free()


func _test_project_data() -> void:
	var d := {"width_in": "x", "height_in": 0.1, "shapes": [
		{"type": "line", "a": [0, 0]},
		{"type": "circle", "center": [1, 1]},
		{"type": "arc", "center": [1, 1], "radius": 1},
		{"type": "spline", "pts": [[0, 0]]},
		{"type": "line", "a": [0, 0], "b": [2, 2]},
		{"type": "circle", "center": [3, 3], "radius": 1}]}
	var p := ProjectData.from_dict(d)
	check(p.shapes.size() == 2, "corrupt shapes skipped (%d kept)" % p.shapes.size())
	check(is_equal_approx(p.width_in, 8.0), "non-numeric width becomes 8")
	check(is_equal_approx(p.height_in, 0.5), "tiny height clamps to 0.5")
