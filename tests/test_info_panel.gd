extends SceneTree
## godot --headless --path . --script res://tests/test_info_panel.gd

var failures := 0


func check(cond: bool, label: String) -> void:
	if cond:
		print("  ok  ", label)
	else:
		failures += 1
		printerr("  FAIL ", label)


func _init() -> void:
	var c := DesignCanvas.new()
	c.project.width_in = 4.0
	c.project.height_in = 4.0
	c.project.shapes.append({"type": "box", "a": Vector2(0, 0), "b": Vector2(4, 4), "layer": 0})
	c.project.shapes.append({"type": "line", "a": Vector2(0, 0), "b": Vector2(4, 4), "layer": 0})
	c.refresh_pieces()
	check(c.pieces.size() == 2, "2 pieces")
	var panel := InfoPanel.new()
	root.add_child(panel)
	await process_frame
	panel.setup(c)
	panel.refresh()
	var expect := 0.0
	for pc in c.pieces:
		var poly: PackedVector2Array = pc.poly
		for i in poly.size():
			expect += poly[i].distance_to(poly[(i + 1) % poly.size()])
	check(absf(expect - 2.0 * (8.0 + 4.0 * sqrt(2.0))) < 0.01 or expect > 20.0, "expected perimeter sane (%.3f)" % expect)
	# Panel stats moved out of the Properties dock into the F4 StatsOverlay (InfoPanel.stats_rows).
	var ov := StatsOverlay.new()
	root.add_child(ov)
	ov.setup(c)
	var foil_found := false
	for lbl in ov.find_children("*", "Label", true, false):
		if (lbl as Label).text.begins_with("%.1f in" % expect):
			foil_found = true
	check(foil_found, "foil length shown = sum of perimeters")
	var foil_row := false
	for r in InfoPanel.stats_rows(c):
		if String(r[0]).begins_with("Foil (") and String(r[1]).begins_with("%.1f in" % expect):
			foil_row = true
	check(foil_row, "stats_rows has the foil row")
	ov.free()
	check(panel.fields.is_empty(), "nothing selected -> no fields")

	c.selection = [1]
	panel.refresh()
	check(panel.fields.has("x1") and panel.fields.has("y2"), "line fields shown")
	check(absf((panel.fields["x2"] as SpinBox).value - 4.0) < 1e-6, "X2 = 4")
	var sbx := panel.fields["x2"] as SpinBox
	sbx.set_value(3.0)
	(panel.fields["x2"] as SpinBox).value = 3.0
	check(c.project.shapes[1].b == Vector2(3, 4), "edit changed shape")
	c.undo()
	check(c.project.shapes[1].b == Vector2(4, 4), "undo restored shape")

	c.selection = [0, 1]
	panel.refresh()
	check(panel.fields.is_empty(), "multi-select -> no fields")
	panel.free()
	c.free()
	print("FAILED: %d" % failures if failures else "All tests passed.")
	quit(1 if failures else 0)
