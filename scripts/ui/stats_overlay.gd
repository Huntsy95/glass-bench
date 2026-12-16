class_name StatsOverlay
extends PanelContainer
## F4 panel stats over the canvas's top-left corner, like a game's debug screen: a translucent
## block of label / value rows (InfoPanel.stats_rows plus view info). Clicks pass through.
## Toggled by the stats button in the status cluster or F4; main saves it as "stats_overlay".

const FONT_SIZE := 12

var canvas: DesignCanvas
var library_count := -1
var _grid: GridContainer
var _timer := 0.0
var _sig := ""


func _init() -> void:
	name = "StatsOverlay"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.04, 0.05, 0.07, 0.62)
	sb.set_corner_radius_all(3)
	sb.content_margin_left = 8
	sb.content_margin_right = 10
	sb.content_margin_top = 5
	sb.content_margin_bottom = 6
	add_theme_stylebox_override("panel", sb)
	var v := VBoxContainer.new()
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_theme_constant_override("separation", 3)
	add_child(v)
	var head := _lbl("Panel stats  (F4)", Color(1, 0.85, 0.45))
	v.add_child(head)
	_grid = GridContainer.new()
	_grid.columns = 2
	_grid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_grid.add_theme_constant_override("h_separation", 14)
	_grid.add_theme_constant_override("v_separation", 1)
	v.add_child(_grid)
	v.add_child(_lbl("Foil and solder are estimates.", Color(1, 1, 1, 0.5)))


func setup(c: DesignCanvas) -> void:
	canvas = c
	refresh()


func _lbl(t: String, col := Color(0.93, 0.94, 0.96)) -> Label:
	var l := Label.new()
	l.text = t
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_theme_font_size_override("font_size", FONT_SIZE)
	l.add_theme_color_override("font_color", col)
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.8))
	l.add_theme_constant_override("shadow_offset_x", 1)
	l.add_theme_constant_override("shadow_offset_y", 1)
	return l


## Label / value rows shown now (stats plus zoom, tool, layer and selection).
func rows() -> Array:
	if canvas == null:
		return []
	var r := InfoPanel.stats_rows(canvas, library_count)
	var p := canvas.project
	var lname := String(p.layers[clampi(p.current_layer, 0, p.layers.size() - 1)].name) if not p.layers.is_empty() else "-"
	r.append(["Layers", "%d  (current: %s)" % [p.layers.size(), lname]])
	r.append(["Selected", str(canvas.selection.size())])
	r.append(["Tool", String(canvas.tool).capitalize()])
	r.append(["Zoom", "%d%%" % roundi(canvas.zoom * 100.0)])
	return r


func refresh() -> void:
	var r := rows()
	var sig := str(r)
	if sig == _sig:
		return
	_sig = sig
	for ch in _grid.get_children():
		_grid.remove_child(ch)
		ch.queue_free()
	for row in r:
		_grid.add_child(_lbl(String(row[0]) + ":", Color(0.72, 0.76, 0.82)))
		_grid.add_child(_lbl(String(row[1])))
	size = get_combined_minimum_size()


func _process(delta: float) -> void:
	if not visible or canvas == null:
		return
	_timer += delta
	if _timer >= 0.2:
		_timer = 0.0
		refresh()
