class_name Ribbon
extends PanelContainer
## Compact one-row ribbon: small tab buttons, icon-only tools grouped by thin separators,
## and split buttons whose "+" badge (or right-click) opens a menu of tool variants.
## The chosen variant becomes the group's face and is remembered in settings.
## Position: Top / Bottom (one row) or Left / Right (a vertical strip of icon columns);
## the setting "ribbon_pos" is saved. The canvas fills the remaining space.

const ICON_DIR := "res://assets/icons/"
const BTN := 30         # tool button size (square)
const POSITIONS := ["top", "bottom", "left", "right"]
const POSITION_NAMES := ["Top", "Bottom", "Left", "Right"]
const COLUMNS := 2      # icon columns in the Left / Right strip

## kinds: tool (toggle in the tool group; "variants" makes it a split button), action,
## view (toggle), soon (placeholder), layer_combo and layer_toggle.
## Each variant: id (canvas tool id), name, key (hotkey, optional), icon (file id), glyph.
const TABS := [
	{"id": "home", "name": "Home", "panels": [
		{"id": "draw", "name": "Draw", "items": [
			{"id": "select", "name": "Cutter (select)", "key": "V", "kind": "tool", "glyph": "↖"},
			{"id": "line", "name": "Line", "key": "L", "kind": "tool", "glyph": "/"},
			{"id": "arc", "name": "Arc", "kind": "tool", "glyph": "◠", "variants": [
				{"id": "arc", "name": "Arc: 3-point", "key": "A", "icon": "arc", "glyph": "◠"},
				{"id": "arc_sce", "name": "Arc: start, center, end", "icon": "arc_sce", "glyph": "◠"},
				{"id": "arc_cse", "name": "Arc: center, start, end", "icon": "arc_cse", "glyph": "◠"},
			]},
			{"id": "circle", "name": "Circle", "kind": "tool", "glyph": "○", "variants": [
				{"id": "circle", "name": "Circle: center, radius", "key": "C", "icon": "circle", "glyph": "○"},
				{"id": "circle_d", "name": "Circle: center, diameter", "icon": "circle_diameter", "glyph": "⊘"},
				{"id": "circle_2p", "name": "Circle: 2-point", "icon": "circle_2pt", "glyph": "○"},
				{"id": "circle_3p", "name": "Circle: 3-point", "icon": "circle_3pt", "glyph": "○"},
				{"id": "circle_ttr", "name": "Circle: tangent, tangent, radius", "icon": "circle_ttr", "glyph": "○"},
			]},
			{"id": "box", "name": "Box", "kind": "tool", "glyph": "▭", "variants": [
				{"id": "box", "name": "Box: corner to corner", "key": "B", "icon": "box", "glyph": "▭"},
				{"id": "box_center", "name": "Box: from center", "icon": "box_center", "glyph": "▣"},
				{"id": "box_3p", "name": "Box: rotated (edge, then height)", "icon": "box_3pt", "glyph": "◇"},
				{"id": "polygon", "name": "Polygon: sides, center, radius (inscribed or circumscribed)", "key": "N", "icon": "polygon", "glyph": "⬡"},
			]},
			{"id": "spline", "name": "Spline", "key": "S", "kind": "tool", "glyph": "~"},
		]},
		{"id": "modify", "name": "Modify", "items": [
			{"id": "trim", "name": "Trim", "kind": "tool", "glyph": "✂", "variants": [
				{"id": "trim", "name": "Trim", "key": "T", "icon": "trim", "glyph": "✂"},
				{"id": "extend", "name": "Extend", "icon": "extend", "glyph": "⇥"},
			]},
			{"id": "mirror", "name": "Mirror", "key": "M", "kind": "tool", "glyph": "⇆"},
			{"id": "rotate", "name": "Rotate", "key": "Q", "kind": "tool", "glyph": "↻"},
			{"id": "scale", "name": "Scale", "key": "K", "kind": "tool", "glyph": "⤢"},
			{"id": "offset", "name": "Offset", "key": "O", "kind": "tool", "glyph": "◫"},
			{"id": "array", "name": "Array", "kind": "tool", "glyph": "▦", "variants": [
				{"id": "array", "name": "Array: rectangular", "key": "R", "icon": "array", "glyph": "▦"},
				{"id": "polar", "name": "Array: polar", "key": "P", "icon": "polar", "glyph": "✺"},
				{"id": "path_array", "name": "Array: along a path (line, arc or spline)", "icon": "path_array", "glyph": "⋯"},
			]},
			{"id": "fillet", "name": "Fillet", "kind": "tool", "glyph": "⌒", "variants": [
				{"id": "fillet", "name": "Fillet", "key": "F", "icon": "fillet", "glyph": "⌒"},
				{"id": "chamfer", "name": "Chamfer", "icon": "chamfer", "glyph": "⌟"},
			]},
			{"id": "erase", "name": "Erase selection", "key": "Del", "kind": "action", "icon": "trash", "glyph": "✕"},
		]},
		{"id": "layers", "name": "Layers", "items": [
			{"id": "layer_combo", "name": "Layer", "tip": "Current layer", "kind": "layer_combo"},
			{"id": "layer_panel", "name": "Layer panel", "tip": "Show or hide the layer list in the side panel", "kind": "layer_toggle", "icon": "layer"},
		]},
		{"id": "utilities", "name": "Measure", "items": [
			{"id": "measure", "name": "Measure", "kind": "tool", "glyph": "↔", "variants": [
				{"id": "dist", "name": "Measure: distance", "icon": "dist", "glyph": "↔"},
				{"id": "radius", "name": "Measure: radius", "icon": "radius", "glyph": "R"},
				{"id": "angle", "name": "Measure: angle", "icon": "angle", "glyph": "∠"},
				{"id": "area", "name": "Measure: area", "icon": "area", "glyph": "▣"},
			]},
		]},
		{"id": "view", "name": "View", "items": [
			{"id": "zoom_fit", "name": "Zoom to fit", "key": "Home", "kind": "action", "glyph": "□"},
			{"id": "grid", "name": "Grid", "key": "F7", "kind": "view", "glyph": "#"},
			{"id": "axes", "name": "Origin and axes", "key": "X", "kind": "view", "glyph": "+"},
			{"id": "fill", "name": "Piece fill", "key": "F6", "kind": "view", "glyph": "■"},
			{"id": "photo_insert", "name": "Insert photo", "tip": "Insert a photo to trace over (PHOTO). Hide or show it with H", "kind": "action", "icon": "photo", "glyph": "▨"},
			{"id": "trace_guides", "name": "Guides", "tip": "Trace guides: pick a simple preset design to trace over (GUIDES)", "kind": "action", "icon": "guides", "glyph": "◬"},
			{"id": "gallery", "name": "Gallery", "tip": "Preview the finished panel in light: time of day, god rays, patina (GALLERY)", "kind": "action", "icon": "gallery", "glyph": "▩"},
			{"id": "bench3d", "name": "3D bench", "tip": "See the pattern and cut glass on a 3D Homasote board or cutting mat; Esc returns (BENCH3D)", "kind": "action", "icon": "bench3d", "glyph": "◰"},
		]},
	]},
	{"id": "glass", "name": "Glass", "panels": [
		{"id": "glass", "name": "Glass", "items": [
			{"id": "glass", "name": "Assign glass", "tip": "Assign glass (click a piece; Shift+click picks, right-click clears)", "kind": "tool", "glyph": "◈"},
			{"id": "glass_library", "name": "Library", "tip": "Open the glass library", "kind": "action", "icon": "bench", "glyph": "▤"},
			{"id": "layout", "name": "Layout", "tip": "Lay the pieces out on glass sheets (step 4)", "kind": "action", "icon": "grid", "glyph": "▦"},
			{"id": "cut", "name": "Cut", "tip": "Cut queue: score and break each piece (Artisan mode)", "kind": "action", "icon": "trim", "glyph": "✂"},
		]},
	]},
	{"id": "more", "name": "More ▾", "panels": [
		{"id": "annotate", "name": "Annotation (TBD)", "items": [
			{"id": "text", "name": "Text", "kind": "soon", "glyph": "A"},
			{"id": "dim", "name": "Dimension", "kind": "soon", "glyph": "↔"},
			{"id": "leader", "name": "Leader", "kind": "soon", "glyph": "↗"},
			{"id": "dim_style", "name": "Dim style", "tip": "Dimension style", "kind": "soon", "glyph": "⚙"},
		]},
		{"id": "viewports", "name": "Viewports (TBD)", "items": [
			{"id": "new_viewport", "name": "Viewport", "tip": "New viewport", "kind": "soon", "icon": "viewport", "glyph": "◫"},
			{"id": "layout_tabs", "name": "Layouts", "tip": "Layout tabs", "kind": "soon", "glyph": "▭"},
			{"id": "model_paper", "name": "Model/Paper", "tip": "Model / Paper", "kind": "soon", "glyph": "⇄"},
		]},
	]},
]

var host: Control
var canvas: Node
var pos := "top"
var minimized := false
var tool_buttons := {}      # tool id (every variant too) -> Button (shared with the host)
var item_buttons := {}      # any item id -> Control
var items := {}             # item id -> definition
var group_variant := {}     # split group id -> active variant id
var variant_group := {}     # variant id -> split group id
var variant_defs := {}      # variant id -> definition
var variant_menu: PopupMenu
var variant_menu_group := ""
var panel_nodes := {}       # panel id -> Control (the panel's button row)
var panel_grids := {}       # panel id -> GridContainer
var panel_defs := {}        # panel id -> definition
var tab_buttons := {}       # tab id -> Button
var tab_boxes := {}         # tab id -> BoxContainer
var cur_tab := "home"
var layer_combo: OptionButton
var header: BoxContainer
var tab_flow: BoxContainer
var cluster: BoxContainer
var body: ScrollContainer
var min_button: Button
var holders := {}           # position -> container the ribbon is placed in
var holder: Control         # the current container
var _vseps: Array[Control] = []
var _hseps: Array[Control] = []
var _toggle_btns: Array[Button] = []  ## on/off view toggles (blue status style, not the tool accent)
var _group := ButtonGroup.new()
var _tab_group := ButtonGroup.new()


## Icon by id, or null when the file is missing (callers fall back to text).
static func icon(id: String) -> Texture2D:
	var p := ICON_DIR + id + ".svg"
	return load(p) as Texture2D if ResourceLoader.exists(p) else null


## Default variant for each split group: the first in its list.
static func default_variants() -> Dictionary:
	var d := {}
	for t in TABS:
		for p in t["panels"]:
			for it in p["items"]:
				if it.has("variants"):
					d[it["id"]] = it["variants"][0]["id"]
	return d


## Parse a saved variants string; unknown groups or variants fall back to defaults.
static func parse_variants(s: String) -> Dictionary:
	var d := default_variants()
	var v: Variant = JSON.parse_string(s) if s != "" else null
	if v is Dictionary:
		for t in TABS:
			for p in t["panels"]:
				for it in p["items"]:
					if not it.has("variants"):
						continue
					var want := String((v as Dictionary).get(it["id"], ""))
					for vd in it["variants"]:
						if vd["id"] == want:
							d[it["id"]] = want
	return d


func setup(p_host: Control, p_holders: Dictionary) -> void:
	host = p_host
	canvas = host.canvas
	holders = p_holders
	theme_type_variation = "RibbonBar"
	minimized = host._load_setting("ribbon_minimized", "false") == "true"
	group_variant = parse_variants(host._load_setting("ribbon_variants", ""))
	_build()
	canvas.layer_list_changed.connect(refresh_layers)
	_style_toggles()
	var d: String = host._load_setting("ribbon_pos", "top")
	set_position_mode(d if POSITIONS.has(d) else "top", false)
	for gid in group_variant:
		_show_variant(gid)
	refresh_layers()
	sync_view()


# ---------- building ----------

func _build() -> void:
	header = BoxContainer.new()
	header.add_theme_constant_override("separation", 4)
	add_child(header)
	# Tabs: small text buttons at the left of the row.
	tab_flow = BoxContainer.new()
	tab_flow.add_theme_constant_override("separation", 2)
	header.add_child(tab_flow)
	for t in TABS:
		var b := Button.new()
		b.theme_type_variation = "RibbonTab"
		b.text = t["name"]
		b.toggle_mode = true
		b.button_group = _tab_group
		b.focus_mode = Control.FOCUS_NONE
		b.button_pressed = t["id"] == cur_tab
		b.tooltip_text = t["name"] + (" (annotation and viewports, coming later)" if t["id"] == "more" else "")
		var tid: String = t["id"]
		b.pressed.connect(func() -> void: _pick_tab(tid))
		tab_flow.add_child(b)
		tab_buttons[tid] = b
	_sep(header)
	# Tool strip for the current tab; scrolls sideways only if the window is very narrow.
	body = ScrollContainer.new()
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	body.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	header.add_child(body)
	var stack := MarginContainer.new()
	stack.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_child(stack)
	for t in TABS:
		var box := BoxContainer.new()
		box.add_theme_constant_override("separation", 3)
		box.visible = t["id"] == cur_tab
		stack.add_child(box)
		tab_boxes[t["id"]] = box
		var first := true
		for p in t["panels"]:
			if not first:
				_sep(box)
			first = false
			box.add_child(_build_panel(p))
	cluster = BoxContainer.new()
	cluster.add_theme_constant_override("separation", 2)
	header.add_child(cluster)
	min_button = _small_button("", "Minimize the ribbon (Ctrl+0)")
	min_button.text = "▴"
	min_button.custom_minimum_size = Vector2(22, 22)
	min_button.pressed.connect(toggle_minimized)
	cluster.add_child(min_button)
	variant_menu = PopupMenu.new()
	variant_menu.add_theme_constant_override("icon_max_width", 20)
	variant_menu.id_pressed.connect(func(i: int) -> void: _on_variant_picked(i))
	add_child(variant_menu)


func _notification(what: int) -> void:
	if what == NOTIFICATION_THEME_CHANGED:
		_style_toggles.call_deferred()
		_sync_row_height.call_deferred()


## Every tab's tool row gets the height of the tallest one (Home's layer combo is a couple of
## pixels taller than the square buttons), so switching tabs or steps never moves the canvas.
func _sync_row_height() -> void:
	if body == null:
		return
	var h := 0.0
	if not is_vertical():
		for k in tab_boxes:
			h = maxf(h, (tab_boxes[k] as Control).get_combined_minimum_size().y)
	body.custom_minimum_size.y = h


## View toggles use the status "on" blue (SB_ON), so a lit toggle never looks like the
## active (accent filled) tool.
func _style_toggles() -> void:
	if host == null or not host.has_method("_box") or host.get("SB_ON") == null:
		return
	var on: Color = host.get("SB_ON")
	var ink: Color = host.get("INK") if host.get("INK") != null else Color.BLACK
	var txt := Color("0e1117") if on.get_luminance() > 0.45 else Color("f4f6fa")
	for b in _toggle_btns:
		b.add_theme_stylebox_override("pressed", host._box(on, ink, 2, 0, 2))
		b.add_theme_stylebox_override("hover_pressed", host._box(on.lightened(0.15), ink, 2, 0, 2))
		b.add_theme_color_override("font_pressed_color", txt)
		b.add_theme_color_override("font_hover_pressed_color", txt)
		b.add_theme_color_override("icon_pressed_color", txt)
		b.add_theme_color_override("icon_hover_pressed_color", txt)


## A thin separator that shows as a vertical rule in a row and a horizontal one in a strip.
func _sep(parent: Control) -> void:
	for pair in [[VSeparator.new(), _vseps], [HSeparator.new(), _hseps]]:
		var sp: Control = pair[0]
		sp.add_theme_constant_override("separation", 6)
		sp.mouse_filter = Control.MOUSE_FILTER_IGNORE
		parent.add_child(sp)
		(pair[1] as Array).append(sp)


func _small_button(text: String, tip: String) -> Button:
	var b := Button.new()
	b.theme_type_variation = "RibbonTab"
	b.text = text
	b.tooltip_text = tip
	b.focus_mode = Control.FOCUS_NONE
	return b


func _build_panel(p: Dictionary) -> Control:
	var g := GridContainer.new()
	g.columns = 99
	g.add_theme_constant_override("h_separation", 2)
	g.add_theme_constant_override("v_separation", 2)
	g.tooltip_text = p["name"]
	panel_nodes[p["id"]] = g
	panel_grids[p["id"]] = g
	panel_defs[p["id"]] = p
	for it in p["items"]:
		items[it["id"]] = it
		var c := _build_item(it)
		item_buttons[it["id"]] = c
		g.add_child(c)
	return g


func _tip(it: Dictionary) -> String:
	var t: String = it.get("tip", it["name"])
	if it.get("key", "") != "":
		t += " (%s)" % it["key"]
	if it["kind"] == "soon":
		t += " - coming later"
	return t


func _set_face(b: Button, icon_id: String, glyph: String) -> void:
	var tex := icon(icon_id)
	b.icon = tex
	b.text = "" if tex else glyph


func _build_item(it: Dictionary) -> Control:
	var id: String = it["id"]
	var kind: String = it["kind"]
	if kind == "layer_combo":
		layer_combo = OptionButton.new()
		layer_combo.custom_minimum_size = Vector2(112, BTN)
		layer_combo.add_theme_font_size_override("font_size", 12)
		layer_combo.clip_text = true
		layer_combo.fit_to_longest_item = false
		layer_combo.focus_mode = Control.FOCUS_NONE
		layer_combo.tooltip_text = _tip(it)
		layer_combo.item_selected.connect(func(i: int) -> void: canvas.set_current_layer(i))
		return layer_combo
	var b := Button.new()
	b.theme_type_variation = "RibbonButton"
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(BTN, BTN)
	b.tooltip_text = _tip(it)
	b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	b.vertical_icon_alignment = VERTICAL_ALIGNMENT_CENTER
	b.expand_icon = false
	_set_face(b, it.get("icon", id), it.get("glyph", "?"))
	match kind:
		"layer_toggle":
			_toggle_btns.append(b)
			b.toggle_mode = true
			b.button_pressed = true
			b.toggled.connect(func(_on: bool) -> void: host.ribbon_action(id))
		"tool":
			b.toggle_mode = true
			b.button_group = _group
			tool_buttons[id] = b
			if it.has("variants"):
				_make_split(b, it)
			else:
				b.pressed.connect(func() -> void: host.ribbon_tool(id))
		"view":
			_toggle_btns.append(b)
			b.toggle_mode = true
			b.toggled.connect(func(_on: bool) -> void: host.ribbon_action(id))
		"action":
			b.pressed.connect(func() -> void: host.ribbon_action(id))
		"soon":
			b.theme_type_variation = "RibbonSoon"
			b.self_modulate = Color(1, 1, 1, 0.8)
			var nm: String = it.get("tip", it["name"])
			b.pressed.connect(func() -> void: host.ribbon_note("Coming later: %s" % nm))
	return b


# ---------- split buttons (tool variants) ----------

func _make_split(b: Button, it: Dictionary) -> void:
	var gid: String = it["id"]
	for vd in it["variants"]:
		variant_group[vd["id"]] = gid
		variant_defs[vd["id"]] = vd
		tool_buttons[vd["id"]] = b
	b.pressed.connect(func() -> void: host.ribbon_tool(group_variant.get(gid, gid)))
	b.gui_input.connect(func(e: InputEvent) -> void:
		var mb := e as InputEventMouseButton
		if mb and mb.pressed and mb.button_index == MOUSE_BUTTON_RIGHT:
			open_variants(gid)
			b.accept_event())
	# The "+" badge in the bottom-right corner opens the variants menu.
	var badge := TextureRect.new()
	badge.name = "Badge"
	var tex := icon("expand_plus")
	if tex:
		badge.texture = tex
	badge.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	badge.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	badge.custom_minimum_size = Vector2(11, 11)
	badge.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	badge.offset_left = -12
	badge.offset_top = -12
	badge.offset_right = -1
	badge.offset_bottom = -1
	badge.mouse_filter = Control.MOUSE_FILTER_STOP
	badge.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	badge.tooltip_text = "More %s options" % String(it["name"]).to_lower()
	if tex == null:
		var l := Label.new()
		l.text = "+"
		l.add_theme_font_size_override("font_size", 11)
		l.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		badge.add_child(l)
	badge.gui_input.connect(func(e: InputEvent) -> void:
		var mb := e as InputEventMouseButton
		if mb and mb.pressed and mb.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]:
			open_variants(gid)
			badge.accept_event())
	b.add_child(badge)


## Open the variants menu for a split group under its button. Returns the menu.
func open_variants(gid: String) -> PopupMenu:
	var it: Dictionary = items[gid]
	variant_menu_group = gid
	variant_menu.clear()
	var vs: Array = it["variants"]
	for i in vs.size():
		var vd: Dictionary = vs[i]
		var label: String = vd["name"]
		if vd.get("key", "") != "":
			label += "   (%s)" % vd["key"]
		var cur: bool = vd["id"] == group_variant.get(gid, "")
		if cur:
			label = "✓ " + label  # current variant: check mark (no radio squares)
		var tex := icon(vd["icon"])
		if tex:
			variant_menu.add_icon_item(tex, label, i)
		else:
			variant_menu.add_item("%s  %s" % [vd.get("glyph", ""), label], i)
		variant_menu.set_item_metadata(variant_menu.get_item_index(i), cur)
	var b: Control = item_buttons[gid]
	if b.is_inside_tree():
		variant_menu.reset_size()
		var ms := Vector2(variant_menu.get_contents_minimum_size())
		var bp := b.get_screen_position()
		var at := bp + Vector2(0, b.size.y + 2)         # top: below the button
		match pos:
			"bottom": at = bp - Vector2(0, ms.y + 2)     # bottom: above it
			"left": at = bp + Vector2(b.size.x + 2, 0)   # left strip: to the right
			"right": at = bp - Vector2(ms.x + 2, 0)      # right strip: to the left
		var vp := b.get_viewport().get_visible_rect().size
		at = at.clamp(Vector2.ZERO, (vp - ms).max(Vector2.ZERO))
		variant_menu.position = Vector2i(at)
	variant_menu.reset_size()
	variant_menu.popup()
	return variant_menu


func _on_variant_picked(i: int) -> void:
	if variant_menu_group == "":
		return
	var vs: Array = items[variant_menu_group]["variants"]
	if i >= 0 and i < vs.size():
		choose_variant(variant_menu_group, vs[i]["id"])


## Make a variant the group's face, remember it, and activate that tool.
func choose_variant(gid: String, vid: String) -> void:
	if not variant_group.has(vid) or variant_group[vid] != gid:
		return
	_remember_variant(gid, vid)
	host.ribbon_tool(vid)


func _remember_variant(gid: String, vid: String) -> void:
	if group_variant.get(gid, "") == vid:
		return
	group_variant[gid] = vid
	_show_variant(gid)
	host._save_setting("ribbon_variants", JSON.stringify(group_variant))


func _show_variant(gid: String) -> void:
	var b := item_buttons.get(gid) as Button
	var vd: Dictionary = variant_defs.get(group_variant.get(gid, ""), {})
	if b == null or vd.is_empty():
		return
	_set_face(b, vd["icon"], vd.get("glyph", "?"))
	var t: String = vd["name"]
	if vd.get("key", "") != "":
		t += " (%s)" % vd["key"]
	b.tooltip_text = t + "\nRight-click or + for more options"


## The host calls this when the canvas tool changes (hotkeys, commands): a variant
## picked any way becomes its group's face.
func show_tool(t: String) -> void:
	if t == "trim" and canvas and canvas.get("extend_mode"):
		t = "extend"
	if variant_group.has(t):
		_remember_variant(variant_group[t], t)


## The id the group's button currently shows (its active variant), or the item id.
func face_of(gid: String) -> String:
	return group_variant.get(gid, gid)


# ---------- position and states ----------

func is_vertical() -> bool:
	return pos == "left" or pos == "right"


## Dock the ribbon Top, Bottom, Left or Right (saved as "ribbon_pos").
func set_position_mode(mode: String, save := true) -> void:
	if not POSITIONS.has(mode):
		return
	pos = mode
	holder = holders[mode]
	if get_parent() != holder:
		if get_parent():
			get_parent().remove_child(self)
		holder.add_child(self)
	var v := is_vertical()
	header.vertical = v
	tab_flow.vertical = v
	cluster.vertical = v
	for sp in _vseps:
		sp.visible = not v
	for sp in _hseps:
		sp.visible = v
	for pid in panel_grids:
		var g: GridContainer = panel_grids[pid]
		var n := g.get_child_count()
		g.columns = (1 if pid == "layers" else COLUMNS) if v else maxi(1, n)
	for tid in tab_boxes:
		(tab_boxes[tid] as BoxContainer).vertical = v
	for k in tab_buttons:
		(tab_buttons[k] as Button).clip_text = v
	body.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED if v else ScrollContainer.SCROLL_MODE_SHOW_NEVER
	body.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER if v else ScrollContainer.SCROLL_MODE_DISABLED
	body.size_flags_horizontal = Control.SIZE_FILL if v else Control.SIZE_EXPAND_FILL
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL if v else Control.SIZE_FILL
	var strip_w := COLUMNS * BTN + 2
	if layer_combo:
		layer_combo.custom_minimum_size = Vector2(strip_w if v else 112, BTN)
	size_flags_horizontal = Control.SIZE_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL if v else Control.SIZE_FILL
	for k in POSITIONS:
		(holders[k] as Control).visible = k == mode and not minimized
	_sync_row_height()
	_update_body()
	if save:
		host._save_setting("ribbon_pos", mode)


## Back to the default scheme: default variants, docked top, expanded.
func reset_layout() -> void:
	group_variant = default_variants()
	for gid in group_variant:
		_show_variant(gid)
	host._save_setting("ribbon_variants", JSON.stringify(group_variant))
	set_position_mode("top")


func toggle_minimized() -> void:
	minimized = not minimized
	_update_body()
	host._save_setting("ribbon_minimized", "true" if minimized else "false")


func is_collapsed() -> bool:
	return minimized


## Minimized: the whole ribbon goes away; the host shows a restore arrow in its header.
func _update_body() -> void:
	if holder:
		holder.visible = not minimized
	if host and host.has_method("on_ribbon_minimized"):
		host.on_ribbon_minimized(minimized)


func _pick_tab(tid: String) -> void:
	select_tab(tid)
	if tid == "glass":
		host.show_step(1)
	elif host.step != 0:
		host.show_step(0)


## Designer / Artisan: bench-only buttons (Cut) show in Artisan mode.
func set_mode(mode: String) -> void:
	if item_buttons.has("cut"):
		(item_buttons["cut"] as Control).visible = mode == "artisan"


func select_tab(tid: String) -> void:
	cur_tab = tid
	for k in tab_buttons:
		tab_buttons[k].set_pressed_no_signal(k == tid)
	for k in tab_boxes:
		(tab_boxes[k] as Control).visible = k == tid


# ---------- syncing ----------

func refresh_layers() -> void:
	if layer_combo == null or canvas == null:
		return
	layer_combo.clear()
	for l in canvas.project.layers:
		layer_combo.add_item(String(l["name"]))
	layer_combo.select(clampi(canvas.project.current_layer, 0, maxi(0, layer_combo.item_count - 1)))


func sync_view() -> void:
	if canvas == null:
		return
	var st := {"grid": canvas.grid_mode != "off", "axes": canvas.show_axes, "fill": canvas.show_pieces}
	for k in st:
		(item_buttons[k] as Button).set_pressed_no_signal(st[k])
