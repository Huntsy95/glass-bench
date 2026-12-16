extends Control
## Builds the app window: step bar, tool rack, design canvas and side panel.

const ACCENT := Color("f2b84b")
const INK := Color("0e1117")
const PANEL := Color("2b3242")
const PANEL_DARK := Color("1f2430")
const BUTTON := Color("3a4357")
const BUTTON_HOVER := Color("46506a")
const TEXT := Color("eef1f6")
const TEXT_DIM := Color("a9b3c4")
const FONT_PATH := "res://assets/fonts/PixelifySans-Medium.ttf"

const STEPS := ["Design", "Glass", "Pattern", "Cut", "Grind", "Foil", "Solder", "Finish"]
const DRAW_TOOLS := [
	["select", "Cutter", "V"], ["line", "Line", "L"], ["arc", "Arc", "A"],
	["circle", "Circle", "C"], ["box", "Box", "B"],
]
const LATER_TOOLS := [
	["Spline", "S"], ["Trim", "T"], ["Mirror", "M"], ["Array", "R"],
	["Polar array", "P"], ["Offset", "O"], ["Fillet", "F"],
]

var canvas: DesignCanvas
var status: Label
var shape_count: Label
var grid_option: OptionButton
var step_option: OptionButton
var width_spin: SpinBox
var height_spin: SpinBox
var name_edit: LineEdit
var tool_buttons := {}
var current_path := ""
var library: Array[Dictionary] = []
var pixel_font: Font


func _ready() -> void:
	if ResourceLoader.exists(FONT_PATH):
		pixel_font = load(FONT_PATH)
	theme = _build_theme()
	library = GlassLibrary.load_all()
	_build_ui()
	canvas.status_changed.connect(func(t: String) -> void: status.text = t)
	canvas.shapes_changed.connect(_refresh_counts)
	canvas.set_tool("select")
	tool_buttons["select"].button_pressed = true
	_setup_cursors()
	_refresh_counts()
	await get_tree().process_frame
	canvas.reset_view()


# ---------- theme ----------

func _box(bg: Color, border := INK, width := 3, shadow := 0) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(width)
	sb.set_content_margin_all(8)
	if shadow > 0:
		sb.shadow_color = INK
		sb.shadow_size = 1
		sb.shadow_offset = Vector2(shadow, shadow)
	return sb


func _build_theme() -> Theme:
	var t := Theme.new()
	t.default_font_size = 15
	if pixel_font:
		t.default_font = pixel_font
	t.set_stylebox("panel", "PanelContainer", _box(PANEL, INK, 3, 4))
	t.set_stylebox("normal", "Button", _box(BUTTON, INK, 3, 3))
	t.set_stylebox("hover", "Button", _box(BUTTON_HOVER, INK, 3, 3))
	t.set_stylebox("pressed", "Button", _box(ACCENT, INK, 3, 1))
	t.set_stylebox("hover_pressed", "Button", _box(ACCENT, INK, 3, 1))
	t.set_stylebox("disabled", "Button", _box(PANEL_DARK, Color("3a4357"), 2))
	t.set_stylebox("focus", "Button", _box(Color(0, 0, 0, 0), ACCENT, 2))
	t.set_color("font_color", "Button", TEXT)
	t.set_color("font_hover_color", "Button", TEXT)
	t.set_color("font_pressed_color", "Button", INK)
	t.set_color("font_hover_pressed_color", "Button", INK)
	t.set_color("font_disabled_color", "Button", Color("6b7385"))
	t.set_color("font_color", "Label", TEXT)
	for type in ["LineEdit", "SpinBox", "OptionButton"]:
		t.set_stylebox("normal", type, _box(PANEL_DARK, INK, 2))
	t.set_stylebox("normal", "OptionButton", _box(BUTTON, INK, 3, 2))
	t.set_stylebox("hover", "OptionButton", _box(BUTTON_HOVER, INK, 3, 2))
	t.set_stylebox("pressed", "OptionButton", _box(BUTTON_HOVER, INK, 3, 2))
	return t


# ---------- layout ----------

func _build_ui() -> void:
	var bg := ColorRect.new()
	bg.color = PANEL_DARK
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)

	var root := VBoxContainer.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.offset_left = 14
	root.offset_top = 12
	root.offset_right = -14
	root.offset_bottom = -10
	root.add_theme_constant_override("separation", 12)
	add_child(root)

	root.add_child(_header())
	root.add_child(_step_bar())

	var body := HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 14)
	root.add_child(body)
	body.add_child(_tool_rack())

	var canvas_frame := PanelContainer.new()
	canvas_frame.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	canvas_frame.add_theme_stylebox_override("panel", _box(Color("23262d"), INK, 3, 4))
	canvas = DesignCanvas.new()
	canvas.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	canvas.size_flags_vertical = Control.SIZE_EXPAND_FILL
	canvas_frame.add_child(canvas)
	body.add_child(canvas_frame)
	body.add_child(_side_panel())

	status = Label.new()
	status.add_theme_color_override("font_color", TEXT_DIM)
	root.add_child(status)


func _header() -> Control:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 12)
	var title := Label.new()
	title.text = "Glass Bench"
	title.add_theme_font_size_override("font_size", 28)
	h.add_child(title)
	var sub := Label.new()
	sub.text = "Design core preview"
	sub.add_theme_color_override("font_color", TEXT_DIM)
	h.add_child(sub)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(spacer)
	for item in [["New", _on_new], ["Open (Ctrl+O)", _on_open], ["Save (Ctrl+S)", _on_save]]:
		var b := Button.new()
		b.text = item[0]
		b.pressed.connect(item[1])
		h.add_child(b)
	return h


func _step_bar() -> Control:
	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 6)
	var group := ButtonGroup.new()
	for i in STEPS.size():
		var b := Button.new()
		b.text = "%d  %s" % [i + 1, STEPS[i]]
		b.toggle_mode = true
		b.button_group = group
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		if i == 0:
			b.button_pressed = true
		else:
			b.disabled = true
			b.tooltip_text = "Coming in a later build"
		bar.add_child(b)
	return bar


func _tool_rack() -> Control:
	var panel := PanelContainer.new()
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	panel.add_child(v)
	v.add_child(_small_label("Draw"))
	var group := ButtonGroup.new()
	for t in DRAW_TOOLS:
		var b := Button.new()
		b.text = "%s  %s" % [t[2], t[1]]
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.toggle_mode = true
		b.button_group = group
		b.custom_minimum_size = Vector2(128, 40)
		b.tooltip_text = "%s (%s)" % [t[1], t[2]]
		var id: String = t[0]
		b.pressed.connect(func() -> void: canvas.set_tool(id))
		tool_buttons[id] = b
		v.add_child(b)
	v.add_child(_small_label("Modify (next build)"))
	for t in LATER_TOOLS:
		var b := Button.new()
		b.text = "%s  %s" % [t[1], t[0]]
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.disabled = true
		b.custom_minimum_size = Vector2(128, 34)
		v.add_child(b)
	return panel


func _side_panel() -> Control:
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(290, 0)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	panel.add_child(v)

	var h := Label.new()
	h.text = "Design"
	h.add_theme_font_size_override("font_size", 22)
	v.add_child(h)

	v.add_child(_small_label("Project name"))
	name_edit = LineEdit.new()
	name_edit.text = "Untitled panel"
	name_edit.text_changed.connect(func(t: String) -> void: canvas.project.name = t)
	v.add_child(name_edit)

	v.add_child(_small_label("Panel size (in)"))
	var size_row := HBoxContainer.new()
	width_spin = _spin(8.0)
	height_spin = _spin(8.0)
	width_spin.value_changed.connect(func(x: float) -> void: canvas.project.width_in = x; canvas.queue_redraw())
	height_spin.value_changed.connect(func(y: float) -> void: canvas.project.height_in = y; canvas.queue_redraw())
	size_row.add_child(width_spin)
	var times := Label.new()
	times.text = "×"
	size_row.add_child(times)
	size_row.add_child(height_spin)
	v.add_child(size_row)

	v.add_child(_small_label("Grid (G cycles, Shift+G off)"))
	grid_option = OptionButton.new()
	for m in DesignCanvas.GRID_MODES:
		grid_option.add_item(m.capitalize())
	grid_option.select(1)
	grid_option.item_selected.connect(func(i: int) -> void: canvas.grid_mode = DesignCanvas.GRID_MODES[i]; canvas.queue_redraw())
	v.add_child(grid_option)

	v.add_child(_small_label("Grid step"))
	step_option = OptionButton.new()
	for s in ["1/8 in", "1/4 in", "1/2 in", "1 in"]:
		step_option.add_item(s)
	step_option.select(1)
	step_option.item_selected.connect(func(i: int) -> void: canvas.grid_step_in = [0.125, 0.25, 0.5, 1.0][i]; canvas.queue_redraw())
	v.add_child(step_option)

	var snap_box := CheckBox.new()
	snap_box.text = "Snapping on"
	snap_box.button_pressed = true
	snap_box.toggled.connect(func(on: bool) -> void: canvas.snap_enabled = on)
	v.add_child(snap_box)

	v.add_child(_small_label("Snap to"))
	var snap_grid := GridContainer.new()
	snap_grid.columns = 2
	for kind in DesignCanvas.SNAP_KINDS:
		var cb := CheckBox.new()
		cb.text = kind.capitalize()
		cb.button_pressed = true
		var k: String = kind
		cb.toggled.connect(func(on: bool) -> void: canvas.snaps[k] = on)
		snap_grid.add_child(cb)
	v.add_child(snap_grid)

	var axes_box := CheckBox.new()
	axes_box.text = "Origin and axes (X)"
	axes_box.button_pressed = true
	axes_box.toggled.connect(func(on: bool) -> void: canvas.show_axes = on; canvas.queue_redraw())
	v.add_child(axes_box)

	shape_count = Label.new()
	shape_count.add_theme_color_override("font_color", TEXT_DIM)
	v.add_child(shape_count)

	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(spacer)

	var keys := Label.new()
	keys.add_theme_color_override("font_color", TEXT_DIM)
	keys.add_theme_font_size_override("font_size", 13)
	keys.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	keys.text = "Wheel zooms. Middle or right drag pans. Home fits the panel. Esc returns to the cutter. Shift or Ctrl click adds to a selection, drag on empty paper to box select, Ctrl+A selects all. Ctrl+Z undo, Ctrl+Y redo. Delete removes."
	v.add_child(keys)
	return panel


func _small_label(t: String) -> Label:
	var l := Label.new()
	l.text = t
	l.add_theme_color_override("font_color", TEXT_DIM)
	l.add_theme_font_size_override("font_size", 13)
	return l


func _spin(val: float) -> SpinBox:
	var s := SpinBox.new()
	s.min_value = 1.0
	s.max_value = 96.0
	s.step = 0.125
	s.value = val
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return s


func _refresh_counts() -> void:
	shape_count.text = "%d shapes drawn · %d glass sheets in library" % [canvas.project.shapes.size(), library.size()]


func _sync_fields() -> void:
	name_edit.text = canvas.project.name
	width_spin.set_value_no_signal(canvas.project.width_in)
	height_spin.set_value_no_signal(canvas.project.height_in)


func _setup_cursors() -> void:
	# The glass cutter is the default pointer; it lights up over things you can edit.
	for pair in [["res://assets/cursors/cutter.svg", Input.CURSOR_ARROW], ["res://assets/cursors/cutter_hover.svg", Input.CURSOR_POINTING_HAND]]:
		if ResourceLoader.exists(pair[0]):
			Input.set_custom_mouse_cursor(load(pair[0]), pair[1], Vector2(6, 6))


# ---------- hotkeys ----------

func _unhandled_key_input(event: InputEvent) -> void:
	var k := event as InputEventKey
	if k == null or not k.pressed or k.echo:
		return
	if get_viewport().gui_get_focus_owner() is LineEdit:
		return
	var handled := true
	if k.ctrl_pressed:
		match k.keycode:
			KEY_A: canvas.select_all()
			KEY_Z: canvas.undo()
			KEY_Y: canvas.redo()
			KEY_S: _on_save()
			KEY_O: _on_open()
			_: handled = false
	else:
		match k.keycode:
			KEY_V: _pick_tool("select")
			KEY_L: _pick_tool("line")
			KEY_A: _pick_tool("arc")
			KEY_C: _pick_tool("circle")
			KEY_B: _pick_tool("box")
			KEY_G:
				if k.shift_pressed:
					canvas.grid_mode = "off"
					canvas.queue_redraw()
				else:
					canvas.cycle_grid()
				grid_option.select(DesignCanvas.GRID_MODES.find(canvas.grid_mode))
			KEY_X:
				canvas.show_axes = not canvas.show_axes
				canvas.queue_redraw()
			KEY_HOME: canvas.reset_view()
			KEY_ESCAPE:
				canvas.cancel()
				tool_buttons[canvas.tool].button_pressed = true
			KEY_DELETE, KEY_BACKSPACE: canvas.delete_selected()
			_: handled = false
	if handled:
		get_viewport().set_input_as_handled()


func _pick_tool(id: String) -> void:
	canvas.set_tool(id)
	if tool_buttons.has(id):
		tool_buttons[id].button_pressed = true


# ---------- files ----------

func _dialog(mode: FileDialog.FileMode) -> FileDialog:
	var d := FileDialog.new()
	d.file_mode = mode
	d.access = FileDialog.ACCESS_FILESYSTEM
	d.filters = PackedStringArray(["*.%s ; Glass Bench project" % ProjectData.EXTENSION])
	d.use_native_dialog = true
	add_child(d)
	d.popup_centered_ratio(0.6)
	return d


func _on_new() -> void:
	current_path = ""
	canvas.load_project(ProjectData.new())
	_sync_fields()
	status.text = "New panel."


func _on_open() -> void:
	var d := _dialog(FileDialog.FILE_MODE_OPEN_FILE)
	d.file_selected.connect(func(path: String) -> void:
		var p := ProjectData.load_from(path)
		if p == null:
			status.text = "Could not open %s" % path
		else:
			current_path = path
			canvas.load_project(p)
			_sync_fields()
			status.text = "Opened %s" % path.get_file()
		d.queue_free())


func _on_save() -> void:
	if current_path != "":
		_write(current_path)
		return
	var d := _dialog(FileDialog.FILE_MODE_SAVE_FILE)
	d.current_file = canvas.project.name.to_snake_case() + "." + ProjectData.EXTENSION
	d.file_selected.connect(func(path: String) -> void:
		if not path.ends_with("." + ProjectData.EXTENSION):
			path += "." + ProjectData.EXTENSION
		current_path = path
		_write(path)
		d.queue_free())


func _write(path: String) -> void:
	var err := canvas.project.save_to(path)
	status.text = "Saved %s" % path.get_file() if err == OK else "Save failed (error %d)" % err
