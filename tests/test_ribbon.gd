extends SceneTree
## Compact ribbon, split-button variants, header icons and clock. Run with:
##   godot --headless --path . --script res://tests/test_ribbon.gd

var failures := 0


func _init() -> void:
	# A saved ribbon position is restored at startup.
	var cf := ConfigFile.new()
	cf.load("user://settings.cfg")
	cf.set_value("ui", "ribbon_pos", "left")
	cf.set_value("ui", "ribbon_variants", "")
	cf.save("user://settings.cfg")
	root.size = Vector2i(1440, 900)
	var m: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(m)
	for i in 10:
		await process_frame
	root.size = Vector2i(1440, 900)
	for i in 4:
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
	var c: DesignCanvas = m.canvas
	check(r != null and r.is_inside_tree(), "ribbon exists")
	check(r.pos == "left" and m._load_setting("ribbon_pos", "") == "left", "saved ribbon_pos loads at startup")
	check(r.find_child("Pin", true, false) == null, "no dock or pin controls")
	var gear := 0
	for b in r.find_children("*", "Button", true, false):
		var tt: String = (b as Button).tooltip_text
		if tt.begins_with("Customize") or tt.begins_with("Pin") or tt.begins_with("Dock"):
			gear += 1
	check(gear == 0, "no customize / dock / pin buttons")

	# Every position builds, the canvas keeps most of the window, flyout works.
	for mode in Ribbon.POSITIONS:
		r.set_position_mode(mode)
		for i in 3:
			await process_frame
		var frame := m.find_child("CanvasFrame", true, false) as Control
		var share := frame.size.x * frame.size.y / (1440.0 * 900.0)
		var side_w: float = 304.0 + 10.0  # the right-hand side panel is not the ribbon's to give back
		var share_ex := frame.size.x * frame.size.y / ((1440.0 - side_w) * 900.0)
		check(r.pos == mode and r.get_parent() == r.holders[mode] and r.is_visible_in_tree(), "%s: ribbon placed and visible" % mode)
		check(share >= 0.65 and share_ex >= 0.75, "%s: canvas frame is %.0f%% of the window, %.0f%% of the area left of the side panel" % [mode, share * 100.0, share_ex * 100.0])
		check(m._load_setting("ribbon_pos", "") == mode, "%s: persisted" % mode)
		var hud: Rect2 = m.hud_layer.get_global_rect()
		check(frame.get_global_rect().encloses(hud) and not r.get_global_rect().intersects(m.cmd_box.get_global_rect()), "%s: overlay row not covered" % mode)
		if r.is_vertical():
			check(r.size.x <= 110 and r.size.y > 300, "%s: compact vertical strip (%.0f px wide)" % [mode, r.size.x])
		else:
			check(r.size.y <= 60 and r.size.x > 600, "%s: compact one row (%.0f px high)" % [mode, r.size.y])
		var ab := r.item_buttons["array"] as Button
		var menu := r.open_variants("array")
		await process_frame
		var bx := ab.get_global_rect()
		check(menu.visible and menu.item_count == 3, "%s: flyout opens" % mode)
		if mode == "left":
			check(menu.position.x >= int(bx.end.x), "left: flyout opens to the side")
		if mode == "right":
			check(menu.position.x + menu.size.x <= int(bx.position.x) + 2, "right: flyout opens to the side")
		menu.hide()
		r.select_tab("glass")
		check((r.tab_boxes["glass"] as Control).visible and not (r.tab_boxes["home"] as Control).visible, "%s: tool set switch" % mode)
		r.select_tab("home")
	m.run_command("RIBBON BOTTOM")
	check(r.pos == "bottom", "RIBBON BOTTOM command")
	m.run_command("ribbon left")
	check(r.pos == "left", "RIBBON LEFT command")
	check(not m.run_command("ribbon sideways") and r.pos == "left", "bad RIBBON argument ignored")
	r.set_position_mode("top")

	r.choose_variant("trim", "extend")
	check(c.tool == "trim" and c.extend_mode and r.face_of("trim") == "extend", "Extend variant keeps the extend face")
	r.choose_variant("box", "nope")
	check(r.face_of("box") == "box", "unknown variant ignored")
	check(Ribbon.parse_variants("[1]") == Ribbon.default_variants(), "bad variants fall back to default")
	c.set_tool("select")

	# No tab row: the step bar picks the tool set; the old More tab lives in the "..." flyout.
	var tabs := 0
	for b in r.find_children("*", "Button", true, false):
		if (b as Button).theme_type_variation == "RibbonTab" or (b as Button).text in ["Home", "Glass", "More ▾"]:
			tabs += 1
	check(tabs == 0 and r.tab_buttons.is_empty(), "no Home / Glass / More tab buttons")
	m.show_step(1)
	await process_frame
	check(r.cur_tab == "glass" and (r.tab_boxes["glass"] as Control).is_visible_in_tree() and not (r.tab_boxes["home"] as Control).visible, "step 2 (Glass) shows the glass tools")
	m.show_step(0)
	await process_frame
	check(r.cur_tab == "home" and (r.item_buttons["line"] as Control).is_visible_in_tree(), "step 1 (Design) shows the drawing tools")
	check(Ribbon.set_for_step(3) == "glass" and Ribbon.set_for_step(2) == "home", "Layout shows glass tools, Pattern drawing tools")
	var more := r.item_buttons.get("more") as Button
	check(more != null and more.is_visible_in_tree(), "... overflow button in the ribbon")
	var om := r.open_overflow()
	await process_frame
	check(om.visible and om.item_count == 7, "overflow lists the 7 former More tools (%d)" % om.item_count)
	om.hide()
	r.run_overflow("text")
	check(m.status.text.begins_with("Coming later"), "placeholder shows status")

	# Hotkey badges: a tiny letter in the top-left corner of each button with a hotkey.
	r.reset_layout()
	await process_frame
	for pair in [["select", "V"], ["line", "L"], ["arc", "A"], ["circle", "C"], ["box", "B"], ["spline", "S"], ["trim", "T"], ["mirror", "M"], ["fillet", "F"], ["grid", "F7"], ["fill", "F6"]]:
		var bb := r.item_buttons[pair[0]] as Button
		var lb := bb.find_child("Hotkey", false, false) as Label
		var ok: bool = lb != null and lb.visible and lb.text == pair[1] and r.hotkey_of(pair[0]) == pair[1]
		if ok:
			var lr := Rect2(lb.position, lb.get_combined_minimum_size())
			ok = lr.position.x <= 4 and lr.position.y <= 2 and lr.size.y <= 14 and lr.size.x <= 16
			ok = ok and lb.get_theme_color("font_color") == Color.WHITE and lb.get_theme_constant("outline_size") > 0
		check(ok, "%s shows hotkey badge %s" % [pair[0], pair[1]])
	check(r.hotkey_of("photo_insert") == "" and r.item_buttons["photo_insert"].find_child("Hotkey", false, false) == null, "no badge without a hotkey")
	r.choose_variant("arc", "arc_sce")
	check(r.hotkey_of("arc") == "A", "a variant without its own key keeps the group letter (A)")
	r.choose_variant("arc", "arc")
	check(r.hotkey_of("arc") == "A", "badge follows the variant")

	# Renames: Pointer and Rectangle.
	check((r.item_buttons["select"] as Button).tooltip_text.begins_with("Pointer"), "select tool is called Pointer")
	check((r.item_buttons["box"] as Button).tooltip_text.begins_with("Rectangle"), "box tool is called Rectangle")
	var stale := 0
	for k in r.items:
		var nm: String = r.items[k]["name"]
		if nm.contains("Cutter") or nm.begins_with("Box"):
			stale += 1
	for gid in r.variant_defs:
		if String(r.variant_defs[gid]["name"]).begins_with("Box"):
			stale += 1
	check(stale == 0, "no Cutter / Box names left in the ribbon")
	c.set_tool("box")
	check(m.status.text.begins_with("Rectangle"), "command prompt says Rectangle: %s" % m.status.text)
	for w in ["BOX", "REC", "RECTANGLE", "RECTANG"]:
		c.set_tool("select")
		m.run_command(w)
		check(c.tool == "box", "%s command still draws a rectangle" % w)
	c.set_tool("select")
	check(not KeyboardOverlay.BINDINGS.any(func(k: Dictionary) -> bool: return String(k["label"]) in ["Box", "Cutter"]), "F1 overlay labels renamed")

	# Line and spline variants in their flyouts.
	var lm := r.open_variants("line")
	await process_frame
	check(lm.item_count == 3 and lm.get_item_text(0).contains("two-point") and lm.get_item_text(1).contains("polyline") and lm.get_item_text(2).contains("angle"), "line flyout: two-point, polyline, angle and length")
	lm.hide()
	var smn := r.open_variants("spline")
	await process_frame
	check(smn.item_count == 2 and smn.get_item_text(0).contains("fit points") and smn.get_item_text(1).contains("control vertices"), "spline flyout: fit points, control vertices")
	smn.hide()
	r.choose_variant("line", "polyline")
	check(c.tool == "polyline" and r.face_of("line") == "polyline", "polyline variant picked")
	r.choose_variant("spline", "spline_cv")
	check(c.tool == "spline_cv" and r.face_of("spline") == "spline_cv", "spline CV variant picked")
	r.reset_layout()
	c.set_tool("select")

	r.toggle_minimized()
	await process_frame
	await process_frame
	check(r.minimized and r.is_collapsed(), "minimize collapses")
	check(not r.holder.visible and m.ribbon_restore.is_visible_in_tree(), "minimized ribbon hides its row; header shows a restore arrow")
	m.ribbon_restore.pressed.emit()
	check(not r.minimized and not r.is_collapsed(), "restore expands")

	# Header icon buttons
	for id in ["new_file", "open", "save", "save_as", "export"]:
		var b: Button = m.file_buttons.get(id)
		check(b != null and b.is_visible_in_tree() and b.tooltip_text != "" and b.size.x <= (72 if b.has_node("HotkeyCaption") else 34) and b.size.y <= 34, "header icon %s" % id)
	check((m.file_buttons["save_as"] as Button).tooltip_text.contains("Ctrl+Shift+S"), "save as tooltip has hotkey")
	check((m.file_buttons["new_file"] as Button).tooltip_text.contains("Ctrl+N"), "new tooltip has hotkey")
	check(m.get("font_option") == null and not "FONTS" in m, "font dropdown gone")
	check(m.theme.default_font != null and m.theme.default_font.resource_path.ends_with("SpaceGrotesk.ttf"), "Space Grotesk is the UI font")
	check(m.step_buttons[0].get_parent().get_parent() == m.settings_button.get_parent(), "steps share the header row (with the settings gear)")

	check(m.clock_label != null and m.clock_label.text != "", "clock label exists")
	var re := RegEx.create_from_string("^\\d{1,2}:\\d{2} (AM|PM)$")
	check(re.search(m.clock_label.text) != null, "clock text is 12-hour: " + m.clock_label.text)
	check(m.clock_text({"hour": 0, "minute": 5}) == "12:05 AM" and m.clock_text({"hour": 14, "minute": 47}) == "2:47 PM", "clock formatting")
	m.set_clock_visible(false)
	check(not m.clock_label.visible, "clock can be hidden")

	# restore defaults
	r.reset_layout()
	if r.minimized:
		r.toggle_minimized()
	m.set_clock_visible(true)
	check(r.face_of("array") == "array" and r.pos == "top" and not r.minimized, "defaults restored")
