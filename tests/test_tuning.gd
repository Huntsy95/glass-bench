extends SceneTree
## Debug tuning registry + Ctrl+Shift+D menu checks. Run with:
##   godot --headless --path . --script res://tests/test_tuning.gd

const TEST_DIR := "user://tuning_test"

var failures := 0
var _events: Array = []


func _init() -> void:
	Tuning.dir = TEST_DIR
	_wipe()
	_test_register_get()
	_test_changed_signal()
	_test_persist()
	_test_presets_and_copy()
	_test_builtins_and_edge_live()
	_test_game_speed()
	await _test_menu_over_minigame()
	await _test_menu_over_cut()
	_wipe()
	print("FAILED: %d" % failures if failures else "All tests passed.")
	quit(1 if failures else 0)


func check(cond: bool, label: String) -> void:
	if cond:
		print("  ok  ", label)
	else:
		failures += 1
		printerr("  FAIL ", label)


func _wipe() -> void:
	for sub in [TEST_DIR.path_join("presets"), TEST_DIR]:
		var d := DirAccess.open(sub)
		if d:
			for f in d.get_files():
				d.remove(f)
	Tuning._clear_for_tests()


func _on_changed(k: String, v: float) -> void:
	_events.append([k, v])


func _key(code: Key, pressed := true, ctrl := false, shift := false) -> InputEventKey:
	var e := InputEventKey.new()
	e.keycode = code
	e.physical_keycode = code
	e.pressed = pressed
	e.ctrl_pressed = ctrl
	e.shift_pressed = shift
	return e


func _test_register_get() -> void:
	check(Tuning.get_f("nope.never", 4.25) == 4.25, "get_f of an unregistered key returns the fallback")
	Tuning.register("t.speed", 2.0, 0.5, 5.0, "Test speed", "Test", 0.1, "x")
	check(Tuning.get_f("t.speed", 99.0) == 2.0, "registered default wins over the call-site fallback")
	check(Tuning.groups().has("Test") and Tuning.keys("Test") == ["t.speed"], "group and key listed")
	var d := Tuning.def("t.speed")
	check(d.label == "Test speed" and d.min == 0.5 and d.max == 5.0 and d.unit == "x", "definition kept")
	Tuning.set_f("t.speed", 9.0, false)
	check(Tuning.get_f("t.speed", 0.0) == 5.0, "set_f clamps to max")
	check(Tuning.is_changed("t.speed"), "changed flag on")
	Tuning.set_f("t.speed", 2.0, false)
	check(not Tuning.is_changed("t.speed"), "back to default drops the override")
	Tuning.set_f("t.speed", 3.0, false)
	Tuning.register("t.speed", 2.0, 0.5, 2.5, "Test speed", "Test")
	check(Tuning.get_f("t.speed", 0.0) == 2.5, "re-register keeps the override, clamped to the new range")
	Tuning.reset("t.speed", false)
	check(Tuning.get_f("t.speed", 0.0) == 2.0 and not Tuning.is_changed("t.speed"), "reset restores the default")
	Tuning.set_f("t.free", 7.0, false)
	check(Tuning.get_f("t.free", 1.0) == 7.0, "unregistered keys can still be overridden")
	Tuning.reset("t.free", false)


func _test_changed_signal() -> void:
	_events.clear()
	Tuning.changed.connect(_on_changed)
	Tuning.register("t.a", 1.0, 0.0, 2.0, "A", "Test")
	Tuning.register("t.b", 1.0, 0.0, 2.0, "B", "Test2")
	Tuning.set_f("t.a", 1.5, false)
	check(_events == [["t.a", 1.5]], "changed fires with key and value")
	Tuning.set_f("t.a", 1.5, false)
	check(_events.size() == 1, "no signal when nothing moves")
	Tuning.set_f("t.b", 0.5, false)
	Tuning.reset_group("Test", false)
	check(_events.back() == ["t.a", 1.0] and Tuning.is_changed("t.b"), "group reset only resets that group")
	Tuning.reset_all(false)
	check(_events.back() == ["t.b", 1.0] and Tuning.overrides().is_empty(), "reset all")
	Tuning.changed.disconnect(_on_changed)  # never leave a connection on the script at exit


func _test_persist() -> void:
	Tuning.set_f("t.a", 1.75)
	Tuning.set_f(Tuning.GAME_SPEED, 0.5)
	check(FileAccess.file_exists(Tuning.overrides_path()), "overrides saved to %s" % Tuning.overrides_path())
	var txt := FileAccess.get_file_as_string(Tuning.overrides_path())
	check(txt.contains("t.a") and not txt.contains(Tuning.GAME_SPEED), "only real tunables saved (game speed is not)")
	Tuning._clear_for_tests()
	check(Tuning.get_f("t.a", 1.0) == 1.0, "cleared registry falls back")
	Tuning.register("t.a", 1.0, 0.0, 2.0, "A", "Test")
	Tuning.load_overrides()
	check(Tuning.get_f("t.a", 0.0) == 1.75, "override loaded back from disk")
	check(Tuning.game_speed() == 1.0, "game speed starts at 1x after a reload")
	Tuning.reset("t.a")
	Tuning._clear_for_tests()
	Tuning.register("t.a", 1.0, 0.0, 2.0, "A", "Test")
	Tuning.load_overrides()
	check(not Tuning.is_changed("t.a"), "reset is persisted too")


func _test_presets_and_copy() -> void:
	Tuning.register("t.a", 1.0, 0.0, 2.0, "A", "Test")
	Tuning.set_f("t.a", 0.25, false)
	check(Tuning.save_preset("Easy mode"), "preset saved")
	check(Tuning.list_presets().has("Easy_mode"), "preset listed (%s)" % [Tuning.list_presets()])
	var copied := Tuning.changed_text()
	check(copied.contains("t.a = 0.25") and copied.contains("default 1"), "copy text lists key, value and default")
	Tuning.reset_all(false)
	check(Tuning.changed_text().contains("no changes"), "copy text with nothing changed")
	check(Tuning.load_preset("Easy mode") and Tuning.get_f("t.a", 0.0) == 0.25, "preset loads back")
	check(not Tuning.load_preset("missing"), "a missing preset is refused")
	check(Tuning.delete_preset("Easy mode") and Tuning.list_presets().is_empty(), "preset deleted")
	Tuning.reset_all()


func _test_builtins_and_edge_live() -> void:
	Tuning._clear_for_tests()
	for g in ["Debug", "Cut", "Edge run", "Layout", "Scoring", "Sound"]:
		check(Tuning.groups().has(g), "built-in group %s" % g)
	check(is_equal_approx(Tuning.get_f("cut.artisan.decay", 0.0), float(CutMinigame.DIFFICULTY["artisan"]["decay"])),
		"cut decay slider starts from the game value")
	check(is_equal_approx(Tuning.get_f("cut.tension_base", 0.0), CutMinigame.TENSION_BASE), "break slider speed from the game")
	check(is_equal_approx(Tuning.get_f("cut.grind_allowance", 0.0), 1.0 / 16.0)
		and is_equal_approx(float(Tuning.def("cut.grind_allowance").max), 1.0 / 8.0), "grind allowance 1/16 in, up to 1/8 in")
	var sfx_map: Dictionary = (load("res://scripts/audio/sfx.gd") as Script).get_script_constant_map()
	check(Tuning.get_f("sfx.level.snap", 0.0) == float(sfx_map.get("LEVEL", {}).get("snap", -1.0)), "sound level from sfx.gd")
	check(Tuning.get_f("layout.rotate_step_deg", 0.0) == LayoutView.ROTATE_STEP_DEG, "layout rotate step")
	check(is_equal_approx(EdgeRun.drift_rate(0.0), EdgeRun.DRIFT_BASE), "edge drift default")
	Tuning.set_f("edge.drift_base", 0.5, false)
	check(is_equal_approx(EdgeRun.drift_rate(0.0), 0.5), "edge run reads drift live")
	Tuning.set_f("edge.beat_period", 3.0, false)
	var g := (load("res://scenes/game/edge_run.tscn") as PackedScene).instantiate() as EdgeRun
	g.autostart_demo = false
	g.rng_seed = 7
	g.start(PackedVector2Array([Vector2(0, 0), Vector2(4, 0), Vector2(4, 4), Vector2(0, 4)]), {"name": "T"}, "grind")
	g.set_advance(true)
	g.step(10.0 / g.speed)
	g.step(1.5)
	check(g.phase == EdgeRun.Phase.BEAT and is_equal_approx(g.ring_t, 0.5), "beat ring uses the tuned period (%.2f)" % g.ring_t)
	g.free()
	Tuning.reset_all(false)


func _test_game_speed() -> void:
	Tuning.set_f(Tuning.GAME_SPEED, 0.25, false)
	check(Engine.time_scale == 0.25, "game speed slider sets Engine.time_scale")
	Tuning.set_f(Tuning.GAME_SPEED, 5.0, false)
	check(Engine.time_scale == 2.0, "game speed tops out at 2x")
	Tuning.reset(Tuning.GAME_SPEED, false)
	check(Engine.time_scale == 1.0, "reset game speed")
	Tuning.set_f(Tuning.SHOW_HITBOXES, 1.0, false)
	check(Tuning.show_hitboxes(), "show hitboxes toggle")
	Tuning.reset(Tuning.SHOW_HITBOXES, false)


func _test_menu_over_minigame() -> void:
	var host := Control.new()
	host.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(host)
	var g := (load("res://scenes/game/edge_run.tscn") as PackedScene).instantiate() as EdgeRun
	g.autostart_demo = false
	host.add_child(g)
	g.start(PackedVector2Array([Vector2(0, 0), Vector2(6, 0), Vector2(6, 6), Vector2(0, 6)]), {"name": "T"}, "grind")
	var menu := Tuning.install(host, false) as TuningMenu
	await process_frame
	check(menu != null and not menu.visible, "menu installed, hidden")
	check(menu.layer > 0, "menu draws on its own layer above the minigame")
	root.push_input(_key(KEY_D, true, true, true))
	await process_frame
	check(menu.visible, "Ctrl+Shift+D opens the menu over a minigame")
	check(g.steer == 0.0, "the hotkey's D press does not reach the minigame")
	root.push_input(_key(KEY_D, false, true, true))
	root.push_input(_key(KEY_SPACE, true))
	await process_frame
	check(g.advance_held, "other keys still reach the minigame while the menu is open")
	root.push_input(_key(KEY_SPACE, false))
	# rows: slider + number field + reset, groups collapsible, search
	var rows: Dictionary = menu._rows
	check(rows.has("edge.steer_rate") and rows["edge.steer_rate"].has("slider") and rows["edge.steer_rate"].has("spin"), "slider and number field per row")
	(rows["edge.steer_rate"].spin as SpinBox).value = 3.0
	check(is_equal_approx(Tuning.get_f("edge.steer_rate", 0.0), 3.0), "number field sets the value")
	check(is_equal_approx((rows["edge.steer_rate"].slider as HSlider).value, 3.0), "slider follows the number field")
	check(not (rows["edge.steer_rate"].reset as Button).disabled, "row reset enabled once changed")
	(rows["edge.steer_rate"].reset as Button).pressed.emit()
	check(not Tuning.is_changed("edge.steer_rate") and is_equal_approx((rows["edge.steer_rate"].slider as HSlider).value, EdgeRun.STEER_RATE), "row reset")
	var gn: Dictionary = menu._group_nodes["Edge run"]
	var was: bool = (gn.body as Control).visible
	(gn.header as Button).pressed.emit()
	check((gn.body as Control).visible != was, "group header collapses / expands")
	menu.search.text = "steer"
	menu.search.text_changed.emit("steer")
	check((rows["edge.steer_rate"].box as Control).visible and not (rows["edge.slip_cost"].box as Control).visible, "search filters rows")
	check(not (menu._group_nodes["Sound"].box as Control).visible, "groups with no match hide")
	menu.search.text = ""
	menu.search.text_changed.emit("")
	root.push_input(_key(KEY_ESCAPE, true))
	await process_frame
	check(not menu.visible, "Esc closes the menu")
	check(g.phase != EdgeRun.Phase.IDLE and is_instance_valid(g), "and does not also cancel the minigame")
	var cancelled := [false]
	g.cancelled.connect(func() -> void: cancelled[0] = true)
	root.push_input(_key(KEY_ESCAPE, true))
	await process_frame
	check(cancelled[0], "with the menu closed Esc goes back to the minigame")
	root.push_input(_key(KEY_D, true, true, true))
	await process_frame
	check(menu.visible, "reopens")
	root.push_input(_key(KEY_D, true, true, true))
	await process_frame
	check(not menu.visible, "Ctrl+Shift+D toggles closed")
	host.queue_free()
	await process_frame
	Tuning.reset_all(false)


## The real app: main.gd installs the menu and it opens over the cut minigame.
func _test_menu_over_cut() -> void:
	var m: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(m)
	for i in 3:
		await process_frame
	var menu: TuningMenu = null
	for c in m.get_children():
		if c is TuningMenu:
			menu = c
	check(menu != null, "main.gd installs the tuning menu")
	if menu == null:
		m.queue_free()
		return
	var cut := (load("res://scenes/game/cut_minigame.tscn") as PackedScene).instantiate()
	m.add_child(cut)  # a full-window overlay added after the menu, like main.cut_piece_start
	await process_frame
	root.push_input(_key(KEY_D, true, true, true))
	await process_frame
	check(menu.visible, "Ctrl+Shift+D opens over the cut minigame")
	check(menu.root.theme == (m as Control).theme, "menu uses the app theme")
	var font: Font = menu.root.theme.default_font if menu.root.theme else null
	check(font != null and font.resource_path.get_file().begins_with("SpaceGrotesk"), "Space Grotesk")
	menu.close()
	m.queue_free()
	await process_frame
