extends SceneTree
## godot --headless --path . --script res://tests/test_photo_trace.gd

var failures := 0


func check(cond: bool, label: String) -> void:
	if cond:
		print("  ok  ", label)
	else:
		failures += 1
		printerr("  FAIL ", label)


func _init() -> void:
	var img_path := "user://photo_trace_test.png"
	var img := Image.create(200, 100, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.2, 0.5, 0.8))
	img.set_pixel(10, 10, Color.RED)
	check(img.save_png(img_path) == OK, "test png written")

	var c := DesignCanvas.new()
	c.project.width_in = 8.0
	c.project.height_in = 6.0
	var warnings: Array = []
	c.status_changed.connect(func(t: String) -> void: warnings.append(t))
	check(c.photo == null, "no photo at start")
	check(c.attach_photo(img_path), "attach png")
	var ph: PhotoTrace = c.photo
	check(ph != null and not ph.missing, "photo loaded")
	check(ph.px_size == Vector2i(200, 100), "pixel size 200x100")
	check(absf(ph.width_in - 8.0) < 1e-6 and absf(ph.height_in() - 4.0) < 1e-6, "fit to 8x6 panel keeps 2:1 aspect (8 x 4)")
	check(ph.center.is_equal_approx(Vector2(4, 3)), "centred on the panel")
	check(absf(ph.opacity - 0.45) < 1e-6, "default opacity 45%")
	c.set_photo_opacity(0.8)
	check(absf(c.photo.opacity - 0.8) < 1e-6 and absf(float(c.project.photo.opacity) - 0.8) < 1e-6, "opacity set and mirrored into project")
	c.set_photo_opacity(3.0)
	check(c.photo.opacity == 1.0, "opacity clamped")
	check(not c.attach_photo("user://nope.png"), "unreadable image refused")
	check(c.photo == ph, "failed attach keeps the old photo")
	check(c.project.shapes.is_empty() and c.pick(Vector2(4, 3)) == -1, "picking ignores the photo")

	# Calibrate: two points 2 in apart, typed 4 -> scale doubles.
	c.set_tool("photo_cal")
	var w0 := ph.width_in
	c.click_at(Vector2(3, 3))
	c.click_at(Vector2(5, 3))
	c.set_input_buffer("4")
	check(c.commit_input(), "typed distance accepted")
	check(absf(ph.width_in - 2.0 * w0) < 1e-6, "calibrate doubles the scale")
	check(ph.center.is_equal_approx(Vector2(3, 3) + (Vector2(4, 3) - Vector2(3, 3)) * 2.0), "calibrate keeps the first point fixed")
	c.set_tool("photo_cal")
	c.click_at(Vector2(3, 3))
	c.click_at(Vector2(4, 3))
	c.set_input_buffer("3/2*2")
	c.commit_input()
	check(absf(ph.width_in - 2.0 * w0 * 3.0) < 1e-6, "typed math (3/2*2 = 3) scales x3")
	c.set_tool("select")

	# Lock prevents moving, scaling, rotating, calibrating.
	ph.fit(8.0, 6.0)
	c.set_photo_locked(true)
	var before := ph.center
	check(not c.photo_move_by(Vector2(1, 1)) and ph.center == before, "locked: move refused")
	check(not c.photo_scale(2.0) and absf(ph.width_in - 8.0) < 1e-6, "locked: scale refused")
	check(not c.set_photo_rotation(30.0) and ph.rotation_deg == 0.0, "locked: rotate refused")
	c.set_tool("photo_cal")
	c.click_at(Vector2(3, 3))
	check(c._photo_cal.is_empty(), "locked: calibrate refuses picks")
	c.set_tool("select")
	c.set_photo_locked(false)
	check(c.photo_move_by(Vector2(1, 0.5)) and ph.center.is_equal_approx(Vector2(5, 3.5)), "unlocked: move works")
	check(c.set_photo_rotation(30.0) and absf(ph.rotation_deg - 30.0) < 1e-6, "rotate works")
	check(ph.contains(ph.center) and not ph.contains(Vector2(-50, -50)), "contains")
	c.set_photo_gray(true)
	c.set_photo_visible(false)

	# Save and load round trip.
	var proj_path := "user://photo_trace_test.glassbench"
	check(c.project.save_to(proj_path) == OK, "project saved")
	var loaded := ProjectData.load_from(proj_path)
	var c2 := DesignCanvas.new()
	c2.load_project(loaded)
	var p2: PhotoTrace = c2.photo
	check(p2 != null and not p2.missing and p2.texture != null, "photo reloaded from path")
	check(p2.center.is_equal_approx(ph.center) and absf(p2.width_in - ph.width_in) < 1e-6 and absf(p2.rotation_deg - 30.0) < 1e-6, "transform round trip")
	check(p2.grayscale and not p2.visible and absf(p2.opacity - 1.0) < 1e-6 and not p2.locked, "flags round trip")
	check(ProjectData.FORMAT >= 4, "format bumped")

	# Older format file (no photo key) still loads.
	var old_path := "user://photo_trace_old.glassbench"
	var f := FileAccess.open(old_path, FileAccess.WRITE)
	f.store_string(JSON.stringify({"format": 3, "name": "Old", "width_in": 5.0, "height_in": 5.0,
		"shapes": [{"type": "line", "a": [0, 0], "b": [5, 5]}]}))
	f.close()
	var old := ProjectData.load_from(old_path)
	check(old != null and old.shapes.size() == 1 and old.photo.is_empty(), "format 3 file loads without a photo")
	var c3 := DesignCanvas.new()
	c3.load_project(old)
	check(c3.photo == null, "older project has no photo")

	# Missing file: warning, transform kept.
	DirAccess.remove_absolute(ProjectSettings.globalize_path(img_path))
	var c4 := DesignCanvas.new()
	var warned: Array = []
	c4.status_changed.connect(func(t: String) -> void: warned.append(t))
	c4.load_project(ProjectData.load_from(proj_path))
	check(c4.photo != null and c4.photo.missing, "missing photo flagged")
	check(c4.photo.center.is_equal_approx(ph.center) and absf(c4.photo.width_in - ph.width_in) < 1e-6, "transform kept when file missing")
	check(c4.photo.px_size == Vector2i(200, 100), "aspect kept when file missing")
	check(warned.any(func(t: String) -> bool: return t.contains("not found")), "status warning shown")
	c4.queue_redraw()
	# Relink keeps the transform.
	img.save_png(img_path)
	check(c4.attach_photo(img_path) and not c4.photo.missing and absf(c4.photo.width_in - ph.width_in) < 1e-6, "relink keeps transform")

	c.remove_photo()
	check(c.photo == null and c.project.photo.is_empty(), "remove clears photo and project")
	check(load("res://scripts/commands.gd").resolve("photo").cmd == "photo" and load("res://scripts/commands.gd").resolve("trace").cmd == "photo" and load("res://scripts/commands.gd").resolve("imageattach").cmd == "photo", "commands PHOTO / TRACE / IMAGEATTACH")

	DirAccess.remove_absolute(ProjectSettings.globalize_path(img_path))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(proj_path))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(old_path))
	for n in [c, c2, c3, c4]:
		n.free()
	print("FAILED: %d" % failures if failures else "All tests passed.")
	quit(1 if failures else 0)
