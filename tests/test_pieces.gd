extends SceneTree
## godot --headless --path . --script res://tests/test_pieces.gd

const Pieces = preload("res://scripts/pieces.gd")
var failures := 0


func check(cond: bool, label: String) -> void:
	if cond:
		print("  ok  ", label)
	else:
		failures += 1
		printerr("  FAIL ", label)


func ln(a: Vector2, b: Vector2) -> Dictionary:
	return {"type": "line", "a": a, "b": b}


func _init() -> void:
	var border := Rect2(0, 0, 4, 4)
	var none: Array[Dictionary] = []

	var diag: Array[Dictionary] = [ln(Vector2(0, 0), Vector2(4, 4))]
	var r := Pieces.find_pieces(diag, border)
	check(r.size() == 2, "diagonal -> 2 pieces")
	for p in r:
		check(absf(p.area - 8.0) < 1e-3, "diagonal piece area 8")

	var cross: Array[Dictionary] = [ln(Vector2(2, 0), Vector2(2, 4)), ln(Vector2(0, 2), Vector2(4, 2))]
	r = Pieces.find_pieces(cross, border)
	check(r.size() == 4, "cross -> 4 pieces")
	check(Pieces.piece_at(r, Vector2(1, 1)) != Pieces.piece_at(r, Vector2(3, 3)), "piece_at differs")
	check(Pieces.piece_at(r, Vector2(9, 9)) == -1, "piece_at outside = -1")

	var circ: Array[Dictionary] = [{"type": "circle", "center": Vector2(5, 5), "radius": 1.0}]
	r = Pieces.find_pieces(circ)
	check(r.size() == 1, "lone circle -> 1 piece")
	check(r.size() == 1 and absf(r[0].area - PI) < PI * 0.02, "circle area ~PI")

	var dang: Array[Dictionary] = [ln(Vector2(1, 1), Vector2(2, 2))]
	r = Pieces.find_pieces(dang, border)
	check(r.size() == 1, "dangling line adds no pieces")

	var tj: Array[Dictionary] = [ln(Vector2(0, 2), Vector2(2, 2)), ln(Vector2(2, 0), Vector2(2, 4))]
	r = Pieces.find_pieces(tj, border)
	check(r.size() == 3, "T junction -> 3 pieces")

	var nest: Array[Dictionary] = [{"type": "circle", "center": Vector2(2, 2), "radius": 1.0}]
	r = Pieces.find_pieces(nest, border)
	check(r.size() == 2, "circle in border -> 2 pieces")
	var total := 0.0
	for p in r:
		total += p.area
	check(absf(total - 16.0) < 0.2, "areas sum to 16")
	var i := Pieces.piece_at(r, Vector2(2, 2))
	check(i != -1 and r[i].area < 3.3, "piece_at center -> circle")

	var many: Array[Dictionary] = []
	for k in 100:
		many.append(ln(Vector2(0.04 * k, 0), Vector2(0.04 * k + 0.3, 4)))
		many.append({"type": "circle", "center": Vector2(0.04 * k, 2), "radius": 0.5})
	var t0 := Time.get_ticks_msec()
	r = Pieces.find_pieces(many, border)
	print("  200 shapes: ", r.size(), " pieces, ", Time.get_ticks_msec() - t0, " ms")
	check(r.size() > 10, "stress runs")

	print("FAILED: %d" % failures if failures else "All tests passed.")
	quit(1 if failures else 0)
