extends SceneTree
## Keyboard overlay checks. Run with:
##   godot --headless --path . --script res://tests/test_keyboard_overlay.gd

var failures := 0


func _init() -> void:
	_test_bindings()
	_test_layout()
	_test_alt_colors()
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
	for sz in [Vector2(1920, 1080), Vector2(1440, 900), Vector2(1280, 720)]:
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
			_check_leaders(lay, tag)
			var full := Rect2(Vector2.ZERO, sz)
			check(panel.size.x <= sz.x * 0.88 and panel.size.y <= sz.y * 0.88 and absf(panel.get_center().x - sz.x * 0.5) < 1.0, "card is smaller and centered, " + tag)
			check(full.encloses(panel), "card inside window, " + tag)


## Leaders: no two cross or touch, none pass over another mapped (tinted) keycap or any label,
## labels stay apart. Passing over an unmapped key is allowed (but counted for the log). Any
## crossing or mapped-key pass the layout does report must carry distinct alt colors.
func _check_leaders(lay: Dictionary, tag: String) -> void:
	var cs: Array = lay["callouts"]
	var caps: Dictionary = lay["caps"]
	var mapped := KeyboardOverlay.mapped_keys(lay["view"]) if lay["view"] != "mouse" else caps
	var sx := 0
	var sk := 0
	var su := 0
	var sl := 0
	var ortho := true
	var ends := 0
	var crossed := []
	for i in cs.size():
		var pi: Array = cs[i]["path"]
		var kk: String = cs[i]["key"]
		var own := kk.get_slice("+", kk.get_slice_count("+") - 1)
		for a in range(pi.size() - 1):
			if not (is_equal_approx(pi[a].x, pi[a + 1].x) or is_equal_approx(pi[a].y, pi[a + 1].y)):
				ortho = false
			for j in range(i + 1, cs.size()):
				var pj: Array = cs[j]["path"]
				for b in range(pj.size() - 1):
					if KeyboardOverlay.segs_conflict(pi[a], pi[a + 1], pj[b], pj[b + 1], 0.0):
						sx += 1
						crossed.append([i, j])
						printerr("    leaders cross: ", cs[i]["text"], " / ", cs[j]["text"])
			for k in caps:
				if k == kk or k == own:
					continue
				if KeyboardOverlay.seg_hits_rect(pi[a], pi[a + 1], caps[k], 0.0):
					if mapped.has(k):
						sk += 1
						printerr("    leader of ", cs[i]["text"], " crosses mapped key ", k)
					else:
						su += 1
			for j in cs.size():
				if j != i and KeyboardOverlay.seg_hits_rect(pi[a], pi[a + 1], cs[j]["rect"], 0.0):
					sl += 1
					printerr("    leader of ", cs[i]["text"], " crosses label ", cs[j]["text"])
		if not (cs[i]["rect"] as Rect2).grow(1.5).has_point(pi[pi.size() - 1]):
			ends += 1
	if su > 0:
		print("    (", su, " leader passes over unmapped keys, allowed) ", tag)
	check(ortho, "leaders are orthogonal, " + tag)
	check(ends == 0, "every leader ends on its label, " + tag)
	check(sx == 0, "no leader crosses another leader, " + tag)
	check(sk == 0, "no leader passes over another mapped key, " + tag)
	check(sl == 0, "no leader crosses a label, " + tag)
	if lay.has("conflicts"):
		var conf: Dictionary = lay["conflicts"]
		check(conf["cross"].is_empty() and conf["over"].is_empty(), "router left no crossings or mapped-key passes, " + tag)
		var distinct := true
		for x in conf["cross"]:
			distinct = distinct and cs[x["a"]]["alt"] >= 0 and cs[x["a"]]["alt"] != cs[x["b"]]["alt"]
		for o in conf["over"]:
			distinct = distinct and cs[o["a"]]["alt"] >= 0
		check(distinct, "any leftover conflict uses distinct alt colors, " + tag)
	check(lay.get("fails", 0) == 0, "every binding routed, " + tag)


## Fallback when a conflict cannot be routed away: the leaders involved get different alt colors.
func _test_alt_colors() -> void:
	var mk := func(pts: Array) -> Dictionary:
		return {"key": "Q", "path": pts, "rect": Rect2(), "text": ""}
	var cs := [mk.call([Vector2(0, 50), Vector2(100, 50)]), mk.call([Vector2(50, 0), Vector2(50, 100)]),
		mk.call([Vector2(20, 0), Vector2(20, 100)]), mk.call([Vector2(300, 0), Vector2(300, 10)])]
	var conf := KeyboardOverlay.leader_conflicts(cs, {"W": Rect2(295, 4, 10, 4)}, {"W": "draw"})
	check(conf["cross"].size() == 2, "crossings found (synthetic)")
	check(conf["over"].size() == 1 and conf["over"][0]["a"] == 3, "mapped-key pass found (synthetic)")
	KeyboardOverlay._assign_alt_colors(cs, conf)
	check(cs[0]["alt"] >= 0 and cs[0]["alt"] != cs[1]["alt"] and cs[0]["alt"] != cs[2]["alt"], "crossing leaders get distinct colors")
	check(cs[3]["alt"] >= 0, "a leader over a mapped key gets an alt color")
	check(KeyboardOverlay.ALT_COLORS.size() >= 2, "alt palette has at least two colors")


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
	check(not o.visible, "F1 closes a latched overlay")
	var mouse_has_fit := false
	for b in KeyboardOverlay.bindings("mouse"):
		mouse_has_fit = mouse_has_fit or (b["label"] as String).contains("zoom fit")
	check(mouse_has_fit, "mouse view lists MMB double-click zoom fit")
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
