extends SceneTree
## godot --headless --path . --script res://tests/test_trace_guides.gd

const PatternExport := preload("res://scripts/export/pattern_export.gd")

var failures := 0


func check(cond: bool, label: String) -> void:
	if cond:
		print("  ok  ", label)
	else:
		failures += 1
		printerr("  FAIL ", label)


func _init() -> void:
	# --- catalog ---
	var l := TraceGuides.list()
	check(l.size() >= 8, "at least 8 guides (%d)" % l.size())
	var ids: Array = []
	for e in l:
		check(e.has("id") and e.has("name") and e.has("difficulty") and e.has("pieces_hint"), "list entry fields: %s" % e.get("id"))
		ids.append(e.id)
	for want in ["three_peaks", "tulip", "sun", "heron", "bell", "diamond_quilt", "compass_rose", "leaf"]:
		check(want in ids, "guide present: " + want)
	check(TraceGuides.get_guide("three_peaks").get("name") == "Three Peaks", "three_peaks is named Three Peaks")
	check(TraceGuides.get_guide("nope").is_empty(), "unknown id gives {}")

	# --- every guide fits inside panels of several shapes ---
	for sz in [Vector2(8, 8), Vector2(12, 6), Vector2(5, 14)]:
		for id in ids:
			var b := TraceGuides.build(id, sz.x, sz.y)
			var inside := not (b.lines as Array).is_empty()
			for pl in b.lines:
				for q in pl:
					if q.x < -1e-4 or q.y < -1e-4 or q.x > sz.x + 1e-4 or q.y > sz.y + 1e-4:
						inside = false
			check(inside, "%s fits inside %sx%s panel" % [id, sz.x, sz.y])

	# --- three_peaks geometry: 3 filled triangles, open centre ---
	var tp := TraceGuides.build("three_peaks", 8, 8)
	check(tp.fills.size() == 3, "three_peaks has 3 filled triangles")
	var tri_ok := true
	var area_sum := 0.0
	for f in tp.fills:
		tri_ok = tri_ok and f.size() == 3
		area_sum += absf((f[1] - f[0]).cross(f[2] - f[0])) * 0.5
	check(tri_ok, "each fill is a triangle")
	var outer: PackedVector2Array = tp.lines[0]
	var outer_area := absf((outer[1] - outer[0]).cross(outer[2] - outer[0])) * 0.5
	check(absf(area_sum - outer_area * 0.75) < 1e-3, "fills cover 3/4 of the big triangle")
	var centroid := (outer[0] + outer[1] + outer[2]) / 3.0
	var in_fill := false
	for f in tp.fills:
		in_fill = in_fill or Geometry2D.is_point_in_polygon(centroid, f)
	check(not in_fill, "centre triangle is left open")
	check(absf(outer[0].distance_to(outer[1]) - outer[1].distance_to(outer[2])) < 1e-3, "outer triangle is equilateral")

	# --- canvas: set / clear / signal ---
	var c := DesignCanvas.new()
	c.project.width_in = 8.0
	c.project.height_in = 8.0
	c.grid_mode = "off"
	var fired := [0]
	c.trace_guide_changed.connect(func() -> void: fired[0] += 1)
	check(c.trace_guide_id == "", "no guide at start")
	check(c.set_trace_guide("three_peaks"), "set three_peaks")
	check(c.trace_guide_id == "three_peaks" and fired[0] >= 1, "id set and signal fired")
	check(c.project.trace_guide.get("id") == "three_peaks", "mirrored into project")
	check(not c.set_trace_guide("bogus") and c.trace_guide_id == "three_peaks", "unknown id refused, guide kept")
	check(c.project.shapes.is_empty(), "guide adds no shapes")

	# --- snapping to the guide ---
	var snaps := c.trace_guide_snap_points()
	check(snaps.size() >= 6, "snap points: 6 corners and crossings (%d)" % snaps.size())
	var apex := outer[2]
	var got := c.snap(apex + Vector2(0.05, -0.05))
	check(got.is_equal_approx(apex) and c._snap_kind == "guide", "osnap to the guide apex")
	c.set_trace_guide_snap(false)
	got = c.snap(apex + Vector2(0.05, -0.05))
	check(c._snap_kind != "guide", "snap to guide off")
	c.set_trace_guide_snap(true)
	c.set_trace_guide_visible(false)
	c.snap(apex + Vector2(0.05, -0.05))
	check(c._snap_kind != "guide", "hidden guide does not snap")
	c.set_trace_guide_visible(true)
	c.set_trace_guide_opacity(0.6)
	check(absf(c.trace_guide_opacity - 0.6) < 1e-6 and absf(float(c.project.trace_guide.opacity) - 0.6) < 1e-6, "opacity set and saved")

	# --- not pieces, not exported ---
	c.add_shape({"type": "box", "a": Vector2(1, 1), "b": Vector2(3, 3)})
	c.refresh_pieces()
	var n_with: int = c.pieces.size()
	var svg_with: String = PatternExport.to_svg(c.project, c.pieces)
	var keep := c.project.trace_guide.duplicate()
	c.project.trace_guide = {}
	var svg_without: String = PatternExport.to_svg(c.project, c.pieces)
	var c0 := DesignCanvas.new()
	c0.project.width_in = 8.0
	c0.project.height_in = 8.0
	c0.add_shape({"type": "box", "a": Vector2(1, 1), "b": Vector2(3, 3)})
	c0.refresh_pieces()
	check(n_with == c0.pieces.size() and n_with > 0, "guide adds no pieces (%d vs %d without)" % [n_with, c0.pieces.size()])
	c0.free()
	c.project.trace_guide = keep
	check(svg_with == svg_without, "SVG export identical with or without the guide")
	var pdf_a := PatternExport.to_pdf(c.project, c.pieces)
	c.project.trace_guide = {}
	var pdf_b := PatternExport.to_pdf(c.project, c.pieces)
	c.project.trace_guide = keep
	check(pdf_a.size() == pdf_b.size(), "PDF export unchanged by the guide")

	# --- save / load ---
	var path := "user://trace_guide_test.glassbench"
	check(c.project.save_to(path) == OK, "saved")
	var p2 := ProjectData.load_from(path)
	check(p2.trace_guide.get("id") == "three_peaks" and absf(float(p2.trace_guide.opacity) - 0.6) < 1e-6, "guide survives save/load")
	var c2 := DesignCanvas.new()
	c2.load_project(p2)
	check(c2.trace_guide_id == "three_peaks", "loaded canvas shows the guide")
	var old := ProjectData.from_dict({"format": 5, "name": "old", "width_in": 6, "height_in": 6, "shapes": []})
	check(old.trace_guide.is_empty(), "older format-5 file without the key loads with no guide")
	var bad := ProjectData.from_dict({"format": 5, "trace_guide": {"id": "nope"}})
	check(bad.trace_guide.is_empty(), "unknown saved id dropped")
	var weird := ProjectData.from_dict({"format": 5, "trace_guide": {"id": "leaf", "opacity": "x", "visible": false}})
	check(weird.trace_guide.get("id") == "leaf" and absf(float(weird.trace_guide.opacity) - 0.3) < 1e-6 and weird.trace_guide.visible == false, "bad opacity falls back, flags kept")
	check(not ProjectData.from_dict({"trace_guide": 5}).trace_guide.size(), "non-dict trace_guide ignored")

	# --- undo / redo ---
	var c3 := DesignCanvas.new()
	c3.set_trace_guide("tulip")
	c3.set_trace_guide("sun")
	c3.undo()
	check(c3.trace_guide_id == "tulip", "undo returns to the previous guide")
	c3.undo()
	check(c3.trace_guide_id == "" and c3.project.trace_guide.is_empty(), "undo clears the guide")
	c3.redo()
	check(c3.trace_guide_id == "tulip", "redo brings it back")
	c3.set_trace_guide("")
	check(c3.trace_guide_id == "" and c3.project.trace_guide.is_empty(), "set_trace_guide(\"\") clears")
	c3.undo()
	check(c3.trace_guide_id == "tulip", "clear is undoable")

	# --- theme-aware color ---
	c3.apply_theme({"c_line": Color("2a2d33"), "c_paper": Color("fbfaf6")})
	var dark_on_light := c3.trace_guide_color()
	c3.apply_theme({"c_line": Color("f2faff"), "c_paper": Color("1a4a9e")})
	var light_on_blue := c3.trace_guide_color()
	check(dark_on_light.get_luminance() < 0.5 and light_on_blue.get_luminance() > 0.5, "guide gray follows the theme")
	check(is_equal_approx(dark_on_light.r, dark_on_light.g) and is_equal_approx(dark_on_light.g, dark_on_light.b), "guide is gray")

	c.free()
	c2.free()
	c3.free()
	if failures == 0:
		print("All tests passed.")
	else:
		printerr("%d test(s) failed." % failures)
	quit(failures)
