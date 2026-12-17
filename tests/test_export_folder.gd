extends SceneTree
## Pattern export buttons save straight into the export folder (no file picker) and report it.

var failures := 0


func _init() -> void:
	root.size = Vector2i(1440, 900)
	var m: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(m)
	for i in 12:
		await process_frame
	var dir := "/tmp/gb_export_test"
	DirAccess.make_dir_recursive_absolute(dir)
	m._save_setting("export_dir", dir)
	var c = m.canvas
	c.project.name = "Test panel"
	c.project.shapes.append({"type": "line", "a": Vector2(4, 0), "b": Vector2(4, 8)})
	c.project.shapes.append({"type": "line", "a": Vector2(0, 4), "b": Vector2(8, 4)})
	c.refresh_pieces()
	m.show_step(2)
	await process_frame
	check(m.export_dir() == dir, "export folder setting is used")
	var names := []
	for b in m.pattern_card.find_children("*", "Button", true, false):
		names.append((b as Button).text)
	check(names.has("Pattern PDF") and names.has("Pattern SVG") and names.has("Templates PDF") and names.count("Pattern PDF") == 1, "three distinct export buttons (%s)" % [names])
	check(m.export_to_folder("pdf") >= 1 and FileAccess.file_exists(dir + "/Test_panel.pdf"), "Pattern PDF saves into the folder")
	var res: Label = m.pat["result"]
	check(res.text.begins_with("Saved") and res.text.contains(dir), "result line shows where it went (%s)" % res.text)
	check(m.export_to_folder("svg") >= 1 and FileAccess.file_exists(dir + "/Test_panel.svg"), "Pattern SVG saves into the folder")
	check(m.export_to_folder("pdf", true) >= 1 and FileAccess.file_exists(dir + "/Test_panel_templates.pdf"), "Templates PDF saves into the folder")
	m._save_setting("export_dir", "/nonexistent/xyz")
	check(m.export_dir().ends_with("Glass Bench"), "missing folder falls back to Documents/Glass Bench (%s)" % m.export_dir())
	m._save_setting("export_dir", "")
	# panel size quick picks
	var sp: OptionButton = m.size_preset
	sp.select(1)
	sp.item_selected.emit(1)
	check(is_equal_approx(c.project.width_in, 11.0) and is_equal_approx(c.project.height_in, 17.0), "Ledger pick sets 11 x 17")
	sp.select(0)
	sp.item_selected.emit(0)
	check(is_equal_approx(c.project.width_in, 8.5) and is_equal_approx(c.project.height_in, 11.0), "Letter pick sets 8.5 x 11")
	m.width_spin.value = 9.0
	check(sp.selected == 2, "typing another size shows Custom")
	var np := ProjectData.new()
	check(is_equal_approx(np.width_in, 8.0), "data default unchanged (Letter default is applied by main for real runs)")
	root.remove_child(m)
	m.free()
	print("FAILED: %d" % failures if failures else "All tests passed.")
	quit(1 if failures else 0)


func check(cond: bool, label: String) -> void:
	if cond:
		print("  ok  ", label)
	else:
		failures += 1
		print("  FAIL ", label)
