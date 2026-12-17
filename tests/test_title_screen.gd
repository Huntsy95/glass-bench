extends SceneTree
## Title screen: launch gating, menu routing, logo variants, reduce motion, theme tiles, pet.
##   godot --headless --path . --script res://tests/test_title_screen.gd

var failures := 0
const KEYS := ["title_logo", "title_demo_pet", "title_pet_pets", "last_project", "active_pet", "theme", "grid_step", "bench_preview"]


func check(cond: bool, label: String) -> void:
	if cond:
		print("  ok  ", label)
	else:
		failures += 1
		printerr("  FAIL ", label)


func _init() -> void:
	root.size = Vector2i(1440, 900)
	var saved := {}
	var cf := ConfigFile.new()
	cf.load("user://settings.cfg")
	for k in KEYS:
		saved[k] = cf.get_value("ui", k) if cf.has_section_key("ui", k) else null
	var had_rm := Juice.reduce_motion
	var had_done := Tutorial.is_done()
	Tutorial.set_done(true)

	_test_gating()
	_test_logos()
	var m: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(m)
	for i in 10:
		await process_frame
	check(m.title_screen == null and m.find_children("*", "TitleScreen", true, false).is_empty(), "main.tscn in a --script run shows no title")
	await _test_title(m)

	Juice.set_reduce_motion(had_rm, false)
	Tutorial.set_done(had_done)
	cf = ConfigFile.new()
	cf.load("user://settings.cfg")
	for k in KEYS:
		if saved[k] == null:
			if cf.has_section_key("ui", k):
				cf.erase_section_key("ui", k)
		else:
			cf.set_value("ui", k, saved[k])
	cf.save("user://settings.cfg")
	if FileAccess.file_exists("user://title_test.glassbench"):
		DirAccess.remove_absolute(ProjectSettings.globalize_path("user://title_test.glassbench"))
	print("FAILED: %d" % failures if failures else "All tests passed.")
	quit(1 if failures else 0)


func _test_gating() -> void:
	check(TitleScreen.wants_title(PackedStringArray(["--path", "."]), "windows"), "normal launch shows the title")
	check(not TitleScreen.wants_title(PackedStringArray(["--script", "res://tests/x.gd"]), "x11"), "--script runs skip it")
	check(not TitleScreen.wants_title(PackedStringArray([]), "headless"), "headless skips it")
	check(not TitleScreen.wants_title(PackedStringArray(["--no-title"]), "windows"), "--no-title skips it")
	check(not TitleScreen.wants_title(), "this test run skips it")


func _test_logos() -> void:
	for v in TitleLogo.VARIANTS:
		var l := TitleLogo.new()
		l.size = Vector2(900, 320)
		root.add_child(l)
		l.set_variant(v)
		check(l.variant == v, "%s: variant set" % v)
		for i in 40:
			l.advance(0.12)
			l.queue_redraw()
		check(l.t > 4.0 and l.is_settled(), "%s: animates through its intro" % v)
		l.free()
	var l2 := TitleLogo.new()
	check(l2.piece_count() > 40 and l2.edge_count() > l2.piece_count(), "wordmark has glass pieces and lead lines")
	l2.set_variant("nope")
	check(l2.variant == "workbench" and TitleLogo.DEFAULT == "workbench", "unknown variant falls back to the Workbench default")
	l2.free()
	# Reduce motion: settled frame, time does not move.
	var rm := TitleLogo.new()
	rm.set_animate(false)
	rm.set_variant("workbench")
	var t0 := rm.t
	rm.advance(1.0)
	check(rm.is_settled() and rm.t == t0, "reduce motion: static settled frame")
	rm.free()


func _test_title(m: Node) -> void:
	# Default logo: Workbench, when nothing is saved.
	var cf := ConfigFile.new()
	cf.load("user://settings.cfg")
	if cf.has_section_key("ui", "title_logo"):
		cf.erase_section_key("ui", "title_logo")
		cf.save("user://settings.cfg")
	var ts0: TitleScreen = m.show_title()
	await process_frame
	check(ts0.logo.variant == "workbench", "Workbench is the default title logo")
	# Parallax church backdrop.
	var px := ts0.parallax
	check(px != null and px.layers.size() == 3 and px.get_index() == 0, "parallax backdrop has 3 layers behind everything")
	check(px.size.y <= ts0.size.y - TitleScreen.SILL_H + 1.0 and px.size.x >= ts0.size.x - 1.0, "backdrop fills the room above the sill")
	px.set_pointer(Vector2(1, 0.5))
	for i in 30:
		px.advance(0.05)
	var o0 := px.layer_offset(0)
	var o2 := px.layer_offset(2)
	check(o0.x < 0.0 and o2.x < o0.x * 2.0, "mouse moves the near layer more than the far one (%s / %s)" % [o0, o2])
	Juice.set_reduce_motion(true, false)
	await process_frame
	px.advance(0.05)
	check(px.layer_offset(2) == Vector2.ZERO and not px.animate, "reduce motion holds the parallax still")
	Juice.set_reduce_motion(false, false)
	await process_frame
	ts0.free()
	m.title_screen = null
	await process_frame

	TitleScreen.write_setting("title_logo", "sun")
	TitleScreen.write_setting("title_demo_pet", "false")
	TitleScreen.write_setting("active_pet", "")
	TitleScreen.write_setting("last_project", "")
	var ts: TitleScreen = m.show_title()
	for i in 6:
		await process_frame
	check(is_instance_valid(ts) and ts.get_parent() == m, "show_title adds the overlay to main")
	check(ts.logo.variant == "sun", "title_logo setting picks the variant")
	check(ts.find_child("LogoSwitcher", true, false) == null, "logo switcher is tucked away (in Settings)")
	var sv: TitleSettings = ts.open_settings()
	await process_frame
	check(sv.logo_buttons["sun"].button_pressed, "title Settings shows the current logo")
	sv.logo_buttons["workbench"].pressed.emit()
	check(ts.logo.variant == "workbench" and TitleScreen.read_setting("title_logo", "") == "workbench" and sv.logo_buttons["workbench"].button_pressed, "switcher in title Settings changes and saves the logo")
	sv.close()
	await _settle()
	var f0: int = ts.logo.frames_drawn
	for i in 5:
		await process_frame
	check(ts.logo.frames_drawn > f0 and ts.logo.t > 0.0, "logo animates on the title")
	check(ts.menu_buttons["continue"].disabled, "Continue is off with no recent project")
	check(not ts.do_action("continue"), "Continue without a project does nothing")
	check(ts.default_action() == "new", "Enter defaults to New panel")

	# Theme tiles.
	check(ts.theme_tiles.size() == preload("res://scripts/themes.gd").ids().size(), "one tile per theme")
	var start: String = m.theme_id
	var other := "daylight" if start != "daylight" else "workshop"
	ts.theme_tiles[other].pressed.emit()
	await _settle()
	check(m.theme_id == other, "clicking a tile switches the theme live")
	var tile: Button = ts.selected_tile()
	check(tile == ts.theme_tiles[other] and ts.select_box.position.distance_to(tile.position - Vector2(6, 6)) < 1.0, "selection box moved to the picked tile")
	m.apply_theme(start)
	for i in 3:
		await process_frame
	check(ts.selected_tile() == ts.theme_tiles[start], "box follows a theme change from elsewhere")

	# Pet.
	check(not ts.pet.visible, "no pet without one owned or the demo toggle")
	ts.demo_check.button_pressed = true
	ts.set_demo_pet(true)
	await process_frame
	check(ts.pet.visible and ts.pet.species == TitleScreen.DEMO_PET, "Demo pet toggle shows a pet (Designer)")
	var c0: int = ts.pet.count
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = true
	ts.pet._gui_input(ev)
	ts.pet.pet()
	check(ts.pet.count == c0 + 2 and TitleScreen.read_setting("title_pet_pets", "") == str(c0 + 2), "clicking the pet counts and saves")
	ts.pet.set_species("goldfish")
	check(ts.pet.shape == "fish", "set_species maps pet ids to sprites")
	ts.pet.set_species("unknown_beast")
	check(ts.pet.shape == "blob", "unknown species gets the placeholder")
	TitleScreen.write_setting("active_pet", "bench_gecko")
	ts._sync_pet()
	check(ts.pet.species == "bench_gecko", "an active pet takes the sill")
	for i in 30:
		ts.pet.step(0.1)
	check(ts.pet.position.x >= ts.pet.walk_min and ts.pet.position.x <= ts.pet.walk_max, "pet walks inside the sill")

	# Esc: never scary, only skips the intro.
	ts.logo.set_variant("leaded")
	var esc := InputEventKey.new()
	esc.keycode = KEY_ESCAPE
	esc.pressed = true
	root.push_input(esc)
	await process_frame
	check(is_instance_valid(ts) and not ts.closing and ts.logo.is_settled(), "Esc skips the intro and keeps the title")

	# Routing.
	var quits := [0]
	ts.quit_hook = func() -> void: quits[0] += 1
	check(ts.do_action("quit") and quits[0] == 1 and is_instance_valid(ts), "Quit routes to the quit hook")
	await _test_title_settings(m, ts)
	check(ts.do_action("new"), "New panel routes")
	await _settle()
	check(not is_instance_valid(ts) and m.title_screen == null, "the title closes after New panel")
	check(m.current_path == "", "New panel started a fresh project")

	# Continue with a saved project.
	m._write("user://title_test.glassbench")
	check(TitleScreen.read_setting("last_project", "") == "user://title_test.glassbench", "saving records the last project")
	m.current_path = ""
	ts = m.show_title()
	await process_frame
	check(not ts.menu_buttons["continue"].disabled and ts.menu_buttons["continue"].text.contains("title_test"), "Continue names the last project")
	check(ts.default_action() == "continue", "Enter defaults to Continue when there is one")
	ts.do_action("continue")
	await _settle()
	check(m.current_path == "user://title_test.glassbench", "Continue opens the last project")

	ts = m.show_title()
	await process_frame
	ts.do_action("open")
	await _settle()
	var dlg: Array = m.find_children("*", "FileDialog", true, false)
	check(not is_instance_valid(ts) and dlg.size() > 0, "Open closes the title and shows the file dialog")
	for d in dlg:
		d.queue_free()

	ts = m.show_title()
	await process_frame
	ts.do_action("tutorial")
	await _settle()
	check(m.tutorial.active, "Tutorial starts the tour")
	m.tutorial.skip()

	# Reduce motion: the title shows a still logo and closes at once.
	Juice.set_reduce_motion(true, false)
	ts = m.show_title()
	await process_frame
	check(not ts.logo.animate and ts.logo.is_settled(), "reduce motion: static logo on the title")
	ts.do_action("new")
	check(not is_instance_valid(ts) or ts.is_queued_for_deletion(), "reduce motion: closes without a fade")
	Juice.set_reduce_motion(false, false)
	await process_frame


func _test_title_settings(m: Node, ts: TitleScreen) -> void:
	var canvas_open: bool = m.settings_panel != null and m.settings_panel.visible
	check(ts.do_action("settings") and ts.settings_open() and is_instance_valid(ts), "Settings opens the title's own settings sheet")
	await process_frame
	var sv := ts.settings_view
	check(not canvas_open and (m.settings_panel == null or not m.settings_panel.visible), "not the canvas gear popover")
	check(sv.is_title_styled() and sv.get_parent() == ts and sv.visible, "the sheet is styled for the title and sits over it")
	check(sv.panel is SettingsPanel and sv.panel.grid_step.is_inside_tree() and sv.is_ancestor_of(sv.panel.grid_step), "it reuses SettingsPanel's controls")
	check(sv.find_child("GlassStrip", true, false) != null and sv.find_child("TitleCard", true, false) != null, "stained glass strip and Title screen card")
	# A change persists to the same settings file, and the canvas sees it.
	var gs: OptionButton = sv.panel.grid_step
	var pick := 0 if gs.selected != 0 else 1
	gs.select(pick)
	gs.item_selected.emit(pick)
	check(is_equal_approx(m.canvas.grid_step_in, SettingsPanel.GRID_STEPS[pick]), "grid step changes live")
	check(TitleScreen.read_setting("grid_step", "") == str(SettingsPanel.GRID_STEPS[pick]), "and is saved to user://settings.cfg")
	m.open_settings()
	check(m.settings_panel.grid_step.selected == pick, "the canvas gear shows the same value")
	m.settings_panel.hide()
	# Esc closes the sheet but keeps the title.
	var esc := InputEventKey.new()
	esc.keycode = KEY_ESCAPE
	esc.pressed = true
	root.push_input(esc)
	await _settle()
	check(not ts.settings_open() and not sv.visible and is_instance_valid(ts) and not ts.closing, "Esc closes the sheet, the title stays")


## Waits for the title's fade (0.4 s real time; headless frames can run faster than 60 fps).
func _settle() -> void:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 700:
		await process_frame
