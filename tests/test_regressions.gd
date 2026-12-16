extends SceneTree
## godot --headless --path . --script res://tests/test_regressions.gd

const Commands := preload("res://scripts/commands.gd")
const Trim := preload("res://scripts/modify/trim.gd")
const Transform := preload("res://scripts/modify/transform.gd")
const Fillet := preload("res://scripts/modify/fillet.gd")
const PatternExport := preload("res://scripts/export/pattern_export.gd")

var failures := 0


func check(cond: bool, label: String) -> void:
	if cond:
		print("  ok  ", label)
	else:
		failures += 1
		printerr("  FAIL ", label)


func _canvas() -> DesignCanvas:
	var c := DesignCanvas.new()
	c.grid_mode = "square"
	c.grid_step_in = 0.25
	c.snap_enabled = false
	return c


func _shapes(layer: int) -> Array[Dictionary]:
	return [
		{"type": "line", "a": Vector2(1, 1), "b": Vector2(5, 3), "layer": layer},
		{"type": "box", "a": Vector2(1, 1), "b": Vector2(5, 4), "layer": layer},
		{"type": "circle", "center": Vector2(3, 3), "radius": 2.0, "layer": layer},
		{"type": "arc", "center": Vector2(3, 3), "radius": 2.0, "start": 0.2, "sweep": 2.0, "layer": layer},
		{"type": "spline", "pts": [Vector2(0, 0), Vector2(2, 3), Vector2(4, 1), Vector2(6, 4)], "layer": layer},
	]


func _all_layer(list: Array, layer: int) -> bool:
	for s in list:
		if int(s.get("layer", -1)) != layer:
			return false
	return not list.is_empty()


func _init() -> void:
	await _test_info_panel()
	_test_layer_preserved()
	_test_canvas_state()
	_test_rescale_undo()
	_test_misc()
	_test_label_point()
	print("FAILED: %d" % failures if failures else "All tests passed.")
	quit(1 if failures else 0)


func _test_info_panel() -> void:
	await process_frame
	var c := _canvas()
	c.project.shapes.append({"type": "line", "a": Vector2(0.01, 0.02), "b": Vector2(1, 2), "layer": 0})
	c.selection = [0]
	var panel := InfoPanel.new()
	root.add_child(panel)
	await process_frame
	panel.setup(c)
	panel.refresh()
	var ro := panel._props_body.get_node("RO") as Label
	check(ro.text.contains("Angle 63."), "line angle is Y-up (%s)" % ro.text)
	(panel.fields["x2"] as SpinBox).value = 3.0
	var s: Dictionary = c.project.shapes[0]
	check(is_equal_approx(s.a.x, 0.01) and is_equal_approx(s.a.y, 0.02), "editing one field keeps other coords exact")
	check(is_equal_approx(s.b.x, 3.0), "edited field applied %s" % str(s))
	panel.free()
	c.free()


func _test_layer_preserved() -> void:
	var sq := Vector2(2, 2)
	for s in _shapes(2):
		var t: String = s.type
		var outs: Array = []
		for i in 4:
			outs.append(Geo.with_handle(s, min(i, Geo.handles(s).size() - 1), Vector2(3.3, 2.1) + Vector2(i, 0)))
		outs.append(Geo.moved(s, sq))
		outs.append_array(Transform.mirror(s, Vector2(0, 0), Vector2(1, 1)))
		outs.append_array(Transform.mirror(s, Vector2(0, 0), Vector2(0, 1)))
		outs.append_array(Transform.rotate(s, Vector2(1, 1), 0.7))
		outs.append_array(Transform.rotate(s, Vector2(1, 1), PI / 2))
		outs.append_array(Transform.scale(s, Vector2(1, 1), 2.0))
		outs.append_array(Transform.offset(s, 0.3, Vector2(9, 9)))
		outs.append_array(Transform.rect_array([s], 2, 2, 1, 1))
		outs.append_array(Transform.polar_array([s], Vector2(3, 3), 3))
		outs.append_array(Trim.split_at(s, PackedVector2Array([Vector2(3, 2), Vector2(2, 3)])))
		var cutters: Array[Dictionary] = [
			{"type": "line", "a": Vector2(3, -5), "b": Vector2(3, 9), "layer": 0},
			{"type": "line", "a": Vector2(-5, 2.5), "b": Vector2(9, 2.5), "layer": 0}]
		var all: Array[Dictionary] = [s]
		all.append_array(cutters)
		outs.append_array(Trim.trim(all, 0, Vector2(2, 2)))
		outs.append_array(Trim.trim(all, 0, Vector2(4, 3)))
		outs.append(Trim.extend(all, 0, Vector2(5, 3)))
		check(_all_layer(outs, 2), "layer preserved by ops on %s" % t)
	var lines: Array[Dictionary] = [
		{"type": "line", "a": Vector2(0, 0), "b": Vector2(4, 0), "layer": 2},
		{"type": "line", "a": Vector2(0, 0), "b": Vector2(0, 4), "layer": 2}]
	var plan := Fillet.plan(lines, 0, Vector2(3, 0), 1, Vector2(0, 3), 0.5)
	check(plan.ok and _all_layer(plan.add, 2), "layer preserved by fillet")
	var bx: Array[Dictionary] = [{"type": "box", "a": Vector2(0, 0), "b": Vector2(4, 4), "layer": 2}]
	var plan2 := Fillet.plan(bx, 0, Vector2(2, 0), 0, Vector2(4, 2), 0.5)
	check(plan2.ok and _all_layer(plan2.add, 2), "layer preserved by box fillet")
	var r := Transform.rotate({"type": "box", "a": Vector2(1, 1), "b": Vector2(3, 2)}, Vector2.ZERO, PI)[0]
	check(r.a.x <= r.b.x and r.a.y <= r.b.y, "rotated box a/b normalized")
	r = Transform.mirror({"type": "box", "a": Vector2(1, 1), "b": Vector2(3, 2)}, Vector2(0, 0), Vector2(0, 1))[0]
	check(r.a.x <= r.b.x and r.a.y <= r.b.y, "mirrored box a/b normalized")


func _test_canvas_state() -> void:
	var c := _canvas()
	c.project.shapes.append({"type": "line", "a": Vector2(5, 4), "b": Vector2(6, 4), "layer": 0})
	c.set_tool("offset")
	c.click_at(Vector2(5.5, 4.0), false, true)
	check(c._mod_shape == 0, "offset waits for side click")
	c._hover_shape = 0
	c.undo()
	c.project.shapes.clear()
	c.click_at(Vector2(5.5, 5.0), false, true)
	check(true, "no crash on offset click after shapes vanished")
	c.add_shape({"type": "line", "a": Vector2(0, 0), "b": Vector2(1, 0)})
	c.set_tool("offset")
	c._clicks = [Vector2(1, 1)]
	c._mod_shape = 0
	c._press = {"mode": "box"}
	c.undo()
	check(c._mod_shape == -1 and c._hover_shape == -1 and c._clicks.is_empty() and c._press.is_empty(), "undo resets interaction state")
	c._mod_shape = 3
	c.redo()
	check(c._mod_shape == -1, "redo resets interaction state")
	c.set_tool("measure")
	check(c.tool == "dist", "measure maps to dist")
	c.free()
	# hidden / locked layer
	c = _canvas()
	c.project.layers[0]["visible"] = false
	c.set_tool("line")
	var msgs: Array = []
	c.status_changed.connect(func(t: String) -> void: msgs.append(t))
	c.click_at(Vector2(1, 1), false, true)
	c.click_at(Vector2(2, 1), false, true)
	check(c.project.shapes.is_empty() and msgs.any(func(m: String) -> bool: return m.contains("hidden")), "drawing on hidden layer refused")
	c.project.layers[0]["visible"] = true
	c.project.layers[0]["locked"] = true
	msgs.clear()
	c.click_at(Vector2(1, 1), false, true)
	check(c.project.shapes.is_empty() and msgs.any(func(m: String) -> bool: return m.contains("locked") and m.contains("Pick another layer")), "drawing on locked layer refused")
	c.free()
	# layer props
	c = _canvas()
	c._hover_shape = 0
	var n := [0]
	c.layers_changed.connect(func() -> void: n[0] += 1)
	c.set_layer_prop(0, "color", Color.RED)
	c.set_layer_prop(0, "weight", 2.0)
	check(n[0] == 0 and c._hover_shape == 0, "color/weight do not rebuild or clear hover")
	c.set_layer_prop(0, "visible", false)
	check(n[0] == 1, "visibility rebuilds")
	c.free()
	# cutters: hidden layers ignored
	c = _canvas()
	c.project.layers.append(ProjectData.make_layer("ref"))
	c.project.shapes.append({"type": "line", "a": Vector2(0, 2), "b": Vector2(4, 2), "layer": 0})
	c.project.shapes.append({"type": "line", "a": Vector2(2, 0), "b": Vector2(2, 4), "layer": 1})
	c.project.layers[1]["visible"] = false
	c.set_tool("trim")
	c.click_at(Vector2(3.2, 2.0), false, true)
	check(c.project.shapes.size() == 2 and c.project.shapes[0].a == Vector2(0, 2) and c.project.shapes[0].b == Vector2(4, 2), "hidden shapes are not trim cutters")
	c.project.layers[1]["visible"] = true
	c.click_at(Vector2(3.2, 2.0), false, true)
	check(c.project.shapes.size() == 2 and c.project.shapes[1].b.x < 4.0 + 1e-9 and c.project.shapes[1].a.x == 0.0, "visible shapes still cut")
	c.free()


func _test_rescale_undo() -> void:
	var c := _canvas()
	c.project.width_in = 10.0
	c.project.height_in = 8.0
	c.project.shapes.append({"type": "line", "a": Vector2(1, 1), "b": Vector2(2, 1), "layer": 0})
	c.project.glass_assignments.append({"point": Vector2(1, 1), "glass_id": "g", "grain_deg": 0.0})
	var n := [0]
	c.project_resized.connect(func() -> void: n[0] += 1)
	c.rescale_all(2.0)
	check(c.project.width_in == 20.0 and c.project.height_in == 16.0 and n[0] == 1, "rescale doubles panel and signals")
	check(c.project.glass_assignments[0].point == Vector2(2, 2), "glass points scale")
	c.undo()
	check(c.project.width_in == 10.0 and c.project.height_in == 8.0 and n[0] == 2, "undo restores panel size and signals")
	check(c.project.shapes[0].b == Vector2(2, 1) and c.project.glass_assignments[0].point == Vector2(1, 1), "undo restores shapes and glass")
	c.redo()
	check(c.project.width_in == 20.0 and c.project.glass_assignments[0].point == Vector2(2, 2), "redo reapplies size and glass")
	c.free()


func _test_misc() -> void:
	check(Commands.ALIASES.get("k", "") == "scale", "k alias is scale")
	var c := _canvas()
	c.size = Vector2(800, 600)
	c.project.width_in = 10.0
	c.project.height_in = 10.0
	c.reset_view()
	var z := c.zoom
	c.size = Vector2(1600, 1200)
	c._on_resized()
	check(c.zoom > z, "canvas refits on resize when untouched")
	c._zoom_at(Vector2(100, 100), 1.5)
	var z2 := c.zoom
	c.size = Vector2(400, 300)
	c._on_resized()
	check(is_equal_approx(c.zoom, z2), "no refit after user zoom")
	c.free()
	c = _canvas()
	c.project.shapes.append({"type": "box", "a": Vector2(0, 0), "b": Vector2(8, 8), "layer": 0})
	c.project.shapes.append({"type": "line", "a": Vector2(0, 0), "b": Vector2(8, 8), "layer": 0})
	c.refresh_pieces()
	check(c._piece_tris.size() == c.pieces.size() and not c._piece_tris[0].is_empty(), "triangulation cached per piece")
	c.free()


func _test_label_point() -> void:
	var poly := PackedVector2Array([Vector2(0, 0), Vector2(10, 0), Vector2(10, 10), Vector2(0, 10)])
	var hole := PackedVector2Array([Vector2(3, 3), Vector2(7, 3), Vector2(7, 7), Vector2(3, 7)])
	var pts: Array = PatternExport.piece_info([{"poly": poly, "area": 96.0, "centroid": Vector2(5, 5), "holes": [hole]}]).points
	var p: Vector2 = pts[0]
	check(Geometry2D.is_point_in_polygon(p, poly) and not Geometry2D.is_point_in_polygon(p, hole), "label point outside holes (%s)" % str(p))
