extends SceneTree
## Break repair in the cut minigame: Repair and use it -> drag seam lines along the crack ->
## great / good / bad by how much of the crack path is covered (and how much seam is on it).
##   godot --headless --path . --script res://tests/test_repair.gd

var failures := 0


func check(cond: bool, label: String) -> void:
	if cond:
		print("  ok  ", label)
	else:
		failures += 1
		printerr("  FAIL ", label)


func _init() -> void:
	_test_quality_rule()
	_test_flow()
	_test_scoring()
	_test_accolade()
	_test_job_summary()
	print("FAILED: %d" % failures if failures else "All tests passed.")
	quit(1 if failures else 0)


## A game driven to a blowout: sloppy, no reliefs, and a huge job risk so the first break blows.
func _cracked(seed := 7) -> CutMinigame:
	var g := CutMinigame.new()
	g.autostart_demo = false
	g.rng_seed = seed
	g.force_crack_side = "piece"  # blowouts can also run into the stock; this one must hit the piece
	var glass := CutMinigame.demo_glass()
	glass["risk"] = 1000.0
	g.start(CutMinigame.demo_piece(), glass)
	g.choose_relief(false)
	var dt := 1.0 / 120.0
	var guard := 0
	while g.phase == CutMinigame.Phase.SCORE and guard < 20000:
		guard += 1
		var sc := g.current_score()
		if not g.cutter_down:
			g.cutter_move(g.cutter_anchor())
			g.cutter_press(g.cutter_anchor())
		var pts: PackedVector2Array = sc["pts"]
		g.set_pressure_held(g.pressure < g.band_center)
		g.cutter_move(ScoreLine.point_at(pts, minf(float(sc["s"]) + 2.0 * dt, float(sc["length"]))))
		g.step(dt)
	g.cutter_release()
	guard = 0
	while g.phase in [CutMinigame.Phase.BREAK_TOOL, CutMinigame.Phase.BREAK_TENSION, CutMinigame.Phase.BREAK_FX] and guard < 20000:
		guard += 1
		match g.phase:
			CutMinigame.Phase.BREAK_TOOL:
				g.choose_tool(ScoreLine.TOOL_RUNNING)
				g.tension_hold(true)
			CutMinigame.Phase.BREAK_TENSION:
				g.step(dt)
				if g.tension >= 0.5:
					g.tension_hold(false)
			CutMinigame.Phase.BREAK_FX:
				g.step(0.05)
	return g


## Lays seam lines along the crack, one per crack segment. cover: fraction of each crack line's
## segments laid (from its start); off: how far off the crack each line is laid (in).
func _lay(g: CutMinigame, cover := 1.0, off := Vector2.ZERO) -> void:
	for cl in g.crack_lines.duplicate():
		var pl: PackedVector2Array = cl
		var n := pl.size() - 1
		var m := ceili(n * cover - 1e-6)
		for i in m:
			if g.phase != CutMinigame.Phase.REPAIR:
				return
			g.repair_lay(pl[i] + off, pl[i + 1] + off)


func _test_quality_rule() -> void:
	check(CutMinigame.repair_quality_from(1.0, 1.0) == "great", "whole crack covered, all on it: great")
	check(CutMinigame.repair_quality_from(0.92, 0.9) == "great", "nearly all covered: great")
	check(CutMinigame.repair_quality_from(0.75, 0.9) == "good", "most of it covered: good")
	check(CutMinigame.repair_quality_from(1.0, 0.6) == "good", "covered but sloppy seam: good")
	check(CutMinigame.repair_quality_from(0.4, 1.0) == "bad", "under two thirds covered: bad")
	check(CutMinigame.repair_quality_from(1.0, 0.2) == "bad", "scribbled everywhere: bad")
	check(CutMinigame.repair_quality_from(0.0, 1.0) == "bad", "nothing laid is bad")


func _test_flow() -> void:
	var g := _cracked()
	check(g.phase == CutMinigame.Phase.CRACKED, "forced blowout cracks the piece")
	check(not g.crack_lines.is_empty(), "crack drawn")
	var asked := [false]
	var got := {}
	g.kintsugi_requested.connect(func(_r: Dictionary) -> void: asked[0] = true)
	g.finished.connect(func(r: Dictionary) -> void: got.merge(r))
	check(g.repair_lay(Vector2.ZERO, Vector2.ONE).is_empty(), "no seam before the repair starts")
	check(g.begin_repair(), "Repair and use it starts the repair")
	check(asked[0], "kintsugi_requested fires when the repair starts")
	check(g.phase == CutMinigame.Phase.REPAIR and g.repair_segments.is_empty() and g.repair_coverage() == 0.0, "repair phase, nothing covered yet")
	check(not g.begin_repair(), "cannot start twice")
	g.step(30.0)  # no timer: waiting does nothing
	check(g.phase == CutMinigame.Phase.REPAIR, "no time pressure")
	var main: PackedVector2Array = g.crack_lines[0]
	check(g.repair_lay(main[0], main[0] + Vector2(0.01, 0)).is_empty(), "a click (no drag) lays nothing")
	g.repair_drag_start(main[0])
	g.repair_drag_move(main[1])
	check(g.repair_dragging and g.repair_segments.is_empty(), "dragging previews the line")
	var seg := g.repair_drag_end(main[1])
	check(not seg.is_empty() and float(seg.on) > 0.9 and g.repair_segments.size() == 1, "release lays a seam line on the crack")
	var c1 := g.repair_coverage()
	check(c1 > 0.0 and c1 < 1.0, "part of the crack covered (%.2f)" % c1)
	var miss := g.repair_lay(Vector2(-5, -5), Vector2(-4, -5))
	check(float(miss.on) == 0.0 and is_equal_approx(g.repair_coverage(), c1), "a line off the crack covers nothing")
	check(g.repair_precision() < 1.0, "and lowers the seam precision")
	check(g.repair_undo() and g.repair_segments.size() == 1 and is_equal_approx(g.repair_precision(), float(seg.on)), "undo takes the last line back")
	_lay(g, 1.0)
	check(g.phase == CutMinigame.Phase.RESULT, "covering the whole crack seals it")
	check(bool(got.get("repaired", false)) and not bool(got.get("cracked", true)), "result: repaired, not cracked")
	check(String(got.get("repair_quality", "")) == "great", "full clean seam -> great (%s, %.2f)" % [got.get("repair_quality", ""), float(got.get("repair_coverage", 0))])
	check(not bool(got.get("perfect", true)), "repaired piece is never perfect")
	check(not (got.get("cracks", []) as Array).is_empty(), "the crack is kept as an internal seam for Foil & Solder")
	var fl: Array = got.get("flaws", [])
	check(fl.any(func(f: Dictionary) -> bool: return f.type == "repair" and f.quality == "great"), "repair flaw recorded with its quality")
	var g2 := _cracked()
	g2._on_button("repair")
	check(g2.phase == CutMinigame.Phase.REPAIR, "Repair button starts the repair")
	g2.repair_lay(Vector2(0, 0), Vector2(1, 0))
	g2.recut()
	check(g2.phase != CutMinigame.Phase.REPAIR and g2.crack_lines.is_empty() and g2.repair_segments.is_empty(), "recut instead clears the repair")
	var g3 := _cracked()
	g3.begin_repair()
	g3._on_button("seal")
	check(g3.phase == CutMinigame.Phase.RESULT and String(g3.result.repair_quality) == "bad", "sealing with nothing laid is a bad repair")
	g.free()
	g2.free()
	g3.free()


func _test_scoring() -> void:
	var totals := {}
	var res := {}
	for q in [["great", 1.0, 0.0], ["good", 0.75, 0.0], ["bad", 0.3, 0.0]]:
		var g := _cracked(11)
		g.begin_repair()
		_lay(g, float(q[1]), Vector2(q[2], q[2]))
		if g.phase == CutMinigame.Phase.REPAIR:
			g.repair_finish()
		res[q[0]] = g.result.duplicate()
		totals[q[0]] = float(g.result.total)
		g.free()
	check(String(res.great.repair_quality) == "great" and bool(res.great.saved_it), "great repair flagged saved_it")
	check(String(res.good.repair_quality) == "good" and not bool(res.good.saved_it), "most of the crack covered -> good (%.2f)" % float(res.good.repair_coverage))
	check(String(res.bad.repair_quality) == "bad", "a third covered -> bad (%.2f)" % float(res.bad.repair_coverage))
	check(is_equal_approx(totals.great, totals.good), "great and good cost nothing (%.1f vs %.1f)" % [totals.great, totals.good])
	check(is_equal_approx(totals.bad, maxf(0.0, totals.great - CutMinigame.REPAIR_BAD_PENALTY)), "bad repair costs REPAIR_BAD_PENALTY (%.1f vs %.1f)" % [totals.bad, totals.great])
	check(float(res.bad.repair_penalty) > 0.0 and float(res.great.repair_penalty) == 0.0, "penalty recorded only for bad")
	var off := _cracked(11)
	off.begin_repair()
	_lay(off, 1.0, Vector2(0.3, 0.3))
	off.repair_finish()
	check(String(off.result.repair_quality) == "bad", "seam laid beside the crack (past the tolerance) is bad")
	off.free()
	var plain := CutMinigame.new()
	plain.autostart_demo = false
	plain.start(CutMinigame.demo_piece(), CutMinigame.demo_glass())
	check(not bool(plain._make_result(false).repaired), "ordinary results carry repaired: false")
	plain.free()


func _test_accolade() -> void:
	var pcs := [{"grade": "A", "total": 85.0, "accuracy": 90.0, "perfect": false, "cracked": false, "time": 10.0,
		"repaired": true, "repair_quality": "great"}]
	var s := {"pieces": pcs, "piece_count": 1, "waste_pct": 30.0}
	check(Accolades.evaluate(s).earned.has("saved_it"), "great repair earns Saved It")
	pcs[0]["repair_quality"] = "good"
	check(not Accolades.evaluate(s).earned.has("saved_it"), "good repair does not")
	check(not Accolades.by_id("saved_it").is_empty(), "saved_it in accolades.json")


func _test_job_summary() -> void:
	var pl := {"index": 0, "poly_world": GlassStock.rect_poly(Vector2(2, 2)), "xform": Transform2D.IDENTITY}
	var layout := {"g1": [{"placements": [pl], "size": Vector2(12, 12)}]}
	var js := JobSummary.build(layout, {}, {0: {"grade": "A", "repaired": true, "repair_quality": "great"}})
	check(bool(js.pieces[0].repaired) and String(js.pieces[0].repair_quality) == "great", "job summary carries the repair")
