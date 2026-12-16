extends SceneTree
## Panel shape rule (Pieces.PANEL_SHAPES) and finish hooks on the real outer edge.
## Regression: Three Peaks traced inside the square panel found 5 pieces - the leftover region
## between the triangle and the panel border was "piece 1" (numbered, assignable, laid out,
## rendered) - and Finish hooks snapped to the square canvas, not the triangle's edge.
##   godot --headless --path . --script res://tests/test_panel_shape.gd

const PiecesLib := preload("res://scripts/pieces.gd")
const PatternExport := preload("res://scripts/export/pattern_export.gd")

var failures := 0


func _init() -> void:
	root.size = Vector2i(1440, 900)
	var m: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(m)
	for i in 10:
		await process_frame
	await _run(m)
	m.show_step(0)
	root.remove_child(m)
	m.free()
	await process_frame
	print("FAILED: %d" % failures if failures else "All tests passed.")
	quit(1 if failures else 0)


func check(cond: bool, label: String) -> void:
	if cond:
		print("  ok  ", label)
	else:
		failures += 1
		printerr("  FAIL ", label)


func _peaks_lines(w: float, h: float) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for pl in TraceGuides.build("three_peaks", w, h).lines:
		for i in pl.size() - 1:
			out.append({"type": "line", "a": pl[i], "b": pl[i + 1], "layer": 0})
	return out


func _dist_to_poly(p: Vector2, poly: PackedVector2Array) -> float:
	var d := INF
	for i in poly.size():
		d = minf(d, p.distance_to(Geometry2D.get_closest_point_to_segment(p, poly[i], poly[(i + 1) % poly.size()])))
	return d


func _is_border_rect(pc: Dictionary, w: float, h: float) -> bool:
	var r := Rect2(pc.poly[0], Vector2.ZERO)
	for p in pc.poly:
		r = r.expand(p)
	return r.position.is_zero_approx() and r.size.is_equal_approx(Vector2(w, h))


func _run(m: Node) -> void:
	var c: DesignCanvas = m.canvas
	m.set_mode("artisan")
	m.show_step(0)
	var w: float = c.project.width_in
	var h: float = c.project.height_in
	check(c.project.panel_shape == "auto", "new projects default to panel shape auto")
	c.set_trace_guide("three_peaks")
	c.project.shapes = _peaks_lines(w, h)
	c.shapes_changed.emit()
	await process_frame
	# ---- pieces: the background is not a piece ----
	check(c.pieces.size() == 4, "Three Peaks traced inside the panel: 4 pieces, not 5 (%d)" % c.pieces.size())
	var any_bg := false
	for pc in c.pieces:
		any_bg = any_bg or _is_border_rect(pc, w, h)
	check(not any_bg, "no piece is the panel-border rectangle")
	var info: Dictionary = PatternExport.piece_info(c.pieces)
	check(info.number.size() == 4 and info.number.max() == 4, "pattern numbering counts 4 pieces")
	check(m._pat_pieces().size() == 4, "pattern export pieces: 4")
	var corner_pt := Vector2(0.2, 0.2)  # between the triangle and the border
	check(PiecesLib.piece_at(c.pieces, corner_pt) == -1, "the background region is not under the cursor as a piece")
	check(not c.assign_glass(corner_pt, m.library[0].id), "glass cannot be assigned to the background")
	for pc in c.pieces:
		c.assign_glass(GlassAssign.interior_point(pc.poly), m.library[0].id)
	m.show_step(3)
	for i in 3:
		await process_frame
	check(m.layout_view.tray_all().size() + _placed(m.layout_view) == 4, "layout sees 4 pieces")
	m.show_step(0)
	# ---- the other modes, and auto turning back into a framed panel ----
	c.set_panel_shape("rectangle")
	check(c.pieces.size() == 5, "rectangle: the border is a cut, background glass is piece 5 (%d)" % c.pieces.size())
	c.set_panel_shape("outline")
	check(c.pieces.size() == 4, "outline: 4 pieces")
	c.set_panel_shape("auto")
	var tri: PackedVector2Array = TraceGuides.build("three_peaks", w, h).lines[0]
	c.project.shapes.append({"type": "line", "a": tri[0], "b": Vector2(0, tri[0].y), "layer": 0})
	c.shapes_changed.emit()
	check(c.pieces.size() >= 5, "auto: a line from the design to the border makes the border a cut (%d)" % c.pieces.size())
	c.project.shapes.pop_back()
	c.shapes_changed.emit()
	check(c.pieces.size() == 4, "auto again without that line: 4")
	# framed panel: box drawn on the border around a floating circle keeps its background glass
	var framed: Array[Dictionary] = [{"type": "box", "a": Vector2.ZERO, "b": Vector2(w, h)}, {"type": "circle", "center": Vector2(w, h) * 0.5, "radius": 2.0}]
	check(PiecesLib.panel_pieces(framed, Rect2(0, 0, w, h)).size() == 2, "auto: a box drawn on the border is a framed panel (2 pieces)")
	var floating: Array[Dictionary] = [{"type": "circle", "center": Vector2(w, h) * 0.5, "radius": 2.0}]
	check(PiecesLib.panel_pieces(floating, Rect2(0, 0, w, h)).size() == 1, "auto: a lone circle is a round panel (1 piece)")
	var empty: Array[Dictionary] = []
	check(PiecesLib.panel_pieces(empty, Rect2(0, 0, w, h)).size() == 1, "an empty design is still one rectangular piece")
	# save / load keeps the setting
	c.project.panel_shape = "rectangle"
	var back := ProjectData.from_dict(JSON.parse_string(JSON.stringify(c.project.to_dict())))
	check(back.panel_shape == "rectangle", "panel_shape survives save / load")
	check(ProjectData.from_dict({}).panel_shape == "auto", "older files without the key load as auto")
	c.set_panel_shape("auto")
	# ---- outline ----
	var ol := PiecesLib.outline(c.pieces)
	var tri_ok := ol.size() == 3
	for p in ol:
		tri_ok = tri_ok and _dist_to_poly(p, tri) < 1e-3
	check(tri_ok, "panel outline is the outer triangle (%s)" % [ol])
	# ---- gallery renders the triangle, not the square ----
	var g: GalleryView = m.open_gallery()
	for i in 3:
		await process_frame
	check(g.glass_pieces.size() == 4, "gallery renders 4 pieces")
	check(g.art.outline.size() == 3, "gallery art uses the triangle outline")
	g.queue_free()
	m.gallery = null
	m.overlay_active = false
	await process_frame
	# ---- finish: hooks snap to the triangle's edge ----
	m.show_step(m.STEP_FINISH)
	for i in 3:
		await process_frame
	var fv: FinishView = m.finish_view
	var outl: PackedVector2Array = Hardware.panel_outline(fv.model, w, h)
	check(outl.size() == 3, "finish: the hardware model uses the triangle outline")
	for hk in fv.model.hooks:
		check(_dist_to_poly(hk.pos, tri) < 1e-3, "finish: default hook %s sits on the triangle edge" % hk.pos)
	fv.move_hook(0, Vector2(w * 0.5 - 1.0, h))  # drag toward the top of the square canvas
	var hp: Vector2 = fv.model.hooks[0].pos
	check(_dist_to_poly(hp, tri) < 1e-3 and hp.y < h - 0.5, "finish: a hook dragged to the canvas top lands on the triangle (%s)" % hp)
	fv.move_hook(0, Vector2(0.5, h * 0.6))  # left of the left slope, inside the square
	hp = fv.model.hooks[0].pos
	check(_dist_to_poly(hp, tri) < 1e-3 and hp.x > 1.0, "finish: a hook dragged beside the triangle lands on its slope (%s)" % hp)
	check(Hardware.validate(fv.model, w, h).filter(func(t): return "edge" in str(t)).is_empty(), "finish: no 'not on the panel edge' warning")
	var n := Hardware.outward_normal(hp, fv.model, w, h)
	check(n.y > 0.3 and n.x < 0.0, "finish: hook on the left slope points up and out (%s)" % n)
	fv.set_hook_type("zinc_corner")
	var cp: Vector2 = fv.model.hooks[fv.selected].pos
	var at_vertex := false
	for v in tri:
		at_vertex = at_vertex or cp.distance_to(v) < 1e-3
	check(at_vertex, "finish: a corner hook snaps to a triangle corner (%s)" % cp)
	check(not fv.canvas.project.hardware.has("_outline"), "finish: the outline is runtime only, never saved")
	fv.set_frame("zinc")
	var fo := Hardware.outer_outline(fv.model, w, h)
	check(fo.size() >= 3 and _dist_to_poly(fv.model.hooks[fv.selected].pos, fo) < 1e-2, "finish: with a frame, hooks sit on the frame's outer edge")
	var wt: float = Hardware.weight_lb(fv.model, w, h).glass
	var full: float = Hardware.weight_lb({"frame": "none"}, w, h).glass
	check(wt < full * 0.8, "finish: glass weight uses the triangle's area (%.2f < %.2f)" % [wt, full])
	fv.set_frame("none")
	fv.set_hook_type("solder_loop")
	# rectangle panels behave as before
	c.set_panel_shape("rectangle")
	fv.refresh()
	fv.move_hook(fv.selected, Vector2(w * 0.5, h + 1.0))
	check(fv.model.hooks[fv.selected].pos.is_equal_approx(Vector2(w * 0.5, h)), "rectangle panel: hooks still snap to the top edge (%s, outline %s)" % [fv.model.hooks[fv.selected].pos, Hardware.panel_outline(fv.model, w, h)])
	c.set_panel_shape("auto")
	c.set_trace_guide("")


func _placed(lv: LayoutView) -> int:
	var n := 0
	for g in lv.layout():
		for s in lv.layout()[g]:
			n += s.placements.size()
	return n
