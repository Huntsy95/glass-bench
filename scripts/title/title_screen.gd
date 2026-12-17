class_name TitleScreen
extends Control
## Title screen, shown over main.gd at launch (main.show_title). Never shown in headless runs,
## `--script` test / screenshot runs, or with `--no-title` (TitleScreen.wants_title).
## Menu: Continue (last project), New panel, Open, Tutorial, Settings, Quit.
## Logo: one of three TitleLogo variants (setting "title_logo", default Workbench), switchable in
## the title's Settings sheet ("Title screen" card).
## Backdrop: TitleParallax, a church interior with stained glass in three mouse-parallax layers.
## Settings: TitleSettings, the SettingsPanel restyled as a title sheet (same keys, same logic).
## Top-right corner: one swatch per theme, the current one boxed in yellow; click to switch.
## Bottom: the windowsill, where an owned pet (or the Designer "Demo pet") idles; click it.
## Esc only skips the intro animation; Enter picks the first enabled menu entry.

signal action_chosen(id: String)
signal closed(id: String)

const SETTINGS_PATH := "user://settings.cfg"
const MENU := [
	["continue", "Continue"], ["new", "New panel"], ["open", "Open..."],
	["tutorial", "Tutorial"], ["settings", "Settings"], ["quit", "Quit"],
]
const TILE := 36
const TILE_GAP := 10
const SELECT_COLOR := Color("ffd23f")
const SILL_H := 54.0
const DEMO_PET := "shop_cat"

var main: Node
var logo: TitleLogo
var menu_box: VBoxContainer
var menu_buttons := {}  # id -> Button
var parallax: TitleParallax
var settings_view: TitleSettings  ## built on first open
var theme_corner: Control
var theme_tiles := {}  # theme id -> Button
var select_box: Control
var pet: TitlePet
var demo_check: CheckBox
var version_label: Label
var hint_label: Label
var last_action := ""
var closing := false
## Called by "quit". Tests swap it for a recorder.
var quit_hook: Callable
var _shown_theme := ""
var _reduce := false
var _menu_tween: Tween


static func wants_title(args: PackedStringArray = OS.get_cmdline_args(), display := DisplayServer.get_name()) -> bool:
	return display != "headless" and not args.has("--script") and not args.has("--no-title")


static func read_setting(key: String, fallback: String) -> String:
	var cf := ConfigFile.new()
	if cf.load(SETTINGS_PATH) == OK:
		return str(cf.get_value("ui", key, fallback))
	return fallback


static func write_setting(key: String, value: String) -> void:
	var cf := ConfigFile.new()
	cf.load(SETTINGS_PATH)
	cf.set_value("ui", key, value)
	cf.save(SETTINGS_PATH)


func setup(m: Node) -> void:
	main = m


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	z_index = 100  # above main's top-level markers (tab indicator z 5, ribbon drop marker z 20)
	quit_hook = func() -> void: get_tree().quit()
	_reduce = Juice.reduce_motion
	_build()
	_refresh_theme()
	_layout()
	resized.connect(_layout)
	_intro()


# ---------- build ----------

func _build() -> void:
	parallax = TitleParallax.new()
	parallax.name = "Parallax"
	parallax.animate = not _reduce
	add_child(parallax)
	logo = TitleLogo.new()
	logo.name = "Logo"
	logo.animate = not _reduce
	add_child(logo)
	logo.set_variant(logo_variant())

	menu_box = VBoxContainer.new()
	menu_box.name = "Menu"
	menu_box.add_theme_constant_override("separation", 8)
	for item in MENU:
		var b := Button.new()
		b.name = String(item[0]).capitalize()
		b.text = item[1]
		b.custom_minimum_size = Vector2(300, 46)
		b.focus_mode = Control.FOCUS_NONE
		b.add_theme_font_size_override("font_size", 18)
		b.pressed.connect(func() -> void: do_action(item[0]))
		menu_box.add_child(b)
		menu_buttons[item[0]] = b
	add_child(menu_box)
	_sync_continue()

	theme_corner = Control.new()
	theme_corner.name = "Themes"
	theme_corner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(theme_corner)
	var cap := Label.new()
	cap.name = "Caption"
	cap.text = "Themes"
	cap.add_theme_font_size_override("font_size", 12)
	theme_corner.add_child(cap)
	var i := 0
	for id: String in Themes_ids():
		var t := Button.new()
		t.name = "Tile_" + id
		t.focus_mode = Control.FOCUS_NONE
		t.size = Vector2(TILE, TILE)
		t.position = Vector2(i * (TILE + TILE_GAP), 22)
		t.flat = true
		t.set_meta("juice_off", true)
		var unlocked := is_theme_unlocked(id)
		t.disabled = not unlocked
		t.tooltip_text = _theme_name(id) + ("" if unlocked else " (locked)")
		t.draw.connect(_draw_tile.bind(t, id))
		t.pressed.connect(pick_theme.bind(id))
		theme_corner.add_child(t)
		theme_tiles[id] = t
		i += 1
	theme_corner.size = Vector2(i * (TILE + TILE_GAP) - TILE_GAP, 22 + TILE)
	select_box = Control.new()
	select_box.name = "SelectBox"
	select_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	select_box.size = Vector2(TILE + 12, TILE + 12)
	select_box.draw.connect(func() -> void:
		var r := Rect2(Vector2(1, 1), select_box.size - Vector2(2, 2))
		select_box.draw_rect(r, _col("ink", Color.BLACK), false, 6.0)
		select_box.draw_rect(r.grow(-1), SELECT_COLOR, false, 4.0))
	theme_corner.add_child(select_box)

	pet = TitlePet.new()
	pet.name = "Pet"
	pet.animate = not _reduce
	add_child(pet)

	demo_check = CheckBox.new()
	demo_check.name = "DemoPet"
	demo_check.text = "Demo pet"
	demo_check.focus_mode = Control.FOCUS_NONE
	demo_check.add_theme_font_size_override("font_size", 12)
	demo_check.tooltip_text = "Designer mode: show a stand-in pet on the sill"
	demo_check.button_pressed = read_setting("title_demo_pet", "false") == "true"
	demo_check.toggled.connect(set_demo_pet)
	add_child(demo_check)

	version_label = Label.new()
	version_label.text = "v%s" % str(ProjectSettings.get_setting("application/config/version", ""))
	version_label.add_theme_font_size_override("font_size", 12)
	add_child(version_label)
	hint_label = Label.new()
	hint_label.text = "Esc skips the intro · Enter picks the first option"
	hint_label.add_theme_font_size_override("font_size", 12)
	add_child(hint_label)
	_sync_pet()


func Themes_ids() -> Array:
	return preload("res://scripts/themes.gd").ids()


func _layout() -> void:
	if logo == null:
		return
	var w := size.x
	var h := size.y
	var lw := minf(980.0, w - 160.0)
	var lh := clampf(h * 0.38, 200.0, 360.0)
	logo.position = Vector2((w - lw) * 0.5, h * 0.07)
	logo.size = Vector2(lw, lh)
	parallax.position = Vector2.ZERO
	parallax.size = Vector2(w, h - SILL_H)
	menu_box.size = menu_box.get_combined_minimum_size()
	menu_box.position = Vector2((w - menu_box.size.x) * 0.5, logo.position.y + lh + 24)
	theme_corner.position = Vector2(w - theme_corner.size.x - 24, 16)
	var sill_y := h - SILL_H
	pet.position.y = sill_y - pet.size.y + 6
	pet.set_bounds(24.0, w - 180.0)
	if pet.position.x == 0.0:
		pet.position.x = w * 0.18
	demo_check.size = demo_check.get_combined_minimum_size()
	demo_check.position = Vector2(w - demo_check.size.x - 20, sill_y + (SILL_H - demo_check.size.y) * 0.5)
	version_label.position = Vector2(20, sill_y + 16)
	hint_label.size = hint_label.get_combined_minimum_size()
	hint_label.position = Vector2((w - hint_label.size.x) * 0.5, sill_y + 16)
	_move_select_box(false)
	queue_redraw()


func _intro() -> void:
	if _reduce or not is_inside_tree():
		return
	modulate.a = 0.0
	var tw := create_tween()
	tw.tween_property(self, "modulate:a", 1.0, 0.6)
	# The menu eases in after the logo has had a moment: no rush.
	for b: Button in menu_buttons.values():
		b.modulate.a = 0.0
	var k := 0
	for item in MENU:
		var b: Button = menu_buttons[item[0]]
		var t2 := create_tween()
		t2.tween_interval(1.1 + k * 0.09)
		t2.tween_property(b, "modulate:a", 1.0, 0.35)
		k += 1
	var y := menu_box.position.y
	menu_box.position.y = y + 26
	_menu_tween = create_tween()
	_menu_tween.tween_interval(1.0)
	_menu_tween.tween_property(menu_box, "position:y", y, 0.7).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


# ---------- settings & state ----------

func logo_variant() -> String:
	var v := read_setting("title_logo", TitleLogo.DEFAULT)
	return v if TitleLogo.VARIANTS.has(v) else TitleLogo.DEFAULT


func set_logo(v: String) -> void:
	write_setting("title_logo", v)
	logo.set_variant(v)
	if settings_view:
		settings_view.sync_logo(logo.variant)


## Opens the title-styled settings sheet (built once; it reuses SettingsPanel's logic).
func open_settings() -> TitleSettings:
	if settings_view == null:
		settings_view = TitleSettings.new()
		settings_view.name = "Settings"
		settings_view.setup(self, main)
		add_child(settings_view)
	settings_view.open_sheet()
	return settings_view


func settings_open() -> bool:
	return settings_view != null and settings_view.open


func last_project() -> String:
	var p := read_setting("last_project", "")
	return p if p != "" and FileAccess.file_exists(p) else ""


func _sync_continue() -> void:
	var b: Button = menu_buttons["continue"]
	var p := last_project()
	b.disabled = p == ""
	b.text = "Continue: %s" % p.get_file().get_basename() if p != "" else "Continue"
	b.tooltip_text = p if p != "" else "No recent project yet"


## Theme unlocks: no unlock rules exist for UI themes yet, so all are open. Locked tiles are
## drawn grey with a padlock and cannot be picked.
func is_theme_unlocked(_id: String) -> bool:
	return true


func current_theme() -> String:
	if main != null and main.get("theme_id") != null:
		return String(main.get("theme_id"))
	return read_setting("theme", "workshop")


func pick_theme(id: String) -> void:
	if not is_theme_unlocked(id):
		return
	if main != null and main.has_method("apply_theme"):
		main.call("apply_theme", id)
	else:
		write_setting("theme", id)
	_refresh_theme()


func selected_tile() -> Button:
	return theme_tiles.get(current_theme())


func _theme_dict(id: String) -> Dictionary:
	if main != null and main.has_method("_theme_dict"):
		return main.call("_theme_dict", id)
	return preload("res://scripts/themes.gd").get_theme(id)


func _theme_name(id: String) -> String:
	return String(_theme_dict(id).get("name", id.capitalize()))


func _col(key: String, fallback: Color) -> Color:
	return _theme_dict(current_theme()).get(key, fallback)


func _refresh_theme() -> void:
	_shown_theme = current_theme()
	var t := _theme_dict(_shown_theme)
	logo.set_colors(t)
	parallax.set_colors(t)
	if settings_view:
		settings_view.refresh_theme()
	pet.ink = t.get("ink", pet.ink)
	for b: Button in theme_tiles.values():
		b.queue_redraw()
	_move_select_box(not _reduce)
	queue_redraw()


func _move_select_box(animated: bool) -> void:
	var tile := selected_tile()
	if tile == null or select_box == null:
		return
	var target := tile.position - Vector2(6, 6)
	if animated and is_inside_tree() and select_box.position != Vector2.ZERO:
		var tw := create_tween()
		tw.tween_property(select_box, "position", target, 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	else:
		select_box.position = target
	select_box.queue_redraw()


func pet_species() -> String:
	var active := read_setting("active_pet", "")
	if active != "" and not Pets.pet(active).is_empty():
		return active
	if _designer() and read_setting("title_demo_pet", "false") == "true":
		return DEMO_PET
	return ""


func _designer() -> bool:
	return main == null or String(main.get("mode")) != "artisan"


func set_demo_pet(on: bool) -> void:
	write_setting("title_demo_pet", "true" if on else "false")
	_sync_pet()


func _sync_pet() -> void:
	var sp := pet_species()
	pet.visible = sp != ""
	if sp != "":
		pet.set_species(sp)
	demo_check.visible = _designer()
	demo_check.set_pressed_no_signal(read_setting("title_demo_pet", "false") == "true")


# ---------- menu ----------

## Routes a menu entry. Returns false when the entry can't run (e.g. Continue with no project).
func do_action(id: String) -> bool:
	if closing:
		return false
	match id:
		"continue":
			var p := last_project()
			if p == "":
				_sync_continue()
				return false
			_chosen(id)
			close(func() -> void:
				if main != null and main.has_method("open_project_path"):
					main.call("open_project_path", p))
		"new":
			_chosen(id)
			close(func() -> void:
				if main != null and main.has_method("_do_new"):
					main.call("_do_new"))
		"open":
			_chosen(id)
			close(func() -> void:
				if main != null and main.has_method("_on_open"):
					main.call("_on_open"))
		"tutorial":
			_chosen(id)
			close(func() -> void:
				if main != null and main.has_method("start_tutorial"):
					main.call("start_tutorial", 0))
		"settings":
			_chosen(id)
			if main != null:
				open_settings()
		"quit":
			_chosen(id)
			quit_hook.call()
		_:
			return false
	return true


func _chosen(id: String) -> void:
	last_action = id
	action_chosen.emit(id)


## Fades and lifts the title away, then runs `then` and frees itself.
func close(then: Callable = Callable()) -> void:
	if closing:
		return
	closing = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var finish := func() -> void:
		if then.is_valid():
			then.call()
		closed.emit(last_action)
		queue_free()
	if _reduce or not is_inside_tree():
		finish.call()
		return
	if _menu_tween and _menu_tween.is_valid():
		_menu_tween.kill()
	var tw := create_tween().set_parallel(true)
	tw.tween_property(self, "modulate:a", 0.0, 0.4)
	tw.tween_property(menu_box, "position:y", menu_box.position.y - 30.0, 0.4).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	tw.tween_property(logo, "position:y", logo.position.y - 40.0, 0.4).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	tw.chain().tween_callback(finish)


func default_action() -> String:
	for item in MENU:
		var b: Button = menu_buttons[item[0]]
		if not b.disabled:
			return item[0]
	return "new"


# ---------- input ----------

func _input(e: InputEvent) -> void:
	if closing or not visible:
		return
	if e is InputEventKey and settings_open():
		# The sheet's fields take typing; Esc goes back to the menu.
		if e.pressed and not e.echo and e.keycode == KEY_ESCAPE:
			settings_view.close()
			get_viewport().set_input_as_handled()
		return
	if e is InputEventKey:
		if e.pressed and not e.echo:
			if e.keycode == KEY_ESCAPE:
				_skip_intro()
			elif e.keycode == KEY_ENTER or e.keycode == KEY_KP_ENTER:
				do_action(default_action())
		get_viewport().set_input_as_handled()  # main's hotkeys stay quiet behind the title


## Keys the settings sheet's fields did not take stay away from main's hotkeys.
func _unhandled_key_input(_e: InputEvent) -> void:
	if not closing and visible:
		get_viewport().set_input_as_handled()


func _gui_input(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.pressed:
		_skip_intro()
		accept_event()


func _skip_intro() -> void:
	logo.skip()
	if _menu_tween and _menu_tween.is_valid():
		_menu_tween.custom_step(10.0)
	for b: Button in menu_buttons.values():
		b.modulate.a = 1.0


func _process(_dt: float) -> void:
	if current_theme() != _shown_theme:
		_refresh_theme()
	if Juice.reduce_motion != _reduce:
		_reduce = Juice.reduce_motion
		logo.set_animate(not _reduce)
		parallax.set_animate(not _reduce)
		if not _reduce:
			logo.restart()
		pet.animate = not _reduce
	if menu_buttons["continue"].disabled != (last_project() == "") and Engine.get_process_frames() % 30 == 0:
		_sync_continue()
	if demo_check.visible != _designer():
		_sync_pet()


# ---------- drawing ----------

func _draw() -> void:
	var bg := _col("panel_dark", Color("1f2430"))
	var panel := _col("panel", Color("2b3242"))
	var ink := _col("ink", Color.BLACK)
	draw_rect(Rect2(Vector2.ZERO, size), bg)
	# Windowsill along the bottom.
	var sill := Rect2(0, size.y - SILL_H, size.x, SILL_H)
	draw_rect(sill, panel)
	draw_line(Vector2(0, sill.position.y), Vector2(size.x, sill.position.y), ink, 4.0)
	draw_line(Vector2(0, sill.position.y + 6), Vector2(size.x, sill.position.y + 6), Color(1, 1, 1, 0.06), 2.0)


func _draw_tile(b: Button, id: String) -> void:
	var t := _theme_dict(id)
	var r := Rect2(Vector2.ZERO, b.size)
	var locked := b.disabled
	var bgc: Color = t.get("panel", Color.GRAY)
	var acc: Color = t.get("accent", Color.WHITE)
	if locked:
		bgc = Color(0.35, 0.35, 0.38)
		acc = Color(0.5, 0.5, 0.52)
	b.draw_rect(r, bgc)
	b.draw_rect(Rect2(r.size.x * 0.5, 4, r.size.x * 0.5 - 4, r.size.y * 0.5 - 4), acc)
	var pal: Array = t.get("piece_palette", [])
	for k in mini(3, pal.size()):
		var pc: Color = pal[k] if not locked else Color(0.55, 0.55, 0.58)
		b.draw_rect(Rect2(5 + k * 9, r.size.y - 12, 7, 7), pc)
	b.draw_rect(r, t.get("ink", Color.BLACK) if not locked else Color(0.2, 0.2, 0.22), false, 3.0)
	if b.is_hovered() and not locked:
		b.draw_rect(r.grow(-3), Color(1, 1, 1, 0.5), false, 1.0)
	if locked:  # padlock
		var cx := r.size.x * 0.5
		b.draw_arc(Vector2(cx, 15), 5, PI, TAU, 8, Color(0.9, 0.9, 0.9), 2.0)
		b.draw_rect(Rect2(cx - 7, 15, 14, 11), Color(0.9, 0.9, 0.9))
