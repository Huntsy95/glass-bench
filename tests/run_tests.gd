extends SceneTree
## Headless checks. Run with:
##   godot --headless --path . --script res://tests/run_tests.gd

var failures := 0


func _init() -> void:
	_test_circumcenter()
	_test_arc_through_point()
	_test_distance()
	_test_save_load()
	_test_library()
	_test_snap_and_draw()
	_test_intersections()
	_test_tangent()
	_test_editing()
	_test_selection()
	_test_box_select()
	print("FAILED: %d" % failures if failures else "All tests passed.")
	quit(1 if failures else 0)


func check(cond: bool, label: String) -> void:
	if cond:
		print("  ok  ", label)
	else:
		failures += 1
		printerr("  FAIL ", label)


func _test_circumcenter() -> void:
	var c: Variant = Geo.circumcenter(Vector2(1, 0), Vector2(0, 1), Vector2(-1, 0))
	check(c != null and (c as Vector2).is_equal_approx(Vector2.ZERO), "circumcenter of unit circle points")
	check(Geo.circumcenter(Vector2(0, 0), Vector2(1, 1), Vector2(2, 2)) == null, "collinear points have no circle")


func _test_arc_through_point() -> void:
	# Upper half circle: start (1,0), end (-1,0), through (0,1).
	var arc := Geo.arc_from_three_points(Vector2(1, 0), Vector2(-1, 0), Vector2(0, 1))
	var pts := Geo.shape_points(arc)
	var mid := pts[pts.size() / 2]
	check(mid.is_equal_approx(Vector2(0, 1)), "arc passes through the chosen point (upper)")
	var low := Geo.arc_from_three_points(Vector2(1, 0), Vector2(-1, 0), Vector2(0, -1))
	var lp := Geo.shape_points(low)
	check(lp[lp.size() / 2].is_equal_approx(Vector2(0, -1)), "arc passes through the chosen point (lower)")
	check(pts[0].is_equal_approx(Vector2(1, 0)) and pts[pts.size() - 1].is_equal_approx(Vector2(-1, 0)), "arc starts and ends on its points")


func _test_distance() -> void:
	var line := {"type": "line", "a": Vector2(0, 0), "b": Vector2(4, 0)}
	check(is_equal_approx(Geo.distance_to_shape(Vector2(2, 1), line), 1.0), "distance to line")
	var circle := {"type": "circle", "center": Vector2.ZERO, "radius": 2.0}
	check(is_equal_approx(Geo.distance_to_shape(Vector2(3, 0), circle), 1.0), "distance to circle")


func _test_save_load() -> void:
	var p := ProjectData.new()
	p.name = "Flower"
	p.width_in = 10.0
	p.shapes.append({"type": "line", "a": Vector2(0, 0), "b": Vector2(8, 8)})
	p.shapes.append({"type": "circle", "center": Vector2(4, 4), "radius": 1.5})
	p.shapes.append(Geo.arc_from_three_points(Vector2(1, 0), Vector2(-1, 0), Vector2(0, 1)))
	var path := "user://test_roundtrip.glassbench"
	check(p.save_to(path) == OK, "save project")
	var q := ProjectData.load_from(path)
	check(q != null, "load project")
	if q:
		check(q.name == "Flower" and is_equal_approx(q.width_in, 10.0), "name and size survive")
		check(q.shapes.size() == 3, "all shapes survive")
		check(q.shapes[0].b is Vector2 and (q.shapes[0].b as Vector2).is_equal_approx(Vector2(8, 8)), "points come back as Vector2")
		check(is_equal_approx(q.shapes[2].sweep, p.shapes[2].sweep), "arc sweep survives")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func _test_library() -> void:
	var lib := GlassLibrary.load_all()
	check(lib.size() >= 20, "glass library loads (%d sheets)" % lib.size())
	check(lib.all(func(g: Dictionary) -> bool: return g.has("name") and g.has("color")), "every sheet has a name and color")


func _test_snap_and_draw() -> void:
	var c := DesignCanvas.new()
	c.grid_mode = "square"
	c.grid_step_in = 0.25
	check(c.snap(Vector2(1.1, 2.37)).is_equal_approx(Vector2(1.0, 2.25)), "square grid snap")
	c.project.shapes.append({"type": "line", "a": Vector2(3.0, 3.0), "b": Vector2(5, 5)})
	check(c.snap(Vector2(3.05, 2.98)).is_equal_approx(Vector2(3.0, 3.0)), "snaps to a line end before the grid")
	var s := c.to_screen(Vector2(2, 3))
	check(c.to_inches(s).is_equal_approx(Vector2(2, 3)), "screen and inch coordinates round-trip")
	c.free()


func _test_intersections() -> void:
	var shapes: Array[Dictionary] = [
		{"type": "line", "a": Vector2(0, 0), "b": Vector2(4, 4)},
		{"type": "line", "a": Vector2(0, 4), "b": Vector2(4, 0)},
	]
	var hits := Geo.all_intersections(shapes)
	check(hits.size() == 1 and hits[0].is_equal_approx(Vector2(2, 2)), "line crosses line")
	var lc := Geo.intersect_prims({"seg": true, "a": Vector2(-3, 0), "b": Vector2(3, 0)}, {"seg": false, "c": Vector2.ZERO, "r": 2.0, "start": 0.0, "sweep": TAU})
	check(lc.size() == 2, "line crosses circle twice")
	var cc := Geo.intersect_prims({"seg": false, "c": Vector2(0, 0), "r": 2.0, "start": 0.0, "sweep": TAU}, {"seg": false, "c": Vector2(2, 0), "r": 2.0, "start": 0.0, "sweep": TAU})
	check(cc.size() == 2 and is_equal_approx(cc[0].x, 1.0), "circle crosses circle")
	# Upper half arc only meets the horizontal line y=1 above the center.
	var arc := Geo.arc_from_three_points(Vector2(2, 0), Vector2(-2, 0), Vector2(0, 2))
	var la := Geo.intersect_prims({"seg": true, "a": Vector2(-3, -1), "b": Vector2(3, -1)}, Geo.primitives(arc)[0])
	check(la.is_empty(), "line below an upper arc does not hit it")
	var box_only: Array[Dictionary] = [{"type": "box", "a": Vector2(0, 0), "b": Vector2(2, 2)}]
	check(Geo.all_intersections(box_only).is_empty(), "a box alone has no intersections")


func _test_tangent() -> void:
	var shapes: Array[Dictionary] = [{"type": "circle", "center": Vector2.ZERO, "radius": 1.0}]
	var t := Geo.tangent_points(Vector2(2, 0), shapes)
	check(t.size() == 2, "two tangent points from outside a circle")
	if t.size() == 2:
		var radial: Vector2 = t[0]
		check(is_zero_approx(radial.dot(Vector2(2, 0) - t[0])), "tangent line is perpendicular to the radius")


func _test_editing() -> void:
	var box := {"type": "box", "a": Vector2(0, 0), "b": Vector2(2, 2)}
	var b2 := Geo.with_handle(box, 2, Vector2(3, 4))
	check(b2.a.is_equal_approx(Vector2(0, 0)) and b2.b.is_equal_approx(Vector2(3, 4)), "dragging a box corner keeps the opposite corner")
	var circle := {"type": "circle", "center": Vector2(1, 1), "radius": 1.0}
	check(is_equal_approx(Geo.with_handle(circle, 1, Vector2(4, 1)).radius, 3.0), "dragging the circle handle sets the radius")
	var moved := Geo.moved({"type": "line", "a": Vector2(0, 0), "b": Vector2(1, 0)}, Vector2(2, 3))
	check(moved.a.is_equal_approx(Vector2(2, 3)) and moved.b.is_equal_approx(Vector2(3, 3)), "moving a line shifts both ends")
	var arc := Geo.arc_from_three_points(Vector2(1, 0), Vector2(-1, 0), Vector2(0, 1))
	var arc2 := Geo.with_handle(arc, 2, Vector2(0, 2))
	var pts := Geo.shape_points(arc2)
	check(pts[0].is_equal_approx(Vector2(1, 0)) and pts[pts.size() / 2].is_equal_approx(Vector2(0, 2)), "dragging the arc's middle reshapes it")


func _test_selection() -> void:
	var c := DesignCanvas.new()
	c.project.shapes.append({"type": "line", "a": Vector2(0, 0), "b": Vector2(1, 0)})
	c.project.shapes.append({"type": "line", "a": Vector2(0, 1), "b": Vector2(1, 1)})
	c.select_all()
	check(c.selection.size() == 2, "select all")
	c.delete_selected()
	check(c.project.shapes.is_empty(), "delete removes every selected shape")
	c.undo()
	check(c.project.shapes.size() == 2, "undo brings them back")
	c.tool = "line"
	c.cancel()
	check(c.tool == "select", "Esc returns to the cutter")
	c.free()


func _test_box_select() -> void:
	var c := DesignCanvas.new()
	c.project.shapes.append({"type": "line", "a": Vector2(1, 1), "b": Vector2(2, 1)})
	c.project.shapes.append({"type": "line", "a": Vector2(1, 3), "b": Vector2(6, 3)})
	# Window, dragged left to right: only the short line is fully inside.
	c._select_press(c.to_screen(Vector2(0.5, 3.5)), false)
	c._select_drag(c.to_screen(Vector2(3, 0.5)))
	c._select_release()
	check(c.selection == [0], "window select takes only shapes fully inside")
	# Crossing, dragged right to left: both lines touch the box.
	c._select_press(c.to_screen(Vector2(3, 3.5)), false)
	c._select_drag(c.to_screen(Vector2(0.5, 0.5)))
	c._select_release()
	check(c.selection.size() == 2, "crossing select takes shapes that touch")
	c.free()
