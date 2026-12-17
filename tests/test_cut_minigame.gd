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
	_test_gauge_states()
	_test_slower_pressure()
	_test_slower_pliers()
	_test_gauge_placement()
	_test_decay_sim()
	_test_gauge_readability()
	_test_vector_cutter()
	_test_risk_target()
	_test_allowance_math()
	_test_score_line_offset()
	_test_relief_curve_compat()
	_test_feel_properties()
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
				var c := (g.target.x + g.target.y) * 0.5
				var hw := (g.target.y - g.target.x) * 0.5
				var miss := maxf(g.target.x - g.tension, g.tension - g.target.y)
				if (peak and absf(g.tension - c) <= hw * 0.5) or (not peak and g.tension > 0.01 and miss >= 0.2):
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


## Values before the "too fast to balance" feedback pass, kept here to prove the new tuning is slower.
const OLD_RATES := {
	"apprentice": {"rise": 1.3, "decay": 0.8, "drift": 0.04},
	"artisan": {"rise": 1.5, "decay": 0.95, "drift": 0.075},
	"master": {"rise": 1.7, "decay": 1.1, "drift": 0.1},
}
## Decay after the first slow-down pass; the "falls 60% slower" pass multiplies these by ~0.4.
const PREV_DECAY := {"apprentice": 0.48, "artisan": 0.57, "master": 0.66}
const OLD_DRIFT_FREQ := [1.25, 3.3]
const OLD_TENSION_BASE := 2.4
const OLD_TENSION_ACCEL := 1.1
const OLD_PEAK_ZONE := 0.9


func _test_gauge_states() -> void:
	var lo := 0.45
	var hi := 0.65
	var light := ScoreLine.gauge_state(0.3, lo, hi)
	check(int(light["bars"]) == ScoreLine.GAUGE_RED and int(light["dir"]) == 1, "too light: 1 red bar, chevron says press harder")
	var heavy := ScoreLine.gauge_state(0.8, lo, hi)
	check(int(heavy["bars"]) == ScoreLine.GAUGE_RED and int(heavy["dir"]) == -1, "too heavy: 1 red bar, chevron says ease off")
	var mid := ScoreLine.gauge_state(0.55, lo, hi)
	check(int(mid["bars"]) == ScoreLine.GAUGE_GREEN and int(mid["dir"]) == 0, "band centre: 3 green bars, no chevron")
	var near_lo := ScoreLine.gauge_state(0.46, lo, hi)
	check(int(near_lo["bars"]) == ScoreLine.GAUGE_YELLOW and int(near_lo["dir"]) == 1, "just inside the light edge: 2 yellow bars")
	var near_hi := ScoreLine.gauge_state(0.64, lo, hi)
	check(int(near_hi["bars"]) == ScoreLine.GAUGE_YELLOW and int(near_hi["dir"]) == -1, "just inside the crush edge: 2 yellow bars")
	check(int(ScoreLine.gauge_state(lo, lo, hi)["bars"]) == ScoreLine.GAUGE_YELLOW, "exactly on the edge counts as in-band (yellow)")
	# agrees with the scoring state: red exactly when the sample would skip or crush
	var agree := true
	for k in 101:
		var pr := k / 100.0
		var red := int(ScoreLine.gauge_state(pr, lo, hi)["bars"]) == ScoreLine.GAUGE_RED
		if red != (ScoreLine.pressure_state(pr, lo, hi) != ScoreLine.ST_OK):
			agree = false
	check(agree, "gauge red matches skip/crush pressure states across 0..1")
	var g := CutMinigame.new()
	g.autostart_demo = false
	g.start(CutMinigame.demo_piece(), CutMinigame.demo_glass())
	check(g.gauge_enabled, "cursor gauge on by default")
	g.pressure = g.band_center
	check(int(g.gauge()["bars"]) == ScoreLine.GAUGE_GREEN, "in-game gauge green at band centre")
	g.pressure = g.band_high() + 0.05
	check(int(g.gauge()["dir"]) == -1, "in-game gauge says ease off when crushing")
	g.set_gauge_enabled(false, false)
	check(not g.gauge_enabled, "gauge can be hidden")
	g.free()


func _test_slower_pressure() -> void:
	var order := ["apprentice", "artisan", "master"]
	for id in order:
		var c: Dictionary = CutMinigame.DIFFICULTY[id]
		var o: Dictionary = OLD_RATES[id]
		var rise_cut := 1.0 - float(c["rise"]) / float(o["rise"])
		var decay_cut := 1.0 - float(c["decay"]) / float(o["decay"])
		check(rise_cut >= 0.3 and rise_cut <= 0.5, "%s rise slowed %d%% (%.2f -> %.2f)" % [id, roundi(rise_cut * 100), o["rise"], c["rise"]])
		var prev := float(PREV_DECAY[id])
		check(absf(float(c["decay"]) / prev - 0.4) < 0.02, "%s decay ~0.4x the last tuning (%.3f -> %.3f): falls 60%% slower" % [id, prev, c["decay"]])
		check(decay_cut > 0.7, "%s decay well under the original %.2f" % [id, o["decay"]])
		check(float(c["drift"]) < float(o["drift"]), "%s band drift softened" % id)
	check(CutMinigame.DRIFT_FREQ_SLOW < OLD_DRIFT_FREQ[0] and CutMinigame.DRIFT_FREQ_FAST < OLD_DRIFT_FREQ[1], "band wanders slower")
	for i in order.size() - 1:
		var a: Dictionary = CutMinigame.DIFFICULTY[order[i]]
		var b: Dictionary = CutMinigame.DIFFICULTY[order[i + 1]]
		check(float(b["rise"]) > float(a["rise"]) and float(b["decay"]) > float(a["decay"]) and float(b["drift"]) > float(a["drift"]) and float(b["band"]) < float(a["band"]),
			"%s still harder than %s" % [order[i + 1], order[i]])
	# simulated: holding from empty takes longer to cross the meter than before
	var g := CutMinigame.new()
	g.autostart_demo = false
	g.start(CutMinigame.demo_piece(), CutMinigame.demo_glass())
	g.choose_relief(true)
	g.cutter_press(g.cutter_anchor())
	g.pressure = 0.0
	g.set_pressure_held(true)
	g.step(0.5)
	check(absf(g.pressure - 0.5 * float(g.cfg["rise"])) < 1e-4, "pressure climbs at cfg rise (%.3f after 0.5 s)" % g.pressure)
	check(g.pressure < 0.5 * float(OLD_RATES["artisan"]["rise"]), "artisan climbs slower than the old tuning")
	g.free()


func _test_slower_pliers() -> void:
	var cut_base := 1.0 - CutMinigame.TENSION_BASE / OLD_TENSION_BASE
	var cut_accel := 1.0 - CutMinigame.TENSION_ACCEL / OLD_TENSION_ACCEL
	check(cut_base >= 0.4 and cut_base <= 0.5, "pliers slider base speed slowed %d%% (%.2f -> %.2f)" % [roundi(cut_base * 100), OLD_TENSION_BASE, CutMinigame.TENSION_BASE])
	check(cut_accel >= 0.4 and cut_accel <= 0.5, "pliers slider acceleration slowed %d%%" % roundi(cut_accel * 100))
	check(CutMinigame.PEAK_ZONE < OLD_PEAK_ZONE and CutMinigame.PEAK_ZONE >= 0.8, "snap window widened (%.2f -> %.2f)" % [OLD_PEAK_ZONE, CutMinigame.PEAK_ZONE])
	check(ScoreLine.blowout_probability({"timing": CutMinigame.PEAK_ZONE}) == 0.0, "a release on the peak zone edge carries no timing risk")
	check(ScoreLine.blowout_probability({"timing": 0.5}) > 0.2, "an early release is still risky")
	# time from squeeze to first peak entry, artisan
	var g := CutMinigame.new()
	g.autostart_demo = false
	g.start(CutMinigame.demo_piece(), CutMinigame.demo_glass())
	g.phase = CutMinigame.Phase.BREAK_TOOL
	g.break_queue = [0]
	g.bi = 0
	g.choose_tool(ScoreLine.TOOL_RUNNING)
	g.tension_hold(true)
	var t := 0.0
	var dt := 1.0 / 240.0
	while g.tension < CutMinigame.PEAK_ZONE and t < 10.0:
		g.step(dt)
		t += dt
	# old: phase speed 2.4 + 1.1 t; reaching tension 0.9 needs phase acos(-0.8) ~= 2.498 rad
	var old_phase := acos(1.0 - 2.0 * OLD_PEAK_ZONE)
	var old_t := (-OLD_TENSION_BASE + sqrt(OLD_TENSION_BASE * OLD_TENSION_BASE + 2.0 * OLD_TENSION_ACCEL * old_phase)) / OLD_TENSION_ACCEL
	check(t > old_t * 1.4, "reaching the snap zone takes %.2f s (was %.2f s)" % [t, old_t])
	check(t < 3.0, "but the peak still arrives within 3 s")
	g.free()


func _test_gauge_placement() -> void:
	var g := CutMinigame.new()
	g.autostart_demo = false
	g.size = Vector2(1440, 900)
	g.start(CutMinigame.demo_piece(), CutMinigame.demo_glass())
	g.choose_relief(true)
	g._layout()
	var a := g.to_px(g.cutter_anchor())
	var r := g.gauge_rect(a)
	check(not r.has_point(a), "gauge never sits on the cutter tip")
	var line := g._px_poly(g.current_score()["pts"])
	check(ScoreLine.distance_to_polyline(r.get_center(), line) > r.size.length() * 0.5, "gauge clears the line being scored")
	var edge := g.gauge_rect(Vector2(g._board.end.x - 10, g._board.position.y + 10))
	check(g._board.encloses(edge), "gauge flips to stay on the board near a corner")
	g.free()


func _test_decay_sim() -> void:
	var g := CutMinigame.new()
	g.autostart_demo = false
	g.start(CutMinigame.demo_piece(), CutMinigame.demo_glass())
	g.choose_relief(true)
	g.cutter_press(g.cutter_anchor())
	g.pressure = 0.8
	g.set_pressure_held(false)
	g.step(0.5)
	var fell := 0.8 - g.pressure
	check(absf(fell - 0.5 * float(g.cfg["decay"])) < 1e-3, "released pressure falls at cfg decay (%.3f in 0.5 s)" % fell)
	check(fell < 0.5 * float(PREV_DECAY["artisan"]) * 0.45, "and about 60%% slower than before (%.3f vs %.3f)" % [fell, 0.5 * float(PREV_DECAY["artisan"])])
	g.free()


func _test_gauge_readability() -> void:
	check(CutMinigame.GAUGE_SIZE.x >= 96 and CutMinigame.GAUGE_SIZE.y >= 70, "gauge card is bigger (%s)" % str(CutMinigame.GAUGE_SIZE))
	check(CutMinigame.GAUGE_BAR_W >= 14.0 and float(CutMinigame.GAUGE_BAR_H[2]) >= 30.0, "gauge bars are chunkier")
	check(CutMinigame.gauge_word({"bars": 1, "dir": 1}) == "LIGHT" and CutMinigame.gauge_word({"bars": 3, "dir": 0}) == "GOOD"
		and CutMinigame.gauge_word({"bars": 1, "dir": -1}) == "HEAVY", "gauge word: LIGHT / GOOD / HEAVY")
	var ok := true
	for b in [1, 2, 3]:
		var lit := CutMinigame.gauge_color(b)
		if absf(lit.get_luminance() - CutMinigame.GAUGE_UNLIT.get_luminance()) < 0.12 or absf(lit.get_luminance() - CutMinigame.PANEL_DARK.darkened(0.35).get_luminance()) < 0.3:
			ok = false
	check(ok, "lit bars contrast with unlit bars and the solid backing")
	# still clears the line with the bigger card, at several points along the first score
	var g := CutMinigame.new()
	g.autostart_demo = false
	g.size = Vector2(1440, 900)
	g.start(CutMinigame.demo_piece(), CutMinigame.demo_glass())
	g.choose_relief(true)
	g._layout()
	var sc := g.current_score()
	var line := g._px_poly(sc["pts"])
	var clear := true
	for f in [0.0, 0.25, 0.5, 0.75]:
		sc["s"] = float(sc["length"]) * f
		var tip := g.to_px(ScoreLine.point_at(sc["pts"], float(sc["s"])))
		var r := g.gauge_rect(tip)
		if r.has_point(tip) or ScoreLine.distance_to_polyline(r.get_center(), line) <= r.size.length() * 0.5:
			clear = false
	check(clear, "bigger gauge never covers the tip or the line being scored")
	g.free()


func _test_vector_cutter() -> void:
	var src := (load("res://scripts/game/cut_minigame.gd") as GDScript).source_code
	check(not src.contains("draw_texture_rect(CUTTER") and not src.contains("cursors/cutter.svg\")"), "cutter is not a raster texture")
	var parts := CutMinigame.cutter_parts()
	check(parts.size() >= 4, "cutter drawn from vector parts")
	var g := CutMinigame.new()
	var a := g._cutter_xf(Vector2(100, 100), 1.0)
	var b := g._cutter_xf(Vector2(100, 100), 4.0)
	check((a * CutMinigame.CUTTER_TIP).distance_to(Vector2(100, 100)) < 0.01 and (b * CutMinigame.CUTTER_TIP).distance_to(Vector2(100, 100)) < 0.01, "wheel tip stays on the hotspot at any scale")
	var body: PackedVector2Array = parts[0]["poly"]
	var s1 := (a * body[0]).distance_to(a * body[10])
	var s4 := (b * body[0]).distance_to(b * body[10])
	check(absf(s4 / s1 - 4.0) < 0.01, "shapes scale as geometry (no resampled bitmap)")
	g.free()


func _test_risk_target() -> void:
	var g := CutMinigame.new()
	g.autostart_demo = false
	g.start(CutMinigame.demo_piece(), CutMinigame.demo_glass())
	g.choose_relief(true)
	var straight := {}
	var conc := {}
	for sc in g.scores:
		if sc["kind"] == "straight" and straight.is_empty():
			straight = sc
		if sc["kind"] == "concave":
			conc = sc
	var r_safe := g.break_risk(straight)
	var t_safe := g.break_target(straight)
	# risky: skipped relief on the inside curve, gappy score, long thin piece flagged by CutSafety
	g.relief_used = false
	conc["gaps"] = [Vector2(0.0, float(conc["length"]) * 0.3)]
	g.glass["risk"] = 0.8
	var r_risky := g.break_risk(conc)
	var t_risky := g.break_target(conc)
	check(r_risky > r_safe + 0.4, "risky break scores higher risk (%.2f vs %.2f)" % [r_risky, r_safe])
	check((t_risky.y - t_risky.x) < (t_safe.y - t_safe.x) * 0.6, "risky target is smaller (%.2f vs %.2f)" % [t_risky.y - t_risky.x, t_safe.y - t_safe.x])
	var off_safe := absf((t_safe.x + t_safe.y) * 0.5 - 0.5)
	var off_risky := absf((t_risky.x + t_risky.y) * 0.5 - 0.5)
	check(off_safe < 0.1 and off_risky > 0.2, "safe target centred (%.2f), risky one off-centre (%.2f)" % [off_safe, off_risky])
	check(t_risky.x >= 0.0 and t_risky.y <= 1.0, "risky target stays on the meter")
	check(CutMinigame.risk_word(r_safe) == "SAFE" and CutMinigame.risk_word(r_risky) in ["RISKY", "DANGER"], "risk words: %s / %s" % [CutMinigame.risk_word(r_safe), CutMinigame.risk_word(r_risky)])
	check(CutMinigame.timing_for((t_risky.x + t_risky.y) * 0.5, t_risky) == 1.0 and CutMinigame.timing_for(t_risky.x, t_risky) >= CutMinigame.PEAK_ZONE - 1e-4, "release inside the window has no timing risk")
	check(CutMinigame.timing_for(t_risky.x - 0.2, t_risky) < 0.6, "release outside the window is risky")
	# choose_tool latches the window for the current break
	g._begin_break()
	g.choose_tool(String(g.current_break_score()["tool"]))
	check(g.target == g.break_target(g.current_break_score()), "choosing the pliers sets the target window")
	# crit zone: inside the window, bigger after a better score line
	var win := Vector2(0.3, 0.6)
	var c_bad := CutMinigame.crit_zone(win, 0.1)
	var c_max := CutMinigame.crit_zone(win, 1.0)
	check(c_max.x >= win.x and c_max.y <= win.y and c_bad.x > c_max.x and c_bad.y < c_max.y, "crit zone sits inside the window and grows with score quality")
	check((c_bad.y - c_bad.x) < (win.y - win.x) * 0.12 and (c_max.y - c_max.x) > (win.y - win.x) * 0.5, "bad score: tiny crit; max score: big crit (%.3f / %.3f)" % [c_bad.y - c_bad.x, c_max.y - c_max.x])
	check(g.crit.x >= g.target.x and g.crit.y <= g.target.y, "choosing pliers latches a crit zone")
	# a release in the crit zone always snaps clean and counts as a crit
	g.tension = (g.crit.x + g.crit.y) * 0.5
	g.glass["risk"] = 1.0
	g._snap()
	var last: Dictionary = g.breaks[g.breaks.size() - 1]
	check(bool(last.get("crit", false)) and bool(last["clean"]), "crit snap is clean even on a risky job")
	check(CutMinigame.TOOL_USES.has(ScoreLine.TOOL_RUNNING) and CutMinigame.TOOL_USES.has(ScoreLine.TOOL_GROZING), "plier picker explains each tool")
	g.free()


func _test_allowance_math() -> void:
	var a := 1.0 / 16.0
	var tol := 1.0 / 16.0
	check(ScoreLine.allowance_zone(a, a, tol) == "ok" and ScoreLine.allowance_zone(0.001, a, tol) == "ok", "on the score line or in the padding: fine")
	check(ScoreLine.allowance_zone(-0.01, a, tol) == "undercut", "past the pattern line: undercut")
	check(ScoreLine.allowance_zone(a + tol + 0.01, a, tol) == "proud", "out past allowance + tolerance: proud")
	check(ScoreLine.judged_dev(0.02, a, tol) == 0.0 and ScoreLine.judged_dev(-0.05, a, tol) > tol, "judged deviation: free in the band, costly past the line")
	check(ScoreLine.allowance_zone(-0.03, 0.0, tol) == "ok" and ScoreLine.allowance_zone(-0.07, 0.0, tol) == "undercut", "allowance 0: the old symmetric tolerance")
	var sq := PackedVector2Array([Vector2(0, 0), Vector2(2, 0), Vector2(2, 2), Vector2(0, 2)])
	check(is_equal_approx(ScoreLine.signed_distance(Vector2(1, -0.5), sq), 0.5) and is_equal_approx(ScoreLine.signed_distance(Vector2(1, 0.25), sq), -0.25), "signed distance: + outside, - inside")


func _test_score_line_offset() -> void:
	var g := CutMinigame.new()
	g.autostart_demo = false
	g.start(CutMinigame.demo_piece(), CutMinigame.demo_glass())
	var ok := true
	for e in g.edges:
		var pts: PackedVector2Array = e["pts"]
		for k in range(1, pts.size() - 1):
			var sd := ScoreLine.signed_distance(pts[k], g.piece)
			if absf(sd - g.allowance) > 0.01:
				ok = false
	check(ok, "every score line runs the allowance outside the pattern line")
	check(absf(g.allowance - 1.0 / 16.0) < 1e-6, "default grind allowance 1/16 in")
	var h := CutMinigame.new()
	h.autostart_demo = false
	var gl := CutMinigame.demo_glass()
	gl["allowance"] = 0.0
	h.start(CutMinigame.demo_piece(), gl)
	check((h.edges[0]["pts"] as PackedVector2Array) == (h.edges[0]["pattern"] as PackedVector2Array), "allowance 0 traces the pattern line itself")
	# an L shape: the two score lines at its inside corner meet where they cross
	var L := PackedVector2Array([Vector2(0, 0), Vector2(4, 0), Vector2(4, 2), Vector2(2, 2), Vector2(2, 4), Vector2(0, 4)])
	var m := CutMinigame.new()
	m.autostart_demo = false
	m.start(L, CutMinigame.demo_glass())
	var joined := false
	for i in m.edges.size():
		var a: PackedVector2Array = m.edges[i]["pts"]
		var b: PackedVector2Array = m.edges[(i + 1) % m.edges.size()]["pts"]
		if a[a.size() - 1].distance_to(Vector2(2, 2) + Vector2(1, 1) * m.allowance) < 1e-3 and b[0].distance_to(a[a.size() - 1]) < 1e-4:
			joined = true
	check(joined, "inside corner: score lines trimmed to their crossing")
	g.free()
	h.free()
	m.free()


func _test_relief_curve_compat() -> void:
	var base := {"kind": "concave", "tightness": 0.9, "needs_relief": true, "timing": 1.0, "tool_ok": true}
	var none := base.duplicate()
	none["relief_done"] = false
	var done := base.duplicate()
	done["relief_done"] = true
	var c0 := base.duplicate()
	c0["relief_count"] = 0
	c0["relief_rec"] = 2
	var c2 := c0.duplicate()
	c2["relief_count"] = 2
	check(is_equal_approx(ScoreLine.blowout_probability(c0), ScoreLine.blowout_probability(none)), "0 reliefs = the old no-relief risk")
	check(is_equal_approx(ScoreLine.blowout_probability(c2), ScoreLine.blowout_probability(done)), "the suggested count = the old relieved risk")
	var c5 := c0.duplicate()
	c5["relief_count"] = 5
	check(ScoreLine.blowout_probability(c5) < ScoreLine.blowout_probability(c2), "extra reliefs keep helping a tight curve")


func _test_feel_properties() -> void:
	var g := CutMinigame.new()
	g.autostart_demo = false
	g.start(CutMinigame.demo_piece(), CutMinigame.demo_glass())
	g.choose_relief(true)
	check("pressure_state" in g and "edge_proximity" in g and g.has_signal("pressure_feel"), "pressure_state / edge_proximity / pressure_feel exposed for the sound")
	g.cutter_press(g.cutter_anchor())
	g.pressure = g.band_high() + 0.1
	g.step(0.01)
	check(g.pressure_state == "heavy" and g.out_of_band_side == 1 and g.in_grace(), "too hard: heavy, inside the grace at first")
	check(g.edge_proximity == 1.0 and g.grace_left > 0.0 and g.grace_left < 1.0, "proximity 1 past the edge, grace draining (%.2f)" % g.grace_left)
	g.cutter_release()
	check(g.pressure_state == "good" and g.edge_proximity == 0.0, "lifting the cutter resets the feel")
	g.free()
