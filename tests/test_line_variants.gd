extends SceneTree
## Line variants (two-point, polyline, angle and length) and spline variants (fit points,
## control vertices). Every result is an ordinary line or spline shape. Run with:
##   godot --headless --path . --script res://tests/test_line_variants.gd

const Commands := preload("res://scripts/commands.gd")

var failures := 0


func _init() -> void:
	_two_point()
	_polyline()
	_angle_length()
	_spline_cv()
	_aliases()
	print("FAILED: %d" % failures if failures else "All tests passed.")
	quit(1 if failures else 0)


func check(cond: bool, label: String) -> void:
	if cond:
		print("  ok  ", label)
	else:
		failures += 1
		printerr("  FAIL ", label)


func _key(code: Key, ch := "") -> InputEventKey:
	var k := InputEventKey.new()
	k.pressed = true
	k.keycode = code
	if ch != "":
		k.unicode = ch.unicode_at(0)
	return k


func _type(c: DesignCanvas, text: String) -> void:
	for ch in text:
		c.handle_key(_key(KEY_NONE, ch))


func _enter(c: DesignCanvas) -> bool:
	return c.handle_key(_key(KEY_ENTER))


func _two_point() -> void:
	var c := DesignCanvas.new()
	c.set_tool("line")
	c.click_at(Vector2(0, 0), false, true)
	c.click_at(Vector2(3, 0), false, true)
	check(c.project.shapes.size() == 1 and c.project.shapes[0].type == "line", "two-point: one line")
	check(c._clicks.is_empty(), "two-point: the next click starts a new line (no chain)")
	c.click_at(Vector2(5, 5), false, true)
	c.click_at(Vector2(6, 5), false, true)
	check(c.project.shapes.size() == 2 and c.project.shapes[1].a == Vector2(5, 5), "two-point: second line starts where clicked")
	c.free()


func _polyline() -> void:
	var c := DesignCanvas.new()
	c.set_tool("polyline")
	for p in [Vector2(0, 0), Vector2(4, 0), Vector2(4, 3), Vector2(0, 3)]:
		c.click_at(p, false, true)
	check(c.project.shapes.size() == 3 and c.project.shapes.all(func(s: Dictionary) -> bool: return s.type == "line"), "polyline: 4 clicks give 3 line segments")
	check(c.project.shapes[1].a == Vector2(4, 0) and c.project.shapes[2].b == Vector2(0, 3), "polyline: segments chain end to start")
	check(c.wants_key(_key(KEY_ENTER)) and _enter(c) and c._clicks.is_empty() and c.tool == "polyline", "polyline: Enter ends the chain, tool stays on")
	c.click_at(Vector2(10, 10), false, true)
	check(c.project.shapes.size() == 3 and c._clicks.size() == 1, "polyline: after Enter a click starts a new chain")
	c.cancel()
	check(c._clicks.is_empty(), "polyline: Esc ends the chain too")
	c.free()


func _angle_length() -> void:
	var c := DesignCanvas.new()
	c.set_tool("line_al")
	check(c._tool_hint().contains("start point"), "angle+length: asks for the start")
	c.click_at(Vector2(1, 1), false, true)
	check(c._tool_hint().contains("angle"), "angle+length: then the angle")
	_type(c, "90")
	_enter(c)
	check(c._tool_hint().contains("length") and c.project.shapes.is_empty(), "angle+length: then the length")
	_type(c, "2*1.5")
	_enter(c)
	check(c.project.shapes.size() == 1 and c.project.shapes[0].type == "line", "angle+length: a line")
	var s: Dictionary = c.project.shapes[0]
	check(s.a == Vector2(1, 1) and s.b.is_equal_approx(Vector2(1, 4)), "angle+length: 90 deg, 3 in from the start (%s)" % s.b)
	check(c._clicks.size() == 1 and c._clicks[0].is_equal_approx(Vector2(1, 4)) and c._tool_hint().contains("angle"), "angle+length: chains, asks the angle again")
	_type(c, "0")
	_enter(c)
	c.click_at(Vector2(3.5, 9), false, true)  # a click sets the length along the ray (projection)
	check(c.project.shapes.size() == 2 and c.project.shapes[1].b.is_equal_approx(Vector2(3.5, 4)), "angle+length: a click gives the length along the angle")
	c.click_at(Vector2(3.5, 6), false, true)  # a click as the angle: toward the point
	check(c._line_ang != null and is_equal_approx(float(c._line_ang), 90.0), "angle+length: a click can give the angle")
	_enter(c)
	check(c._clicks.is_empty(), "angle+length: empty Enter ends the chain")
	c.set_tool("line_al")
	_type(c, "2,2")
	_enter(c)
	check(c._clicks.size() == 1 and c._clicks[0] == Vector2(2, 2), "angle+length: typed start point")
	c.free()


func _spline_cv() -> void:
	var c := DesignCanvas.new()
	var cv := [Vector2(0, 0), Vector2(2, 4), Vector2(5, -2), Vector2(8, 3)]
	c.set_tool("spline_cv")
	for p in cv:
		c.click_at(p, false, true)
	check(c.project.shapes.is_empty() and c._clicks.size() == 4, "spline CV: vertices collect")
	check(c.wants_key(_key(KEY_ENTER)) and _enter(c), "spline CV: Enter finishes")
	check(c.project.shapes.size() == 1 and c.project.shapes[0].type == "spline", "spline CV: an ordinary spline shape")
	var pts: Array = c.project.shapes[0].pts
	check(Vector2(pts[0]).is_equal_approx(cv[0]) and Vector2(pts[pts.size() - 1]).is_equal_approx(cv[3]), "spline CV: starts and ends on the end vertices")
	check(pts.size() > cv.size(), "spline CV: sampled fit points (%d)" % pts.size())
	var through_cv := false
	for p in pts:
		if Vector2(p).is_equal_approx(cv[1]) or Vector2(p).is_equal_approx(cv[2]):
			through_cv = true
	var maxy := -INF
	for p in pts:
		maxy = maxf(maxy, Vector2(p).y)
	check(not through_cv and maxy < 4.0 and maxy > 0.5, "spline CV: inner vertices pull the curve, it does not pass through them (max y %.2f)" % maxy)
	# Fit-point spline still passes through every click.
	c.set_tool("spline")
	for p in cv:
		c.click_at(p, false, true)
	c.finish_spline()
	var fit: Array = c.project.shapes[1].pts
	check(fit.size() == 4 and Vector2(fit[1]) == cv[1], "spline fit points: unchanged, through every click")
	# Two vertices: a straight spline; right-click path uses finish_spline too.
	c.set_tool("spline_cv")
	c.click_at(Vector2(0, 0), false, true)
	c.click_at(Vector2(1, 0), false, true)
	check(c.finish_spline() and c.project.shapes.size() == 3, "spline CV: two vertices finish")
	c.set_tool("spline_cv")
	c.click_at(Vector2(0, 0), false, true)
	check(not c.finish_spline() and c.project.shapes.size() == 3, "spline CV: one vertex adds nothing")
	check(DesignCanvas.cv_fit_points([Vector2(0, 0), Vector2(1, 1)]).size() == 2, "cv_fit_points with 2 vertices")
	c.free()


func _aliases() -> void:
	for pair in [["pline", "polyline"], ["pl", "polyline"], ["polyline", "polyline"], ["lineangle", "line_al"],
			["splinecv", "spline_cv"], ["cv", "spline_cv"], ["spline", "spline"], ["line", "line"],
			["box", "box"], ["rec", "box"], ["rectangle", "box"], ["rectang", "box"]]:
		check(Commands.resolve(pair[0])["cmd"] == pair[1], "command %s -> %s" % [pair[0].to_upper(), pair[1]])
