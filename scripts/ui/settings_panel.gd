class_name SettingsPanel
extends PopupPanel
## Settings popover opened from a gear button. Changes apply immediately.
## Ribbon position goes through main.ribbon (saved as ribbon_pos).
## Settings written here (section "ui" of user://settings.cfg): paper, foil_width, clock_24h,
## offcut_tier + offcut_little / offcut_more / offcut_most (see GlassStock offcut tiers),
## sfx_volume / sfx_ui / sfx_hover (Sfx) and reduce_motion (Juice)
## (plus main's own: theme, cmdline, show_clock).

const Themes := preload("res://scripts/themes.gd")
const SETTINGS_PATH := "user://settings.cfg"
const GRID_STYLES := ["square", "hex", "polar", "off"]
const GRID_STEPS := [0.125, 0.25, 0.5, 1.0]
const GRID_STEP_NAMES := ["1/8 in", "1/4 in", "1/2 in", "1 in"]
const SNAP_KINDS := ["end", "mid", "center", "intersection", "tangent"]
const PAPERS := ["letter", "ledger"]
const FOILS := ["1/8", "3/16", "7/32", "1/4"]
const WIDTH := 360

var main: Node
var canvas: DesignCanvas
var _syncing := false
var _swatch_box: HBoxContainer
var _swatches := {}
var _custom_btn: Button
var grid_style: OptionButton
var grid_step: OptionButton
var paper: OptionButton
var foil: OptionButton
var offcut_tier: OptionButton
var volume_slider: HSlider
var offcut_spins := {}  ## "little" / "more" / "most" -> SpinBox (min square side, inches)
var ribbon_btns := {}  ## position -> Button (segmented Top / Bottom / Left / Right)
var mode_btns := {}  ## "designer" / "artisan" -> Button (segmented)
var checks := {}  ## key -> CheckBox
var _reset_btn: Button
var _confirm: ConfirmationDialog
var _content: Control


## Emitted when a control asks the settings to close (Help buttons). A host that shows the
## content elsewhere (the title screen's TitleSettings, see take_content) closes on it.
signal dismissed


func dismiss() -> void:
	hide()
	dismissed.emit()


## Hands the built settings (a ScrollContainer) to another host, e.g. the title screen's
## restyled sheet. The logic stays here: every control keeps calling this panel.
func take_content() -> Control:
	var scroll := _content.get_parent() as Control
	if scroll.get_parent() == self:
		remove_child(scroll)
	return scroll


func setup(m: Node) -> void:
	main = m
	canvas = m.canvas
	if get_parent() == null:
		m.add_child(self)
	_build()
	refresh()


func open_at(global_rect: Rect2) -> void:
	refresh()
	var h := mini(int(_content.get_combined_minimum_size().y) + 24, maxi(300, int(get_viewport().get_visible_rect().size.y) - 80))
	var pos := Vector2i(int(global_rect.end.x) - WIDTH, int(global_rect.end.y) + 4)
	if get_parent() is Window or get_parent() is Control:
		var vp := get_parent().get_viewport().get_visible_rect().size
		pos.x = clampi(pos.x, 4, maxi(4, int(vp.x) - WIDTH - 4))
	popup(Rect2i(pos, Vector2i(WIDTH, h)))
	_fit.call_deferred()


func _fit() -> void:
	await get_tree().process_frame
	if not visible:
		return
	var vh := int(get_parent().get_viewport().get_visible_rect().size.y)
	size.y = mini(int(_content.get_combined_minimum_size().y) + 24, vh - position.y - 8)


# ---------- construction ----------

func _build() -> void:
	for c in get_children():
		c.queue_free()
	checks.clear()
	ribbon_btns.clear()
	mode_btns.clear()
	_swatches.clear()
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.custom_minimum_size = Vector2(WIDTH - 16, 0)
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(scroll)
	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 6)
	root.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(root)
	_content = root

	var card := _card(root, "Appearance")
	_swatch_box = HBoxContainer.new()
	_swatch_box.add_theme_constant_override("separation", 4)
	card.add_child(_swatch_box)
	for t in Themes.THEMES:
		var b := Button.new()
		b.custom_minimum_size = Vector2(34, 28)
		b.tooltip_text = String(t["name"])
		b.pressed.connect(_pick_theme.bind(String(t["id"])))
		_swatch_box.add_child(b)
		_swatches[String(t["id"])] = b
	_custom_btn = _small("Custom…", _open_custom)
	_custom_btn.tooltip_text = "Pick your own colour with the colour wheel"
	_swatch_box.add_child(_custom_btn)

	card = _card(root, "Workspace")
	_mode_row(card)
	_ribbon_row(card)
	var rl := _small("Reset ribbon layout", func() -> void:
		if main.get("ribbon") != null and main.ribbon.has_method("reset_order"):
			main.ribbon.reset_order())
	rl.name = "ResetRibbonLayout"
	rl.tooltip_text = "Put the ribbon's buttons and groups back in their default order"
	rl.size_flags_horizontal = Control.SIZE_SHRINK_END
	card.add_child(rl)
	grid_style = _option(card, "Grid style", ["Square", "Hex", "Polar", "Off"], _on_grid_style)
	grid_step = _option(card, "Grid step", GRID_STEP_NAMES, _on_grid_step)
	_check(card, "axes", "Show axes", func(on: bool) -> void: canvas.show_axes = on; canvas.queue_redraw())
	_check(card, "fill", "Piece fill", func(on: bool) -> void: canvas.show_pieces = on; canvas.queue_redraw())
	_check(card, "numbers", "Piece numbers", func(on: bool) -> void: canvas.set_show_numbers(on))
	_check(card, "hud", "Cursor readout (HUD)", func(on: bool) -> void: canvas.set_hud(on))
	_check(card, "cmd", "Command line", _set_cmdline)
	_check(card, "clock", "Clock", _set_clock)
	var np_ok := NowPlaying.is_supported()
	var npc := _check(card, "now_playing", "Now playing" if np_ok else "Now playing (Windows only)", _set_now_playing)
	npc.disabled = not np_ok
	_check(card, "clock24", "24-hour clock", func(on: bool) -> void: _save("clock_24h", "true" if on else "false"))

	card = _card(root, "Snapping")
	_check(card, "osnap", "Object snap", func(on: bool) -> void: canvas.snap_enabled = on)
	var grid := GridContainer.new()
	grid.columns = 2
	card.add_child(grid)
	for k in SNAP_KINDS:
		var cb := _flat_check(String(k).capitalize())
		cb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cb.toggled.connect(func(on: bool) -> void:
			if _syncing: return
			canvas.snaps[k] = on
			_after())
		grid.add_child(cb)
		checks["snap_" + k] = cb
	_check(card, "gsnap", "Grid snap", func(on: bool) -> void: canvas.snaps["grid"] = on)
	_check(card, "ortho", "Ortho", func(on: bool) -> void: canvas.ortho = on)

	card = _card(root, "Units and print defaults")
	paper = _option(card, "Default paper", ["Letter", "Ledger"], func(i: int) -> void: _save("paper", PAPERS[i]))
	foil = _option(card, "Foil width", ["1/8 in", "3/16 in", "7/32 in", "1/4 in"], func(i: int) -> void: _save("foil_width", FOILS[i]))

	card = _card(root, "Offcuts")
	offcut_tier = _option(card, "Save offcuts", GlassStock.OFFCUT_TIER_NAMES, func(i: int) -> void: _save("offcut_tier", GlassStock.OFFCUT_TIERS[i]))
	offcut_tier.tooltip_text = "Which leftovers go back to inventory after a cut"
	var srow := HBoxContainer.new()
	srow.add_theme_constant_override("separation", 4)
	card.add_child(srow)
	for k in GlassStock.DEFAULT_TIER_SIZES:
		var l := Label.new()
		l.text = String(k).capitalize()
		srow.add_child(l)
		var sp := SpinBox.new()
		sp.min_value = GlassStock.TIER_SIZE_MIN
		sp.max_value = GlassStock.TIER_SIZE_MAX
		sp.step = 0.25
		sp.suffix = "in"
		sp.custom_minimum_size.x = 64
		sp.tooltip_text = "%s keeps offcuts that can hold a square this many inches on a side" % String(k).capitalize()
		sp.value_changed.connect(_on_offcut_size.bind(String(k)))
		srow.add_child(sp)
		offcut_spins[k] = sp
	card.add_child(_dim("Offcuts that can hold a square of the tier's size are kept, in their real shape."))

	card = _card(root, "Sound and motion")
	var vrow := HBoxContainer.new()
	vrow.add_theme_constant_override("separation", 6)
	card.add_child(vrow)
	var vl := Label.new()
	vl.text = "Master volume"
	vrow.add_child(vl)
	volume_slider = HSlider.new()
	volume_slider.min_value = 0
	volume_slider.max_value = 100
	volume_slider.step = 5
	volume_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	volume_slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	volume_slider.tooltip_text = "Loudness of every sound in the game"
	volume_slider.value_changed.connect(func(v: float) -> void:
		if _syncing: return
		Sfx.set_volume(v / 100.0)
		Sfx.play("tink", 1.0, -6.0))
	vrow.add_child(volume_slider)
	_check(card, "ui_sounds", "UI sounds (clicks, toggles)", func(on: bool) -> void: Sfx.set_ui_sounds(on); checks["hover_sounds"].disabled = not on)
	_check(card, "hover_sounds", "Hover sounds", func(on: bool) -> void: Sfx.set_hover_sounds(on))
	_check(card, "reduce_motion", "Reduce motion", func(on: bool) -> void: Juice.set_reduce_motion(on))

	card = _card(root, "Help")
	var hrow := HBoxContainer.new()
	hrow.add_theme_constant_override("separation", 6)
	card.add_child(hrow)
	var tour_b := _small("Start the tour", func() -> void:
		dismiss()
		if main.has_method("start_tutorial"):
			main.call("start_tutorial"))
	tour_b.name = "HelpTour"
	hrow.add_child(tour_b)
	var terms_b := _small("Glass terms", func() -> void:
		dismiss()
		if main.has_method("open_glossary"):
			main.call("open_glossary"))
	terms_b.name = "HelpTerms"
	hrow.add_child(terms_b)

	card = _card(root, "About")
	card.add_child(_dim("Glass Bench · design core preview"))
	card.add_child(_dim("Font: Space Grotesk (OFL)"))
	card.add_child(_dim("Settings file: user://settings.cfg"))
	_reset_btn = _small("Reset settings", func() -> void:
		hide()
		_confirm.popup_centered())
	card.add_child(_reset_btn)
	_confirm = ConfirmationDialog.new()
	_confirm.dialog_text = "Reset all settings to their defaults?"
	_confirm.ok_button_text = "Reset"
	_confirm.confirmed.connect(reset_settings)
	main.add_child(_confirm)  # not a child of this popup: it would be lost when the popup closes


func _card(parent: Control, title: String) -> VBoxContainer:
	var pc := PanelContainer.new()
	pc.theme_type_variation = "Card"
	parent.add_child(pc)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 3)
	pc.add_child(v)
	var h := Label.new()
	h.text = title
	h.theme_type_variation = "DimLabel"
	h.add_theme_font_size_override("font_size", 15)
	v.add_child(h)
	return v


func _dim(t: String) -> Label:
	var l := Label.new()
	l.text = t
	l.theme_type_variation = "DimLabel"
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l


func _small(t: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = t
	b.theme_type_variation = "SmallButton"
	b.pressed.connect(cb)
	return b


func _check(parent: Control, key: String, text: String, cb: Callable) -> CheckBox:
	var c := _flat_check(text)
	c.toggled.connect(func(on: bool) -> void:
		if _syncing: return
		cb.call(on)
		_after())
	parent.add_child(c)
	checks[key] = c
	return c


func _flat_check(text: String) -> CheckBox:
	var c := CheckBox.new()
	c.text = text
	c.theme_type_variation = "FlatCheck"
	for st in ["normal", "pressed", "hover", "hover_pressed", "focus", "disabled"]:
		c.add_theme_stylebox_override(st, StyleBoxEmpty.new())
	return c


## "Ribbon" row: four small segmented toggle buttons (text).
func _ribbon_row(parent: Control) -> void:
	var row := HBoxContainer.new()
	var l := Label.new()
	l.text = "Ribbon"
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(l)
	var grp := ButtonGroup.new()
	var box := HBoxContainer.new()
	box.add_theme_constant_override("separation", 2)
	row.add_child(box)
	for i in Ribbon.POSITIONS.size():
		var id: String = Ribbon.POSITIONS[i]
		var b := Button.new()
		b.theme_type_variation = "SmallButton"
		b.text = Ribbon.POSITION_NAMES[i]
		b.custom_minimum_size = Vector2(52, 24)
		b.toggle_mode = true
		b.button_group = grp
		b.focus_mode = Control.FOCUS_NONE
		b.tooltip_text = "Put the ribbon at the %s" % id
		b.pressed.connect(func() -> void:
			if _syncing: return
			main.ribbon.set_position_mode(id)
			_after())
		box.add_child(b)
		ribbon_btns[id] = b
	parent.add_child(row)


## Designer (plan and buy) / Artisan (bench steps: cut, grind, foil, solder).
func _mode_row(parent: Control) -> void:
	var row := HBoxContainer.new()
	var l := Label.new()
	l.text = "Mode"
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(l)
	var grp := ButtonGroup.new()
	var box := HBoxContainer.new()
	box.add_theme_constant_override("separation", 2)
	row.add_child(box)
	for m in [["designer", "Designer", "Design, glass, pattern and a buying layout"], ["artisan", "Artisan", "Also cut, grind, foil and solder at the bench"]]:
		var id: String = m[0]
		var b := Button.new()
		b.theme_type_variation = "SmallButton"
		b.text = m[1]
		b.custom_minimum_size = Vector2(80, 24)
		b.toggle_mode = true
		b.button_group = grp
		b.focus_mode = Control.FOCUS_NONE
		b.tooltip_text = m[2]
		b.pressed.connect(func() -> void:
			if _syncing: return
			pick_mode(id))
		box.add_child(b)
		mode_btns[id] = b
	parent.add_child(row)


func pick_mode(id: String) -> void:
	if main.has_method("set_mode"):
		main.call("set_mode", id)
	_after()


func _option(parent: Control, label: String, items: Array, cb: Callable) -> OptionButton:
	var row := HBoxContainer.new()
	var l := Label.new()
	l.text = label
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(l)
	var o := OptionButton.new()
	o.custom_minimum_size.x = 120
	for s in items:
		o.add_item(String(s))
	o.item_selected.connect(func(i: int) -> void:
		if _syncing: return
		cb.call(i)
		_after())
	row.add_child(o)
	parent.add_child(row)
	return o


# ---------- state ----------

func _read(key: String, fallback: String) -> String:
	var cf := ConfigFile.new()
	if cf.load(SETTINGS_PATH) == OK:
		return String(cf.get_value("ui", key, fallback))
	return fallback


func _save(key: String, value: String) -> void:
	if main.has_method("_save_setting"):
		main.call("_save_setting", key, value)
		return
	var cf := ConfigFile.new()
	cf.load(SETTINGS_PATH)
	cf.set_value("ui", key, value)
	cf.save(SETTINGS_PATH)


func _after() -> void:
	canvas.queue_redraw()
	if main.has_method("_sync_status_bar"):
		main.call("_sync_status_bar")


func _cmdline_on() -> bool:
	return bool(main.get("cmdline_on"))


func _clock_on() -> bool:
	return _read("show_clock", "true") == "true"


func _set_cmdline(on: bool) -> void:
	if main.has_method("set_cmdline"):
		main.call("set_cmdline", on)
	elif main.has_method("_set_cmdline"):
		main.call("_set_cmdline", on)


func _set_now_playing(on: bool) -> void:
	if main.has_method("set_now_playing"):
		main.call("set_now_playing", on)
	else:
		_save("now_playing", "true" if on else "false")


func _set_clock(on: bool) -> void:
	if main.has_method("set_clock"):
		main.call("set_clock", on)
	elif main.has_method("set_clock_visible"):
		main.call("set_clock_visible", on)
	else:
		_save("show_clock", "true" if on else "false")


func _pick_theme(id: String) -> void:
	if main.has_method("apply_theme"):
		main.call("apply_theme", id, true)
	refresh()


func _open_custom() -> void:
	if main.has_method("open_custom_theme"):
		main.call("open_custom_theme")
	elif main.has_method("_choose_theme"):
		main.call("_choose_theme", "custom")
	refresh()


func _on_grid_style(i: int) -> void:
	var mode: String = GRID_STYLES[i]
	if main.has_method("_set_grid"):
		main.call("_set_grid", mode)
	else:
		canvas.grid_mode = mode


## Edit one tier size; the others shift to keep Little >= More >= Most. All three are saved.
func _on_offcut_size(v: float, key: String) -> void:
	if _syncing:
		return
	var cur: Dictionary = GlassStock.saved_offcut_tier().sizes
	cur[key] = v
	var sizes := GlassStock.ordered_tier_sizes(cur, key)
	for k in sizes:
		_save("offcut_" + k, str(sizes[k]))
	_sync_offcuts()


func _sync_offcuts() -> void:
	var was := _syncing
	_syncing = true
	var t := GlassStock.saved_offcut_tier()
	offcut_tier.select(maxi(0, GlassStock.OFFCUT_TIERS.find(t.tier)))
	for k in offcut_spins:
		(offcut_spins[k] as SpinBox).value = float(t.sizes[k])
	_syncing = was


func _on_grid_step(i: int) -> void:
	canvas.grid_step_in = GRID_STEPS[i]
	if not _syncing:
		_save("grid_step", str(GRID_STEPS[i]))


## Re-read every control from the live state.
func refresh() -> void:
	if canvas == null:
		return
	_syncing = true
	var cur := String(main.get("theme_id"))
	for id in _swatches:
		_style_swatch(_swatches[id], id, id == cur)
	_custom_btn.button_pressed = cur == "custom"
	grid_style.select(maxi(0, GRID_STYLES.find(canvas.grid_mode)))
	var si := 0
	for i in GRID_STEPS.size():
		if is_equal_approx(GRID_STEPS[i], canvas.grid_step_in):
			si = i
	grid_step.select(si)
	checks["axes"].set_pressed_no_signal(canvas.show_axes)
	checks["fill"].set_pressed_no_signal(canvas.show_pieces)
	checks["hud"].set_pressed_no_signal(canvas.show_hud)
	checks["numbers"].set_pressed_no_signal(canvas.show_numbers)
	if main.get("ribbon") != null and ribbon_btns.has(main.ribbon.pos):
		(ribbon_btns[main.ribbon.pos] as Button).set_pressed_no_signal(true)
	var md := String(main.get("mode")) if main.get("mode") != null else "designer"
	if mode_btns.has(md):
		(mode_btns[md] as Button).set_pressed_no_signal(true)
	checks["cmd"].set_pressed_no_signal(_cmdline_on())
	checks["clock"].set_pressed_no_signal(_clock_on())
	checks["now_playing"].set_pressed_no_signal(_read("now_playing", "false") == "true")
	checks["clock24"].set_pressed_no_signal(_read("clock_24h", "false") == "true")
	checks["osnap"].set_pressed_no_signal(canvas.snap_enabled)
	for k in SNAP_KINDS:
		checks["snap_" + k].set_pressed_no_signal(canvas.snaps[k])
		checks["snap_" + k].disabled = not canvas.snap_enabled
	checks["gsnap"].set_pressed_no_signal(canvas.snaps["grid"])
	checks["ortho"].set_pressed_no_signal(canvas.ortho)
	paper.select(maxi(0, PAPERS.find(_read("paper", "letter"))))
	foil.select(maxi(0, FOILS.find(_read("foil_width", "7/32"))))
	_sync_offcuts()
	volume_slider.value = roundf(Sfx.volume * 100.0)
	checks["ui_sounds"].set_pressed_no_signal(Sfx.ui_on)
	checks["hover_sounds"].set_pressed_no_signal(Sfx.hover_on)
	checks["hover_sounds"].disabled = not Sfx.ui_on
	checks["reduce_motion"].set_pressed_no_signal(Juice.reduce_motion)
	_syncing = false


func _style_swatch(b: Button, id: String, active: bool) -> void:
	var t: Dictionary = Themes.get_theme(id)
	var ink: Color = main.get("TEXT") if main.get("TEXT") != null else Color.WHITE
	for st in ["normal", "hover", "pressed", "focus"]:
		var sb := StyleBoxFlat.new()
		sb.bg_color = t["panel"]
		sb.border_color = ink if (active or st == "hover") else t["ink"]
		var w := 3 if active else (2 if st == "hover" else 1)
		sb.set_border_width_all(w)
		sb.set_corner_radius_all(4)
		# accent stripe on the right half via a gradient-free trick: expand margin and draw a child
		b.add_theme_stylebox_override(st, sb)
	var stripe: ColorRect = b.get_node_or_null("Stripe")
	if stripe == null:
		stripe = ColorRect.new()
		stripe.name = "Stripe"
		stripe.mouse_filter = Control.MOUSE_FILTER_IGNORE
		stripe.set_anchors_preset(Control.PRESET_FULL_RECT)
		stripe.anchor_left = 0.5
		stripe.offset_left = 0
		stripe.offset_top = 4
		stripe.offset_bottom = -4
		stripe.offset_right = -4
		b.add_child(stripe)
	stripe.color = t["accent"]


## Clears the settings file and re-applies defaults through main.
func reset_settings() -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SETTINGS_PATH))
	if main.has_method("apply_theme"):
		main.call("apply_theme", "workshop", false)
	if main.has_method("_set_grid"):
		main.call("_set_grid", "square")
	else:
		canvas.grid_mode = "square"
	canvas.grid_step_in = DesignCanvas.DEFAULT_GRID_STEP_IN
	canvas.show_axes = true
	canvas.show_pieces = true
	canvas.set_hud(true)
	canvas.set_show_numbers(false)
	if main.get("ribbon") != null:
		main.ribbon.set_position_mode("top", false)
	canvas.snap_enabled = true
	canvas.ortho = false
	for k in canvas.snaps:
		canvas.snaps[k] = true
	_set_cmdline(true)
	_set_clock(true)
	_set_now_playing(false)
	main.set("clock_24h", false)
	main.set("last_grid", "square")
	canvas.show_safety = true
	canvas.queue_redraw()
	if main.get("ribbon") != null and main.ribbon.has_method("reset_layout"):
		main.ribbon.reset_layout()
	if main.has_method("set_mode"):
		main.call("set_mode", "designer", false)
	Sfx.reset_defaults(false)
	Juice.set_reduce_motion(false, false)
	if main.has_method("set_stats_overlay"):
		main.call("set_stats_overlay", false, false)
	if main.has_method("_props_dock_auto"):
		main.call_deferred("_props_dock_auto")  # file removed below: back to auto collapse
	if main.has_method("set_bench_preview"):  # 3D preview: shown, small, expanded
		var bp: Node = main.call("set_bench_preview", true, false)
		if bp is BenchPreview:
			(bp as BenchPreview).set_size_mode("small", false)
			(bp as BenchPreview).set_collapsed(false, false)
	for k in ["props_mover", "side_mover", "guide_mover", "pattern_mover"]:  # side panels back to their docks, shown
		var pm: Variant = main.get(k)
		if pm is PanelMover:
			(pm as PanelMover).reset()
	# main's setters write the file again; remove it so it is truly defaults.
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SETTINGS_PATH))
	_after()
	refresh()
