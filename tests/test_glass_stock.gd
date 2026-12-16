extends SceneTree
## godot --headless --path . --script res://tests/test_glass_stock.gd
var failures := 0


func check(cond: bool, label: String) -> void:
	if cond:
		print("  ok  ", label)
	else:
		failures += 1
		printerr("  FAIL ", label)


func circle(c: Vector2, r: float, n := 48) -> PackedVector2Array:
	var p := PackedVector2Array()
	for i in n:
		p.append(c + Vector2.from_angle(i * TAU / n) * r)
	return p


func box(x: float, y: float, w: float, h: float) -> PackedVector2Array:
	return PackedVector2Array([Vector2(x, y), Vector2(x + w, y), Vector2(x + w, y + h), Vector2(x, y + h)])


func _init() -> void:
	var sheet := GlassStock.new_sheet("g", Vector2(12, 12))
	check(is_equal_approx(GlassStock.usable_area(sheet), 144.0) and sheet.factory_edges.size() == 4, "new sheet 12x12")

	var c := circle(Vector2(6, 6), 2.0)
	var r := GlassStock.cut(sheet, [c])
	check(r.remaining.size() == 1 and r.remaining[0].holes.size() == 1, "circle from middle: one item, one hole")
	check(absf(GlassStock.usable_area(r.remaining[0]) - (144.0 - GlassStock.area_of(c))) < 1e-3, "area = 144 - circle")
	check(r.remaining[0].factory_edges.size() == 4 and r.remaining[0].origin == "offcut", "factory edges intact, origin offcut")
	var oc: Dictionary = r.remaining[0]

	var strip := GlassStock.cut(sheet, [box(-1, 5, 14, 2)])
	check(strip.remaining.size() == 2, "full-width strip splits sheet in two")
	var areas: Array = strip.remaining.map(func(i): return GlassStock.usable_area(i))
	check(absf(areas[0] + areas[1] - 120.0) < 1e-3, "two offcuts hold 144 - 24")
	check(strip.remaining[0].factory_edges.size() == 3, "split halves keep 3 factory edges")

	check(not GlassStock.fits(oc, box(5, 5, 2, 2)), "does not fit over the hole")
	check(GlassStock.fits(oc, box(0.5, 0.5, 3, 3)), "fits beside the hole")
	check(not GlassStock.fits(oc, box(10, 10, 3, 3)), "outside outline does not fit")
	var ring := GlassStock.cut(oc, [box(0.5, 0.5, 3, 3)])
	check(ring.remaining.size() == 1 and ring.remaining[0].holes.size() == 2, "second cut adds a second hole")

	var s2 := GlassStock.cut(sheet, [box(0, 0, 11.5, 11.5)])
	check(s2.remaining.is_empty() and s2.discarded > 0.0, "thin L-strips are discarded (%.1f sq in)" % s2.discarded)

	var d: Dictionary = JSON.parse_string(JSON.stringify(GlassStock.to_dict(oc)))
	var back := GlassStock.from_dict(d)
	check(back.holes.size() == 1 and back.holes[0].size() == c.size() and back.outline.size() == 4, "dict roundtrip keeps hole geometry")
	check(absf(GlassStock.usable_area(back) - GlassStock.usable_area(oc)) < 1e-6, "roundtrip area")

	var tl := box(0, 0, 4, 4)
	check(is_equal_approx(GlassStock.factory_edge_length(tl, sheet.factory_edges), 8.0), "corner piece uses two edges (8 in)")
	check(is_equal_approx(GlassStock.factory_edge_length(box(4, 4, 3, 3), sheet.factory_edges), 0.0), "interior piece uses none")

	print("FAILED: %d" % failures if failures else "All tests passed.")
	quit(1 if failures else 0)
