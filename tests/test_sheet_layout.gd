extends SceneTree
## godot --headless --path . --script res://tests/test_sheet_layout.gd

const Pieces = preload("res://scripts/pieces.gd")
var failures := 0


func check(cond: bool, label: String) -> void:
	if cond:
		print("  ok  ", label)
	else:
		failures += 1
		printerr("  FAIL ", label)


func sq(w: float, h := -1.0) -> PackedVector2Array:
	if h < 0.0:
		h = w
	return PackedVector2Array([Vector2(0, 0), Vector2(w, 0), Vector2(w, h), Vector2(0, h)])


func squares(n: int, w := 5.0) -> Dictionary:
	var items: Array = []
	for i in n:
		items.append({"index": i, "poly": SheetLayout.piece_shape(sq(w), 0.0)})
	return {"g": items}


func _init() -> void:
	var lay := SheetLayout.auto_layout(squares(4), Vector2(12, 12))
	check(lay.g.size() == 1, "4 squares of 5x5 fit one 12x12 sheet")
	check(lay.g[0].placements.size() == 4, "all 4 placed")
	check(SheetLayout.validate(lay.g[0], 0.25).overlaps.is_empty(), "4 squares: no overlaps")
	lay = SheetLayout.auto_layout(squares(5), Vector2(12, 12))
	check(lay.g.size() == 2, "5 squares need 2 sheets")

	var sh := SheetLayout.piece_shape(sq(6, 2), 90.0, 0.0)
	var bb := SheetLayout.bounds_of(sh)
	check(is_equal_approx(bb.size.x, 2.0) and is_equal_approx(bb.size.y, 6.0), "90 degree grain turns a 6x2 piece upright")
	var sh0 := SheetLayout.piece_shape(sq(6, 2), 0.0, 0.0)
	check(is_equal_approx(SheetLayout.bounds_of(sh0).size.x, 6.0), "0 degree grain keeps orientation")
	var sk := SheetLayout.piece_shape(sq(5), 0.0)
	check(is_equal_approx(SheetLayout.bounds_of(sk).size.x, 5.0 + SheetLayout.KERF), "kerf grows the shape by the full kerf")
	check(is_equal_approx(sh.size() and SheetLayout.bounds_of(sh).position.x, 0.0), "shape normalized to origin")

	# Random 30-piece design from a grid with a few random lines.
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var shapes: Array[Dictionary] = []
	for i in range(1, 6):
		shapes.append({"type": "line", "a": Vector2(i * 2.0, 0), "b": Vector2(i * 2.0, 12)})
		shapes.append({"type": "line", "a": Vector2(0, i * 2.0), "b": Vector2(12, i * 2.0)})
	var pcs := Pieces.find_pieces(shapes, Rect2(0, 0, 12, 12))
	check(pcs.size() >= 30, "grid design has >= 30 pieces (%d)" % pcs.size())
	var assigns: Array = []
	for i in pcs.size():
		assigns.append({"point": GlassAssign.interior_point(pcs[i].poly), "glass_id": "g%d" % rng.randi_range(0, 1), "grain_deg": [0.0, 90.0, 45.0][rng.randi_range(0, 2)]})
	var input := SheetLayout.group_pieces(pcs, assigns)
	var t0 := Time.get_ticks_msec()
	lay = SheetLayout.auto_layout(input, Vector2(12, 12))
	var ms := Time.get_ticks_msec() - t0
	var placed := 0
	var clean := true
	for gid in lay:
		for s in lay[gid]:
			placed += s.placements.size()
			var v := SheetLayout.validate(s, 0.25)
			if not v.overlaps.is_empty() or not v.out_of_bounds.is_empty():
				clean = false
	check(placed == pcs.size(), "every assigned piece placed (%d)" % placed)
	check(clean, "no overlaps / out of bounds after auto_layout")
	var lib: Array = [{"id": "g0", "price_from_usd": 10.0}, {"id": "g1", "price_from_usd": 20.0}]
	var st := SheetLayout.stats(lay, lib)
	for gid in st:
		check(st[gid].waste_pct >= 0.0 and st[gid].waste_pct <= 100.0, "%s waste %.1f%% in [0,100]" % [gid, st[gid].waste_pct])
		check(is_equal_approx(st[gid].cost, st[gid].sheets * (10.0 if gid == "g0" else 20.0)), "%s cost = sheets x price" % gid)
	print("  auto_layout of %d pieces took %d ms" % [pcs.size(), ms])
	check(ms < 1000, "perf < 1 s")

	# Overlap detection
	var bad := {"size": Vector2(12, 12), "placements": [
		SheetLayout.make_placement(0, sq(4), Vector2(1, 1)), SheetLayout.make_placement(1, sq(4), Vector2(3, 3)),
		SheetLayout.make_placement(2, sq(4), Vector2(10, 10))]}
	var v := SheetLayout.validate(bad)
	check(v.overlaps.size() == 1 and v.out_of_bounds == [2], "validate finds overlap and out-of-bounds")

	print("FAILED: %d" % failures if failures else "All tests passed.")
	quit(1 if failures else 0)
