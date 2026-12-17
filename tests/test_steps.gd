extends SceneTree
## Designer / Artisan steps: Layout view, Cut queue, cut minigame launch. Run with:
##   godot --headless --path . --script res://tests/test_steps.gd

var failures := 0


func _init() -> void:
	root.size = Vector2i(1440, 900)
	var m: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(m)
	for i in 10:
		await process_frame
	root.size = Vector2i(1440, 900)  # the first frames reset it to the headless window size
	for i in 4:
		await process_frame
	await _run(m)
	# Restore settings defaults.
	if m.cut_game != null:
		m.cut_close()
	if m.edge_game != null:
		m.edge_close()
	m.set_mode("designer")
	m.apply_theme("workshop")
	m.ribbon.reset_layout()
	m.ribbon.set_position_mode("top")
	if m.ribbon.minimized:
		m.ribbon.toggle_minimized()
	print("FAILED: %d" % failures if failures else "All tests passed.")
	quit(1 if failures else 0)


func check(cond: bool, label: String) -> void:
	if cond:
		print("  ok  ", label)
	else:
		failures += 1
		printerr("  FAIL ", label)


func _key(code: Key) -> InputEventKey:
	var e := InputEventKey.new()
	e.keycode = code
	e.pressed = true
	return e


func _settings_cfg_mode() -> String:
	var cf := ConfigFile.new()
	cf.load("user://settings.cfg")
	return String(cf.get_value("ui", "mode", ""))


func _run(m: Node) -> void:
	var c: DesignCanvas = m.canvas
	m.set_mode("designer")
	m.show_step(0)
	check(m.STEPS.size() == 9 and m.step_buttons.size() == 9, "9 steps")
	check(m.step_buttons[3].text.ends_with("Layout") and not m.step_buttons[3].disabled, "step 4 is Layout, enabled")
	check(m.mode_pill.text == "Designer", "mode pill says Designer")
	# A 4-piece design: the 8x8 panel split by a cross.
	c.project.shapes.append({"type": "line", "a": Vector2(4, 0), "b": Vector2(4, 8), "layer": 0})
	c.project.shapes.append({"type": "line", "a": Vector2(0, 4), "b": Vector2(8, 4), "layer": 0})
	c.shapes_changed.emit()
	c.refresh_pieces()
	check(c.pieces.size() == 4, "cross gives 4 pieces (got %d)" % c.pieces.size())
	var lib: Array = m.library
	var pts := [Vector2(2, 2), Vector2(6, 2), Vector2(2, 6), Vector2(6, 6)]
	for i in 4:
		c.assign_glass(pts[i], lib[i % 2].id)
	check(c.project.glass_assignments.size() == 4, "4 pieces have glass")

	# Designer: Layout step auto-lays out; Cut and later are disabled.
	m.step_buttons[3].pressed.emit()
	await process_frame
	var lv: LayoutView = m.layout_view
	check(m.step == 3 and lv != null and lv.is_visible_in_tree(), "Layout step shows the LayoutView")
	var n_sheets := 0
	var n_pl := 0
	var lay: Dictionary = lv.layout()
	for g in lay:
		n_sheets += lay[g].size()
		for sh in lay[g]:
			n_pl += sh.placements.size()
	check(n_sheets >= 1 and n_pl == 4, "auto layout: %d sheet(s), %d placed" % [n_sheets, n_pl])
	check(m.layout_card.visible and m.layout_info.text.contains("buy"), "side card shows the buying summary")
	for i in range(4, 8):
		check(m.step_buttons[i].disabled and m.step_buttons[i].tooltip_text.contains("Artisan mode"), "step %d disabled in Designer" % (i + 1))
	check(not m.ribbon.item_buttons.has("cut") and not m.ribbon.item_buttons.has("layout") and not m.ribbon.item_buttons.has("glass_library"), "ribbon: no step shortcut buttons (the step tabs do that)")
	m.show_step(4)
	check(m.step == 3, "show_step(Cut) stays on Layout in Designer")
	m._unhandled_key_input(_key(KEY_L))
	check(c.tool == "select", "drawing hotkeys are off while the layout view is up")
	m.show_step(0)
	check(not lv.visible, "Design step hides the layout view")
	m.ribbon_action("layout")
	check(m.step == 3 and lv.visible, "ribbon Layout opens the Layout step")

	# Switch to Artisan through the settings panel.
	m.open_settings()
	await process_frame
	var sp = m.settings_panel
	check(sp != null and sp.mode_btns.is_empty(), "mode switch lives only on the top-left button")
	m.set_mode("artisan")
	check(m.mode == "artisan" and m.mode_pill.text == "Artisan", "settings switches to Artisan")
	check(_settings_cfg_mode() == "artisan", "mode persisted")
	sp.hide()
	check(not m.step_buttons[4].disabled, "Cut enabled in Artisan")
	check(lv.visible and not m.layout_card.visible, "Artisan: no separate layout card, the bench header has cost and waste")
	m.ribbon_action("cut")
	await process_frame
	check(m.step == 3 and m.cut_card.is_visible_in_tree(), "Cut opens the Layout & cut bench with the cut list")
	check(lv.visible and lv.bench_mode, "the layout board stays up: cutting happens on it")
	check(not m.step_buttons[4].visible and m.step_number(5) == 4, "no Cut tab; Grind is now step 4")
	var q: Array = m.cut_queue()
	check(q.size() == 4, "queue lists 4 pieces (got %d)" % q.size())
	check(m.cut_progress.text == "0 / 4 out", "progress 0 / 4 (%s)" % m.cut_progress.text)
	var nums := q.map(func(it): return it.number)
	check(nums == [1, 2, 3, 4], "numbered 1..4 (%s)" % [nums])
	var first: Dictionary = q[0]
	# The row asks for a rough cut first; its button switches the board to rough cut lines.
	var row: Control = m.cut_list.get_child(0)
	var btn: Button = row.get_child(1)
	check((row.get_child(2) as Label).text == "R" and btn.tooltip_text.begins_with("Rough cut first"), "row asks for a rough cut first (%s)" % btn.tooltip_text)
	btn.pressed.emit()
	await process_frame
	check(m.cut_game == null and lv.tool_mode == "break", "no minigame yet: the board is in rough cut mode")
	_rough_cut(lv, int(first.index))
	check(lv.blank_state(int(first.index)) == "ready", "rough cuts free a blank (%s)" % lv.blank_state(int(first.index)))
	m.cut_refresh()
	row = m.cut_list.get_child(0)
	btn = row.get_child(1)
	btn.pressed.emit()
	await create_timer(0.6).timeout  # the board zooms in on the piece first
	check(lv._board.focus_t > 0.9, "the board zoomed in on the piece")
	var g: CutMinigame = m.cut_game
	check(g != null and g.is_inside_tree() and m.overlay_active, "clicking a row opens the minigame")
	if g == null:
		return
	check(g.phase != CutMinigame.Phase.IDLE and g.piece.size() >= 3, "minigame started on the piece")
	check(String(g.glass["piece_label"]) == str(first.number), "piece label passed")
	check(g.glass["sheet_rect"] is Rect2, "sheet rect passed")
	check(int(m.cut_piece) == int(first.index), "cut_piece is the clicked one")
	# Main must not eat minigame keys.
	m._unhandled_key_input(_key(KEY_R))
	check(c.tool == "select", "R does not reach the canvas while the minigame is open")
	# Fake a finished cut.
	g.finished.emit({"grade": "A", "total": 91.0, "cracked": false})
	check(m.cut_results.get(first.index, {}).get("grade", "") == "A", "result stored per piece")
	check(lv.cut_state(int(first.index)) == "", "the piece comes out only once the minigame closes")
	check(g.glass.get("blank_rect") is Rect2, "the minigame cuts from the blank")
	# Esc closes and returns to the queue.
	root.push_input(_key(KEY_ESCAPE))
	await process_frame
	await process_frame
	check(m.cut_game == null and not m.overlay_active and m.step == 3, "Esc closes the minigame back to the bench")
	await create_timer(0.5).timeout
	check(lv._board.focus_t < 0.1, "and the board zooms back out")
	check(lv.cut_state(int(first.index)) == "free" and m.cut_progress.text == "1 / 4 out", "then the piece pops out (%s)" % m.cut_progress.text)
	# A cracked piece goes back to the tray and its row says so.
	var second: Dictionary = q[1]
	var g2: CutMinigame = m.cut_piece_start(int(second.index))
	check(g2 != null and m.cut_piece == int(second.index), "second piece opens")
	g2.blowout.emit({"grade": "C", "total": 20.0, "cracked": true})
	g2.dismissed.emit({})
	await process_frame
	check(m.cut_game == null, "Done closes the minigame")
	check(lv._placement(int(second.index)).is_empty() and lv.cut_state(int(second.index)) == "", "a cracked blank sends the piece back to the tray")
	check(m.cut_progress.text == "1 / 4 out", "cracked does not count")
	check(m.cut_list.get_node_or_null("Cracked%d" % int(second.index)) != null, "the list notes the cracked piece")
	# Placeholder steps.
	m.step_buttons[5].pressed.emit()
	check(m.step == 5 and m.edge_card.visible and not m.soon_card.visible, "Grind & foil shows the Edge Run queue")
	check(not m.step_buttons[6].visible and m.step_buttons[5].text.ends_with("Grind & foil"), "Foil has no tab of its own")
	check(m.edge_progress.text == "0 / 3 ground, 0 foiled" and m.edge_list.get_child_count() == 3, "grind queue lists the 3 placed pieces (%s)" % m.edge_progress.text)
	(m.edge_list.get_child(0) as Control).get_child(1).pressed.emit()
	await process_frame
	var eg: EdgeRun = m.edge_game
	check(eg != null and eg.is_inside_tree() and m.overlay_active and eg.mode == "grind", "clicking a row opens Edge Run in the grind skin")
	if eg != null:
		check(eg.piece.size() >= 3 and String(eg.glass["piece_label"]) == str(first.number), "Edge Run got the piece")
		m._unhandled_key_input(_key(KEY_R))
		check(c.tool == "select", "keys do not reach the canvas during Edge Run")
		eg.finished.emit({"mode": "grind", "grade": "A", "score": 88.0, "slips": 1, "notches": 0})
		check(m.edge_progress.text == "1 / 3 ground, 0 foiled", "edge result stored (%s)" % m.edge_progress.text)
		check(((m.edge_list.get_child(0) as Control).get_child(2) as Button).text == "G A", "edge queue shows the grind grade")
		root.push_input(_key(KEY_ESCAPE))
		await process_frame
		await process_frame
		check(m.edge_game == null and not m.overlay_active and m.step == 5, "Esc closes Edge Run back to the queue")
	m.show_step(6)
	check(m.step == 5 and m.edge_card.visible and m.edge_progress.text == "1 / 3 ground, 0 foiled", "the old Foil step opens Grind & foil")
	var pi: PieceInstance = m.piece_instances.get(int(first.index), null)
	check(pi != null and pi.status == "cut", "the cut left a piece record")
	if pi != null:
		pi.current_poly = PackedVector2Array([Vector2(0, 0), Vector2(3, 0), Vector2(1, 2.5)])  # a shape no design piece has
	var fg: EdgeRun = m.edge_piece_start(int(first.index))
	check(fg != null and fg.mode == "foil", "Foil opens the foil skin")
	check(fg != null and fg.piece.size() == 3, "Edge Run works the piece as it was cut, not the design outline")
	fg.dismissed.emit({})
	await process_frame
	check(m.edge_game == null and not m.overlay_active, "Done closes Edge Run")
	# a fresh grind goes straight on to foil
	var second_i := int((m.edge_list.get_child(1) as Control).get_meta("piece"))
	var g2e: EdgeRun = m.edge_piece_start(second_i)
	check(g2e != null and g2e.mode == "grind", "an unground piece grinds first")
	g2e.finished.emit({"mode": "grind", "grade": "B", "score": 70.0, "slips": 0, "notches": 0})
	g2e.dismissed.emit({})
	await process_frame
	await process_frame
	check(m.edge_game != null and m.edge_game.mode == "foil" and m.edge_piece == second_i, "after grinding, foil opens on the same piece")
	m.edge_close()
	(((m.edge_list.get_child(1) as Control).find_child("Tag_grind", true, false)) as Button).pressed.emit()
	check(m.edge_game != null and m.edge_game.mode == "grind", "the G button redoes the grind")
	m.edge_close()
	m.step_buttons[7].pressed.emit()
	var sg: EdgeRun = m.edge_piece_start(int(first.index))
	check(sg != null and sg.mode == "solder", "Solder opens the solder skin")
	m.edge_close()
	(m.edge_card.find_child("SkipStep", true, false) as Button).pressed.emit()
	check(m.step == 8, "Skip moves on to the next step")
	m.show_step(5)
	(m.edge_card.find_child("SkipStep", true, false) as Button).pressed.emit()
	check(m.step == 7, "Skip from Grind & foil goes to Solder")
	var sm := EdgeRun.summary(m.edge_results)
	check(sm.edge_runs == 2, "edge results feed the accolade summary (%d)" % sm.edge_runs)
	m.step_buttons[5].pressed.emit()
	m.step_buttons[8].pressed.emit()
	check(m.finish_card.visible and m.finish_view != null and m.finish_view.visible, "Finish opens the hardware designer")
	m.set_mode("designer", false)
	check(m.step == 8 and m.finish_view.visible and not m.step_buttons[8].disabled, "Designer keeps the Finish hardware designer open")
	m.set_mode("artisan", false)
	m.step_buttons[5].pressed.emit()
	# Back to Designer from an Artisan step.
	m.set_mode("designer")
	check(m.step == 3 and m.step_buttons[4].disabled and m.mode_pill.text == "Designer", "Designer from Cut lands on Layout")
	check(_settings_cfg_mode() == "designer", "designer persisted")
	m.mode_pill.pressed.emit()
	check(m.mode == "artisan", "mode pill toggles")
	# Persisted mode loads in a fresh main.
	var m2: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(m2)
	for i in 3:
		await process_frame
	check(m2.mode == "artisan" and not m2.step_buttons[4].disabled, "a new window starts in the saved mode")
	m2.queue_free()
	m.set_mode("designer")
	m.show_step(0)


## Straight rough cuts round piece `idx` (tests/helpers/rough_helper.gd).
func _rough_cut(lv: LayoutView, idx: int) -> void:
	preload("res://tests/helpers/rough_helper.gd").rough_cut(lv, idx)
