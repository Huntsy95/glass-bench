extends SceneTree
## Headless checks for the CAD tool variants. Run with:
##   godot --headless --path . --script res://tests/test_variants.gd

var failures := 0


func _init() -> void:
	_test_circles()
	_test_arcs()
	_test_boxes()
	_test_chamfer()
	_test_path_array()
	_test_extend()
	_test_ttr()
	_test_layer()
	print("FAILED: %d" % failures if failures else "All tests passed.")
	quit(1 if failures else 0)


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
	return c


func _clicks(c: DesignCanvas, pts: Array) -> void:
	for p in pts:
		c.click_at(p, false, true)


func _last(c: DesignCanvas) -> Dictionary:
	return c.project.shapes[c.project.shapes.size() - 1]


func _type(c: DesignCanvas, t: String) -> void:
	c.set_input_buffer(t)
	c.commit_input()


func _test_circles() -> void:
	var c := _canvas()
	c.set_tool("circle_3p")
	_clicks(c, [Vector2(4, 0), Vector2(0, 4), Vector2(-4, 0)])
	var s := _last(c)
	check(s.type == "circle" and s.center.is_equal_approx(Vector2.ZERO) and is_equal_approx(s.radius, 4.0), "circle_3p through three points")
	check(c.tool == "circle_3p", "circle_3p stays active")
	c.set_tool("circle_2p")
	_clicks(c, [Vector2(0, 0), Vector2(6, 8)])
	s = _last(c)
	check(s.center.is_equal_approx(Vector2(3, 4)) and is_equal_approx(s.radius, 5.0), "circle_2p center and radius")
	c.set_tool("circle_d")
	_clicks(c, [Vector2(1, 1), Vector2(5, 1)])
	s = _last(c)
	check(s.center.is_equal_approx(Vector2(1, 1)) and is_equal_approx(s.radius, 2.0), "circle_d click: diameter = distance")
	_clicks(c, [Vector2(2, 2)])
	_type(c, "3")
	s = _last(c)
	check(s.center.is_equal_approx(Vector2(2, 2)) and is_equal_approx(s.radius, 1.5), "circle_d typed diameter")
	c.free()


func _test_arcs() -> void:
	var c := _canvas()
	c.set_tool("arc_sce")
	_clicks(c, [Vector2(2, 0), Vector2(0, 0), Vector2(0, 2)])
	var s := _last(c)
	check(s.type == "arc" and is_equal_approx(s.radius, 2.0) and is_equal_approx(s.start, 0.0) and is_equal_approx(s.sweep, PI * 0.5), "arc_sce CCW 90 degrees")
	_clicks(c, [Vector2(0, 2), Vector2(0, 0), Vector2(2, 0)])
	s = _last(c)
	check(is_equal_approx(s.sweep, PI * 1.5), "arc_sce CCW sweep wraps to 270")
	_clicks(c, [Vector2(2, 0), Vector2(0, 0)])
	_type(c, "60")
	s = _last(c)
	check(is_equal_approx(s.sweep, deg_to_rad(60.0)) and c.project.shapes.size() == 3, "arc_sce typed included angle")
	c.set_tool("arc_cse")
	_clicks(c, [Vector2(1, 1), Vector2(3, 1), Vector2(1, 3)])
	s = _last(c)
	check(s.center.is_equal_approx(Vector2(1, 1)) and is_equal_approx(s.radius, 2.0) and is_equal_approx(s.start, 0.0) and is_equal_approx(s.sweep, PI * 0.5), "arc_cse")
	c.free()


func _test_boxes() -> void:
	var c := _canvas()
	c.set_tool("box_center")
	_clicks(c, [Vector2(5, 5), Vector2(7, 6)])
	var s := _last(c)
	check(s.type == "box" and s.a.is_equal_approx(Vector2(3, 4)) and s.b.is_equal_approx(Vector2(7, 6)), "box_center corners")
	_clicks(c, [Vector2(0, 0)])
	_type(c, "4")
	s = _last(c)
	check(s.a.is_equal_approx(Vector2(-2, -2)) and s.b.is_equal_approx(Vector2(2, 2)), "box_center typed square side")
	c.project.shapes.clear()
	c.set_tool("box_3p")
	_clicks(c, [Vector2(0, 0), Vector2(2, 2), Vector2(0, 2)])
	check(c.project.shapes.size() == 4, "box_3p makes 4 lines")
	var pts := {}
	for l in c.project.shapes:
		check(l.type == "line", "box_3p edge is a line")
		pts[Vector2(l.a).snapped(Vector2(1e-4, 1e-4))] = true
	# edge (0,0)-(2,2), height point (0,2): normal (-1,1)/sqrt2, offset (-1,1)
	check(pts.has(Vector2(0, 0)) and pts.has(Vector2(2, 2)) and pts.has(Vector2(-1, 1)) and pts.has(Vector2(1, 3)), "box_3p rotated corners")
	c.undo()
	check(c.project.shapes.is_empty(), "box_3p is one undo step")
	c.free()


func _test_chamfer() -> void:
	var c := _canvas()
	c.project.shapes.append({"type": "line", "a": Vector2(0, 0), "b": Vector2(5, 0)})
	c.project.shapes.append({"type": "line", "a": Vector2(0, 0), "b": Vector2(0, 5)})
	c.set_tool("chamfer")
	_type(c, "1")
	check(is_equal_approx(c.chamfer_dist, 1.0), "chamfer typed distance")
	c.click_at(Vector2(3, 0))
	c.click_at(Vector2(0, 3))
	check(c.project.shapes.size() == 3, "chamfer: two lines plus chamfer line")
	var found := false
	var a_ok := false
	for s in c.project.shapes:
		if s.type == "line" and ((s.a.is_equal_approx(Vector2(1, 0)) and s.b.is_equal_approx(Vector2(0, 1))) or (s.b.is_equal_approx(Vector2(1, 0)) and s.a.is_equal_approx(Vector2(0, 1)))):
			found = true
		if s.type == "line" and minf(s.a.x, s.b.x) >= 1.0 - 1e-6 and s.a.y == 0.0 and s.b.y == 0.0:
			a_ok = true
	check(found, "chamfer line (1,0)-(0,1)")
	check(a_ok, "chamfer trims the horizontal line back to x = 1")
	check(c.tool == "chamfer", "chamfer stays active")
	c.free()


func _test_path_array() -> void:
	var c := _canvas()
	c.project.shapes.append({"type": "line", "a": Vector2(0, 5), "b": Vector2(8, 5)})  # path
	c.project.shapes.append({"type": "circle", "center": Vector2(1, 1), "radius": 0.5})
	c.selection = [1]
	c.set_tool("path_array")
	check(c.tool == "path_array", "path_array keeps the selection")
	c.click_at(Vector2(4, 5))
	check(c.project.shapes.size() == 7, "path_array makes 5 copies")
	var xs: Array = []
	for i in range(2, 7):
		xs.append(c.project.shapes[i].center)
	check(xs[0].is_equal_approx(Vector2(0, 5)) and xs[2].is_equal_approx(Vector2(4, 5)) and xs[4].is_equal_approx(Vector2(8, 5)), "path_array copies spaced along the line")
	_type(c, "3")
	check(c.path_count == 3, "path_array typed count")
	c.free()


func _test_extend() -> void:
	var c := _canvas()
	c.project.shapes.append({"type": "line", "a": Vector2(0, 2), "b": Vector2(1, 2)})
	c.project.shapes.append({"type": "line", "a": Vector2(3, 0), "b": Vector2(3, 4)})
	c.set_tool("extend")
	check(c.tool == "trim" and c.extend_mode, "extend tool id sets trim + extend_mode")
	c.click_at(Vector2(0.9, 2.0))
	var far := 0.0
	for s in c.project.shapes:
		if s.a.y == 2.0 and s.b.y == 2.0:
			far = maxf(s.a.x, s.b.x)
	check(is_equal_approx(far, 3.0), "extend reaches the next edge")
	c.free()


func _test_ttr() -> void:
	var c := _canvas()
	c.project.shapes.append({"type": "line", "a": Vector2(0, 0), "b": Vector2(10, 0)})
	c.project.shapes.append({"type": "line", "a": Vector2(0, 0), "b": Vector2(0, 10)})
	c.set_tool("circle_ttr")
	c.click_at(Vector2(5, 0))
	c.click_at(Vector2(0, 5))
	_type(c, "2")
	var s := _last(c)
	check(c.project.shapes.size() == 3 and s.type == "circle" and is_equal_approx(s.radius, 2.0), "ttr creates a circle of the typed radius")
	check(s.center.is_equal_approx(Vector2(2, 2)), "ttr picks the solution nearest the picks")
	check(is_equal_approx(Geo.dist_point_segment(s.center, Vector2(0, 0), Vector2(10, 0)), 2.0) and is_equal_approx(Geo.dist_point_segment(s.center, Vector2(0, 0), Vector2(0, 10)), 2.0), "ttr tangent distance equals radius to both lines")
	c.free()


const Geo := preload("res://scripts/geometry.gd")


func _test_layer() -> void:
	var c := _canvas()
	c.add_layer("Second")
	c.project.current_layer = 1
	c.set_tool("circle_3p")
	_clicks(c, [Vector2(4, 0), Vector2(0, 4), Vector2(-4, 0)])
	c.set_tool("box_3p")
	_clicks(c, [Vector2(0, 0), Vector2(2, 0), Vector2(0, 1)])
	var ok := c.project.shapes.size() == 5
	for s in c.project.shapes:
		ok = ok and s.get("layer", -1) == 1
	check(ok, "variant shapes land on the current layer")
	c.free()
