extends SceneTree
## godot --headless --path . --script res://tests/test_settings_panel.gd

var failures := 0


func check(cond: bool, label: String) -> void:
	if cond:
		print("  ok  ", label)
	else:
		failures += 1
		printerr("  FAIL ", label)


func _init() -> void:
	var m: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(m)
	for i in 10:
		await process_frame
	var c: DesignCanvas = m.canvas
	var p := SettingsPanel.new()
	p.setup(m)
	await process_frame
	check(p.get_parent() == m, "panel parented to main")

	for k in ["axes", "fill", "hud", "cmd", "osnap", "gsnap", "ortho", "snap_mid"]:
		check(not p.checks.has(k), "no %s toggle in Settings (status bar has it)" % k)
	check(p.grid_style == null and p.grid_step == null and p.mode_btns.is_empty(), "no grid or mode controls in Settings")
	c.show_axes = false
	c.show_hud = false
	c.snap_enabled = false
	c.snaps["mid"] = false
	c.ortho = true
	c.grid_mode = "hex"
	c.grid_step_in = 1.0
	m._set_cmdline(false)
	var n0: bool = c.show_numbers
	p.checks["numbers"].button_pressed = not n0
	check(c.show_numbers == not n0, "Piece numbers toggle reaches canvas")
	check(p.ribbon_btns.size() == 4 and p.ribbon_btns["top"].button_pressed, "Ribbon row has 4 buttons, Top active")
	p.ribbon_btns["left"].pressed.emit()
	check(m.ribbon.pos == "left" and p._read("ribbon_pos", "") == "left", "Ribbon Left applies and persists")
	p.ribbon_btns["bottom"].pressed.emit()
	check(m.ribbon.pos == "bottom" and p._read("ribbon_pos", "") == "bottom", "Ribbon Bottom applies and persists")
	m.ribbon.set_position_mode("right")
	p.refresh()
	check(p.ribbon_btns["right"].button_pressed, "refresh shows the current position")
	p.paper.select(1)
	p.paper.item_selected.emit(1)
	p.foil.select(2)
	p.foil.item_selected.emit(2)
	check(p._read("paper", "") == "ledger" and p._read("foil_width", "") == "7/32", "paper/foil stored")
	p.checks["clock24"].button_pressed = true
	check(p._read("clock_24h", "") == "true", "clock_24h stored")

	p._swatches["daylight"].pressed.emit()
	check(m.theme_id == "daylight", "swatch changes theme")
	p.open_at(Rect2(1200, 10, 30, 30))
	await process_frame
	check(p.visible, "popup opens")
	p.hide()

	p.reset_settings()
	check(c.show_axes and c.show_hud and c.snap_enabled and not c.ortho, "reset canvas flags")
	check(c.grid_mode == "square" and is_equal_approx(c.grid_step_in, 0.5) and c.snaps["mid"], "reset grid (1/2 in step) and snaps")
	check(m.theme_id == "workshop" and m.cmdline_on, "reset theme and command line")
	check(m.ribbon.pos == "top" and not c.show_numbers, "reset ribbon position and numbers")
	check(p._read("paper", "letter") == "letter" and not FileAccess.file_exists(SettingsPanel.SETTINGS_PATH), "reset clears file")
	check(p.checks["clock24"].button_pressed == false, "controls resynced")

	m.apply_theme("workshop")
	print("All tests passed." if failures == 0 else "FAILED: %d" % failures)
	quit(1 if failures else 0)
