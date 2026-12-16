extends SceneTree
## Run: godot --headless --path . --script res://tests/test_transform.gd

const Xf = preload("res://scripts/modify/transform.gd")
var failures := 0


func check(cond: bool, label: String) -> void:
	if cond:
		print("  ok  ", label)
	else:
		failures += 1
		printerr("  FAIL ", label)


func near(a: Vector2, b: Vector2) -> bool:
	return a.distance_to(b) < 1e-4


func _init() -> void:
	# mirror line across y axis
	var ln := {"type": "line", "a": Vector2(1, 1), "b": Vector2(3, 2)}
	var m := Xf.mirror(ln, Vector2(0, 0), Vector2(0, 5))
	check(m.size() == 1 and near(m[0].a, Vector2(-1, 1)) and near(m[0].b, Vector2(-3, 2)), "mirror line")
	check(ln.a == Vector2(1, 1), "mirror does not mutate")

	# mirror arc across diagonal line: endpoints match reflected originals
	var arc := {"type": "arc", "center": Vector2(1, 0), "radius": 2.0, "start": 0.3, "sweep": 1.2}
	var p0 := Vector2(0, 1)
	var p1 := Vector2(3, 2)
	var ma := Xf.mirror(arc, p0, p1)
	var e0 := Geo.shape_points(arc)
	var e1 := Geo.shape_points(ma[0])
	var d := (p1 - p0).normalized()
	var refl := func(p: Vector2) -> Vector2:
		var v := p - p0
		return p0 + d * v.dot(d) * 2.0 - v
	check(near(e1[0], refl.call(e0[0])), "mirrored arc start point")
	check(near(e1[e1.size() - 1], refl.call(e0[e0.size() - 1])), "mirrored arc end point")
	check(ma[0].sweep < 0.0, "mirrored arc sweep reversed")

	# mirror box
	var bx := {"type": "box", "a": Vector2(0, 0), "b": Vector2(2, 1)}
	check(Xf.mirror(bx, Vector2(0, 0), Vector2(1, 0))[0].type == "box", "box mirror axis-aligned stays box")
	var mb := Xf.mirror(bx, Vector2(0, 0), Vector2(1, 1))
	check(mb.size() == 4 and mb[0].type == "line", "box mirror diagonal gives 4 lines")
	var mc := Xf.mirror({"type": "circle", "center": Vector2(1, 2), "radius": 1.0}, Vector2(0, 0), Vector2(1, 0))
	check(near(mc[0].center, Vector2(1, -2)), "mirror circle")

	# rotate
	var r := Xf.rotate(ln, Vector2.ZERO, PI / 2)
	check(near(r[0].a, Vector2(-1, 1)), "rotate line 90")
	check(Xf.rotate(bx, Vector2.ZERO, PI / 2)[0].type == "box", "box rotate 90 stays box")
	check(Xf.rotate(bx, Vector2.ZERO, 0.3).size() == 4, "box rotate 0.3 gives lines")
	var ra := Xf.rotate(arc, Vector2.ZERO, 0.5)
	check(absf(ra[0].start - 0.8) < 1e-6 and ra[0].sweep == 1.2, "rotate arc")

	# rect array
	var shapes: Array[Dictionary] = [ln]
	var ra2 := Xf.rect_array(shapes, 3, 2, 10.0, 5.0)
	check(ra2.size() == 5, "rect array count excludes original")
	check(near(ra2[0].a, Vector2(11, 1)) and near(ra2[ra2.size() - 1].a, Vector2(21, 6)), "rect array positions")

	# polar array
	var pt := {"type": "circle", "center": Vector2(2, 0), "radius": 0.5}
	var ps: Array[Dictionary] = [pt]
	var pa := Xf.polar_array(ps, Vector2.ZERO, 4)
	check(pa.size() == 3, "polar count")
	check(near(pa[0].center, Vector2(0, 2)) and near(pa[1].center, Vector2(-2, 0)), "polar positions full circle")
	var pb := Xf.polar_array(ps, Vector2.ZERO, 3, PI)
	check(pb.size() == 2 and near(pb[0].center, Vector2(0, 2)) and near(pb[1].center, Vector2(-2, 0)), "polar partial arc spacing")

	# offset
	var ol := Xf.offset(ln, 1.0, Vector2(0, 10))
	check(ol.size() == 1 and absf(Geo.dist_point_segment(ol[0].a, ln.a, ln.b) - 1.0) < 1e-4 and ol[0].a.y > ln.a.y, "offset line toward side")
	var oc := {"type": "circle", "center": Vector2.ZERO, "radius": 2.0}
	check(Xf.offset(oc, 0.5, Vector2(5, 0))[0].radius == 2.5, "offset circle out")
	check(Xf.offset(oc, 0.5, Vector2.ZERO)[0].radius == 1.5, "offset circle in")
	check(Xf.offset(oc, 2.0, Vector2.ZERO).is_empty(), "offset circle collapse")
	check(Xf.offset(arc, 0.5, Vector2(1, 0))[0].radius == 1.5, "offset arc in")
	var bo := Xf.offset(bx, 0.25, Vector2(1, 0.5))[0]
	check(near(bo.a, Vector2(0.25, 0.25)) and near(bo.b, Vector2(1.75, 0.75)), "box offset inward")
	var bo2 := Xf.offset(bx, 0.25, Vector2(5, 5))[0]
	check(near(bo2.a, Vector2(-0.25, -0.25)) and near(bo2.b, Vector2(2.25, 1.25)), "box offset outward")
	check(Xf.offset(bx, 1.0, Vector2(1, 0.5)).is_empty(), "box offset collapse")

	print("FAILED: %d" % failures if failures else "All tests passed.")
	quit(1 if failures else 0)
