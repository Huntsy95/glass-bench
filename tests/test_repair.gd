extends SceneTree
## Break repair in the cut minigame: Repair and use it -> beads along the crack -> great/good/bad.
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


func _lay(g: CutMinigame, misses: int) -> void:
	var n := g.repair_targets.size()
	for i in n:
		var t := g.repair_target()
		g.repair_press(t + Vector2(5, 5) if i < misses else t)


func _test_quality_rule() -> void:
	check(CutMinigame.repair_quality_for([0.0, 0.01, 0.02, 0.0, 0.03]) == "great", "tight seam is great")
	check(CutMinigame.repair_quality_for([0.05, 0.1, 0.12, 0.08, 0.1]) == "good", "slightly off seam is good")
	check(CutMinigame.repair_quality_for([0.0, 0.0, 0.0, 0.0, CutMinigame.REPAIR_RING]) == "good", "one miss caps at good")
	check(CutMinigame.repair_quality_for([0.3, 0.3, 0.2, 0.35, 0.3]) == "bad", "sloppy seam is bad")
	check(CutMinigame.repair_quality_for([]) == "bad", "no beads is bad")


func _test_flow() -> void:
	var g := _cracked()
	check(g.phase == CutMinigame.Phase.CRACKED, "forced blowout cracks the piece")
	check(not g.crack_lines.is_empty(), "crack drawn")
	var asked := [false]
	var got := {}
	g.kintsugi_requested.connect(func(_r: Dictionary) -> void: asked[0] = true)
	g.finished.connect(func(r: Dictionary) -> void: got.merge(r))
	check(g.repair_press(Vector2.ZERO).is_empty(), "no beads before the repair starts")
	check(g.begin_repair(), "Repair and use it starts the repair")
	check(asked[0], "kintsugi_requested fires when the repair starts")
	check(g.phase == CutMinigame.Phase.REPAIR and g.repair_targets.size() == CutMinigame.REPAIR_BEADS, "repair phase with bead spots")
	check(not g.begin_repair(), "cannot start twice")
	g.step(30.0)  # no timer: waiting does nothing
	check(g.phase == CutMinigame.Phase.REPAIR and g.repair_beads.is_empty(), "no time pressure")
	var b := g.repair_press(g.repair_target())
	check(not b.is_empty() and float(b.err) <= CutMinigame.REPAIR_GREAT, "bead on the crack has ~0 error")
	var miss := g.repair_press(g.repair_target() + Vector2(3, 3))
	check(is_equal_approx(float(miss.err), CutMinigame.REPAIR_RING), "bead off its spot is a miss")
	while g.phase == CutMinigame.Phase.REPAIR:
		g.repair_press(g.repair_target())
	check(g.phase == CutMinigame.Phase.RESULT, "repair ends on the result card")
	check(bool(got.get("repaired", false)) and not bool(got.get("cracked", true)), "result: repaired, not cracked")
	check(String(got.get("repair_quality", "")) == "good", "one miss -> good (%s)" % got.get("repair_quality", ""))
	check(not bool(got.get("perfect", true)), "repaired piece is never perfect")
	var g2 := _cracked()
	g2._on_button("repair")
	check(g2.phase == CutMinigame.Phase.REPAIR, "Repair button starts the repair")
	g2.recut()
	check(g2.phase != CutMinigame.Phase.REPAIR and g2.crack_lines.is_empty() and g2.repair_beads.is_empty(), "recut instead clears the repair")
	g.free()
	g2.free()


func _test_scoring() -> void:
	var totals := {}
	var res := {}
	for q in [["great", 0], ["good", 1], ["bad", 5]]:
		var g := _cracked(11)
		g.begin_repair()
		_lay(g, int(q[1]))
		res[q[0]] = g.result.duplicate()
		totals[q[0]] = float(g.result.total)
		g.free()
	check(String(res.great.repair_quality) == "great" and bool(res.great.saved_it), "great repair flagged saved_it")
	check(String(res.good.repair_quality) == "good" and not bool(res.good.saved_it), "good repair")
	check(String(res.bad.repair_quality) == "bad", "all misses -> bad")
	check(is_equal_approx(totals.great, totals.good), "great and good cost nothing (%.1f vs %.1f)" % [totals.great, totals.good])
	check(is_equal_approx(totals.bad, maxf(0.0, totals.great - CutMinigame.REPAIR_BAD_PENALTY)), "bad repair costs REPAIR_BAD_PENALTY (%.1f vs %.1f)" % [totals.bad, totals.great])
	check(float(res.bad.repair_penalty) > 0.0 and float(res.great.repair_penalty) == 0.0, "penalty recorded only for bad")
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
