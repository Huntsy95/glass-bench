extends SceneTree
## Hanging hardware: catenary, link counts, snapping, save/load, hold check, Finish step. Run with:
##   godot --headless --path . --script res://tests/test_hardware.gd

var failures := 0


func _init() -> void:
	_test_catenary()
	_test_links()
	_test_snap_validate()
	_test_roundtrip()
	_test_hold()
	await _test_finish_step()
	print("FAILED: %d" % failures if failures else "All tests passed.")
	quit(1 if failures else 0)


func check(cond: bool, label: String) -> void:
	if cond:
		print("  ok  ", label)
	else:
		failures += 1
		printerr("  FAIL ", label)


func _poly_len(pl: PackedVector2Array) -> float:
	var t := 0.0
	for i in range(1, pl.size()):
		t += pl[i].distance_to(pl[i - 1])
	return t


func _test_catenary() -> void:
	for case in [[Vector2(0, 0), Vector2(10, 0), 12.0], [Vector2(0, 0), Vector2(8, 3), 14.0],
			[Vector2(10, 2), Vector2(1, 0), 11.0], [Vector2(0, 0), Vector2(0.5, 0), 6.0]]:
		var pl := Hardware.catenary_polyline(case[0], case[1], case[2], 400)
		var got := _poly_len(pl)
		check(absf(got - case[2]) / case[2] < 0.01, "catenary length %.3f matches %.1f within 1%%" % [got, case[2]])
		check(pl[0].distance_to(case[0]) < 1e-3 and pl[pl.size() - 1].distance_to(case[1]) < 1e-3, "catenary ends on the hooks")
	var pl2 := Hardware.catenary_polyline(Vector2(0, 0), Vector2(10, 0), 12.0, 40)
	check(pl2[20].y < -1.0, "drape sags below the hooks")
	var taut := Hardware.chain_points(Vector2(0, 0), Vector2(10, 0), 5.0, 4)
	check(taut.size() == 4 and absf(taut[0].pos.y) < 1e-6, "too-short chain goes straight")


func _test_links() -> void:
	var c := {"style": "cable", "length_in": 12.0, "link_size_in": 0.4}
	var n := Hardware.derive_link_count(c)
	check(n == roundi(12.0 / (0.4 * 0.8)), "link count %d derives from length / link pitch" % n)
	Hardware.set_length(c, 24.0)
	check(Hardware.derive_link_count(c) == c.link_count and c.link_count > n, "longer chain gets more links")
	Hardware.set_link_count(c, 20)
	check(absf(c.length_in - 20.0 * Hardware.pitch_in(c)) < 1e-6, "setting loops sets the length")
	var pts := Hardware.chain_points(Vector2(0, 0), Vector2(10, 0), 12.0, 30)
	check(pts.size() == 30, "one point per link")


func _test_snap_validate() -> void:
	var m := Hardware.default_model(8.0, 6.0)
	var s := Hardware.snap_to_perimeter(Vector2(3.3, 4.0), m, 8.0, 6.0)
	check(s.is_equal_approx(Vector2(3.3, 6.0)), "inside point snaps to the nearest edge")
	check(Hardware.on_perimeter(Vector2(8, 2), m, 8.0, 6.0), "edge point is on the perimeter")
	check(Hardware.snap_to_perimeter(Vector2(20, 20), m, 8.0, 6.0).is_equal_approx(Vector2(8, 6)), "far point snaps to the corner")
	check(Hardware.validate(m, 8.0, 6.0).is_empty(), "default model validates: %s" % [Hardware.validate(m, 8.0, 6.0)])
	m.hooks[0].pos = Vector2(4, 3)
	check(not Hardware.validate(m, 8.0, 6.0).is_empty(), "a hook inside the panel is flagged")
	m.hooks[0].pos = Vector2(1, 6)
	m.frame = "zinc"
	check(not Hardware.validate(m, 8.0, 6.0).is_empty(), "with a frame, hooks belong on the frame edge")
	m.hooks[0].pos = Hardware.snap_to_perimeter(m.hooks[0].pos, m, 8.0, 6.0)
	m.hooks[1].pos = Hardware.snap_to_perimeter(m.hooks[1].pos, m, 8.0, 6.0)
	check(Hardware.validate(m, 8.0, 6.0).is_empty(), "snapped hooks on a frame validate")
	m.hooks[0].type = "zinc_corner"
	m.hooks[0].pos = Hardware.snap_to_perimeter(Vector2(1, 6.2), m, 8.0, 6.0, "zinc_corner")
	check(m.hooks[0].pos.is_equal_approx(Vector2(-0.375, 6.375)), "corner hook snaps to the frame corner")
	m.frame = "wood"
	check(not Hardware.validate(m, 8.0, 6.0).is_empty(), "zinc corner hook needs a zinc frame")


func _test_roundtrip() -> void:
	var p := ProjectData.new()
	p.width_in = 10.0
	p.height_in = 12.0
	var m := Hardware.default_model(10.0, 12.0)
	m.frame = "wood"
	m.hooks.append(Hardware.make_hook("brass_hook", Vector2(5, 12.75)))
	m.chain.style = "beaded"
	m.chain.beads.on = true
	m.chain.beads.every_n_links = 6
	m.stand = "easel"
	p.hardware = Hardware.to_json(m)
	var path := "user://hw_test.glassbench"
	check(p.save_to(path) == OK, "saved")
	var q := ProjectData.load_from(path)
	check(q != null and not q.hardware.is_empty(), "hardware field loads")
	var m2 := Hardware.from_json(q.hardware, 10.0, 12.0)
	check(m2.frame == "wood" and m2.stand == "easel" and m2.hooks.size() == 3, "frame, stand and hooks survive")
	check(m2.hooks[2].pos is Vector2 and m2.hooks[2].pos.is_equal_approx(Vector2(5, 12.75)), "hook position survives")
	check(m2.chain.style == "beaded" and m2.chain.beads.every_n_links == 6 and m2.chain.beads.on, "chain and beads survive")
	check(JSON.parse_string(FileAccess.get_file_as_string(path)).format == ProjectData.FORMAT and ProjectData.FORMAT >= 5, "format 5 written")
	# Older file (format 4, no hardware key) still opens.
	var old: Dictionary = JSON.parse_string(JSON.stringify(p.to_dict()))
	old.erase("hardware")
	old.format = 4
	var o := ProjectData.from_dict(old)
	check(o.hardware.is_empty() and o.width_in == 10.0, "format 4 project loads without hardware")
	var d := Hardware.from_json(o.hardware, 10.0, 12.0)
	check(d.hooks.size() == 2 and Hardware.validate(d, 10.0, 12.0).is_empty(), "missing hardware gives a valid default")


func _test_hold() -> void:
	var light := Hardware.default_model(6.0, 6.0)
	light.chain.length_in = 12.0
	check(Hardware.hold_check(light, 6.0, 6.0).ok, "small panel on the default chain holds")
	var heavy := Hardware.default_model(24.0, 36.0)
	heavy.chain.style = "ball"
	heavy.chain.link_thickness_in = 0.03
	heavy.chain.length_in = 30.0
	var hc := Hardware.hold_check(heavy, 24.0, 36.0)
	check(not hc.ok and hc.weight_lb > 8.0, "heavy panel on a light chain fails (%.1f lb)" % hc.weight_lb)
	var w := Hardware.weight_lb(light, 6.0, 6.0)
	check(absf(w.glass - 6.0 * 6.0 / 144.0 * 1.5 * 1.15) < 1e-6, "glass weight comes from area")
	var easel := Hardware.default_model(30.0, 40.0)
	easel.stand = "easel"
	check(not Hardware.hold_check(easel, 30.0, 40.0).ok, "heavy panel on an easel fails")
	check(Hardware.price_estimate(light, 6.0, 6.0) > 0.0, "price estimate is positive")


func _test_finish_step() -> void:
	var m: Control = load("res://scenes/main.tscn").instantiate()
	root.add_child(m)
	root.size = Vector2i(1440, 900)
	for i in 10:
		await process_frame
	m.set_mode("designer", false)
	check(not m.step_buttons[8].disabled, "Finish is enabled in Designer")
	check(m.step_buttons[5].disabled and m.step_buttons[7].disabled, "other bench steps stay Artisan-only")
	m.step_buttons[8].pressed.emit()
	await process_frame
	check(m.step == 8 and m.finish_view != null and m.finish_view.is_visible_in_tree(), "Finish opens FinishView in Designer mode")
	check(m.finish_card.visible and not m.soon_card.visible, "Finish side card replaces the coming-soon card")
	var fv: FinishView = m.finish_view
	fv.set_frame("zinc")
	fv.add_hook()
	check(fv.model.hooks.size() == 3 and Hardware.validate(fv.model, m.canvas.project.width_in, m.canvas.project.height_in).is_empty(), "add hook stays on the edge")
	fv.set_chain_style("beaded")
	check(not m.canvas.project.hardware.is_empty() and m.canvas.project.hardware.chain.style == "beaded", "edits persist in the project")
	fv.move_hook(0, Vector2(2, 2))
	check(Hardware.on_perimeter(fv.model.hooks[0].pos, fv.model, m.canvas.project.width_in, m.canvas.project.height_in), "dragged hook snaps to the perimeter")
	m.step_buttons[8].pressed.emit()
	m.show_step(0)
	check(not fv.visible, "leaving Finish hides the view")
	m.queue_free()
