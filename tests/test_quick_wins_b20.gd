extends SceneTree
## Batch 20 quick wins: Esc cancels the shape then the tool, the Properties dock opens itself
## for trace guides / photo / tool options, dock help text, bigger ribbon buttons, F4 cost
## estimate, grain-free glass, and the Layout auto-place options. Run with:
##   godot --headless --path . --script res://tests/test_quick_wins_b20.gd

var failures := 0


func _init() -> void:
	_esc_unit()
	_grain_rule()
	_sheet_layout_options()
	root.size = Vector2i(1440, 900)
	var m: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(m)
	for i in 8:
		await process_frame
	await _esc_main(m)
	await _props_dock(m)
	_help_text(m)
	await _ribbon_size(m)
	_costs(m)
	await _layout_options(m)
	root.remove_child(m)
	m.free()
	print("FAILED: %d" % failures if failures else "All tests passed.")
	quit(1 if failures else 0)


func check(cond: bool, label: String) -> void:
	if cond:
		print("  ok  ", label)
	else:
		failures += 1
		printerr("  FAIL ", label)


func _key(code: Key, ch := "") -> InputEventKey:
	var k := InputEventKey.new()
	k.pressed = true
	k.keycode = code
	if ch != "":
		k.unicode = ch.unicode_at(0)
	return k


# ---------- 1. Esc ----------

func _esc_unit() -> void:
	var c := DesignCanvas.new()
	# every draw tool: one click (or the tool's first step), Esc keeps the tool, Esc again leaves it
	for t in ["line", "polyline", "line_al", "spline", "spline_cv", "box", "box_center", "box_3p", "circle", "circle_d", "circle_2p", "circle_3p", "arc", "arc_sce", "arc_cse", "dist", "angle", "radius", "area"]:
		c.set_tool(t)
		c.click_at(Vector2(1, 1), false, true)
		var pending: bool = c.has_pending_input()
		c.cancel()
		var kept: bool = c.tool == ("dist" if t == "dist" else t) and c._clicks.is_empty() and not c.has_pending_input()
		c.cancel()
		check((not pending or kept) and c.tool == "select", "Esc on %s: first drops the shape (pending %s), then puts the tool down" % [t, pending])
	# a finished circle: nothing pending, one Esc goes back to the pointer
	c.set_tool("circle")
	c.click_at(Vector2(4, 4), false, true)
	c.click_at(Vector2(5, 4), false, true)
	check(c.project.shapes.size() == 1 and not c.has_pending_input(), "circle finished: nothing pending")
	c.cancel()
	check(c.tool == "select", "Esc right after finishing a shape returns to the pointer")
	# typed text counts as in progress
	c.set_tool("circle")
	c.set_input_buffer("3,4")
	c.cancel()
	check(c.tool == "circle" and c._buf == "", "Esc clears typed text and keeps the tool")
	# polyline mid chain: Esc ends the chain, keeps the segments and the tool
	c.set_tool("polyline")
	for p in [Vector2(0, 0), Vector2(2, 0), Vector2(2, 2)]:
		c.click_at(p, false, true)
	var n := c.project.shapes.size()
	c.cancel()
	check(c.tool == "polyline" and c.project.shapes.size() == n and c._clicks.is_empty(), "polyline: Esc ends the chain, keeps segments and the tool")
	# polygon at the I / C prompt, and in edge mode
	c.set_tool("polygon")
	c.set_polygon_sides(6)
	c.click_at(Vector2(6, 6), false, true)
	check(c.polygon_stage() == "mode", "polygon: center picked")
	c.cancel()
	check(c.tool == "polygon" and c.polygon_stage() == "center" and c._clicks.is_empty(), "polygon: Esc drops the half polygon, back to the center prompt")
	c.polygon_option("e")
	c.cancel()
	check(c.tool == "polygon" and c.polygon_stage() == "center", "polygon edge mode: Esc backs out to the center prompt")
	c.cancel()
	check(c.tool == "select", "polygon: Esc with nothing pending leaves the tool")
	# angle + length with a typed angle
	c.set_tool("line_al")
	c.click_at(Vector2(1, 1), false, true)
	c.set_input_buffer("30")
	c.commit_input()
	c.cancel()
	check(c.tool == "line_al" and c._line_ang == null and c._clicks.is_empty(), "angle+length: Esc drops the start and angle")
	c.free()


func _esc_main(m: Node) -> void:
	var c: DesignCanvas = m.canvas
	m.show_step(0)
	m._pick_tool("circle")
	await process_frame
	c.click_at(Vector2(3, 3), false, true)
	m._unhandled_key_input(_key(KEY_ESCAPE))
	check(c.tool == "circle" and c._clicks.is_empty() and m.tool_buttons["circle"].button_pressed, "main Esc mid-circle: circle tool stays")
	m._unhandled_key_input(_key(KEY_ESCAPE))
	check(c.tool == "select" and m.tool_buttons["select"].button_pressed, "main Esc again: back to the pointer")
	# tutorial running: Esc still reaches the canvas
	if m.has_method("start_tutorial"):
		var tut: Node = m.start_tutorial(0)
		await process_frame
		m._pick_tool("line")
		c.click_at(Vector2(1, 1), false, true)
		root.push_input(_key(KEY_ESCAPE))  # the real path: viewport -> tutorial -> main
		await process_frame
		check(tut.active and c.tool == "line" and c._clicks.is_empty(), "with the tour on, Esc drops the line in progress")
		root.push_input(_key(KEY_ESCAPE))
		await process_frame
		check(tut.active and c.tool == "select", "with the tour on, a second Esc puts the tool down")
		if tut.has_method("finish"):
			tut.finish()
		elif tut.has_method("skip"):
			tut.skip()
		await process_frame


# ---------- 2. Properties dock opens itself ----------

func _props_dock(m: Node) -> void:
	m.show_step(0)
	m._pick_tool("select")
	m.set_props_dock_collapsed(true)  # the user's choice: collapsed (saved)
	await process_frame
	check(m.props_dock_collapsed(), "dock collapsed by the user")
	m.toggle_guide_card()
	await process_frame
	check(m.guide_card.visible and not m.props_dock_collapsed(), "Trace guides opens the collapsed dock")
	check(m._load_setting("props_dock", "") == "collapsed", "the saved collapse choice is untouched")
	m.toggle_guide_card()
	await process_frame
	check(not m.guide_card.visible and m.props_dock_collapsed(), "closing Trace guides folds the dock back")
	m._pick_tool("offset")
	await process_frame
	check(m.opt_box.visible and not m.props_dock_collapsed(), "a tool with options opens the dock")
	m._pick_tool("line")
	await process_frame
	check(m.props_dock_collapsed(), "a tool without options folds it back")
	m._pick_tool("offset")
	await process_frame
	m.props_collapse.pressed.emit()  # the user collapses it by hand while it is open
	await process_frame
	check(m.props_dock_collapsed() and m._load_setting("props_dock", "") == "collapsed", "the arrow still works and saves")
	m.props_collapse.pressed.emit()
	await process_frame
	check(not m.props_dock_collapsed() and m._load_setting("props_dock", "") == "open", "arrow opens and saves open")
	m._pick_tool("line")
	await process_frame
	check(not m.props_dock_collapsed(), "an open-by-choice dock stays open")
	m.set_props_dock_collapsed(false)
	m._pick_tool("select")


# ---------- 3. help text ----------

func _help_text(m: Node) -> void:
	var t: String = m.COMMON_KEYS
	check(not t.contains("F1"), "dock help: no F1 line")
	check(not t.contains("V pointer") and not t.contains("B rectangle"), "dock help: no ribbon hotkey list")
	check(not t.contains("—"), "dock help: no em dashes")
	for s in ["3,4", "@2,0", "@5<45", "12*2", "radius", "L line", "TR trim", "F2", "repeats", "Esc"]:
		check(t.contains(s), "dock help mentions %s" % s)


# ---------- 4. ribbon buttons ----------

func _ribbon_size(m: Node) -> void:
	check(Ribbon.BTN == 32, "ribbon tool buttons are 32 px (2 px up from 30)")
	var r = m.ribbon
	var ref := Vector2.ZERO
	var same := true
	for s in [0, 1, 2, 3, 0]:
		m.show_step(s)
		for i in 3:
			await process_frame
		for id in r.tool_buttons:
			var b: Button = r.tool_buttons[id]
			if not b.is_visible_in_tree():
				continue
			if ref == Vector2.ZERO:
				ref = b.size
			same = same and b.size == ref
	check(ref.x >= 32 and ref.y >= 32 and same, "every visible tool button has the same size on every step (%s)" % ref)
	m.show_step(0)
	await process_frame
	var bs: Button = r.tool_buttons.get("circle")
	if bs and bs.has_node("Badge"):
		var badge: Control = bs.get_node("Badge")
		check(badge.position.x + badge.size.x <= bs.size.x and badge.position.y + badge.size.y <= bs.size.y, "+ badge sits inside the bigger button")


# ---------- 5. F4 costs ----------

func _costs(m: Node) -> void:
	var c: DesignCanvas = m.canvas
	c.load_project(ProjectData.new())
	c.project.width_in = 12.0
	c.project.height_in = 12.0
	c.add_shape({"type": "line", "a": Vector2(6, 0), "b": Vector2(6, 12)})
	c.refresh_pieces()
	check(c.pieces.size() == 2, "two 6x12 pieces")
	var lib: Array = m.library
	var gid := String(lib[0].id)
	for pc in c.pieces:
		c.assign_glass(GlassAssign.interior_point(pc.poly), gid)
	var e := StatsOverlay.cost_estimate(c, lib)
	var price := Economy.sheet_price(lib[0], "12x12")
	check(is_equal_approx(snappedf(e.glass_area, 0.01), snappedf(price, 0.01)), "glass by area: 1 sq ft of a 12x12 sheet's price (%.2f vs %.2f)" % [e.glass_area, price])
	check(e.sheets == 2 and is_equal_approx(e.glass_sheets, price * 2), "by whole sheets: 144 in² at 70%% yield needs 2 sheets")
	check(e.foil > 0.0 and e.solder > 0.0 and e.total > e.glass_sheets, "foil, solder and total are costed")
	m.set_stats_overlay(true, false)
	var rows: Array = m.stats_overlay.rows()
	var labels := rows.map(func(r: Array) -> String: return String(r[0]))
	for l in ["Glass (per sq ft)", "Foil", "Solder", "Est. total"]:
		check(labels.has(l), "F4 shows %s" % l)
	m.set_stats_overlay(false, false)


# ---------- 6. grain ----------

func _grain_rule() -> void:
	check(not GlassLibrary.has_grain({"type": "transparent", "texture": "smooth", "opacity": "clear"}), "smooth clear cathedral is grain-free")
	check(GlassLibrary.has_grain({"type": "streaky", "texture": "smooth", "opacity": "clear"}), "streaky clear has grain")
	check(GlassLibrary.has_grain({"type": "clear textured", "texture": "ripple", "opacity": "clear"}), "ripple has grain")
	check(GlassLibrary.has_grain({"type": "opalescent", "texture": "smooth", "opacity": "opaque"}), "opal has grain")
	check(GlassLibrary.has_grain({"type": "wispy", "texture": "smooth", "opacity": "semi"}), "wispy has grain")
	check(not GlassLibrary.has_grain({"type": "opalescent", "opacity": "opaque", "grain": false}), "an explicit grain: false wins")
	check(JobSummary.grain_ok({"xform": Transform2D(PI / 2.0, Vector2.ZERO), "grain_free": true}), "grain-free placements always count as on grain")
	check(not JobSummary.grain_ok({"xform": Transform2D(PI / 2.0, Vector2.ZERO)}), "grain placements turned 90 are off grain")


# ---------- 7. auto-place options ----------

func _rect(w: float, h: float) -> PackedVector2Array:
	return PackedVector2Array([Vector2(0, 0), Vector2(w, 0), Vector2(w, h), Vector2(0, h)])


func _min_gap(sheet: Dictionary) -> float:
	var best := INF
	var pls: Array = sheet.placements
	for i in pls.size():
		for j in range(i + 1, pls.size()):
			var a := SheetLayout.bounds_of(pls[i].poly_world)
			var b := SheetLayout.bounds_of(pls[j].poly_world)
			var dx := maxf(0.0, maxf(a.position.x - b.end.x, b.position.x - a.end.x))
			var dy := maxf(0.0, maxf(a.position.y - b.end.y, b.position.y - a.end.y))
			best = minf(best, maxf(dx, dy))
	return best


func _sheet_layout_options() -> void:
	var items := {"g": [{"index": 0, "poly": _rect(3, 3)}, {"index": 1, "poly": _rect(3, 3)}, {"index": 2, "poly": _rect(3, 3)}]}
	var tight := SheetLayout.auto_layout(items, Vector2(12, 12), true, 0.25)
	var loose := SheetLayout.auto_layout(items, Vector2(12, 12), true, 0.25, {}, 0.5)
	check(_min_gap(tight["g"][0]) < 0.01, "no spacing: pieces pack touching")
	check(_min_gap(loose["g"][0]) >= 0.5 - 1e-3, "spacing 0.5: pieces keep 0.5 in apart (%.3f)" % _min_gap(loose["g"][0]))
	check(SheetLayout.validate(loose["g"][0], 0.25).overlaps.is_empty(), "spaced layout has no overlaps")
	var flush := SheetLayout.auto_layout(items, Vector2(12, 12), true, 0.0)
	check(SheetLayout.bounds_of(flush["g"][0].placements[0].poly_world).position == Vector2.ZERO, "flush: first piece sits in the factory corner")
	# a long strip only fits turned 90 on a 4 x 10 sheet
	var strip := {"g": [{"index": 0, "poly": _rect(9, 2)}]}
	var keep := SheetLayout.auto_layout(strip, Vector2(4, 10), "keep", 0.0)
	var quarter := SheetLayout.auto_layout(strip, Vector2(4, 10), SheetLayout.turns_for("quarter"), 0.0)
	var kp: Dictionary = keep["g"][0].placements[0]
	var qp: Dictionary = quarter["g"][0].placements[0]
	check(not SheetLayout.validate(keep["g"][0]).out_of_bounds.is_empty(), "keep grain: the strip cannot fit the narrow sheet")
	check(SheetLayout.validate(quarter["g"][0]).out_of_bounds.is_empty() and is_equal_approx(fmod(SheetLayout.rot_deg(qp.xform), 180.0), 90.0), "90 degree turns: the strip fits turned (%.0f)" % SheetLayout.rot_deg(qp.xform))
	check(kp != null, "keep placement exists")


func _layout_options(m: Node) -> void:
	var c: DesignCanvas = m.canvas
	var lib: Array = m.library
	var clear_id := ""
	var grain_id := ""
	for g in lib:
		if clear_id == "" and not GlassLibrary.has_grain(g):
			clear_id = String(g.id)
		if grain_id == "" and GlassLibrary.has_grain(g):
			grain_id = String(g.id)
	check(clear_id != "" and grain_id != "", "library has grain-free and grain glass")
	c.load_project(ProjectData.new())
	c.project.width_in = 6.0
	c.project.height_in = 6.0
	c.add_shape({"type": "line", "a": Vector2(2, 0), "b": Vector2(2, 6)})
	c.add_shape({"type": "line", "a": Vector2(4, 0), "b": Vector2(4, 6)})
	c.refresh_pieces()
	for pc in c.pieces:
		c.assign_glass(GlassAssign.interior_point(pc.poly), grain_id)
	m.set_mode("designer")
	m.show_step(3)
	for i in 3:
		await process_frame
	var lv = m.layout_view
	check(lv.find_child("AutoOptions", true, false) != null, "auto-place options row is there")
	check(lv.find_child("GapSlider", true, false) is HSlider and lv.find_child("OrientOption", true, false) is OptionButton and lv.find_child("FlushEdges", true, false) is CheckBox, "spacing slider, orientation and flush toggle")
	lv.auto_layout()
	check(lv.auto_place, "auto-place is on after an auto layout")
	var r0: int = lv.repacks
	var s: HSlider = lv.find_child("GapSlider", true, false)
	s.value = 0.125
	s.value = 0.25
	s.value = 0.375
	check(lv.repacks == r0, "slider drag: no re-pack yet (debounced)")
	await create_timer(lv.REPACK_DELAY + 0.15).timeout
	check(lv.repacks == r0 + 1, "one re-pack after the slider settles (%d)" % (lv.repacks - r0))
	var sh: Dictionary = lv.layout()[grain_id][0]
	check(sh.placements.size() >= 2 and _min_gap(sh) >= 0.375 - 1e-3 and _min_gap(sh) < 1.0, "live re-pack keeps the new spacing (%.3f)" % _min_gap(sh))
	lv.set_flush_edges(true)
	await create_timer(lv.REPACK_DELAY + 0.15).timeout
	sh = lv.layout()[grain_id][0]
	var lo := Vector2(INF, INF)
	for pl in sh.placements:
		lo = Vector2(minf(lo.x, SheetLayout.bounds_of(pl.poly_world).position.x), minf(lo.y, SheetLayout.bounds_of(pl.poly_world).position.y))
	check(lo.is_equal_approx(Vector2.ZERO), "flush to factory edges: a piece sits in the corner (%s)" % lo)
	# a hand move turns auto-place off: options no longer re-pack over it
	var pl0: Dictionary = sh.placements[0]
	lv.place(int(pl0.index), Vector2(6, 6), 0.0)
	var r1: int = lv.repacks
	lv.set_gap(0.0)
	await create_timer(lv.REPACK_DELAY + 0.15).timeout
	check(not lv.auto_place and lv.repacks == r1, "after a hand move, options wait for the next Auto-layout")
	# grain: turning a grain piece 90 is off grain; grain-free glass never is
	lv.place(int(pl0.index), Vector2(0.5, 0.5), 90.0)
	check(lv.off_grain_count() >= 1, "grain glass turned 90: flagged off grain")
	for pc in c.pieces:
		c.assign_glass(GlassAssign.interior_point(pc.poly), clear_id)
	lv.refresh(false)
	lv.auto_layout()
	var any_pl: Dictionary = lv.layout()[clear_id][0].placements[0]
	lv.place(int(any_pl.index), Vector2(0.5, 0.5), 90.0)
	check(lv.off_grain_count() == 0, "grain-free glass turned 90: no off-grain warning")
	var placed: Dictionary = lv.layout()[clear_id][0].placements.filter(func(p): return int(p.index) == int(any_pl.index))[0]
	check(bool(placed.get("grain_free", false)) and JobSummary.grain_ok(placed), "grain-free placement counts as on grain for scoring")
	check(lv.turns_for(clear_id).size() == 8 and lv.turns_for(grain_id).size() == 2, "default orientation: grain-free glass may turn freely, grain glass keeps grain")
	lv.set_orient("quarter")
	check(lv.turns_for(grain_id).size() == 4, "Allow 90 turns applies to grain glass too")
	lv.set_orient("free")
	lv.set_flush_edges(false)
	m.show_step(0)
