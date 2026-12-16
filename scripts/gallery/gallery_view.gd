class_name GalleryView
extends Control
## Gallery: the finished panel hanging in a room, lit by the time of day.
## The panel is drawn once per change into a SubViewport texture (lit glass + solder);
## the room, colored light pools, god rays and dust are cheap layers on top, so only
## the lights animate. Works on the Compatibility (OpenGL 3) renderer.
## Open it with main.open_gallery() (GALLERY / PREVIEW, or the header button). Esc closes.

signal closed
signal snapshot_saved(path: String)

const INK := Color("#0e1117")
const RAYS_SHADER := "res://scripts/gallery/god_rays.gdshader"
const SNAP_DIR := "user://snapshots"
const CLEAR_GLASS := {"color": "#dfe8ea", "opacity": "clear", "texture": "smooth", "type": "clear"}
const WALL := Color("#e2d3b4")
const WAINSCOT := Color("#7d9a8c")
const WOOD := Color("#9a6a42")
const TRIM := Color("#f4efe4")
const GRASS := Color("#5f9a4a")

var canvas: Node
var hour := GalleryLight.PRESETS.golden
var turn_deg := 0.0  ## extra sun bearing from the "Sun angle" slider
var rays_on := true
var rays_strength := 0.7
var patina := "silver"
var backdrop := "window"
var lamp_on := true
var dust_on := true

var panel_w := 8.0
var panel_h := 8.0
var hw: Dictionary = {}  ## Hardware model
var glass_pieces: Array = []  ## {poly, glass: Color, opacity: String, lines, dots, name}
var lit_colors: Array[Color] = []
var sky_now: Dictionary = {}
var panel_rect := Rect2()  ## where the panel texture sits on screen (stage coords)
var floor_y := 0.0
var _screen_ppi := 30.0
var _t := 0.0
var _pending_image: Image

var vp: SubViewport
var art: GalleryPanelArt
var stage: Control
var glow: Control  ## additive layer: floor light pool, lamp and sun glow
var rays: ColorRect
var dust: CPUParticles2D
var ui: PanelContainer
var title_pill: PanelContainer
var title_label: Label
var sun_icon: Control
var time_slider: HSlider
var time_label: Label
var rays_check: CheckButton
var rays_slider: HSlider
var patina_opt: OptionButton
var backdrop_opt: OptionButton
var turn_slider: HSlider
var lamp_check: CheckButton
var snap_button: Button
var close_button: Button
var status_label: Label
var file_dialog: FileDialog
var _glow_tex: GradientTexture2D


## Reads the design from a DesignCanvas (pieces, glass, foil, hardware). Call before or after adding.
func setup(c: Node) -> void:
	canvas = c
	_collect()
	if is_inside_tree():
		_apply_all()


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	focus_mode = Control.FOCUS_ALL
	_build()
	resized.connect(_relayout)
	_apply_all()


func _build() -> void:
	vp = SubViewport.new()
	vp.name = "PanelViewport"
	vp.transparent_bg = true
	vp.disable_3d = true
	vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(vp)
	art = GalleryPanelArt.new()
	vp.add_child(art)

	stage = Control.new()
	stage.name = "Stage"
	stage.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	stage.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stage.draw.connect(_draw_stage)
	add_child(stage)

	var add_mat := CanvasItemMaterial.new()
	add_mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	glow = Control.new()
	glow.name = "Glow"
	glow.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	glow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	glow.material = add_mat
	glow.draw.connect(_draw_glow)
	add_child(glow)

	rays = ColorRect.new()
	rays.name = "GodRays"
	rays.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	rays.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sm := ShaderMaterial.new()
	sm.shader = load(RAYS_SHADER) as Shader
	rays.material = sm
	add_child(rays)

	dust = CPUParticles2D.new()
	dust.name = "Dust"
	dust.material = add_mat
	dust.amount = 70
	dust.lifetime = 9.0
	dust.preprocess = 9.0
	dust.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	dust.direction = Vector2(0.3, 1)
	dust.spread = 180.0
	dust.gravity = Vector2(0, 2)
	dust.initial_velocity_min = 2.0
	dust.initial_velocity_max = 7.0
	dust.scale_amount_min = 1.5
	dust.scale_amount_max = 3.0
	var ramp := Gradient.new()
	ramp.set_color(0, Color(1, 0.95, 0.8, 0.0))
	ramp.set_color(1, Color(1, 0.95, 0.8, 0.0))
	ramp.add_point(0.25, Color(1, 0.95, 0.8, 0.55))
	ramp.add_point(0.75, Color(1, 0.95, 0.8, 0.4))
	dust.color_ramp = ramp
	add_child(dust)

	_glow_tex = GradientTexture2D.new()
	_glow_tex.fill = GradientTexture2D.FILL_RADIAL
	_glow_tex.fill_from = Vector2(0.5, 0.5)
	_glow_tex.fill_to = Vector2(1.0, 0.5)
	_glow_tex.width = 128
	_glow_tex.height = 128
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1))
	g.set_color(1, Color(1, 1, 1, 0))
	g.add_point(0.35, Color(1, 1, 1, 0.45))
	_glow_tex.gradient = g

	_build_ui()


func _hud_panel() -> PanelContainer:
	var p := PanelContainer.new()
	p.theme_type_variation = "HudPanel"
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.07, 0.08, 0.11, 0.78)
	sb.border_color = INK
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(10)
	sb.set_content_margin_all(8)
	sb.content_margin_left = 12
	sb.content_margin_right = 12
	p.add_theme_stylebox_override("panel", sb)
	return p


func _lbl(text: String, row: Control) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_color_override("font_color", Color("#e8ecf2"))
	l.add_theme_font_size_override("font_size", 13)
	row.add_child(l)
	return l


func _slider(row: Control, lo: float, hi: float, step: float, v: float, w: float, tip: String) -> HSlider:
	var s := HSlider.new()
	s.min_value = lo
	s.max_value = hi
	s.step = step
	s.value = v
	s.custom_minimum_size = Vector2(w, 20)
	s.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	s.focus_mode = Control.FOCUS_NONE
	s.tooltip_text = tip
	row.add_child(s)
	return s


func _build_ui() -> void:
	title_pill = _hud_panel()
	title_pill.name = "GalleryTitle"
	title_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	title_pill.position = Vector2(16, 14)
	title_label = Label.new()
	title_label.add_theme_color_override("font_color", Color("#e8ecf2"))
	title_label.add_theme_font_size_override("font_size", 14)
	title_pill.add_child(title_label)
	add_child(title_pill)

	ui = _hud_panel()
	ui.name = "GalleryControls"
	ui.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(ui)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 6)
	ui.add_child(col)
	var r1 := HBoxContainer.new()
	r1.add_theme_constant_override("separation", 8)
	col.add_child(r1)
	sun_icon = Control.new()
	sun_icon.name = "SunIcon"
	sun_icon.custom_minimum_size = Vector2(30, 30)
	sun_icon.draw.connect(_draw_sun_icon)
	r1.add_child(sun_icon)
	time_slider = _slider(r1, 5.0, 23.5, 0.05, hour, 300, "Time of day: dawn, noon, golden hour, dusk, night (lamp)")
	time_slider.name = "TimeSlider"
	time_slider.value_changed.connect(func(v: float) -> void: set_time_of_day(v))
	time_label = _lbl("", r1)
	time_label.custom_minimum_size.x = 150
	for pname in ["dawn", "noon", "golden", "dusk", "night"]:
		var b := Button.new()
		b.text = "Golden" if pname == "golden" else pname.capitalize()
		b.theme_type_variation = "SmallButton"
		b.focus_mode = Control.FOCUS_NONE
		b.tooltip_text = "Jump to %s" % ("golden hour" if pname == "golden" else pname)
		b.pressed.connect(func() -> void: set_time_of_day(pname))
		r1.add_child(b)
	r1.add_child(VSeparator.new())
	_lbl("Sun angle", r1)
	turn_slider = _slider(r1, -45.0, 45.0, 1.0, 0.0, 120, "Turn the sun left or right")
	turn_slider.name = "TurnSlider"
	turn_slider.value_changed.connect(func(v: float) -> void: set_sun_turn(v))

	var r2 := HBoxContainer.new()
	r2.add_theme_constant_override("separation", 8)
	col.add_child(r2)
	rays_check = CheckButton.new()
	rays_check.text = "God rays"
	rays_check.focus_mode = Control.FOCUS_NONE
	rays_check.button_pressed = rays_on
	rays_check.add_theme_color_override("font_color", Color("#e8ecf2"))
	rays_check.toggled.connect(func(on: bool) -> void: set_god_rays(on))
	r2.add_child(rays_check)
	rays_slider = _slider(r2, 0.0, 1.5, 0.05, rays_strength, 110, "God ray strength")
	rays_slider.name = "RaysSlider"
	rays_slider.value_changed.connect(func(v: float) -> void: set_god_rays(rays_on, v))
	r2.add_child(VSeparator.new())
	_lbl("Solder", r2)
	patina_opt = OptionButton.new()
	patina_opt.focus_mode = Control.FOCUS_NONE
	for k in GalleryLight.PATINAS:
		patina_opt.add_item(GalleryLight.PATINAS[k].name)
		patina_opt.set_item_metadata(patina_opt.item_count - 1, k)
	patina_opt.item_selected.connect(func(i: int) -> void: set_patina(str(patina_opt.get_item_metadata(i))))
	r2.add_child(patina_opt)
	_lbl("Backdrop", r2)
	backdrop_opt = OptionButton.new()
	backdrop_opt.focus_mode = Control.FOCUS_NONE
	for k in GalleryLight.BACKDROPS:
		backdrop_opt.add_item(GalleryLight.BACKDROPS[k])
		backdrop_opt.set_item_metadata(backdrop_opt.item_count - 1, k)
	backdrop_opt.item_selected.connect(func(i: int) -> void: set_backdrop(str(backdrop_opt.get_item_metadata(i))))
	r2.add_child(backdrop_opt)
	lamp_check = CheckButton.new()
	lamp_check.text = "Lamp"
	lamp_check.tooltip_text = "Room lamp after dark (opal glows, cathedral glass goes dark)"
	lamp_check.focus_mode = Control.FOCUS_NONE
	lamp_check.button_pressed = lamp_on
	lamp_check.add_theme_color_override("font_color", Color("#e8ecf2"))
	lamp_check.toggled.connect(func(on: bool) -> void:
		lamp_on = on
		_apply_light())
	r2.add_child(lamp_check)
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	r2.add_child(sp)
	status_label = _lbl("Esc closes", r2)
	status_label.add_theme_color_override("font_color", Color("#9aa4b2"))
	snap_button = Button.new()
	snap_button.name = "Snapshot"
	snap_button.text = "Snapshot"
	snap_button.icon = Ribbon.icon("photo")
	snap_button.focus_mode = Control.FOCUS_NONE
	snap_button.tooltip_text = "Save this view as a PNG (also kept in user://snapshots)"
	snap_button.pressed.connect(_on_snapshot_pressed)
	r2.add_child(snap_button)
	close_button = Button.new()
	close_button.name = "Close"
	close_button.text = "Close"
	close_button.focus_mode = Control.FOCUS_NONE
	close_button.tooltip_text = "Back to the bench (Esc)"
	close_button.pressed.connect(close)
	r2.add_child(close_button)
	ui.resized.connect(_place_ui)


# ---------- public API ----------

## Hour (5..23.5) or a preset name: dawn, morning, noon, afternoon, golden, dusk, night.
func set_time_of_day(h: Variant) -> void:
	hour = clampf(GalleryLight.hour_of(h), 0.0, 23.99)
	if time_slider and absf(time_slider.value - hour) > 0.01:
		time_slider.set_value_no_signal(hour)
	_apply_light()


func set_sun_turn(deg: float) -> void:
	turn_deg = clampf(deg, -45.0, 45.0)
	if turn_slider and absf(turn_slider.value - turn_deg) > 0.01:
		turn_slider.set_value_no_signal(turn_deg)
	_update_lights()


func set_god_rays(on: bool, strength := -1.0) -> void:
	rays_on = on
	if strength >= 0.0:
		rays_strength = strength
	if rays_check and rays_check.button_pressed != on:
		rays_check.set_pressed_no_signal(on)
	if rays_slider and strength >= 0.0 and absf(rays_slider.value - strength) > 0.001:
		rays_slider.set_value_no_signal(strength)
	_update_lights()


func set_patina(id: String) -> void:
	if not GalleryLight.PATINAS.has(id):
		return
	patina = id
	if patina_opt:
		patina_opt.select(GalleryLight.PATINAS.keys().find(id))
	_apply_light()


func set_backdrop(id: String) -> void:
	if not GalleryLight.BACKDROPS.has(id):
		return
	backdrop = id
	if backdrop_opt:
		backdrop_opt.select(GalleryLight.BACKDROPS.keys().find(id))
	_relayout()
	_apply_light()


## Current sky colors (see GalleryLight.sky()).
func sky_colors() -> Dictionary:
	return sky_now


## The god-ray shader parameter (0 when rays are off or the sun is down).
func rays_param() -> float:
	var m := rays.material as ShaderMaterial if rays else null
	return float(m.get_shader_parameter("strength")) if m else 0.0


func close() -> void:
	if not visible:
		return
	hide()
	closed.emit()
	queue_free()


## Saves the current view as a PNG. Empty path = user://snapshots/gallery_<time>.png.
func snapshot(to_path := "") -> String:
	var img: Image = await capture()
	if img == null or img.is_empty():
		return ""
	var path := to_path
	if path == "":
		DirAccess.make_dir_recursive_absolute(SNAP_DIR)
		path = "%s/gallery_%s.png" % [SNAP_DIR, Time.get_datetime_string_from_system().replace(":", "-")]
	if img.save_png(path) != OK:
		return ""
	snapshot_saved.emit(path)
	return path


## The view as an Image (without the controls). Falls back to a plain CPU render
## when the renderer gives no pixels (headless runs).
func capture() -> Image:
	if DisplayServer.get_name() != "headless" and is_inside_tree():
		ui.visible = false
		title_pill.visible = false
		await RenderingServer.frame_post_draw
		var full := get_viewport().get_texture().get_image()
		ui.visible = true
		title_pill.visible = true
		if full != null and not full.is_empty():
			var r := Rect2i(get_global_rect()).intersection(Rect2i(Vector2i.ZERO, full.get_size()))
			return full.get_region(r) if r.size.x > 0 and r.size.y > 0 else full
	return render_cpu(Vector2i(maxi(64, int(size.x / 2.0)), maxi(48, int(size.y / 2.0))))


## Software render of sky + lit panel, used when no GPU image is available.
func render_cpu(px: Vector2i) -> Image:
	var img := Image.create(px.x, px.y, false, Image.FORMAT_RGBA8)
	var s := sky_now if not sky_now.is_empty() else GalleryLight.sky(hour)
	for y in px.y:
		var c: Color = Color(s.zenith).lerp(Color(s.horizon), float(y) / px.y)
		for x in px.x:
			img.set_pixel(x, y, c)
	var k := Vector2(px) / size if size.x > 0 and size.y > 0 else Vector2.ONE
	var pr := Rect2(panel_rect.position * k, panel_rect.size * k)
	var tex_px := art.texture_size() if art else Vector2i(1, 1)
	for i in glass_pieces.size():
		var poly: PackedVector2Array = glass_pieces[i].poly
		var sp := PackedVector2Array()
		for q in poly:
			var t := art.to_px(q) / Vector2(tex_px)
			sp.append(pr.position + t * pr.size)
		if sp.size() < 3:
			continue
		var bb := Rect2(sp[0], Vector2.ZERO)
		for q in sp:
			bb = bb.expand(q)
		var col: Color = lit_colors[i] if i < lit_colors.size() else Color.GRAY
		for y in range(maxi(0, int(bb.position.y)), mini(px.y, int(bb.end.y) + 1)):
			for x in range(maxi(0, int(bb.position.x)), mini(px.x, int(bb.end.x) + 1)):
				if Geometry2D.is_point_in_polygon(Vector2(x + 0.5, y + 0.5), sp):
					img.set_pixel(x, y, col)
	return img


# ---------- data ----------

func _collect() -> void:
	glass_pieces = []
	if canvas == null:
		return
	var proj: ProjectData = canvas.project
	panel_w = proj.width_in
	panel_h = proj.height_in
	hw = Hardware.from_json(proj.hardware, panel_w, panel_h) if not proj.hardware.is_empty() else Hardware.default_model(panel_w, panel_h)
	var pieces: Array = canvas.pieces
	var res := GlassAssign.resolve(pieces, proj.glass_assignments)
	for i in pieces.size():
		var poly: PackedVector2Array = pieces[i].poly
		var a: Dictionary = res.get(i, {})
		var info: Dictionary = canvas.glass_info(str(a.get("glass_id", ""))) if not a.is_empty() else {}
		if info.is_empty():
			info = CLEAR_GLASS
		var marks := GalleryPanelArt.texture_marks(poly, info, float(a.get("grain_deg", 0.0)), i)
		glass_pieces.append({"poly": poly, "glass": Color.from_string(str(info.get("color", "#888888")), Color.GRAY),
			"opacity": str(info.get("opacity", "opaque")), "lines": marks.lines, "dots": marks.dots,
			"name": str(info.get("name", "Clear"))})
	if title_label:
		title_label.text = "Gallery   %s   %s x %s in   %d pieces" % [proj.name, String.num(panel_w, 2), String.num(panel_h, 2), pieces.size()]


## The panel's real outer edge when it is not the full rectangle (a design floating in the canvas
## whose background the panel-shape rule dropped), else empty.
func _shaped_outline() -> PackedVector2Array:
	if canvas == null or canvas.pieces.is_empty():
		return PackedVector2Array()
	var o: PackedVector2Array = preload("res://scripts/pieces.gd").outline(canvas.pieces)
	var r := Rect2(o[0], Vector2.ZERO) if not o.is_empty() else Rect2()
	for p in o:
		r = r.expand(p)
	if o.size() == 4 and r.position.is_zero_approx() and r.size.is_equal_approx(Vector2(panel_w, panel_h)):
		return PackedVector2Array()
	return o


## Visible solder line width (in) for a foil width like "7/32": the foil on both edges minus 1/8 in glass, plus the gap.
static func bead_width(foil: String) -> float:
	var f := 0.21875
	var parts := foil.split("/")
	if parts.size() == 2 and float(parts[1]) > 0.0:
		f = float(parts[0]) / float(parts[1])
	elif foil.is_valid_float():
		f = float(foil)
	return maxf(0.06, f - 0.125 + 0.04)


func _apply_all() -> void:
	if art == null:
		return
	_collect()
	var foil := str(canvas.project.foil) if canvas else "7/32"
	art.panel_size = Vector2(panel_w, panel_h)
	art.outline = _shaped_outline()
	art.frame_in = Hardware.frame_width(hw) if not hw.is_empty() else 0.0
	art.bead_in = bead_width(foil)
	var long_side := maxf(panel_w, panel_h) + art.frame_in * 2.0
	art.ppi = clampf(1000.0 / maxf(1.0, long_side), 16.0, 140.0)
	art.pad = maxf(6.0, art.bead_in * art.ppi * 1.2)
	vp.size = art.texture_size()
	_relayout()
	_apply_light()


## Lit color for every piece at the current time, backdrop and lamp.
func _compute_colors() -> void:
	sky_now = GalleryLight.sky(hour)
	var back := _back_light()
	var room := GalleryLight.room_light(sky_now, lamp_on)
	lit_colors = []
	for gp in glass_pieces:
		lit_colors.append(GalleryLight.transmitted(gp.glass, gp.opacity, back, room))


func _back_light() -> Color:
	match backdrop:
		"lightbox":
			return Color(1.0, 0.98, 0.94)
		"wall":
			var a: Color = sky_now.ambient
			return Color(a.r * 0.12, a.g * 0.12, a.b * 0.12)
	return GalleryLight.back_light(sky_now)


func _apply_light() -> void:
	if art == null:
		return
	_compute_colors()
	var pcs: Array = []
	for i in glass_pieces.size():
		var gp: Dictionary = glass_pieces[i]
		pcs.append({"poly": gp.poly, "color": lit_colors[i], "opacity": gp.opacity, "lines": gp.lines, "dots": gp.dots})
	art.pieces = pcs
	art.patina = patina
	var room := GalleryLight.room_light(sky_now, lamp_on)
	art.light_level = clampf(maxf(float(sky_now.intensity), (room.r + room.g + room.b) / 3.0), 0.0, 1.0)
	art.base_color = GalleryLight.transmitted(Color(CLEAR_GLASS.color), "clear", _back_light(), room)
	art.queue_redraw()
	vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	if time_label:
		time_label.text = GalleryLight.label(hour)
	_update_lights()
	stage.queue_redraw()


# ---------- layout ----------

## Inches the panel + chain occupy: x from -frame to w + frame, y from -frame to the nail.
func _content_box() -> Rect2:
	var fw: float = art.frame_in if art else 0.0
	var top := panel_h + fw
	if backdrop != "lightbox" and not hw.is_empty():
		var cp := Hardware.chain_path(hw)
		if bool(cp.has_apex):
			top = maxf(top, Vector2(cp.apex).y + 0.4)
		for e in cp.points:
			top = maxf(top, Vector2(e.pos).y + 0.3)
	return Rect2(-fw, -fw, panel_w + 2.0 * fw, top + fw)


func _window_rect() -> Rect2:
	var W := size.x
	var H := size.y
	var cb := _content_box()
	var wh := H * 0.54
	var ww := clampf(wh * cb.size.x / cb.size.y * 1.25, H * 0.38, W * 0.5)
	return Rect2(W * 0.5 - ww * 0.5, H * 0.07, ww, wh)


func _relayout() -> void:
	if art == null or size.x < 10.0:
		return
	var W := size.x
	var H := size.y
	var cb := _content_box()
	var area: Rect2
	match backdrop:
		"window":
			floor_y = H * 0.7
			area = _window_rect().grow(-_window_rect().size.x * 0.1)
		"garden":
			floor_y = H * 0.68
			area = Rect2(W * 0.3, H * 0.12, W * 0.4, H * 0.5)
		"lightbox":
			floor_y = H * 0.76
			area = Rect2(W * 0.5 - H * 0.28, H * 0.1, H * 0.56, H * 0.56)
		_:
			floor_y = H * 0.76
			area = Rect2(W * 0.3, H * 0.12, W * 0.4, H * 0.5)
	_screen_ppi = minf(area.size.x / cb.size.x, area.size.y / cb.size.y)
	var content_px := cb.size * _screen_ppi
	var origin := Vector2(area.get_center().x - content_px.x * 0.5, area.get_center().y - content_px.y * 0.5)
	if backdrop == "window" or backdrop == "garden":
		origin.y = area.position.y + (area.size.y - content_px.y) * 0.25
	# texture px -> screen: the texture holds the panel + frame + pad
	var k := _screen_ppi / art.ppi
	var tex_sz := Vector2(art.texture_size()) * k
	var bottom_left := origin + Vector2(-cb.position.x, cb.end.y) * _screen_ppi  # panel (0,0) on screen
	var tex_origin := bottom_left - (art.to_px(Vector2.ZERO)) * k
	panel_rect = Rect2(tex_origin, tex_sz)
	_place_ui()
	_update_lights()
	stage.queue_redraw()


func _place_ui() -> void:
	if ui == null:
		return
	ui.reset_size()
	ui.position = Vector2((size.x - ui.size.x) * 0.5, size.y - ui.size.y - 16.0)


## Panel inches -> stage pixels.
func p2s(p: Vector2) -> Vector2:
	var k := _screen_ppi / art.ppi
	return panel_rect.position + art.to_px(p) * k


# ---------- lights (cheap, per frame) ----------

func _sun_dir() -> Vector2:
	var az := deg_to_rad(GalleryLight.sun_azimuth(hour, turn_deg))
	var el := deg_to_rad(maxf(4.0, float(sky_now.get("elevation_deg", 30.0))))
	return Vector2(sin(az), el)


func _throw() -> float:
	if backdrop == "wall" or sky_now.is_empty():
		return 0.0
	if backdrop == "lightbox":
		return 0.35
	return float(sky_now.intensity) * clampf(float(sky_now.elevation_deg) / 6.0, 0.0, 1.0)


func _update_lights() -> void:
	if rays == null or sky_now.is_empty() or size.x < 10.0:
		return
	var m := rays.material as ShaderMaterial
	var sd := _sun_dir()
	var pc := panel_rect.get_center() / size
	var lp := Vector2(pc.x + sd.x * 0.16, pc.y - clampf(tan(sd.y) * 0.3, 0.06, 1.2))
	if backdrop == "lightbox":
		lp = pc + Vector2(0.0, -0.02)
	var st := rays_strength * _throw() if rays_on else 0.0
	m.set_shader_parameter("panel_tex", vp.get_texture())
	m.set_shader_parameter("panel_rect", Vector4(panel_rect.position.x / size.x, panel_rect.position.y / size.y, panel_rect.size.x / size.x, panel_rect.size.y / size.y))
	m.set_shader_parameter("light_pos", lp)
	m.set_shader_parameter("strength", st)
	m.set_shader_parameter("aspect", size.x / size.y)
	m.set_shader_parameter("floor_y", floor_y / size.y)
	m.set_shader_parameter("reach", 0.5 if backdrop == "lightbox" else 0.85)
	var sun: Color = Color(sky_now.sun)
	m.set_shader_parameter("tint", sun.lerp(Color.WHITE, 0.3))
	rays.visible = st > 0.001
	dust.emitting = dust_on and st > 0.05
	dust.visible = dust.emitting
	if dust.visible:
		var below := Rect2(panel_rect.position.x - panel_rect.size.x * 0.2, panel_rect.position.y, panel_rect.size.x * 1.4, floor_y - panel_rect.position.y)
		dust.position = below.get_center() + Vector2(-sd.x * panel_rect.size.x * 0.4, panel_rect.size.y * 0.25)
		dust.emission_rect_extents = below.size * 0.5
		dust.modulate = Color(sun, clampf(st * 0.9, 0.0, 1.0))
	glow.queue_redraw()


func _process(delta: float) -> void:
	_t += delta
	if sun_icon:
		sun_icon.queue_redraw()
	if rays and rays.visible:
		(rays.material as ShaderMaterial).set_shader_parameter("time_s", _t)
	if bool(sky_now.get("lamp", false)) and lamp_on and glow:
		glow.queue_redraw()  # lamp flicker


func _input(event: InputEvent) -> void:
	var k := event as InputEventKey
	if k and k.pressed and not k.echo and k.keycode == KEY_ESCAPE and visible:
		get_viewport().set_input_as_handled()
		close()


# ---------- snapshot UI ----------

func _on_snapshot_pressed() -> void:
	var img: Image = await capture()
	if img == null or img.is_empty():
		status_label.text = "Snapshot failed"
		return
	DirAccess.make_dir_recursive_absolute(SNAP_DIR)
	var path := "%s/gallery_%s.png" % [SNAP_DIR, Time.get_datetime_string_from_system().replace(":", "-")]
	img.save_png(path)
	status_label.text = "Saved to snapshots"
	_pending_image = img
	if file_dialog == null:
		file_dialog = FileDialog.new()
		file_dialog.file_mode = FileDialog.FILE_MODE_SAVE_FILE
		file_dialog.access = FileDialog.ACCESS_FILESYSTEM
		file_dialog.filters = PackedStringArray(["*.png ; PNG image"])
		file_dialog.title = "Save snapshot as"
		file_dialog.file_selected.connect(func(p: String) -> void:
			if _pending_image and _pending_image.save_png(p) == OK:
				status_label.text = "Saved " + p.get_file()
				snapshot_saved.emit(p))
		add_child(file_dialog)
	file_dialog.current_file = path.get_file()
	file_dialog.popup_centered_ratio(0.6)


# ---------- drawing ----------

func _lit(c: Color, extra := 1.0) -> Color:
	var a: Color = GalleryLight.room_light(sky_now, lamp_on)
	if backdrop == "garden":
		var b := GalleryLight.back_light(sky_now)
		a = Color(maxf(a.r, b.r), maxf(a.g, b.g), maxf(a.b, b.b))
	elif lamp_on and bool(sky_now.get("lamp", false)):
		extra *= 0.68  # a lamp lights the glass up close; the far wall stays dusky
	return Color(clampf(c.r * a.r * 1.15 * extra, 0, 1), clampf(c.g * a.g * 1.15 * extra, 0, 1), clampf(c.b * a.b * 1.15 * extra, 0, 1))


func _vgrad(r: Rect2, top: Color, bottom: Color, on: CanvasItem = null) -> void:
	var ci: CanvasItem = on if on else stage
	ci.draw_polygon(PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]),
		PackedColorArray([top, top, bottom, bottom]))


func _ink_rect(r: Rect2, fill: Color, w := 3.0) -> void:
	stage.draw_rect(r, fill)
	stage.draw_rect(r, INK, false, w)


func _draw_stage() -> void:
	if sky_now.is_empty():
		return
	match backdrop:
		"window": _draw_room_window()
		"garden": _draw_garden()
		"lightbox": _draw_lightbox()
		_: _draw_room_wall()
	if backdrop != "lightbox":
		_draw_chain()
	if vp:
		stage.draw_texture_rect(vp.get_texture(), panel_rect, false)


func _draw_sky(r: Rect2) -> void:
	var s := sky_now
	_vgrad(Rect2(r.position, Vector2(r.size.x, r.size.y * 0.7)), s.zenith, Color(s.zenith).lerp(Color(s.horizon), 0.75))
	_vgrad(Rect2(r.position + Vector2(0, r.size.y * 0.7), Vector2(r.size.x, r.size.y * 0.3)), Color(s.zenith).lerp(Color(s.horizon), 0.75), s.horizon)
	if bool(s.night):
		var rng := RandomNumberGenerator.new()
		rng.seed = 42
		for i in 60:
			var p := r.position + Vector2(rng.randf(), rng.randf() * 0.7) * r.size
			var b := rng.randf_range(0.4, 1.0)
			stage.draw_rect(Rect2(p.floor(), Vector2(2, 2)), Color(1, 1, 0.9, b))
		var mp := r.position + r.size * Vector2(0.78, 0.16)
		var mr := minf(r.size.x, r.size.y) * 0.05
		stage.draw_circle(mp, mr, Color("#f3efd8"))
		stage.draw_circle(mp + Vector2(mr * 0.45, -mr * 0.2), mr * 0.85, s.zenith)
	else:
		var sp := _sun_screen(r)
		var sr := minf(r.size.x, r.size.y) * 0.045
		var sun: Color = s.sun
		stage.draw_circle(sp, sr * 1.6, Color(sun, 0.25))
		stage.draw_circle(sp, sr, sun.lightened(0.3))
		stage.draw_arc(sp, sr, 0, TAU, 24, Color(sun.darkened(0.3), 0.8), 2.0)
	# distant hills, two flat layers
	var hz: Color = s.horizon
	var far := Color(hz.darkened(0.35), 1).lerp(Color(s.zenith), 0.25)
	var near := Color(GRASS.darkened(0.3)).lerp(hz, 0.25) * Color(float(s.intensity) * 0.7 + 0.3, float(s.intensity) * 0.7 + 0.3, float(s.intensity) * 0.7 + 0.3)
	_hills(r, 0.78, 0.07, 3.0, far)
	_hills(r, 0.86, 0.06, 5.0, Color(near, 1))


func _hills(r: Rect2, base: float, amp: float, freq: float, col: Color) -> void:
	var pts := PackedVector2Array()
	var n := 32
	for i in n + 1:
		var t := float(i) / n
		var y := base + sin(t * freq * TAU * 0.5 + base * 10.0) * amp * 0.6 + sin(t * freq * 1.7 * TAU * 0.5) * amp * 0.4
		pts.append(r.position + Vector2(t * r.size.x, y * r.size.y))
	pts.append(r.end)
	pts.append(Vector2(r.position.x, r.end.y))
	stage.draw_colored_polygon(pts, col)
	var top := pts.slice(0, n + 1)
	stage.draw_polyline(top, INK, 2.0)


func _sun_screen(r: Rect2) -> Vector2:
	var az := GalleryLight.sun_azimuth(hour, turn_deg)
	var el := float(sky_now.elevation_deg)
	return r.position + Vector2(0.5 + az / 130.0, 0.8 - el / 75.0) * r.size


func _draw_floor(y: float, col: Color) -> void:
	var W := size.x
	var H := size.y
	_vgrad(Rect2(0, y, W, H - y), _lit(col, 0.9), _lit(col.darkened(0.25)))
	var vpx := Vector2(W * 0.5, y - H * 0.9)
	var line := Color(_lit(col.darkened(0.45)), 0.9)
	for i in range(-14, 15):
		var bx := W * 0.5 + i * W * 0.085
		var a := Vector2(vpx.x + (bx - vpx.x) * ((y - vpx.y) / (H - vpx.y)), y)
		stage.draw_line(a, Vector2(bx, H), line, 2.0)
	stage.draw_line(Vector2(0, y), Vector2(W, y), INK, 3.0)


func _draw_room_window() -> void:
	var W := size.x
	var H := size.y
	stage.draw_rect(Rect2(0, 0, W, floor_y), _lit(WALL))
	var wy := floor_y - H * 0.13
	stage.draw_rect(Rect2(0, wy, W, floor_y - wy), _lit(WAINSCOT))
	stage.draw_line(Vector2(0, wy), Vector2(W, wy), INK, 3.0)
	stage.draw_rect(Rect2(0, wy - 6, W, 6), _lit(TRIM))
	stage.draw_line(Vector2(0, wy - 6), Vector2(W, wy - 6), INK, 2.0)
	_draw_floor(floor_y, WOOD)
	var wr := _window_rect()
	var trim := wr.grow(H * 0.03)
	_ink_rect(trim, _lit(TRIM))
	_draw_sky(wr)
	# sash bars behind the hanging panel, then the reveal shadow
	var bar := Color(_lit(TRIM).darkened(0.05))
	stage.draw_rect(Rect2(wr.position.x + wr.size.x * 0.5 - 5, wr.position.y, 10, wr.size.y), bar)
	stage.draw_rect(Rect2(wr.position.x, wr.position.y + wr.size.y * 0.5 - 5, wr.size.x, 10), bar)
	stage.draw_rect(Rect2(wr.position.x + wr.size.x * 0.5 - 5, wr.position.y, 10, wr.size.y), INK, false, 2.0)
	stage.draw_rect(Rect2(wr.position.x, wr.position.y + wr.size.y * 0.5 - 5, wr.size.x, 10), INK, false, 2.0)
	stage.draw_rect(wr, INK, false, 3.0)
	stage.draw_rect(Rect2(wr.position, Vector2(wr.size.x, 8)), Color(0, 0, 0, 0.25))
	var sill := Rect2(trim.position.x - H * 0.02, trim.end.y - 4, trim.size.x + H * 0.04, H * 0.025)
	_ink_rect(sill, _lit(TRIM))
	stage.draw_rect(Rect2(sill.position.x, sill.end.y, sill.size.x, 6), Color(0, 0, 0, 0.18))
	_draw_plant(Vector2(sill.position.x + sill.size.x * 0.12, sill.position.y), H * 0.07)
	if bool(sky_now.lamp) and lamp_on:
		_draw_lamp(Vector2(W * 0.82, floor_y))


func _draw_room_wall() -> void:
	var W := size.x
	var H := size.y
	stage.draw_rect(Rect2(0, 0, W, floor_y), _lit(WALL.darkened(0.04)))
	var ry := H * 0.06
	stage.draw_rect(Rect2(0, ry, W, 8), _lit(TRIM))
	stage.draw_rect(Rect2(0, ry, W, 8), INK, false, 2.0)
	var wy := floor_y - H * 0.13
	stage.draw_rect(Rect2(0, wy, W, floor_y - wy), _lit(WAINSCOT))
	stage.draw_line(Vector2(0, wy), Vector2(W, wy), INK, 3.0)
	_draw_floor(floor_y, WOOD)
	# panel shadow on the wall
	stage.draw_rect(Rect2(panel_rect.position + Vector2(10, 12), panel_rect.size), Color(0, 0, 0, 0.18))
	var tbl := Rect2(W * 0.12, floor_y - H * 0.2, W * 0.14, H * 0.025)
	_ink_rect(tbl, _lit(WOOD))
	_ink_rect(Rect2(tbl.position.x + 8, tbl.end.y, 10, floor_y - tbl.end.y), _lit(WOOD.darkened(0.2)))
	_ink_rect(Rect2(tbl.end.x - 18, tbl.end.y, 10, floor_y - tbl.end.y), _lit(WOOD.darkened(0.2)))
	_draw_plant(Vector2(tbl.get_center().x, tbl.position.y), H * 0.09)
	if bool(sky_now.lamp) and lamp_on:
		_draw_lamp(Vector2(W * 0.82, floor_y))


func _draw_garden() -> void:
	var W := size.x
	var H := size.y
	_draw_sky(Rect2(0, 0, W, floor_y + H * 0.02))
	_vgrad(Rect2(0, floor_y, W, H - floor_y), _lit(GRASS), _lit(GRASS.darkened(0.3)))
	stage.draw_line(Vector2(0, floor_y), Vector2(W, floor_y), INK, 3.0)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var flower := [Color("#f2b84b"), Color("#e86a7a"), Color("#f4efe4"), Color("#9b7fe0")]
	for i in 90:
		var p := Vector2(rng.randf() * W, floor_y + 6 + rng.randf() * (H - floor_y - 6))
		stage.draw_rect(Rect2(p.floor(), Vector2(3, 3)), _lit(flower[i % 4]))
	# arbor: two posts and a beam above the panel
	var pr := panel_rect
	var top := p2s(Vector2(0, _content_box().end.y)).y - 6.0
	var post_w := maxf(12.0, H * 0.018)
	var lx := pr.position.x - H * 0.08
	var rx := pr.end.x + H * 0.08
	var wood := _lit(WOOD)
	_ink_rect(Rect2(lx - post_w, top - post_w, post_w, floor_y - top + post_w + 6), wood)
	_ink_rect(Rect2(rx, top - post_w, post_w, floor_y - top + post_w + 6), wood)
	_ink_rect(Rect2(lx - post_w * 2.5, top - post_w * 1.6, rx - lx + post_w * 5, post_w * 1.1), wood.lightened(0.05))
	for i in 5:
		var x := lerpf(lx - post_w, rx + post_w, (i + 0.5) / 5.0)
		_ink_rect(Rect2(x - post_w * 0.3, top - post_w * 2.6, post_w * 0.6, post_w), wood.darkened(0.1))


func _draw_lightbox() -> void:
	var W := size.x
	var H := size.y
	stage.draw_rect(Rect2(0, 0, W, floor_y), _lit(Color("#4a4f5c")))
	for i in 9:  # pegboard
		for j in 6:
			stage.draw_rect(Rect2(W * 0.06 + i * W * 0.11, H * 0.08 + j * H * 0.11, 4, 4), _lit(Color("#2c3038")))
	_ink_rect(Rect2(0, floor_y, W, H - floor_y), _lit(WOOD))
	stage.draw_line(Vector2(0, floor_y + 10), Vector2(W, floor_y + 10), Color(INK, 0.4), 2.0)
	var box := panel_rect.grow(H * 0.04)
	_ink_rect(Rect2(box.position.x - 10, box.position.y - 10, box.size.x + 20, floor_y - box.position.y + 12), _lit(Color("#d9dde3")), 4.0)
	stage.draw_rect(box, Color("#fffdf6"))
	stage.draw_rect(box, INK, false, 3.0)
	_ink_rect(Rect2(box.position.x + box.size.x * 0.1, floor_y - 4, box.size.x * 0.8, 10), _lit(Color("#8a929e")))


func _draw_plant(base: Vector2, h: float) -> void:
	var pot := Rect2(base.x - h * 0.3, base.y - h * 0.45, h * 0.6, h * 0.45)
	var leaf := _lit(Color("#4f8f4a"))
	for a in [-0.9, -0.4, 0.0, 0.45, 0.9]:
		var tip := base + Vector2(sin(a) * h * 0.7, -h * 0.45 - cos(a) * h * 0.75)
		var mid := base + Vector2(0, -h * 0.4)
		var nrm := (tip - mid).orthogonal().normalized() * h * 0.12
		var leaf_poly := PackedVector2Array([mid, (mid + tip) * 0.5 + nrm, tip, (mid + tip) * 0.5 - nrm])
		stage.draw_colored_polygon(leaf_poly, leaf)
		leaf_poly.append(mid)
		stage.draw_polyline(leaf_poly, INK, 2.0)
	_ink_rect(pot, _lit(Color("#c46a3c")), 2.5)


func _draw_lamp(foot: Vector2) -> void:
	var H := size.y
	var h := H * 0.42
	var shade_top := foot + Vector2(0, -h)
	_ink_rect(Rect2(foot.x - H * 0.04, foot.y - 8, H * 0.08, 8), Color("#2a2d34"), 2.0)
	_ink_rect(Rect2(foot.x - 3, shade_top.y + H * 0.06, 6, h - H * 0.06 - 8), Color("#2a2d34"), 2.0)
	var sw := H * 0.07
	var shade := PackedVector2Array([shade_top + Vector2(-sw * 0.6, 0), shade_top + Vector2(sw * 0.6, 0),
		shade_top + Vector2(sw, H * 0.08), shade_top + Vector2(-sw, H * 0.08)])
	stage.draw_colored_polygon(shade, Color("#ffd99a"))
	shade.append(shade[0])
	stage.draw_polyline(shade, INK, 3.0)


func _draw_chain() -> void:
	if hw.is_empty():
		return
	var cp := Hardware.chain_path(hw)
	var mat := str(hw.chain.get("material", "brass"))
	var colors := {"brass": "#c9a24a", "copper": "#b8693a", "steel": "#b9bec6", "silver": "#c9ced6", "black": "#2a2a2a"}
	var lc := _lit(Color(colors.get(mat, "#c9a24a")), 1.4)
	var link := maxf(4.0, float(hw.chain.get("link_size_in", 0.35)) * _screen_ppi)
	for e in cp.points:
		var p := p2s(e.pos)
		var ang := float(e.angle) * -1.0
		var d := Vector2.from_angle(ang) * link * 0.5
		var flat := int(e.index) % 2 == 0
		if flat:
			stage.draw_line(p - d, p + d, INK, maxf(4.0, link * 0.45) + 2.0)
			stage.draw_line(p - d, p + d, lc, maxf(2.0, link * 0.45))
			stage.draw_line(p - d * 0.6, p + d * 0.6, Color(INK, 0.8), 1.5)
		else:
			stage.draw_line(p - d, p + d, INK, 4.0)
			stage.draw_line(p - d, p + d, lc.darkened(0.2), 2.0)
	if bool(cp.has_apex):
		var ap := p2s(cp.apex)
		stage.draw_circle(ap + Vector2(0, -2), 5, INK)
		stage.draw_circle(ap + Vector2(0, -2), 3, _lit(Color("#9aa2ad"), 1.3))
	for hk in hw.hooks:
		var hp := p2s(hk.pos)
		stage.draw_arc(hp + Vector2(0, -4), 5, 0, TAU, 12, INK, 4.0)
		stage.draw_arc(hp + Vector2(0, -4), 5, 0, TAU, 12, _lit(Color(GalleryLight.PATINAS[patina].base), 1.3), 2.0)


## Additive layer: colored light pool on the floor, sun glow in the window, lamp glow.
func _draw_glow() -> void:
	if sky_now.is_empty() or vp == null:
		return
	var thr := _throw()
	var sun: Color = sky_now.sun
	if (backdrop == "window" or backdrop == "garden") and thr > 0.01:
		_draw_pool(thr, sun)
		if backdrop == "window":
			var wr := _window_rect()
			var sp := _sun_screen(wr)
			if wr.has_point(sp):
				var gr := minf(wr.size.x, wr.size.y) * 0.16
				glow.draw_texture_rect(_glow_tex, Rect2(sp - Vector2.ONE * gr, Vector2.ONE * gr * 2.0), false, Color(sun, 0.35 * thr))
	if backdrop == "garden" and not bool(sky_now.night):
		var sp2 := _sun_screen(Rect2(0, 0, size.x, floor_y))
		var gr2 := size.y * 0.35
		glow.draw_texture_rect(_glow_tex, Rect2(sp2 - Vector2.ONE * gr2, Vector2.ONE * gr2 * 2.0), false, Color(sun, 0.4 * thr))
	if backdrop == "lightbox":
		var g := panel_rect.grow(size.y * 0.12)
		glow.draw_texture_rect(_glow_tex, g, false, Color(1, 0.97, 0.9, 0.35))
	if bool(sky_now.lamp) and lamp_on and (backdrop == "window" or backdrop == "wall"):
		var flick := 0.96 + 0.04 * sin(_t * 7.0) * sin(_t * 2.3)
		var c := Vector2(size.x * 0.82, floor_y - size.y * 0.38)
		var r := size.y * 0.55
		glow.draw_texture_rect(_glow_tex, Rect2(c - Vector2.ONE * r, Vector2.ONE * r * 2.0), false, Color(GalleryLight.LAMP, 0.45 * flick))
		var r2 := size.y * 0.1
		glow.draw_texture_rect(_glow_tex, Rect2(c - Vector2.ONE * r2, Vector2.ONE * r2 * 2.0), false, Color(1, 0.9, 0.7, 0.8 * flick))


## The panel's light projected onto the floor: flipped, skewed by the sun, blurred by jittered copies.
func _draw_pool(thr: float, sun: Color) -> void:
	var sd := _sun_dir()
	var cot := clampf(1.0 / tan(sd.y), 0.3, 2.0)
	var fk := 0.2
	var corners := [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]
	var pts := PackedVector2Array()
	var uvs := PackedVector2Array()
	for c in corners:
		var sp: Vector2 = panel_rect.position + panel_rect.size * c
		var hgt := maxf(0.0, floor_y - sp.y)
		var d := hgt * cot
		pts.append(Vector2(sp.x - d * sd.x * fk * 1.4, floor_y + d * fk))
		uvs.append(c)
	var tex := vp.get_texture()
	var taps := [Vector2.ZERO, Vector2(3, 1), Vector2(-3, -1), Vector2(1, -3), Vector2(-1, 3), Vector2(4, -3), Vector2(-4, 3)]
	var a := clampf(0.9 * thr, 0.0, 1.0) / taps.size() * 1.7
	var tint := Color(sun.lerp(Color.WHITE, 0.3), a)
	for t in taps:
		var q := PackedVector2Array()
		for p in pts:
			q.append(p + t * 1.6)
		glow.draw_polygon(q, PackedColorArray([tint, tint, tint, tint]), uvs, tex)


func _draw_sun_icon() -> void:
	var c := sun_icon.size * 0.5
	var s := sky_now if not sky_now.is_empty() else GalleryLight.sky(hour)
	var col: Color = Color(s.sun).lightened(0.2)
	if bool(s.night):
		sun_icon.draw_circle(c, 10, Color("#f3efd8"))
		sun_icon.draw_circle(c + Vector2(5, -3), 9, Color("#1d2233"))
		sun_icon.draw_arc(c, 10, 0, TAU, 20, INK, 2.0)
		var tw := 0.5 + 0.5 * sin(_t * 3.0)
		sun_icon.draw_rect(Rect2(c + Vector2(8, 4), Vector2(2, 2)), Color(1, 1, 0.9, tw))
		return
	var spin := _t * 0.6
	for i in 8:
		var d := Vector2.from_angle(spin + i * TAU / 8.0)
		var pulse := 1.0 + 0.12 * sin(_t * 2.0 + i)
		sun_icon.draw_line(c + d * 9.0, c + d * 13.0 * pulse, INK, 4.0)
		sun_icon.draw_line(c + d * 9.0, c + d * 13.0 * pulse, col, 2.0)
	sun_icon.draw_circle(c, 7, col)
	sun_icon.draw_arc(c, 7, 0, TAU, 20, INK, 2.0)
