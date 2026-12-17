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
	var other := int(sh.placements[1].index) if sh.placements.size() > 1 else -1
	var b := SheetLayout.bounds_of(pl.poly_world)
	check(lv.blank_state(idx) in ["shared", "big"], "a piece in the whole sheet needs a rough cut first (%s)" % lv.blank_state(idx))
	check(lv.blank_hint(idx).begins_with("Rough cut first"), "and says so")
	var got := []
	lv.piece_finished.connect(func(i: int) -> void: got.append(i))
	check(lv.apply_break(Vector2(b.get_center().x, -1), Vector2(b.get_center().x, 13)) == "piece", "a rough cut through the piece is refused")
	# rough cut: lines just outside the piece's box on each open side
	# aim: a near-parallel line close to the blank box snaps onto it; Shift straightens; Alt is free
	var bx := lv.blank_box(idx)
	var aimed: Array = lv._board.aim(Vector2(1.0, bx.end.y + 0.05), Vector2(6.0, bx.end.y + 0.08), false, false)
	check(String(aimed[2]) != "" and is_equal_approx(aimed[0].y, aimed[1].y), "a rough cut snaps onto a nearby box side or piece edge (%s)" % aimed[2])
	var st: Array = lv._board.aim(Vector2(9.0, 2.0), Vector2(9.4, 7.0), true, true)
	check(is_equal_approx(st[1].x, 9.0) and String(st[2]) == "", "Shift keeps it straight, Alt skips snapping")
	check(lv.next_ready() == -1, "nothing ready yet")
	check(lv.focus_piece(idx) and lv._board.hover == idx, "focus_piece shows the piece")
	lv.flash("hello")
	check(lv.last_flash == "hello" and lv._board._toast == "hello", "messages show as a toast over the board")
	check(lv.find_child("OptionsPopup", true, false) != null and lv.find_child("AutoOptions", true, false) != null, "layout options live in a popover")
	var c0 := b.get_center()
	for sd in [1.0, -1.0]:  # tight along the piece first if a neighbour sits close
		for off in [0.3, 0.1, 0.02, 0.0]:
			var x: float = (b.end.x if sd > 0 else b.position.x) + off * sd
			if x > 0.1 and x < 11.9 and lv.apply_break(Vector2(x, c0.y), Vector2(x, c0.y + 1)) == "ok":
				break
		for off in [0.3, 0.1, 0.02, 0.0]:
			var y: float = (b.end.y if sd > 0 else b.position.y) + off * sd
			if y > 0.1 and y < 11.9 and lv.apply_break(Vector2(c0.x, y), Vector2(c0.x + 1, y)) == "ok":
				break
	check(lv.next_ready() == idx, "Enter would shape cut the ready piece")
	check(lv.blank_state(idx) == "ready", "after the rough cuts the piece sits in its own blank (%s)" % lv.blank_state(idx))
	var blank := lv.blank_of(idx)
	check(SheetLayout.bounds_of(blank).size.x <= b.size.x + 0.7 and SheetLayout.bounds_of(blank).size.y <= b.size.y + 0.7, "the blank is the rough-cut box")
	check(lv.cutting_started(), "rough cuts count as cutting started")
	var stock_before := 0.0
	for f in lv.frags(sh):
		stock_before += absf(BreakOut.area(f))
	lv.break_out(idx)
	check(lv.cut_state(idx) == "free" and got == [idx] and lv.finished == [idx], "the shape cut pops the piece out and it is finished")
	check(not lv.tray_all().has(idx), "a finished piece does not go back to the tray")
	check(lv._board.anims.any(func(a): return a.kind == "pop") and lv._board.anims.any(func(a): return a.kind == "crumble"), "pop-out and crumble animations run")
	var stock_after := 0.0
	for f in lv.frags(sh):
		stock_after += absf(BreakOut.area(f))
	check(is_equal_approx(stock_before - stock_after, absf(BreakOut.area(blank))), "only the blank left the stock")
	check(lv.waste_area > 0.0 and lv.waste_area < absf(BreakOut.area(blank)), "blank minus piece is waste (%.2f)" % lv.waste_area)
	# a cracked cut: the blank is lost and the piece goes back to the tray
	if other >= 0:
		var ob := SheetLayout.bounds_of(lv._placement(other).poly_world)
		check(lv.blank_state(other) != "", "the other piece is still placed")
		lv.break_out(other, true)
		check(lv.cut_state(other) == "" and lv.tray_all().has(other), "a cracked blank sends the piece back to the tray")
		check(BreakOut.fragment_at(lv.frags(sh), ob.get_center()) < 0, "and its glass is gone")
	var kept := []
	lv.sheet_completed.connect(func(items: Array, _sid: String) -> void: kept.append_array(items))
	var left: Array = lv.frags(sh).duplicate()
	lv.complete_sheet()
	check(kept.size() >= 1 and kept.size() <= left.size(), "leftover glass goes to stock (%d of %d)" % [kept.size(), left.size()])
	var total := 0.0
	for it in kept:
		total += GlassStock.area_of(it.outline)
	check(total <= stock_after + 0.01 and total > 10.0, "stock keeps the rough-cut shapes (%.1f sq in)" % total)
	check(lv.layout_all()["wm-candy-apple"].size() >= 1, "the completed sheet stays in the job record")
	# reuse: the leftover goes back on the bench with its rough-cut outline and factory edges
	var big: Dictionary = kept[0]
	for it in kept:
		if GlassStock.area_of(it.outline) > GlassStock.area_of(big.outline):
			big = it
	var osh := SheetLayout.offcut_sheet(big)
	var ofr: Array = lv.frags(osh)
	check(ofr.size() == 1 and is_equal_approx(absf(BreakOut.area(ofr[0])), GlassStock.area_of(big.outline)), "a reused offcut starts as exactly its saved outline")
	check(not (big.factory_edges as Array).is_empty(), "surviving factory edges come along (%d)" % (big.factory_edges as Array).size())
	var fe_len := 0.0
	for f in big.factory_edges:
		fe_len += (f[1] - f[0]).length()
	var bb := GlassStock.bounds(big)
	check(fe_len < bb.size.x * 2 + bb.size.y * 2 - 0.5, "rough-cut sides are not factory edges (%.1f of %.1f)" % [fe_len, bb.size.x * 2 + bb.size.y * 2])

	# an old offcut with a closed hole opens up along a break so each fragment is one outline
	var holed := {"size": Vector2(6, 6), "outline": GlassStock.rect_poly(Vector2(6, 6)), "holes": [PackedVector2Array([Vector2(2, 2), Vector2(4, 2), Vector2(4, 4), Vector2(2, 4)])], "placements": []}
	var hf: Array = lv.frags(holed)
	var ha := 0.0
	for f in hf:
		ha += absf(BreakOut.area(f))
	check(hf.size() == 2 and is_equal_approx(ha, 32.0), "a holed offcut becomes two notched fragments (%d, %.1f)" % [hf.size(), ha])
	check(BreakOut.fragment_at(hf, Vector2(3, 3)) < 0, "the hole stays empty")
	c.queue_free()
	lv.queue_free()
	if failures == 0:
		print("All tests passed.")
	else:
		print("FAILED: %d" % failures)
	quit(failures)
