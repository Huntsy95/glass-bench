class_name BenchPreview
extends PanelContainer
## Docked 3D preview window: a small Workspace3D (preview mode) in the canvas's top-right
## corner, like the program monitor of a video editor. It follows the design live (every
## shape / glass / size change). Inside it: left drag orbits, right or Shift drag pans, the
## wheel zooms and a double-click fits. Glass is drawn see-through.
## Drag the header to move it anywhere on the canvas; drag any border or corner to resize it.
## Header: Larger (pop the view up to most of the canvas until clicked
## again or Esc), collapse to the header, close. Opened and closed with BENCH3D / 3D / the
## ribbon's 3D bench button (main.toggle_bench3d). Remembered in user://settings.cfg:
## bench_preview (shown), bench_preview_wh (view size "w,h"), bench_preview_pos (offset from the
## canvas's top-right corner "right,top"), bench_preview_collapsed.

signal closed

const SIZES := {"small": Vector2(300, 200), "medium": Vector2(440, 290)}
const SIZE_NAMES := {"small": "S", "medium": "M"}
const MARGIN := 10.0
const POP_FRACTION := 0.74
const EDGE := 7.0  ## px band along the border that resizes
const MIN_VIEW := Vector2(200, 130)

var main: Node
var canvas: Node
var bench: Workspace3D
var header: HBoxContainer
var title_label: Label
var size_button: Button
var pop_button: Button
var collapse_button: Button
var close_button: Button
var size_mode := "small"
var collapsed := false
var popped := false
var locked := false  ## anchored: no moving or resizing (saved as bench_preview_locked)
var lock_button: Button
var view_wh := Vector2(300, 200)  ## size of the 3D view itself (the window adds its header)
var offset := Vector2(MARGIN, MARGIN)  ## from the parent's top-right: x = gap to the right edge, y = gap to the top
var _drag := ""  ## "" | "move" | edge flags like "l", "rb", "t"
var _drag_from := Vector2.ZERO
var _drag_rect := Rect2()
var _drag_chrome := Vector2.ZERO  ## window size minus view size, taken when the drag starts


func setup(m: Node, c: Node) -> void:
	main = m
	canvas = c
	size_mode = _read("bench_preview_size", "small")
	if not SIZES.has(size_mode):
		size_mode = "small"
	view_wh = SIZES[size_mode]
	var wh := _read("bench_preview_wh", "").split(",")
	if wh.size() == 2 and wh[0].is_valid_float() and wh[1].is_valid_float():
		view_wh = Vector2(float(wh[0]), float(wh[1])).max(MIN_VIEW)
	var po := _read("bench_preview_pos", "").split(",")
	if po.size() == 2 and po[0].is_valid_float() and po[1].is_valid_float():
		offset = Vector2(float(po[0]), float(po[1]))
	collapsed = _read("bench_preview_collapsed", "false") == "true"
	locked = _read("bench_preview_locked", "false") == "true"


func _ready() -> void:
	name = "BenchPreview"
	theme_type_variation = "Card"
	var sb: StyleBox = get_theme_stylebox("panel", "Card")
	if sb:  # keep a grabbable border around the 3D view
		sb = sb.duplicate()
		for side in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
			sb.set_content_margin(side, maxf(sb.get_content_margin(side), EDGE))
		add_theme_stylebox_override("panel", sb)
	mouse_filter = Control.MOUSE_FILTER_STOP
	z_index = 4
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 4)
	add_child(v)
	header = HBoxContainer.new()
	header.name = "Header"
	header.add_theme_constant_override("separation", 2)
	v.add_child(header)
	title_label = Label.new()
	title_label.text = "3D preview"
	title_label.theme_type_variation = "DimLabel"
	title_label.add_theme_font_size_override("font_size", 12)
	title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_label.mouse_filter = Control.MOUSE_FILTER_PASS
	title_label.tooltip_text = "Live 3D preview of the design on the bench. Drag to orbit, Shift or right drag to pan, wheel to zoom, double-click to fit."
	header.add_child(title_label)
	title_label.tooltip_text += " Drag this header to move the window; drag a border to resize it."
	title_label.mouse_default_cursor_shape = Control.CURSOR_MOVE
	lock_button = _hbtn("anchor", "A", "Anchor: lock the preview where it is", func() -> void: set_locked(not locked))
	lock_button.toggle_mode = true
	pop_button = _hbtn("maximize", "Larger", "Pop the preview larger (again or Esc to dock it)", func() -> void: set_popped(not popped))
	collapse_button = _hbtn("chevron_up", "-", "Collapse the preview to its header", func() -> void: set_collapsed(not collapsed))
	close_button = _hbtn("", "\u00d7", "Close the preview (BENCH3D brings it back)", func() -> void:
		if main and main.has_method("toggle_bench3d"):
			main.call("toggle_bench3d")
		else:
			close())
	bench = Workspace3D.new()
	bench.name = "Bench3D"
	bench.preview = true
	bench.setup(canvas)
	bench.size_flags_vertical = Control.SIZE_EXPAND_FILL
	bench.escape_pressed.connect(func() -> void:
		if popped:
			set_popped(false))
	v.add_child(bench)
	if get_parent() is Control:
		(get_parent() as Control).resized.connect(place)
	_apply()


func _hbtn(icon_id: String, fallback: String, tip: String, cb: Callable) -> Button:
	var b := Button.new()
	b.theme_type_variation = "SmallButton"
	var tex: Texture2D = Ribbon.icon(icon_id) if icon_id != "" else null
	b.icon = tex
	b.text = "" if tex else fallback
	b.expand_icon = true
	b.tooltip_text = tip
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(24, 22)
	b.pressed.connect(cb)
	header.add_child(b)
	return b


func _read(key: String, fallback: String) -> String:
	if main and main.has_method("_load_setting"):
		return String(main.call("_load_setting", key, fallback))
	return fallback


func _write(key: String, value: String) -> void:
	if main and main.has_method("_save_setting"):
		main.call("_save_setting", key, value)


func cycle_size() -> void:
	set_size_mode("medium" if size_mode == "small" else "small")


## Preset size (Settings reset uses "small"); also puts the window back in the top-right corner.
func set_size_mode(m: String, persist := true) -> void:
	size_mode = m if SIZES.has(m) else "small"
	view_wh = SIZES[size_mode]
	offset = Vector2(MARGIN, MARGIN)
	if persist:
		_write("bench_preview_size", size_mode)
		_save_geometry()
	_apply()


## Anchored: the window stays put (no header drag, no border resize).
func set_locked(on: bool, persist := true) -> void:
	locked = on
	_drag = ""
	if persist:
		_write("bench_preview_locked", "true" if on else "false")
	_apply()


## Free size of the 3D view (clamped), as a border drag sets it.
func set_view_size(v: Vector2, persist := true) -> void:
	view_wh = v.max(MIN_VIEW)
	if persist:
		_save_geometry()
	_apply()


func _save_geometry() -> void:
	_write("bench_preview_wh", "%d,%d" % [roundi(view_wh.x), roundi(view_wh.y)])
	_write("bench_preview_pos", "%d,%d" % [roundi(offset.x), roundi(offset.y)])


## Which border band `p` (local) is in: "" or flags from "l", "r", "t", "b".
func edge_at(p: Vector2) -> String:
	if popped or collapsed or locked:
		return ""
	var e := ""
	if p.x <= EDGE:
		e += "l"
	elif p.x >= size.x - EDGE:
		e += "r"
	if p.y <= EDGE:
		e += "t"
	elif p.y >= size.y - EDGE:
		e += "b"
	return e


func _cursor_for(e: String) -> CursorShape:
	match e:
		"l", "r":
			return Control.CURSOR_HSIZE
		"t", "b":
			return Control.CURSOR_VSIZE
		"lt", "rb":
			return Control.CURSOR_FDIAGSIZE
		"rt", "lb":
			return Control.CURSOR_BDIAGSIZE
	return Control.CURSOR_ARROW


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
		var mb := event as InputEventMouseButton
		if mb.pressed:
			var e := edge_at(mb.position)
			if e == "" and (popped or locked):
				return
			_drag = e if e != "" else "move"
			_drag_from = mb.global_position
			_drag_rect = Rect2(position, size)
			_drag_chrome = size - view_wh
			accept_event()
		elif _drag != "":
			_drag = ""
			_save_geometry()
			accept_event()
	elif event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		if _drag == "":
			mouse_default_cursor_shape = _cursor_for(edge_at(mm.position))
			return
		_drag_to(mm.global_position - _drag_from)
		accept_event()


## Applies a move or border drag of `d` px from where it started.
func _drag_to(d: Vector2) -> void:
	var p := get_parent() as Control
	if p == null:
		return
	var r := _drag_rect
	if _drag == "move":
		r.position += d
		if main and main.has_method("snap_targets"):  # stick to floating panels
			var lo := p.get_global_rect().position
			r.position = PanelMover.stick_rect(Rect2(r.position + lo, r.size), main.call("snap_targets", self)).position - lo
	else:
		var chrome := _drag_chrome  # header and margins stay the same
		var lo := chrome + MIN_VIEW
		var hi := p.size - Vector2(4, 4)
		if "l" in _drag:
			var nx := clampf(r.position.x + d.x, 0.0, r.end.x - lo.x)
			r.size.x = r.end.x - nx
			r.position.x = nx
		if "r" in _drag:
			r.size.x = clampf(r.size.x + d.x, lo.x, hi.x - r.position.x)
		if "t" in _drag:
			var ny := clampf(r.position.y + d.y, 0.0, r.end.y - lo.y)
			r.size.y = r.end.y - ny
			r.position.y = ny
		if "b" in _drag:
			r.size.y = clampf(r.size.y + d.y, lo.y, hi.y - r.position.y)
		view_wh = (r.size - chrome).max(MIN_VIEW)
	offset = Vector2(p.size.x - r.end.x, r.position.y)
	_apply()


func set_collapsed(on: bool, persist := true) -> void:
	collapsed = on
	if on:
		popped = false
	if persist:
		_write("bench_preview_collapsed", "true" if on else "false")
	_apply()


## Temporarily blow the preview up over most of the canvas (not saved).
func set_popped(on: bool) -> void:
	popped = on
	if on:
		collapsed = false
	_apply()


func view_size() -> Vector2:
	if popped and get_parent() is Control:
		var ps := (get_parent() as Control).size
		return Vector2(maxf(320.0, ps.x * POP_FRACTION), maxf(220.0, ps.y * POP_FRACTION))
	return view_wh


func _apply() -> void:
	if bench == null:
		return
	bench.visible = not collapsed
	bench.custom_minimum_size = view_size()
	bench.set_compact(not popped)
	pop_button.set_pressed_no_signal(popped)
	pop_button.tooltip_text = "Dock the preview again (Esc)" if popped else "Pop the preview larger (again or Esc to dock it)"
	var ic: Texture2D = Ribbon.icon("minimize" if popped else "maximize")
	pop_button.icon = ic
	pop_button.text = "" if ic else ("Dock" if popped else "Larger")
	lock_button.set_pressed_no_signal(locked)
	lock_button.tooltip_text = "Anchored: click to unlock moving and resizing" if locked else "Anchor: lock the preview where it is"
	title_label.mouse_default_cursor_shape = Control.CURSOR_ARROW if locked else Control.CURSOR_MOVE
	var cc: Texture2D = Ribbon.icon("chevron_down" if collapsed else "chevron_up")
	collapse_button.icon = cc
	collapse_button.text = "" if cc else ("+" if collapsed else "-")
	collapse_button.tooltip_text = "Show the preview" if collapsed else "Collapse the preview to its header"
	title_label.custom_minimum_size.x = 120.0 if collapsed else 0.0
	size = Vector2.ZERO
	reset_size()
	place()
	if not collapsed:
		bench.request_render()


## Keeps the window where it was put, measured from the parent's top-right corner (so it
## follows window resizes), and always fully on the canvas. Popped: back in the corner.
func place() -> void:
	var p := get_parent() as Control
	if p == null:
		return
	size = get_combined_minimum_size()
	var off := Vector2(MARGIN, MARGIN) if popped else offset
	var x := clampf(p.size.x - size.x - off.x, 0.0, maxf(0.0, p.size.x - size.x))
	var y := clampf(off.y, 0.0, maxf(0.0, p.size.y - size.y))
	position = Vector2(x, y)


func is_docked_top_right() -> bool:
	var p := get_parent() as Control
	return p != null and absf(position.x + size.x - (p.size.x - MARGIN)) < 1.5 and absf(position.y - MARGIN) < 1.5


func close() -> void:
	closed.emit()
	queue_free()
