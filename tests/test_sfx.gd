extends SceneTree
## Game-feel layer: synthesized cues, button / popup / minigame hooks, settings, reduce motion.
##   godot --headless --path . --script res://tests/test_sfx.gd

var failures := 0


func check(cond: bool, label: String) -> void:
	if cond:
		print("  ok  ", label)
	else:
		failures += 1
		printerr("  FAIL ", label)


func _pcm(w: AudioStreamWAV) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	for i in range(0, w.data.size() - 1, 2):
		out.append(w.data.decode_s16(i) / 32000.0)
	return out


## Strongest frequency (Hz) between 60 and 4000 by a coarse DFT scan.
func _dominant_hz(s: PackedFloat32Array) -> float:
	var best := 0.0
	var best_e := -1.0
	var f := 60.0
	while f <= 4000.0:
		var e := _band_energy(s, f, f)
		if e > best_e:
			best_e = e
			best = f
		f += 10.0 if f < 600.0 else 50.0
	return best


func _band_energy(s: PackedFloat32Array, f0: float, f1: float) -> float:
	var tot := 0.0
	var f := f0
	while f <= f1:
		var re := 0.0
		var im := 0.0
		for i in s.size():
			var a := TAU * f * i / Sfx.RATE
			re += s[i] * cos(a)
			im += s[i] * sin(a)
		tot += re * re + im * im
		f += 25.0
	return tot


## Layout rect (position + size): what containers assign. Control.get_rect() folds in scale.
func _lr(c: Control) -> Rect2:
	return Rect2(c.position, c.size)


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _init() -> void:
	var cf := ConfigFile.new()
	cf.load("user://settings.cfg")
	for k in ["sfx_volume", "sfx_ui", "sfx_hover", "reduce_motion"]:
		if cf.has_section_key("ui", k):
			cf.erase_section_key("ui", k)
	cf.save("user://settings.cfg")

	# --- every cue synthesizes to a real, non-silent stream ---
	var all_ok := true
	for c in Sfx.CUES:
		var w := Sfx.stream(c)
		var loud := 0
		if w != null:
			for i in range(0, w.data.size() - 1, 2):
				loud = maxi(loud, absi(w.data.decode_s16(i)))
		if w == null or w.data.size() < 200 or loud < 500:
			all_ok = false
			printerr("    cue %s empty or silent" % c)
	check(all_ok, "all %d cues generated, non-empty and audible" % Sfx.CUES.size())
	check(Sfx.stream("grind").loop_mode == AudioStreamWAV.LOOP_FORWARD and Sfx.stream("click").loop_mode == AudioStreamWAV.LOOP_DISABLED, "loop cues loop, UI cues do not")
	check(Sfx.stream("click").get_length() < 0.1 and Sfx.stream("hover").get_length() < 0.06, "UI blips are short")
	# --- click: low, dull, hollow thump ---
	var clk := _pcm(Sfx.stream("click"))
	var f_click := _dominant_hz(clk)
	check(f_click >= 110.0 and f_click <= 230.0, "click body sits low (%.0f Hz, 120-220 target)" % f_click)
	check(_band_energy(clk, 1500.0, 5000.0) < _band_energy(clk, 100.0, 300.0) * 0.05, "click is low-passed: little energy above 1.5 kHz")
	var pk := 0
	var pk_v := 0.0
	for i in clk.size():
		if absf(clk[i]) > pk_v:
			pk_v = absf(clk[i])
			pk = i
	check(pk > int(0.002 * Sfx.RATE), "click has a soft attack (peak at %.1f ms)" % (pk * 1000.0 / Sfx.RATE))
	var tail := 0.0
	for i in range(int(0.05 * Sfx.RATE), clk.size()):
		tail = maxf(tail, absf(clk[i]))
	check(tail < pk_v * 0.15, "click decays quickly")
	check(float(Sfx.JITTER["click"]) <= 0.02, "click pitch barely varies")
	for t in ["toggle_on", "toggle_off"]:
		var f := _dominant_hz(_pcm(Sfx.stream(t)))
		check(f >= 100.0 and f <= 260.0, "%s matches the thump (%.0f Hz)" % [t, f])

	root.size = Vector2i(1440, 900)
	var m: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(m)
	await _frames(10)
	check(is_instance_valid(Sfx.instance) and Sfx.instance.is_inside_tree(), "Sfx node installed under root")
	check(is_instance_valid(Juice.instance) and Juice.instance.is_inside_tree(), "Juice node installed under root")
	check(Sfx.volume == 0.8 and Sfx.ui_on and not Sfx.hover_on and not Juice.reduce_motion, "defaults: 80% volume, UI on, hover off, motion on")

	# --- a button press plays a click; toggles play toggle_on / toggle_off ---
	var b := Button.new()
	b.text = "Test"
	var box := HBoxContainer.new()
	var b2 := Button.new()
	b2.text = "Neighbour"
	box.add_child(b)
	box.add_child(b2)
	box.position = Vector2(400, 400)
	m.add_child(box)
	await _frames(3)
	var n0 := int(Sfx.counts.get("click", 0))
	b.button_down.emit()
	check(int(Sfx.counts.get("click", 0)) == n0 + 1 and Sfx.last_cue == "click", "button press plays a click")
	# a real mouse click through the viewport
	var center := b.get_global_rect().get_center()
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.position = center
	ev.global_position = center
	ev.pressed = true
	root.push_input(ev)
	var up := ev.duplicate()
	up.pressed = false
	root.push_input(up)
	await _frames(2)
	check(int(Sfx.counts.get("click", 0)) == n0 + 2, "a real mouse click on a button plays a click")
	var t := Button.new()
	t.toggle_mode = true
	m.add_child(t)
	await process_frame
	t.button_down.emit()
	check(Sfx.last_cue == "toggle_on", "toggle off->on plays toggle_on")
	t.button_pressed = true
	t.button_down.emit()
	check(Sfx.last_cue == "toggle_off", "toggle on->off plays toggle_off")
	var quiet := Button.new()
	quiet.set_meta("sfx_off", true)
	m.add_child(quiet)
	await process_frame
	var tot := Sfx.counts.duplicate()
	quiet.button_down.emit()
	check(Sfx.counts == tot, "sfx_off meta silences a button")
	b.mouse_entered.emit()
	check(Sfx.counts == tot, "hover sounds are off by default")
	Sfx.set_hover_sounds(true, false)
	b.mouse_entered.emit()
	check(int(Sfx.counts.get("hover", 0)) == int(tot.get("hover", 0)) + 1, "hover sound plays when enabled")
	Sfx.set_hover_sounds(false, false)
	Sfx.set_ui_sounds(false, false)
	var c1 := int(Sfx.counts.get("click", 0))
	b.button_down.emit()
	check(int(Sfx.counts.get("click", 0)) == c1, "UI sounds off: no click")
	check(Sfx.play("tink"), "UI sounds off still lets glass cues play")
	Sfx.set_ui_sounds(true, false)

	# --- step change: no swish (dropped after playtest), sliding pill, tabs click like buttons ---
	var before := Sfx.counts.duplicate()
	m.show_step(1)
	await _frames(3)
	check(Sfx.counts == before, "changing step plays no sound of its own (tab swish dropped)")
	check(not Sfx.CUES.has("step_change") and not Sfx.UI_CUES.has("step_change"), "step_change cue removed")
	var pill: Control = Juice.instance.pill
	check(pill != null and pill.visible and pill.top_level, "step pill exists, top-level (outside container layout)")
	await _frames(20)
	var br: Rect2 = m.step_buttons[1].get_global_rect()
	check(pill != null and absf(pill.get_global_rect().get_center().x - br.get_center().x) < 2.0, "pill slid under the new step tab")
	check(String(m.step_buttons[0].get_meta("sfx_cue", "")) == "", "step tabs use the normal click")
	m.show_step(0)
	await _frames(20)

	# --- popups make open / close sounds ---
	var pp := PopupPanel.new()
	var lab := Label.new()
	lab.text = "pop"
	pp.add_child(lab)
	m.add_child(pp)
	await process_frame
	var op := int(Sfx.counts.get("open_popup", 0))
	pp.popup(Rect2i(100, 100, 120, 60))
	await _frames(3)
	check(int(Sfx.counts.get("open_popup", 0)) == op + 1, "popup open plays open_popup")
	await _frames(20)
	check(lab.scale.is_equal_approx(Vector2.ONE) and is_equal_approx(lab.modulate.a, 1.0), "popup content pops back to rest")
	var cp := int(Sfx.counts.get("close_popup", 0))
	pp.hide()
	await process_frame
	check(int(Sfx.counts.get("close_popup", 0)) == cp + 1, "popup close plays close_popup")

	# --- hover / press motion leaves layout rects unchanged ---
	b.mouse_exited.emit()
	await create_timer(0.3).timeout
	var r_b := _lr(b)
	var r_b2 := _lr(b2)
	var r_box := _lr(box)
	var tw0 := Juice.tweens_started
	b.mouse_entered.emit()
	await _frames(2)
	check(Juice.tweens_started > tw0, "hover starts a tween")
	check(_lr(b) == r_b and _lr(b2) == r_b2 and _lr(box) == r_box, "layout rects unchanged mid-hover")
	b.button_down.emit()
	await _frames(2)
	check(b.scale.x < 1.04 and _lr(b) == r_b and _lr(b2) == r_b2, "press squashes without moving layout")
	b.button_up.emit()
	b.mouse_exited.emit()
	await create_timer(0.3).timeout
	check(b.scale.is_equal_approx(Vector2.ONE) and _lr(b) == r_b and _lr(b2) == r_b2 and _lr(box) == r_box, "button back to rest, rects identical")
	check(b.self_modulate.is_equal_approx(Color.WHITE), "hover brighten restored")
	# real ribbon / step buttons too
	var sb0: Button = m.step_buttons[2]
	var rr: Array = []
	for x in m.step_buttons:
		rr.append(_lr(x))
	sb0.mouse_entered.emit()
	sb0.button_down.emit()
	await _frames(3)
	var same := true
	for i in m.step_buttons.size():
		same = same and _lr(m.step_buttons[i]) == rr[i]
	sb0.button_up.emit()
	sb0.mouse_exited.emit()
	await create_timer(0.3).timeout
	check(same, "step bar rects unchanged while a tab is hovered / pressed")

	# --- reduce motion disables tweens ---
	Juice.set_reduce_motion(true, false)
	var tw1 := Juice.tweens_started
	b.mouse_entered.emit()
	b.button_down.emit()
	b.button_up.emit()
	m.show_step(1)
	await _frames(3)
	check(Juice.tweens_started == tw1 and b.scale == Vector2.ONE, "reduce motion: no tweens, no scale")
	check(Juice.instance.pill.get_global_rect().get_center().distance_to(m.step_buttons[1].get_global_rect().get_center()) < 20.0, "reduce motion: pill jumps straight to the tab")
	Juice.set_reduce_motion(false, false)
	m.show_step(0)
	await _frames(20)

	# --- minigame sfx signals are routed into cues ---
	var g: CutMinigame = (load("res://scenes/game/cut_minigame.tscn") as PackedScene).instantiate()
	g.autostart_demo = false
	m.add_child(g)
	await process_frame
	var ck := int(Sfx.counts.get("crack", 0))
	g.sfx.emit("crack")
	check(int(Sfx.counts.get("crack", 0)) == ck + 1, "CutMinigame sfx('crack') plays crack")
	g.queue_free()
	var e: EdgeRun = (load("res://scenes/game/edge_run.tscn") as PackedScene).instantiate()
	e.autostart_demo = false
	m.add_child(e)
	await process_frame
	var su := int(Sfx.counts.get("success", 0))
	e.sfx.emit("done")
	e.sfx.emit("beat_perfect")
	check(int(Sfx.counts.get("success", 0)) == su + 1 and Sfx.last_cue == "tink", "EdgeRun done -> success, beat -> tink")
	e.start(EdgeRun.demo_piece(), EdgeRun.demo_glass(), "solder")
	e.set_advance(true)
	await _frames(3)
	var lp: AudioStreamPlayer = Sfx.instance._loops.get("sizzle")
	check(lp != null and lp.playing, "solder run plays the sizzle loop while held")
	e.set_advance(false)
	await _frames(2)
	check(not lp.playing, "loop stops when released")
	e.queue_free()

	# --- settings panel: controls persist and reset ---
	var p := SettingsPanel.new()
	p.setup(m)
	await process_frame
	p.volume_slider.value = 40
	p.checks["ui_sounds"].button_pressed = false
	p.checks["hover_sounds"].button_pressed = true
	p.checks["reduce_motion"].button_pressed = true
	var c2 := ConfigFile.new()
	c2.load("user://settings.cfg")
	check(is_equal_approx(Sfx.volume, 0.4) and str(c2.get_value("ui", "sfx_volume", "")) == "0.4", "volume applies and persists")
	check(is_equal_approx(db_to_linear(AudioServer.get_bus_volume_db(0)), 0.4), "volume drives the master bus")
	check(str(c2.get_value("ui", "sfx_ui", "")) == "false" and str(c2.get_value("ui", "sfx_hover", "")) == "true" and str(c2.get_value("ui", "reduce_motion", "")) == "true", "UI / hover / reduce-motion persist")
	Sfx.volume = 1.0
	Sfx.ui_on = true
	Juice.reduce_motion = false
	Sfx.load_settings()
	Juice.load_settings()
	check(is_equal_approx(Sfx.volume, 0.4) and not Sfx.ui_on and Sfx.hover_on and Juice.reduce_motion, "settings reload from disk")
	p.refresh()
	check(p.volume_slider.value == 40 and not p.checks["ui_sounds"].button_pressed and p.checks["reduce_motion"].button_pressed, "panel refresh shows saved values")
	p.reset_settings()
	check(is_equal_approx(Sfx.volume, 0.8) and Sfx.ui_on and not Sfx.hover_on and not Juice.reduce_motion, "reset restores sound / motion defaults")
	check(p.volume_slider.value == 80 and p.checks["ui_sounds"].button_pressed and not p.checks["hover_sounds"].button_pressed, "panel shows defaults after reset")

	print("FAILED: %d" % failures if failures else "All tests passed.")
	quit(1 if failures else 0)
