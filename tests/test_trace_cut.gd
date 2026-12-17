extends SceneTree
## Traced rough cuts: freehand paths that still break edge to edge, with break risk on bends, and
## the tight padding rule for blanks. Run with:
##   godot --headless --path . --script res://tests/test_trace_cut.gd

var failures := 0


func check(cond: bool, label: String) -> void:
	if cond:
		print("  ok  ", label)
	else:
		failures += 1
		printerr("  FAIL ", label)


func _arc(c: Vector2, r: float, a0: float, a1: float, n := 40) -> PackedVector2Array:
	var out := PackedVector2Array()
	for k in n + 1:
		out.append(c + Vector2.from_angle(lerpf(a0, a1, float(k) / n)) * r)
	return out


func _init() -> void:
	# --- the math ---
	var straight := PackedVector2Array([Vector2(0, 1), Vector2(5, 1)])
	check(BreakOut.trace_risk(straight) == 0.0, "a straight trace has no risk")
	var gentle := _arc(Vector2(6, 6), 4.0, 0.0, PI * 0.5)
	var tight := _arc(Vector2(6, 6), 0.4, 0.0, PI * 1.2)
	var g_risk := BreakOut.trace_risk(BreakOut.clean_trace(gentle))
	var t_risk := BreakOut.trace_risk(BreakOut.clean_trace(tight))
	check(g_risk < 0.1, "a gentle curve is nearly safe (%.2f)" % g_risk)
	check(t_risk > 0.3 and t_risk > g_risk * 3.0, "a tight bend is risky (%.2f)" % t_risk)
	check(BreakOut.tightest_bend(BreakOut.clean_trace(tight)) != Vector2.INF and BreakOut.tightest_bend(straight) == Vector2.INF, "the tightest bend is found")
	var zig := PackedVector2Array([Vector2(0, 0), Vector2(4, 0), Vector2(4, 2), Vector2(2, -2)])
	check(BreakOut.self_crosses(zig), "a path that crosses itself is caught")
	var sq := GlassStock.rect_poly(Vector2(12, 12))
	var cut := BreakOut.split_path(sq, BreakOut.extend_path(BreakOut.clean_trace(_arc(Vector2(6, 0), 5.0, PI * 0.9, PI * 0.1))))
	var tot := 0.0
	for q in cut:
		tot += absf(BreakOut.area(q))
	check(cut.size() == 2 and tot > 143.5 and tot <= 144.0, "a curved trace splits the sheet in two (%d, %.2f)" % [cut.size(), tot])
	var cleaned := BreakOut.clean_trace(_arc(Vector2(6, 6), 3.0, 0.0, 1.0, 200))
	check(cleaned.size() < 60 and cleaned.size() >= 3, "traces are thinned (%d points)" % cleaned.size())

	# --- on the bench ---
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
	await process_frame
	var sh: Dictionary = lv.sheets()[0]
	var idx := int(sh.placements[0].index)
	var b := SheetLayout.bounds_of(lv._placement(idx).poly_world)
	check(is_equal_approx(lv.blank_margin(), 0.25), "padding defaults to 1/4 in")
	check(lv.blank_zone(idx).size() >= 4 and lv.blank_box(idx).size.x < b.size.x + 0.6, "the padding hugs the outline")
	lv.set_rough_style("trace")
	check(lv.rough_style == "trace" and lv.tool_mode == "break", "T style switches to rough cut with traces")
	# through the piece: refused
	var thru := PackedVector2Array([b.get_center() + Vector2(0, -1), b.get_center() + Vector2(0.3, 1)])
	check(lv.apply_trace(thru).res == "piece", "a trace through a piece is refused")
	# a gentle bow below the pieces, end to end: ok, recorded
	var below := b.end.y + 0.6
	var bow := PackedVector2Array()
	for k in 21:
		var x := 0.5 + 11.0 * k / 20.0
		bow.append(Vector2(x, below + 0.25 * sin(PI * k / 20.0)))
	lv.trace_roll = 0.99
	var r1 := lv.apply_trace(bow)
	check(r1.res == "ok" and (sh.traces as Array).size() == 1 and lv.frags(sh).size() == 2, "a traced cut splits the glass (%s)" % r1.res)
	check(lv.cutting_started(), "traces count as cutting started")
	# a tight hook at the right, forced to fail: the break runs off straight, glass is lost
	var waste0 := lv.waste_area
	var hook := _arc(Vector2(10.5, 3.0), 0.5, PI, PI * 1.9, 30)
	var hook_path := PackedVector2Array([Vector2(10.0, 0.5)])
	hook_path.append_array(hook)
	lv.trace_roll = 0.0
	var r2 := lv.apply_trace(hook_path)
	check(r2.res == "failed" and r2.risk > 0.0, "a risky trace can run off (%s, %.2f)" % [r2.res, r2.risk])
	check(lv.waste_area > waste0, "the glass between the trace and the straight run-off is lost")
	check(lv.last_flash.begins_with("The break ran off"), "and it says so")
	# padding rule: hug the piece tightly with straight cuts and it is ready
	lv.trace_roll = -1.0
	lv.set_rough_style("line")
	preload("res://tests/helpers/rough_helper.gd").rough_cut(lv, idx)
	check(lv.blank_state(idx) == "ready", "straight cuts within the padding free a rectangle (%s)" % lv.blank_state(idx))
	c.queue_free()
	lv.queue_free()
	print("FAILED: %d" % failures if failures else "All tests passed.")
	quit(1 if failures else 0)
