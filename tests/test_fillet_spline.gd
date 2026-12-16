extends SceneTree
## Run: godot --headless --path . --script res://tests/test_fillet_spline.gd

const Fillet = preload("res://scripts/modify/fillet.gd")
const Trans = preload("res://scripts/modify/transform.gd")
const Trim = preload("res://scripts/modify/trim.gd")
const Pieces = preload("res://scripts/pieces.gd")
const Spl = preload("res://scripts/spline.gd")

var failures := 0


func _init() -> void:
	_test_fillet()
	_test_fillet_box()
	_test_spline()
	_test_spline_ops()
	_test_pieces()
	print("FAILED: %d" % failures if failures else "All tests passed.")
	quit(1 if failures else 0)


func check(cond: bool, label: String) -> void:
	if cond:
		print("  ok  ", label)
	else:
		failures += 1
		printerr("  FAIL ", label)


func _ln(a: Vector2, b: Vector2) -> Dictionary:
	return {"type": "line", "a": a, "b": b}


func _ends(l: Dictionary, p: Vector2, q: Vector2) -> bool:
	return (l.a.is_equal_approx(p) and l.b.is_equal_approx(q)) or (l.a.is_equal_approx(q) and l.b.is_equal_approx(p))


func _test_fillet() -> void:
	var h := _ln(Vector2(0, 0), Vector2(10, 0))
	var v := _ln(Vector2(0, 0), Vector2(0, 10))
	var r := Fillet.fillet_lines(h, v, 1.0, Vector2(5, 0), Vector2(0, 5))
	check(r.ok, "fillet ok")
	check(r.arc.center.is_equal_approx(Vector2(1, 1)), "arc center (1,1)")
	var pts := Geo.shape_points(r.arc)
	var e0: Vector2 = pts[0]
	var e1: Vector2 = pts[pts.size() - 1]
	var ends := [e0, e1]
	check((e0.is_equal_approx(Vector2(1, 0)) and e1.is_equal_approx(Vector2(0, 1))) or (e1.is_equal_approx(Vector2(1, 0)) and e0.is_equal_approx(Vector2(0, 1))), "arc ends at tangent points")
	check(absf(r.arc.sweep) < PI + 1e-6 and absf(absf(r.arc.sweep) - PI * 0.5) < 1e-6, "arc sweeps 90 degrees")
	check(_ends(r.a, Vector2(10, 0), Vector2(1, 0)), "horizontal line trimmed to tangent")
	check(_ends(r.b, Vector2(0, 10), Vector2(0, 1)), "vertical line trimmed to tangent")
	# Sharp corner from lines that do not meet (extend) and ones that overlap (trim).
	var s := Fillet.fillet_lines(_ln(Vector2(2, 0), Vector2(10, 0)), _ln(Vector2(0, 3), Vector2(0, 10)), 0.0, Vector2(8, 0), Vector2(0, 8))
	check(s.ok and s.arc.is_empty(), "r=0 has no arc")
	check(_ends(s.a, Vector2(10, 0), Vector2(0, 0)) and _ends(s.b, Vector2(0, 10), Vector2(0, 0)), "r=0 extends both to the corner")
	var t := Fillet.fillet_lines(_ln(Vector2(-3, 0), Vector2(10, 0)), _ln(Vector2(0, -2), Vector2(0, 10)), 0.0, Vector2(8, 0), Vector2(0, 8))
	check(_ends(t.a, Vector2(10, 0), Vector2(0, 0)) and _ends(t.b, Vector2(0, 10), Vector2(0, 0)), "r=0 trims overshoot")
	check(not Fillet.fillet_lines(h, _ln(Vector2(0, 1), Vector2(10, 1)), 1.0, Vector2(5, 0), Vector2(5, 1)).ok, "parallel lines fail")
	check(not Fillet.fillet_lines(_ln(Vector2(0, 0), Vector2(0.5, 0)), v, 1.0, Vector2(0.4, 0), Vector2(0, 5)).ok, "radius too large fails")
	# Inside corner nearest clicks: other quadrant.
	var q := Fillet.fillet_lines(_ln(Vector2(-10, 0), Vector2(10, 0)), _ln(Vector2(0, -10), Vector2(0, 10)), 1.0, Vector2(-5, 0), Vector2(0, -5))
	check(q.arc.center.is_equal_approx(Vector2(-1, -1)), "fillet follows click quadrant")


func _test_fillet_box() -> void:
	var shapes: Array[Dictionary] = [{"type": "box", "a": Vector2(0, 0), "b": Vector2(4, 3), "layer": 2}]
	var p := Fillet.plan(shapes, 0, Vector2(2, 0), 0, Vector2(4, 1.5), 0.5)
	check(p.ok, "box corner fillet ok")
	check(p.remove == [0], "box removed")
	check(p.add.size() == 5, "2 untouched sides + 2 trimmed + arc")
	var arc: Dictionary = p.add.back()
	check(arc.type == "arc" and arc.center.is_equal_approx(Vector2(3.5, 0.5)), "box arc center")
	var all_layer := true
	for s in p.add:
		all_layer = all_layer and s.get("layer") == 2
	check(all_layer, "layer preserved")
	check(not Fillet.plan(shapes, 0, Vector2(2, 0), 0, Vector2(2.5, 0), 0.5).ok, "same side fails")


func _test_spline() -> void:
	var fit := [Vector2(0, 0), Vector2(2, 3), Vector2(5, 1), Vector2(8, 4)]
	var sp := {"type": "spline", "pts": fit}
	var poly := Geo.shape_points(sp)
	check(poly.size() == 3 * Spl.STEPS + 1, "24 samples per span")
	var hit := true
	for f in fit:
		var best := INF
		for q in poly:
			best = minf(best, q.distance_to(f))
		hit = hit and best < 1e-6
	check(hit, "spline passes through fit points")
	check(Geo.distance_to_shape(Vector2(5, 1), sp) < 1e-6, "distance_to_shape on fit point")
	check(Geo.handles(sp).size() == 4 and Geo.snap_points(sp).size() == 4, "handles and snaps are fit points")
	var w := Geo.with_handle(sp, 1, Vector2(2, 5))
	check(w.pts[1] == Vector2(2, 5) and sp.pts[1] == Vector2(2, 3), "with_handle edits a copy")
	check(Geo.moved(sp, Vector2(1, 1)).pts[0] == Vector2(1, 1), "moved")
	check(Geo.bounds(sp).has_point(Vector2(4, 2)), "bounds")
	check(Geo.touches_rect(sp, Rect2(4.5, 0, 1, 2)), "touches_rect")
	check(not Geo.touches_rect(sp, Rect2(20, 20, 1, 1)), "misses far rect")
	_roundtrip(sp)


func _roundtrip(sp: Dictionary) -> void:
	var js := JSON.stringify(ProjectData._shape_to_json(sp))
	var s2 := ProjectData._shape_from_json(JSON.parse_string(js))
	var ok: bool = s2.get("pts") is Array and s2.pts.size() == sp.pts.size()
	if ok:
		for i in sp.pts.size():
			ok = ok and s2.pts[i] is Vector2 and s2.pts[i].is_equal_approx(sp.pts[i])
	check(ok, "spline save/load roundtrip")


func _test_spline_ops() -> void:
	var sp := {"type": "spline", "pts": [Vector2(1, 0), Vector2(2, 2), Vector2(4, 1)]}
	var m := Trans.mirror(sp, Vector2(0, 0), Vector2(0, 1))
	check(m.size() == 1 and m[0].type == "spline" and m[0].pts[0].is_equal_approx(Vector2(-1, 0)), "mirror spline")
	var sc := Trans.scale(sp, Vector2.ZERO, 2.0)
	check(sc[0].pts[2].is_equal_approx(Vector2(8, 2)), "scale spline")
	var ro := Trans.rotate(sp, Vector2.ZERO, PI * 0.5)
	check(ro[0].pts[0].is_equal_approx(Vector2(0, 1)), "rotate spline")
	var o := Trans.offset({"type": "spline", "pts": [Vector2(0, 0), Vector2(5, 0), Vector2(10, 0)]}, 1.0, Vector2(5, 3))
	check(o.size() == 1 and o[0].pts[1].is_equal_approx(Vector2(5, 1)), "offset spline toward side point")
	var cutter := _ln(Vector2(5, -5), Vector2(5, 5))
	var line_sp := {"type": "spline", "pts": [Vector2(0, 0), Vector2(5, 0.0), Vector2(10, 0)]}
	var shapes: Array[Dictionary] = [{"type": "spline", "pts": [Vector2(0, 0), Vector2(3, 1), Vector2(6, 0), Vector2(10, 1)]}, cutter]
	var tr := Trim.trim(shapes, 0, Vector2(9, 1))
	check(tr.size() == 1 and tr[0].type == "spline", "trim removes the clicked spline part")
	check(tr.size() == 1 and Geo.bounds(tr[0]).end.x < 5.1, "kept part ends at cutter")
	var sp2 := Trim.split_at(line_sp, PackedVector2Array([Vector2(5, 0)]))
	check(sp2.size() == 2, "split_at gives 2 spline pieces")


func _test_pieces() -> void:
	var shapes: Array[Dictionary] = [
		{"type": "box", "a": Vector2(0, 0), "b": Vector2(10, 6)},
		{"type": "spline", "pts": [Vector2(5, -1), Vector2(6, 3), Vector2(5, 7)]}]
	var pcs := Pieces.find_pieces(shapes)
	check(pcs.size() == 2, "spline across a box makes 2 pieces (got %d)" % pcs.size())
