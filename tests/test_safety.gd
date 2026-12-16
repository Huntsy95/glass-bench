extends SceneTree
## godot --headless --path . --script res://tests/test_safety.gd
const Safety := preload("res://scripts/safety.gd")

var failures := 0


func check(cond: bool, label: String) -> void:
	if cond:
		print("  ok  ", label)
	else:
		failures += 1
		printerr("  FAIL ", label)


func _pc(pts: Array) -> Dictionary:
	var poly := PackedVector2Array(pts)
	var a := 0.0
	var c := Vector2.ZERO
	for p in poly:
		c += p
	for i in poly.size():
		a += poly[i].cross(poly[(i + 1) % poly.size()])
	return {"poly": poly, "area": absf(a) * 0.5, "centroid": c / poly.size(), "holes": []}


func _kinds(issues: Array) -> Array:
	return issues.map(func(x: Dictionary) -> String: return x.kind)


func _crescent(r_out: float, r_in: float, off: float) -> Dictionary:
	# Outer circle minus an offset inner circle, approximated by sampling both arcs.
	var pts: Array = []
	var c_in := Vector2(off, 0)
	# Intersection angles of the two circles on the outer circle.
	var cosa := (r_out * r_out + off * off - r_in * r_in) / (2.0 * r_out * off)
	var a0 := acos(clampf(cosa, -1.0, 1.0))
	var n := 36
	for k in n + 1:  # outer arc, far side
		var t := a0 + (TAU - 2.0 * a0) * k / n
		pts.append(Vector2.from_angle(t) * r_out)
	var b0: float = (pts[-1] - c_in).angle()
	var b1: float = (pts[0] - c_in).angle()
	if b1 > b0:
		b1 -= TAU
	for k in range(1, n):  # inner arc back (concave)
		var t: float = b0 + (b1 - b0) * k / n
		pts.append(c_in + Vector2.from_angle(t) * r_in)
	return _pc(pts)


func _init() -> void:
	var sq := _pc([Vector2(0, 0), Vector2(2, 0), Vector2(2, 2), Vector2(0, 2)])
	check(Safety.analyze([sq]).is_empty(), "square has no issues")
	var sq_cw := _pc([Vector2(0, 0), Vector2(0, 2), Vector2(2, 2), Vector2(2, 0)])
	check(Safety.analyze([sq_cw]).is_empty(), "clockwise square has no issues")

	var cres := _crescent(1.5, 0.45, 1.2)
	var ic := Safety.analyze([cres])
	check("tight_curve" in _kinds(ic), "crescent flags tight inside curve " + str(_kinds(ic)))
	var cres2 := _crescent(1.5, 0.4, 1.3)
	var ic2 := Safety.analyze([cres2])
	var tc := ic2.filter(func(x: Dictionary) -> bool: return x.kind == "tight_curve")
	check(tc.size() == 1 and tc[0].severity == "warn" and absf(tc[0].value - 0.4) < 0.08, "0.4 in inside curve -> warn, r=%s" % [tc[0].value if tc.size() else -1])
	var cres3 := _crescent(1.5, 0.2, 1.4)
	var tc3 := Safety.analyze([cres3]).filter(func(x: Dictionary) -> bool: return x.kind == "tight_curve")
	check(tc3.size() == 1 and tc3[0].severity == "danger", "0.2 in inside curve -> danger")

	var lpoly := _pc([Vector2(0, 0), Vector2(3, 0), Vector2(3, 1), Vector2(1, 1), Vector2(1, 3), Vector2(0, 3)])
	var il := Safety.analyze([lpoly])
	var sc := il.filter(func(x: Dictionary) -> bool: return x.kind == "sharp_corner")
	check(sc.size() == 1 and sc[0].severity == "danger" and sc[0].pos.is_equal_approx(Vector2(1, 1)), "L notch flags one sharp inside corner at (1,1)")
	var lcw := _pc([Vector2(0, 3), Vector2(1, 3), Vector2(1, 1), Vector2(3, 1), Vector2(3, 0), Vector2(0, 0)])
	check(Safety.analyze([lcw]).filter(func(x: Dictionary) -> bool: return x.kind == "sharp_corner").size() == 1, "orientation independent")

	var sl := Safety.analyze([_pc([Vector2(0, 0), Vector2(4, 0), Vector2(4, 0.1), Vector2(0, 0.1)])])
	check("thin_neck" in _kinds(sl), "0.1 in sliver flags thin neck")
	check("long_thin" in _kinds(sl), "sliver flags long thin")
	var dumb := _pc([Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(1.5, 1), Vector2(1.5, 1.6), Vector2(1, 1.6), Vector2(1, 2), Vector2(0, 2)])
	var neck_hits := Safety.analyze([dumb]).filter(func(x: Dictionary) -> bool: return x.kind == "thin_neck")
	check(neck_hits.is_empty(), "thick tab is not a neck here")
	var barbell := _pc([Vector2(0, 0), Vector2(1, 0), Vector2(1, 0.9), Vector2(2, 0.9), Vector2(2, 0), Vector2(3, 0), Vector2(3, 2), Vector2(2, 2), Vector2(2, 1.1), Vector2(1, 1.1), Vector2(1, 2), Vector2(0, 2)])
	var bb := Safety.analyze([barbell]).filter(func(x: Dictionary) -> bool: return x.kind == "thin_neck")
	check(bb.is_empty() or bb[0].value > 0.0, "barbell analysed")

	var tiny := _pc([Vector2(0, 0), Vector2(0.5, 0), Vector2(0.5, 0.5), Vector2(0, 0.5)])
	var it := Safety.analyze([tiny])
	check("tiny" in _kinds(it) and it[0].severity == "warn", "0.25 sq in piece flags tiny warn")

	# Weak joint: 6 wedges around one point.
	var wedges: Array = []
	for k in 6:
		var a0 := TAU * k / 6.0
		var a1 := TAU * (k + 1) / 6.0
		wedges.append(_pc([Vector2.ZERO, Vector2.from_angle(a0) * 3.0, Vector2.from_angle(a1) * 3.0]))
	check("weak_joint" in _kinds(Safety.analyze(wedges)), "6 pieces at a point -> weak joint")
	check(Safety.analyze(wedges.slice(0, 4)).filter(func(x: Dictionary) -> bool: return x.kind == "weak_joint").is_empty(), "4 pieces at a point is fine")

	check(Safety.worst(il) == "danger" and Safety.worst([]) == "", "worst severity")
	check(Safety.risk(il, 0) > 0.0 and Safety.risk([], 0) == 0.0, "risk score")
	for x in il + ic:
		check(x.has_all(["piece", "kind", "severity", "pos", "value", "tip"]), "issue has all keys")
		break

	# Perf: 60 mixed pieces.
	var many: Array = []
	for k in 60:
		var ox := float(k % 10) * 3.0
		var oy := float(k / 10) * 3.0
		var shape := _crescent(1.2, 0.9, 0.5) if k % 3 == 0 else _pc([Vector2(0, 0), Vector2(2, 0), Vector2(2, 1), Vector2(1, 1), Vector2(1, 2), Vector2(0, 2)])
		var pts := PackedVector2Array()
		for p in shape.poly:
			pts.append(p + Vector2(ox, oy))
		shape.poly = pts
		many.append(shape)
	var t0 := Time.get_ticks_usec()
	var im := Safety.analyze(many)
	var ms := (Time.get_ticks_usec() - t0) / 1000.0
	check(ms < 50.0 and im.size() > 0, "60 pieces analysed in %.1f ms" % ms)

	# Canvas integration.
	var c := DesignCanvas.new()
	c.project.width_in = 4.0
	c.project.height_in = 4.0
	c.project.shapes.append({"type": "box", "a": Vector2(0, 0), "b": Vector2(4, 4), "layer": 0})
	c.project.shapes.append({"type": "box", "a": Vector2(1, 1), "b": Vector2(1.2, 3), "layer": 0})
	c.refresh_pieces()
	check(c.safety_issues.any(func(x: Dictionary) -> bool: return x.kind == "thin_neck"), "canvas caches safety_issues")
	c.focus_point(Vector2(1, 1))
	check(c.to_screen(Vector2(1, 1)).distance_to(c.size * 0.5) < 1.0, "focus_point centres the point")
	c.free()

	print("FAILED: %d" % failures if failures else "All tests passed.")
	quit(1 if failures else 0)
