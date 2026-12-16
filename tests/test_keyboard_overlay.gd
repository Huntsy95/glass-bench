extends SceneTree
## Keyboard overlay checks. Run with:
##   godot --headless --path . --script res://tests/test_keyboard_overlay.gd

var failures := 0


func _init() -> void:
	_test_bindings()
	_test_layout()
	await _test_close()
	print("FAILED: %d" % failures if failures else "All tests passed.")
	quit(1 if failures else 0)


func check(cond: bool, label: String) -> void:
	if cond:
		print("  ok  ", label)
	else:
		failures += 1
		printerr("  FAIL ", label)


func _test_bindings() -> void:
	var seen := {}
	var dup := false
	var empty := false
	var bad_cat := false
	for b in KeyboardOverlay.bindings():
		var id: String = "%s|%s" % [b["key"], b["set"]]
		if seen.has(id):
			dup = true
		seen[id] = true
		if str(b["label"]).strip_edges() == "":
			empty = true
		if not KeyboardOverlay.CAT_ORDER.has(b["cat"]):
			bad_cat = true
	check(not dup, "(key, set) pairs are unique")
	check(not empty, "every label is non-empty")
	check(not bad_cat, "every category is known")
	for s in KeyboardOverlay.VIEWS:
		check(KeyboardOverlay.bindings(s).size() > 0, "set %s has bindings" % s)


func _test_layout() -> void:
	for sz in [Vector2(1440, 900), Vector2(1280, 720)]:
		for v in KeyboardOverlay.VIEWS:
			var tag := "%s %dx%d" % [v, sz.x, sz.y]
			var lay := KeyboardOverlay.layout(sz, v)
			var keys: Dictionary = lay["keys"]
			var all := true
			for b in KeyboardOverlay.bindings(v):
				if KeyboardOverlay._rect_for(keys, b["key"]).size == Vector2.ZERO:
					all = false
					printerr("    no rect for ", b["key"])
			check(all, "rect for every bound key, " + tag)
			var cs: Array = lay["callouts"]
			check(cs.size() == KeyboardOverlay.bindings(v).size(), "one callout per binding, " + tag)
			var overlap := false
			var outside := false
			var panel: Rect2 = lay["panel"]
			for i in cs.size():
				if not panel.encloses(cs[i]["rect"]):
					outside = true
				for j in range(i + 1, cs.size()):
					if (cs[i]["rect"] as Rect2).intersects(cs[j]["rect"]):
						overlap = true
						printerr("    overlap: ", cs[i]["text"], " / ", cs[j]["text"])
			check(not overlap, "callout labels do not overlap, " + tag)
			check(not outside, "callouts inside the panel, " + tag)
			if v != "mouse":
				check(panel.encloses(lay["kb_rect"]), "keyboard fits the panel, " + tag)


func _test_close() -> void:
	var o := KeyboardOverlay.create()
	root.add_child(o)
	o.size = Vector2(1280, 720)
	await process_frame
	var n := [0]
	o.closed.connect(func() -> void: n[0] += 1)
	var esc := InputEventKey.new()
	esc.keycode = KEY_ESCAPE
	esc.pressed = true
	o.open()
	check(o.visible, "open shows the overlay")
	o._gui_input(esc)
	check(not o.visible and n[0] == 1, "Esc via _gui_input closes and emits closed")
	o.open()
	o._unhandled_input(esc)
	check(not o.visible and n[0] == 2, "Esc via _unhandled_input closes")
	var f1 := InputEventKey.new()
	f1.keycode = KEY_F1
	f1.pressed = true
	o.open()
	o._input(f1)
	check(not o.visible, "F1 closes")
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	o.open()
	o._gui_input(click)
	check(not o.visible, "click closes")
	o.set_view("mouse")
	check(o.view == "mouse", "set_view switches")
	var fl := [0]
	o.full_list_requested.connect(func() -> void: fl[0] += 1)
	o._full_button.pressed.emit()
	check(fl[0] == 1, "Full list button emits full_list_requested")
	# Animated mode (used by main over the blur backdrop)
	o.animate = true
	o.open()
	check(o.visible and o.scale.x < 1.0 and o.modulate.a < 0.5, "animated open starts small and clear")
	await create_timer(0.3).timeout
	check(is_equal_approx(o.scale.x, 1.0) and is_equal_approx(o.modulate.a, 1.0), "pop-in ends at full size")
	var nc: int = n[0]
	o._input(esc)
	check(o.closing and o.visible and n[0] == nc + 1 and o.mouse_filter == Control.MOUSE_FILTER_IGNORE, "animated close emits closed at once and lets input through")
	await create_timer(0.3).timeout
	check(not o.visible and not o.closing and is_equal_approx(o.scale.x, 1.0), "animated close hides and resets")
	var has_f2 := false
	for b in KeyboardOverlay.bindings("keys"):
		has_f2 = has_f2 or b["key"] == "F2"
	check(has_f2, "F2 (command history) is bound")
	o.queue_free()
