extends SceneTree
## PieceInstance (the physical piece record) and the Cut pieces that feed it: cut_poly from the
## score traces, the grind allowance (free padding, undercut, proud), factory edges, unlimited
## relief cuts, stock-only blowouts, pressure grace and Designer's simple Cut.
##   godot --headless --path . --script res://tests/test_piece_instance.gd

var failures := 0


func check(cond: bool, label: String) -> void:
	if cond:
		print("  ok  ", label)
	else:
		failures += 1
		printerr("  FAIL ", label)


func _init() -> void:
	_test_shapes()
	_test_sheet_xform()
	_test_from_design()
	_test_roundtrip()
	_test_project_save()
	_test_cut_record()
	_test_allowance_free()
	_test_undercut()
	_test_proud()
	_test_factory_edge()
	_test_relief_cuts()
	_test_stock_blowout()
	_test_crack_stock()
	_test_pressure_grace()
	_test_simple_cut()
	await _test_main()
	print("FAILED: %d" % failures if failures else "All tests passed.")
	quit(1 if failures else 0)


static func _sq(o: Vector2, w: float) -> PackedVector2Array:
	return PackedVector2Array([o, o + Vector2(w, 0), o + Vector2(w, w), o + Vector2(0, w)])


static func _area(p: PackedVector2Array) -> float:
	return absf(ScoreLine.signed_area(p))


## Drives a whole cut. `shift` moves the cutter off each outline score line along its outward
## normal (negative = in toward the pattern); reliefs are traced on their line.
func _run(g: CutMinigame, shift := 0.0, pressure_ok := true, peak := true) -> void:
	var dt := 1.0 / 120.0
	var guard := 0
	while g.phase == CutMinigame.Phase.SCORE and guard < 40000:
		guard += 1
		var sc := g.current_score()
		if not g.cutter_down:
			g.cutter_move(g.cutter_anchor())
			g.cutter_press(g.cutter_anchor())
		var pts: PackedVector2Array = sc["pts"]
		var s := minf(float(sc["s"]) + 2.0 * dt, float(sc["length"]))
		var p := ScoreLine.point_at(pts, s)
		if not bool(sc["relief"]) and shift != 0.0:
			var n := ScoreLine.tangent_at(pts, s).orthogonal()
			if Geometry2D.is_point_in_polygon(p + n * 0.02, g.score_poly):
				n = -n
			p += n * shift
		g.set_pressure_held(g.pressure < (g.band_center if pressure_ok else g.band_low() - 0.05))
		g.cutter_move(p)
		g.step(dt)
	g.cutter_release()
	guard = 0
	while g.phase in [CutMinigame.Phase.BREAK_TOOL, CutMinigame.Phase.BREAK_TENSION, CutMinigame.Phase.BREAK_FX] and guard < 40000:
		guard += 1
		match g.phase:
			CutMinigame.Phase.BREAK_TOOL:
				g.choose_tool(String(g.current_break_score()["tool"]))
				g.tension_hold(true)
			CutMinigame.Phase.BREAK_TENSION:
				g.step(dt)
				var c := (g.target.x + g.target.y) * 0.5
				var hw := (g.target.y - g.target.x) * 0.5
				if (peak and absf(g.tension - c) <= hw * 0.5) or (not peak and g.tension > 0.3):
					g.tension_hold(false)
			CutMinigame.Phase.BREAK_FX:
				g.step(0.05)


func _game(poly: PackedVector2Array, info := {}, seed := 4321) -> CutMinigame:
	var g := CutMinigame.new()
	g.autostart_demo = false
	g.rng_seed = seed
	var gl := CutMinigame.demo_glass()
	gl.merge(info, true)
	g.start(poly, gl)
	return g


func _test_shapes() -> void:
	var d := _sq(Vector2.ZERO, 4.0)
	var t := PieceInstance.target_from_design(d, 1.0 / 32.0)
	check(absf(_area(t) - pow(4.0 - 1.0 / 32.0, 2)) < 1e-3, "target = design shrunk by half the foil gap each side (%.4f)" % _area(t))
	var t0 := PieceInstance.target_from_design(d, 0.0)
	check(_area(t0) == _area(d), "no foil gap keeps the design outline")
	var s := PieceInstance.score_from_target(d, 1.0 / 16.0)
	var expect := 16.0 + 4.0 * 4.0 / 16.0 + PI / 256.0
	check(absf(_area(s) - expect) < 0.01, "score_poly = target pushed out by the allowance, round joins (%.3f vs %.3f)" % [_area(s), expect])
	var clip := _sq(Vector2(-1, 0), 10.0)  # left factory edge at x = -1, bottom at y = 0
	var sc := PieceInstance.score_from_target(d, 1.0 / 16.0, clip)
	check(SheetLayout.bounds_of(sc).position.y >= -1e-4, "clip: no allowance past the factory edge")
	check(is_equal_approx(PieceInstance.score_from_target(d, 0.0).size(), d.size()), "allowance 0: score line is the pattern line")


func _test_sheet_xform() -> void:
	var design := PackedVector2Array([Vector2(1, 1), Vector2(4, 1), Vector2(3, 3.5)])
	for grain in [0.0, 30.0, 90.0]:
		var shape := SheetLayout.piece_shape(design, grain)
		var pl := SheetLayout.make_placement(0, shape, Vector2(2.0, 1.5), 37.0)
		var xf := PieceInstance.sheet_xform_for(design, grain, pl.xform)
		var on_sheet := xf * design
		var grown := Geometry2D.offset_polygon(on_sheet, SheetLayout.KERF * 0.5, Geometry2D.JOIN_MITER)[0]
		var ov := 0.0
		for x in Geometry2D.intersect_polygons(grown, pl.poly_world):
			ov += _area(x)
		check(absf(ov - _area(pl.poly_world)) < 0.01 and absf(_area(grown) - _area(pl.poly_world)) < 0.01,
			"sheet_xform (grain %d) puts the design exactly inside its Layout placement" % int(grain))
		var back := xf.affine_inverse() * on_sheet
		check(back[1].distance_to(design[1]) < 1e-4, "inverse sheet_xform brings sheet points back to the design frame")


func _test_from_design() -> void:
	var pi := PieceInstance.from_design(3, _sq(Vector2.ZERO, 2.0), {"glass_id": "g1"})
	check(pi.piece_id == 3 and pi.status == "design" and pi.instance_id != "", "design-filled record")
	check(pi.cut_poly == pi.target_poly and pi.current_poly == pi.target_poly, "stages filled with the design shape")
	check(pi.edge_tags.size() == pi.cut_poly.size(), "edge tags per cut_poly vertex")
	check(_area(pi.score_poly) > _area(pi.target_poly), "score_poly sits outside the target")
	check(String(pi.glass.get("glass_id", "")) == "g1", "glass carried")


func _test_roundtrip() -> void:
	var pi := PieceInstance.from_design(1, _sq(Vector2(1, 1), 3.0), {"glass_id": "cobalt", "color": Color("3f7fd9")})
	pi.status = "cut"
	pi.sheet_id = "cobalt#0"
	pi.sheet_xform = Transform2D(0.4, Vector2(2, 3)) * Transform2D(Vector2(1, 0), Vector2(0, -1), Vector2.ZERO)
	pi.flaws = [{"type": "undercut", "pos": Vector2(1.5, 2.0), "size": 0.3, "depth": 0.05}]
	pi.cracks = [PackedVector2Array([Vector2(1, 1), Vector2(2, 2)])]
	pi.edge_tags[0] = "factory"
	pi.cut = {"grade": "A", "total": 81.5}
	pi.flipped = true
	var d := pi.to_dict()
	var txt := JSON.stringify(d)
	var back := PieceInstance.from_dict(JSON.parse_string(txt))
	check(back.piece_id == 1 and back.instance_id == pi.instance_id and back.status == "cut", "ids and status survive JSON")
	check(back.sheet_xform.is_equal_approx(pi.sheet_xform), "sheet_xform (with its flip) survives")
	check(back.target_poly.size() == pi.target_poly.size() and back.target_poly[2].distance_to(pi.target_poly[2]) < 1e-3, "polygons survive")
	check(back.flaws.size() == 1 and back.flaws[0]["pos"] is Vector2 and (back.flaws[0]["pos"] as Vector2).distance_to(Vector2(1.5, 2)) < 1e-4, "flaw positions come back as Vector2")
	check(back.cracks.size() == 1 and back.edge_tags[0] == "factory" and back.flipped, "cracks, tags, flip survive")
	check(back.glass.get("color") is Color and (back.glass["color"] as Color).is_equal_approx(Color("3f7fd9")), "glass colour survives")
	check(String(back.cut.get("grade", "")) == "A", "cut summary survives")
	var packed := PieceInstance.pack({1: pi}, [PieceInstance.from_design(1, _sq(Vector2.ZERO, 1.0))])
	var un := PieceInstance.unpack(JSON.parse_string(JSON.stringify(packed)))
	check((un.live as Dictionary).has(1) and (un.waste as Array).size() == 1, "pack / unpack keeps live and waste records")
	check(((PieceInstance.unpack(null).live) as Dictionary).is_empty() and (PieceInstance.unpack([1, "x", {}]).live as Dictionary).is_empty(), "junk unpacks to nothing")


func _test_project_save() -> void:
	var p := ProjectData.new()
	var pi := PieceInstance.from_design(0, _sq(Vector2.ZERO, 2.0))
	p.piece_instances = PieceInstance.pack({0: pi})
	var path := "user://test_piece_instance.glassbench"
	check(p.save_to(path) == OK, "project with pieces saves")
	var q := ProjectData.load_from(path)
	var un := PieceInstance.unpack(q.piece_instances)
	check((un.live as Dictionary).has(0) and (un.live[0] as PieceInstance).instance_id == pi.instance_id, "pieces load back with the project")
	var old := ProjectData.from_dict({"name": "old", "width_in": 8, "height_in": 8})
	check(old.piece_instances.is_empty(), "an old save without pieces falls back to none")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func _test_cut_record() -> void:
	# a square piece placed on a sheet: Cut -> PieceInstance in the design frame
	var design := _sq(Vector2(0, 0), 3.0)
	var shape := SheetLayout.piece_shape(design, 0.0)
	var pl := SheetLayout.make_placement(0, shape, Vector2(3, 3), false)
	var xf := PieceInstance.sheet_xform_for(design, 0.0, pl.xform)
	var target := PieceInstance.target_from_design(design)
	var g := _game(xf * target, {"sheet_rect": Rect2(0, 0, 12, 12)})
	var got := {}
	g.finished.connect(func(r: Dictionary) -> void: got.merge(r))
	_run(g)
	check(g.phase == CutMinigame.Phase.RESULT and not got.is_empty(), "square piece cut clean")
	var cp: PackedVector2Array = got.get("cut_poly", PackedVector2Array())
	check(cp.size() >= 4, "result carries cut_poly from the traces (%d pts)" % cp.size())
	var tgt_on_sheet := xf * target
	var inside := 0.0
	for x in Geometry2D.intersect_polygons(cp, tgt_on_sheet):
		inside += _area(x)
	check(absf(inside - _area(tgt_on_sheet)) < 0.02, "cut_poly holds the whole pattern")
	check(_area(cp) > _area(tgt_on_sheet) + 0.3 and _area(cp) < _area(PieceInstance.score_from_target(tgt_on_sheet, 1.0 / 16.0)) + 0.15, "cut_poly is the pattern plus the padding (%.2f)" % _area(cp))
	check(float(got.get("undercut_frac", 1.0)) == 0.0 and int(got.get("undercut_flaws", 1)) == 0, "on the score line: no undercut")
	var pi := PieceInstance.from_cut(0, target, xf, "g#0", got, {"glass_id": "g"})
	check(pi.status == "cut" and pi.instance_id == String(got["instance_id"]), "record built from the cut")
	var local_in := 0.0
	for x in Geometry2D.intersect_polygons(pi.cut_poly, target):
		local_in += _area(x)
	check(absf(local_in - _area(target)) < 0.02, "cut_poly comes back in the design frame (covers the target)")
	check(pi.current_poly == pi.cut_poly and pi.edge_tags.size() == pi.cut_poly.size(), "current_poly starts as cut_poly; tags per vertex")
	check(pi.flaws_of("undercut").is_empty(), "no undercut flaws recorded")
	g.free()


func _test_allowance_free() -> void:
	var g := _game(_sq(Vector2(2, 2), 3.0))
	var got := {}
	g.finished.connect(func(r: Dictionary) -> void: got.merge(r))
	_run(g, -g.allowance * 0.5)  # wander halfway into the padding
	check(not got.is_empty() and float(got.get("allowance_penalty", 1.0)) == 0.0, "cutting into the allowance is free")
	check(float(got.get("accuracy", 0.0)) >= 99.0, "and keeps full accuracy (%.1f)" % float(got.get("accuracy", 0.0)))
	g.free()


func _test_undercut() -> void:
	var g := _game(_sq(Vector2(2, 2), 3.0))
	var got := {}
	g.finished.connect(func(r: Dictionary) -> void: got.merge(r))
	_run(g, -(g.allowance + 0.1))  # 0.1 in inside the pattern line
	check(float(got.get("undercut_frac", 0.0)) > 0.6, "cutting past the pattern line is an undercut (%.2f)" % float(got.get("undercut_frac", 0.0)))
	check(int(got.get("undercut_flaws", 0)) >= 1, "undercut flaws recorded (%d)" % int(got.get("undercut_flaws", 0)))
	var fl: Array = got.get("flaws", [])
	var uc := fl.filter(func(f: Dictionary) -> bool: return f.type == "undercut")
	check(not uc.is_empty() and float(uc[0].depth) > 0.05 and float(uc[0].size) > 0.5, "flaw has depth and length (%s)" % [str(uc[0]) if not uc.is_empty() else "-"])
	check(float(got.get("allowance_penalty", 0.0)) >= 30.0 * 0.6, "Cut score pays -30 x fraction, -3 each (%.1f)" % float(got.get("allowance_penalty", 0.0)))
	check(not bool(got.get("perfect", true)), "an undercut run is never perfect")
	var pi := PieceInstance.from_cut(0, g.piece, Transform2D.IDENTITY, "", got)
	check(not pi.flaws_of("undercut").is_empty(), "undercut flaw lands on the PieceInstance")
	check(_area(pi.cut_poly) < _area(g.piece), "undercut piece is smaller than the pattern")
	g.free()


func _test_proud() -> void:
	var g := _game(_sq(Vector2(2, 2), 3.0))
	var got := {}
	g.finished.connect(func(r: Dictionary) -> void: got.merge(r))
	_run(g, 0.2)  # well out past the band
	check(float(got.get("proud_frac", 0.0)) > 0.6 and float(got.get("undercut_frac", 1.0)) == 0.0, "far outside reads as proud (%.2f)" % float(got.get("proud_frac", 0.0)))
	check(float(got.get("allowance_penalty", 0.0)) > 5.0, "proud costs a small penalty (%.1f)" % float(got.get("allowance_penalty", 0.0)))
	g.free()


func _test_factory_edge() -> void:
	# the pattern's bottom edge lies on the sheet's bottom factory edge (y = 12)
	var sq := _sq(Vector2(4, 9.97), 2.0)  # bottom edge at y = 11.97
	var g := _game(sq, {"sheet_rect": Rect2(0, 0, 12, 12)})
	var n_fact := 0
	for e in g.edges:
		if bool(e["factory"]):
			n_fact += 1
	check(n_fact == 1, "one edge on the factory edge")
	check(g.scores.size() == g.edges.size() - 1, "the factory edge needs no score")
	var got := {}
	g.finished.connect(func(r: Dictionary) -> void: got.merge(r))
	_run(g)
	var tags: PackedStringArray = got.get("edge_tags", PackedStringArray())
	check(tags.has("factory") and tags.has("scored"), "cut_poly edges tagged factory and scored (%s)" % str(tags).left(80))
	var cp: PackedVector2Array = got.get("cut_poly", PackedVector2Array())
	check(SheetLayout.bounds_of(cp).end.y <= 12.0 + 1e-3 and SheetLayout.bounds_of(cp).end.y >= 11.99, "factory side of the piece is the sheet edge")
	var g2 := _game(sq, {"sheet_rect": Rect2(0, 0, 12, 12), "factory": false})
	check(g2.scores.size() == g2.edges.size(), "an offcut's rect edge is scored like any other")
	g.free()
	g2.free()


func _test_relief_cuts() -> void:
	var g := _game(CutMinigame.demo_piece())
	check(g.phase == CutMinigame.Phase.RELIEF, "inside curve prompts for reliefs")
	var ei := -1
	for i in g.edges.size():
		if bool(g.edges[i]["needs_relief"]):
			ei = i
	var rec := int(g.edges[ei]["relief_rec"])
	check(g.relief_total() == rec, "starts at the suggested count (%d)" % rec)
	var risks: Array = []
	for n in 9:
		risks.append(float(g.relief_preview(ei, n)["risk"]))
	var down := true
	for n in 8:
		if risks[n + 1] > risks[n] + 1e-6:
			down = false
	check(down and risks[0] > risks[1] and risks[1] > risks[rec] - 1e-6, "each relief lowers the risk (%s)" % str(risks.map(func(x: float) -> int: return roundi(x * 100))))
	var drop1: float = risks[0] - risks[1]
	var drop_late: float = risks[rec] - risks[rec + 1]
	check(drop1 > drop_late, "diminishing returns")
	var tight := {"kind": "concave", "tightness": 1.2, "needs_relief": true, "relief_rec": 2}
	var vals: Array = []
	for n in 12:
		tight["relief_count"] = n
		vals.append(ScoreLine.blowout_probability(tight))
	var floor_v := maxf(0.0, 1.2 - 0.4) * 0.25 * ScoreLine.RELIEF_FLOOR
	check(vals[4] < vals[2] and vals[11] >= floor_v - 1e-4 and vals[11] - floor_v < 0.01, "tight curve: past the suggested count it keeps falling to a floor (%.3f -> %.3f)" % [vals[2], vals[11]])
	check(ScoreLine.relief_minimized(11, 2, 0.9, 0.2) and not ScoreLine.relief_minimized(1, 2, 0.9, 0.2), "minimized only once more would not help")
	var before := g.relief_total()
	var rei := -1
	for k in g.relief_counts:
		rei = int(k)
	var first_more := g.relief_more()
	check(first_more == before + 1 or bool(g.relief_preview(rei, before)["minimized"]), "+ adds a relief score until the curve is as safe as it gets")
	for k in 30:
		g.relief_more()
	var pv: Dictionary = g.relief_preview(rei)
	check(g.relief_total() <= CutMinigame.relief_max() and bool(pv["minimized"]), "capped at relief_max (%d) or once the risk shows 0%%" % CutMinigame.relief_max())
	check(roundi(float(g.relief_preview(rei, maxi(0, g.relief_total() - 1))["risk"]) * 100.0) > 0 or g.relief_total() == 0, "no relief added past 0%")
	g.set_relief_count(5)
	check((g.edges[ei]["reliefs"] as Array).size() == 5, "relief lines follow the count")
	g.relief_less()
	check(g.relief_total() == 4, "- takes one away")
	g.choose_relief(true)
	var n_rel := 0
	for sc in g.scores:
		if bool(sc["relief"]):
			n_rel += 1
	check(n_rel == 4 and g.scores.size() == 8, "each relief is one more score (4 edges + 4 reliefs)")
	var got := {}
	g.finished.connect(func(r: Dictionary) -> void: got.merge(r))
	g.blowout.connect(func(r: Dictionary) -> void: got.merge(r))
	_run(g)
	check(int(got.get("breaks", 0)) == 8 or bool(got.get("cracked", false)), "and one more break (%d breaks)" % int(got.get("breaks", 0)))
	check(int(got.get("relief_count", 0)) == 4, "result counts the reliefs")
	var conc := {}
	for sc in g.scores:
		if String(sc["kind"]) == "concave":
			conc = sc
	g.relief_counts[ei] = 1
	var p1 := ScoreLine.blowout_probability(g.break_factors(conc, 1.0, ScoreLine.TOOL_GROZING))
	g.relief_counts[ei] = 4
	var p4 := ScoreLine.blowout_probability(g.break_factors(conc, 1.0, ScoreLine.TOOL_GROZING))
	check(p4 < p1, "in-game break risk uses the relief count (%.2f < %.2f)" % [p4, p1])
	g.free()


func _test_stock_blowout() -> void:
	var g := _game(_sq(Vector2(2, 2), 3.0), {"risk": 1000.0})
	g.force_crack_side = "stock"
	var got := {}
	var blew := [false]
	g.finished.connect(func(r: Dictionary) -> void: got.merge(r))
	g.blowout.connect(func(_r: Dictionary) -> void: blew[0] = true)
	_run(g, 0.0, true, false)  # early releases on a risky job: every break blows
	check(not blew[0] and g.phase == CutMinigame.Phase.RESULT, "a stock-only blowout keeps the piece")
	check(int(got.get("stock_cracks", 0)) >= 1 and not bool(got.get("cracked", true)), "stock cracks reported (%d), piece not cracked" % int(got.get("stock_cracks", 0)))
	var lines: Array = got.get("stock_crack_lines", [])
	check(not lines.is_empty() and not g.crack_hits_piece(lines), "the crack lines stay off the piece")
	check(int(got.get("clean_breaks", 99)) < int(got.get("breaks", 0)), "stock blowouts are not clean breaks")
	check(not bool(got.get("perfect", true)), "and never perfect")
	g.free()
	var h := _game(_sq(Vector2(2, 2), 3.0), {"risk": 1000.0})
	h.force_crack_side = "piece"
	var cracked := [false]
	h.blowout.connect(func(_r: Dictionary) -> void: cracked[0] = true)
	_run(h, 0.0, true, false)
	check(cracked[0] and h.phase == CutMinigame.Phase.CRACKED and h.crack_hits_piece(h.crack_lines), "a crack into the piece still ruins it")
	h.free()
	# unforced: relief blowouts mostly run into the waste
	var k := _game(CutMinigame.demo_piece())
	var stock := 0
	var into := 0
	k.choose_relief(true)
	var rel: Dictionary = {}
	for sc in k.scores:
		if bool(sc["relief"]):
			rel = sc
	for i in 300:
		if k._crack_into_piece(rel):
			into += 1
		else:
			stock += 1
	check(stock > into, "relief blowouts mostly crack the stock (%d vs %d)" % [stock, into])
	k.free()


func _test_crack_stock() -> void:
	var sheet := GlassStock.new_sheet("g", Vector2(12, 12))
	var r := GlassStock.crack_stock(sheet, PackedVector2Array([Vector2(0.0, 6.0), Vector2(1.0, 6.1), Vector2(2.0, 6.0)]))
	check((r.remaining as Array).size() == 2, "a crack runs to the far edge and splits the sheet (%d parts)" % (r.remaining as Array).size())
	check(float(r.lost) > 0.3 and float(r.lost) < 2.0, "a thin strip of glass is lost (%.2f sq in)" % float(r.lost))
	var drawn := 0
	for it in r.remaining:
		drawn += (it.get("cracks", []) as Array).size()
	check(drawn >= 1, "the crack is drawn on the parts")
	var with_crack: Dictionary = r.remaining[0] if not (r.remaining[0].get("cracks", []) as Array).is_empty() else r.remaining[1]
	var saved := GlassStock.from_dict(JSON.parse_string(JSON.stringify(GlassStock.to_dict(with_crack))))
	check((saved.get("cracks", []) as Array).size() == (with_crack.cracks as Array).size(), "cracks survive save / load")
	var corner := GlassStock.crack_stock(sheet, PackedVector2Array([Vector2(11.0, 11.0), Vector2(11.5, 11.6)]))
	var total := 0.0
	for it in corner.remaining:
		total += GlassStock.usable_area(it)
	check(total < 144.0 and total > 140.0, "a corner crack shrinks the sheet a little (%.1f sq in left)" % total)


func _test_pressure_grace() -> void:
	var g := _game(_sq(Vector2(2, 2), 3.0))
	var states: Array = []
	g.pressure_feel.connect(func(st: String, _p: float) -> void: states.append(st))
	check(g.pressure_state == "good" and g.edge_proximity == 0.0, "feel starts good")
	var sc := g.current_score()
	g.cutter_press(g.cutter_anchor())
	var dt := 1.0 / 120.0
	var t := 0.0
	var pts: PackedVector2Array = sc["pts"]
	g.step(dt)
	check(g.edge_proximity < 0.3, "at the band centre proximity is low (%.2f)" % g.edge_proximity)
	# drop well under the band and hold it there
	var light_at := -1.0
	while t < 1.0:
		g.pressure = g.band_low() - 0.08
		g.cutter_move(ScoreLine.point_at(pts, minf(float(sc["s"]) + 1.0 * dt, float(sc["length"]) - 0.2)))
		g.step(dt)
		t += dt
		var smp: Array = sc["samples"]
		if light_at < 0.0 and not smp.is_empty() and int(smp[smp.size() - 1]["st"]) == ScoreLine.ST_LIGHT:
			light_at = t
	check(g.pressure_state == "light" and g.out_of_band_side == -1 and is_equal_approx(g.edge_proximity, 1.0), "out of band: state light, side -1, proximity 1")
	check(states.has("light"), "pressure_feel signal fired")
	check(light_at >= CutMinigame.PRESSURE_GRACE - 0.02 and light_at <= CutMinigame.PRESSURE_GRACE + 0.06, "samples only skip after the grace (%.2f s)" % light_at)
	var graced := (sc["samples"] as Array).filter(func(x: Dictionary) -> bool: return x.get("grace", false))
	check(not graced.is_empty(), "grace samples marked")
	check(g.grace_left == 0.0, "grace used up")
	g.pressure = g.band_center
	g.step(dt)
	check(g.pressure_state == "good" and g.grace_left == 1.0, "back in the band resets the grace")
	g.free()


func _test_simple_cut() -> void:
	var g := CutMinigame.new()
	g.autostart_demo = false
	g.simple_mode = true
	g.rng_seed = 5
	var gl := CutMinigame.demo_glass()
	gl["risk"] = 1000.0
	g.start(CutMinigame.demo_piece(), gl)
	check(g.phase == CutMinigame.Phase.SCORE, "simple Cut skips the relief prompt")
	var got := {}
	g.finished.connect(func(r: Dictionary) -> void: got.merge(r))
	_run(g, 0.0, false)  # no pressure handling at all
	check(g.phase == CutMinigame.Phase.RESULT, "trace only: no pliers, straight to the result")
	check(float(got.get("gap_in", 1.0)) == 0.0 and int(got.get("crush", 1)) == 0, "no pressure: no skips or chips")
	check(int(got.get("clean_breaks", 0)) == int(got.get("breaks", -1)) and not bool(got.get("cracked", true)), "no blowouts even on a risky job")
	check(bool(got.get("simple", false)) and (got.get("cut_poly", PackedVector2Array()) as PackedVector2Array).size() >= 3, "the trace still becomes cut_poly")
	check(g.pressure_state == "good", "no pressure feel in simple mode")
	g.free()
	var h := CutMinigame.new()
	h.autostart_demo = false
	h.simple_mode = true
	h.start(_sq(Vector2(2, 2), 3.0), CutMinigame.demo_glass())
	var res := {}
	h.finished.connect(func(r: Dictionary) -> void: res.merge(r))
	_run(h, -(h.allowance + 0.1))
	check(int(res.get("undercut_flaws", 0)) >= 1, "simple Cut keeps the undercut rule")
	h.free()


## Through main: a cut makes main.piece_instances[i] in the design frame, saved with the project.
func _test_main() -> void:
	root.size = Vector2i(1440, 900)
	var m: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(m)
	for i in 10:
		await process_frame
	var prev_mode: String = m.mode
	var c: DesignCanvas = m.canvas
	m.set_mode("designer")
	c.project.shapes.append({"type": "line", "a": Vector2(4, 0), "b": Vector2(4, 8), "layer": 0})
	c.project.shapes.append({"type": "line", "a": Vector2(0, 4), "b": Vector2(8, 4), "layer": 0})
	c.shapes_changed.emit()
	c.refresh_pieces()
	var lib: Array = m.library
	for p in [Vector2(2, 2), Vector2(6, 2), Vector2(2, 6), Vector2(6, 6)]:
		c.assign_glass(p, lib[0].id)
	m.step_buttons[3].pressed.emit()  # Designer auto layout
	await process_frame
	m.set_mode("artisan")
	m.ribbon_action("cut")
	await process_frame
	var q: Array = m.cut_queue()
	check(q.size() == 4 and q[0].get("xform") is Transform2D, "cut queue carries each placement's xform")
	var it: Dictionary = q[0]
	var idx := int(it.index)
	var g: CutMinigame = m.cut_piece_start(idx)
	check(g != null and not g.simple, "Artisan Cut is the full minigame")
	var design: PackedVector2Array = c.pieces[idx].poly
	var target := PieceInstance.target_from_design(design)
	check(absf(_area(g.piece) - _area(target)) < 0.01 and _area(g.piece) < _area(it.poly), "minigame gets the target (not the kerf-grown layout shape) on the sheet")
	g.rng_seed = 77
	g.recut()
	if g.phase == CutMinigame.Phase.RELIEF:
		g.choose_relief(true)
	_run(g)
	if g.phase == CutMinigame.Phase.CRACKED:
		g.begin_repair()
		for cl in g.crack_lines.duplicate():
			for k in (cl as PackedVector2Array).size() - 1:
				if g.phase == CutMinigame.Phase.REPAIR:
					g.repair_lay(cl[k], cl[k + 1])
	var pi: PieceInstance = m.piece_instances.get(idx, null)
	check(pi != null and pi.status == "cut" and pi.piece_id == idx, "main.piece_instances holds the cut piece")
	if pi != null:
		var ov := 0.0
		for x in Geometry2D.intersect_polygons(pi.cut_poly, pi.target_poly):
			ov += _area(x)
		check(absf(ov - _area(pi.target_poly)) < 0.05 and _area(pi.cut_poly) < _area(pi.target_poly) * 1.25, "cut_poly sits on the target in the design frame")
		check(pi.target_poly[0].distance_to(target[0]) < 1e-3, "target_poly is the design shrunk by half the foil gap")
		check(pi.sheet_id.begins_with(String(it.glass_id)), "sheet id recorded (%s)" % pi.sheet_id)
		check((pi.sheet_xform * pi.target_poly)[0].distance_to(g.piece[0]) < 0.01, "sheet_xform maps the record back onto the sheet")
	var other := int(q[1].index)
	var dpi: PieceInstance = m.piece_instance(other)
	check(dpi != null and dpi.status == "design" and m.piece_instances.has(other), "an uncut piece gets a design-filled record")
	var first_id := pi.instance_id if pi != null else ""
	m.cut_close()
	var path := "user://test_pi_main.glassbench"
	m._write(path)
	var loaded := ProjectData.load_from(path)
	check(loaded != null and (PieceInstance.unpack(loaded.piece_instances).live as Dictionary).has(idx), "the pieces are saved in the project file")
	m.open_project_path(path)
	var back: PieceInstance = m.piece_instances.get(idx, null)
	check(back != null and back.instance_id == first_id and back.cut_poly.size() >= 3, "and come back when the project opens")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	m.set_mode(prev_mode)
	m.queue_free()
	await process_frame
