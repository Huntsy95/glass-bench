extends SceneTree
## godot --headless --path . --script res://tests/test_glass.gd

var failures := 0


func check(cond: bool, label: String) -> void:
	if cond:
		print("  ok  ", label)
	else:
		failures += 1
		printerr("  FAIL ", label)


func _init() -> void:
	# interior_point on an L shape whose centroid lies outside the polygon
	var L := PackedVector2Array([Vector2(0, 0), Vector2(10, 0), Vector2(10, 1), Vector2(1, 1), Vector2(1, 10), Vector2(0, 10)])
	check(not Geometry2D.is_point_in_polygon(Vector2(0.5, 0.5) * 0 + Vector2(3.3, 3.3), L), "L: 3.3,3.3 is outside (sanity)")
	var ip := GlassAssign.interior_point(L)
	check(Geometry2D.is_point_in_polygon(ip, L), "interior_point of L is inside %s" % ip)
	var U := PackedVector2Array([Vector2(0, 0), Vector2(9, 0), Vector2(9, 9), Vector2(6, 9), Vector2(6, 3), Vector2(3, 3), Vector2(3, 9), Vector2(0, 9)])
	check(Geometry2D.is_point_in_polygon(GlassAssign.interior_point(U), U), "interior_point of U is inside")

	var lib := GlassLibrary.load_all()
	check(lib.size() == 32, "library has 32 sheets")
	var main: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	for i in 5:
		await process_frame
	var c = main.canvas
	c.glass_library = lib
	c.project.shapes.append({"type": "line", "a": Vector2(0, 0), "b": Vector2(8, 8), "layer": 0})
	c.shapes_changed.emit()
	check(c.pieces.size() == 2, "diagonal gives 2 pieces (got %d)" % c.pieces.size())
	var id0: String = lib[0].id
	var id1: String = lib[1].id
	c.set_tool("glass")
	c.current_glass = id0
	c.click_at(Vector2(6, 2))  # lower-right piece
	check(c.project.glass_assignments.size() == 1, "glass tool click assigns")
	check(c.glass_at(Vector2(6, 2)).get("glass_id", "") == id0, "glass_at reads it back")
	check(c._glass_fx.size() == 1, "fx built for assigned piece")
	c.project.shapes.append({"type": "line", "a": Vector2(0, 7), "b": Vector2(2, 7), "layer": 0})
	c.shapes_changed.emit()
	check(c.glass_at(Vector2(6, 2)).get("glass_id", "") == id0, "assignment survives an unrelated line")
	check(c.glass_at(Vector2(2, 6)).is_empty(), "other piece unassigned")
	c.current_glass = id1
	c.click_at(Vector2(7, 1))
	check(c.project.glass_assignments.size() == 1 and c.glass_at(Vector2(6, 2)).glass_id == id1, "reassign replaces")
	c.current_glass = id0
	c.click_at(Vector2(2, 6))
	c.current_glass = ""
	c.click_at(Vector2(6, 2), true)  # eyedropper
	check(c.current_glass == id1, "shift+click picks glass")
	c.undo()
	check(c.glass_at(Vector2(2, 6)).is_empty(), "undo removes last assignment")
	c.redo()
	check(not c.glass_at(Vector2(2, 6)).is_empty(), "redo restores it")
	check(c.clear_glass(Vector2(2, 6)) and c.glass_at(Vector2(2, 6)).is_empty(), "clear_glass")

	# usage
	c.project.glass_assignments.clear()
	c.assign_glass(Vector2(6, 2), id0)
	c.assign_glass(Vector2(2, 6), id0)
	var u: Dictionary = GlassAssign.usage(c.pieces, c.project.glass_assignments, lib)
	var total := 0.0
	for p in c.pieces:
		total += p.area
	check(u.has(id0) and absf(u[id0].area_in2 - total) < 1e-3 and u[id0].pieces == c.pieces.size(), "usage area sums to %.2f" % total)
	var expect := total * 1.3 / 144.0 * float(lib[0].price_from_usd)
	check(absf(u[id0].est_sheet_cost - expect) < 1e-4, "usage cost")

	# save / load
	var path := "user://test_glass.glassbench"
	check(c.project.save_to(path) == OK, "save")
	var back: ProjectData = ProjectData.load_from(path)
	check(back.glass_assignments.size() == 2 and back.glass_assignments[0].point is Vector2, "format 3 roundtrip")
	check(back.glass_assignments[0].glass_id == id0, "roundtrip glass id")
	var d: Dictionary = c.project.to_dict()
	d["format"] = 2
	d.erase("glass")
	var f2 := FileAccess.open("user://test_glass2.glassbench", FileAccess.WRITE)
	f2.store_string(JSON.stringify(d))
	f2.close()
	var old: ProjectData = ProjectData.load_from("user://test_glass2.glassbench")
	check(old != null and old.glass_assignments.is_empty() and old.shapes.size() == 2, "format 2 file loads")
	check(ProjectData.FORMAT == 4, "FORMAT is 4")

	if failures == 0:
		print("All tests passed.")
	else:
		printerr("%d test(s) failed." % failures)
	quit(1 if failures > 0 else 0)
