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

	p.checks["axes"].button_pressed = false
	check(not c.show_axes, "axes toggle reaches canvas")
	p.checks["hud"].button_pressed = false
	check(not c.show_hud, "HUD toggle reaches canvas")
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
	p.checks["osnap"].button_pressed = false
	check(not c.snap_enabled, "object snap master")
	p.checks["snap_mid"].disabled = false
	p.checks["snap_mid"].button_pressed = false
	check(not c.snaps["mid"], "per-kind snap")
	p.checks["ortho"].button_pressed = true
	check(c.ortho, "ortho")
	p.grid_style.item_selected.emit(1)
	p.grid_style.select(1)
	check(c.grid_mode == "hex", "grid style hex")
	p.grid_step.select(3)
	p.grid_step.item_selected.emit(3)
	check(is_equal_approx(c.grid_step_in, 1.0), "grid step 1 in")
	p.checks["cmd"].button_pressed = false
	check(not m.cmdline_on, "command line off")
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
	check(p.checks["axes"].button_pressed and not p.checks["ortho"].button_pressed, "controls resynced")

	m.apply_theme("workshop")
	print("All tests passed." if failures == 0 else "FAILED: %d" % failures)
	quit(1 if failures else 0)
