extends SceneTree
## F1 hold / double-tap latch for the keyboard overlay, and double-clicking the mouse wheel to fit.
##   godot --headless --path . --script res://tests/test_f1_hold.gd

var failures := 0


func check(cond: bool, label: String) -> void:
	if cond:
		print("  ok  ", label)
	else:
		failures += 1
		printerr("  FAIL ", label)


func _init() -> void:
	await process_frame
	_test_overlay_unit()
	root.size = Vector2i(1440, 900)  # headless starts at 64x64: give push_input a real window
	var m: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(m)
	for i in 10:
		await process_frame
	await _test_main_f1(m)
	await _test_canvas_mmb(m)
	_test_layout_mmb()
	await _test_bench_mmb()
	m.queue_free()
	await process_frame
	print("FAILED: %d" % failures if failures else "All tests passed.")
	quit(1 if failures else 0)


func _f1(pressed: bool, echo := false) -> InputEventKey:
	var e := InputEventKey.new()
	e.keycode = KEY_F1
	e.physical_keycode = KEY_F1
	e.pressed = pressed
	e.echo = echo
	return e


func _test_overlay_unit() -> void:
	var o := KeyboardOverlay.create()
	root.add_child(o)
	check(o.f1_down(10000) == "hold", "first F1 tap is a hold")
	o.open(false)
	check(o.visible and not o.latched, "hold opens unlatched")
	o._f1_event(_f1(true, true), 10100)
	o._f1_event(_f1(true, true), 10150)
	check(o.visible, "key-repeat echo does not close a held overlay")
	o._f1_event(_f1(false), 10200)
	check(not o.visible, "letting go of F1 hides a held overlay")
	check(o.f1_down(10280) == "latch", "a second tap within %d ms latches" % KeyboardOverlay.DOUBLE_TAP_MS)
	o.open(true)
	o._f1_event(_f1(false), 10400)
	check(o.visible and o.latched, "a latched overlay stays up after F1 is let go")
	o._f1_event(_f1(true), 12000)
	check(not o.visible, "the next F1 closes a latched overlay")
	o._f1_event(_f1(false), 12050)
	check(o.f1_down(12100) == "hold", "the tap after a latch starts a new hold")
	check(o.f1_down(20000) == "hold", "slow taps are holds")
	o.open(false)
	var esc := InputEventKey.new()
	esc.keycode = KEY_ESCAPE
	esc.pressed = true
	o._key_event(esc)
	check(not o.visible, "Esc closes a held overlay")
	o.open()
	check(o.latched, "open() with no argument latches (help icon, HELP)")
	o.close()
	check(not o.latched, "close clears the latch")
	o.queue_free()


func _test_main_f1(m: Node) -> void:
	var kb: KeyboardOverlay = m.kb_overlay
	if m.tutorial.active:
		m.tutorial.skip()
	m._unhandled_key_input(_f1(true))
	check(kb.visible and not kb.latched and m.blur_backdrop.visible, "F1 down opens the overlay (hold)")
	await create_timer(0.25).timeout
	root.push_input(_f1(true, true))
	check(kb.visible and not kb.closing, "held F1 repeats keep it open")
	root.push_input(_f1(false))
	check(kb.closing or not kb.visible, "F1 up hides it")
	await create_timer(0.3).timeout
	check(not kb.visible and m.backdrop_amount < 0.01, "hidden with the backdrop after a hold")
	# Double-tap: down, up, down within the window.
	m._unhandled_key_input(_f1(true))
	root.push_input(_f1(false))
	m._unhandled_key_input(_f1(true))
	check(kb.visible and kb.latched and not kb.closing, "double-tap latches the overlay open")
	root.push_input(_f1(false))
	await create_timer(0.3).timeout
	check(kb.visible and not kb.closing, "latched overlay stays after F1 is let go")
	root.push_input(_f1(true))
	check(kb.closing, "next F1 closes the latched overlay")
	root.push_input(_f1(false))
	await create_timer(0.3).timeout
	check(not kb.visible and not m.blur_backdrop.visible, "closed with the backdrop")
	m.open_controls()
	check(kb.visible and kb.latched, "help icon / HELP opens latched")
	check(m.tutorial._host_busy(), "the tutorial still sees the overlay is up")
	kb.close()
	await create_timer(0.3).timeout
	check(not m.tutorial._host_busy(), "and that it is gone")


func _mmb(pos: Vector2, pressed: bool, dbl := false) -> InputEventMouseButton:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_MIDDLE
	e.pressed = pressed
	e.double_click = dbl
	e.position = pos
	e.global_position = pos
	e.button_mask = MOUSE_BUTTON_MASK_MIDDLE if pressed else 0
	return e


func _test_canvas_mmb(m: Node) -> void:
	var c: DesignCanvas = m.canvas
	await process_frame
	var p := c.get_global_rect().get_center()
	c.reset_view()
	var z0 := c.zoom
	var pan0 := c.pan
	c.zoom *= 3.0
	c.pan += Vector2(140, -60)
	c._fitted = false
	root.push_input(_mmb(p, true))
	root.push_input(_mmb(p, false))
	check(not c._fitted, "a single wheel click does not refit")
	root.push_input(_mmb(p, true, true))
	root.push_input(_mmb(p, false))
	check(c._fitted and is_equal_approx(c.zoom, z0) and c.pan.is_equal_approx(pan0), "double-clicking the wheel zooms the design to fit")
	# Middle drag still pans.
	root.push_input(_mmb(p, true))
	var mm := InputEventMouseMotion.new()
	mm.position = p + Vector2(30, 20)
	mm.global_position = mm.position
	mm.relative = Vector2(30, 20)
	mm.button_mask = MOUSE_BUTTON_MASK_MIDDLE
	root.push_input(mm)
	root.push_input(_mmb(p + Vector2(30, 20), false))
	check(c.pan.is_equal_approx(pan0 + Vector2(30, 20)), "middle drag still pans")
	c.reset_view()


func _test_layout_mmb() -> void:
	var lv := LayoutView.new()
	root.add_child(lv)
	lv.setup(DesignCanvas.new(), [])
	var board: Control = lv._board
	check(board != null, "layout board found")
	if board:
		board.tray_scroll = 120.0
		board._gui_input(_mmb(Vector2(10, 10), true, true))
		check(is_equal_approx(board.tray_scroll, 0.0), "double-clicking the wheel in Layout resets to the fitted view")
	lv.queue_free()


func _test_bench_mmb() -> void:
	var w := (load("res://scenes/workspace3d/workspace_3d.tscn") as PackedScene).instantiate() as Workspace3D
	root.add_child(w)
	await process_frame
	w.fit_view()
	var d0: float = w.dist
	w.dist *= 2.5
	w.yaw += 0.7
	w._gui_input(_mmb(Vector2(50, 50), true, true))
	check(is_equal_approx(w.dist, d0) and w._drag == 0, "double-clicking the wheel fits the 3D bench")
	w.queue_free()
