extends SceneTree
## godot --headless --path . --script res://tests/test_job_summary.gd

var failures := 0


func check(cond: bool, label: String) -> void:
	if cond:
		print("  ok  ", label)
	else:
		failures += 1
		printerr("  FAIL ", label)


func _init() -> void:
	root.size = Vector2i(1440, 900)
	var m: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(m)
	for i in 10:
		await process_frame
	root.size = Vector2i(1440, 900)
	for i in 4:
		await process_frame
	await _run(m)
	if m.cut_game != null:
		m.cut_close()
	m.set_mode("designer")
	print("FAILED: %d" % failures if failures else "All tests passed.")
	quit(1 if failures else 0)


## Break along each scored piece's hull edges, a few passes, until every piece is out.
func _break_all_out(lv: LayoutView) -> void:
	for _pass in 4:
		for g in lv.layout():
			lv.gid = g
			for si in lv.sheets().size():
				lv.sheet_i = si
				var sh: Dictionary = lv.sheets()[si]
				for pl in sh.placements.duplicate():
					if String(pl.get("cut", "")) != "scored":
						continue
					var hull := Geometry2D.convex_hull(pl.poly_world)
					for e in hull.size() - 1:
						var nrm := (hull[e + 1] - hull[e]).orthogonal().normalized() * 0.01
						var mid := hull[e].lerp(hull[e + 1], 0.5)
						if nrm.dot(SheetLayout.bounds_of(pl.poly_world).get_center() - mid) < 0.0:
							nrm = -nrm  # just inside the piece edge: the start lands in its fragment
						lv.apply_break(hull[e].lerp(hull[e + 1], 0.5) + nrm, hull[e + 1] + nrm)


func _fake(grade := "S", perfect := true, cracked := false) -> Dictionary:
	return {"grade": grade, "total": 96.0, "accuracy": 98.0, "perfect": perfect, "cracked": cracked,
		"time": 10.0, "relief_needed": false, "relief_ok": true}


func _run(m: Node) -> void:
	var c: DesignCanvas = m.canvas
	m.set_mode("artisan", false)
	m.show_step(0)
	c.project.shapes.append({"type": "line", "a": Vector2(4, 0), "b": Vector2(4, 8), "layer": 0})
	c.project.shapes.append({"type": "line", "a": Vector2(0, 4), "b": Vector2(8, 4), "layer": 0})
	c.shapes_changed.emit()
	c.refresh_pieces()
	var lib: Array = m.library
	var pts := [Vector2(2, 2), Vector2(6, 2), Vector2(2, 6), Vector2(6, 6)]
	for i in 4:
		c.assign_glass(pts[i], lib[0].id)
	m.show_step(3)
	await process_frame
	m.layout_view.auto_layout()
	await process_frame
	var lv: LayoutView = m.layout_view
	var q: Array = m.cut_queue()
	check(q.size() == 4, "4 pieces placed")

	# Summary from the real layout and fake results.
	var res := {}
	for it in q:
		res[int(it.index)] = {"grade": "S", "total": 96.0, "accuracy": 98.0, "perfect": true, "cracked": false,
			"time": 5.0, "relief_missed": 0, "recuts": 0}
	var js := JobSummary.build(lv.layout(), lv.stats(), res, c.safety_issues)
	check(js.piece_count == 4 and js.pieces.size() == 4, "summary has 4 pieces")
	check(is_equal_approx(js.cut_length_in, 4 * 16.0) or js.cut_length_in > 20.0, "cut length positive (%.1f)" % js.cut_length_in)
	check(is_equal_approx(js.grain_alignment_pct, 100.0), "grain 100%")
	check(is_equal_approx(js.total_time, 20.0) and js.recuts == 0, "time and recuts")
	check(js.waste_pct >= 0.0 and js.waste_pct <= 100.0, "waste in range")
	var ev := Accolades.evaluate(js)
	check("all_perfect" in ev.earned and "zero_blowouts" in ev.earned, "perfect run earns accolades")

	# Risk goes into the minigame info in Artisan mode.
	m.show_step(4)
	await process_frame
	var first: Dictionary = q[0]
	var g: CutMinigame = m.cut_piece_start(int(first.index))
	check(g != null and g.glass.has("risk"), "risk passed into minigame info")
	m.cut_close()
	await process_frame

	# Feed finished results piece by piece.
	for k in q.size():
		check(m.cut_done_box.get_child_count() == 0, "no Job complete card before piece %d" % k)
		m.cut_piece_start(int(q[k].index))
		m.cut_game.finished.emit(_fake())
		m.cut_close()
		await process_frame
	check(m.cut_done_box.get_child_count() == 0, "scored is not done: the pieces still have to come out")
	_break_all_out(lv)
	await process_frame
	check(lv.finished.size() == q.size(), "break lines along each piece free all of them (%d)" % lv.finished.size())
	check(m.cut_done_box.get_child_count() > 0, "Job complete card appears")
	check(not m.cut_summary.is_empty() and m.cut_summary.eval.earned.size() > 0, "card carries earned ribbons")
	var fin: Button = null
	for n in m.cut_done_box.get_children():
		if n is Button:
			fin = n
	check(fin != null and fin.text == "Finish", "Finish button present")
	if fin:
		fin.pressed.emit()
		await process_frame
		check(m.step == m.STEP_FINISH, "Finish jumps to the Finish step")
