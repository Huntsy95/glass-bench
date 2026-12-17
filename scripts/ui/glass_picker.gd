class_name GlassPicker
extends VBoxContainer
## Glass step panel: searchable swatch grid. Picking a swatch arms the canvas "glass"
## tool; a "Used in this panel" list shows area and rough sheet cost per glass.
## Theme: type variations only ("DimLabel", "CanvasFrame"), so live re-theme works.

var canvas: Node
var library: Array = []
var search: LineEdit
var filter: OptionButton
var grid: GridContainer
var used_box: VBoxContainer
var current_label: Label
var _tiles := {}  ## glass id -> PanelContainer
var _filters: Array[String] = []  ## "" = all, "type:x", "maker:y"
var scroll: ScrollContainer
## Icon filter bar under the tile list (texture, opacity, color family, sort). OR within a
## group, AND across groups; state persists in section "glass_filter" of user://settings.cfg.
var fstate: Dictionary = GlassLibrary.empty_filter()
var settings_path := "user://settings.cfg"
var count_label: Label
var filter_bar: Control
var sort_opt: OptionButton
var color_btn: Button
var color_popup: PopupPanel
var clear_btn: Button
var _tex_btns := {}  ## texture key -> Button
var _opa_btns := {}  ## opacity key -> Button
var _col_btns := {}  ## color family -> Button (in color_popup)
var _order: Array = []  ## glass ids in current sort order
## glass id -> owned? Set by the host (the shop's stock); with none, nothing is owned.
var owned: Callable = func(_id: String) -> bool: return false
var own_opt: OptionButton
const OWN_FILTERS := ["", "owned", "unowned"]
const OWN_NAMES := ["All glass", "Owned", "Not owned"]
## One stock sheet is 12 x 12 in; price_from_usd is that sheet's price.
const SHEET_IN2 := 144.0
const C_UNOWNED := Color("f0a43a")
const C_OWNED := Color("7cc47f")


## Glass-like tile swatch: base color, diagonal sheen and a texture hint chosen the same
## way the canvas picks fills (seedy: dots; ripple family: wavy lines; streaky/wispy: streaks).
class Swatch extends Control:
	var color := Color.GRAY
	var texture_name := "smooth"
	var type_name := ""
	var opacity := "opaque"

	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size)
		var alpha := 0.55 if opacity == "clear" else (0.8 if opacity == "semi" else 1.0)
		draw_rect(r, Color(0.96, 0.96, 0.94))
		draw_rect(r, Color(color, alpha))
		var dark := Color(0, 0, 0, 0.22)
		var light := Color(1, 1, 1, 0.45)
		if texture_name == "seedy":
			for i in 14:
				var p := Vector2(fposmod(i * 0.381966, 1.0) * r.size.x, fposmod(i * 0.7548 + 0.2, 1.0) * r.size.y)
				draw_circle(p, 1.6, light)
				draw_arc(p, 1.7, 0.0, TAU, 8, dark, 1.0)
		elif texture_name in ["ripple", "flemish", "krinkle", "muffle", "granite", "glue chip"]:
			for k in 4:
				var y0 := r.size.y * (k + 0.5) / 4.0
				var pts := PackedVector2Array()
				for s in 17:
					var x := r.size.x * s / 16.0
					pts.append(Vector2(x, y0 + sin(x * 0.45 + k) * 2.2))
				draw_polyline(pts, light if k % 2 == 0 else dark, 1.2)
		elif type_name in ["streaky", "wispy"]:
			for k in 6:
				var x0 := r.size.x * (k + 0.3) / 6.0
				draw_line(Vector2(x0, 0), Vector2(x0 + r.size.x * 0.25, r.size.y), light if k % 2 == 0 else dark, 2.0 if k % 3 == 0 else 1.0)
		# Diagonal sheen across the upper-left half.
		draw_colored_polygon(PackedVector2Array([Vector2(0, 0), Vector2(r.size.x * 0.55, 0), Vector2(0, r.size.y * 0.9)]), Color(1, 1, 1, 0.22))
		draw_line(Vector2(r.size.x * 0.62, 0), Vector2(r.size.x * 0.12, r.size.y), Color(1, 1, 1, 0.35), 1.5)
		draw_rect(r, Color(0, 0, 0, 0.4), false, 1.0)


func _notification(what: int) -> void:
	if what == NOTIFICATION_ENTER_TREE:
		var vp := get_viewport()
		if vp and not vp.size_changed.is_connected(_fit_scroll):
			vp.size_changed.connect(_fit_scroll)
		_fit_scroll.call_deferred()
	elif what == NOTIFICATION_VISIBILITY_CHANGED and is_visible_in_tree():
		_fit_scroll.call_deferred()


## The tile list takes the window height left over by the search rows and the usage list
## (the side panel scrolls, so EXPAND_FILL alone would leave it at its minimum).
func _fit_scroll() -> void:
	if scroll == null or not is_inside_tree():
		return
	var h := get_viewport().get_visible_rect().size.y
	var bar_h := filter_bar.get_combined_minimum_size().y + 6.0 if filter_bar else 0.0
	scroll.custom_minimum_size.y = clampf(h - 430.0 - bar_h, 180.0, 900.0)


func setup(p_canvas: Node, p_library: Array) -> void:
	canvas = p_canvas
	library = p_library
	canvas.glass_library = library
	for c in get_children():
		c.queue_free()
	_tiles.clear()
	add_theme_constant_override("separation", 6)
	search = LineEdit.new()
	search.placeholder_text = "Search glass"
	search.clear_button_enabled = true
	search.text_changed.connect(func(_t: String) -> void: _apply_filter())
	add_child(search)
	filter = OptionButton.new()
	_filters = [""]
	filter.add_item("All types and makers")
	var types := {}
	var makers := {}
	for g in library:
		types[str(g.get("type", ""))] = true
		makers[str(g.get("maker", ""))] = true
	for t in types:
		_filters.append("type:" + t)
		filter.add_item("Type: " + t)
	for m in makers:
		_filters.append("maker:" + m)
		filter.add_item("Maker: " + Brands.display(m))
	filter.item_selected.connect(func(_i: int) -> void: _apply_filter())
	add_child(filter)
	current_label = Label.new()
	current_label.theme_type_variation = "DimLabel"
	add_child(current_label)
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll = ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.custom_minimum_size = Vector2(0, 160)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(scroll)
	grid = GridContainer.new()
	grid.columns = 2
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 6)
	grid.add_theme_constant_override("v_separation", 6)
	scroll.add_child(grid)
	for g in library:
		var tile := _make_tile(g)
		_tiles[str(g.id)] = tile
		grid.add_child(tile)
	fstate = GlassLibrary.load_filter(settings_path)
	filter_bar = _build_filter_bar()
	add_child(filter_bar)
	_sync_filter_ui()
	_apply_filter()
	var head := Label.new()
	head.text = "Used in this panel"
	head.theme_type_variation = "DimLabel"
	add_child(head)
	used_box = VBoxContainer.new()
	add_child(used_box)
	if not canvas.glass_changed.is_connected(refresh_usage):
		canvas.glass_changed.connect(refresh_usage)
		canvas.shapes_changed.connect(refresh_usage)
		canvas.current_glass_changed.connect(_on_current)
	_on_current(canvas.current_glass)
	refresh_usage()


func _make_tile(g: Dictionary) -> Control:
	var tile := PanelContainer.new()
	tile.theme_type_variation = "CanvasFrame"
	tile.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tile.mouse_filter = Control.MOUSE_FILTER_STOP
	tile.tooltip_text = "%s (%s)\n%s, %s, %s\nSKU %s" % [Brands.display(str(g.name)), Brands.display(str(g.maker)), g.type, g.texture, g.opacity, g.sku]
	var box := VBoxContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_PASS
	tile.add_child(box)
	var sw := Swatch.new()
	sw.name = "Swatch"
	sw.color = Color.from_string(str(g.color), Color.GRAY)
	sw.texture_name = str(g.get("texture", "smooth"))
	sw.type_name = str(g.get("type", ""))
	sw.opacity = str(g.get("opacity", "opaque"))
	sw.custom_minimum_size = Vector2(0, 34)
	sw.mouse_filter = Control.MOUSE_FILTER_PASS
	box.add_child(sw)
	var n := Label.new()
	n.text = Brands.display(str(g.name))
	n.clip_text = true
	n.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	n.mouse_filter = Control.MOUSE_FILTER_PASS
	box.add_child(n)
	var sub := Label.new()
	sub.name = "Sub"
	sub.text = "%s  $%.2f" % [Brands.display(str(g.maker)), float(g.price_from_usd)]
	sub.theme_type_variation = "DimLabel"
	sub.mouse_filter = Control.MOUSE_FILTER_PASS
	box.add_child(sub)
	var id := str(g.id)
	tile.gui_input.connect(func(e: InputEvent) -> void:
		if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
			select_glass(id))
	tile.mouse_entered.connect(func() -> void: set_list_hover(id))
	tile.mouse_exited.connect(func() -> void:
		if canvas.list_hover_glass == id:
			set_list_hover(""))
	return tile


## Re-read ownership (after stock changes): tile tags, the list filter and the usage costs.
func refresh_owned() -> void:
	for g in library:
		var tile: Control = _tiles.get(str(g.id))
		if tile == null:
			continue
		var sub := tile.find_child("Sub", true, false) as Label
		if sub == null:
			continue
		var own := bool(owned.call(str(g.id)))
		sub.text = "%s  %s" % [Brands.display(str(g.maker)), "Owned" if own else "$%.2f" % float(g.price_from_usd)]
		if own:
			sub.add_theme_color_override("font_color", C_OWNED)
		else:
			sub.remove_theme_color_override("font_color")
	_apply_filter()
	refresh_usage()
	_on_current(canvas.current_glass)


## Price of one 12 x 12 stock sheet, and of `area_in2` of it (no waste).
static func sheet_price(g: Dictionary) -> float:
	return float(g.get("price_from_usd", 0.0))


static func area_price(g: Dictionary, area_in2: float) -> float:
	return area_in2 / SHEET_IN2 * sheet_price(g)


func select_glass(id: String) -> void:
	canvas.current_glass = id
	canvas.set_tool("glass")
	var t: int = canvas.glass_target
	if t >= 0 and t < canvas.pieces.size():  # a picked piece takes the glass straight away
		canvas.assign_glass(GlassAssign.interior_point(canvas.pieces[t].poly), id, canvas.current_grain)
	_on_current(id)


## Hovering a tile previews that glass on the picked piece and in the label above the list.
func set_list_hover(id: String) -> void:
	canvas.list_hover_glass = id
	canvas.queue_redraw()
	if id != "" and int(canvas.glass_target) >= 0:
		var g: Dictionary = canvas.glass_info(id)
		current_label.text = "Preview: %s\nClick it to put it on the picked piece. Esc puts the glass down." % Brands.display(str(g.get("name", id)))
	else:
		_on_current(canvas.current_glass)


func _on_current(id: String) -> void:
	var g: Dictionary = canvas.glass_info(id)
	if g.is_empty():
		current_label.text = "Pick a glass, or click a piece to pick up its glass"
	else:
		current_label.text = "Glass: %s%s\nClick a piece to assign. Q / E turn the grain. Esc puts it down, right-click clears a piece." % [
			Brands.display(str(g.name)), "" if bool(owned.call(id)) else "  (not owned: $%.2f a 12 x 12 sheet)" % sheet_price(g)]
	current_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	for tid in _tiles:
		(_tiles[tid] as Control).modulate = Color.WHITE if (id == "" or tid == id) else Color(1, 1, 1, 0.7)


func _icon_button(icon_path: String, tip: String) -> Button:
	var b := Button.new()
	b.theme_type_variation = "IconButton"
	b.toggle_mode = true
	b.focus_mode = Control.FOCUS_NONE
	b.tooltip_text = tip
	b.custom_minimum_size = Vector2(32, 32)
	b.add_theme_constant_override("icon_max_width", 24)
	b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	if ResourceLoader.exists(icon_path):
		b.icon = load(icon_path)
	return b


func _group_label(t: String) -> Label:
	var l := Label.new()
	l.text = t
	l.theme_type_variation = "DimLabel"
	l.add_theme_font_size_override("font_size", 12)
	return l


func _swatch_icon(hex: String, multi := false) -> ImageTexture:
	var img := Image.create(16, 16, false, Image.FORMAT_RGBA8)
	var c := Color.from_string(hex, Color.GRAY)
	var rainbow := [Color("#d8343f"), Color("#f2c414"), Color("#3c9a4a"), Color("#2f6fd0")]
	for y in 16:
		for x in 16:
			var px := c
			if multi:
				px = rainbow[clampi(int((x + y) / 8.0), 0, 3)]
			if x < 2 or y < 2 or x > 13 or y > 13:
				px = Color("#0e1117")
			img.set_pixel(x, y, px)
	return ImageTexture.create_from_image(img)


func _build_filter_bar() -> Control:
	_tex_btns.clear()
	_opa_btns.clear()
	_col_btns.clear()
	var bar := VBoxContainer.new()
	bar.name = "FilterBar"
	bar.add_theme_constant_override("separation", 4)
	var present_tex := {}
	var present_opa := {}
	var fam_count := {}
	for g in library:
		for t in GlassLibrary.textures_of(g):
			present_tex[t] = true
		present_opa[str(g.get("opacity", ""))] = true
		for c in GlassLibrary.color_families(g):
			fam_count[c] = int(fam_count.get(c, 0)) + 1
	bar.add_child(_group_label("Texture"))
	var tex_flow := HFlowContainer.new()
	tex_flow.add_theme_constant_override("h_separation", 4)
	tex_flow.add_theme_constant_override("v_separation", 4)
	bar.add_child(tex_flow)
	for t in GlassLibrary.TEXTURES:
		if not present_tex.has(t):
			continue
		var b := _icon_button(GlassLibrary.icon_path("tex", t), str(GlassLibrary.TEXTURE_TIPS.get(t, t)))
		b.name = "Tex_" + t.replace(" ", "_")
		b.toggled.connect(func(on: bool) -> void: set_filter("textures", t, on))
		tex_flow.add_child(b)
		_tex_btns[t] = b
	bar.add_child(_group_label("Opacity, color, sort"))
	var row := HFlowContainer.new()
	row.add_theme_constant_override("h_separation", 4)
	row.add_theme_constant_override("v_separation", 4)
	bar.add_child(row)
	for o in GlassLibrary.OPACITIES:
		if not present_opa.has(o):
			continue
		var b := _icon_button(GlassLibrary.icon_path("opa", o), str(GlassLibrary.OPACITY_TIPS[o]))
		b.name = "Opa_" + o
		b.toggled.connect(func(on: bool) -> void: set_filter("opacity", o, on))
		row.add_child(b)
		_opa_btns[o] = b
	var sep := VSeparator.new()
	row.add_child(sep)
	color_btn = _icon_button("res://assets/icons/col_palette.svg", "Color family")
	color_btn.name = "ColorFamilies"
	color_btn.pressed.connect(_open_color_popup)
	row.add_child(color_btn)
	clear_btn = _icon_button("res://assets/icons/filter_clear.svg", "Clear texture, opacity and color filters")
	clear_btn.name = "ClearFilters"
	clear_btn.toggle_mode = false
	clear_btn.pressed.connect(clear_filters)
	row.add_child(clear_btn)
	own_opt = OptionButton.new()
	own_opt.name = "OwnedFilter"
	own_opt.focus_mode = Control.FOCUS_NONE
	own_opt.tooltip_text = "Show all glass, only glass you own (sheets or offcuts in stock), or only glass you would have to buy"
	for n in OWN_NAMES:
		own_opt.add_item(n)
	own_opt.item_selected.connect(func(_i: int) -> void: _apply_filter())
	row.add_child(own_opt)
	sort_opt = OptionButton.new()
	sort_opt.name = "Sort"
	sort_opt.focus_mode = Control.FOCUS_NONE
	sort_opt.tooltip_text = "Sort the glass list"
	for k in GlassLibrary.SORTS:
		sort_opt.add_item("Sort: " + str(GlassLibrary.SORT_NAMES[k]))
	sort_opt.item_selected.connect(func(i: int) -> void: set_sort(GlassLibrary.SORTS[i]))
	row.add_child(sort_opt)
	count_label = Label.new()
	count_label.name = "Count"
	count_label.theme_type_variation = "DimLabel"
	count_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(count_label)
	color_popup = PopupPanel.new()
	color_popup.name = "ColorPopup"
	var grid2 := GridContainer.new()
	grid2.columns = 2
	grid2.add_theme_constant_override("h_separation", 4)
	grid2.add_theme_constant_override("v_separation", 4)
	color_popup.add_child(grid2)
	for fam in GlassLibrary.COLOR_FAMILIES:
		var n := int(fam_count.get(fam, 0))
		var b := Button.new()
		b.theme_type_variation = "SmallButton"
		b.toggle_mode = true
		b.focus_mode = Control.FOCUS_NONE
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.icon = _swatch_icon(str(GlassLibrary.COLOR_FAMILY_SWATCH[fam]), fam == "multi")
		b.text = "%s (%d)" % [GlassLibrary.COLOR_FAMILY_NAMES[fam], n]
		b.disabled = n == 0
		b.toggled.connect(func(on: bool) -> void: set_filter("colors", fam, on))
		grid2.add_child(b)
		_col_btns[fam] = b
	bar.add_child(color_popup)
	return bar


func _open_color_popup() -> void:
	color_btn.set_pressed_no_signal(not (fstate.colors as Array).is_empty())
	var r := color_btn.get_global_rect()
	var want := color_popup.get_contents_minimum_size()
	var vis := get_viewport().get_visible_rect().size
	var pos := r.position + Vector2(0, r.size.y + 4)
	if pos.y + want.y > vis.y:
		pos.y = r.position.y - want.y - 4  # no room below: open upward
	pos.x = clampf(pos.x, 0.0, maxf(0.0, vis.x - want.x - 8))
	pos.y = maxf(0.0, pos.y)
	color_popup.popup(Rect2i(Vector2i(pos), Vector2i.ZERO))


## Turn one filter key on or off. group: "textures", "opacity" or "colors".
func set_filter(group: String, key: String, on: bool) -> void:
	var arr: Array = fstate.get(group, [])
	if on and not arr.has(key):
		arr.append(key)
	elif not on:
		arr.erase(key)
	fstate[group] = arr
	_filter_changed()


func set_sort(by: String) -> void:
	if not GlassLibrary.SORTS.has(by):
		return
	fstate.sort = by
	_filter_changed()


func clear_filters() -> void:
	var s: String = fstate.get("sort", "name")
	fstate = GlassLibrary.empty_filter()
	fstate.sort = s
	_filter_changed()


func _filter_changed() -> void:
	GlassLibrary.save_filter(fstate, settings_path)
	_sync_filter_ui()
	_apply_filter()


func _sync_filter_ui() -> void:
	for t in _tex_btns:
		(_tex_btns[t] as Button).set_pressed_no_signal((fstate.textures as Array).has(t))
	for o in _opa_btns:
		(_opa_btns[o] as Button).set_pressed_no_signal((fstate.opacity as Array).has(o))
	for c in _col_btns:
		(_col_btns[c] as Button).set_pressed_no_signal((fstate.colors as Array).has(c))
	var cols: Array = fstate.colors
	color_btn.set_pressed_no_signal(not cols.is_empty())
	color_btn.tooltip_text = "Color family" if cols.is_empty() else "Color family: " + ", ".join(cols.map(func(c: String) -> String: return str(GlassLibrary.COLOR_FAMILY_NAMES[c])))
	sort_opt.select(GlassLibrary.SORTS.find(fstate.sort))
	clear_btn.disabled = not has_active_filters()


func has_active_filters() -> bool:
	return not ((fstate.textures as Array).is_empty() and (fstate.opacity as Array).is_empty() and (fstate.colors as Array).is_empty())


## Visible glass ids, in the order they show.
func visible_ids() -> Array:
	return _order.filter(func(id: String) -> bool: return (_tiles[id] as Control).visible)


func _apply_filter() -> void:
	if count_label == null:
		return
	_order = GlassLibrary.sorted(library, fstate.sort).map(func(g: Dictionary) -> String: return str(g.id))
	for i in _order.size():
		grid.move_child(_tiles[_order[i]], i)
	var q := search.text.strip_edges().to_lower()
	var f: String = _filters[filter.selected]
	var shown := 0
	for g in library:
		var show := GlassLibrary.matches(g, fstate)
		if q != "" and q not in ("%s %s %s %s %s" % [Brands.display(str(g.name)), Brands.display(str(g.maker)), g.name, g.sku, g.type]).to_lower():
			show = false
		if f.begins_with("type:") and str(g.type) != f.substr(5):
			show = false
		if f.begins_with("maker:") and str(g.maker) != f.substr(6):
			show = false
		var own_f: String = OWN_FILTERS[own_opt.selected] if own_opt != null and own_opt.selected >= 0 else ""
		if own_f != "" and bool(owned.call(str(g.id))) != (own_f == "owned"):
			show = false
		(_tiles[str(g.id)] as Control).visible = show
		shown += int(show)
	count_label.text = "%d of %d" % [shown, library.size()]


func refresh_usage() -> void:
	if used_box == null:
		return
	for c in used_box.get_children():
		c.queue_free()
	var use := GlassAssign.usage(canvas.pieces, canvas.project.glass_assignments, library)
	if use.is_empty():
		var none := Label.new()
		none.text = "Nothing assigned yet"
		none.theme_type_variation = "DimLabel"
		used_box.add_child(none)
		return
	var total := 0.0
	var to_buy := 0.0
	for id in use:
		var u: Dictionary = use[id]
		var g: Dictionary = canvas.glass_info(id)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 6)
		var chip := ColorRect.new()
		chip.color = Color.from_string(str(g.get("color", "#888888")), Color.GRAY)
		chip.custom_minimum_size = Vector2(14, 14)
		chip.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		row.add_child(chip)
		var l := Label.new()
		l.name = "Use_" + id
		var own := bool(owned.call(id))
		if own:
			l.text = "%s  (owned)\n%d pc, %.1f sq in, from your stock" % [Brands.display(str(g.get("name", id))), u.pieces, u.area_in2]
			l.add_theme_color_override("font_color", C_OWNED)
		else:
			l.text = "%s  NOT OWNED\n%d pc, %.1f sq in\nStock sheet (12 x 12 in): $%.2f\nJust this area: ~$%.2f" % [
				Brands.display(str(g.get("name", id))), u.pieces, u.area_in2, sheet_price(g), area_price(g, u.area_in2)]
			l.add_theme_color_override("font_color", C_UNOWNED)
			to_buy += sheet_price(g) * maxf(1.0, ceilf(u.area_in2 * GlassAssign.WASTE / SHEET_IN2))
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(l)
		used_box.add_child(row)
		total += u.est_sheet_cost
	var t := Label.new()
	t.text = "Rough total ~$%.2f (1.3 waste)" % total
	if to_buy > 0.0:
		t.text += "\nTo buy: ~$%.2f in new sheets" % to_buy
	t.theme_type_variation = "DimLabel"
	used_box.add_child(t)
