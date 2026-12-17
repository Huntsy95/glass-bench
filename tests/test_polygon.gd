extends SceneTree
## Headless checks for the POLYGON tool. Run with:
##   godot --headless --path . --script res://tests/test_polygon.gd

const Poly := preload("res://scripts/polygon.gd")
const Commands := preload("res://scripts/commands.gd")
var failures := 0


func check(cond: bool, label: String) -> void:
	if cond:
		print("  ok  ", label)
	else:
		failures += 1
		printerr("  FAIL ", label)


func _init() -> void:
	_test_math()
	_test_canvas_clicks()
	_test_typed()
	_test_edge_tool()
	_test_variants()
	_test_pieces_undo_save()
	await _test_command_line()
	print("FAILED: %d" % failures if failures else "All tests passed.")
	quit(1 if failures else 0)


func _canvas() -> DesignCanvas:
	var c := DesignCanvas.new()
	c.grid_mode = "off"
	c.snap_enabled = false
	c.project.width_in = 8.0
	c.project.height_in = 8.0
	return c


func _key(code: int, uni := 0) -> InputEventKey:
	var e := InputEventKey.new()
	e.keycode = code
	e.unicode = uni
	e.pressed = true
	return e


func _type(c: DesignCanvas, t: String) -> void:
	c.set_input_buffer(t)
	c.commit_input()


func _verts(c: DesignCanvas) -> Array:
	var out: Array = []
	for s in c.project.shapes:
		out.append(s.a)
	return out


func _near(list: Array, p: Vector2) -> bool:
	for q in list:
		if Vector2(q).distance_to(p) < 1e-4:
			return true
	return false


func _test_math() -> void:
	check(Poly.clamp_sides(2) == 3 and Poly.clamp_sides(100) == 64 and Poly.clamp_sides(5.4) == 5, "sides clamp to 3-64")
	var c := Vector2(1, 2)
	var ins := Poly.points(c, 2.0, 6, 0.0, true)
	check(ins.size() == 6, "hexagon has 6 vertices")
	check(Array(ins).all(func(p: Vector2) -> bool: return absf(p.distance_to(c) - 2.0) < 1e-5), "inscribed: vertices on the circle")
	check(ins[0].is_equal_approx(c + Vector2(2, 0)), "inscribed: rot 0 puts the first vertex at +X")
	var cir := Poly.points(c, 2.0, 6, 0.0, false)
	var R := 2.0 / cos(PI / 6.0)
	check(Array(cir).all(func(p: Vector2) -> bool: return absf(p.distance_to(c) - R) < 1e-5), "circumscribed: vertices at r / cos(pi/n)")
	var mid := (cir[0] + cir[1]) * 0.5
	check(mid.is_equal_approx(c + Vector2(2, 0)), "circumscribed: first edge midpoint on the circle at rot")
	for i in 6:
		var m := (cir[i] + cir[(i + 1) % 6]) * 0.5
		check(absf(m.distance_to(c) - 2.0) < 1e-5, "circumscribed: edge %d midpoint touches the circle" % i)
	# rotation from the cursor
	var cur := c + Vector2.from_angle(deg_to_rad(30)) * 3.0
	var fc := Poly.from_cursor(c, cur, 5, true)
	check(fc[0].is_equal_approx(cur), "inscribed: a vertex is under the cursor")
	var fcc := Poly.from_cursor(c, cur, 4, false)
	check(((fcc[0] + fcc[1]) * 0.5).is_equal_approx(cur), "circumscribed: an edge midpoint is under the cursor")
	# typed radius: flat bottom edge
	for n in [3, 4, 5, 6, 8]:
		for inscribed in [true, false]:
			var tp := Poly.points(Vector2.ZERO, 1.0, n, Poly.typed_rot(n, inscribed), inscribed)
			var lowest := 1e9
			for p in tp:
				lowest = minf(lowest, p.y)
			var on_bottom := 0
			for p in tp:
				if absf(p.y - lowest) < 1e-5:
					on_bottom += 1
			check(on_bottom == 2, "typed rot: %d-gon %s has a flat bottom" % [n, "ins" if inscribed else "circ"])
	# edge
	var e := Poly.edge_points(Vector2(0, 0), Vector2(2, 0), 4)
	check(e.size() == 4 and e[0] == Vector2(0, 0) and e[1] == Vector2(2, 0), "edge: starts with the picked edge")
	check(e[2].is_equal_approx(Vector2(2, 2)) and e[3].is_equal_approx(Vector2(0, 2)), "edge: square grows to the left (CCW)")
	var t := Poly.edge_points(Vector2(0, 0), Vector2(1, 0), 3)
	check(t[2].is_equal_approx(Vector2(0.5, sqrt(3.0) / 2.0)), "edge: triangle apex")
	check(Poly.edge_points(Vector2.ONE, Vector2.ONE, 5).is_empty(), "edge: zero length gives nothing")
	check(Poly.to_lines(ins).size() == 6 and Poly.to_lines(ins)[5].b == ins[0], "to_lines closes the loop")


func _test_canvas_clicks() -> void:
	var c := _canvas()
	c.set_tool("polygon")
	check(c.polygon_stage() == "sides", "starts at the sides prompt")
	c.set_polygon_sides(1)
	check(c.polygon_sides == 3 and c.polygon_stage() == "center", "sides clamp to 3 and move on")
	c.set_polygon_sides(200)
	check(c.polygon_sides == 64, "sides clamp to 64")
	c.set_polygon_sides(6)
	c.click_at(Vector2(4, 4), false, true)
	check(c.polygon_stage() == "mode", "center click asks I/C")
	check(c.polygon_option("C") and c.polygon_stage() == "radius" and not c.polygon_inscribed, "C picks circumscribed")
	c.hover_at(Vector2(6, 4))
	check(c.polygon_preview().size() == 6, "live preview follows the cursor")
	c.click_at(Vector2(6, 4), false, true)
	check(c.project.shapes.size() == 6 and c.project.shapes.all(func(s: Dictionary) -> bool: return s.type == "line"), "click makes 6 lines")
	var m0: Vector2 = (c.project.shapes[0].a + c.project.shapes[0].b) * 0.5
	check(m0.is_equal_approx(Vector2(6, 4)), "circumscribed: edge midpoint at the click")
	check(c.polygon_stage() == "center" and c.polygon_sides == 6 and not c.polygon_inscribed, "tool stays on, sides and mode remembered")
	# click at the mode prompt accepts the remembered mode
	c.project.shapes.clear()
	c.polygon_option("i")
	c.click_at(Vector2(4, 4), false, true)
	c.click_at(Vector2(4, 6), false, true)
	check(c.project.shapes.size() == 6 and _near(_verts(c), Vector2(4, 6)), "inscribed: vertex at the click")
	# keyboard letters (command line off) and Enter accepts
	c.set_tool("polygon")
	check(c.wants_key(_key(KEY_ENTER)), "Enter wanted at the sides prompt")
	c.handle_key(_key(KEY_ENTER))
	check(c.polygon_stage() == "center", "empty Enter keeps the sides")
	check(c.wants_key(_key(KEY_E, "e".unicode_at(0))), "E wanted at the center prompt")
	c.handle_key(_key(KEY_E, "e".unicode_at(0)))
	check(c.polygon_stage() == "edge", "E switches to Edge")
	check(not c.wants_key(_key(KEY_C, "c".unicode_at(0))), "C not swallowed in Edge mode")
	c.set_tool("line")
	check(not c.wants_key(_key(KEY_C, "c".unicode_at(0))), "letters not taken by other tools")
	# ortho from the center
	c.set_tool("polygon")
	c.ortho = true
	c.set_polygon_sides(4)
	c.click_at(Vector2(4, 4), false, true)
	c.polygon_option("i")
	c.hover_at(Vector2(6, 4.3))
	var pv := c.polygon_preview()
	check(pv.size() == 4 and pv[0].is_equal_approx(Vector2(6, 4)), "ortho locks the radius direction")
	c.ortho = false
	c.free()


func _test_typed() -> void:
	var c := _canvas()
	c.set_tool("polygon")
	_type(c, "5")
	check(c.polygon_sides == 5 and c.polygon_stage() == "center", "typed sides")
	_type(c, "4,4")
	check(c.polygon_stage() == "mode", "typed center")
	_type(c, "i")
	check(c.polygon_inscribed and c.polygon_stage() == "radius", "typed I")
	_type(c, "1+1/2")
	check(c.project.shapes.size() == 5, "typed radius makes 5 lines")
	check(_verts(c).all(func(p: Vector2) -> bool: return absf(p.distance_to(Vector2(4, 4)) - 1.5) < 1e-5), "typed radius with math")
	c.project.shapes.clear()
	_type(c, "4,4")
	_type(c, "c")
	_type(c, "@2<90")
	check(c.project.shapes.size() == 5, "typed polar point as radius")
	var mids := c.project.shapes.map(func(s: Dictionary) -> Vector2: return (s.a + s.b) * 0.5)
	check(_near(mids, Vector2(4, 6)), "typed point sets the rotation (edge midpoint at @2<90)")
	c.free()


func _test_edge_tool() -> void:
	var c := _canvas()
	c.set_tool("polygon")
	_type(c, "4")
	check(c.polygon_option("E") and c.polygon_stage() == "edge", "E option")
	c.click_at(Vector2(1, 1), false, true)
	c.hover_at(Vector2(3, 1))
	check(c.polygon_preview().size() == 4, "edge preview")
	c.click_at(Vector2(3, 1), false, true)
	check(c.project.shapes.size() == 4 and _near(_verts(c), Vector2(3, 3)) and _near(_verts(c), Vector2(1, 3)), "edge square")
	c.free()


## Ribbon variants: circumscribed, by edge (stays in edge mode), star.
func _test_variants() -> void:
	var c := _canvas()
	c.set_tool("polygon_c")
	check(c.tool == "polygon" and not c.polygon_inscribed and c.polygon_variant() == "polygon_c", "polygon_c variant is the polygon tool, circumscribed")
	c.set_tool("polygon_e")
	check(c.polygon_stage() == "edge" and c.polygon_variant() == "polygon_e", "edge variant starts at the edge prompt")
	c.polygon_sides = 4
	c.click_at(Vector2(1, 1), false, true)
	c.click_at(Vector2(3, 1), false, true)
	check(c.project.shapes.size() == 4 and c.polygon_stage() == "edge", "edge variant: square drawn, still in edge mode")
	check(not c.has_pending_input(), "Esc at the edge prompt puts the tool down")
	c.project.shapes.clear()
	c.set_tool("polygon_star")
	c.polygon_sides = 5
	c.set_star_inner(0.4)
	c.click_at(Vector2(4, 4), false, true)
	check(c.polygon_stage() == "radius", "star skips the inscribed/circumscribed question")
	c.hover_at(Vector2(4, 7))
	check(c.polygon_preview().size() == 10, "star preview has 10 corners")
	c.click_at(Vector2(4, 7), false, true)
	var v := _verts(c)
	check(c.project.shapes.size() == 10 and _near(v, Vector2(4, 7)), "a 5-point star, tip under the cursor")
	var inner := 0
	for q in v:
		if absf(Vector2(q).distance_to(Vector2(4, 4)) - 1.2) < 1e-3:
			inner += 1
	check(inner == 5, "valleys at 40% of the radius (%d)" % inner)
	c.project.shapes.clear()
	c.set_tool("polygon_star")
	c.click_at(Vector2(4, 4), false, true)
	_type(c, "2")
	check(c.project.shapes.size() == 10 and _near(_verts(c), Vector2(4, 6)), "typed star radius: first tip straight up")
	c.set_tool("polygon")
	check(c.polygon_inscribed and not c.polygon_star and c.polygon_variant() == "polygon", "plain polygon is inscribed again")
	check(Poly.star_points(Vector2.ZERO, 1.0, 0.5, 6, 0.0).size() == 12, "star_points: 2n corners")
	c.free()


func _test_pieces_undo_save() -> void:
	var c := _canvas()
	c.set_tool("polygon")
	_type(c, "6")
	_type(c, "4,4")
	_type(c, "i")
	_type(c, "2")
	c.refresh_pieces()
	# Panel shape auto: a hexagon floating in the panel is a hexagon panel (the region around it is
	# background, not a piece). With the border as a cut (rectangle) it is 2 pieces.
	check(c.pieces.size() == 1, "hexagon inside the panel is a 1 piece hexagon panel (%d)" % c.pieces.size())
	c.project.panel_shape = "rectangle"
	c.refresh_pieces()
	check(c.pieces.size() == 2, "hexagon inside a rectangle-bordered panel gives 2 pieces (%d)" % c.pieces.size())
	c.project.panel_shape = "auto"
	c.refresh_pieces()
	var areas: Array = c.pieces.map(func(p: Dictionary) -> float: return p.area)
	var hex := 1.5 * sqrt(3.0) * 4.0
	check(areas.any(func(a: float) -> bool: return absf(a - hex) < 1e-3), "hexagon piece area")
	c.undo()
	check(c.project.shapes.is_empty(), "polygon is one undo step")
	c.redo()
	check(c.project.shapes.size() == 6, "redo brings it back")
	var path := "user://test_polygon.glassbench"
	check(c.project.save_to(path) == OK, "save")
	var q := ProjectData.load_from(path)
	check(q != null and q.shapes.size() == 6, "load keeps 6 lines")
	if q:
		var ok := true
		for i in 6:
			ok = ok and q.shapes[i].type == "line" and (q.shapes[i].a as Vector2).is_equal_approx(c.project.shapes[i].a) and (q.shapes[i].b as Vector2).is_equal_approx(c.project.shapes[i].b)
		check(ok, "roundtrip keeps every vertex")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	c.free()


func _cmd(m: Node, text: String) -> void:
	for ch in text:
		var u := ch.unicode_at(0)
		m._unhandled_key_input(_key(u if ch != " " else KEY_SPACE, u))
	m._unhandled_key_input(_key(KEY_ENTER))


func _test_command_line() -> void:
	check(Commands.resolve("POLYGON")["cmd"] == "polygon" and Commands.resolve("pol")["cmd"] == "polygon", "POLYGON / POL aliases")
	var m: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(m)
	for i in 10:
		await process_frame
	var was: String = m._load_setting("cmdline", "true")
	m.set_cmdline(true)
	m.canvas.project.shapes.clear()
	m.canvas.snap_enabled = false
	m.canvas.grid_mode = "off"
	_cmd(m, "pol")
	check(m.canvas.tool == "polygon", "POL starts the tool")
	_cmd(m, "8")
	check(m.canvas.polygon_sides == 8, "sides typed on the command line")
	_cmd(m, "4,4")
	_cmd(m, "c")
	check(m.canvas.tool == "polygon" and not m.canvas.polygon_inscribed, "C on the command line is the option, not CIRCLE")
	_cmd(m, "2")
	check(m.canvas.project.shapes.size() == 8, "command line polygon makes 8 lines")
	m.canvas.undo()
	check(m.canvas.project.shapes.is_empty(), "undo from the app")
	check(m.CONTROLS_TEXT.contains("POLYGON") and m.CONTROLS_TEXT.contains("N polygon"), "controls list mentions polygon")
	var kb := load("res://scripts/ui/keyboard_overlay.gd")
	check(kb.BINDINGS.any(func(b: Dictionary) -> bool: return b.key == "N" and b.set == "keys"), "F1 overlay has N polygon")
	m.set_cmdline(was == "true")
	m.queue_free()
	await process_frame
