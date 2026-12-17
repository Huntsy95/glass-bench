extends SceneTree
## Break-out cuts on the Layout & cut bench. Run with:
##   godot --headless --path . --script res://tests/test_breakout.gd

var failures := 0


func check(cond: bool, label: String) -> void:
	if cond:
		print("  ok  ", label)
	else:
		failures += 1
		printerr("  FAIL ", label)


func _circle(c: Vector2, r: float, n := 32) -> PackedVector2Array:
	var p := PackedVector2Array()
	for i in n:
		p.append(c + Vector2.from_angle(TAU * i / n) * r)
	return p


func _init() -> void:
	var sq := GlassStock.rect_poly(Vector2(12, 12))
	var halves := BreakOut.split(sq, Vector2(6, -1), Vector2(6, 13))
	check(halves.size() == 2 and is_equal_approx(absf(BreakOut.area(halves[0])) + absf(BreakOut.area(halves[1])), 144.0), "a break splits a sheet in two")
	check(BreakOut.split(sq, Vector2(20, 0), Vector2(20, 5)).size() == 1, "a line off the glass breaks nothing")
	var circ := _circle(Vector2(6, 6), 2.0)
	check(BreakOut.hits_piece(sq, Vector2(0, 6), Vector2(12, 6), circ), "a break through a piece is refused")
	check(not BreakOut.hits_piece(sq, Vector2(0, 8.1), Vector2(12, 8.1), circ), "a break that grazes past it is fine")
	check(not BreakOut.is_free(sq, circ), "a scored circle in a whole sheet is locked in")
	# one relief break out to the edge is not enough: the rest still wraps round it
	var fr: Array = [sq]
	var apply := func(a: Vector2, b: Vector2) -> void:
		var k := BreakOut.fragment_at(fr, a)
		var parts := BreakOut.split(fr[k], a, b)
		fr.remove_at(k)
		fr.append_array(parts)
	# radial breaks need a fragment boundary: use breaks that stop at the circle by running
	# along tangents instead (straight lines only)
	apply.call(Vector2(0, 3.9), Vector2(12, 3.9))  # tangent above
	var k := BreakOut.fragment_at(fr, Vector2(6, 6))
	check(not BreakOut.is_free(fr[k], circ), "one tangent break: still locked")
	apply.call(Vector2(0, 8.1), Vector2(12, 8.1))  # tangent below
	k = BreakOut.fragment_at(fr, Vector2(6, 6))
	check(BreakOut.is_free(fr[k], circ), "a strip with the circle in it: both side chunks come off along the score")
	var corner := GlassStock.rect_poly(Vector2(4, 4))
	check(not BreakOut.is_free(sq, corner), "a square scored in the corner is locked until you break along an inner side")
	var strip: Array = BreakOut.split(sq, Vector2(4.05, -1), Vector2(4.05, 13))
	check(BreakOut.is_free(strip[BreakOut.fragment_at(strip, Vector2(1, 1))], corner), "after one break along its side it snaps off")
	check(BreakOut.span_deg(GlassStock.rect_poly(Vector2(1, 1)), Vector2(5, 5)) < 20.0, "span of a far chunk is small")

	# Bench flow on a LayoutView: scored -> break lines -> free -> complete sheet -> stock.
	var c := DesignCanvas.new()
	c.glass_library = GlassLibrary.load_all()
	c.project.width_in = 8.0
	c.project.height_in = 8.0
	c.project.shapes.append({"type": "line", "a": Vector2(4, 0), "b": Vector2(4, 8)})
	c.refresh_pieces()
	for pc in c.pieces:
		c.assign_glass(GlassAssign.interior_point(pc.poly), "wm-candy-apple")
	root.add_child(c)
	var lv := LayoutView.new()
	lv.size = Vector2(1000, 700)
	root.add_child(lv)
	lv.setup(c, c.glass_library)
	lv.bench_mode = true
	lv.offcut_tier = "most"
	lv.offcut_sizes = {"little": 3.0, "more": 2.0, "most": 1.0}
	await process_frame
	var sh: Dictionary = lv.sheets()[0]
	var pl: Dictionary = sh.placements[0]
	var idx := int(pl.index)
	lv.set_scored(idx)
	check(lv.cut_state(idx) == "scored" and lv.tool_mode == "break", "scored piece: break mode")
	var got := []
	lv.piece_finished.connect(func(i: int) -> void: got.append(i))
	var b := SheetLayout.bounds_of(pl.poly_world)
	check(lv.apply_break(Vector2(b.get_center().x, -1), Vector2(b.get_center().x, 13)) == "piece", "breaking through the piece is refused")
	var res1 := lv.apply_break(Vector2(b.end.x + 0.02, -1), Vector2(b.end.x + 0.02, 13))
	var res2 := lv.apply_break(Vector2(-1, b.end.y + 0.02), Vector2(13, b.end.y + 0.02))
	check(res1 == "ok" and res2 == "ok", "two breaks along the piece")
	check(lv.cut_state(idx) == "free" and got == [idx] and lv.finished == [idx], "the piece pops out and is finished")
	check(not lv.tray_all().has(idx), "a finished piece does not go back to the tray")
	var kept := []
	lv.sheet_completed.connect(func(items: Array, _sid: String) -> void: kept.append_array(items))
	var left_frags: int = (lv.frags(sh) as Array).size()
	lv.complete_sheet()
	check(kept.size() >= 1 and kept.size() <= left_frags, "leftover glass goes to stock (%d of %d)" % [kept.size(), left_frags])
	var total := 0.0
	for it in kept:
		total += GlassStock.area_of(it.outline)
	check(total < 144.0 - absf(BreakOut.area(pl.poly_world)) + 0.5 and total > 50.0, "stock keeps the leftover shape, minus the piece (%.1f sq in)" % total)
	check(lv.layout_all()["wm-candy-apple"].size() >= 1, "the completed sheet stays in the job record")
	c.queue_free()
	lv.queue_free()
	if failures == 0:
		print("All tests passed.")
	else:
		print("FAILED: %d" % failures)
	quit(failures)
