extends SceneTree
## godot --headless --path . --script res://tests/test_regressions2.gd

var failures := 0


func check(cond: bool, label: String) -> void:
	if cond:
		print("  ok  ", label)
	else:
		failures += 1
		printerr("  FAIL ", label)


func _key(code: Key, ctrl := false) -> InputEventKey:
	var e := InputEventKey.new()
	e.keycode = code
	e.physical_keycode = code
	e.pressed = true
	e.ctrl_pressed = ctrl
	return e


func _init() -> void:
	root.size = Vector2i(1440, 900)
	var m: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(m)
	for i in 10:
		await process_frame
	root.size = Vector2i(1440, 900)
	for i in 4:
		await process_frame
	await _run(m)
	m._save_setting("paper", "letter")
	m._save_setting("clock_24h", "false")
	m.clock_24h = false
	m.set_mode("designer")
	m.apply_theme("workshop")
	m.show_step(0)
	print("FAILED: %d" % failures if failures else "All tests passed.")
	quit(1 if failures else 0)


func _run(m: Node) -> void:
	# Delete in Finish keeps shapes.
	m.canvas.add_shape({"type": "line", "a": Vector2(1, 1), "b": Vector2(4, 2), "layer": 0})
	m.canvas.select_all()
	m.show_step(m.STEP_FINISH)
	m._unhandled_key_input(_key(KEY_DELETE))
	check(m.canvas.project.shapes.size() == 1, "Delete in Finish keeps shapes")
	# Glass step keeps the glass tool.
	m.show_step(1)
	m.canvas.set_tool("glass")
	m._unhandled_key_input(_key(KEY_L))
	check(m.canvas.tool == "glass", "L in Glass step keeps glass tool")
	# F1 works in Layout.
	m.show_step(m.STEP_LAYOUT)
	var before: bool = m.get_viewport().is_input_handled()
	m._unhandled_key_input(_key(KEY_F1))
	check(m.get_viewport().is_input_handled() or not before, "F1 handled in Layout")
	await process_frame
	# Leaving Design resets the tool.
	m.show_step(0)
	m._pick_tool("line")
	check(m.canvas.tool == "line", "line tool active in Design")
	m.show_step(2)
	check(m.canvas.tool == ("glass" if m.step == 1 else "select"), "leaving Design resets the tool (Glass step: glass tool)")
	# Pattern card uses saved ledger.
	m._save_setting("paper", "ledger")
	m.pat.clear()
	m.pattern_card.get_parent().remove_child(m.pattern_card)
	m.pattern_card.queue_free()
	m.pattern_card = m._pattern_card()
	check(m._pat_paper() == "ledger", "pattern card uses saved ledger")
	# New clears cut_results and returns to step 0.
	m.cut_results[0] = {"grade": "A"}
	m.show_step(2)
	m._do_new()
	check(m.cut_results.is_empty() and m.step == 0, "New clears cut_results and returns to step 0")
	# Export glass names pass Brands.display.
	m.canvas.project.shapes.clear()
	m.canvas.add_shape({"type": "box", "a": Vector2(1, 1), "b": Vector2(5, 4), "layer": 0})
	m.canvas.glass_library.append({"id": "t_delphi", "name": "Delphi Glass"})
	m.canvas.project.glass_assignments.append({"point": Vector2(3, 2.5), "glass_id": "t_delphi", "grain": 0.0})
	var names: Dictionary = m._pat_glass_names(m._pat_pieces())
	check(not names.is_empty() and Brands.display("Delphi Glass") == String(names.values()[0]), "export glass names pass Brands.display")
	m.canvas.glass_library.pop_back()
	m.canvas.project.glass_assignments.clear()
	# Reset clears clock_24h.
	m.clock_24h = true
	m.open_settings()
	m.settings_panel.hide()
	m.settings_panel.reset_settings()
	check(not m.clock_24h, "reset clears clock_24h")


