class_name BenchPreview
extends PanelContainer
## Docked 3D preview window: a small Workspace3D (preview mode) in the canvas's top-right
## corner, like the program monitor of a video editor. It follows the design live (every
## shape / glass / size change). Inside it: left drag orbits, right or Shift drag pans, the
## wheel zooms and a double-click fits. Glass is drawn see-through.
## Header: size (Small / Medium), Larger (pop the view up to most of the canvas until clicked
## again or Esc), collapse to the header, close. Opened and closed with BENCH3D / 3D / the
## ribbon's 3D bench button (main.toggle_bench3d). Remembered in user://settings.cfg:
## bench_preview (shown), bench_preview_size, bench_preview_collapsed.

signal closed

const SIZES := {"small": Vector2(300, 200), "medium": Vector2(440, 290)}
const SIZE_NAMES := {"small": "S", "medium": "M"}
const MARGIN := 10.0
const POP_FRACTION := 0.74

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


func setup(m: Node, c: Node) -> void:
	main = m
	canvas = c
	size_mode = _read("bench_preview_size", "small")
	if not SIZES.has(size_mode):
		size_mode = "small"
	collapsed = _read("bench_preview_collapsed", "false") == "true"


func _ready() -> void:
	name = "BenchPreview"
	theme_type_variation = "Card"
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
	size_button = _hbtn("", "", "Preview size: small or medium", cycle_size)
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


func set_size_mode(m: String, persist := true) -> void:
	size_mode = m if SIZES.has(m) else "small"
	if persist:
		_write("bench_preview_size", size_mode)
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
	return SIZES[size_mode]


func _apply() -> void:
	if bench == null:
		return
	bench.visible = not collapsed
	bench.custom_minimum_size = view_size()
	bench.set_compact(not popped)
	size_button.text = SIZE_NAMES[size_mode]
	size_button.visible = not popped
	pop_button.set_pressed_no_signal(popped)
	pop_button.tooltip_text = "Dock the preview again (Esc)" if popped else "Pop the preview larger (again or Esc to dock it)"
	var ic: Texture2D = Ribbon.icon("minimize" if popped else "maximize")
	pop_button.icon = ic
	pop_button.text = "" if ic else ("Dock" if popped else "Larger")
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


## Keeps the window in the parent's top-right corner.
func place() -> void:
	var p := get_parent() as Control
	if p == null:
		return
	size = get_combined_minimum_size()
	position = Vector2(p.size.x - size.x - MARGIN, MARGIN)


func is_docked_top_right() -> bool:
	var p := get_parent() as Control
	return p != null and absf(position.x + size.x - (p.size.x - MARGIN)) < 1.5 and absf(position.y - MARGIN) < 1.5


func close() -> void:
	closed.emit()
	queue_free()
