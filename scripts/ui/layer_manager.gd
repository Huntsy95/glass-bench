class_name LayerManager
extends PopupPanel
## Compact layer flyout (wrench in the ribbon, the LAYER / LA command with no name, or
## main.open_layer_manager()). One row per layer: drag grip, current, visible, locked, color,
## name (Enter renames), line weight, line type, Cut, delete. Footer: add, move selection
## here, and Reset to defaults (asks first; undoable; also the RESETLAYERS command).

const WEIGHT_NAMES := ["Hairline", "1/8 in", "3/16 in", "7/32 in", "1/4 in", "3/8 in"]
const LINETYPE_NAMES := ["Solid", "Dashed", "Dotted", "Center"]
const WIDTH := 540

var main: Node
var canvas: DesignCanvas
var rows_box: VBoxContainer
var confirm: ConfirmationDialog
var rows: Array[Control] = []
var _drop_line: ColorRect
var _drag_from := -1
var _drag_to := -1
var _dirty := false


func _init() -> void:
	name = "LayerManager"
	wrap_controls = true


func setup(p_main: Node) -> void:
	main = p_main
	canvas = main.canvas
	_build()
	canvas.layer_list_changed.connect(_queue_rebuild)
	canvas.layers_changed.connect(_queue_rebuild)
	rebuild()


func _build() -> void:
	var outer := VBoxContainer.new()
	outer.add_theme_constant_override("separation", 6)
	outer.custom_minimum_size.x = WIDTH
	add_child(outer)
	var head := HBoxContainer.new()
	outer.add_child(head)
	var title := Label.new()
	title.text = "Layers"
	title.add_theme_font_size_override("font_size", 16)
	head.add_child(title)
	var hint := Label.new()
	hint.theme_type_variation = "DimLabel"
	hint.add_theme_font_size_override("font_size", 11)
	hint.text = "  drag ⠿ to reorder · click ● for current · Enter renames"
	hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(hint)
	var close := Button.new()
	close.text = "✕"
	close.flat = true
	close.focus_mode = Control.FOCUS_NONE
	close.tooltip_text = "Close (Esc)"
	close.pressed.connect(hide)
	head.add_child(close)
	rows_box = VBoxContainer.new()
	rows_box.name = "Rows"
	rows_box.add_theme_constant_override("separation", 3)
	outer.add_child(rows_box)
	_drop_line = ColorRect.new()
	_drop_line.color = Color("f2b84b")
	_drop_line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_drop_line.top_level = true
	_drop_line.visible = false
	outer.add_child(_drop_line)
	outer.add_child(HSeparator.new())
	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", 6)
	outer.add_child(foot)
	var add_b := _small("+ Add layer", "Add a layer and make it current")
	add_b.name = "AddLayer"
	add_b.icon = Ribbon.icon("expand_plus")
	add_b.text = "Add layer" if add_b.icon else "+ Add layer"
	add_b.pressed.connect(add_layer)
	foot.add_child(add_b)
	var mv := _small("Move selection here", "Put the selected shapes on the current layer")
	mv.name = "MoveHere"
	mv.pressed.connect(func() -> void: canvas.move_selection_to_layer(canvas.project.current_layer))
	foot.add_child(mv)
	var gap := Control.new()
	gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	foot.add_child(gap)
	var rst := _small("Reset to defaults", "Restore the default layers and their colors, weights and line types, plus the display colors and widths (undoable)")
	rst.name = "ResetLayers"
	rst.pressed.connect(ask_reset)
	foot.add_child(rst)
	confirm = ConfirmationDialog.new()
	confirm.name = "ResetConfirm"
	confirm.title = "Reset layers"
	confirm.dialog_text = "Reset every layer to the default set (colors, weights, line types, shown and unlocked)\nand the canvas display colors and widths?\nShapes keep their layers. Ctrl+Z undoes it."
	confirm.ok_button_text = "Reset"
	confirm.confirmed.connect(func() -> void: main.reset_layers_to_defaults())
	add_child(confirm)


func _small(t: String, tip: String) -> Button:
	var b := Button.new()
	b.text = t
	b.theme_type_variation = "SmallButton"
	b.tooltip_text = tip
	b.focus_mode = Control.FOCUS_NONE
	return b


func _icon_toggle(icon_on: String, icon_off: String, glyph: String, tip: String, on: bool, cb: Callable) -> Button:
	var b := Button.new()
	b.toggle_mode = true
	b.button_pressed = on
	b.theme_type_variation = "IconButton"
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(26, 26)
	b.tooltip_text = tip
	var t_on := Ribbon.icon(icon_on)
	var t_off := Ribbon.icon(icon_off)
	var face := func(v: bool) -> void:
		b.icon = t_on if v else t_off
		b.text = "" if b.icon else (glyph if v else "·")
	face.call(on)
	b.toggled.connect(func(v: bool) -> void:
		face.call(v)
		cb.call(v))
	return b


func add_layer() -> int:
	var n := canvas.project.layers.size() + 1
	var lname := "Layer %d" % n
	while canvas.project.find_layer(lname) >= 0:
		n += 1
		lname = "Layer %d" % n
	return canvas.add_layer(lname)


func ask_reset() -> void:
	confirm.popup_centered()


func _queue_rebuild() -> void:
	if _dirty:
		return
	_dirty = true
	(func() -> void:
		_dirty = false
		if is_instance_valid(self) and visible:
			rebuild()).call_deferred()


func rebuild() -> void:
	for c in rows_box.get_children():
		rows_box.remove_child(c)
		c.queue_free()
	rows.clear()
	var pr := canvas.project
	for i in pr.layers.size():
		var r := _row(i, pr.layers[i], i == pr.current_layer)
		rows_box.add_child(r)
		rows.append(r)
	reset_size()


func _row(i: int, l: Dictionary, current: bool) -> Control:
	var panel := PanelContainer.new()
	panel.name = "Row%d" % i
	if current:
		panel.theme_type_variation = "Card"
	var r := HBoxContainer.new()
	r.add_theme_constant_override("separation", 4)
	panel.add_child(r)
	var grip := Label.new()
	grip.name = "Grip"
	grip.text = "⠿"
	grip.mouse_filter = Control.MOUSE_FILTER_STOP
	grip.mouse_default_cursor_shape = Control.CURSOR_MOVE
	grip.tooltip_text = "Drag to reorder"
	grip.custom_minimum_size = Vector2(14, 0)
	grip.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	grip.gui_input.connect(func(e: InputEvent) -> void: _grip_input(i, e))
	r.add_child(grip)
	var cur := Button.new()
	cur.name = "Current"
	cur.text = "●" if current else "○"
	cur.flat = true
	cur.focus_mode = Control.FOCUS_NONE
	cur.tooltip_text = "Current layer: new shapes go here" if current else "Make current"
	cur.pressed.connect(func() -> void:
		canvas.set_current_layer(i)
		if main.has_method("_refresh_layer_label"):
			main.call("_refresh_layer_label"))
	r.add_child(cur)
	var vis := _icon_toggle("eye", "eye_off", "V", "Visible", bool(l.visible), func(on: bool) -> void: canvas.set_layer_prop(i, "visible", on))
	vis.name = "Visible"
	r.add_child(vis)
	var lock := _icon_toggle("lock", "unlock", "L", "Locked: drawn but not pickable", bool(l.locked), func(on: bool) -> void: canvas.set_layer_prop(i, "locked", on))
	lock.name = "Locked"
	r.add_child(lock)
	var cp := ColorPickerButton.new()
	cp.name = "Color"
	cp.custom_minimum_size = Vector2(26, 22)
	cp.edit_alpha = false
	cp.color = canvas.layer_color(i)
	cp.focus_mode = Control.FOCUS_NONE
	cp.tooltip_text = "Layer color"
	cp.color_changed.connect(func(c: Color) -> void: canvas.set_layer_prop(i, "color", c))
	r.add_child(cp)
	var ed := LineEdit.new()
	ed.name = "Name"
	ed.text = String(l.name)
	ed.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ed.custom_minimum_size.x = 110
	ed.add_theme_font_size_override("font_size", 13)
	ed.tooltip_text = "Layer name (Enter to rename)"
	ed.select_all_on_focus = true
	var commit := func(_t: String = "") -> void:
		if i < canvas.project.layers.size() and ed.text != String(canvas.project.layers[i].name):
			if not canvas.rename_layer(i, ed.text):
				ed.text = String(canvas.project.layers[i].name)
	ed.text_submitted.connect(func(t: String) -> void:
		commit.call(t)
		ed.release_focus())
	ed.focus_exited.connect(commit)
	r.add_child(ed)
	var wo := OptionButton.new()
	wo.name = "Weight"
	for k in WEIGHT_NAMES.size():
		wo.add_item(WEIGHT_NAMES[k])
	var best := 0
	for k in ProjectData.WEIGHTS.size():
		if absf(ProjectData.WEIGHTS[k] - float(l.weight)) < absf(ProjectData.WEIGHTS[best] - float(l.weight)):
			best = k
	wo.select(best)
	wo.theme_type_variation = "SmallOption"
	wo.focus_mode = Control.FOCUS_NONE
	wo.custom_minimum_size.x = 84
	wo.tooltip_text = "Line weight"
	wo.item_selected.connect(func(k: int) -> void: canvas.set_layer_prop(i, "weight", ProjectData.WEIGHTS[k]))
	r.add_child(wo)
	var lo := OptionButton.new()
	lo.name = "Linetype"
	for t in LINETYPE_NAMES:
		lo.add_item(t)
	lo.select(maxi(0, ProjectData.LINETYPES.find(l.linetype)))
	lo.theme_type_variation = "SmallOption"
	lo.focus_mode = Control.FOCUS_NONE
	lo.custom_minimum_size.x = 76
	lo.tooltip_text = "Line type"
	lo.item_selected.connect(func(k: int) -> void: canvas.set_layer_prop(i, "linetype", ProjectData.LINETYPES[k]))
	r.add_child(lo)
	var cut := Button.new()
	cut.name = "Cuts"
	cut.text = "Cut"
	cut.toggle_mode = true
	cut.button_pressed = bool(l.cuts)
	cut.theme_type_variation = "StatusToggle"
	cut.focus_mode = Control.FOCUS_NONE
	cut.tooltip_text = "On: glass cut lines that form pieces. Off: reference only"
	cut.toggled.connect(func(on: bool) -> void: canvas.set_layer_prop(i, "cuts", on))
	r.add_child(cut)
	var del := Button.new()
	del.name = "Delete"
	del.theme_type_variation = "IconButton"
	del.icon = Ribbon.icon("trash")
	del.text = "" if del.icon else "✕"
	del.custom_minimum_size = Vector2(26, 26)
	del.focus_mode = Control.FOCUS_NONE
	del.tooltip_text = "Delete layer (its shapes move to the top layer; Ctrl+Z undoes)"
	del.disabled = canvas.project.layers.size() <= 1
	del.pressed.connect(func() -> void: canvas.delete_layer(i))
	r.add_child(del)
	return panel


# ---------- drag to reorder ----------

func _grip_input(i: int, e: InputEvent) -> void:
	var mb := e as InputEventMouseButton
	if mb and mb.button_index == MOUSE_BUTTON_LEFT:
		if mb.pressed:
			_drag_from = i
			_drag_to = i
		elif _drag_from >= 0:
			var f := _drag_from
			var t := _drag_to
			_drag_from = -1
			_drop_line.visible = false
			move_layer(f, t)
		return
	var mm := e as InputEventMouseMotion
	if mm and _drag_from >= 0:
		_drag_to = slot_at(mm.global_position.y)
		_show_drop_line()


## Row index the pointer is over (by screen Y), clamped to the list.
func slot_at(global_y: float) -> int:
	for k in rows.size():
		var rr := rows[k].get_global_rect()
		if global_y < rr.end.y:
			return k
	return maxi(0, rows.size() - 1)


func _show_drop_line() -> void:
	if _drag_to < 0 or _drag_to >= rows.size() or _drag_to == _drag_from:
		_drop_line.visible = false
		return
	var rr := rows[_drag_to].get_global_rect()
	var y := rr.position.y - 2.0 if _drag_to < _drag_from else rr.end.y
	_drop_line.global_position = Vector2(rr.position.x, y)
	_drop_line.size = Vector2(rr.size.x, 2)
	_drop_line.visible = true


func move_layer(from: int, to: int) -> bool:
	return canvas.move_layer(from, to)


func row_count() -> int:
	return rows.size()
