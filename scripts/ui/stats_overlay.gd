class_name StatsOverlay
extends PanelContainer
## F4 panel stats over the canvas's top-left corner, like a game's debug screen: a translucent
## block of label / value rows (InfoPanel.stats_rows plus view info). Clicks pass through.
## Toggled by the stats button in the status cluster or F4; main saves it as "stats_overlay".

const FONT_SIZE := 12
const Coord := preload("res://scripts/coord_input.gd")

var canvas: DesignCanvas
var library_count := -1
var library: Array = []  ## glass_library entries, for the cost estimate (main fills it)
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
	v.add_child(_lbl("Costs are estimates from list prices, not quotes.", Color(1, 1, 1, 0.5)))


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
	for row in cost_rows(canvas, library):
		r.append(row)
	return r


## Share of a sheet you can count on using after kerf, grain and awkward shapes (estimate).
const SHEET_YIELD := 0.7
const COST_SHEET := "12x12"


## Fraction like "7/32" or "0.25" -> inches.
static func _foil_in(t: String) -> float:
	var v: Variant = Coord.eval_number(t)
	return float(v) if v != null and float(v) > 0.0 else Economy.DEFAULT_FOIL_WIDTH


## Estimated cost of the design: glass both ways (by area at the sheet's per sq ft price, and
## by whole 12x12 sheets with a 70% yield), foil and solder from Economy, flux and patina flat.
## Returns {glass_area, glass_sheets, sheets, foil, solder, supplies, total, unassigned}.
static func cost_estimate(c: DesignCanvas, lib: Array) -> Dictionary:
	var by_id := {}
	for g in lib:
		by_id[String(g.get("id", ""))] = g
	var res := GlassAssign.resolve(c.pieces, c.project.glass_assignments)
	var area_by := {}
	var perims: Array = []
	var total_area := 0.0
	var unassigned := 0
	for i in c.pieces.size():
		var pc: Dictionary = c.pieces[i]
		var per := 0.0
		var poly: PackedVector2Array = pc.poly
		for j in poly.size():
			per += poly[j].distance_to(poly[(j + 1) % poly.size()])
		perims.append(per)
		total_area += float(pc.area)
		var gid := String(res.get(i, {}).get("glass_id", ""))
		if gid == "" or not by_id.has(gid):
			unassigned += 1
			continue
		area_by[gid] = float(area_by.get(gid, 0.0)) + float(pc.area)
	var sheet_area := Economy.size_area(COST_SHEET)
	var by_area := 0.0
	var by_sheet := 0.0
	var sheets := 0
	for gid in area_by:
		var price := Economy.sheet_price(by_id[gid], COST_SHEET)
		by_area += float(area_by[gid]) / sheet_area * price
		var n := maxi(1, ceili(float(area_by[gid]) / (sheet_area * SHEET_YIELD)))
		sheets += n
		by_sheet += n * price
	var cons := Economy.consumables(perims, total_area, _foil_in(c.project.foil))
	var supplies := Economy.FLAT_SUPPLIES_USD if not c.pieces.is_empty() else 0.0
	var parts := float(cons.foil_cost) + float(cons.solder_cost) + supplies
	return {"glass_area": by_area, "glass_sheets": by_sheet, "sheets": sheets, "foil": cons.foil_cost,
		"solder": cons.solder_cost, "solder_lb": cons.solder_lb, "supplies": supplies,
		"total": by_sheet + parts, "total_area": by_area + parts, "unassigned": unassigned}


static func cost_rows(c: DesignCanvas, lib: Array) -> Array:
	if c.pieces.is_empty():
		return []
	var e := cost_estimate(c, lib)
	var out: Array = []
	out.append(["Glass (per sq ft)", "~$%.2f" % e.glass_area])
	out.append(["Glass (whole %s sheets)" % COST_SHEET, "~$%.2f  (%d sheet%s)" % [e.glass_sheets, e.sheets, "" if e.sheets == 1 else "s"]])
	if int(e.unassigned) > 0:
		out.append(["No glass yet", "%d piece%s (not costed)" % [e.unassigned, "" if e.unassigned == 1 else "s"]])
	out.append(["Foil", "~$%.2f" % e.foil])
	out.append(["Solder", "~$%.2f  (%.2f lb)" % [e.solder, e.solder_lb]])
	out.append(["Flux, patina", "~$%.2f" % e.supplies])
	out.append(["Est. total", "~$%.2f  (by area ~$%.2f)" % [e.total, e.total_area]])
	return out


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
