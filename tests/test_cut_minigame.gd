extends SceneTree
## Cut minigame (Score & Break) checks. Run with:
##   godot --headless --path . --script res://tests/test_cut_minigame.gd

var failures := 0


func _init() -> void:
	_test_deviation()
	_test_gaps()
	_test_concave_crescent()
	_test_demo_analysis()
	_test_blowout_ordering()
	_test_grading()
	_test_perfect_run()
	_test_sloppy_run()
	_test_skipped_relief_blowout()
	print("FAILED: %d" % failures if failures else "All tests passed.")
	quit(1 if failures else 0)


func check(cond: bool, label: String) -> void:
	if cond:
		print("  ok  ", label)
	else:
		failures += 1
		printerr("  FAIL ", label)


func _test_deviation() -> void:
	var line := PackedVector2Array([Vector2(0, 0), Vector2(4, 0), Vector2(4, 3)])
	check(is_equal_approx(ScoreLine.distance_to_polyline(Vector2(2, 0.5), line), 0.5), "deviation from first segment")
	check(is_equal_approx(ScoreLine.distance_to_polyline(Vector2(5, 2), line), 1.0), "deviation from second segment")
	var pr := ScoreLine.project_on_polyline(Vector2(4.25, 1.0), line)
	check(is_equal_approx(float(pr["s"]), 5.0), "arc length of projection")
	check(is_equal_approx(ScoreLine.polyline_length(line), 7.0), "polyline length")
	check(ScoreLine.point_at(line, 5.5).is_equal_approx(Vector2(4, 1.5)), "point at arc length")
	check(ScoreLine.sample_accuracy(1.0 / 32.0) == 1.0, "inside 1/16 in is full accuracy")
	check(ScoreLine.sample_accuracy(1.5 / 16.0) < 1.0 and ScoreLine.sample_accuracy(1.5 / 16.0) > 0.0, "drift past 1/16 in costs accuracy")
	check(ScoreLine.sample_accuracy(0.2) == 0.0, "far off the line scores nothing")


func _test_gaps() -> void:
	var samples: Array = []
	var pr := [0.5, 0.5, 0.5, 0.1, 0.1, 0.1, 0.5, 0.5, 0.05, 0.5]
	for i in pr.size():
		samples.append({"s": i * 0.1, "pressure": pr[i], "dev": 0.0})
	var gaps := ScoreLine.find_gaps(samples, 0.3)
	check(gaps.size() == 2, "two gaps from two low-pressure runs")
	check(gaps.size() == 2 and (gaps[0] as Vector2).is_equal_approx(Vector2(0.2, 0.6)), "first gap spans its neighbours")
	check(is_equal_approx(ScoreLine.gap_fraction(gaps, 1.0), 0.6), "gap fraction")
	check(ScoreLine.find_gaps([{"s": 0.0, "pressure": 0.6}, {"s": 1.0, "pressure": 0.6}], 0.3).is_empty(), "steady pressure has no gaps")
	check(ScoreLine.count_crush([{"pressure": 0.9}, {"pressure": 0.95}, {"pressure": 0.5}, {"pressure": 0.9}], 0.8) == 2, "crush events counted per run")
	var acc := ScoreLine.mean_accuracy([{"dev": 0.0, "st": ScoreLine.ST_OK}, {"dev": 0.0, "st": ScoreLine.ST_LIGHT}])
	check(is_equal_approx(acc, 0.5), "skipped samples score zero accuracy")


func _crescent() -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in 25:  # outer arc, radius 3
		var a := PI * float(i) / 24.0
		pts.append(Vector2(cos(a), -sin(a)) * 3.0)
	for i in range(23, 0, -1):  # inner arc pushes into the piece
		var a := PI * float(i) / 24.0
		pts.append(Vector2(cos(a) * 3.0, -sin(a) * 1.6))
	return pts


func _test_concave_crescent() -> void:
	var c := _crescent()
	var edges := ScoreLine.split_edges(ScoreLine.clean_polygon(c))
	check(edges.size() == 2, "crescent splits into two edges at its horns")
	var conc := ScoreLine.concave_edges(c)
	check(conc.size() == 1, "crescent has exactly one concave edge")
	var rev := c.duplicate()
	rev.reverse()
	check(ScoreLine.concave_edges(rev).size() == 1, "concavity is independent of winding")
	var sheet := Rect2(-4, -4, 8, 5)
	var info: Array = ScoreLine.analyze_piece(c, sheet)
	var inner: Dictionary = {}
	var outer: Dictionary = {}
	for e in info:
		if e["kind"] == "concave":
			inner = e
		else:
			outer = e
	check(not inner.is_empty() and bool(inner["needs_relief"]), "inside curve needs relief")
	check(not outer.is_empty() and outer["kind"] == "convex" and not bool(outer["needs_relief"]), "outside curve needs no relief")
	check(not inner.is_empty() and inner["tool"] == ScoreLine.TOOL_GROZING, "grozing pliers recommended for the inside curve")
	var ok := not inner.is_empty() and (inner["reliefs"] as Array).size() >= 2
	if ok:
		for r in inner["reliefs"]:
			var a: Vector2 = (r as PackedVector2Array)[0]
			var b: Vector2 = (r as PackedVector2Array)[1]
			var mid := a.lerp(b, 0.5)
			ok = ok and not Geometry2D.is_point_in_polygon(mid, c) and absf(b.y - sheet.end.y) < 1e-3
	check(ok, "relief lines run outside the piece to the sheet edge")
	var sq := PackedVector2Array([Vector2(0, 0), Vector2(2, 0), Vector2(2, 2), Vector2(0, 2)])
	check(ScoreLine.concave_edges(sq).is_empty(), "a square has no concave edges")


func _test_demo_analysis() -> void:
	var p := CutMinigame.demo_piece()
	var e := ScoreLine.analyze_piece(p, Rect2(-1, -1, 9, 8))
	var kinds := []
	for x in e:
		kinds.append(x["kind"])
	check(e.size() == 4, "demo piece has four edges")
	check(kinds.count("concave") == 1 and kinds.count("convex") == 1, "demo has one inside and one outside curve")


func _test_blowout_ordering() -> void:
	var base := {"kind": "concave", "tightness": 0.5, "needs_relief": true, "timing": 1.0, "tool_ok": true}
	var with := base.duplicate()
	with["relief_done"] = true
	var without := base.duplicate()
	without["relief_done"] = false
	var p_with := ScoreLine.blowout_probability(with)
	var p_without := ScoreLine.blowout_probability(without)
	check(p_without > p_with, "no relief is riskier than relief (%.2f > %.2f)" % [p_without, p_with])
	var gappy := with.duplicate()
	gappy["gap_fraction"] = 0.2
	check(ScoreLine.blowout_probability(gappy) > p_with, "score gaps raise blowout risk")
	var late := with.duplicate()
	late["timing"] = 0.4
	check(ScoreLine.blowout_probability(late) > p_with, "bad snap timing raises blowout risk")
	var wrong := with.duplicate()
	wrong["tool_ok"] = false
	check(ScoreLine.blowout_probability(wrong) > p_with, "wrong tool raises blowout risk")
	var tight := with.duplicate()
	tight["tightness"] = 1.5
	check(ScoreLine.blowout_probability(tight) > p_with, "tighter curves raise blowout risk")
	check(ScoreLine.blowout_probability({"kind": "straight"}) == 0.0, "a clean straight break never blows out")
	var rng := RandomNumberGenerator.new()
	rng.seed = 42
	var hits := 0
	for i in 2000:
		if ScoreLine.roll_blowout(0.3, rng):
			hits += 1
	check(hits > 500 and hits < 700, "seeded roll matches its probability (%d / 2000)" % hits)


func _test_grading() -> void:
	check(ScoreLine.grade_for(95.0) == "S" and ScoreLine.grade_for(90.0) == "S", "S at 90+")
	check(ScoreLine.grade_for(89.9) == "A" and ScoreLine.grade_for(78.0) == "A", "A at 78..90")
	check(ScoreLine.grade_for(70.0) == "B" and ScoreLine.grade_for(62.0) == "B", "B at 62..78")
	check(ScoreLine.grade_for(61.9) == "C" and ScoreLine.grade_for(0.0) == "C", "C below 62")
	var top := ScoreLine.compute_score({"accuracy": 1.0, "breaks": [{"q": 1.0, "clean": true}], "time": 10.0, "par": 20.0})
	check(is_equal_approx(float(top["total"]), 100.0) and top["grade"] == "S", "flawless stats total 100")
	var meh := ScoreLine.compute_score({"accuracy": 0.8, "restarts": 2, "breaks": [{"q": 0.6, "clean": true}, {"q": 0.6, "clean": false}], "time": 40.0, "par": 20.0})
	check(float(meh["total"]) < 78.0, "sloppy stats grade below A (%.1f)" % float(meh["total"]))


## Drives a whole run through the Control's input functions with synthetic samples.
func _run(g: CutMinigame, speed: float, pressure_ok: bool, wobble := 0.0, tool_right := true, peak := true) -> void:
	var dt := 1.0 / 120.0
	var guard := 0
	while g.phase == CutMinigame.Phase.SCORE and guard < 20000:
		guard += 1
		var sc := g.current_score()
		if not g.cutter_down:
			var a := g.cutter_anchor()
			g.cutter_move(a)
			g.cutter_press(a)
		var pts: PackedVector2Array = sc["pts"]
		var s := minf(float(sc["s"]) + speed * dt, float(sc["length"]))
		var p := ScoreLine.point_at(pts, s)
		if wobble > 0.0:
			p += ScoreLine.tangent_at(pts, s).orthogonal() * wobble * sin(guard * 0.7)
		g.set_pressure_held(g.pressure < (g.band_center if pressure_ok else g.band_low() - 0.05))
		g.cutter_move(p)
		g.step(dt)
	g.cutter_release()
	guard = 0
	while g.phase in [CutMinigame.Phase.BREAK_TOOL, CutMinigame.Phase.BREAK_TENSION, CutMinigame.Phase.BREAK_FX] and guard < 20000:
		guard += 1
		match g.phase:
			CutMinigame.Phase.BREAK_TOOL:
				var best := String(g.current_break_score()["tool"])
				var other := ScoreLine.TOOL_RUNNING if best == ScoreLine.TOOL_GROZING else ScoreLine.TOOL_GROZING
				g.choose_tool(best if tool_right else other)
				g.tension_hold(true)
			CutMinigame.Phase.BREAK_TENSION:
				g.step(dt)
				if (peak and g.tension >= 0.985) or (not peak and g.tension >= 0.45):
					g.tension_hold(false)
			CutMinigame.Phase.BREAK_FX:
				g.step(0.05)


func _test_perfect_run() -> void:
	var g := CutMinigame.new()
	g.autostart_demo = false
	g.rng_seed = 1234
	var got := {}
	g.finished.connect(func(r: Dictionary) -> void: got.merge(r))
	g.start(CutMinigame.demo_piece(), CutMinigame.demo_glass())
	check(g.phase == CutMinigame.Phase.RELIEF, "inside curve triggers the relief prompt")
	g.choose_relief(true)
	check(g.scores.size() == 6, "relief scores join the queue (4 edges + 2 reliefs)")
	_run(g, 2.0, true)
	check(g.phase == CutMinigame.Phase.RESULT, "perfect run reaches the result card")
	check(not got.is_empty(), "finished signal carries the result")
	check(String(got.get("grade", "")) == "S", "perfect run grades S (%s, %.1f)" % [got.get("grade", "?"), float(got.get("total", 0.0))])
	check(bool(got.get("perfect", false)), "perfect-run flag set")
	check(int(got.get("clean_breaks", 0)) == 6, "all six breaks clean")
	g.free()


func _test_sloppy_run() -> void:
	var g := CutMinigame.new()
	g.autostart_demo = false
	g.rng_seed = 99
	var res := {}
	g.finished.connect(func(r: Dictionary) -> void: res.merge(r))
	g.blowout.connect(func(r: Dictionary) -> void: res.merge(r))
	g.start(CutMinigame.demo_piece(), CutMinigame.demo_glass())
	g.choose_relief(true)
	_run(g, 2.0, false, 0.12, false, false)
	check(not res.is_empty(), "sloppy run ends in a result or blowout")
	check(float(res.get("gap_in", 0.0)) > 0.5, "light pressure leaves skipped score (%.2f in)" % float(res.get("gap_in", 0.0)))
	check(not bool(res.get("perfect", true)), "sloppy run is not perfect")
	check(String(res.get("grade", "S")) != "S", "sloppy run does not grade S")
	g.free()


func _test_skipped_relief_blowout() -> void:
	# Same piece, scores otherwise fine: skipping reliefs must make the curve break riskier.
	var g := CutMinigame.new()
	g.autostart_demo = false
	g.start(CutMinigame.demo_piece(), CutMinigame.demo_glass())
	g.choose_relief(false)
	check(g.scores.size() == 4, "skipping relief keeps only the outline")
	var conc: Dictionary = {}
	for sc in g.scores:
		if sc["kind"] == "concave":
			conc = sc
	var p_skip := ScoreLine.blowout_probability(g.break_factors(conc, 1.0, ScoreLine.TOOL_GROZING))
	g.relief_used = true
	var p_relief := ScoreLine.blowout_probability(g.break_factors(conc, 1.0, ScoreLine.TOOL_GROZING))
	check(p_skip > p_relief + 0.2, "in-game risk: skipped relief %.2f vs relief %.2f" % [p_skip, p_relief])
	g.free()
