extends SceneTree
## Tutorial (coach marks), glossary and Cut-step start prompt. Run with:
##   godot --headless --path . --script res://tests/test_tutorial.gd

var failures := 0
const TERMS := ["Copper foil", "Came", "Solder", "Flux", "Patina", "Cathedral glass", "Opalescent glass",
	"Score", "Run and break", "Grozing pliers", "Running pliers", "Grinder", "Relief cuts", "Tinning", "Bead"]


func _init() -> void:
	root.size = Vector2i(1440, 900)
	var had_done := Tutorial.is_done()
	var had_rm := Juice.reduce_motion
	_test_data()
	var m: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(m)
	for i in 10:
		await process_frame
	root.size = Vector2i(1440, 900)
	for i in 4:
		await process_frame
	await _run(m)
	m.cut_close()
	m.set_mode("designer")
	Juice.set_reduce_motion(had_rm)
	Tutorial.set_done(had_done)
	print("FAILED: %d" % failures if failures else "All tests passed.")
	quit(1 if failures else 0)


func check(cond: bool, label: String) -> void:
	if cond:
		print("  ok  ", label)
	else:
		failures += 1
		printerr("  FAIL ", label)


func _frames(n := 2) -> void:
	for i in n:
		await process_frame


func _test_data() -> void:
	var steps := Tutorial.step_list()
	check(steps.size() >= 12 and steps.size() <= 16, "12-16 tutorial steps (%d)" % steps.size())
	var ok := true
	var ids := {}
	for s in steps:
		if String(s.get("title", "")) == "" or String(s.get("body", "")) == "":
			ok = false
		ids[String(s.get("id", ""))] = true
	check(ok, "every step has a title and body")
	for id in ["welcome", "modes", "guide", "line_tool", "draw", "pick_glass", "pattern", "layout", "cut", "edges", "finish", "done"]:
		check(ids.has(id), "step %s present" % id)
	var welcome: Dictionary = steps[0]
	check(String(welcome.body).contains("Stained glass"), "welcome explains stained glass")
	var modes: Dictionary = steps[1]
	check(String(modes.body).contains("Designer") and String(modes.body).contains("Artisan"), "modes card describes both modes")
	var terms := {}
	for e in Tutorial.glossary():
		check(String(e.get("text", "")).length() > 20, "glossary %s has a definition" % e.get("term", "?"))
		terms[String(e.get("term", ""))] = String(e.get("text", ""))
	for t in TERMS:
		check(terms.has(t), "glossary has %s" % t)
	check(String(terms.get("Came", "")).contains("H came") and String(terms.get("Came", "")).contains("U came") and String(terms.get("Came", "")).contains("zinc"), "came: H / U, lead / zinc / brass")
	check(String(terms.get("Solder", "")).contains("60/40") and String(terms.get("Solder", "")).contains("50/50"), "solder: 60/40 and 50/50")
	check(String(terms.get("Patina", "")).contains("cold blue"), "patina mentions cold blue")
	check(GlassGlossary.bbcode() == Brands.display(GlassGlossary.bbcode()), "glossary text passes the B rule unchanged")


## Three Peaks: a triangle split into three from its centre, on an 8x8 panel.
func _three_peaks(m: Node) -> void:
	var c: DesignCanvas = m.canvas
	var a := Vector2(0.5, 0.5)
	var b := Vector2(7.5, 0.5)
	var t := Vector2(4, 7.5)
	var o := Vector2(4, 2.8)
	for seg in [[a, b], [b, t], [t, a], [a, o], [b, o], [t, o]]:
		c.project.shapes.append({"type": "line", "a": seg[0], "b": seg[1], "layer": 0})
	c.shapes_changed.emit()
	c.refresh_pieces()
	var lib: Array = m.library
	for i in c.pieces.size():
		c.assign_glass(GlassAssign.interior_point(c.pieces[i].poly), lib[i % 3].id)


func _run(m: Node) -> void:
	var tut: Tutorial = m.tutorial
	check(tut != null and tut.get_parent() == m, "main mounts the tutorial")
	check(not tut.active and not tut.card.visible, "tutorial idle at start (no offer in test runs)")
	check(not m.wants_tutorial_offer(), "no first-run offer in headless / script runs")
	check(m.tour_button != null and m.tour_button.is_visible_in_tree(), "header ? button")

	# First-run flag and the offer card.
	Tutorial.set_done(false)
	check(not Tutorial.is_done(), "tutorial_done cleared")
	tut.offer()
	check(tut.active and tut.offering and tut.card.visible, "offer card shows")
	check(tut._next.text == "Start tour" and tut._skip.text == "Skip", "offer: Start tour / Skip")
	tut.skip()
	check(not tut.active and Tutorial.is_done(), "skipping the offer sets tutorial_done")
	var cf := ConfigFile.new()
	cf.load("user://settings.cfg")
	check(str(cf.get_value("ui", "tutorial_done", "")) == "true", "tutorial_done persisted to settings.cfg")
	check(tut.toast.visible and tut.toast.text.contains("? menu") and tut.toast.text.contains("Settings"), "skip toast says how to restart")
	Tutorial.set_done(false)
	tut.offer()
	tut.next()
	check(tut.active and not tut.offering and tut.index == 0, "Start tour begins at step 1")
	await _frames()

	# Next / Back.
	tut.next()
	check(tut.index == 1, "Next advances")
	tut.back()
	check(tut.index == 0, "Back goes back")
	tut.back()
	check(tut.index == 0 and tut._back.disabled, "Back stops at the first step")
	check(tut._title.text == "Welcome to Glass Bench" and tut._count.text.begins_with("Step 1 of"), "welcome card text")
	check(tut.target.size == Vector2.ZERO, "welcome has no spotlight")

	# Every target resolves to a visible control at 1440x900, in Artisan with a laid-out design.
	m.set_mode("designer")
	_three_peaks(m)
	m.show_step(3)
	await _frames()
	m.set_mode("artisan")
	m.show_step(0)
	await _frames()
	var vp := Rect2(Vector2.ZERO, Vector2(1440, 900))
	check(tut.get_viewport_rect().size == vp.size, "viewport is 1440x900")
	for i in tut.steps.size():
		var s: Dictionary = tut.steps[i]
		tut.go_to(i)
		await _frames(3)
		if tut.index != i:
			tut.go_to(i)  # an auto step may have advanced
			await _frames()
		var cr := tut.card.get_global_rect()
		check(vp.encloses(cr), "card inside the window on %s" % s.id)
		if s.get("target", []).is_empty():
			continue
		var r := tut._resolve_rect(s.target)
		var first := String(s.target[0]).split("+")[0]
		check(r.size.x > 0 and vp.encloses(r), "target of %s resolves (%s)" % [s.id, r])
		check(tut.resolve(first) != null, "first-choice target %s visible on %s" % [first, s.id])
		var big := r.size.x > 600 and r.size.y > 400
		check(big or not cr.intersects(r), "card does not cover the target on %s" % s.id)
		if not big:
			check(tut.leader.size() == 2, "leader line drawn on %s" % s.id)
		await create_timer(Tutorial.T_MORPH + 0.12).timeout
		check(tut.hole.encloses(r) and tut.hole.grow(-Tutorial.PAD - 1).size.x < r.size.x + 1, "spotlight hugs the target on %s" % s.id)
		# Clicks inside the hole reach the app, outside are held.
		check(not tut.blocker._has_point(r.get_center()) and tut.blocker._has_point(Vector2(2, 898) if r.get_center().y < 450 else Vector2(2, 2)), "blocker lets the hole through on %s" % s.id)

	# Steps that need Artisan explain themselves in Designer.
	m.set_mode("designer")
	var cut_i := _index_of(tut, "cut")
	tut.go_to(cut_i)
	check(tut._body.text.contains("Artisan"), "cut card in Designer explains Artisan")
	var art_i := _index_of(tut, "artisan")
	tut.go_to(art_i)
	check(tut._action.visible and tut._action.text == "Switch to Artisan", "artisan card offers the switch")
	tut._action.pressed.emit()
	check(m.mode == "artisan" and not tut._action.visible, "switch button turns Artisan on")

	# Waits: picking the Line tool auto-advances.
	tut.go_to(_index_of(tut, "line_tool"))
	m.canvas.set_tool("line")
	await create_timer(0.8).timeout
	check(tut.index == _index_of(tut, "line_tool") + 1, "Line tool pick advances the tour")
	m.canvas.set_tool("select")

	# Reduce motion: everything lands at once.
	Juice.set_reduce_motion(true, false)
	tut.go_to(_index_of(tut, "modes"))
	check(tut.hole == tut.target and tut.card.modulate.a == 1.0 and tut._slide == Vector2.ZERO, "reduce motion: no slide, no morph")
	Juice.set_reduce_motion(false, false)
	tut.go_to(_index_of(tut, "finish"))
	check(tut.card.modulate.a < 1.0 and tut._morph < 1.0, "with motion: card fades and spotlight morphs")
	await create_timer(0.4).timeout
	check(is_equal_approx(tut.card.modulate.a, 1.0) and tut._morph >= 1.0, "animation settles")

	# Cut prompt on the first unstarted row, and the tour steps aside for the minigame.
	tut.go_to(cut_i)
	await _frames()
	check(m.step == 3 and m.cut_card.is_visible_in_tree(), "cut step opens the Layout & cut bench")
	var row0: Control = m.cut_list.get_child(0)
	var sp: Button = row0.get_node_or_null("StartPrompt")
	check(row0.has_meta("start_prompt") and sp != null and sp.is_visible_in_tree() and sp.text == "Start rough cut", "first row prompts Start rough cut (%s)" % (sp.text if sp else "none"))
	check(not (m.cut_list.get_child(1) as Control).has_meta("start_prompt"), "only the first row prompts")
	var first_num := int(m.cut_queue()[0].number)
	check(m.cut_hint.text.contains("piece #%d" % first_num), "cut hint names the first piece (%s)" % m.cut_hint.text)
	check(tut.resolve("cut_start") == row0, "tour points at the prompted row")
	sp.pressed.emit()
	await _frames()
	check(m.cut_game == null and m.layout_view.tool_mode == "break", "the prompt starts the rough cut")
	_rough_cut(m.layout_view, int(m.cut_queue()[0].index))
	m.cut_refresh()
	await _frames()
	row0 = m.cut_list.get_child(0)
	sp = row0.get_node_or_null("StartPrompt")
	check(sp != null and sp.text == "Click to start", "a free blank: Click to start")
	sp.pressed.emit()
	await create_timer(0.6).timeout  # the bench zooms in first
	check(m.cut_game != null and tut.paused and not tut.card.visible, "tour steps aside for the minigame")
	m.cut_game.finished.emit({"grade": "B", "total": 80.0, "cracked": false})
	m.cut_close()
	await _frames(3)
	check(not tut.paused and tut.card.visible, "tour returns after the minigame")
	await create_timer(0.5).timeout  # the piece pops out once the bench has zoomed back out
	var row0b: Control = m.cut_list.get_child(0)
	check(row0b.has_meta("start_prompt") and int(row0b.get_meta("piece")) != int(m.cut_queue()[0].index) and m.cut_list.get_node_or_null("FinishedHead") != null, "the cut piece moved to Finished and the prompt moved to the next piece")

	# Esc never ends the tour; Skip tutorial asks first, then skips.
	var esc := _key(KEY_ESCAPE)
	tut._unhandled_key_input(esc)
	check(tut.active, "Esc does not end the tutorial")
	tut._on_skip_pressed()
	check(tut.active and tut.confirming and tut._confirm_row.visible and not tut._row.visible, "Skip tutorial asks to confirm")
	tut._unhandled_key_input(_key(KEY_ESCAPE))
	check(tut.active and not tut.confirming and tut._row.visible, "Esc backs out of the confirm")
	tut._skip.pressed.emit()
	tut._confirm_no.pressed.emit()
	check(tut.active and not tut.confirming, "Keep going keeps the tour")
	tut._skip.pressed.emit()
	tut._confirm_yes.pressed.emit()
	check(not tut.active and Tutorial.is_done(), "confirmed Skip ends the tutorial")
	await create_timer(0.4).timeout
	check(not tut.card.visible and tut.amount < 0.01, "close animation hides the overlay")

	await _test_keys_and_holes(m, tut)

	# Done on the last card finishes.
	m.start_tutorial(tut.steps.size() - 1)
	check(tut._next.text == "Done", "last card says Done")
	tut.next()
	check(not tut.active, "Done ends the tour")

	# Glossary from the tour and from Settings > Help.
	var g: PopupPanel = m.open_glossary()
	await _frames()
	check(g != null and g.visible and (g as GlassGlossary).text.text.contains("Grozing"), "glossary popup opens")
	g.hide()
	m.open_settings()
	await _frames()
	var help_tour: Button = m.settings_panel.find_child("HelpTour", true, false)
	var help_terms: Button = m.settings_panel.find_child("HelpTerms", true, false)
	check(help_tour != null and help_terms != null, "Settings has a Help card")
	if help_tour:
		help_tour.pressed.emit()
		check(tut.active and tut.index == 0, "Settings > Help restarts the tour")
	tut.finish()
	m.tour_menu.id_pressed.emit(1)
	await _frames()
	check(g.visible, "? menu opens Glass terms")
	g.hide()
	m.tour_menu.id_pressed.emit(0)
	check(tut.active, "? menu starts the tour")
	tut.finish()


func _key(code: int) -> InputEventKey:
	var k := InputEventKey.new()
	k.keycode = code
	k.pressed = true
	return k


func _test_keys_and_holes(m: Node, tut: Tutorial) -> void:
	m.set_mode("designer")
	m.show_step(0)
	m.canvas.set_tool("select")
	m.start_tutorial(_index_of(tut, "welcome"))
	await _frames()
	# Step 2: the header's step-tab underline (Juice, z 5) used to draw sharp over the blur.
	var pill: Node = m.find_child("StepPill", true, false)
	check(tut.z_index > (pill.z_index if pill is CanvasItem else 0) and tut.z_index >= Tutorial.Z, "tutorial draws above the step tab underline")
	check(tut._next.icon != null and tut._next.tooltip_text.contains("Enter"), "Next shows the Enter arrow")

	# Enter and Space press Next.
	tut._unhandled_key_input(_key(KEY_ENTER))
	check(tut.index == 1, "Enter advances")
	tut._unhandled_key_input(_key(KEY_SPACE))
	check(tut.index == 2, "Space advances")
	tut._unhandled_key_input(_key(KEY_KP_ENTER))
	check(tut.index == 3, "keypad Enter advances")
	# Not while the command line holds typed text.
	var had_cmd: bool = m.cmdline_on
	m.cmdline_on = true
	m.cmd_buf = "li"
	check(not tut.advance_key_ok(_key(KEY_ENTER)), "Enter is the command line's while it has text")
	m.cmd_buf = ""
	m.cmdline_on = had_cmd
	# Not while a text field has focus.
	var le := LineEdit.new()
	m.add_child(le)
	le.grab_focus()
	check(not tut.advance_key_ok(_key(KEY_ENTER)) and not tut.advance_key_ok(_key(KEY_SPACE)), "Enter / Space stay with a focused text field")
	le.queue_free()
	await _frames()

	# Line tool step: the canvas stays clear next to the spotlit button.
	var lt := _index_of(tut, "line_tool")
	tut.go_to(lt)
	await create_timer(Tutorial.T_MORPH + 0.1).timeout
	var cv: Rect2 = m.canvas_frame.get_global_rect()
	check(_clear(tut, cv.get_center()), "canvas stays clear on the Line tool step")

	# Drawing step with the Line tool in hand: the tool's button stays clear, Space is the canvas's.
	var dr := _index_of(tut, "draw")
	tut.go_to(dr)
	m.canvas.set_tool("line")
	await _frames(3)
	var lb: Control = m.tool_buttons["line"]
	check(_clear(tut, lb.get_global_rect().get_center()), "active Line tool button is not blurred while drawing")
	check(Tutorial.tool_matches("polyline", "line") and Tutorial.tool_matches("line_al", "line") and not Tutorial.tool_matches("arc", "line"), "Line tool variants count for the Line step")
	check(not tut.advance_key_ok(_key(KEY_SPACE)), "Space does not advance while drawing")
	tut._unhandled_key_input(_key(KEY_SPACE))
	check(tut.index == dr, "Space left to the drawing tool")
	tut._unhandled_key_input(_key(KEY_ESCAPE))
	check(tut.active and tut.index == dr, "Esc while drawing keeps the tour")
	m.canvas.set_tool("select")
	await _frames()

	# Glass pick step: picker spotlit, canvas visible and clickable, card off the paper's centre.
	_three_peaks(m)
	var pg := _index_of(tut, "pick_glass")
	tut.go_to(pg)
	await create_timer(Tutorial.T_MORPH + 0.15).timeout
	await _frames(3)
	cv = m.canvas_frame.get_global_rect()
	check(m.step == 1 and _clear(tut, cv.get_center()), "canvas visible during the glass step")
	check(_clear(tut, m.picker.get_global_rect().get_center()), "picker spotlit during the glass step")
	check(not tut.card.get_global_rect().has_point(cv.get_center()), "card keeps off the canvas centre on the glass step")
	tut.finish()
	m.show_step(0)
	await _frames()


## A point is clear when the blocker lets clicks through and it sits in the spotlight or a cut-out.
func _clear(tut: Tutorial, p: Vector2) -> bool:
	var inside := tut.hole.has_point(p)
	for e in tut.extras:
		inside = inside or e.has_point(p)
	return inside and not tut.blocker._has_point(p)


func _index_of(tut: Tutorial, id: String) -> int:
	for i in tut.steps.size():
		if String(tut.steps[i].id) == id:
			return i
	return -1


## Straight rough cuts hugging piece `idx`'s box, tight where a neighbour sits close.
func _rough_cut(lv: LayoutView, idx: int) -> void:
	lv.gid = lv._glass_of[idx]
	var b := SheetLayout.bounds_of(lv._placement(idx).poly_world)
	var c0 := b.get_center()
	var sz: Vector2 = lv._sheet_of(idx).size
	for sd in [1.0, -1.0]:
		for off in [0.3, 0.1, 0.02, 0.0]:
			var x: float = (b.end.x if sd > 0 else b.position.x) + off * sd
			if x > 0.1 and x < sz.x - 0.1 and lv.apply_break(Vector2(x, c0.y), Vector2(x, c0.y + 1)) == "ok":
				break
		for off in [0.3, 0.1, 0.02, 0.0]:
			var y: float = (b.end.y if sd > 0 else b.position.y) + off * sd
			if y > 0.1 and y < sz.y - 0.1 and lv.apply_break(Vector2(c0.x, y), Vector2(c0.x + 1, y)) == "ok":
				break
