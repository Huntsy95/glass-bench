class_name TuningMenu
extends CanvasLayer
## Ctrl+Shift+D debug tuning overlay (spec: "Debug tuning menu"). Sits on its own canvas layer
## above every minigame overlay. It only ever takes its own keys: Ctrl+Shift+D (toggle) and, while
## open, Esc (close). Everything else flows on to the minigame underneath, so a slider change is
## felt live mid-minigame. Values come from and go to the Tuning registry (scripts/debug/tuning.gd).

signal toggled(open: bool)

const LAYER := 100
const PANEL_W := 470.0
const FONT := preload("res://assets/fonts/SpaceGrotesk.ttf")

var root: Control
var panel: PanelContainer
var search: LineEdit
var list: VBoxContainer
var preset_name: LineEdit
var preset_pick: OptionButton
var status: Label
var _collapsed := {}       ## group -> bool
var _rows := {}            ## key -> {box, label, slider, spin, reset}
var _group_nodes := {}     ## group -> {header, body, reset, box}
var _syncing := false
var _pal := {}


func _init() -> void:
	layer = LAYER
	name = "TuningMenu"
	visible = false
	Tuning.changed.connect(_on_changed)


func _enter_tree() -> void:
	if not Tuning.changed.is_connected(_on_changed):
		Tuning.changed.connect(_on_changed)


func _exit_tree() -> void:
	if Tuning.changed.is_connected(_on_changed):
		Tuning.changed.disconnect(_on_changed)


func is_open() -> bool:
	return visible and root != null


func open() -> void:
	if not Tuning.enabled():
		return
	_build()
	visible = true
	toggled.emit(true)


func close() -> void:
	if not visible:
		return
	visible = false
	var f := root.get_viewport().gui_get_focus_owner() if root != null and root.is_inside_tree() else null
	if f != null and root.is_ancestor_of(f):
		f.release_focus()
	toggled.emit(false)


func toggle() -> void:
	if visible:
		close()
	else:
		open()


static func is_hotkey(k: InputEventKey) -> bool:
	return k.pressed and not k.echo and k.keycode == KEY_D and k.ctrl_pressed and k.shift_pressed \
		and not k.alt_pressed and not k.meta_pressed


func _input(event: InputEvent) -> void:
	if not (event is InputEventKey):
		return
	var k := event as InputEventKey
	if is_hotkey(k):
		if Tuning.enabled():
			toggle()
			get_viewport().set_input_as_handled()
		return
	if visible and k.pressed and not k.echo and k.keycode == KEY_ESCAPE:
		close()
		get_viewport().set_input_as_handled()


# --- build -------------------------------------------------------------------------------------

func _read_palette() -> void:
	var host := get_parent()
	var g := func(n: String, d: Color) -> Color:
		var v: Variant = host.get(n) if host != null else null
		return v if v is Color else d
	_pal = {
		"panel": g.call("PANEL", Color("2b3242")), "panel_dark": g.call("PANEL_DARK", Color("1f2430")),
		"ink": g.call("INK", Color("0e1117")), "accent": g.call("ACCENT", Color("f2b84b")),
		"text": g.call("TEXT", Color("eef1f6")), "dim": g.call("TEXT_DIM", Color("a9b3c4")),
		"button": g.call("BUTTON", Color("3a4357")),
	}


func _theme() -> Theme:
	var host := get_parent()
	if host is Control and (host as Control).theme != null:
		return (host as Control).theme
	var t := Theme.new()
	t.default_font = FONT
	t.default_font_size = 15
	return t


func _box(bg: Color, border: Color, w := 3, r := 4) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(w)
	s.set_corner_radius_all(r)
	s.content_margin_left = 12
	s.content_margin_right = 12
	s.content_margin_top = 10
	s.content_margin_bottom = 10
	return s


## (Re)builds the panel; called on every open so it follows the current theme and new registrations.
func _build() -> void:
	_read_palette()
	var keep_search := search.text if search != null else ""
	var scroll_v := 0
	if root != null:
		var sc := root.find_child("Scroll", true, false) as ScrollContainer
		scroll_v = sc.scroll_vertical if sc else 0
		root.queue_free()
		remove_child(root)
	_rows.clear()
	_group_nodes.clear()
	root = Control.new()
	root.name = "Root"
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = _theme()
	add_child(root)

	panel = PanelContainer.new()
	panel.name = "Panel"
	panel.add_theme_stylebox_override("panel", _box(_pal.panel, _pal.ink, 3, 6))
	panel.anchor_left = 1.0
	panel.anchor_right = 1.0
	panel.anchor_top = 0.0
	panel.anchor_bottom = 1.0
	panel.offset_left = -PANEL_W - 12.0
	panel.offset_right = -12.0
	panel.offset_top = 12.0
	panel.offset_bottom = -12.0
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	root.add_child(panel)

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	panel.add_child(v)

	var head := HBoxContainer.new()
	v.add_child(head)
	var title := Label.new()
	title.text = "Debug tuning"
	title.add_theme_font_size_override("font_size", 20)
	title.add_theme_color_override("font_color", _pal.accent)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	var keyhint := Label.new()
	keyhint.text = "Ctrl+Shift+D"
	keyhint.add_theme_color_override("font_color", _pal.dim)
	head.add_child(keyhint)
	head.add_child(_button("Close", close, "Close the tuning menu (Ctrl+Shift+D or Esc)"))

	search = LineEdit.new()
	search.name = "Search"
	search.placeholder_text = "Search sliders"
	search.clear_button_enabled = true
	search.text = keep_search
	search.text_changed.connect(func(_t: String) -> void: _apply_filter())
	v.add_child(search)

	var tools := HBoxContainer.new()
	tools.add_theme_constant_override("separation", 6)
	v.add_child(tools)
	tools.add_child(_button("Reset all", _on_reset_all, "Put every slider back to its default"))
	tools.add_child(_button("Copy changes", _on_copy, "Copy the changed values to the clipboard"))
	status = Label.new()
	status.add_theme_color_override("font_color", _pal.dim)
	status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	status.clip_text = true
	tools.add_child(status)

	var pre := HBoxContainer.new()
	pre.add_theme_constant_override("separation", 6)
	v.add_child(pre)
	preset_name = LineEdit.new()
	preset_name.placeholder_text = "Preset name"
	preset_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pre.add_child(preset_name)
	pre.add_child(_button("Save", _on_save_preset, "Save the changed values as a named preset"))
	preset_pick = OptionButton.new()
	preset_pick.custom_minimum_size.x = 120
	preset_pick.fit_to_longest_item = false
	pre.add_child(preset_pick)
	pre.add_child(_button("Load", _on_load_preset, "Load the picked preset"))
	_refresh_presets()

	var scroll := ScrollContainer.new()
	scroll.name = "Scroll"
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(scroll)
	list = VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 4)
	scroll.add_child(list)

	for g in Tuning.groups():
		_build_group(g)
	_apply_filter()
	_refresh_all()
	scroll.set_deferred("scroll_vertical", scroll_v)


func _button(text: String, cb: Callable, tip := "") -> Button:
	var b := Button.new()
	b.text = text
	b.tooltip_text = tip
	b.focus_mode = Control.FOCUS_NONE  # never hold keyboard focus away from the minigame
	b.pressed.connect(cb)
	return b


func _build_group(g: String) -> void:
	if not _collapsed.has(g):
		_collapsed[g] = g != Tuning.DEBUG_GROUP and g != "Cut"
	var box := VBoxContainer.new()
	box.name = "Group_" + g.validate_node_name()
	list.add_child(box)
	var hrow := HBoxContainer.new()
	box.add_child(hrow)
	var header := Button.new()
	header.name = "Header"
	header.alignment = HORIZONTAL_ALIGNMENT_LEFT
	header.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.focus_mode = Control.FOCUS_NONE
	header.pressed.connect(func() -> void:
		_collapsed[g] = not bool(_collapsed[g])
		_apply_filter())
	hrow.add_child(header)
	var greset := _button("Reset", func() -> void: Tuning.reset_group(g), "Reset every slider in %s" % g)
	hrow.add_child(greset)
	var body := VBoxContainer.new()
	body.name = "Body"
	body.add_theme_constant_override("separation", 2)
	box.add_child(body)
	_group_nodes[g] = {"box": box, "header": header, "body": body, "reset": greset}
	for k in Tuning.keys(g):
		_build_row(body, k)


func _build_row(body: VBoxContainer, key: String) -> void:
	var d := Tuning.def(key)
	var row := VBoxContainer.new()
	row.name = "Row_" + key.validate_node_name()
	row.add_theme_constant_override("separation", 0)
	body.add_child(row)
	var label := Label.new()
	label.text = String(d.label)
	label.tooltip_text = key
	label.mouse_filter = Control.MOUSE_FILTER_PASS
	row.add_child(label)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 6)
	row.add_child(h)
	var is_toggle := float(d.min) == 0.0 and float(d.max) == 1.0 and float(d.step) >= 1.0
	var slider: Range
	if is_toggle:
		var cb := CheckButton.new()
		cb.text = "On"
		cb.focus_mode = Control.FOCUS_NONE
		cb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cb.toggled.connect(func(on: bool) -> void:
			if not _syncing:
				Tuning.set_f(key, 1.0 if on else 0.0))
		h.add_child(cb)
		_rows[key] = {"box": row, "label": label, "check": cb}
	else:
		var s := HSlider.new()
		s.min_value = float(d.min)
		s.max_value = float(d.max)
		s.step = float(d.step)
		s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		s.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		s.focus_mode = Control.FOCUS_CLICK
		s.value_changed.connect(func(x: float) -> void:
			if not _syncing:
				Tuning.set_f(key, x))
		h.add_child(s)
		var sp := SpinBox.new()
		sp.min_value = float(d.min)
		sp.max_value = float(d.max)
		sp.step = float(d.step) / 10.0 if float(d.step) >= 0.0002 else float(d.step)
		sp.custom_arrow_step = float(d.step)
		sp.suffix = String(d.unit)
		sp.custom_minimum_size.x = 120
		sp.select_all_on_focus = true
		sp.value_changed.connect(func(x: float) -> void:
			if not _syncing:
				Tuning.set_f(key, x))
		h.add_child(sp)
		slider = s
		_rows[key] = {"box": row, "label": label, "slider": s, "spin": sp}
	var rb := _button("Reset", func() -> void: Tuning.reset(key), "Back to the default (%s)" % Tuning._fmt(float(d.default)))
	h.add_child(rb)
	_rows[key]["reset"] = rb


# --- sync --------------------------------------------------------------------------------------

func _on_changed(key: String, _value: float) -> void:
	if root == null:
		return
	if not _rows.has(key) and Tuning.is_registered(key) and visible:
		_build()  # registered after the panel was built
		return
	_refresh_row(key)
	_refresh_groups()


func _refresh_all() -> void:
	for k in _rows:
		_refresh_row(String(k))
	_refresh_groups()


func _refresh_row(key: String) -> void:
	if not _rows.has(key):
		return
	var r: Dictionary = _rows[key]
	var v := Tuning.get_f(key, 0.0)
	var ch := Tuning.is_changed(key)
	_syncing = true
	if r.has("slider"):
		(r.slider as HSlider).value = v  # _syncing swallows the value_changed echo
		(r.spin as SpinBox).value = v
	else:
		(r.check as CheckButton).set_pressed_no_signal(v >= 0.5)
	_syncing = false
	(r.label as Label).add_theme_color_override("font_color", _pal.get("accent", Color.ORANGE) if ch else _pal.get("text", Color.WHITE))
	(r.label as Label).text = String(Tuning.def(key).get("label", key)) + ("  *" if ch else "")
	(r.reset as Button).disabled = not ch


func _refresh_groups() -> void:
	for g in _group_nodes:
		var n := 0
		for k in Tuning.keys(g):
			if Tuning.is_changed(k):
				n += 1
		var gn: Dictionary = _group_nodes[g]
		var arrow := "+ " if bool(_collapsed.get(g, false)) and search.text.strip_edges() == "" else "- "
		(gn.header as Button).text = arrow + String(g) + ("  (%d changed)" % n if n > 0 else "")
		(gn.reset as Button).disabled = n == 0
	if status != null:
		var total := Tuning.overrides().size()
		status.text = "%d changed" % total if total > 0 else "All defaults"


## Search shows matching rows in every group (collapsed or not); an empty search follows collapse.
func _apply_filter() -> void:
	var q := search.text.strip_edges().to_lower() if search != null else ""
	for g in _group_nodes:
		var gn: Dictionary = _group_nodes[g]
		var any := false
		for k in Tuning.keys(g):
			if not _rows.has(k):
				continue
			var d := Tuning.def(k)
			var hit := q == "" or k.to_lower().contains(q) or String(d.label).to_lower().contains(q) \
				or String(g).to_lower().contains(q)
			(_rows[k].box as Control).visible = hit
			any = any or hit
		(gn.box as Control).visible = any
		(gn.body as Control).visible = any and (q != "" or not bool(_collapsed.get(g, false)))
	_refresh_groups()


# --- actions -----------------------------------------------------------------------------------

func _on_reset_all() -> void:
	Tuning.reset_all()
	_say("Every slider is back to its default")


func _on_copy() -> void:
	Tuning.copy_to_clipboard()
	_say("Copied %d changed values" % Tuning.overrides().size())


func _on_save_preset() -> void:
	var n := preset_name.text.strip_edges()
	if n == "":
		_say("Type a preset name first")
		return
	if Tuning.save_preset(n):
		_say("Saved preset %s" % n)
		_refresh_presets(n)
	else:
		_say("Could not save that preset")


func _on_load_preset() -> void:
	if preset_pick.item_count == 0 or preset_pick.selected < 0:
		_say("No presets saved yet")
		return
	var n := preset_pick.get_item_text(preset_pick.selected)
	if Tuning.load_preset(n):
		_say("Loaded preset %s" % n)
		_refresh_all()


func _refresh_presets(select := "") -> void:
	preset_pick.clear()
	var names := Tuning.list_presets()
	for n in names:
		preset_pick.add_item(n)
	if names.is_empty():
		preset_pick.add_item("(none)")
		preset_pick.disabled = true
	else:
		preset_pick.disabled = false
		var i := names.find(Tuning._clean_name(select)) if select != "" else 0
		preset_pick.select(maxi(i, 0))


func _say(t: String) -> void:
	if status != null:
		status.text = t
