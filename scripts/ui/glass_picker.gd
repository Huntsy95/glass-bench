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
	scroll.custom_minimum_size.y = clampf(h - 430.0, 180.0, 900.0)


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
	sub.text = "%s  $%.2f" % [Brands.display(str(g.maker)), float(g.price_from_usd)]
	sub.theme_type_variation = "DimLabel"
	sub.mouse_filter = Control.MOUSE_FILTER_PASS
	box.add_child(sub)
	var id := str(g.id)
	tile.gui_input.connect(func(e: InputEvent) -> void:
		if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
			select_glass(id))
	return tile


func select_glass(id: String) -> void:
	canvas.current_glass = id
	canvas.set_tool("glass")
	_on_current(id)


func _on_current(id: String) -> void:
	var g: Dictionary = canvas.glass_info(id)
	current_label.text = "Click a piece to assign" if g.is_empty() else "Glass: %s (Shift+click picks, right-click clears)" % Brands.display(str(g.name))
	current_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	for tid in _tiles:
		(_tiles[tid] as Control).modulate = Color.WHITE if (id == "" or tid == id) else Color(1, 1, 1, 0.7)


func _apply_filter() -> void:
	var q := search.text.strip_edges().to_lower()
	var f: String = _filters[filter.selected]
	for g in library:
		var show := true
		if q != "" and q not in ("%s %s %s %s %s" % [Brands.display(str(g.name)), Brands.display(str(g.maker)), g.name, g.sku, g.type]).to_lower():
			show = false
		if f.begins_with("type:") and str(g.type) != f.substr(5):
			show = false
		if f.begins_with("maker:") and str(g.maker) != f.substr(6):
			show = false
		(_tiles[str(g.id)] as Control).visible = show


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
		l.text = "%s\n%d pc, %.1f sq in, ~$%.2f" % [Brands.display(str(g.get("name", id))), u.pieces, u.area_in2, u.est_sheet_cost]
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(l)
		used_box.add_child(row)
		total += u.est_sheet_cost
	var t := Label.new()
	t.text = "Rough total ~$%.2f (1.3 waste)" % total
	t.theme_type_variation = "DimLabel"
	used_box.add_child(t)
