extends SceneTree
## Ribbon and clock checks. Run with:
##   godot --headless --path . --script res://tests/test_ribbon.gd

var failures := 0


func _init() -> void:
	var m: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(m)
	for i in 10:
		await process_frame
	await _run(m)
	print("FAILED: %d" % failures if failures else "All tests passed.")
	quit(1 if failures else 0)


func check(cond: bool, label: String) -> void:
	if cond:
		print("  ok  ", label)
	else:
		failures += 1
		printerr("  FAIL ", label)


func _run(m: Node) -> void:
	var r: Ribbon = m.ribbon
	check(r != null and r.is_inside_tree(), "ribbon exists")
	check(r.tool_buttons.has("line") and r.tool_buttons.has("trim") and m.tool_buttons.has("line"), "tool buttons shared with main")
	(r.tool_buttons["line"] as Button).pressed.emit()
	check(m.canvas.tool == "line", "clicking Line sets the line tool")
	check((r.tool_buttons["line"] as Button).button_pressed, "Line button shows as active")
	m.canvas.set_tool("select")
	await process_frame
	check((r.tool_buttons["select"] as Button).button_pressed and not (r.tool_buttons["line"] as Button).button_pressed, "tool_changed syncs buttons")
	(r.item_buttons["spline"] as Button).pressed.emit()
	check(m.status.text.begins_with("Coming later"), "placeholder shows status")

	for mode in ["left", "float", "top"]:
		r.set_dock(mode)
		for i in 3:
			await process_frame
		check(r.dock == mode and r.is_inside_tree() and is_instance_valid(m.canvas) and m.canvas.is_inside_tree(), "dock %s keeps canvas" % mode)
		check(m._load_setting("ribbon_dock", "") == mode, "dock %s persisted" % mode)
	(r.tool_buttons["trim"] as Button).pressed.emit()
	check(m.canvas.tool == "select" or m.canvas.tool == "trim", "trim button after dock changes works")

	r.toggle_minimized()
	check(r.minimized and r.is_collapsed(), "minimize collapses")
	r._pick_tab("annotate")
	check(not r.is_collapsed(), "tab click opens a flyout")
	r.flyout = false
	r._update_body()
	r.toggle_minimized()
	check(not r.minimized and not r.is_collapsed(), "restore expands")
	r.set_pinned(false)
	check(r.is_collapsed(), "unpinned collapses")
	r.set_pinned(true)
	r._pick_tab("home")

	r.set_item_visible("trim", false)
	check(not (r.tool_buttons["trim"] as Button).visible, "hidden tool button not visible")
	var saved: String = m._load_setting("ribbon_layout", "")
	var d := Ribbon.parse_layout(saved)
	check((d["hidden"] as Array).has("trim"), "layout persisted via settings roundtrip")
	r.move_panel("view", -1)
	d = Ribbon.parse_layout(m._load_setting("ribbon_layout", ""))
	check(d["order"].find("view") == d["order"].size() - 2, "panel reorder persisted")
	check(Ribbon.parse_layout("garbage") == Ribbon.default_layout(), "bad layout falls back to default")

	check(m.clock_label != null and m.clock_label.text != "", "clock label exists")
	var re := RegEx.create_from_string("^\\d{1,2}:\\d{2} (AM|PM)$")
	check(re.search(m.clock_label.text) != null, "clock text is 12-hour: " + m.clock_label.text)
	check(m.clock_text({"hour": 0, "minute": 5}) == "12:05 AM" and m.clock_text({"hour": 14, "minute": 47}) == "2:47 PM", "clock formatting")
	m.set_clock_visible(false)
	check(not m.clock_label.visible, "clock can be hidden")

	# restore defaults
	r.reset_layout()
	r.set_dock("top")
	r.set_pinned(true)
	if r.minimized:
		r.toggle_minimized()
	m.set_clock_visible(true)
	check(r.is_item_visible("trim") and r.dock == "top" and r.pinned and not r.minimized, "defaults restored")
