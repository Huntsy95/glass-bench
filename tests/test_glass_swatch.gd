extends SceneTree
## Glass swatch near the cursor + 1/2 in default grid step.
##   godot --headless --path . --script res://tests/test_glass_swatch.gd

var failures := 0


func check(cond: bool, label: String) -> void:
	if cond:
		print("  ok  ", label)
	else:
		failures += 1
		printerr("  FAIL ", label)


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _init() -> void:
	# --- grid default: fresh install (no saved key) gets 1/2 in ---
	var path := "user://settings.cfg"
	var cf := ConfigFile.new()
	cf.load(path)
	var had: bool = cf.has_section_key("ui", "grid_step")
	var saved: Variant = cf.get_value("ui", "grid_step", "") if had else ""
	if had:
		cf.erase_section_key("ui", "grid_step")
		cf.save(path)
	check(is_equal_approx(DesignCanvas.DEFAULT_GRID_STEP_IN, 0.5), "default grid step constant is 1/2 in")
	var fresh := DesignCanvas.new()
	check(is_equal_approx(fresh.grid_step_in, 0.5), "a new canvas starts at 1/2 in")
	fresh.free()
	root.size = Vector2i(1440, 900)
	var m: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(m)
	await _frames(6)
	var c: DesignCanvas = m.canvas
	check(is_equal_approx(c.grid_step_in, 0.5), "new install: main starts at 1/2 in (%.3f)" % c.grid_step_in)
	m.queue_free()
	await _frames(2)
	# --- a saved user value is kept ---
	cf = ConfigFile.new()
	cf.load(path)
	cf.set_value("ui", "grid_step", "0.125")
	cf.save(path)
	var m2: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(m2)
	await _frames(6)
	c = m2.canvas
	check(is_equal_approx(c.grid_step_in, 0.125), "saved grid step is not overwritten (%.3f)" % c.grid_step_in)
	# --- settings panel stores the choice; Reset restores 1/2 in ---
	var p := SettingsPanel.new()
	p.setup(m2)
	await process_frame
	p.grid_step.select(1)
	p.grid_step.item_selected.emit(1)
	check(is_equal_approx(c.grid_step_in, 0.25) and p._read("grid_step", "") == "0.25", "grid step choice persists")
	# --- glass swatch ---
	c.glass_library = GlassLibrary.load_all()
	var g0: Dictionary = c.glass_library[0]
	c.set_tool("select")
	c.current_glass = ""
	c.hover_at(Vector2(2, 2))
	check(not c.glass_swatch_rect().has_area(), "no swatch without a picked glass")
	c.current_glass = str(g0.id)
	c.set_tool("glass")
	c.current_glass_changed.emit(c.current_glass)
	c.hover_at(Vector2(2, 2))
	var r := c.glass_swatch_rect()
	var cur := c.to_screen(Vector2(2, 2))
	check(r.has_area() and r.size.x <= 48.0, "picked glass shows a small swatch (%s)" % str(r.size))
	check(not r.has_point(cur) and r.get_center().distance_to(cur) < 60.0, "swatch sits just off the cursor, not under it")
	c.queue_redraw()
	await _frames(2)  # draws without errors
	if c.size.y < 100.0:  # headless layout can leave the canvas unsized; give it a real size
		c.size = Vector2(maxf(c.size.x, 800.0), 600.0)
	c.hover_at(c.to_inches(Vector2(c.size.x - 5, c.size.y - 5)))
	var re := c.glass_swatch_rect()
	check(re.has_area() and re.end.x <= c.size.x and re.end.y <= c.size.y, "swatch flips to stay inside near the canvas edge")
	c.notification(Control.NOTIFICATION_MOUSE_EXIT)
	check(not c.glass_swatch_rect().has_area(), "swatch hides when the cursor leaves the canvas")
	c.hover_at(Vector2(2, 2))
	c.current_glass = ""
	check(not c.glass_swatch_rect().has_area(), "swatch hides when the glass is cleared")
	p.reset_settings()
	check(is_equal_approx(c.grid_step_in, 0.5), "Reset restores the 1/2 in grid step")
	# restore the user's grid step
	cf = ConfigFile.new()
	cf.load(path)
	if had:
		cf.set_value("ui", "grid_step", saved)
	elif cf.has_section_key("ui", "grid_step"):
		cf.erase_section_key("ui", "grid_step")
	cf.save(path)
	print("FAILED: %d" % failures if failures else "All tests passed.")
	quit(1 if failures else 0)
