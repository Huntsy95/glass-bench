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
		filter.add_item("Maker: " + m)
	filter.item_selected.connect(func(_i: int) -> void: _apply_filter())
	add_child(filter)
	current_label = Label.new()
	current_label.theme_type_variation = "DimLabel"
	add_child(current_label)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.custom_minimum_size = Vector2(0, 200)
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
	tile.tooltip_text = "%s (%s)\n%s, %s, %s\nSKU %s" % [g.name, g.maker, g.type, g.texture, g.opacity, g.sku]
	var box := VBoxContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_PASS
	tile.add_child(box)
	var sw := ColorRect.new()
	sw.color = Color.from_string(str(g.color), Color.GRAY)
	sw.custom_minimum_size = Vector2(0, 26)
	sw.mouse_filter = Control.MOUSE_FILTER_PASS
	box.add_child(sw)
	var n := Label.new()
	n.text = str(g.name)
	n.clip_text = true
	n.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	n.mouse_filter = Control.MOUSE_FILTER_PASS
	box.add_child(n)
	var sub := Label.new()
	sub.text = "%s  $%.2f" % [g.maker, float(g.price_from_usd)]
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
	current_label.text = "Click a piece to assign" if g.is_empty() else "Glass: %s (Shift+click picks, right-click clears)" % g.name
	current_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	for tid in _tiles:
		(_tiles[tid] as Control).modulate = Color.WHITE if (id == "" or tid == id) else Color(1, 1, 1, 0.7)


func _apply_filter() -> void:
	var q := search.text.strip_edges().to_lower()
	var f: String = _filters[filter.selected]
	for g in library:
		var show := true
		if q != "" and q not in ("%s %s %s %s" % [g.name, g.maker, g.sku, g.type]).to_lower():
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
		l.text = "%s\n%d pc, %.1f sq in, ~$%.2f" % [g.get("name", id), u.pieces, u.area_in2, u.est_sheet_cost]
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(l)
		used_box.add_child(row)
		total += u.est_sheet_cost
	var t := Label.new()
	t.text = "Rough total ~$%.2f (1.3 waste)" % total
	t.theme_type_variation = "DimLabel"
	used_box.add_child(t)
