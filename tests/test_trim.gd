extends SceneTree
## Run: godot --headless --path . --script res://tests/test_trim.gd

const Trim = preload("res://scripts/modify/trim.gd")

var failures := 0


func _init() -> void:
	_test_line_middle()
	_test_line_end()
	_test_no_hit()
	_test_circle()
	_test_arc_split()
	_test_box()
	_test_extend()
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


func _test_line_middle() -> void:
	var shapes: Array[Dictionary] = [_ln(Vector2(0, 0), Vector2(10, 0)),
		_ln(Vector2(3, -1), Vector2(3, 1)), _ln(Vector2(7, -1), Vector2(7, 1))]
	var r := Trim.trim(shapes, 0, Vector2(5, 0))
	check(r.size() == 2, "middle trim gives 2 pieces")
	check(r[0].b.is_equal_approx(Vector2(3, 0)) and r[1].a.is_equal_approx(Vector2(7, 0)), "middle trim endpoints")


func _test_line_end() -> void:
	var shapes: Array[Dictionary] = [_ln(Vector2(0, 0), Vector2(10, 0)), _ln(Vector2(3, -1), Vector2(3, 1))]
	var r := Trim.trim(shapes, 0, Vector2(9, 0))
	check(r.size() == 1 and r[0].a.is_equal_approx(Vector2(0, 0)) and r[0].b.is_equal_approx(Vector2(3, 0)), "end trim keeps near piece")


func _test_no_hit() -> void:
	var shapes: Array[Dictionary] = [_ln(Vector2(0, 0), Vector2(10, 0)), _ln(Vector2(30, -1), Vector2(30, 1))]
	var r := Trim.trim(shapes, 0, Vector2(5, 0))
	check(r.size() == 1 and r[0] == shapes[0], "no intersection returns unchanged")


func _test_circle() -> void:
	var shapes: Array[Dictionary] = [{"type": "circle", "center": Vector2(0, 0), "radius": 2.0},
		_ln(Vector2(-5, 0), Vector2(5, 0))]
	var r := Trim.trim(shapes, 0, Vector2(0, -2))
	check(r.size() == 1 and r[0].type == "arc", "circle trim gives one arc")
	var sw: float = r[0].sweep
	check(absf(sw - PI) < 1e-6, "arc sweep is PI")
	var mid: Vector2 = r[0].center + Vector2.from_angle(float(r[0].start) + sw * 0.5) * 2.0
	check(mid.y > 1.9, "remaining arc is the top half")
	var one := Trim.split_at(shapes[0], PackedVector2Array([Vector2(2, 0)]))
	check(one.size() == 1 and one[0].type == "circle", "circle with one point unchanged")


func _test_arc_split() -> void:
	var arc := {"type": "arc", "center": Vector2.ZERO, "radius": 2.0, "start": 0.0, "sweep": PI}
	var r := Trim.split_at(arc, PackedVector2Array([Vector2(0, 2)]))
	check(r.size() == 2, "arc split in 2")
	check(absf(float(r[0].sweep) - PI * 0.5) < 1e-6 and absf(float(r[1].start) - PI * 0.5) < 1e-6, "arc pieces angles")
	var shapes: Array[Dictionary] = [arc, _ln(Vector2(0, 0), Vector2(0, 5))]
	var t := Trim.trim(shapes, 0, Vector2(2, 0))
	check(t.size() == 1 and absf(float(t[0].start) - PI * 0.5) < 1e-6, "arc trim keeps far half")


func _test_box() -> void:
	var box := {"type": "box", "a": Vector2(0, 0), "b": Vector2(4, 4)}
	check(Trim.box_to_lines(box).size() == 4, "box_to_lines")
	check(Trim.split_at(box, PackedVector2Array([Vector2(2, 0)])).size() == 5, "box split adds a piece")
	var shapes: Array[Dictionary] = [box, _ln(Vector2(1, -1), Vector2(1, 5)), _ln(Vector2(3, -1), Vector2(3, 5))]
	var r := Trim.trim(shapes, 0, Vector2(2, 0))
	# bottom side loses its middle: 3 other sides + 2 bottom stubs
	check(r.size() == 5, "box trim yields 5 lines")
	var lines: Array[Dictionary] = [_ln(Vector2(0, 0), Vector2(4, 0))]
	check(Trim.trim(shapes, 0, Vector2(2, 0)).all(func(x): return x.type == "line"), "box trim all lines")
	lines.clear()


func _test_extend() -> void:
	var shapes: Array[Dictionary] = [_ln(Vector2(0, 0), Vector2(1, 0)),
		{"type": "circle", "center": Vector2(5, 0), "radius": 2.0}]
	var e := Trim.extend(shapes, 0, Vector2(0.9, 0))
	check(e.b.is_equal_approx(Vector2(3, 0)) and e.a == Vector2(0, 0), "extend to circle")
	var e2 := Trim.extend(shapes, 0, Vector2(0, 0))
	check(e2 == shapes[0], "extend away from circle unchanged")
