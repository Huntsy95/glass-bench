class_name TitleSettings
extends Control
## The title screen's Settings: the same SettingsPanel (same controls, same logic, same
## user://settings.cfg), shown as a sheet in the title screen's style instead of the canvas
## gear popover. A SettingsPanel is built for main and its content is moved in here
## (SettingsPanel.take_content); only the look is new: a dimmed backdrop, a stained glass
## header strip, chunky ink-edged cards. A "Title screen" card on top holds the title animation
## switcher. Opens with a short rise and fade (none with reduce motion); Esc or Back closes.

signal closed_sheet

const SHEET_W := 480.0
const JEWELS := [Color("c8323c"), Color("2f5fc4"), Color("e7a52f"), Color("2f9a62"), Color("7a4cc0"), Color("d8607a")]

var title: Node  ## the TitleScreen
var main: Node
var panel: SettingsPanel  ## the logic, shared with the canvas gear
var sheet: PanelContainer
var strip: Control
var body: VBoxContainer
var back_button: Button
var logo_buttons := {}  ## variant -> Button
var open := false
var _tween: Tween
var _theme_res := Theme.new()
var _cols := {}


func setup(t: Node, m: Node) -> void:
	title = t
	main = m


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	theme = _theme_res
	_build()
	resized.connect(_layout)


func _build() -> void:
	sheet = PanelContainer.new()
	sheet.name = "Sheet"
	add_child(sheet)
	sheet.resized.connect(func() -> void: _fix_size.call_deferred())
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	sheet.add_child(v)
	strip = Control.new()
	strip.name = "GlassStrip"
	strip.custom_minimum_size = Vector2(0, 22)
	strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	strip.draw.connect(_draw_strip)
	v.add_child(strip)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 8)
	v.add_child(head)
	var h := Label.new()
	h.name = "Heading"
	h.text = "Settings"
	h.add_theme_font_size_override("font_size", 28)
	h.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(h)
	back_button = Button.new()
	back_button.name = "Back"
	back_button.text = "Back"
	back_button.focus_mode = Control.FOCUS_NONE
	back_button.custom_minimum_size = Vector2(96, 38)
	back_button.add_theme_font_size_override("font_size", 16)
	back_button.tooltip_text = "Back to the title (Esc)"
	back_button.pressed.connect(close)
	head.add_child(back_button)
	var sub := Label.new()
	sub.name = "Sub"
	sub.text = "The same settings as the gear on the bench. Changes save at once."
	sub.add_theme_font_size_override("font_size", 12)
	sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(sub)

	panel = SettingsPanel.new()
	panel.name = "TitleSettingsLogic"
	panel.setup(main)
	panel.dismissed.connect(func() -> void:
		close()
		if title and title.has_method("close"):
			title.call("close"))  # Help buttons start the tour / glossary: leave the title
	var scroll := panel.take_content()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.custom_minimum_size = Vector2(SHEET_W - 40.0, 0)
	v.add_child(scroll)
	body = panel._content as VBoxContainer
	body.add_theme_constant_override("separation", 10)
	body.add_child(_title_card())
	body.move_child(body.get_child(body.get_child_count() - 1), 0)
	refresh_theme()


## "Title screen" card: which title animation plays at launch.
func _title_card() -> Control:
	var pc := PanelContainer.new()
	pc.name = "TitleCard"
	pc.theme_type_variation = "Card"
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 4)
	pc.add_child(v)
	var h := Label.new()
	h.text = "Title screen"
	h.theme_type_variation = "DimLabel"
	h.add_theme_font_size_override("font_size", 15)
	v.add_child(h)
	var row := HBoxContainer.new()
	row.name = "LogoSwitcher"
	row.add_theme_constant_override("separation", 4)
	v.add_child(row)
	var grp := ButtonGroup.new()
	var cur: String = title.call("logo_variant") if title else TitleLogo.DEFAULT
	for id in TitleLogo.VARIANTS:
		var b := Button.new()
		b.theme_type_variation = "SmallButton"
		b.text = TitleLogo.VARIANT_NAMES[id]
		b.toggle_mode = true
		b.button_group = grp
		b.focus_mode = Control.FOCUS_NONE
		b.tooltip_text = "Title animation: %s" % TitleLogo.VARIANT_NAMES[id]
		b.button_pressed = id == cur
		b.pressed.connect(func() -> void:
			if title:
				title.call("set_logo", id))
		row.add_child(b)
		logo_buttons[id] = b
	return pc


func sync_logo(id: String) -> void:
	if logo_buttons.has(id):
		(logo_buttons[id] as Button).set_pressed_no_signal(true)


func _col(key: String, fb: Color) -> Color:
	return _cols.get(key, fb)


## Re-skins the sheet from the current theme (title colors: panel_dark, panel, ink, accent).
func refresh_theme() -> void:
	var t: Dictionary = title.call("_theme_dict", title.call("current_theme")) if title else {}
	_cols = t
	var ink := _col("ink", Color("0e1117"))
	var panel_c := _col("panel", Color("2b3242"))
	var dark := _col("panel_dark", Color("1f2430"))
	var accent := _col("accent", Color("f2b84b"))
	var sb := StyleBoxFlat.new()
	sb.bg_color = dark
	sb.border_color = ink
	sb.set_border_width_all(5)
	sb.set_corner_radius_all(8)
	sb.shadow_color = Color(0, 0, 0, 0.45)
	sb.shadow_offset = Vector2(0, 8)
	sb.shadow_size = 2
	sb.content_margin_left = 18
	sb.content_margin_right = 18
	sb.content_margin_top = 10
	sb.content_margin_bottom = 16
	sheet.add_theme_stylebox_override("panel", sb)
	# Cards: panel color with a chunky ink edge and an accent came along the top.
	var card := StyleBoxFlat.new()
	card.bg_color = panel_c
	card.border_color = ink
	card.set_border_width_all(3)
	card.border_width_top = 5
	card.set_corner_radius_all(5)
	card.shadow_color = Color(0, 0, 0, 0.3)
	card.shadow_offset = Vector2(0, 3)
	card.shadow_size = 1
	card.content_margin_left = 12
	card.content_margin_right = 12
	card.content_margin_top = 8
	card.content_margin_bottom = 10
	_theme_res.set_type_variation("Card", "PanelContainer")
	_theme_res.set_stylebox("panel", "Card", card)
	_theme_res.set_type_variation("DimLabel", "Label")
	_theme_res.set_color("font_color", "DimLabel", accent.lerp(Color.WHITE, 0.25))
	var hb := StyleBoxFlat.new()
	hb.bg_color = accent
	hb.border_color = ink
	hb.set_border_width_all(3)
	hb.set_corner_radius_all(6)
	back_button.add_theme_stylebox_override("normal", hb)
	var hh := hb.duplicate() as StyleBoxFlat
	hh.bg_color = accent.lightened(0.15)
	back_button.add_theme_stylebox_override("hover", hh)
	back_button.add_theme_stylebox_override("pressed", hh)
	back_button.add_theme_color_override("font_color", ink)
	back_button.add_theme_color_override("font_hover_color", ink)
	back_button.add_theme_color_override("font_pressed_color", ink)
	strip.queue_redraw()
	queue_redraw()


## Is this sheet styled for the title (not the canvas popover)? Tests read it.
func is_title_styled() -> bool:
	var card := _theme_res.get_stylebox("panel", "Card") as StyleBoxFlat
	return card != null and card.border_width_top == 5 and sheet.has_theme_stylebox_override("panel")


func _sheet_h() -> float:
	return maxf(200.0, minf(size.y - 80.0, 760.0))


## Containers only ever grow a control to its minimum size; put the sheet back to its height
## once the moved-in settings have measured themselves.
func _fix_size() -> void:
	if sheet and not is_equal_approx(sheet.size.y, _sheet_h()):
		sheet.size = Vector2(SHEET_W, _sheet_h())
		sheet.pivot_offset = sheet.size * 0.5


func _layout() -> void:
	if sheet == null:
		return
	var h := _sheet_h()
	sheet.size = Vector2(SHEET_W, h)
	sheet.position = Vector2((size.x - SHEET_W) * 0.5, (size.y - h) * 0.5)
	sheet.pivot_offset = sheet.size * 0.5


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(_col("panel_dark", Color("1f2430")).darkened(0.5), 0.62))


## A row of jewel panes in lead across the top of the sheet: a little window.
func _draw_strip() -> void:
	var ink := _col("ink", Color("0e1117"))
	var r := Rect2(Vector2.ZERO, strip.size)
	var n := 12
	var w := r.size.x / n
	for i in n:
		var c: Color = JEWELS[(i * 5 + 2) % JEWELS.size()]
		var pr := Rect2(i * w, 0, w, r.size.y)
		strip.draw_rect(pr, c.lerp(Color(1, 0.95, 0.8), 0.12))
		strip.draw_colored_polygon(PackedVector2Array([pr.position, pr.position + Vector2(w * 0.5, 0), pr.position + Vector2(0, pr.size.y * 0.6)]), Color(1, 1, 1, 0.18))
		strip.draw_line(Vector2(i * w, 0), Vector2(i * w, r.size.y), ink, 3.0)
	strip.draw_rect(r, ink, false, 3.0)


func open_sheet() -> void:
	panel.refresh()
	refresh_theme()
	sync_logo(String(title.call("logo_variant")) if title else TitleLogo.DEFAULT)
	visible = true
	open = true
	_layout()
	if _tween and _tween.is_valid():
		_tween.kill()
	if Juice.reduce_motion or not is_inside_tree():
		modulate.a = 1.0
		sheet.scale = Vector2.ONE
		return
	modulate.a = 0.0
	sheet.scale = Vector2(0.96, 0.96)
	var y := sheet.position.y
	sheet.position.y = y + 28.0
	_tween = create_tween().set_parallel(true)
	_tween.tween_property(self, "modulate:a", 1.0, 0.2)
	_tween.tween_property(sheet, "position:y", y, 0.28).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_tween.tween_property(sheet, "scale", Vector2.ONE, 0.28).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func close() -> void:
	if not open:
		return
	open = false
	closed_sheet.emit()
	if _tween and _tween.is_valid():
		_tween.kill()
	if Juice.reduce_motion or not is_inside_tree():
		visible = false
		return
	_tween = create_tween().set_parallel(true)
	_tween.tween_property(self, "modulate:a", 0.0, 0.16)
	_tween.tween_property(sheet, "position:y", sheet.position.y + 20.0, 0.16).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	_tween.chain().tween_callback(func() -> void: visible = false)


func _gui_input(e: InputEvent) -> void:
	# Clicking the dimmed backdrop (outside the sheet) closes, like a popover.
	if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
		if not sheet.get_global_rect().has_point(get_global_mouse_position()):
			close()
		accept_event()


func _exit_tree() -> void:
	if is_instance_valid(panel):
		if is_instance_valid(panel._confirm):
			panel._confirm.queue_free()
		panel.queue_free()
