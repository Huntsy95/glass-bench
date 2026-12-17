class_name Ribbon
extends PanelContainer
## Compact one-row ribbon: small tab buttons, icon-only tools grouped by thin separators,
## and split buttons whose "+" badge (or right-click) opens a menu of tool variants.
## The chosen variant becomes the group's face and is remembered in settings.
## Position: Top / Bottom (one row) or Left / Right (a vertical strip of icon columns);
## the setting "ribbon_pos" is saved. The canvas fills the remaining space.
## Reorder: press and drag a button (past DRAG_THRESHOLD, so clicks still click) to move it
## within its group, or drag a group's grip to move the whole group. Order is saved per tab
## as "ribbon_order"; ids missing from a saved order (new buttons) go to their default slot.

const ICON_DIR := "res://assets/icons/"
const BTN := 34         # tool button size (square; roomier again on request)
const POSITIONS := ["top", "bottom", "left", "right"]
const POSITION_NAMES := ["Top", "Bottom", "Left", "Right"]
const COLUMNS := 2      # icon columns in the Left / Right strip
const DRAG_THRESHOLD := 6.0  # px of mouse travel before a press becomes a reorder drag
const GRIP := 8         # group grip thickness
const T_SLIDE := 0.09   # neighbours slide aside this fast

## kinds: tool (toggle in the tool group; "variants" makes it a split button), action,
## view (toggle), soon (placeholder), layer_combo and layer_toggle.
## Each variant: id (canvas tool id), name, key (hotkey, optional), icon (file id), glyph.
## The ribbon has no tab row: each set below is shown for its steps (STEP_SETS), so the step bar
## (1 to 9) picks the tools. Tools that used to live under a "More" tab sit in the "..." flyout
## (kind "overflow"), the last button of the design set.
const TABS := [
	{"id": "home", "name": "Design", "panels": [
		{"id": "draw", "name": "Draw", "items": [
			{"id": "select", "name": "Pointer", "key": "V", "kind": "tool", "icon": "select", "glyph": "↖"},
			{"id": "line", "name": "Line", "kind": "tool", "glyph": "/", "variants": [
				{"id": "line", "name": "Line: two-point", "key": "L", "icon": "line", "glyph": "/"},
				{"id": "polyline", "name": "Line: polyline (segments until Enter or Esc)", "icon": "line_polyline", "glyph": "⟋"},
				{"id": "line_al", "name": "Line: angle and length (typed)", "icon": "line_angle", "glyph": "∠"},
			]},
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
			{"id": "box", "name": "Rectangle", "kind": "tool", "glyph": "▭", "variants": [
				{"id": "box", "name": "Rectangle: corner to corner", "key": "B", "icon": "box", "glyph": "▭"},
				{"id": "box_center", "name": "Rectangle: from center", "icon": "box_center", "glyph": "▣"},
				{"id": "box_3p", "name": "Rectangle: rotated (edge, then height)", "icon": "box_3pt", "glyph": "◇"},
				{"id": "polygon", "name": "Polygon: sides, center, radius (inscribed or circumscribed)", "key": "N", "icon": "polygon", "glyph": "⬡"},
			]},
			{"id": "spline", "name": "Spline", "kind": "tool", "glyph": "~", "variants": [
				{"id": "spline", "name": "Spline: fit points", "key": "S", "icon": "spline", "glyph": "~"},
				{"id": "spline_cv", "name": "Spline: control vertices", "icon": "spline_cv", "glyph": "≈"},
			]},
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
			{"id": "layer_panel", "name": "Configure layers", "tip": "Configure layers", "kind": "layer_toggle", "icon": "layer"},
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
			{"id": "panel_toggle", "name": "Panel", "tip": "Show or hide the Properties panel. Drag its title to move it; drop it at the left or right edge to dock it", "kind": "action", "icon": "dock", "glyph": "▯"},
			{"id": "bench3d", "name": "3D bench", "tip": "See the pattern and cut glass on a 3D Homasote board or cutting mat; Esc returns (BENCH3D)", "kind": "action", "icon": "bench3d", "glyph": "◰"},
			{"id": "more", "name": "More", "tip": "More: annotation and viewports (coming later)", "kind": "overflow", "glyph": "…", "entries": [
				{"id": "text", "name": "Text", "kind": "soon", "glyph": "A"},
				{"id": "dim", "name": "Dimension", "kind": "soon", "glyph": "↔"},
				{"id": "leader", "name": "Leader", "kind": "soon", "glyph": "↗"},
				{"id": "dim_style", "name": "Dim style", "tip": "Dimension style", "kind": "soon", "glyph": "⚙"},
				{"id": "new_viewport", "name": "Viewport", "tip": "New viewport", "kind": "soon", "icon": "viewport", "glyph": "◫"},
				{"id": "layout_tabs", "name": "Layouts", "tip": "Layout tabs", "kind": "soon", "glyph": "▭"},
				{"id": "model_paper", "name": "Model/Paper", "tip": "Model / Paper", "kind": "soon", "glyph": "⇄"},
			]},
		]},
	]},
	{"id": "glass", "name": "Glass", "panels": [
		{"id": "glass", "name": "Glass", "items": [
			{"id": "glass", "name": "Assign glass", "tip": "Assign glass (click a piece; Shift+click picks, right-click clears)", "kind": "tool", "glyph": "◈"},
			{"id": "glass_library", "name": "Library", "tip": "Open the glass library", "kind": "action", "icon": "bench", "glyph": "▤"},
			{"id": "layout", "name": "Layout", "tip": "Lay the pieces out on glass sheets (step 4)", "kind": "action", "icon": "grid", "glyph": "▦"},
			{"id": "cut", "name": "Cut", "tip": "Cut queue: score and break each piece (Artisan mode)", "kind": "action", "icon": "trim", "glyph": "✂"},
			{"id": "print_pattern", "name": "Print pattern", "tip": "Print pattern window: paper, glass key, PDF / SVG export and piece templates", "kind": "action", "icon": "export", "glyph": "⎙"},
			{"id": "panel_toggle_g", "name": "Panel", "tip": "Show or hide this step's panel. Drag its title to move it; drop it at the left or right edge to dock it", "kind": "action", "icon": "dock", "glyph": "▯"},
		]},
	]},
]
## Which set each step (0-based, the step bar's 1 to 9) shows; steps not listed show "home".
const STEP_SETS := {1: "glass", 3: "glass", 4: "glass"}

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
var tab_buttons := {}       # (no tab row: always empty; kept for callers that look)
var tab_boxes := {}         # tab id -> BoxContainer
var cur_tab := "home"
var layer_combo: OptionButton
var header: BoxContainer
var cluster: BoxContainer
var body: ScrollContainer
var min_button: Button      # null: the host's header button minimizes and shows the ribbon
var overflow_menu: PopupMenu  # the "..." flyout (tools with no room of their own)
var overflow_ids: Array = []  # overflow_menu item id -> entry id
var hotkey_badges := {}     # item id -> Label (tiny hotkey letter in the top-left corner)
var holders := {}           # position -> container the ribbon is placed in
var holder: Control         # the current container
var _vseps: Array[Control] = []
var _hseps: Array[Control] = []
var _toggle_btns: Array[Button] = []  ## on/off view toggles (blue status style, not the tool accent)
var _group := ButtonGroup.new()
var panel_groups := {}      # panel id -> BoxContainer (grip + grid), a child of its tab box
var panel_grips := {}       # panel id -> Grip
var drop_marker: Panel      # outlines the slot the dragged button or group will land in
var drag_preview: TextureRect
var _pending := {}          # a left press on a button or grip that may become a drag
var _drag := {}             # the drag in progress (same keys as _pending, plus from_index)
var _slide_from := {}       # Control -> position before a reorder (for the slide animation)


## The handle at the leading edge of each group: doubles as the group separator.
class Grip extends Control:
	var vertical := false
	var hot := false
	var ink := Color("0e1117")

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_STOP
		mouse_default_cursor_shape = Control.CURSOR_MOVE
		mouse_entered.connect(func() -> void: hot = true; queue_redraw())
		mouse_exited.connect(func() -> void: hot = false; queue_redraw())

	func _draw() -> void:
		var c := Color(ink, 0.55 if hot else 0.28)
		var mid := size * 0.5
		if vertical:
			draw_line(Vector2(2, mid.y), Vector2(size.x - 2, mid.y), Color(ink, 0.14), 1.0)
			for i in range(-2, 3):
				draw_rect(Rect2(mid.x + i * 5 - 1, mid.y - 1, 2, 2), c)
		else:
			draw_line(Vector2(mid.x, 2), Vector2(mid.x, size.y - 2), Color(ink, 0.14), 1.0)
			for i in range(-2, 3):
				draw_rect(Rect2(mid.x - 1, mid.y + i * 5 - 1, 2, 2), c)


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
	apply_order(parse_order(host._load_setting("ribbon_order", "")))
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
		box.sort_children.connect(_on_sorted.bind(box))
		for p in t["panels"]:
			box.add_child(_build_panel(p, t["id"]))
	# Minimize / show lives in the host's header (its far-right button), so the button never
	# moves when the ribbon hides or docks elsewhere.
	cluster = BoxContainer.new()
	cluster.add_theme_constant_override("separation", 2)
	header.add_child(cluster)
	overflow_menu = PopupMenu.new()
	overflow_menu.name = "RibbonOverflow"
	overflow_menu.add_theme_constant_override("icon_max_width", 20)
	overflow_menu.id_pressed.connect(func(i: int) -> void: _on_overflow_picked(i))
	add_child(overflow_menu)
	variant_menu = PopupMenu.new()
	variant_menu.add_theme_constant_override("icon_max_width", 20)
	variant_menu.id_pressed.connect(func(i: int) -> void: _on_variant_picked(i))
	add_child(variant_menu)
	drop_marker = Panel.new()
	drop_marker.name = "RibbonDropMarker"
	drop_marker.top_level = true  # containers skip top-level children: no layout effect
	drop_marker.mouse_filter = Control.MOUSE_FILTER_IGNORE
	drop_marker.z_index = 20
	drop_marker.visible = false
	add_child(drop_marker, false, Node.INTERNAL_MODE_BACK)
	drag_preview = TextureRect.new()
	drag_preview.name = "RibbonDragPreview"
	drag_preview.top_level = true
	drag_preview.mouse_filter = Control.MOUSE_FILTER_IGNORE
	drag_preview.z_index = 21
	drag_preview.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	drag_preview.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	drag_preview.modulate = Color(1, 1, 1, 0.85)
	drag_preview.visible = false
	add_child(drag_preview, false, Node.INTERNAL_MODE_BACK)
	_style_marker()


func _notification(what: int) -> void:
	if what == NOTIFICATION_THEME_CHANGED:
		_style_toggles.call_deferred()
		_sync_row_height.call_deferred()
		_style_marker.call_deferred()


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


func _build_panel(p: Dictionary, tid: String) -> Control:
	var pid: String = p["id"]
	var grp := BoxContainer.new()
	grp.name = "Group_" + pid
	grp.add_theme_constant_override("separation", 2)
	grp.set_meta("panel_id", pid)
	grp.set_meta("tab_id", tid)
	panel_groups[pid] = grp
	var grip := Grip.new()
	grip.name = "Grip_" + pid
	grip.tooltip_text = "%s: drag to move this group" % p["name"]
	grip.custom_minimum_size = Vector2(GRIP, 0)
	panel_grips[pid] = grip
	grp.add_child(grip)
	_hook_drag(grip, "group", grp)
	var g := GridContainer.new()
	g.columns = 99
	g.add_theme_constant_override("h_separation", 2)
	g.add_theme_constant_override("v_separation", 2)
	g.tooltip_text = p["name"]
	g.sort_children.connect(_on_sorted.bind(g))
	grp.add_child(g)
	panel_nodes[pid] = g
	panel_grids[pid] = g
	panel_defs[pid] = p
	for it in p["items"]:
		items[it["id"]] = it
		var c := _build_item(it)
		c.set_meta("item_id", it["id"])
		item_buttons[it["id"]] = c
		g.add_child(c)
		if c is Button and not c is OptionButton:  # the layer picker opens on press: not draggable
			_hook_drag(c, "item", c)
			_set_hotkey(c as Button, String(it["id"]), group_key(it))
	return grp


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
			b.button_pressed = false  # lit only while its menu is open (sync_view)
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
			if id == "layer_manager":
				b.pressed.connect(open_layer_manager)
			elif id in ["bench3d", "panel_toggle", "panel_toggle_g", "trace_guides", "print_pattern"]:  # lit while open (main calls sync_view)
				b.toggle_mode = true
				b.toggled.connect(func(_on: bool) -> void: host.ribbon_action(id))
			else:
				b.pressed.connect(func() -> void: host.ribbon_action(id))
		"overflow":
			for en in it.get("entries", []):
				items[en["id"]] = en
			b.pressed.connect(func() -> void: open_overflow())
		"soon":
			b.theme_type_variation = "RibbonSoon"
			b.self_modulate = Color(1, 1, 1, 0.8)
			var nm: String = it.get("tip", it["name"])
			b.pressed.connect(func() -> void: host.ribbon_note("Coming later: %s" % nm))
	return b


# ---------- hotkey badges ----------

## The tiny hotkey letter in a button's top-left corner (white with a thin dark outline, so it
## reads on every theme and on the accent fill of an active tool). Empty key: no badge.
func _set_hotkey(b: Button, iid: String, key: String) -> void:
	var l: Label = hotkey_badges.get(iid)
	if key == "":
		if l:
			l.visible = false
		return
	if l == null:
		l = Label.new()
		l.name = "Hotkey"
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		l.add_theme_color_override("font_color", Color.WHITE)
		l.add_theme_color_override("font_outline_color", Color("0e1117"))
		l.add_theme_constant_override("outline_size", 5)
		l.add_theme_constant_override("line_spacing", 0)
		l.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
		b.add_child(l)
		hotkey_badges[iid] = l
	l.text = key
	l.add_theme_font_size_override("font_size", 9 if key.length() <= 2 else 8)
	l.position = Vector2(4, 1)  # tucked in the corner, a pixel off each edge
	l.size = Vector2.ZERO
	l.visible = true


## The letter a tile shows: the item's key, or for a tool with variants the first variant key
## (B on Rectangle stays put when you switch to From center).
static func group_key(it: Dictionary) -> String:
	var k: String = it.get("key", "")
	if k == "" and it.has("variants"):
		for vd in it["variants"]:
			if String(vd.get("key", "")) != "":
				return String(vd["key"])
	return k


## The hotkey letter shown on an item's button ("" when it has none).
func hotkey_of(iid: String) -> String:
	var l: Label = hotkey_badges.get(iid)
	return l.text if l and l.visible else ""


# ---------- the "..." overflow flyout ----------

func open_overflow() -> PopupMenu:
	var it: Dictionary = items.get("more", {})
	overflow_menu.clear()
	overflow_ids.clear()
	for en in it.get("entries", []):
		var label: String = String(en.get("tip", en["name"])) + "  (coming later)"
		var tex := icon(String(en.get("icon", en["id"])))
		var i := overflow_ids.size()
		if tex:
			overflow_menu.add_icon_item(tex, label, i)
		else:
			overflow_menu.add_item("%s  %s" % [en.get("glyph", ""), label], i)
		overflow_ids.append(en["id"])
	var b: Control = item_buttons.get("more")
	if b and b.is_inside_tree():
		overflow_menu.reset_size()
		var ms := Vector2(overflow_menu.get_contents_minimum_size())
		var bp := b.get_screen_position()
		var at := bp + Vector2(0, b.size.y + 2)
		match pos:
			"bottom": at = bp - Vector2(0, ms.y + 2)
			"left": at = bp + Vector2(b.size.x + 2, 0)
			"right": at = bp - Vector2(ms.x + 2, 0)
		var vp := b.get_viewport().get_visible_rect().size
		at = at.clamp(Vector2.ZERO, (vp - ms).max(Vector2.ZERO))
		overflow_menu.position = Vector2i(at)
	overflow_menu.reset_size()
	overflow_menu.popup()
	return overflow_menu


func _on_overflow_picked(i: int) -> void:
	if i >= 0 and i < overflow_ids.size():
		run_overflow(overflow_ids[i])


## Run a "..." entry (all are placeholders for now: a status note).
func run_overflow(eid: String) -> void:
	var en: Dictionary = items.get(eid, {})
	if en.is_empty() or host == null:
		return
	if en.get("kind", "") == "soon":
		host.ribbon_note("Coming later: %s" % en.get("tip", en["name"]))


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
	_set_hotkey(b, gid, group_key(items.get(gid, {})))  # the group's letter stays on every variant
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
	for pid in panel_groups:
		(panel_groups[pid] as BoxContainer).vertical = v
		var gr: Grip = panel_grips[pid]
		gr.vertical = v
		gr.custom_minimum_size = Vector2(0, GRIP) if v else Vector2(GRIP, 0)
		gr.queue_redraw()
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
	reset_order()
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


## Designer / Artisan: bench-only buttons (Cut) show in Artisan mode.
func set_mode(mode: String) -> void:
	if item_buttons.has("cut"):
		(item_buttons["cut"] as Control).visible = mode == "artisan"


## Show one tool set ("home" or "glass"). There is no tab row: the host calls this (through
## show_step) whenever the step changes.
func select_tab(tid: String) -> void:
	if not tab_boxes.has(tid):
		return
	cur_tab = tid
	for k in tab_boxes:
		(tab_boxes[k] as Control).visible = k == tid


## The tool set a step (0-based) shows.
static func set_for_step(step: int) -> String:
	return STEP_SETS.get(step, "home")


func show_for_step(step: int) -> void:
	select_tab(set_for_step(step))


# ---------- syncing ----------

func refresh_layers() -> void:
	if layer_combo == null or canvas == null:
		return
	layer_combo.clear()
	var layers: Array = canvas.project.layers
	for i in layers.size():
		var l: Dictionary = layers[i]
		var col: Color = canvas.layer_color(i) if canvas.has_method("layer_color") else Color.GRAY
		layer_combo.add_icon_item(_swatch(col, bool(l.get("visible", true))), String(l["name"]))
	var cur := clampi(canvas.project.current_layer, 0, maxi(0, layer_combo.item_count - 1))
	layer_combo.select(cur)
	if layer_combo.item_count > 0:
		layer_combo.tooltip_text = "Current layer: %s\nThe wrench opens the layer manager" % layer_combo.get_item_text(cur)


## A small square colour chip for the layer picker (hollow when the layer is hidden).
func _swatch(col: Color, shown: bool) -> Texture2D:
	var img := Image.create(10, 10, false, Image.FORMAT_RGBA8)
	var ink: Color = host.get("INK") if host and host.get("INK") != null else Color("0e1117")
	img.fill(ink)
	img.fill_rect(Rect2i(1, 1, 8, 8), col if shown else Color(0, 0, 0, 0))
	return ImageTexture.create_from_image(img)


func sync_view() -> void:
	if canvas == null:
		return
	var st := {"grid": canvas.grid_mode != "off", "axes": canvas.show_axes, "fill": canvas.show_pieces}
	if host and "bench3d" in host:
		st["bench3d"] = is_instance_valid(host.get("bench3d"))
	# Toggle-style buttons are lit only while the thing they open is open.
	if host and "layer_manager" in host:
		var lm: Variant = host.get("layer_manager")
		st["layer_panel"] = lm is Window and is_instance_valid(lm) and (lm as Window).visible
	if host and "guide_card_open" in host:
		st["trace_guides"] = bool(host.get("guide_card_open")) and int(host.get("step")) == 0
	if host and "pattern_mover" in host and host.get("pattern_mover") != null:
		st["print_pattern"] = int(host.get("step")) == 1 and (host.get("pattern_mover") as PanelMover).is_shown()
	if host and host.has_method("current_panel_mover"):
		var pm = host.call("current_panel_mover")
		if pm != null:
			st["panel_toggle"] = not pm.hidden
			st["panel_toggle_g"] = not pm.hidden
	for k in st:
		if item_buttons.has(k):
			(item_buttons[k] as Button).set_pressed_no_signal(st[k])


# ---------- layer manager ----------

## The wrench next to the layer picker: opens main's layer manager when this build has one.
func open_layer_manager() -> void:
	if host and host.has_method("open_layer_manager"):
		host.call("open_layer_manager")
	elif host and host.has_method("ribbon_note"):
		host.ribbon_note("The layer manager is not available in this build.")


# ---------- order (drag to reorder) ----------

## Default order: tab id -> {"groups": [panel ids], "items": {panel id: [item ids]}}.
static func default_order() -> Dictionary:
	var d := {}
	for t in TABS:
		var groups := []
		var its := {}
		for p in t["panels"]:
			groups.append(p["id"])
			var ids := []
			for it in p["items"]:
				ids.append(it["id"])
			its[p["id"]] = ids
		d[t["id"]] = {"groups": groups, "items": its}
	return d


## Saved ids first (unknown ones and repeats dropped), then each default id the save does not
## have (a button added in a newer version) at its default slot.
static func merge_order(defaults: Array, saved: Variant) -> Array:
	var out := []
	if saved is Array:
		for id in saved:
			if id is String and defaults.has(id) and not out.has(id):
				out.append(id)
	for i in defaults.size():
		if not out.has(defaults[i]):
			out.insert(mini(i, out.size()), defaults[i])
	return out


## Parse a saved "ribbon_order" string onto the defaults; anything malformed falls back.
static func parse_order(s: String) -> Dictionary:
	var d := default_order()
	var v: Variant = JSON.parse_string(s) if s != "" else null
	if not v is Dictionary:
		return d
	for tid in d:
		var sv: Variant = (v as Dictionary).get(tid)
		if not sv is Dictionary:
			continue
		var tab: Dictionary = d[tid]
		tab["groups"] = merge_order(tab["groups"], (sv as Dictionary).get("groups"))
		var si: Variant = (sv as Dictionary).get("items")
		if si is Dictionary:
			for pid in tab["items"]:
				tab["items"][pid] = merge_order(tab["items"][pid], (si as Dictionary).get(pid))
	return d


## Put the groups and buttons in the given order (from parse_order / default_order).
func apply_order(order: Dictionary) -> void:
	for tid in order:
		if not tab_boxes.has(tid):
			continue
		var box: BoxContainer = tab_boxes[tid]
		var gi := 0
		for pid in order[tid]["groups"]:
			if panel_groups.has(pid):
				box.move_child(panel_groups[pid], gi)
				gi += 1
		for pid in order[tid]["items"]:
			if not panel_grids.has(pid):
				continue
			var g: GridContainer = panel_grids[pid]
			var ii := 0
			for iid in order[tid]["items"][pid]:
				var c: Control = item_buttons.get(iid)
				if c and c.get_parent() == g:
					g.move_child(c, ii)
					ii += 1


## The order as it is on screen now.
func current_order() -> Dictionary:
	var d := {}
	for tid in tab_boxes:
		var groups := []
		var its := {}
		for grp in (tab_boxes[tid] as Node).get_children():
			if not grp.has_meta("panel_id"):
				continue
			var pid := String(grp.get_meta("panel_id"))
			groups.append(pid)
			var ids := []
			for c in (panel_grids[pid] as Node).get_children():
				if c.has_meta("item_id"):
					ids.append(String(c.get_meta("item_id")))
			its[pid] = ids
		d[tid] = {"groups": groups, "items": its}
	return d


## Ids of a group's buttons, or of a tab's groups, in screen order (handy for tests).
func item_order(pid: String) -> Array:
	return current_order()[String(panel_groups[pid].get_meta("tab_id"))]["items"][pid]


func group_order(tid: String) -> Array:
	return current_order()[tid]["groups"]


func save_order() -> void:
	host._save_setting("ribbon_order", JSON.stringify(current_order()))


## Every tab back to the built-in order ("Reset ribbon layout" in settings).
func reset_order() -> void:
	_cancel_drag()
	apply_order(default_order())
	host._save_setting("ribbon_order", "")


func is_dragging() -> bool:
	return not _drag.is_empty()


func _style_marker() -> void:
	if drop_marker == null:
		return
	var acc: Color = host.get("ACCENT") if host and host.get("ACCENT") != null else Color("f2b84b")
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(acc, 0.22)
	sb.border_color = acc
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(4)
	drop_marker.add_theme_stylebox_override("panel", sb)
	for k in panel_grips:
		var gr: Grip = panel_grips[k]
		gr.ink = host.get("INK") if host and host.get("INK") != null else Color("0e1117")
		gr.queue_redraw()


## A left press on a button or a grip arms a possible drag; _input takes it from there, so
## the drag survives the pointer leaving the button (or the viewport dropping mouse focus).
func _hook_drag(src: Control, kind: String, node: Control) -> void:
	src.gui_input.connect(func(e: InputEvent) -> void:
		var mb := e as InputEventMouseButton
		if mb == null or mb.button_index != MOUSE_BUTTON_LEFT or not mb.pressed or not _drag.is_empty():
			return
		if mb.double_click:
			return
		_pending = {"kind": kind, "node": node, "start": src.get_global_transform_with_canvas() * mb.position}
		if kind == "group":
			src.accept_event())


func _input(e: InputEvent) -> void:
	if _pending.is_empty() and _drag.is_empty():
		return
	var mm := e as InputEventMouseMotion
	if mm:
		var held := (mm.button_mask & MOUSE_BUTTON_MASK_LEFT) != 0
		if _drag.is_empty():
			if not held:
				_pending = {}
			elif mm.position.distance_to(_pending["start"]) >= DRAG_THRESHOLD:
				_begin_drag(mm.position)
		elif held:
			_drag_to(mm.position)
		else:
			_end_drag()
		return
	var mb := e as InputEventMouseButton
	if mb and mb.button_index == MOUSE_BUTTON_LEFT and not mb.pressed:
		# The release still reaches the button (button_up resets its press squash); its press
		# was cancelled when the drag began, so it does not fire.
		if not _drag.is_empty():
			_end_drag()
		_pending = {}
		return
	var k := e as InputEventKey
	if k and k.pressed and k.keycode == KEY_ESCAPE and not _drag.is_empty():
		_cancel_drag()
		get_viewport().set_input_as_handled()


func _begin_drag(at: Vector2) -> void:
	var n: Control = _pending["node"]
	_drag = _pending.duplicate()
	_pending = {}
	if not is_instance_valid(n) or not n.is_visible_in_tree():
		_drag = {}
		return
	_drag["from_index"] = n.get_index()
	var bb := n as BaseButton
	if bb and not bb.disabled:
		# Toggling disabled clears the button's press attempt: the release will not click it.
		bb.disabled = true
		bb.disabled = false
	n.modulate.a = 0.35
	drop_marker.visible = true
	var b := n as Button
	drag_preview.texture = b.icon if b else null
	drag_preview.visible = drag_preview.texture != null
	drag_preview.size = Vector2(24, 24)
	if _drag["kind"] == "group":
		Sfx.play("drag_pick")
	_drag_to(at)


func _drag_to(at: Vector2) -> void:
	var n: Control = _drag["node"]
	var parent := n.get_parent() as Container
	if parent == null:
		return
	var two_d := parent is GridContainer and (parent as GridContainer).columns > 1 and is_vertical()
	var ax := 1 if is_vertical() else 0
	var best: Control = null
	var bd := INF
	for c in parent.get_children():
		var cc := c as Control
		if cc == null or not cc.visible or cc.top_level:
			continue
		var r := _slot_rect(cc)
		var d := r.get_center().distance_to(at) if two_d else absf(r.get_center()[ax] - at[ax])
		if d < bd:
			bd = d
			best = cc
	if best != null and best != n:
		var ok := true
		if not two_d:
			# Only swap once the pointer would sit inside the moved button's new slot, so
			# neighbours of different sizes never flip back and forth.
			var br := _slot_rect(best)
			var len_n := n.size[ax]
			if best.get_index() > n.get_index():
				ok = at[ax] >= br.end[ax] - len_n
			else:
				ok = at[ax] <= br.position[ax] + len_n
		if ok:
			_reorder(parent, n, best.get_index())
			Sfx.play("slide")
	if drag_preview.visible:
		drag_preview.global_position = at - drag_preview.size * 0.5 + Vector2(6, 6)
	_place_marker()


## A child's rect in viewport coordinates, without any slide tween in flight.
func _slot_rect(c: Control) -> Rect2:
	var r := c.get_global_rect()
	if c.has_meta("_rb_slide_to"):
		r.position += c.get_meta("_rb_slide_to") - c.position
	return r


func _place_marker() -> void:
	if _drag.is_empty():
		drop_marker.visible = false
		return
	var n: Control = _drag["node"]
	var r := _slot_rect(n).grow(2)
	drop_marker.global_position = r.position
	drop_marker.size = r.size


func _process(_dt: float) -> void:
	if not _drag.is_empty():
		_place_marker()


## Move a child and let its neighbours slide to their new places.
func _reorder(parent: Container, n: Control, to: int) -> void:
	for c in parent.get_children():
		if c is Control:
			var tw: Tween = c.get_meta("_rb_slide_tw") if c.has_meta("_rb_slide_tw") else null
			if tw and tw.is_valid():
				tw.kill()
			_slide_from[c] = (c as Control).position
	parent.move_child(n, to)


func _on_sorted(parent: Container) -> void:
	for c in parent.get_children():
		var cc := c as Control
		if cc == null or not _slide_from.has(cc):
			continue
		var from: Vector2 = _slide_from[cc]
		_slide_from.erase(cc)
		var to := cc.position
		if cc.has_meta("_rb_slide_to"):
			cc.remove_meta("_rb_slide_to")
		if from == to or Juice.reduce_motion or not cc.is_inside_tree():
			continue
		cc.position = from
		cc.set_meta("_rb_slide_to", to)
		var tw := cc.create_tween()
		tw.tween_property(cc, "position", to, T_SLIDE).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		tw.finished.connect(func() -> void:
			if is_instance_valid(cc) and cc.has_meta("_rb_slide_to"):
				cc.remove_meta("_rb_slide_to"))
		cc.set_meta("_rb_slide_tw", tw)


func _end_drag() -> void:
	if _drag.is_empty():
		return
	var n: Control = _drag["node"]
	var moved: bool = is_instance_valid(n) and n.get_index() != int(_drag["from_index"])
	_finish_drag()
	if moved:
		save_order()
		Sfx.play("drop")


## Esc (or a reset) mid-drag: put the dragged button or group back where it started.
func _cancel_drag() -> void:
	_pending = {}
	if _drag.is_empty():
		return
	var n: Control = _drag["node"]
	if is_instance_valid(n) and n.get_parent():
		_reorder(n.get_parent() as Container, n, int(_drag["from_index"]))
	_finish_drag()


func _finish_drag() -> void:
	var n: Control = _drag["node"]
	if is_instance_valid(n):
		n.modulate.a = 1.0
	_drag = {}
	drop_marker.visible = false
	drag_preview.visible = false
