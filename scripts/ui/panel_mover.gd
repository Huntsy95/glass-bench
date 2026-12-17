class_name PanelMover
extends Node
## Makes a side panel (Properties dock, step panel) movable like the 3D preview:
## - drag its grip (the title row) to pull it off as a floating window;
## - drop it near the window's left or right edge to dock it there (a hint shows the spot);
## - drag a border to resize (docked: the inner edge only; floating: any edge or corner);
## - hide / show it from the ribbon (main.ribbon_action("panel")).
## State is saved per key in user://settings.cfg: <key>_side ("left" / "right" / "float"),
## <key>_w (docked width), <key>_rect (floating "x,y,w,h"), <key>_hidden.

signal changed

const EDGE := 6.0          ## px band on a border that resizes
const SNAP := 56.0         ## drop within this many px of a window edge to dock there
const MIN_W := 200.0
const MIN_H := 160.0
const STICK := 14.0        ## floating windows stick to each other's edges within this many px
const STICK_GAP := 6.0     ## gap left between two windows stacked side by side or one under another


## Moves rect `r` (global px) so its edges line up with nearby windows in `others` (global
## rects): flush left / right / top / bottom edges, or stacked under, above, left or right of
## one with a small gap. Only windows within reach count, so far-off ones never pull.
static func stick_rect(r: Rect2, others: Array, dist := STICK, gap := STICK_GAP) -> Rect2:
	var best_x := dist + 1.0
	var best_y := dist + 1.0
	var nx := r.position.x
	var ny := r.position.y
	for o in others:
		var orr: Rect2 = o
		if not r.grow(dist * 3.0).intersects(orr):
			continue
		var overlap_y := r.position.y < orr.end.y + dist and r.end.y > orr.position.y - dist
		var overlap_x := r.position.x < orr.end.x + dist and r.end.x > orr.position.x - dist
		var xs := [orr.position.x, orr.end.x - r.size.x]  # flush edges
		if overlap_y:
			xs += [orr.end.x + gap, orr.position.x - r.size.x - gap]  # side by side
		for x in xs:
			if absf(x - r.position.x) < best_x:
				best_x = absf(x - r.position.x)
				nx = x
		var ys := [orr.position.y, orr.end.y - r.size.y]
		if overlap_x:
			ys += [orr.end.y + gap, orr.position.y - r.size.y - gap]  # under / above
		for y in ys:
			if absf(y - r.position.y) < best_y:
				best_y = absf(y - r.position.y)
				ny = y
	return Rect2(Vector2(nx if best_x <= dist else r.position.x, ny if best_y <= dist else r.position.y), r.size)

var main: Node
var panel: Control
var grip: Control
var layer: Control         ## full-window layer floating panels live in
var body: BoxContainer     ## the row docked panels live in
var left_anchor: Control   ## docked left goes right after this (left ribbon holder)
var right_anchor: Control  ## docked right goes right before this (right ribbon holder)
var slim := Callable()     ## returns true while the panel is collapsed to a strip (no resize)

var key := ""
var default_side := "left"
var default_w := 252.0
var side := "left"
var width := 252.0
var float_rect := Rect2()
var hidden := false
var active := true         ## the current step uses this panel

var hint: Panel
var _drag := ""            ## "" | "move" | edge flags "l" "r" "t" "b"
var _from := Vector2.ZERO
var _rect0 := Rect2()
var _snap := ""
var _hover_edge := ""


func setup(m: Node, p: Control, g: Control, lay: Control, b: BoxContainer, la: Control, ra: Control) -> void:
	main = m
	panel = p
	grip = g
	layer = lay
	body = b
	left_anchor = la
	right_anchor = ra
	grip.mouse_filter = Control.MOUSE_FILTER_STOP
	grip.mouse_default_cursor_shape = Control.CURSOR_MOVE
	if grip.tooltip_text == "":
		grip.tooltip_text = "Drag to move this panel. Drop it at the left or right edge to dock it there."
	grip.gui_input.connect(_on_grip_input)


## Switches to another saved state (the step panel keeps one per step) and applies it.
func use_key(k: String, def_side: String, def_w: float) -> void:
	if k == key:
		return
	key = k
	default_side = def_side
	default_w = def_w
	side = _read("side", def_side)
	if not side in ["left", "right", "float"]:
		side = def_side
	var w := _read("w", "")
	width = maxf(MIN_W, float(w)) if w.is_valid_float() else def_w
	var r := _read("rect", "").split(",")
	float_rect = Rect2()
	if r.size() == 4:
		float_rect = Rect2(float(r[0]), float(r[1]), float(r[2]), float(r[3]))
	hidden = _read("hidden", "false") == "true"
	apply()


func _read(k: String, fb: String) -> String:
	return String(main.call("_load_setting", "%s_%s" % [key, k], fb)) if main and main.has_method("_load_setting") else fb


func _write(k: String, v: String) -> void:
	if main and main.has_method("_save_setting"):
		main.call("_save_setting", "%s_%s" % [key, k], v)


func save() -> void:
	_write("side", side)
	_write("w", str(roundi(width)))
	if float_rect.size != Vector2.ZERO:
		_write("rect", "%d,%d,%d,%d" % [roundi(float_rect.position.x), roundi(float_rect.position.y), roundi(float_rect.size.x), roundi(float_rect.size.y)])
	_write("hidden", "true" if hidden else "false")


func is_shown() -> bool:
	return active and not hidden


func set_active(on: bool) -> void:
	active = on
	panel.visible = is_shown()


func set_hidden(on: bool, persist := true) -> void:
	hidden = on
	panel.visible = is_shown()
	if persist:
		save()
	changed.emit()


func is_slim() -> bool:
	return slim.is_valid() and bool(slim.call())


## Back to the default spot and size (Settings reset).
func reset() -> void:
	side = default_side
	width = default_w
	float_rect = Rect2()
	hidden = false
	apply()


## Puts the panel where its state says: in the body row (left or right of the canvas) or
## floating on the layer, at its saved width / rect.
func apply() -> void:
	if panel == null:
		return
	var want_parent: Node = layer if side == "float" else body
	if panel.get_parent() != want_parent:
		if panel.get_parent():
			panel.get_parent().remove_child(panel)
		want_parent.add_child(panel)
	if side == "float":
		if float_rect.size == Vector2.ZERO:
			float_rect = Rect2(layer.size.x * 0.5 - width * 0.5, 80.0, width, maxf(MIN_H, layer.size.y * 0.6))
		float_rect = _clamp_rect(float_rect)
		panel.size_flags_vertical = Control.SIZE_FILL
		panel.custom_minimum_size = Vector2(0.0 if is_slim() else float_rect.size.x, 0.0)
		panel.position = float_rect.position
		panel.size = Vector2(float_rect.size.x, 0.0 if is_slim() else float_rect.size.y)
		if is_slim():
			panel.reset_size()
	else:
		panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
		panel.custom_minimum_size = Vector2(0.0 if is_slim() else width, 0.0)
		var i := 0
		if side == "left":
			i = left_anchor.get_index() + 1 if left_anchor and left_anchor.get_parent() == body else 0
		else:
			i = right_anchor.get_index() if right_anchor and right_anchor.get_parent() == body else body.get_child_count()
		if panel.get_index() < i:
			i -= 1
		body.move_child(panel, clampi(i, 0, body.get_child_count() - 1))
	panel.visible = is_shown()
	changed.emit()


func _clamp_rect(r: Rect2) -> Rect2:
	var ls := layer.size
	if ls.x <= 0.0 or ls.y <= 0.0:
		return r
	r.size.x = clampf(r.size.x, MIN_W, maxf(MIN_W, ls.x))
	r.size.y = clampf(r.size.y, MIN_H, maxf(MIN_H, ls.y))
	r.position.x = clampf(r.position.x, 0.0, maxf(0.0, ls.x - r.size.x))
	r.position.y = clampf(r.position.y, 0.0, maxf(0.0, ls.y - r.size.y))
	return r


## Panel rect in the layer's coordinates.
func _layer_rect() -> Rect2:
	var g := panel.get_global_rect()
	return Rect2(g.position - layer.get_global_rect().position, g.size)


# ---------- moving ----------

func _on_grip_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		var mb := event as InputEventMouseButton
		if mb.pressed and _drag == "":
			_drag = "move"
			_from = mb.global_position
			_rect0 = _layer_rect()
			if side != "float":
				_rect0.size.y = minf(_rect0.size.y, maxf(MIN_H, layer.size.y * 0.7))
			grip.accept_event()


## Global input so drags keep going outside the grip, and borders resize even where a child
## control sits under the edge.
func _input(event: InputEvent) -> void:
	if panel == null or not panel.is_visible_in_tree():
		if _drag != "":
			_end_drag()
		return
	if event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		if _drag == "move":
			_move_to(mm.global_position)
			get_viewport().set_input_as_handled()
		elif _drag != "":
			_resize_to(mm.global_position - _from)
			get_viewport().set_input_as_handled()
		else:
			var e := edge_at(mm.global_position)
			if e != _hover_edge:
				_hover_edge = e
				Input.set_default_cursor_shape(_cursor_for(e))
	elif event is InputEventMouseButton and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		var mb := event as InputEventMouseButton
		if mb.pressed and _drag == "":
			var e := edge_at(mb.global_position)
			if e != "":
				_drag = e
				_from = mb.global_position
				_rect0 = _layer_rect()
				get_viewport().set_input_as_handled()
		elif not mb.pressed and _drag != "":
			_end_drag()
			get_viewport().set_input_as_handled()


func _move_to(gp: Vector2) -> void:
	if side != "float":
		# pull it off the dock first, keeping it under the mouse
		side = "float"
		float_rect = _rect0
		apply()
	var lr := layer.get_global_rect()
	float_rect.position = _rect0.position + (gp - _from)
	if main and main.has_method("snap_targets"):  # stick to the 3D preview and other windows
		var lo := layer.get_global_rect().position
		var g := stick_rect(Rect2(float_rect.position + lo, float_rect.size), main.call("snap_targets", panel))
		float_rect.position = g.position - lo
	float_rect = _clamp_rect(float_rect)
	panel.position = float_rect.position
	var lx := gp.x - lr.position.x
	_snap = "left" if lx < SNAP else ("right" if lx > lr.size.x - SNAP else "")
	_show_hint()


func _show_hint() -> void:
	if _snap == "":
		if hint:
			hint.visible = false
		return
	if hint == null:
		hint = Panel.new()
		hint.name = "DockHint"
		hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0.95, 0.72, 0.29, 0.16)
		sb.border_color = Color(0.95, 0.72, 0.29, 0.8)
		sb.set_border_width_all(2)
		sb.set_corner_radius_all(4)
		hint.add_theme_stylebox_override("panel", sb)
	if hint.get_parent() != layer:
		layer.add_child(hint)
	layer.move_child(hint, layer.get_child_count() - 1)
	var b := body.get_global_rect()
	var lr := layer.get_global_rect()
	var w := clampf(width, MIN_W, b.size.x * 0.4)
	var x := b.position.x if _snap == "left" else b.end.x - w
	hint.position = Vector2(x, b.position.y) - lr.position
	hint.size = Vector2(w, b.size.y)
	hint.visible = true


func _end_drag() -> void:
	var was := _drag
	_drag = ""
	if hint:
		hint.visible = false
	if was == "move" and _snap != "":
		side = _snap
	_snap = ""
	apply()
	save()


# ---------- resizing ----------

## Border band under global point `gp`: "" or flags "l" "r" "t" "b" (only the edges this
## placement can resize).
func edge_at(gp: Vector2) -> String:
	if panel == null or not panel.is_visible_in_tree() or is_slim():
		return ""
	var r := panel.get_global_rect().grow(EDGE * 0.5)
	if not r.has_point(gp):
		return ""
	var e := ""
	var can := "lrtb" if side == "float" else ("r" if side == "left" else "l")
	if "l" in can and gp.x <= r.position.x + EDGE:
		e += "l"
	elif "r" in can and gp.x >= r.end.x - EDGE:
		e += "r"
	if "t" in can and gp.y <= r.position.y + EDGE:
		e += "t"
	elif "b" in can and gp.y >= r.end.y - EDGE:
		e += "b"
	return e


func _cursor_for(e: String) -> Input.CursorShape:
	match e:
		"l", "r":
			return Input.CURSOR_HSIZE
		"t", "b":
			return Input.CURSOR_VSIZE
		"lt", "rb":
			return Input.CURSOR_FDIAGSIZE
		"rt", "lb":
			return Input.CURSOR_BDIAGSIZE
	return Input.CURSOR_ARROW


func _resize_to(d: Vector2) -> void:
	var r := _rect0
	var maxw := maxf(MIN_W, layer.size.x * 0.6) if side != "float" else layer.size.x
	if "l" in _drag:
		var nx := minf(r.position.x + d.x, r.end.x - MIN_W)
		nx = maxf(nx, r.end.x - maxw)
		r.size.x = r.end.x - nx
		r.position.x = nx
	if "r" in _drag:
		r.size.x = clampf(r.size.x + d.x, MIN_W, maxw)
	if "t" in _drag:
		var ny := minf(r.position.y + d.y, r.end.y - MIN_H)
		r.size.y = r.end.y - maxf(ny, 0.0)
		r.position.y = maxf(ny, 0.0)
	if "b" in _drag:
		r.size.y = maxf(MIN_H, r.size.y + d.y)
	if side == "float":
		float_rect = _clamp_rect(r)
		width = float_rect.size.x
	else:
		width = r.size.x
	apply()
