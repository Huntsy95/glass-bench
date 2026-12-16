extends SceneTree
## Edge Run (Grind / Foil / Solder) checks. Run with:
##   godot --headless --path . --script res://tests/test_edge_run.gd

var failures := 0


func _init() -> void:
	_test_track_helpers()
	_test_corner_detection()
	_test_curvature_drift()
	_test_no_progress_without_hold()
	_test_beat_accuracy()
	_test_beat_in_game()
	_test_slips_and_notches()
	_test_scoring()
	_test_all_modes_finish()
	_test_summary()
	print("FAILED: %d" % failures if failures else "All tests passed.")
	quit(1 if failures else 0)


func check(cond: bool, label: String) -> void:
	if cond:
		print("  ok  ", label)
	else:
		failures += 1
		printerr("  FAIL ", label)


func _square(sz := 4.0) -> PackedVector2Array:
	return PackedVector2Array([Vector2(0, 0), Vector2(sz, 0), Vector2(sz, sz), Vector2(0, sz)])


func _circle(r: float, n := 64) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in n:
		var a := TAU * i / n
		out.append(Vector2(3, 3) + Vector2(cos(a), sin(a)) * r)
	return out


func _game(poly: PackedVector2Array, mode := "grind") -> EdgeRun:
	var g := (load("res://scenes/game/edge_run.tscn") as PackedScene).instantiate() as EdgeRun
	g.autostart_demo = false
	g.rng_seed = 7
	g.start(poly, {"name": "Test Glass", "piece_label": "1"}, mode)
	return g


func _test_track_helpers() -> void:
	var sq := _square()
	check(is_equal_approx(EdgeRun.perimeter(sq), 16.0), "square perimeter 16")
	var cl := EdgeRun.closed_lengths(sq)
	check(cl.size() == 5 and is_equal_approx(cl[2], 8.0), "cumulative arc lengths")
	check(EdgeRun.point_at_s(sq, cl, 6.0).is_equal_approx(Vector2(4, 2)), "point at arc length 6")
	check(EdgeRun.point_at_s(sq, cl, 17.0).is_equal_approx(Vector2(1, 0)), "arc length wraps round the lap")
	check(EdgeRun.tangent_at_s(sq, cl, 5.0).is_equal_approx(Vector2(0, 1)), "tangent on the second side")
	var smp := EdgeRun.sample_track(sq, 0.5)
	check(smp.size() == 32, "arc-length sampling gives 32 points at 0.5 in (%d)" % smp.size())
	var even := true
	for i in smp.size():
		if absf(smp[i].distance_to(smp[(i + 1) % smp.size()]) - 0.5) > 1e-3:
			even = false
	check(even, "samples are evenly spaced")


func _test_corner_detection() -> void:
	var sq := _square()
	var cs := EdgeRun.find_corners(sq)
	check(cs.size() == 4, "square has 4 corner beats")
	var ss := cs.map(func(c): return snappedf(float(c.s), 0.01))
	check(ss == [4.0, 8.0, 12.0, 16.0], "corners sorted by arc length, start corner at the lap end (%s)" % [ss])
	check(absf(float(cs[0].turn_deg) - 90.0) < 0.01, "turn angle 90 deg")
	check(EdgeRun.find_corners(_circle(1.5)).is_empty(), "smooth circle has no corner beats")
	check(EdgeRun.find_corners(PackedVector2Array([Vector2(0, 0), Vector2(5, 0), Vector2(10, 0.5), Vector2(10, 5), Vector2(0, 5)])).size() == 4,
		"a 5.7 deg bend is not a corner")
	check(EdgeRun.find_corners(EdgeRun.demo_piece()).size() >= 3, "demo piece has corner beats")


func _test_curvature_drift() -> void:
	var sq := _square()
	var cl := EdgeRun.closed_lengths(sq)
	var tr := EdgeRun.signed_turns(sq)
	var k_corner := absf(EdgeRun.curvature_at(sq, cl, tr, 4.0))
	var k_straight := absf(EdgeRun.curvature_at(sq, cl, tr, 2.0))
	check(k_straight == 0.0 and k_corner > 2.0, "curvature peaks at a corner (%.2f vs %.2f)" % [k_corner, k_straight])
	check(EdgeRun.drift_rate(k_corner) > EdgeRun.drift_rate(k_straight) * 3.0, "band drifts harder on corners")
	var c := _circle(0.5)
	var k_circ := absf(EdgeRun.curvature_at(c, EdgeRun.closed_lengths(c), EdgeRun.signed_turns(c), 1.0))
	check(absf(k_circ - 2.0) < 0.3, "0.5 in radius curve ~2 rad/in (%.2f)" % k_circ)
	# In game: one inch of tight curve vs one inch of straight, same wobble seed, no steering.
	var gc := _game(_circle(0.5))
	gc.set_advance(true)
	gc.step(1.0 / gc.speed)
	# start mid-side (collinear vertex 0) so no corner sits inside the measured inch
	var gs := _game(PackedVector2Array([Vector2(5, 0), Vector2(10, 0), Vector2(10, 1), Vector2(0, 1), Vector2(0, 0)]))
	gs.set_advance(true)
	gs.step(1.0 / gs.speed)
	check(absf(gc.balance) > absf(gs.balance) + 0.2, "band drift in game: curve %.2f vs straight %.2f" % [gc.balance, gs.balance])
	check(absf(gs.balance) <= EdgeRun.DRIFT_BASE + 0.01, "straight drift stays gentle")
	gc.free()
	gs.free()


func _test_no_progress_without_hold() -> void:
	var g := _game(_square())
	g.step(3.0)
	check(g.progress == 0.0 and g.dist_total == 0.0 and g.phase == EdgeRun.Phase.RUN, "nothing moves without hold")
	check(g.balance == 0.0, "band does not drift while waiting")
	g.set_steer(1.0)
	g.step(0.1)
	check(g.progress == 0.0 and g.balance > 0.1, "steering works while paused but does not advance")
	g.set_steer(0.0)
	g.set_advance(true)
	g.step(0.5)
	check(g.progress > 0.5, "holding advances along the edge")
	var p := g.progress
	g.set_advance(false)
	g.step(2.0)
	check(g.progress == p, "letting go stops")
	# Keys drive it too.
	var ev := InputEventKey.new()
	ev.keycode = KEY_SPACE
	ev.pressed = true
	g.handle_key(ev)
	check(g.advance_held, "Space holds")
	ev.pressed = false
	g.handle_key(ev)
	check(not g.advance_held, "releasing Space stops")
	var ed := InputEventKey.new()
	ed.keycode = KEY_D
	ed.pressed = true
	g.handle_key(ed)
	check(g.steer == 1.0, "D steers right")
	ed.pressed = false
	g.handle_key(ed)
	check(g.steer == 0.0, "releasing D stops steering")
	var b0 := g.balance
	var wh := InputEventMouseButton.new()
	wh.button_index = MOUSE_BUTTON_WHEEL_DOWN
	wh.pressed = true
	g._gui_input(wh)
	check(is_equal_approx(g.balance, b0 - EdgeRun.WHEEL_NUDGE), "wheel nudges the band")
	g.free()


func _test_beat_accuracy() -> void:
	check(EdgeRun.beat_accuracy(1.0) == 1.0, "press on the close: full marks")
	check(EdgeRun.beat_accuracy(0.98) == 1.0, "a hair early still full marks")
	check(EdgeRun.beat_accuracy(0.5) == 0.0, "half a loop early: miss")
	var mid := EdgeRun.beat_accuracy(0.88)
	check(mid > 0.3 and mid < 0.8, "partly early: partial (%.2f)" % mid)
	check(EdgeRun.beat_accuracy(0.9) > EdgeRun.beat_accuracy(0.85), "closer is better")
	check(EdgeRun.beat_accuracy(0.02, true) == 1.0, "just late after a loop counts")
	check(EdgeRun.beat_accuracy(0.02, false) == 0.0, "an instant press on arrival is not free")


func _test_beat_in_game() -> void:
	var g := _game(_square())
	g.set_advance(true)
	g.step(10.0 / g.speed)
	check(g.phase == EdgeRun.Phase.BEAT and is_equal_approx(g.progress, 4.0), "run pauses on the first corner (%.2f)" % g.progress)
	g.step(5.0)
	check(is_equal_approx(g.progress, 4.0), "holding does not run past a beat")
	check(g.ring_looped, "the ring loops while it waits")
	check(g.beat_press() >= 0.0 and g.beats.size() == 1, "press scores the beat")
	g.step(4.0 / g.speed)
	check(g.phase == EdgeRun.Phase.BEAT and is_equal_approx(g.progress, 8.0), "second corner")
	g.step(EdgeRun.BEAT_PERIOD * 0.99)
	var acc := g.beat_press()
	check(acc >= 0.95, "press as the ring closes: %.2f" % acc)
	check(g.beat_press() == -1.0, "no beat waiting after the press")
	g.step(4.0 / g.speed)
	g.step(EdgeRun.BEAT_PERIOD * 0.5)
	check(g.beat_press() == 0.0, "a press half a loop off misses")
	g.free()


func _test_slips_and_notches() -> void:
	var rect := PackedVector2Array([Vector2(0, 0), Vector2(10, 0), Vector2(10, 1), Vector2(0, 1)])
	var g := _game(rect, "grind")
	g.nudge(1.0)
	g.set_steer(1.0)  # hold it pinned hard
	g.set_advance(true)
	g.step(2.0 / g.speed)
	check(g.slips == 3, "2 in out of the zone = 3 slips at 0.6 in (%d)" % g.slips)
	check(g.notches == 1, "a big slip in Grind leaves one notch per excursion (%d)" % g.notches)
	check(g.band_pct() < 5.0, "zone time near zero")
	g.set_steer(0.0)
	g.balance = 0.0
	g.step(1.0 / g.speed)
	check(g.slips == 3 and g._out_run == 0.0, "back in the zone resets the slip run")
	g.nudge(0.5)
	g.set_steer(0.0)
	g.balance = 0.5
	g.step(0.4 / g.speed)
	g.balance = 0.0
	g.step(0.2 / g.speed)
	check(g.slips == 3, "a short wobble out is not a slip")
	g.free()
	var f := _game(rect, "foil")
	f.nudge(1.0)
	f.set_steer(1.0)
	f.set_advance(true)
	f.step(2.0 / f.speed)
	check(f.slips == 3 and f.notches == 0, "foil big slips are wrinkles, not notches")
	var big := f.marks.filter(func(m): return m.kind == "big")
	check(big.size() == 1, "foil marks the wrinkle on the track")
	f.free()


func _test_scoring() -> void:
	var best := EdgeRun.compute_score(100.0, 1.0, 4, 0, 0)
	check(best.score == 100.0 and best.grade == "S", "perfect run is 100 / S")
	var one_slip := EdgeRun.compute_score(100.0, 1.0, 4, 1, 0)
	check(one_slip.score == 98.0, "a slip costs a little")
	var notch := EdgeRun.compute_score(100.0, 1.0, 4, 1, 1)
	check(notch.score == 95.0, "a notch costs a bit more")
	check(EdgeRun.compute_score(80.0, 0.0, 0, 0, 0).score == 80.0, "no corners: band alone")
	check(EdgeRun.compute_score(50.0, 0.2, 4, 20, 10).score == 0.0, "score clamps at zero")
	check(EdgeRun.compute_score(70.0, 0.5, 4, 2, 0).grade == "C", "sloppy run grades C")


## Plays a lap like a steady player: steer back toward centre, hit beats as the ring closes.
func _autoplay(g: EdgeRun) -> void:
	g.set_advance(true)
	var guard := 0
	while g.phase != EdgeRun.Phase.RESULT and guard < 20000:
		guard += 1
		if g.phase == EdgeRun.Phase.BEAT:
			if g.ring_t >= 0.985:
				g.beat_press()
				g.set_advance(true)
		g.set_steer(-signf(g.balance) if absf(g.balance) > 0.05 else 0.0)
		g.step(1.0 / 60.0)


func _test_all_modes_finish() -> void:
	for m in ["grind", "foil", "solder"]:
		var g := _game(EdgeRun.demo_piece(), m)
		var got: Array = []
		g.finished.connect(func(r: Dictionary) -> void: got.append(r))
		_autoplay(g)
		check(g.phase == EdgeRun.Phase.RESULT and got.size() == 1, "%s: lap finishes and emits finished" % m)
		if got.is_empty():
			g.free()
			continue
		var r: Dictionary = got[0]
		var keys := ["mode", "band_pct", "beat_accuracy", "slips", "notches", "score", "grade"]
		var missing := keys.filter(func(k): return not r.has(k))
		check(missing.is_empty(), "%s: result keys present (%s)" % [m, missing])
		check(r.mode == m and r.beats == g.corners.size(), "%s: every corner beat hit" % m)
		check(float(r.score) >= 78.0 and float(r.band_pct) >= 85.0, "%s: steady play grades well (%.1f, band %.1f, slips %d)" % [m, r.score, r.band_pct, r.slips])
		check(float(r.beat_accuracy) >= 0.0 and float(r.beat_accuracy) <= 1.0, "%s: beat accuracy 0..1" % m)
		g.restart()
		check(g.phase == EdgeRun.Phase.RUN and g.progress == 0.0 and g.beats.is_empty(), "%s: run it again resets" % m)
		g.free()
	# Hands off the steering: the drift has to cost something.
	var lazy := _game(EdgeRun.demo_piece(), "solder")
	lazy.set_advance(true)
	var guard := 0
	while lazy.phase != EdgeRun.Phase.RESULT and guard < 20000:
		guard += 1
		if lazy.phase == EdgeRun.Phase.BEAT and lazy.ring_t >= 0.985:
			lazy.beat_press()
			lazy.set_advance(true)
		lazy.step(1.0 / 60.0)
	check(lazy.phase == EdgeRun.Phase.RESULT and float(lazy.result.score) < 90.0 and int(lazy.result.slips) > 0,
		"no steering drifts out and slips (score %.1f, band %.1f, slips %d)" % [lazy.result.get("score", -1), lazy.result.get("band_pct", -1), lazy.result.get("slips", -1)])
	lazy.free()
	var s := EdgeRun.SKINS
	check(s.has("grind") and s.has("foil") and s.has("solder"), "three skins")
	var u := _game(EdgeRun.demo_piece(), "paint")
	check(u.mode == "grind", "unknown mode falls back to grind")
	u.free()


func _test_summary() -> void:
	var sm := EdgeRun.summary({"grind": {0: {"score": 90.0, "slips": 1, "notches": 1}}, "foil": {0: {"score": 80.0, "slips": 0, "notches": 0}}})
	check(sm.edge_runs == 2 and is_equal_approx(sm.edge_avg_score, 85.0) and sm.edge_slips == 1 and sm.edge_notches == 1, "summary metrics for accolades")
	check(EdgeRun.summary({}).edge_runs == 0, "empty summary")
