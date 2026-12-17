class_name DesignCanvas
extends Control
## Top-down drawing surface for the Design step.
## Select tool (the glass cutter): hover outlines, click selects, Shift or Ctrl adds,
## drag moves, drag a handle to reshape, drag on empty space to box select.
## Draw tools: left click places points. Middle or right drag pans, wheel zooms.

signal status_changed(text: String)
signal shapes_changed
signal tool_changed(tool: String)
signal cursor_moved(p_in: Vector2, from_pt: Variant)
signal option_changed(key: String, value: float)  ## typed offset distance / polar count
signal layer_list_changed  ## layers added, current layer moved, project loaded (rebuild the panel list)
signal layers_changed  ## any layer property changed (redraw, rebuild pieces)
signal current_glass_changed(id: String)
signal glass_changed  ## a glass was assigned / cleared / undone
signal project_resized  ## panel width/height changed (rescale, undo/redo of it): re-sync size fields
signal photo_changed  ## photo underlay attached, removed, or any of its settings changed
signal trace_guide_changed  ## preset trace guide picked, cleared, or its opacity / visibility / snap changed
signal measured(text: String)  ## a measure tool produced a result (for the command line history)

const Trim := preload("res://scripts/modify/trim.gd")
const Transform := preload("res://scripts/modify/transform.gd")
const Pieces := preload("res://scripts/pieces.gd")
const MODIFY_TOOLS := ["trim", "mirror", "rotate", "array", "polar", "offset", "scale", "fillet", "chamfer", "path_array"]
const PatternExport := preload("res://scripts/export/pattern_export.gd")
const Fillet := preload("res://scripts/modify/fillet.gd")
const Coord := preload("res://scripts/coord_input.gd")
const Measure := preload("res://scripts/measure.gd")
const Safety := preload("res://scripts/safety.gd")
const GlassAssign := preload("res://scripts/glass_assign.gd")
const Poly := preload("res://scripts/polygon.gd")
const MEASURE_TOOLS := ["dist", "radius", "angle", "area"]  ## never change shapes
const SELECTION_TOOLS := ["mirror", "rotate", "array", "polar", "scale", "path_array"]
const DRAW_TOOLS := ["line", "polyline", "line_al", "spline_cv", "box", "circle", "arc", "spline", "arc_sce", "arc_cse", "circle_d", "circle_2p", "circle_3p", "circle_ttr", "box_center", "box_3p", "polygon"]
const PICK_HOVER_TOOLS := ["trim", "offset", "fillet", "chamfer", "path_array", "circle_ttr"]

const PX_PER_IN := 48.0
const SNAP_RADIUS_PX := 12.0
const PICK_RADIUS_PX := 8.0
const HANDLE_PX := 6.0
const DRAG_START_PX := 4.0
const GRID_MODES := ["off", "square", "hex", "polar"]
const SNAP_KINDS := ["end", "mid", "center", "intersection", "tangent", "grid"]

var C_BENCH := Color("23262d")
var C_PAPER := Color("fbfaf6")
var C_PAPER_EDGE := Color("0e1117")
var C_GRID := Color(0.23, 0.63, 1.0, 0.35)
var C_GRID_MAJOR := Color(0.23, 0.63, 1.0, 0.6)
var C_LINE := Color("2a2d33")
var C_HOVER := Color(0.95, 0.72, 0.29, 0.55)
var C_SELECT := Color("f2b84b")
var C_PREVIEW := Color("e9576b")
var C_SNAP := Color("e9576b")
var C_BOX := Color(0.23, 0.63, 1.0, 0.15)
var C_CROSS := Color(0.19, 0.64, 0.42, 0.15)
var C_CROSS_EDGE := Color("30a46c")
var C_X := Color("e5484d")
var C_Y := Color("30a46c")
var C_Z := Color("3e63dd")
var C_INK := Color("0e1117")
var C_PAPER_SHADOW := Color(0, 0, 0, 0.35)
var C_PAPER_INNER := Color(0, 0, 0, 0.25)
var C_HANDLE := Color.WHITE
var PIECE_PALETTE: Array = [
	Color(0.97, 0.60, 0.65), Color(0.60, 0.80, 0.97), Color(0.70, 0.93, 0.65),
	Color(0.99, 0.86, 0.55), Color(0.80, 0.70, 0.96), Color(0.62, 0.92, 0.88),
]
var piece_alpha := 0.25
var line_width := 1.0  ## theme scale for shape line widths

var project := ProjectData.new()
var photo: PhotoTrace  ## photo underlay (null = none); mirrored into project.photo by photo_sync()
var _photo_cal: Array[Vector2] = []  ## calibrate tool: the two picked photo points (inches)
var _photo_op_tick := -100000
var _photo_drag := {}  ## active photo move / scale / rotate drag
## Preset trace guide (TraceGuides id, "" = none). Mirrored into project.trace_guide by trace_guide_sync().
var trace_guide_id := ""
var trace_guide_opacity := 0.3
var trace_guide_visible := true
var trace_guide_snap := true  ## osnap to the guide's corners and crossings
var _guide := {}  ## cached TraceGuides.build() for (id, panel size): {key, lines, fills, snaps}
var _guide_op_tick := -100000
const PHOTO_HANDLE_PX := 7.0
const PHOTO_ROT_OFFSET_PX := 28.0
var tool := "select"
var extend_mode := false  ## trim tool: plain clicks extend instead of cut (EXTEND command)
var grid_mode := "square"
## Default grid step for new installs and settings Reset (was 0.25 in; 1/2 in after playtest).
const DEFAULT_GRID_STEP_IN := 0.5
var grid_step_in := DEFAULT_GRID_STEP_IN
var snap_enabled := true
var snaps := {"end": true, "mid": true, "center": true, "intersection": true, "tangent": true, "grid": true}
var show_axes := true
var zoom := 1.0
var pan := Vector2(120, 60)
var selection: Array[int] = []
var ortho := false
var selecting_objects := false  ## selection tool picked with nothing selected: "select objects" sub-step
var show_numbers := false  ## overlay the export's reading-order piece numbers
var _number_labels: Array = []  ## cached per refresh_pieces: {text, at (inches)}
var show_pieces := true
var show_safety := true  ## advisory cut-safety markers (Designer mode)
var safety_issues: Array = []  ## cached Safety.analyze(pieces), rebuilt in refresh_pieces
var array_cols := 3
var array_rows := 1
var polar_count := 6
var offset_dist := 0.25
var fillet_radius := 0.25
var chamfer_dist := 0.25  ## chamfer tool: equal distance cut back along both lines
var path_count := 5  ## path array tool: number of copies along the path
var path_align := true  ## path array tool: turn copies with the path tangent
var ttr_radius := 0.5  ## circle_ttr tool radius (inches)
var polygon_sides := 6  ## polygon tool: number of sides (3-64), remembered
var polygon_inscribed := true  ## polygon tool: vertices on the circle (false = edge midpoints on it)
var polygon_star := false  ## polygon tool draws a star: points alternate between the radius and star_inner of it
var polygon_edge := false  ## polygon tool stays in "by edge" after each polygon
var star_inner := 0.5  ## star: inner radius as a fraction of the outer one (0.1-0.95)
## Ribbon variants that are the polygon tool in a given style.
const POLYGON_VARIANTS := ["polygon", "polygon_c", "polygon_e", "polygon_star"]
var _poly_stage := "sides"  ## polygon tool step: sides, center, mode, radius, edge
var _ttr: Array = []  ## circle_ttr picks: {i = shape index, at = click point}
var pieces: Array = []
var current_glass := ""  ## glass id the glass tool paints with
var current_grain := 0.0
var glass_library: Array = []  ## sheet catalog (GlassLibrary.load_all()), set by main
var _glass_fx := {}  ## piece index -> {color, alpha, lines (inch polylines), dots (inch points)}
var _glass_undo: Array = []  ## {tag = _undo.size() when taken, snap}
var _glass_redo: Array = []

var _clicks: Array[Vector2] = []
var _line_ang: Variant = null  ## line_al: the typed (or clicked) angle in degrees, null until given
var _hover := Vector2.ZERO
var _hover_raw := Vector2.ZERO
var _snap_kind := ""
var _hover_shape := -1
var _hover_handle := Vector2i(-1, -1)  # (shape index, handle index)
var _panning := false
var _press := {}  # active left-button gesture in the select tool
var _intersections := PackedVector2Array()
var _fitted := true  ## view still equals the last reset_view(): refit on window resize
var _piece_tris: Array = []  ## per piece: cached triangle indices of its polygon (empty = unfillable)
var _mod_shape := -1  # offset tool: shape waiting for its side click
var _undo: Array = []
var _redo: Array = []
var _font: Font
var _buf := ""  # typed-input buffer
var show_hud := true  ## cursor tooltip (length/angle, shape and piece readouts)
var _mouse_px := Vector2.ZERO
var _mouse_in := false
var _hover_piece := -1
var _measure := {}  # result overlay of the last measure tool run
var _mline: Array[Dictionary] = []  # angle tool: lines picked so far


func _init() -> void:
	shapes_changed.connect(_rebuild_cache)
	layers_changed.connect(_on_layers_changed)
	layer_list_changed.connect(_on_layers_changed)


func _ready() -> void:
	focus_mode = Control.FOCUS_ALL
	clip_contents = true
	_font = get_theme_default_font()
	resized.connect(_on_resized)
	_apply_cursor()


# ---------- coordinates ----------

func scale_px() -> float:
	return PX_PER_IN * zoom


func to_screen(p: Vector2) -> Vector2:
	return pan + Vector2(p.x, project.height_in - p.y) * scale_px()


func to_inches(sp: Vector2) -> Vector2:
	var q := (sp - pan) / scale_px()
	return Vector2(q.x, project.height_in - q.y)


func _on_resized() -> void:
	refresh_pieces()
	if _fitted:
		reset_view()


func reset_view() -> void:
	_fitted = true
	var s := minf((size.x - 80.0) / (project.width_in + 1.0), (size.y - 80.0) / (project.height_in + 1.0))
	zoom = maxf(0.2, s / PX_PER_IN)
	var panel_px := Vector2(project.width_in, project.height_in) * scale_px()
	pan = (size - panel_px) * 0.5
	queue_redraw()


# ---------- snapping ----------

func _rebuild_cache() -> void:
	_intersections = Geo.all_intersections(project.visible_shapes())
	refresh_pieces()


func _on_layers_changed() -> void:
	var keep: Array[int] = []
	for i in selection:
		if i < project.shapes.size() and _editable(i):
			keep.append(i)
	selection = keep
	_hover_shape = -1
	_rebuild_cache()


## Visible and unlocked: the shape can be picked and edited.
func _editable(i: int) -> bool:
	var sh: Dictionary = project.shapes[i]
	return project.shape_visible(sh) and not project.shape_locked(sh)


# ---------- layers ----------

func set_current_layer(i: int) -> void:
	project.current_layer = clampi(i, 0, project.layers.size() - 1)
	layer_list_changed.emit()


func add_layer(lname: String) -> int:
	project.layers.append(ProjectData.make_layer(lname))
	project.current_layer = project.layers.size() - 1
	layer_list_changed.emit()
	return project.current_layer


func set_layer_prop(i: int, key: String, value: Variant) -> void:
	if i < 0 or i >= project.layers.size():
		return
	project.layers[i][key] = value
	if key in ["visible", "locked", "cuts"]:
		layers_changed.emit()
	else:
		queue_redraw()


## Undo step that also restores the layer table (reorder, delete, reset).
func push_layer_undo() -> void:
	_push_undo()
	_undo[-1] = _snapshot(false, true)


func rename_layer(i: int, lname: String) -> bool:
	lname = lname.strip_edges()
	if i < 0 or i >= project.layers.size() or lname == "":
		return false
	var other := project.find_layer(lname)
	if other >= 0 and other != i:
		return false
	project.layers[i]["name"] = lname
	layer_list_changed.emit()
	return true


## Moves layer `from` to index `to`; shapes keep their layer (indices are remapped). Undoable.
func move_layer(from: int, to: int) -> bool:
	var n := project.layers.size()
	to = clampi(to, 0, n - 1)
	if from < 0 or from >= n or from == to:
		return false
	push_layer_undo()
	var order: Array = range(n)
	order.remove_at(from)
	order.insert(to, from)
	_apply_layer_order(order)
	return true


## Deletes a layer; its shapes move to the first remaining layer. Keeps at least one layer. Undoable.
func delete_layer(i: int) -> bool:
	if i < 0 or i >= project.layers.size() or project.layers.size() <= 1:
		return false
	push_layer_undo()
	var order: Array = range(project.layers.size())
	order.remove_at(i)
	_apply_layer_order(order)  # the deleted layer is not in the map: its shapes land on slot 0
	return true


## Default layer set: default layers get their stock color / weight / line type / cut flag and are
## shown and unlocked (missing ones come back), in stock order; other layers follow, back to theme
## color, hairline, solid, shown and unlocked. Shapes stay on their layers. Undoable.
func reset_layers() -> void:
	push_layer_undo()
	var defs := ProjectData.default_layers()
	var old := project.layers
	var used := {}
	var order: Array = []  # old index per new slot, -1 = new default layer
	var out: Array[Dictionary] = []
	for d in defs:
		var at := -1
		for k in old.size():
			if not used.has(k) and String(old[k].name).to_lower() == String(d.name).to_lower():
				at = k
				break
		if at >= 0:
			used[at] = true
		order.append(at)
		out.append(d.duplicate())
	for k in old.size():
		if used.has(k):
			continue
		var l: Dictionary = old[k].duplicate()
		var base := ProjectData.make_layer(String(l.name), null, 0.0, "solid", bool(l.get("cuts", true)))
		order.append(k)
		out.append(base)
	var remap := {}
	for slot in order.size():
		if order[slot] >= 0:
			remap[order[slot]] = slot
	for s in project.shapes:
		s["layer"] = remap.get(project.layer_of(s), 0)
	project.current_layer = remap.get(project.current_layer, 0)
	project.layers = out
	selection.clear()
	layer_list_changed.emit()
	layers_changed.emit()
	shapes_changed.emit()
	queue_redraw()


## order[new index] = old index.
func _apply_layer_order(order: Array) -> void:
	var remap := {}
	var out: Array[Dictionary] = []
	for slot in order.size():
		remap[order[slot]] = slot
		out.append(project.layers[order[slot]])
	for s in project.shapes:
		s["layer"] = remap.get(int(s.get("layer", 0)), 0)
	project.current_layer = remap.get(project.current_layer, 0)
	project.layers = out
	layer_list_changed.emit()
	layers_changed.emit()
	shapes_changed.emit()
	queue_redraw()


func layer_color(i: int) -> Color:
	var c: Variant = project.layers[i].color
	return c if c is Color else C_LINE


func move_selection_to_layer(i: int) -> void:
	if selection.is_empty() or i < 0 or i >= project.layers.size():
		return
	_push_undo()
	for k in selection:
		project.shapes[k]["layer"] = i
	shapes_changed.emit()
	_on_layers_changed()


## Scale every shape about the origin and the panel with it (RESCALE command).
func rescale_all(factor: float) -> bool:
	if factor <= 0.0:
		return false
	_push_undo()
	_undo.back()["glass"] = project.duplicate_glass()
	var out: Array[Dictionary] = []
	for sh in project.shapes:
		out.append_array(Transform.scale(sh, Vector2.ZERO, factor))
	project.shapes = out
	for g in project.glass_assignments:
		if g.has("point"):
			g["point"] = g["point"] * factor
	project.width_in *= factor
	project.height_in *= factor
	selection.clear()
	shapes_changed.emit()
	reset_view()
	project_resized.emit()
	return true


## Recomputes the closed pieces (glass patterns) from the current lines.
func refresh_pieces() -> void:
	# panel_pieces: the background around a floating design is not a piece (Pieces.PANEL_SHAPES).
	pieces = Pieces.panel_pieces(project.cut_shapes(), Rect2(0, 0, project.width_in, project.height_in), project.panel_shape)
	_piece_tris = []
	for pc in pieces:
		var poly: PackedVector2Array = pc.poly
		_piece_tris.append(Geometry2D.triangulate_polygon(poly) if poly.size() >= 3 else PackedInt32Array())
	safety_issues = Safety.analyze(pieces)
	_rebuild_glass_fx()
	_rebuild_numbers()
	queue_redraw()


## Panel shape (Pieces.PANEL_SHAPES): is the panel border a cut line? Re-finds the pieces.
func set_panel_shape(mode: String) -> bool:
	if not mode in Pieces.PANEL_SHAPES:
		return false
	project.panel_shape = mode
	shapes_changed.emit()  # -> _rebuild_cache -> refresh_pieces
	return true


## Same numbering as the pattern export (reading order), cached for the overlay.
func _rebuild_numbers() -> void:
	_number_labels = []
	if pieces.is_empty():
		return
	var info: Dictionary = PatternExport.piece_info(pieces)
	for i in pieces.size():
		_number_labels.append({"text": str(info.number[i]), "at": info.points[i]})


func set_show_safety(on: bool) -> void:
	show_safety = on
	queue_redraw()


## Centres the view on p (inches), zooming in a little if the view is wide.
func focus_point(p: Vector2, min_zoom := 1.5) -> void:
	_fitted = false
	zoom = maxf(zoom, min_zoom)
	pan = size * 0.5 - Vector2(p.x, project.height_in - p.y) * scale_px()
	queue_redraw()


## Safety issue marker under the cursor (inches), or {}.
func safety_at(p: Vector2) -> Dictionary:
	if not show_safety:
		return {}
	var r := 11.0 / scale_px()
	for x in safety_issues:
		if x.pos.distance_to(p) <= r:
			return x
	return {}


func _draw_safety() -> void:
	for x in safety_issues:
		var c := to_screen(x.pos)
		var col: Color = {"danger": C_X, "warn": Color("f2a93b"), "info": Color("5aa0e6")}[x.severity]
		var tri := PackedVector2Array([c + Vector2(0, -9), c + Vector2(8, 6), c + Vector2(-8, 6)])
		draw_colored_polygon(tri, col)
		draw_polyline(PackedVector2Array([tri[0], tri[1], tri[2], tri[0]]), C_INK, 1.5)
		if _font != null and x.severity != "info":
			draw_string(_font, c + Vector2(-2.5, 4.5), "!", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, C_INK)


func set_show_numbers(on: bool) -> void:
	show_numbers = on
	queue_redraw()


func glass_info(id: String) -> Dictionary:
	for g in glass_library:
		if g.get("id", "") == id:
			return g
	return {}


## Glass tool swatch: a small rounded chip of current_glass (colour, texture hint, ink outline)
## riding down-right of the cursor while it is over the canvas. Empty Rect2 when hidden.
const SWATCH_SIZE := Vector2(34, 26)
const SWATCH_OFFSET := Vector2(18, 16)


func glass_swatch_rect() -> Rect2:
	if current_glass == "" or tool != "glass" or not _mouse_in or glass_info(current_glass).is_empty():
		return Rect2()
	var p := _mouse_px + SWATCH_OFFSET
	if size.x > 0.0 and p.x + SWATCH_SIZE.x > size.x - 4.0:
		p.x = _mouse_px.x - SWATCH_OFFSET.x - SWATCH_SIZE.x
	if size.y > 0.0 and p.y + SWATCH_SIZE.y > size.y - 4.0:
		p.y = _mouse_px.y - SWATCH_OFFSET.y - SWATCH_SIZE.y
	return Rect2(p, SWATCH_SIZE)


func _draw_glass_swatch() -> void:
	var r := glass_swatch_rect()
	if not r.has_area():
		return
	var g := glass_info(current_glass)
	var col := Color.from_string(str(g.get("color", "#888888")), Color.GRAY)
	var sb := StyleBoxFlat.new()
	sb.set_corner_radius_all(6)
	sb.bg_color = Color(0, 0, 0, 0.35)
	draw_style_box(sb, Rect2(r.position + Vector2(3, 3), r.size))
	sb.bg_color = col
	draw_style_box(sb, r)
	var inner := r.grow(-4)
	var tex := str(g.get("texture", "smooth"))
	var typ := str(g.get("type", ""))
	var hint := Color(1, 1, 1, 0.55) if col.get_luminance() < 0.6 else Color(0, 0, 0, 0.3)
	if tex == "seedy":
		for k in 6:
			draw_circle(inner.position + inner.size * Vector2(fposmod(k * 0.37 + 0.1, 1.0), fposmod(k * 0.61 + 0.2, 1.0)), 1.6, hint)
	elif tex in ["ripple", "flemish", "krinkle", "muffle", "granite", "glue chip"]:
		for k in 3:
			var y := inner.position.y + inner.size.y * (k + 0.5) / 3.0
			var pts := PackedVector2Array()
			for j in 9:
				pts.append(Vector2(inner.position.x + inner.size.x * j / 8.0, y + sin(j * 1.4 + k) * 1.6))
			draw_polyline(pts, hint, 1.2, true)
	elif typ in ["streaky", "wispy"] or tex in ["streaky", "wispy"]:
		for k in 3:
			var x := inner.position.x + inner.size.x * (k + 0.3) / 3.0
			draw_line(Vector2(x, inner.position.y), Vector2(x + 6, inner.end.y), hint, 2.0, true)
	else:  # smooth: a glint
		draw_line(inner.position + Vector2(2, inner.size.y * 0.7), inner.position + Vector2(inner.size.x * 0.45, 1), Color(1, 1, 1, 0.45), 2.0, true)
	sb.bg_color = Color(0, 0, 0, 0)
	sb.draw_center = false
	sb.set_border_width_all(2)
	sb.border_color = C_INK
	draw_style_box(sb, r)


## Assigns glass to the piece containing p (inches). grain_deg rotates streaks / waves.
func assign_glass(p: Vector2, glass_id: String, grain_deg := 0.0) -> bool:
	var i := Pieces.piece_at(pieces, p)
	if i < 0:
		return false
	_push_glass_undo()
	project.glass_assignments = GlassAssign.without(pieces, project.glass_assignments, p)
	project.glass_assignments.append({"point": GlassAssign.interior_point(pieces[i].poly), "glass_id": glass_id, "grain_deg": grain_deg})
	_glass_changed()
	return true


func clear_glass(p: Vector2) -> bool:
	var before := project.glass_assignments.size()
	var kept := GlassAssign.without(pieces, project.glass_assignments, p)
	if kept.size() == before:
		return false
	_push_glass_undo()
	project.glass_assignments = kept
	_glass_changed()
	return true


## Glass assignment on the piece containing p, or {}.
func glass_at(p: Vector2) -> Dictionary:
	var i := Pieces.piece_at(pieces, p)
	return GlassAssign.resolve(pieces, project.glass_assignments).get(i, {}) if i >= 0 else {}


func _glass_changed() -> void:
	_rebuild_glass_fx()
	glass_changed.emit()
	queue_redraw()


func _push_glass_undo() -> void:
	_glass_undo.append({"tag": _undo.size(), "snap": project.duplicate_glass()})
	_glass_redo.clear()


func _rebuild_glass_fx() -> void:
	_glass_fx = {}
	if project.glass_assignments.is_empty():
		return
	var res := GlassAssign.resolve(pieces, project.glass_assignments)
	for i in res:
		var a: Dictionary = res[i]
		var g := glass_info(str(a.glass_id))
		if g.is_empty():
			continue
		_glass_fx[i] = _fx_for(i, g, float(a.get("grain_deg", 0.0)))


## Fill, texture lines and dots for glass `g` on piece `i` with its grain at `grain` degrees.
func _fx_for(i: int, g: Dictionary, grain: float) -> Dictionary:
	var col := Color.from_string(str(g.get("color", "#888888")), Color.GRAY)
	var op := str(g.get("opacity", "opaque"))
	var fx := {"color": col, "alpha": 0.5 if op == "clear" else (0.58 if op == "semi" else 0.65),
		"lines": [], "dots": PackedVector2Array()}
	var tex := str(g.get("texture", "smooth"))
	var typ := str(g.get("type", ""))
	var poly: PackedVector2Array = pieces[i].poly
	if tex == "seedy":
		fx.dots = _glass_dots(poly, i)
	elif tex in ["ripple", "flemish", "krinkle", "muffle", "granite", "glue chip", "mottle"]:
		fx.lines = _glass_lines(poly, grain, 0.3, 0.05)
	elif typ in ["streaky", "wispy"]:
		fx.lines = _glass_lines(poly, grain, 0.45 if typ == "streaky" else 0.7, 0.0)
	return fx


## Glass step: the piece last clicked (stays picked; the glass list previews on it). -1 = none.
var glass_target := -1
## Glass list tile under the mouse ("" = none): previews on glass_target.
var list_hover_glass := ""


func preview_glass_id() -> String:
	return list_hover_glass if (glass_target >= 0 and list_hover_glass != "") else current_glass


## Esc on the Glass step: put the glass down, plain cursor, no piece picked.
func drop_glass() -> void:
	current_glass = ""
	glass_target = -1
	list_hover_glass = ""
	current_glass_changed.emit("")
	queue_redraw()


## Glass tool: the piece under the cursor previews current_glass (before the click); a glass list
## hover previews on the picked piece instead.
func glass_preview_piece() -> int:
	if tool == "glass" and glass_target >= 0 and glass_target < pieces.size() and list_hover_glass != "" and not glass_info(list_hover_glass).is_empty():
		return glass_target
	if tool != "glass" or current_glass == "" or not _mouse_in or glass_info(current_glass).is_empty():
		return -1
	return _hover_piece if _hover_piece >= 0 and _hover_piece < pieces.size() else -1


const GRAIN_STEP := 15.0  ## Q / E or Ctrl+wheel turn of the glass grain (degrees)
const GRAIN_FINE := 5.0   ## with Shift (Shift+wheel)


## Turn the glass tool's grain. A hovered piece that already has this glass turns with it.
func turn_grain(dir: int, fine := false) -> void:
	current_grain = fposmod(current_grain + dir * (GRAIN_FINE if fine else GRAIN_STEP), 360.0)
	var i := glass_preview_piece()
	if i >= 0:
		var a: Dictionary = GlassAssign.resolve(pieces, project.glass_assignments).get(i, {})
		if str(a.get("glass_id", "")) == current_glass:
			assign_glass(GlassAssign.interior_point(pieces[i].poly), current_glass, current_grain)
	status_changed.emit("Grain %d°  (Q / E or Ctrl+wheel turn it, Shift = %d°)" % [roundi(current_grain), roundi(GRAIN_FINE)])
	queue_redraw()


func _glass_lines(poly: PackedVector2Array, grain_deg: float, spacing: float, wave: float) -> Array:
	var out: Array = []
	var r := Rect2(poly[0], Vector2.ZERO)
	for q in poly:
		r = r.expand(q)
	var c := r.get_center()
	var rad := r.size.length() * 0.5 + 0.1
	var d := Vector2.from_angle(deg_to_rad(grain_deg))
	var n := d.orthogonal()
	var count := mini(int(rad * 2.0 / spacing), 60)
	for k in count + 1:
		var off := -rad + k * spacing
		var line := PackedVector2Array()
		var steps := 24 if wave > 0.0 else 2
		for s in steps + 1:
			var t := float(s) / steps
			var w := sin(t * TAU * 3.0 + k) * wave if wave > 0.0 else 0.0
			line.append(c + n * (off + w) + d * lerpf(-rad, rad, t))
		for seg in Geometry2D.intersect_polyline_with_polygon(line, poly):
			out.append(seg)
	return out


func _glass_dots(poly: PackedVector2Array, seed_i: int) -> PackedVector2Array:
	var out := PackedVector2Array()
	var r := Rect2(poly[0], Vector2.ZERO)
	for q in poly:
		r = r.expand(q)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7919 + seed_i
	var step := maxf(0.28, sqrt(r.get_area() / 120.0))
	var y := r.position.y + step * 0.5
	while y < r.end.y:
		var x := r.position.x + step * 0.5
		while x < r.end.x:
			var p := Vector2(x + rng.randf_range(-0.4, 0.4) * step, y + rng.randf_range(-0.4, 0.4) * step)
			if Geometry2D.is_point_in_polygon(p, poly):
				out.append(p)
			x += step
		y += step
	return out


## Snaps a point in inches. Sets _snap_kind to what it snapped to ("" for none).
## `skip` lists shapes to ignore, such as ones being dragged.
func snap(p: Vector2, skip: Array[int] = []) -> Vector2:
	_snap_kind = ""
	if not snap_enabled:
		return p
	# Lambdas capture locals by value, so the running best lives in a Dictionary.
	var acc := {"p": p, "d": SNAP_RADIUS_PX / scale_px()}
	var consider := func(q: Vector2, kind: String) -> void:
		var d := p.distance_to(q)
		if d < acc.d:
			acc.d = d
			acc.p = q
			_snap_kind = kind
	for i in project.shapes.size():
		if i in skip:
			continue
		var s: Dictionary = project.shapes[i]
		if not project.shape_visible(s):
			continue
		if snaps.end:
			for q in Geo.endpoints(s):
				consider.call(q, "end")
		if snaps.mid:
			for q in Geo.midpoints(s):
				consider.call(q, "mid")
		if snaps.center and s.has("center"):
			consider.call(s.center, "center")
	if snaps.intersection and skip.is_empty():
		for q in _intersections:
			consider.call(q, "intersection")
	if snaps.tangent and not _clicks.is_empty() and tool in ["line", "polyline"]:
		for q in Geo.tangent_points(_clicks[_clicks.size() - 1], project.shapes):
			consider.call(q, "tangent")
	if _snap_kind == "" and trace_guide_snap and trace_guide_visible and trace_guide_id != "":
		for q in trace_guide_snap_points():
			consider.call(q, "guide")
	if _snap_kind != "":
		return acc.p
	if snaps.grid:
		match grid_mode:
			"square":
				_snap_kind = "grid"
				return p.snapped(Vector2(grid_step_in, grid_step_in))
			"hex":
				_snap_kind = "grid"
				return _snap_hex(p)
			"polar":
				_snap_kind = "grid"
				return _snap_polar(p)
	return p


func _hex_size() -> float:
	return grid_step_in * 2.0


func _snap_hex(p: Vector2) -> Vector2:
	var a := _hex_size()
	var w := sqrt(3.0) * a
	var h := 1.5 * a
	var best := p
	var best_d := INF
	var row := roundi(p.y / h)
	for r in range(row - 1, row + 2):
		var off := w * 0.5 if posmod(r, 2) == 1 else 0.0
		var col := roundi((p.x - off) / w)
		for c in range(col - 1, col + 2):
			var center := Vector2(c * w + off, r * h)
			var cands := [center]
			for i in 6:
				cands.append(center + Vector2.from_angle(PI / 6.0 + i * PI / 3.0) * a)
			for q in cands:
				var d: float = p.distance_to(q)
				if d < best_d:
					best_d = d
					best = q
	return best


func _snap_polar(p: Vector2) -> Vector2:
	var c := Vector2(project.width_in, project.height_in) * 0.5
	var v := p - c
	var r := snappedf(v.length(), grid_step_in * 2.0)
	var ang := snappedf(v.angle(), deg_to_rad(15.0))
	return c + Vector2.from_angle(ang) * r


# ---------- tools and state ----------

func set_hud(on: bool) -> void:
	show_hud = on
	queue_redraw()


func set_tool(t: String) -> void:
	if t == "hud":  # command HUD toggles the tooltip and keeps the current tool
		set_hud(not show_hud)
		return
	if t == "measure":
		t = "dist"
	var want_extend := t == "extend"
	if want_extend:
		t = "trim"
	var poly_variant := t if t in POLYGON_VARIANTS else ""
	if poly_variant != "":
		t = "polygon"
	tool = t
	_measure = {}
	_mline.clear()
	extend_mode = false
	_buf = ""
	_clicks.clear()
	_press = {}
	_mod_shape = -1
	_ttr.clear()
	_line_ang = null
	_poly_stage = "sides"
	_photo_cal.clear()
	_photo_drag = {}
	var msg := ""
	selecting_objects = false
	if t in SELECTION_TOOLS and selection.is_empty():
		selecting_objects = true  # AutoCAD style: pick objects, then Enter / Space / right-click
	elif t != "select" and t not in SELECTION_TOOLS:
		selection.clear()
	extend_mode = want_extend and tool == "trim"
	if poly_variant != "":  # a ribbon variant picks the polygon style up front
		polygon_star = poly_variant == "polygon_star"
		polygon_edge = poly_variant == "polygon_e"
		if poly_variant in ["polygon", "polygon_c"]:
			polygon_inscribed = poly_variant == "polygon"
		if polygon_edge:
			_poly_stage = "edge"
		elif polygon_star:
			_poly_stage = "center"
	_apply_cursor()
	tool_changed.emit(tool)
	status_changed.emit(msg if msg != "" else _tool_hint())
	queue_redraw()


func _apply_cursor() -> void:
	if tool != "select":
		mouse_default_cursor_shape = Control.CURSOR_CROSS
	elif _hover_handle.x >= 0 or _hover_shape >= 0:
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	else:
		mouse_default_cursor_shape = Control.CURSOR_ARROW


func cycle_grid() -> void:
	var i := GRID_MODES.find(grid_mode)
	grid_mode = GRID_MODES[(i + 1) % GRID_MODES.size()]
	status_changed.emit("Grid: %s" % grid_mode)
	queue_redraw()


func add_shape(s: Dictionary) -> void:
	_push_undo()
	if not s.has("layer"):
		s["layer"] = project.current_layer
	project.shapes.append(s)
	shapes_changed.emit()
	queue_redraw()


func delete_selected() -> void:
	if selection.is_empty():
		return
	_push_undo()
	var order := selection.duplicate()
	order.sort()
	order.reverse()
	for i in order:
		project.shapes.remove_at(i)
	selection.clear()
	_hover_shape = -1
	shapes_changed.emit()
	queue_redraw()


func select_all() -> void:
	selection.clear()
	for i in project.shapes.size():
		if _editable(i):
			selection.append(i)
	queue_redraw()


func _snapshot(with_glass := false, with_layers := false) -> Dictionary:
	var d := {"shapes": project.duplicate_shapes(), "w": project.width_in, "h": project.height_in,
		"photo": (photo.to_dict() if photo != null else project.photo.duplicate(true)),
		"guide": project.trace_guide.duplicate()}
	if with_glass:
		d["glass"] = project.duplicate_glass()
	if with_layers:
		d["layers"] = project.layers.duplicate(true)
		d["current_layer"] = project.current_layer
	return d


func _restore(d: Dictionary) -> void:
	project.shapes = d["shapes"]
	var resized_panel: bool = not is_equal_approx(project.width_in, d["w"]) or not is_equal_approx(project.height_in, d["h"])
	project.width_in = d["w"]
	project.height_in = d["h"]
	if d.has("glass"):
		project.glass_assignments = d["glass"]
	if d.has("photo"):
		var pd: Dictionary = d["photo"]
		var cur: Dictionary = photo.to_dict() if photo != null else project.photo
		if pd != cur:
			project.photo = pd.duplicate(true)
			photo = PhotoTrace.from_dict(project.photo, project.source_path.get_base_dir() if project.source_path != "" else "")
			_photo_cal.clear()
			_photo_drag = {}
			photo_changed.emit()
	if d.has("guide") and d["guide"] != project.trace_guide:
		_guide_from_project(d["guide"])
	if d.has("layers"):
		var ls: Array[Dictionary] = []
		ls.assign(d["layers"])
		project.layers = ls
		project.current_layer = clampi(int(d["current_layer"]), 0, ls.size() - 1)
	_reset_interaction()
	selection.clear()
	shapes_changed.emit()
	if d.has("layers"):
		layer_list_changed.emit()
	if resized_panel:
		if _fitted:
			reset_view()
		project_resized.emit()
	queue_redraw()


func _reset_interaction() -> void:
	selecting_objects = false
	_mod_shape = -1
	_hover_shape = -1
	_clicks.clear()
	_press = {}
	if _poly_stage in ["mode", "radius", "edge"]:
		_poly_stage = "center"


func undo() -> void:
	_reset_interaction()
	if not _glass_undo.is_empty() and _glass_undo.back().tag == _undo.size():
		_glass_redo.append({"tag": _undo.size(), "snap": project.duplicate_glass()})
		project.glass_assignments = _glass_undo.pop_back().snap
		_glass_changed()
		return
	if _undo.is_empty():
		return
	var d: Dictionary = _undo.pop_back()
	_redo.append(_snapshot(d.has("glass"), d.has("layers")))
	_restore(d)


func redo() -> void:
	_reset_interaction()
	if not _glass_redo.is_empty() and _glass_redo.back().tag == _undo.size():
		_glass_undo.append({"tag": _undo.size(), "snap": project.duplicate_glass()})
		project.glass_assignments = _glass_redo.pop_back().snap
		_glass_changed()
		return
	if _redo.is_empty():
		return
	var d: Dictionary = _redo.pop_back()
	_undo.append(_snapshot(d.has("glass"), d.has("layers")))
	_restore(d)


## True while a tool has something half-done that Esc should drop: typed input, picked
## points, a polygon option step, an angle tool pick, a tangent pick, an offset side.
func has_pending_input() -> bool:
	if tool == "select":
		return false
	if _buf != "" or not _clicks.is_empty() or not _mline.is_empty() or not _ttr.is_empty():
		return true
	if _mod_shape >= 0 or _line_ang != null or not _photo_cal.is_empty() or not _photo_drag.is_empty():
		return true
	return tool == "polygon" and (_poly_stage in ["mode", "radius"] or (_poly_stage == "edge" and not polygon_edge))


## Esc: mid-shape it drops only that shape and keeps the tool; with nothing in progress
## it puts the tool down and goes back to the glass cutter.
func cancel() -> void:
	if has_pending_input():
		_buf = ""
		_clicks.clear()
		_mline.clear()
		_ttr.clear()
		_mod_shape = -1
		_line_ang = null
		_photo_cal.clear()
		_photo_drag = {}
		_press = {}
		if tool == "polygon" and _poly_stage in ["mode", "radius", "edge"]:
			_poly_stage = "edge" if polygon_edge else "center"
		status_changed.emit(_tool_hint())
		queue_redraw()
		return
	_buf = ""
	_measure = {}
	_mline.clear()
	_clicks.clear()
	_press = {}
	_mod_shape = -1
	if tool != "select":
		set_tool("select")
	else:
		selection.clear()
		queue_redraw()


func load_project(p: ProjectData) -> void:
	project = p
	_undo.clear()
	_redo.clear()
	_glass_undo.clear()
	_glass_redo.clear()
	selection.clear()
	_clicks.clear()
	_mod_shape = -1
	_ttr.clear()
	_photo_cal.clear()
	_photo_drag = {}
	photo = PhotoTrace.from_dict(p.photo, p.source_path.get_base_dir() if p.source_path != "" else "")
	_guide_from_project(p.trace_guide)
	reset_view()
	layer_list_changed.emit()
	shapes_changed.emit()
	photo_changed.emit()
	if photo != null and photo.missing:
		status_changed.emit("Photo file not found: %s. The trace position is kept; use Insert photo to relink." % photo.path)


func _push_undo() -> void:
	_undo.append(_snapshot())
	if _undo.size() > 200:
		_undo.pop_front()
	_redo.clear()
	_glass_redo.clear()


func pick(p: Vector2) -> int:
	var best := -1
	var best_d := PICK_RADIUS_PX / scale_px()
	for i in project.shapes.size():
		if not _editable(i):
			continue
		var d := Geo.distance_to_shape(p, project.shapes[i])
		if d < best_d:
			best_d = d
			best = i
	return best


## Handle under the cursor on a selected shape, as (shape, handle) or (-1, -1).
func pick_handle(p: Vector2) -> Vector2i:
	var reach := (HANDLE_PX + 3.0) / scale_px()
	for i in selection:
		var hs := Geo.handles(project.shapes[i])
		for j in hs.size():
			if p.distance_to(hs[j]) < reach:
				return Vector2i(i, j)
	return Vector2i(-1, -1)


# ---------- drawing tools ----------

func _draw_click(p: Vector2) -> void:
	var cl: Dictionary = project.layers[clampi(project.current_layer, 0, project.layers.size() - 1)]
	if not cl.visible or cl.locked:
		var why := "hidden" if not cl.visible else "locked"
		status_changed.emit("Layer %s is %s. Pick another layer or turn it on." % [cl.name, why])
		_clicks.clear()
		return
	match tool:
		"line":  # two-point: one segment, then the next click starts a new line
			_clicks.append(p)
			if _clicks.size() == 2:
				if _clicks[0] != _clicks[1]:
					add_shape({"type": "line", "a": _clicks[0], "b": _clicks[1]})
				_clicks.clear()
		"polyline":  # segments chain from the last point until Enter, Esc or right-click
			_clicks.append(p)
			if _clicks.size() == 2:
				if _clicks[0] != _clicks[1]:
					add_shape({"type": "line", "a": _clicks[0], "b": _clicks[1]})
				_clicks = [p]
		"line_al":
			if _clicks.is_empty():
				_clicks.append(p)
				_line_ang = null
			elif _line_ang == null:
				if not p.is_equal_approx(_clicks[0]):  # a click gives the angle toward it
					_line_ang = rad_to_deg((p - _clicks[0]).angle())
			else:  # a click gives the length: the cursor projected on the angle ray
				line_al_length((p - _clicks[0]).dot(Vector2.from_angle(deg_to_rad(float(_line_ang)))))
		"spline_cv":
			if _clicks.is_empty() or not _clicks[_clicks.size() - 1].is_equal_approx(p):
				_clicks.append(p)
		"box":
			_clicks.append(p)
			if _clicks.size() == 2:
				var a := _clicks[0]
				if a.x != p.x and a.y != p.y:
					add_shape({"type": "box", "a": Vector2(minf(a.x, p.x), minf(a.y, p.y)), "b": Vector2(maxf(a.x, p.x), maxf(a.y, p.y))})
				_clicks.clear()
		"circle":
			_clicks.append(p)
			if _clicks.size() == 2:
				var r := _clicks[0].distance_to(p)
				if r > 0.0:
					add_shape({"type": "circle", "center": _clicks[0], "radius": r})
				_clicks.clear()
		"arc":
			_clicks.append(p)
			if _clicks.size() == 3:
				var arc := Geo.arc_from_three_points(_clicks[0], _clicks[1], _clicks[2])
				if not arc.is_empty():
					add_shape(arc)
				_clicks.clear()
		"spline":
			if _clicks.is_empty() or not _clicks[_clicks.size() - 1].is_equal_approx(p):
				_clicks.append(p)
		"arc_sce", "arc_cse":
			_clicks.append(p)
			if _clicks.size() == 3:
				var arc := _variant_arc(_clicks[0], _clicks[1], _clicks[2])
				if not arc.is_empty():
					add_shape(arc)
				_clicks.clear()
		"circle_d", "circle_2p":
			_clicks.append(p)
			if _clicks.size() == 2:
				var circ := _variant_circle(_clicks[0], _clicks[1])
				if not circ.is_empty():
					add_shape(circ)
				_clicks.clear()
		"circle_3p":
			_clicks.append(p)
			if _clicks.size() == 3:
				var cc: Variant = Geo.circumcenter(_clicks[0], _clicks[1], _clicks[2])
				if cc != null:
					add_shape({"type": "circle", "center": cc, "radius": Vector2(cc).distance_to(_clicks[0])})
				else:
					status_changed.emit("Circle 3P: the points are in a line.")
				_clicks.clear()
		"box_center":
			_clicks.append(p)
			if _clicks.size() == 2:
				var bx := _variant_box_center(_clicks[0], _clicks[1])
				if not bx.is_empty():
					add_shape(bx)
				_clicks.clear()
		"box_3p":
			_clicks.append(p)
			if _clicks.size() == 3:
				_add_shapes(_box3p_lines(_clicks[0], _clicks[1], _clicks[2]))
				_clicks.clear()
		"polygon":
			_poly_click(p)
	status_changed.emit(_tool_hint())


## Adds several shapes as one undo step (current layer unless they carry one).
func _add_shapes(list: Array[Dictionary]) -> void:
	if list.is_empty():
		return
	_push_undo()
	for s in list:
		if not s.has("layer"):
			s["layer"] = project.current_layer
		project.shapes.append(s)
	shapes_changed.emit()
	queue_redraw()


## CCW arc around c from s to e (e on the end ray), or sweep_deg degrees when e is null.
func _variant_arc(a: Vector2, b: Vector2, e: Variant, sweep_deg := 0.0) -> Dictionary:
	var c := a if tool == "arc_cse" else b
	var s := b if tool == "arc_cse" else a
	if c.is_equal_approx(s):
		return {}
	var st := (s - c).angle()
	var sweep := deg_to_rad(sweep_deg)
	if e != null:
		if c.is_equal_approx(e):
			return {}
		sweep = wrapf((Vector2(e) - c).angle() - st, 0.0, TAU)
	if absf(sweep) < 1e-9:
		return {}
	return {"type": "arc", "center": c, "radius": c.distance_to(s), "start": st, "sweep": sweep}


## circle_d (center + diameter point: diameter = their distance) or circle_2p (diameter ends).
func _variant_circle(a: Vector2, b: Vector2) -> Dictionary:
	var c := a
	var r := a.distance_to(b) * 0.5
	if tool == "circle_2p":
		c = (a + b) * 0.5
	if r <= 0.0:
		return {}
	return {"type": "circle", "center": c, "radius": r}


func _variant_box_center(c: Vector2, corner: Vector2) -> Dictionary:
	var h := (corner - c).abs()
	if h.x <= 0.0 or h.y <= 0.0:
		return {}
	return {"type": "box", "a": c - h, "b": c + h}


## Four lines of the rectangle with first edge a-b and the far side through h.
func _box3p_lines(a: Vector2, b: Vector2, h: Vector2) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var d := b - a
	if d.length() < 1e-9:
		return out
	var n := Vector2(-d.y, d.x).normalized()
	var off := n * (h - a).dot(n)
	if off.length() < 1e-9:
		return out
	var q := [a, b, b + off, a + off]
	for i in 4:
		out.append({"type": "line", "a": q[i], "b": q[(i + 1) % 4]})
	return out


# ---------- polygon (AutoCAD POLYGON: sides, center, Inscribed / Circumscribed, radius; or Edge) ----------

## One polygon click. A click at the sides or I/C prompt accepts the remembered value.
func _poly_click(p: Vector2) -> void:
	match _poly_stage:
		"sides", "center":
			_clicks = [p]
			_poly_stage = "radius" if polygon_star else "mode"
		"mode", "radius":
			if _clicks.is_empty():
				_clicks = [p]
				_poly_stage = "mode"
				return
			_poly_finish(_poly_pts(_clicks[0], p))
		"edge":
			_clicks.append(p)
			if _clicks.size() == 2:
				_poly_finish(Poly.edge_points(_clicks[0], _clicks[1], polygon_sides))


## Adds the outline as one undo step and goes back to the center prompt.
func _poly_finish(pts: PackedVector2Array) -> bool:
	var lines := Poly.to_lines(pts)
	_clicks.clear()
	_poly_stage = "edge" if polygon_edge else "center"
	if lines.is_empty():
		status_changed.emit("Polygon: the radius is zero.")
		return false
	_add_shapes(lines)
	return true


## Polygon vertices the cursor would make now (preview), or empty.
func polygon_preview() -> PackedVector2Array:
	if tool != "polygon" or _clicks.is_empty():
		return PackedVector2Array()
	if _poly_stage == "edge":
		return Poly.edge_points(_clicks[0], _hover, polygon_sides) if _clicks.size() == 1 else PackedVector2Array()
	return _poly_pts(_clicks[0], _hover)


## Outline for center c with the cursor at p: a star or a regular polygon.
func _poly_pts(c: Vector2, p: Vector2) -> PackedVector2Array:
	if polygon_star:
		return Poly.star_points(c, c.distance_to(p), star_inner, polygon_sides, (p - c).angle())
	return Poly.from_cursor(c, p, polygon_sides, polygon_inscribed)


## The ribbon variant matching the current polygon style.
func polygon_variant() -> String:
	if polygon_star:
		return "polygon_star"
	if polygon_edge:
		return "polygon_e"
	return "polygon" if polygon_inscribed else "polygon_c"


func set_star_inner(v: float) -> void:
	star_inner = clampf(v, 0.1, 0.95)
	option_changed.emit("star_inner", star_inner)
	queue_redraw()


func polygon_stage() -> String:
	return _poly_stage


## Set the side count (clamped 3-64, remembered). At the sides prompt it moves on to the center.
func set_polygon_sides(n: Variant) -> void:
	polygon_sides = Poly.clamp_sides(n)
	option_changed.emit("polygon_sides", float(polygon_sides))
	if _poly_stage == "sides":
		_poly_stage = "center"
	status_changed.emit(_tool_hint())
	queue_redraw()


## Typed polygon option: I (inscribed), C (circumscribed), E (edge), or full words.
## Returns false when the text is not an option at this step.
func polygon_option(text: String) -> bool:
	if tool != "polygon":
		return false
	var w := text.strip_edges().to_lower()
	if w == "":
		return false
	if "inscribed".begins_with(w) or "circumscribed".begins_with(w):
		if _poly_stage == "edge":
			return false
		polygon_inscribed = w.begins_with("i")
		polygon_star = false
		option_changed.emit("polygon_inscribed", 1.0 if polygon_inscribed else 0.0)
		if _poly_stage == "mode":
			_poly_stage = "radius"
	elif "edge".begins_with(w) and _poly_stage in ["sides", "center"]:
		_clicks.clear()
		_poly_stage = "edge"
		polygon_star = false
	else:
		return false
	_buf = ""
	status_changed.emit(_tool_hint())
	queue_redraw()
	return true


## Empty Enter / Space at a polygon prompt that has a remembered answer.
func _poly_accept() -> bool:
	match _poly_stage:
		"sides":
			_poly_stage = "center"
		"mode":
			_poly_stage = "radius"
		_:
			return false
	status_changed.emit(_tool_hint())
	queue_redraw()
	return true


func _poly_hint() -> String:
	var mode := "Inscribed" if polygon_inscribed else "Circumscribed"
	if polygon_star and _poly_stage in ["sides", "center"]:
		return "Star (%d points): click the center. Type a number to change the points." % polygon_sides
	if polygon_star:
		return "Star: click the outer radius (sets the rotation too) or type it. Inner depth %d%% in tool options." % roundi(star_inner * 100.0)
	match _poly_stage:
		"sides":
			return "Polygon: type the number of sides <%d> and press Enter (3-64), or click the center." % polygon_sides
		"center":
			return "Polygon (%d sides): click the center, or press E for Edge. Type a number to change the sides." % polygon_sides
		"mode":
			return "Polygon: I inscribed (vertices on the circle) or C circumscribed (sides touch it) <%s>. Enter keeps it, or click the radius." % mode.substr(0, 1)
		"radius":
			return "Polygon %s: click the radius (sets the rotation too) or type it. I / C switches." % mode.to_lower()
		"edge":
			return "Polygon edge: click the first end of an edge." if _clicks.is_empty() else "Polygon edge: click the second end (the polygon grows to the left)."
	return ""


## circle_ttr: pick a line or circle. After two picks, a click or typed radius makes the circle.
func _ttr_click(raw: Vector2) -> void:
	var cl: Dictionary = project.layers[clampi(project.current_layer, 0, project.layers.size() - 1)]
	if not cl.visible or cl.locked:
		status_changed.emit("Layer %s is hidden or locked. Pick another layer." % cl.name)
		return
	if _ttr.size() >= 2:
		_ttr_finish()
		return
	var i := pick(raw)
	if i < 0 or _ttr_shape(i, raw).is_empty():
		status_changed.emit("Circle TTR: click a line, rectangle side, arc or circle.")
		return
	_ttr.append({"i": i, "at": raw})
	status_changed.emit(_tool_hint())
	queue_redraw()


func _ttr_shape(i: int, at: Vector2) -> Dictionary:
	var s: Dictionary = project.shapes[i]
	match s.get("type", ""):
		"line", "circle", "arc":
			return s
		"box":
			return Fillet.line_for(s, at)
	return {}


func _ttr_circle() -> Dictionary:
	if _ttr.size() < 2 or _ttr[0].i >= project.shapes.size() or _ttr[1].i >= project.shapes.size():
		return {}
	var s1 := _ttr_shape(_ttr[0].i, _ttr[0].at)
	var s2 := _ttr_shape(_ttr[1].i, _ttr[1].at)
	if s1.is_empty() or s2.is_empty():
		return {}
	var r := Geo.ttr_circle(s1, s2, ttr_radius, _ttr[0].at, _ttr[1].at)
	if r.is_empty():
		return {}
	return {"type": "circle", "center": r.center, "radius": r.radius}


func _ttr_finish() -> bool:
	var c := _ttr_circle()
	if c.is_empty():
		status_changed.emit("Circle TTR: no circle of radius %s in touches both." % String.num(ttr_radius, 4))
		return false
	add_shape(c)
	_ttr.clear()
	status_changed.emit(_tool_hint())
	return true


## Spline tool: turn the clicked fit points into a spline shape.
func finish_spline() -> bool:
	if tool == "spline_cv":
		return _finish_spline_cv()
	var ok := tool == "spline" and _clicks.size() >= 2
	if ok:
		# duplicate(): Array(typed_array) returns the SAME array, so clear() below would empty the shape.
		add_shape({"type": "spline", "pts": Array(_clicks.duplicate())})
	_clicks.clear()
	status_changed.emit(_tool_hint())
	queue_redraw()
	return ok


## Spline CV: the clicked control vertices pull a smooth (uniform cubic B-spline) curve that
## starts and ends on the first and last vertex. Saved as an ordinary spline (sampled fit points).
func _finish_spline_cv() -> bool:
	var ok := _clicks.size() >= 2
	if ok:
		add_shape({"type": "spline", "pts": cv_fit_points(Array(_clicks.duplicate()))})
	_clicks.clear()
	status_changed.emit(_tool_hint())
	queue_redraw()
	return ok


## Fit points (on the curve) for a cubic B-spline with control vertices `cv`, clamped to the
## end vertices with phantom points, sampled three times per span.
static func cv_fit_points(cv: Array) -> Array:
	var n := cv.size()
	if n < 3:
		return cv.duplicate()
	var q: Array = [2.0 * Vector2(cv[0]) - Vector2(cv[1])]
	q.append_array(cv)
	q.append(2.0 * Vector2(cv[n - 1]) - Vector2(cv[n - 2]))
	var out: Array = []
	for i in n - 1:
		for t in [0.0, 1.0 / 3.0, 2.0 / 3.0]:
			out.append(_bspline_pt(q[i], q[i + 1], q[i + 2], q[i + 3], t))
	out.append(Vector2(cv[n - 1]))
	return out


static func _bspline_pt(p0: Vector2, p1: Vector2, p2: Vector2, p3: Vector2, t: float) -> Vector2:
	var t2 := t * t
	var t3 := t2 * t
	return (p0 * (1.0 - t) * (1.0 - t) * (1.0 - t) + p1 * (3.0 * t3 - 6.0 * t2 + 4.0)
		+ p2 * (-3.0 * t3 + 3.0 * t2 + 3.0 * t + 1.0) + p3 * t3) / 6.0


## Line angle and length: draw the segment of this length along the given angle, then chain
## from its end (the next angle is asked for again).
func line_al_length(length: float) -> bool:
	if tool != "line_al" or _clicks.is_empty() or _line_ang == null or absf(length) < 1e-6:
		status_changed.emit(_tool_hint())
		return false
	var a := _clicks[0]
	var b := a + Vector2.from_angle(deg_to_rad(float(_line_ang))) * length
	add_shape({"type": "line", "a": a, "b": b})
	_clicks = [b]
	_line_ang = null
	status_changed.emit(_tool_hint())
	queue_redraw()
	return true


## Polyline / angle-and-length: Enter ends the chain (the tool stays on for a new one).
func end_chain() -> void:
	_clicks.clear()
	_line_ang = null
	status_changed.emit(_tool_hint())
	queue_redraw()


func _tool_hint() -> String:
	if selecting_objects:
		return "%s: select objects (click or drag a box), then press Enter or Space." % tool.capitalize().replace("_", " ")
	match tool:
		"photo_move":
			if photo == null:
				return "Move photo: insert a photo first."
			return "Move photo: photo is locked, unlock it in the Photo trace card." if photo.locked else "Move photo: drag to move, a corner to scale, the round handle to rotate. Esc to finish."
		"photo_cal":
			if photo == null:
				return "Calibrate: insert a photo first."
			return ["Calibrate photo: click the first point on the photo.", "Calibrate photo: click the second point.",
				"Calibrate photo: type the real distance between the points (math ok, e.g. 3 1/2) and press Enter."][_photo_cal.size()]
		"select":
			return "Pointer: click to select, Shift or Ctrl adds. Drag right to window select, left to crossing select."
		"line":
			return "Line: click the start. Esc goes back to the pointer." if _clicks.is_empty() else "Line: click the end point."
		"polyline":
			return "Polyline: click the start." if _clicks.is_empty() else "Polyline: click the next point. Enter, Esc or right-click ends."
		"line_al":
			if _clicks.is_empty():
				return "Line angle and length: click the start point."
			if _line_ang == null:
				return "Line angle and length: type the angle in degrees (counter-clockwise from right) and press Enter, or click a direction."
			return "Line angle and length: angle %s°. Type the length and press Enter, or click." % String.num(float(_line_ang), 2)
		"spline_cv":
			return "Spline CV: click the first control vertex." if _clicks.is_empty() else "Spline CV: click control vertices (%d so far). Enter, Space or right-click finishes, Esc cancels." % _clicks.size()
		"box":
			return "Rectangle: click one corner." if _clicks.is_empty() else "Rectangle: click the opposite corner."
		"circle":
			return "Circle: click the center." if _clicks.is_empty() else "Circle: click to set the radius."
		"arc":
			return ["Arc: click the start point.", "Arc: click the end point.", "Arc: click a point the arc passes through."][_clicks.size()]
		"arc_sce":
			return ["Arc SCE: click the start point.", "Arc SCE: click the center.", "Arc SCE: click the end point (or type the included angle in degrees)."][_clicks.size()]
		"arc_cse":
			return ["Arc CSE: click the center.", "Arc CSE: click the start point.", "Arc CSE: click the end point (or type the included angle in degrees)."][_clicks.size()]
		"circle_d":
			return "Circle D: click the center." if _clicks.is_empty() else "Circle D: click the diameter point (or type the diameter)."
		"circle_2p":
			return "Circle 2P: click the first diameter end." if _clicks.is_empty() else "Circle 2P: click the second diameter end."
		"circle_3p":
			return ["Circle 3P: click the first point.", "Circle 3P: click the second point.", "Circle 3P: click the third point."][_clicks.size()]
		"circle_ttr":
			if _ttr.size() >= 2:
				return "Circle TTR: radius %s in. Type a radius, or click to accept." % String.num(ttr_radius, 4)
			return "Circle TTR: click the %s line or circle (radius %s in, type a number to change)." % ["first" if _ttr.is_empty() else "second", String.num(ttr_radius, 4)]
		"box_center":
			return "Rectangle C: click the center." if _clicks.is_empty() else "Rectangle C: click a corner (or type the square side)."
		"box_3p":
			return ["Rectangle 3P: click the first edge start.", "Rectangle 3P: click the first edge end.", "Rectangle 3P: click a point for the height (or type it)."][_clicks.size()]
		"polygon":
			return _poly_hint()
		"chamfer":
			if _mod_shape < 0:
				return "Chamfer: click the first line (distance %s in, type a number to change)" % String.num(chamfer_dist, 4)
			return "Chamfer: click the second line"
		"path_array":
			return "Path array: click the path (line, arc, circle or spline) for %d copies (type a number to change)" % path_count
		"spline":
			return "Spline: click the first point." if _clicks.is_empty() else "Spline: click points (%d so far). Enter, Space or right-click finishes, Esc cancels." % _clicks.size()
		"fillet":
			if _mod_shape < 0:
				return "Fillet: click the first line (radius %s in, type a number to change)" % String.num(fillet_radius, 4)
			return "Fillet: click the second line"
		"trim":
			return "Trim: click the part of a shape to remove. Shift+click extends. Esc exits."
		"mirror":
			return "Mirror: pick first point of mirror line" if _clicks.is_empty() else "Mirror: pick second point of mirror line"
		"rotate":
			return "Rotate: pick the pivot point" if _clicks.is_empty() else "Rotate: pick a point to set the angle"
		"array":
			return "Array: pick the base point" if _clicks.is_empty() else "Array: pick the second point (sets spacing, %dx%d)" % [array_cols, array_rows]
		"polar":
			return "Polar array: pick the center (%d copies in all)" % polar_count
		"offset":
			return "Offset: click a shape (distance %s in)" % offset_dist if _mod_shape < 0 else "Offset: click the side to offset toward"
		"dist":
			return "Distance: pick the first point" if _clicks.is_empty() else "Distance: pick the second point"
		"radius":
			return "Radius: click an arc or circle"
		"angle":
			if not _mline.is_empty():
				return "Angle: click the second line"
			return ["Angle: pick the vertex, or click a line", "Angle: pick the first point", "Angle: pick the second point"][mini(_clicks.size(), 2)]
		"area":
			return "Area: click inside a piece, or pick points (Shift+click to start a polygon)" if _clicks.is_empty() else "Area: %d points. Enter or right-click closes." % _clicks.size()
		"scale":
			return "Scale: pick the base point" if _clicks.is_empty() else "Scale: type a factor (12/8), or click: factor = distance from base in inches"
	return ""


# ---------- modify tools ----------

func _ortho_point(p: Vector2) -> Vector2:
	if not ortho or _clicks.is_empty():
		return p
	var a := _clicks[_clicks.size() - 1]
	return Vector2(p.x, a.y) if absf(p.x - a.x) >= absf(p.y - a.y) else Vector2(a.x, p.y)


func _selected_shapes() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for i in selection:
		if i < project.shapes.size():
			out.append(project.shapes[i].duplicate(true))
	return out


## One canvas click in inches (what _gui_input does for non-select tools). Snaps itself.
## With exact = true (typed input) the point is used as is: no snap, no ortho.
func click_at(p_in: Vector2, shift := false, exact := false) -> void:
	if tool == "select":
		return
	if tool == "glass":
		_glass_click(p_in, shift)
		return
	if tool == "photo_cal":
		_photo_cal_click(p_in)
		return
	if tool == "photo_move":
		return
	if selecting_objects:
		var hit := pick(p_in)
		if hit >= 0 and hit not in selection and _editable(hit):
			selection.append(hit)
		status_changed.emit("%d selected. Click more, then press Enter or Space." % selection.size())
		queue_redraw()
		return
	if tool in MEASURE_TOOLS:
		_measure_click(p_in, shift, exact)
	elif tool in MODIFY_TOOLS:
		_modify_click(p_in, shift, exact)
	elif tool == "circle_ttr":
		_ttr_click(p_in)
	else:
		var p := p_in if exact else snap(p_in)
		if not exact:
			p = _ortho_point(p)
		_draw_click(p)


## Ends the "select objects" sub-step and continues the tool's normal steps.
## Returns false (and stays in the sub-step) when nothing is selected.
func confirm_objects() -> bool:
	if not selecting_objects:
		return false
	if selection.is_empty():
		status_changed.emit("Nothing selected yet. Click a shape, or press Esc to cancel.")
		return false
	selecting_objects = false
	_clicks.clear()
	status_changed.emit(_tool_hint())
	queue_redraw()
	return true


## Glass tool: click assigns current_glass, Shift+click picks the glass of the piece.
func _glass_click(p_in: Vector2, shift: bool) -> void:
	var hit := Pieces.piece_at(pieces, p_in)
	if current_glass == "" and not shift:
		# no glass in hand: clicking a piece picks it up again (its glass, if it has one)
		glass_target = hit
		var a0 := glass_at(p_in)
		if not a0.is_empty():
			current_glass = str(a0.glass_id)
			current_grain = float(a0.grain_deg)
		current_glass_changed.emit(current_glass)
		queue_redraw()
		return
	glass_target = hit
	if shift:
		var a := glass_at(p_in)
		if not a.is_empty():
			current_glass = str(a.glass_id)
			current_grain = float(a.grain_deg)
			current_glass_changed.emit(current_glass)
	elif current_glass != "":
		assign_glass(p_in, current_glass, current_grain)


## Indices of shapes on hidden layers (never used as trim/extend cutters).
func _hidden_indices() -> Dictionary:
	var h := {}
	for i in project.shapes.size():
		if not project.shape_visible(project.shapes[i]):
			h[i] = true
	return h


func _append_shapes(list: Array[Dictionary]) -> Array[int]:
	var idx: Array[int] = []
	for s in list:
		project.shapes.append(s)
		idx.append(project.shapes.size() - 1)
	return idx


func _modify_click(raw: Vector2, shift: bool, exact := false) -> void:
	if _mod_shape >= project.shapes.size():
		_mod_shape = -1
		_clicks.clear()
	match tool:
		"trim":
			var i := pick(raw)
			if i >= 0:
				var res: Array[Dictionary] = []
				if shift or extend_mode:
					res.append(Trim.extend(project.shapes, i, raw, _hidden_indices()))
				else:
					res = Trim.trim(project.shapes, i, raw, _hidden_indices())
				if not (res.size() == 1 and res[0] == project.shapes[i]):
					_push_undo()
					var lay: int = project.layer_of(project.shapes[i])
					for r in res:
						r["layer"] = lay
					project.shapes.remove_at(i)
					_append_shapes(res)
					selection.clear()
					_hover_shape = -1
					shapes_changed.emit()
		"path_array":
			var pi := pick(raw)
			if pi >= 0 and not selection.is_empty():
				var copies := Transform.path_array(_selected_shapes(), _selection_center(), project.shapes[pi], path_count, path_align)
				if not copies.is_empty():
					_push_undo()
					_append_shapes(copies)
					shapes_changed.emit()
		"fillet", "chamfer":
			if _mod_shape < 0:
				_mod_shape = pick(raw)
				_clicks = [raw]
			else:
				var j := pick(raw)
				var plan := Fillet.plan(project.shapes, _mod_shape, _clicks[0], j, raw, chamfer_dist if tool == "chamfer" else fillet_radius, tool == "chamfer")
				if plan.ok:
					_push_undo()
					var rm: Array = plan.remove.duplicate()
					rm.sort()
					rm.reverse()
					for k in rm:
						project.shapes.remove_at(k)
					_append_shapes(plan.add)
					selection.clear()
					_hover_shape = -1
					shapes_changed.emit()
				else:
					status_changed.emit(plan.msg)
				_mod_shape = -1
				_clicks.clear()
		"offset":
			if _mod_shape < 0:
				_mod_shape = pick(raw)
			else:
				var res := Transform.offset(project.shapes[_mod_shape], offset_dist, raw if exact else snap(raw))
				if not res.is_empty():
					_push_undo()
					_append_shapes(res)
					shapes_changed.emit()
				_mod_shape = -1
		"mirror", "rotate", "array":
			var p := raw if exact else snap(raw)
			if not exact:
				p = _ortho_point(p)
			_clicks.append(p)
			if _clicks.size() == 2:
				_finish_two_point(_clicks[0], _clicks[1])
				_clicks.clear()
		"scale":
			_clicks.append(raw if exact else _ortho_point(snap(raw)))
			if _clicks.size() == 2:
				scale_selection(_clicks[0], _clicks[0].distance_to(_clicks[1]))
				_clicks.clear()
		"polar":
			var c := raw if exact else snap(raw)
			var src := _selected_shapes()
			var copies := Transform.polar_array(src, c, polar_count)
			if not copies.is_empty():
				_push_undo()
				_append_shapes(copies)
				shapes_changed.emit()
	status_changed.emit(_tool_hint())
	queue_redraw()


func _selection_center() -> Vector2:
	var r := Rect2()
	var first := true
	for i in selection:
		if i < project.shapes.size():
			var b := Geo.bounds(project.shapes[i])
			r = b if first else r.merge(b)
			first = false
	return r.get_center()


## Scales the selection in place about `base`. Undoable. Returns false for factor <= 0.
func scale_selection(base: Vector2, factor: float) -> bool:
	if factor <= 0.0 or selection.is_empty():
		status_changed.emit("Scale factor must be above zero.")
		return false
	var out: Array[Dictionary] = []
	for s in _selected_shapes():
		out.append_array(Transform.scale(s, base, factor))
	_push_undo()
	var order := selection.duplicate()
	order.sort()
	order.reverse()
	for i in order:
		project.shapes.remove_at(i)
	selection = _append_shapes(out)
	shapes_changed.emit()
	status_changed.emit("Scaled x%s" % String.num(factor, 4))
	queue_redraw()
	return true


func _finish_two_point(a: Vector2, b: Vector2) -> void:
	if a.is_equal_approx(b):
		return
	var src := _selected_shapes()
	if src.is_empty():
		return
	match tool:
		"mirror":
			var out: Array[Dictionary] = []
			for s in src:
				out.append_array(Transform.mirror(s, a, b))
			_push_undo()
			selection = _append_shapes(out)
		"rotate":
			var out: Array[Dictionary] = []
			for s in src:
				out.append_array(Transform.rotate(s, a, (b - a).angle()))
			_push_undo()
			var order := selection.duplicate()
			order.sort()
			order.reverse()
			for i in order:
				project.shapes.remove_at(i)
			selection = _append_shapes(out)
		"array":
			var d := b - a
			var copies := Transform.rect_array(src, array_cols, array_rows, d.x, d.y)
			if copies.is_empty():
				return
			_push_undo()
			_append_shapes(copies)
	shapes_changed.emit()


## Ghost of what the current tool would produce at the hover point.
func _ghost_shapes() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var h := _hover
	match tool:
		"mirror":
			if _clicks.size() == 1 and not _clicks[0].is_equal_approx(h):
				for s in _selected_shapes():
					out.append_array(Transform.mirror(s, _clicks[0], h))
		"rotate":
			if _clicks.size() == 1 and not _clicks[0].is_equal_approx(h):
				for s in _selected_shapes():
					out.append_array(Transform.rotate(s, _clicks[0], (h - _clicks[0]).angle()))
		"array":
			if _clicks.size() == 1:
				var d := h - _clicks[0]
				out = Transform.rect_array(_selected_shapes(), array_cols, array_rows, d.x, d.y)
		"polar":
			out = Transform.polar_array(_selected_shapes(), _hover, polar_count)
		"scale":
			if _clicks.size() == 1:
				var f := _clicks[0].distance_to(_hover)
				if f > 0.0:
					for s in _selected_shapes():
						out.append_array(Transform.scale(s, _clicks[0], f))
		"path_array":
			if _hover_shape >= 0 and _hover_shape < project.shapes.size() and not selection.is_empty():
				out = Transform.path_array(_selected_shapes(), _selection_center(), project.shapes[_hover_shape], path_count, path_align)
		"fillet", "chamfer":
			if _mod_shape >= 0 and _mod_shape < project.shapes.size() and not _clicks.is_empty() and _hover_shape >= 0:
				var plan := Fillet.plan(project.shapes, _mod_shape, _clicks[0], _hover_shape, _hover_raw, chamfer_dist if tool == "chamfer" else fillet_radius, tool == "chamfer")
				if plan.ok:
					for g in plan.add:
						out.append(g)
		"offset":
			if _mod_shape >= 0 and _mod_shape < project.shapes.size():
				out = Transform.offset(project.shapes[_mod_shape], offset_dist, _hover)
	return out


# ---------- select tool ----------

func _select_press(sp: Vector2, additive: bool) -> void:
	var p := to_inches(sp)
	if selecting_objects:  # objects sub-step: clicks only add, drags box-select
		var sh := pick(p)
		if sh >= 0:
			if sh not in selection and _editable(sh):
				selection.append(sh)
			status_changed.emit("%d selected. Click more, then press Enter or Space." % selection.size())
		else:
			_press = {"mode": "box", "start": sp, "end": sp, "additive": true, "moved": false}
		queue_redraw()
		return
	var h := pick_handle(p)
	if h.x >= 0:
		_press = {"mode": "handle", "shape": h.x, "handle": h.y, "start": sp, "orig": project.shapes[h.x].duplicate(true), "moved": false}
		return
	var hit := pick(p)
	if hit >= 0:
		if additive:
			if hit in selection:
				selection.erase(hit)
			else:
				selection.append(hit)
		elif not hit in selection:
			selection = [hit]
		var originals := {}
		for i in selection:
			originals[i] = project.shapes[i].duplicate(true)
		_press = {"mode": "move", "start": sp, "anchor": snap(p, selection), "orig": originals, "moved": false}
	else:
		if not additive:
			selection.clear()
		_press = {"mode": "box", "start": sp, "end": sp, "additive": additive, "moved": false}
	queue_redraw()


func _select_drag(sp: Vector2) -> void:
	if _press.is_empty():
		return
	if not _press.moved and sp.distance_to(_press.start) < DRAG_START_PX:
		return
	if not _press.moved and _press.mode != "box":
		_push_undo()
	_press.moved = true
	match _press.mode:
		"handle":
			var target := snap(to_inches(sp), [_press.shape])
			project.shapes[_press.shape] = Geo.with_handle(_press.orig, _press.handle, target)
			_hover = target
		"move":
			var target := snap(to_inches(sp), selection)
			var delta: Vector2 = target - _press.anchor
			for i in _press.orig:
				project.shapes[i] = Geo.moved(_press.orig[i], delta)
			_hover = target
		"box":
			_press.end = sp
	queue_redraw()


func _select_release() -> void:
	if _press.is_empty():
		return
	if _press.mode == "box" and _press.moved:
		# CAD habit: drag right for a window (fully inside), left for crossing (touching).
		var crossing: bool = _press.end.x < _press.start.x
		var r := Rect2(to_inches(_press.start), Vector2.ZERO).expand(to_inches(_press.end))
		for i in project.shapes.size():
			if not _editable(i):
				continue
			var sh: Dictionary = project.shapes[i]
			var hit := Geo.touches_rect(sh, r) if crossing else r.encloses(Geo.bounds(sh))
			if hit and not i in selection:
				selection.append(i)
	elif _press.mode in ["move", "handle"] and _press.moved:
		shapes_changed.emit()
	_press = {}
	queue_redraw()


# ---------- input ----------

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		match mb.button_index:
			MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN:
				if mb.pressed and tool == "glass" and (mb.shift_pressed or mb.ctrl_pressed):
					turn_grain(1 if mb.button_index == MOUSE_BUTTON_WHEEL_DOWN else -1, mb.shift_pressed)  # turns the glass, not the view
				elif mb.pressed:
					_zoom_at(mb.position, 1.12 if mb.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0 / 1.12)
			MOUSE_BUTTON_MIDDLE:
				_panning = mb.pressed
				if mb.pressed and mb.double_click:
					reset_view()  # double-click the wheel: zoom to fit (as Home)
			MOUSE_BUTTON_RIGHT:
				if mb.pressed and tool == "glass":
					clear_glass(to_inches(mb.position))
				elif mb.pressed and selecting_objects:
					confirm_objects()
				elif mb.pressed and tool in ["spline", "spline_cv"] and _clicks.size() >= 2:
					finish_spline()
				elif mb.pressed and tool == "area" and _clicks.size() >= 3:
					finish_measure()
				elif mb.pressed and (not _clicks.is_empty() or _mod_shape >= 0 or not _mline.is_empty()):
					_clicks.clear()
					_mline.clear()
					_mod_shape = -1
					queue_redraw()
				else:
					_panning = mb.pressed
			MOUSE_BUTTON_LEFT:
				if mb.pressed:
					grab_focus()
					if tool == "photo_move":
						_photo_press(mb.position)
					elif tool == "select" or selecting_objects:
						_select_press(mb.position, mb.shift_pressed or mb.ctrl_pressed)
					else:
						click_at(to_inches(mb.position), mb.shift_pressed)
				elif tool == "photo_move":
					_photo_release()
				elif tool == "select" or selecting_objects:
					_select_release()
		accept_event()
		queue_redraw()
	elif event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		if _panning:
			_fitted = false
			pan += mm.relative
		if not _photo_drag.is_empty():
			_photo_motion(mm.position)
		hover_at(to_inches(mm.position))
		_mouse_px = mm.position


## Cursor moved to p_in (inches): updates hover state, as a mouse motion would.
func hover_at(p_in: Vector2) -> void:
	_hover_raw = p_in
	_mouse_px = to_screen(p_in)
	_mouse_in = true
	if tool == "select":
		if not _press.is_empty():
			_select_drag(to_screen(p_in))
		else:
			_hover_handle = pick_handle(_hover_raw)
			_hover_shape = -1 if _hover_handle.x >= 0 else pick(_hover_raw)
			_hover = snap(_hover_raw)
			_apply_cursor()
	else:
		_hover = snap(_hover_raw)
		if tool in PICK_HOVER_TOOLS or selecting_objects:
			_hover_shape = pick(_hover_raw)
		if not _press.is_empty() and selecting_objects:
			_select_drag(to_screen(p_in))
		if tool in DRAW_TOOLS or tool in ["mirror", "rotate", "array", "scale", "dist"]:
			_hover = _ortho_point(_hover)
	_hover_piece = Pieces.piece_at(pieces, _hover_raw) if (tool == "glass" or ((tool == "select" or tool == "area") and _hover_shape < 0)) else -1
	cursor_moved.emit(_hover, _last_point())
	queue_redraw()


func _notification(what: int) -> void:
	if what == NOTIFICATION_MOUSE_EXIT:
		_mouse_in = false
		queue_redraw()


func _zoom_at(sp: Vector2, factor: float) -> void:
	var before := to_inches(sp)
	_fitted = false
	zoom = clampf(zoom * factor, 0.15, 12.0)
	pan += sp - to_screen(before)
	queue_redraw()


func apply_theme(t: Dictionary) -> void:
	for k in ["bench", "paper", "paper_edge", "paper_shadow", "paper_inner", "grid", "grid_major",
			"line", "hover", "select", "preview", "snap", "box", "cross", "cross_edge", "x", "y", "z",
			"ink", "handle"]:
		if t.has("c_" + k):
			set("C_" + k.to_upper(), t["c_" + k])
	if t.has("piece_palette"):
		PIECE_PALETTE = t["piece_palette"].duplicate()
	piece_alpha = t.get("piece_alpha", 0.25)
	line_width = t.get("line_width", 1.0)
	queue_redraw()


# ---------- drawing ----------

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), C_BENCH)
	var s := scale_px()
	var margin := 0.5
	var tl := to_screen(Vector2(-margin, project.height_in + margin))
	var br := to_screen(Vector2(project.width_in + margin, -margin))
	var paper := Rect2(tl, br - tl)
	draw_rect(Rect2(paper.position + Vector2(5, 5), paper.size), C_PAPER_SHADOW)
	draw_rect(paper, C_PAPER)
	draw_rect(paper, C_PAPER_EDGE, false, 2.5)
	var p0 := to_screen(Vector2(0, project.height_in))
	draw_rect(Rect2(p0, Vector2(project.width_in, project.height_in) * s), C_PAPER_INNER, false, 1.0)

	_draw_photo()
	_draw_grid()
	_draw_trace_guide()
	if show_pieces:
		for i in pieces.size():
			if i >= _piece_tris.size() or _piece_tris[i].is_empty():
				continue
			var poly: PackedVector2Array = pieces[i].poly
			var sp := PackedVector2Array()
			for q in poly:
				sp.append(to_screen(q))
			if _glass_fx.has(i):
				_draw_glass_piece(sp, _glass_fx[i], _piece_tris[i])
			else:
				var col: Color = PIECE_PALETTE[i % PIECE_PALETTE.size()]
				_fill_tris(sp, _piece_tris[i], Color(col, piece_alpha))
	_draw_glass_preview()

	if _hover_shape >= 0 and _hover_shape < project.shapes.size() and (tool == "select" or selecting_objects or tool in PICK_HOVER_TOOLS):
		_draw_shape(project.shapes[_hover_shape], C_HOVER, maxf(9.0 * line_width, _layer_px(project.shapes[_hover_shape]) + 6.0), true)
	for i in project.shapes.size():
		var sh: Dictionary = project.shapes[i]
		if not project.shape_visible(sh):
			continue
		var lay: Dictionary = project.layers[project.layer_of(sh)]
		var wpx := _layer_px(sh)
		if i in selection:
			_draw_shape(sh, C_INK, maxf(6.0 * line_width, wpx + 4.0), true)
			_draw_shape(sh, C_SELECT, maxf(3.0 * line_width, wpx), true)
		else:
			_draw_shape(sh, layer_color(project.layer_of(sh)), wpx, true, lay.linetype)
	for i in selection:
		if i < project.shapes.size():
			var hs := Geo.handles(project.shapes[i])
			for j in hs.size():
				var hot := _hover_handle == Vector2i(i, j)
				var c := to_screen(hs[j])
				var r := HANDLE_PX + (2.0 if hot else 0.0)
				draw_rect(Rect2(c - Vector2(r, r), Vector2(r, r) * 2.0), C_SELECT if hot else C_HANDLE)
				draw_rect(Rect2(c - Vector2(r, r), Vector2(r, r) * 2.0), C_INK, false, 2.0)

	_draw_preview()
	_draw_photo_tools()
	if not _measure.is_empty() and tool not in MEASURE_TOOLS:
		_draw_measure()
	if _press.get("mode", "") == "box" and _press.moved:
		var r := Rect2(_press.start, Vector2.ZERO).expand(_press.end)
		var crossing: bool = _press.end.x < _press.start.x
		draw_rect(r, C_CROSS if crossing else C_BOX)
		if crossing:
			var c := [r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y), r.position]
			for k in 4:
				draw_dashed_line(c[k], c[k + 1], C_CROSS_EDGE, 1.5, 6.0)
		else:
			draw_rect(r, C_GRID_MAJOR, false, 1.5)
	if show_axes:
		_draw_axes()
	if show_numbers:
		_draw_numbers()
	if show_safety:
		_draw_safety()
	_draw_snap_marker()
	_draw_hud()
	_draw_glass_preview_top()
	_draw_glass_swatch()


## Reading-order piece numbers in small ink-outlined labels.
func _draw_numbers() -> void:
	if _font == null:
		return
	for lb in _number_labels:
		var t: String = lb.text
		var c := to_screen(lb.at)
		var w := _font.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x
		var pos := c + Vector2(-w * 0.5, 4.5)
		draw_string_outline(_font, pos, t, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, 4, C_INK)
		draw_string(_font, pos, t, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color.WHITE)


## Fills a polygon from cached triangle indices (no per-frame triangulation).
func _fill_tris(sp: PackedVector2Array, tris: PackedInt32Array, col: Color) -> void:
	var cols := PackedColorArray([col, col, col])
	var k := 0
	while k + 2 < tris.size():
		draw_polygon(PackedVector2Array([sp[tris[k]], sp[tris[k + 1]], sp[tris[k + 2]]]), cols)
		k += 3


## Hover preview of the glass tool: the piece shows current_glass at current_grain, a bit
## brighter, with a white outline and a grain arrow, before you click.
func _draw_glass_preview() -> void:
	var i := glass_preview_piece()
	if i < 0 or i >= _piece_tris.size() or _piece_tris[i].is_empty():
		return
	var poly: PackedVector2Array = pieces[i].poly
	var sp := PackedVector2Array()
	for q in poly:
		sp.append(to_screen(q))
	var fx := _fx_for(i, glass_info(preview_glass_id()), current_grain)
	_fill_tris(sp, _piece_tris[i], Color(0.08, 0.09, 0.11, 0.55))  # hide what is there now
	fx.alpha = minf(float(fx.alpha) + 0.25, 0.92)
	fx.color = (fx.color as Color).lightened(0.12)
	_draw_glass_piece(sp, fx, _piece_tris[i])


## Outline and grain arrow of the hover preview, drawn over the pattern lines.
func _draw_glass_preview_top() -> void:
	if tool == "glass" and glass_target >= 0 and glass_target < pieces.size():
		var tr := PackedVector2Array()
		for q in pieces[glass_target].poly:
			tr.append(to_screen(q))
		tr.append(tr[0])
		draw_polyline(tr, C_INK, 7.0, true)
		draw_polyline(tr, C_SELECT, 3.5, true)  # the picked piece
	var i := glass_preview_piece()
	if i < 0:
		return
	var poly: PackedVector2Array = pieces[i].poly
	var sp := PackedVector2Array()
	for q in poly:
		sp.append(to_screen(q))
	var ring := sp.duplicate()
	ring.append(sp[0])
	draw_polyline(ring, C_INK, 6.0, true)
	draw_polyline(ring, Color(1, 1, 1, 0.95), 3.0, true)
	# grain arrow through the piece's inside point
	var ci := GlassAssign.interior_point(poly)
	var c := to_screen(ci)
	var d := (to_screen(ci + Vector2.from_angle(deg_to_rad(current_grain))) - c).normalized()  # inch space, as the streaks
	var half := 22.0
	draw_line(c - d * half, c + d * half, C_INK, 5.0, true)
	draw_line(c - d * half, c + d * half, Color.WHITE, 2.5, true)
	for s in [-1.0, 1.0]:
		var tip := c + d * half
		var wing := tip - d.rotated(s * 0.5) * 9.0
		draw_line(tip, wing, C_INK, 5.0, true)
		draw_line(tip, wing, Color.WHITE, 2.5, true)


func _draw_glass_piece(sp: PackedVector2Array, fx: Dictionary, tris: PackedInt32Array) -> void:
	var col: Color = fx.color
	_fill_tris(sp, tris, Color(col, fx.alpha))
	var tex := Color(col.lightened(0.45), 0.55)
	for line in fx.lines:
		var pl := PackedVector2Array()
		for q in line:
			pl.append(to_screen(q))
		draw_polyline(pl, tex, 1.5, true)
	var dot := Color(col.lightened(0.5), 0.8)
	for q in fx.dots:
		draw_circle(to_screen(q), 1.8, dot)


## Pixel width of a shape: theme line width, or the layer weight at zoom if that is bigger.
func _layer_px(sh: Dictionary) -> float:
	var l: Dictionary = project.layers[project.layer_of(sh)]
	return maxf(2.0 * line_width, float(l.weight) * scale_px())


## `width` is scaled by the theme line width, unless `px` (already final pixels).
func _draw_shape(sh: Dictionary, color: Color, width: float, px := false, linetype := "solid") -> void:
	var pts := Geo.shape_points(sh)
	var sp := PackedVector2Array()
	for q in pts:
		sp.append(to_screen(q))
	if sp.size() < 2:
		return
	var w := width if px else width * line_width
	if linetype == "solid":
		draw_polyline(sp, color, w, true)
	else:
		for run in _dash_runs(sp, linetype, w):
			draw_polyline(run, color, w, true)


## Splits a screen polyline into the "on" runs of a dash pattern, measured along its length.
static func _dash_runs(sp: PackedVector2Array, linetype: String, w: float) -> Array[PackedVector2Array]:
	var pat: Array
	match linetype:
		"dashed":
			pat = [10.0 + w, 6.0 + w * 0.5]
		"dotted":
			pat = [maxf(2.0, w * 0.8), 3.0 + w * 1.2]
		"center":
			pat = [20.0 + w, 5.0 + w * 0.5, 4.0 + w * 0.6, 5.0 + w * 0.5]
		_:
			pat = [1e9]
	var runs: Array[PackedVector2Array] = []
	var idx := 0
	var left: float = pat[0]
	var cur := PackedVector2Array([sp[0]])
	for i in range(1, sp.size()):
		var a := sp[i - 1]
		var b := sp[i]
		var seg := a.distance_to(b)
		var pos := 0.0
		while seg - pos > left:
			pos += left
			var q := a.lerp(b, pos / seg)
			if idx % 2 == 0:
				cur.append(q)
				runs.append(cur)
			idx = (idx + 1) % pat.size()
			left = pat[idx]
			cur = PackedVector2Array([q]) if idx % 2 == 0 else PackedVector2Array()
		left -= seg - pos
		if idx % 2 == 0:
			cur.append(b)
	if idx % 2 == 0 and cur.size() >= 2:
		runs.append(cur)
	return runs


func _draw_preview() -> void:
	if tool in MEASURE_TOOLS:
		_draw_measure()
		return
	if tool in MODIFY_TOOLS:
		for g in _ghost_shapes():
			_draw_shape(g, C_PREVIEW, 1.0)
		for c in _clicks:
			draw_circle(to_screen(c), 4.0, C_PREVIEW)
		if tool == "scale" and _clicks.size() == 1 and _font:
			draw_line(to_screen(_clicks[0]), to_screen(_hover), C_PREVIEW, 1.0)
			draw_string(_font, to_screen(_hover) + Vector2(14, -12), "x%.2f" % _clicks[0].distance_to(_hover), HORIZONTAL_ALIGNMENT_LEFT, -1, 15, C_PREVIEW)
		return
	if tool == "circle_ttr":
		var tc := _ttr_circle()
		if not tc.is_empty():
			_draw_shape(tc, C_PREVIEW, 2.0)
		return
	if tool == "polygon":
		_draw_polygon_preview()
		return
	if _clicks.is_empty() or tool == "select":
		return
	var a := _clicks[0]
	var preview := {}
	match tool:
		"line", "polyline":
			preview = {"type": "line", "a": a, "b": _hover}
		"line_al":
			if _line_ang == null:
				preview = {"type": "line", "a": a, "b": _hover}
			else:
				var dir := Vector2.from_angle(deg_to_rad(float(_line_ang)))
				preview = {"type": "line", "a": a, "b": a + dir * maxf((_hover - a).dot(dir), 0.0)}
		"spline_cv":
			var cv: Array = Array(_clicks.duplicate())
			cv.append(_hover)
			for i in cv.size() - 1:
				_draw_shape({"type": "line", "a": cv[i], "b": cv[i + 1]}, Color(C_PREVIEW, 0.35), 1.0)
			if cv.size() >= 2:
				preview = {"type": "spline", "pts": cv_fit_points(cv)}
		"box":
			preview = {"type": "box", "a": a, "b": _hover}
		"circle":
			preview = {"type": "circle", "center": a, "radius": a.distance_to(_hover)}
		"spline":
			# A copy: Array(_clicks) aliases the typed array, and appending the hover point on every
			# redraw used to add phantom fit points (the spline "drew lines" all over the place).
			var sp: Array = Array(_clicks.duplicate())
			sp.append(_hover)
			preview = {"type": "spline", "pts": sp}
		"arc":
			if _clicks.size() == 1:
				preview = {"type": "line", "a": a, "b": _hover}
			else:
				preview = Geo.arc_from_three_points(a, _clicks[1], _hover)
		"arc_sce", "arc_cse":
			if _clicks.size() == 1:
				preview = {"type": "line", "a": a, "b": _hover}
			else:
				preview = _variant_arc(a, _clicks[1], _hover)
		"circle_d", "circle_2p":
			preview = _variant_circle(a, _hover)
		"circle_3p":
			if _clicks.size() == 1:
				preview = {"type": "line", "a": a, "b": _hover}
			else:
				var pc: Variant = Geo.circumcenter(a, _clicks[1], _hover)
				if pc != null:
					preview = {"type": "circle", "center": pc, "radius": Vector2(pc).distance_to(a)}
		"box_center":
			preview = _variant_box_center(a, _hover)
		"box_3p":
			if _clicks.size() == 1:
				preview = {"type": "line", "a": a, "b": _hover}
			else:
				for g in _box3p_lines(a, _clicks[1], _hover):
					_draw_shape(g, C_PREVIEW, 2.0)
	if not preview.is_empty():
		_draw_shape(preview, C_PREVIEW, 2.0)
	for c in _clicks:
		draw_circle(to_screen(c), 4.0, C_PREVIEW)


## Polygon preview: dashed ghost circle, radius line with a measure-style label, the outline.
func _draw_polygon_preview() -> void:
	if _clicks.is_empty():
		return
	var c := _clicks[0]
	var pts := polygon_preview()
	if _poly_stage != "edge":
		var r := c.distance_to(_hover)
		if r > 0.0:
			_draw_shape({"type": "circle", "center": c, "radius": r}, C_PREVIEW, 1.0, true, "dashed")
			draw_line(to_screen(c), to_screen(_hover), Color(C_PREVIEW, 0.7), 1.0, true)
			if _font:
				var mid := (to_screen(c) + to_screen(_hover)) * 0.5
				_label_box(mid + Vector2(8, -28), [["R %s in" % String.num(r, 3), C_PREVIEW]])
	if pts.size() >= 3:
		var sp := PackedVector2Array()
		for q in pts:
			sp.append(to_screen(q))
		sp.append(sp[0])
		draw_polyline(sp, C_PREVIEW, 2.0 * line_width, true)
	for q in _clicks:
		draw_circle(to_screen(q), 4.0, C_PREVIEW)


## One AutoCAD-style marker per snap kind: endpoint square, midpoint triangle, center
## circle, intersection X, tangent circle with a line, grid small plus. Ink outline under
## the theme snap color keeps it readable on glass fills and the paper alike.
func _draw_snap_marker() -> void:
	if _snap_kind == "" or (_snap_kind == "grid" and tool == "select"):
		if _snap_kind == "" and tool != "select":
			draw_circle(to_screen(_hover), 3.0, C_INK)
			draw_circle(to_screen(_hover), 2.0, C_SNAP)
		return
	var c := to_screen(_hover)
	var r := 6.0
	for pass_i in 2:
		var col := C_INK if pass_i == 0 else C_SNAP
		var w := 4.5 if pass_i == 0 else 2.0
		match _snap_kind:
			"end":
				draw_rect(Rect2(c - Vector2(r, r), Vector2(r, r) * 2.0), col, false, w)
			"mid":
				draw_polyline(PackedVector2Array([c + Vector2(0, -r - 1), c + Vector2(r + 1, r), c + Vector2(-r - 1, r), c + Vector2(0, -r - 1)]), col, w)
			"center":
				draw_arc(c, r, 0.0, TAU, 24, col, w)
			"intersection":
				draw_line(c - Vector2(r, r), c + Vector2(r, r), col, w)
				draw_line(c + Vector2(-r, r), c + Vector2(r, -r), col, w)
			"tangent":
				draw_arc(c, r, 0.0, TAU, 24, col, w)
				draw_line(c + Vector2(-r - 3, -r), c + Vector2(r + 3, -r), col, w)
			"guide":
				draw_polyline(PackedVector2Array([c + Vector2(0, -r), c + Vector2(r, 0), c + Vector2(0, r), c + Vector2(-r, 0), c + Vector2(0, -r)]), col, w)
			"grid":
				draw_line(c - Vector2(4, 0), c + Vector2(4, 0), col, w * 0.8)
				draw_line(c - Vector2(0, 4), c + Vector2(0, 4), col, w * 0.8)
	if _snap_kind not in ["", "grid"] and _font:
		draw_string_outline(_font, c + Vector2(10, -8), _snap_kind, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, 4, C_INK)
		draw_string(_font, c + Vector2(10, -8), _snap_kind, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, C_SNAP)


func _draw_grid() -> void:
	if grid_mode == "off":
		return
	var step := grid_step_in
	var x0 := -0.5
	var x1 := project.width_in + 0.5
	var y0 := -0.5
	var y1 := project.height_in + 0.5
	match grid_mode:
		"square":
			var per_inch := maxi(1, roundi(1.0 / step))
			for i in range(ceili(x0 / step), floori(x1 / step) + 1):
				var x := i * step
				draw_line(to_screen(Vector2(x, y0)), to_screen(Vector2(x, y1)), C_GRID_MAJOR if i % per_inch == 0 else C_GRID, 1.0)
			for j in range(ceili(y0 / step), floori(y1 / step) + 1):
				var y := j * step
				draw_line(to_screen(Vector2(x0, y)), to_screen(Vector2(x1, y)), C_GRID_MAJOR if j % per_inch == 0 else C_GRID, 1.0)
		"hex":
			var a := _hex_size()
			var w := sqrt(3.0) * a
			var h := 1.5 * a
			for r in range(floori(y0 / h) - 1, ceili(y1 / h) + 2):
				var off := w * 0.5 if posmod(r, 2) == 1 else 0.0
				for c in range(floori((x0 - off) / w) - 1, ceili((x1 - off) / w) + 2):
					var center := Vector2(c * w + off, r * h)
					var poly := PackedVector2Array()
					for i in 7:
						var q := center + Vector2.from_angle(PI / 6.0 + i * PI / 3.0) * a
						poly.append(to_screen(Vector2(clampf(q.x, x0, x1), clampf(q.y, y0, y1))))
					draw_polyline(poly, C_GRID, 1.0)
		"polar":
			var c := to_screen(Vector2(project.width_in, project.height_in) * 0.5)
			var max_r := Vector2(x1 - x0, y1 - y0).length() * 0.5
			var r := step * 2.0
			while r <= max_r:
				draw_arc(c, r * scale_px(), 0.0, TAU, 96, C_GRID, 1.0)
				r += step * 2.0
			for i in 24:
				var dir := Vector2.from_angle(i * PI / 12.0)
				draw_line(c, c + dir * max_r * scale_px(), C_GRID_MAJOR if i % 6 == 0 else C_GRID, 1.0)


func _draw_axes() -> void:
	var o := to_screen(Vector2.ZERO)
	var axis_len := 1.5 * scale_px()
	_arrow(o, o + Vector2(axis_len, 0), C_X)
	_arrow(o, o + Vector2(0, -axis_len), C_Y)
	draw_circle(o, 7.0, C_INK)
	draw_circle(o, 5.0, C_Z)
	draw_circle(o, 2.0, Color.WHITE)
	if _font:
		draw_string(_font, o + Vector2(axis_len + 8, 5), "X", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, C_X)
		draw_string(_font, o + Vector2(-5, -axis_len - 8), "Y", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, C_Y)


func _arrow(a: Vector2, b: Vector2, color: Color) -> void:
	draw_line(a, b, C_INK, 6.0)
	draw_line(a, b, color, 3.0)
	var dir := (b - a).normalized()
	var n := Vector2(-dir.y, dir.x)
	var tip := b + dir * 10.0
	draw_colored_polygon(PackedVector2Array([tip, b + n * 6.0, b - n * 6.0]), color)


# ---------- typed input ----------

const INPUT_START := "0123456789.-@("
const INPUT_CHARS := "0123456789.,<@-+*/()^\" "


## Last picked point of the running tool, or null.
func _last_point() -> Variant:
	if tool == "select" or _clicks.is_empty():
		return null
	return _clicks[_clicks.size() - 1]


func input_buffer() -> String:
	return _buf


## Test/helper: put text straight into the buffer.
func set_input_buffer(t: String) -> void:
	_buf = t
	queue_redraw()


func wants_key(event: InputEvent) -> bool:
	var k := event as InputEventKey
	if k == null or not k.pressed or tool == "select" or k.ctrl_pressed or k.alt_pressed or k.meta_pressed:
		return false
	if _buf != "":
		return true
	if selecting_objects and k.keycode in [KEY_ENTER, KEY_KP_ENTER, KEY_SPACE]:
		return true
	if tool == "area" and _clicks.size() >= 3 and k.keycode in [KEY_ENTER, KEY_KP_ENTER]:
		return true
	if tool in ["spline", "spline_cv"] and _clicks.size() >= 2 and k.keycode in [KEY_ENTER, KEY_KP_ENTER, KEY_SPACE]:
		return true
	if tool in ["polyline", "line_al"] and not _clicks.is_empty() and k.keycode in [KEY_ENTER, KEY_KP_ENTER, KEY_SPACE]:
		return true
	if tool == "polygon":
		if _poly_stage in ["sides", "mode"] and k.keycode in [KEY_ENTER, KEY_KP_ENTER, KEY_SPACE]:
			return true
		if _poly_letter(k) != "":
			return true
	return k.unicode > 0 and INPUT_START.find(char(k.unicode)) >= 0


## Polygon option letter this key gives at the current step ("i", "c", "e"), or "".
func _poly_letter(k: InputEventKey) -> String:
	if tool != "polygon" or _buf != "" or k.unicode <= 0:
		return ""
	var ch := char(k.unicode).to_lower()
	if ch in ["i", "c"] and _poly_stage != "edge":
		return ch
	if ch == "e" and _poly_stage in ["sides", "center"]:
		return ch
	return ""


## Feed one key press to the input buffer. Returns true when consumed.
func handle_key(event: InputEvent) -> bool:
	if not wants_key(event):
		return false
	var k := event as InputEventKey
	if k.echo and k.keycode not in [KEY_BACKSPACE]:
		return true
	match k.keycode:
		KEY_BACKSPACE:
			_buf = _buf.substr(0, _buf.length() - 1)
		KEY_ESCAPE:
			_buf = ""
		KEY_ENTER, KEY_KP_ENTER, KEY_SPACE:
			if _buf == "" and selecting_objects:
				confirm_objects()
			elif _buf == "" and tool in ["spline", "spline_cv"]:
				finish_spline()
			elif _buf == "" and tool in ["polyline", "line_al"]:
				end_chain()
			elif _buf == "" and tool == "area":
				finish_measure()
			elif _buf == "" and tool == "polygon":
				_poly_accept()
			else:
				commit_input()
		_:
			if _poly_letter(k) != "":
				polygon_option(_poly_letter(k))
				return true
			if k.unicode > 0 and INPUT_CHARS.find(char(k.unicode)) >= 0 and char(k.unicode) != " ":
				_buf += char(k.unicode)
	queue_redraw()
	return true


## Commit the buffer as if the typed point had been clicked (no snapping).
func commit_input() -> bool:
	var text := _buf.strip_edges()
	if text == "":
		_buf = ""
		return false
	var last: Variant = _last_point()
	var plain: Variant = null
	if text.find(",") < 0 and text.find("<") < 0 and not text.begins_with("@"):
		plain = Coord.eval_number(text)
	if tool == "polygon" and plain == null and polygon_option(text):
		return true
	if plain != null and tool == "polygon" and _poly_stage in ["sides", "center"]:
		_buf = ""
		set_polygon_sides(plain)
		return true
	if plain != null and tool == "polygon" and _poly_stage in ["mode", "radius"] and not _clicks.is_empty():
		_buf = ""
		var ok := float(plain) > 0.0 and _poly_finish(Poly.star_points(_clicks[0], float(plain), star_inner, polygon_sides, PI / 2.0) if polygon_star else Poly.points(_clicks[0], float(plain), polygon_sides, Poly.typed_rot(polygon_sides, polygon_inscribed), polygon_inscribed))
		status_changed.emit(_tool_hint())
		queue_redraw()
		return ok
	if plain != null and tool == "line_al" and not _clicks.is_empty():
		_buf = ""
		if _line_ang == null:
			_line_ang = float(plain)
			status_changed.emit(_tool_hint())
			queue_redraw()
			return true
		return line_al_length(float(plain))
	if plain != null and tool == "photo_cal":
		return photo_calibrate_typed(float(plain))
	if plain != null and tool == "offset":
		offset_dist = maxf(float(plain), 0.001)
		option_changed.emit("offset_dist", offset_dist)
		_buf = ""
		status_changed.emit("Offset distance %s in." % String.num(offset_dist, 4))
		queue_redraw()
		return true
	if plain != null and tool == "fillet":
		fillet_radius = maxf(float(plain), 0.0)
		option_changed.emit("fillet_radius", fillet_radius)
		_buf = ""
		status_changed.emit("Fillet radius %s in." % String.num(fillet_radius, 4))
		queue_redraw()
		return true
	if plain != null and tool == "chamfer":
		chamfer_dist = maxf(float(plain), 0.0)
		option_changed.emit("chamfer_dist", chamfer_dist)
		_buf = ""
		status_changed.emit("Chamfer distance %s in." % String.num(chamfer_dist, 4))
		queue_redraw()
		return true
	if plain != null and tool == "path_array":
		path_count = clampi(int(round(float(plain))), 2, 500)
		option_changed.emit("path_count", float(path_count))
		_buf = ""
		status_changed.emit(_tool_hint())
		queue_redraw()
		return true
	if plain != null and tool == "circle_ttr":
		ttr_radius = maxf(float(plain), 0.001)
		option_changed.emit("ttr_radius", ttr_radius)
		_buf = ""
		if _ttr.size() >= 2:
			_ttr_finish()
		else:
			status_changed.emit(_tool_hint())
		queue_redraw()
		return true
	if plain != null and tool in ["arc_sce", "arc_cse"] and _clicks.size() == 2:
		var arc := _variant_arc(_clicks[0], _clicks[1], null, float(plain))
		_buf = ""
		if not arc.is_empty():
			add_shape(arc)
		_clicks.clear()
		status_changed.emit(_tool_hint())
		queue_redraw()
		return not arc.is_empty()
	if plain != null and tool == "circle_d" and _clicks.size() == 1 and float(plain) > 0.0:
		add_shape({"type": "circle", "center": _clicks[0], "radius": float(plain) * 0.5})
		_clicks.clear()
		_buf = ""
		status_changed.emit(_tool_hint())
		queue_redraw()
		return true
	if plain != null and tool == "box_center" and _clicks.size() == 1 and float(plain) > 0.0:
		var hs := float(plain) * 0.5
		add_shape({"type": "box", "a": _clicks[0] - Vector2(hs, hs), "b": _clicks[0] + Vector2(hs, hs)})
		_clicks.clear()
		_buf = ""
		status_changed.emit(_tool_hint())
		queue_redraw()
		return true
	if plain != null and tool == "box_3p" and _clicks.size() == 2 and float(plain) != 0.0:
		var e := _clicks[1] - _clicks[0]
		var nrm := Vector2(-e.y, e.x).normalized()
		_add_shapes(_box3p_lines(_clicks[0], _clicks[1], _clicks[0] + nrm * float(plain)))
		_clicks.clear()
		_buf = ""
		status_changed.emit(_tool_hint())
		queue_redraw()
		return true
	if plain != null and tool == "scale":
		if _clicks.is_empty():
			status_changed.emit("Scale: pick the base point first, then type the factor.")
			return false
		var base := _clicks[0]
		_clicks.clear()
		_buf = ""
		scale_selection(base, float(plain))
		queue_redraw()
		return true
	if plain != null and tool == "polar":
		polar_count = clampi(int(round(float(plain))), 2, 72)
		option_changed.emit("polar_count", float(polar_count))
		_buf = ""
		status_changed.emit(_tool_hint())
		queue_redraw()
		return true
	var pt: Variant = Coord.parse_point(text, last, _hover)
	if pt == null:
		status_changed.emit("Could not read \u201c%s\u201d. Try x,y  @dx,dy  @len<angle  or a length like 12*2" % _buf)
		queue_redraw()
		return false
	_buf = ""
	click_at(pt, false, true)
	_hover = pt
	_mouse_px = to_screen(pt)
	cursor_moved.emit(pt, _last_point())
	queue_redraw()
	return true


# ---------- measure tools ----------

func _set_measure(res: Dictionary, text: String) -> void:
	_measure = res
	_clicks.clear()
	_mline.clear()
	measured.emit(text)
	status_changed.emit(text)
	queue_redraw()


func _measure_click(raw: Vector2, shift: bool, exact: bool) -> void:
	if _clicks.is_empty() and _mline.is_empty():
		_measure = {}
	var p := raw if exact else snap(raw)
	if tool == "dist" and not exact:
		p = _ortho_point(p)
	match tool:
		"dist":
			_clicks.append(p)
			if _clicks.size() == 2:
				var a := _clicks[0]
				var d := p - a
				_set_measure({"kind": "dist", "a": a, "b": p},
						"Distance %s   dx %s  dy %s   ∠ %s" % [Measure.fmt_len(d.length()), Measure.fmt_len(absf(d.x)), Measure.fmt_len(absf(d.y)), Measure.fmt_angle_deg(Measure.direction(a, p))])
		"radius":
			var i := pick(raw)
			if i < 0 or project.shapes[i].get("type", "") not in ["arc", "circle"]:
				status_changed.emit("Radius: click an arc or circle.")
				return
			var sh: Dictionary = project.shapes[i]
			var r: float = sh.radius
			_set_measure({"kind": "radius", "center": sh.center, "radius": r, "dir": (raw - Vector2(sh.center)).angle()},
					"Radius %s   Diameter %s" % [Measure.fmt_len(r), Measure.fmt_len(r * 2.0)])
		"angle":
			var li := -1 if exact else pick(raw)
			var line_mode: bool = not _mline.is_empty() or (_clicks.is_empty() and li >= 0 and _snap_kind in ["", "grid"] and project.shapes[li].get("type", "") == "line")
			if line_mode:
				if li < 0 or project.shapes[li].get("type", "") != "line":
					status_changed.emit("Angle: click a line.")
					return
				var sh: Dictionary = project.shapes[li]
				_mline.append({"a": sh.a, "b": sh.b, "at": raw})
				if _mline.size() == 2:
					_finish_line_angle()
			else:
				_clicks.append(p)
				if _clicks.size() == 3:
					_finish_angle(_clicks[0], _clicks[1], _clicks[2])
		"area":
			if _clicks.is_empty() and not shift and not exact:
				var pi := Pieces.piece_at(pieces, raw)
				if pi >= 0:
					var pc: Dictionary = pieces[pi]
					var per := Measure.polygon_perimeter(pc.poly)
					_set_measure({"kind": "area", "poly": pc.poly, "area": pc.area, "perim": per},
							"Area %s   Perimeter %s" % [Measure.fmt_area(pc.area), Measure.fmt_perimeter(per)])
					return
			_clicks.append(p)
	status_changed.emit(_tool_hint() if _measure.is_empty() else String(_measure.get("text", _tool_hint())))
	queue_redraw()


func _finish_angle(v: Vector2, p1: Vector2, p2: Vector2) -> void:
	var ang := Measure.angle_between(p1 - v, p2 - v)
	_set_measure({"kind": "angle", "v": v, "p1": p1, "p2": p2, "angle": ang}, "Angle %s" % Measure.fmt_angle_deg(ang))


func _finish_line_angle() -> void:
	var l1: Dictionary = _mline[0]
	var l2: Dictionary = _mline[1]
	var d1: Vector2 = Vector2(l1.b) - Vector2(l1.a)
	var d2: Vector2 = Vector2(l2.b) - Vector2(l2.a)
	var hit: Variant = Geometry2D.line_intersects_line(l1.a, d1, l2.a, d2)
	if hit == null:
		_set_measure({"kind": "angle", "v": l1.at, "p1": Vector2(l1.at) + d1.normalized(), "p2": Vector2(l1.at) + d2.normalized(), "angle": 0.0, "text": "Angle 0°"}, "Angle 0° (parallel lines)")
		return
	var v: Vector2 = hit
	var u1 := d1.normalized() * (1.0 if d1.dot(Vector2(l1.at) - v) >= 0.0 else -1.0)
	var u2 := d2.normalized() * (1.0 if d2.dot(Vector2(l2.at) - v) >= 0.0 else -1.0)
	var reach := maxf(0.5, minf(Vector2(l1.at).distance_to(v), Vector2(l2.at).distance_to(v)))
	_finish_angle(v, v + u1 * reach, v + u2 * reach)


## Area tool: close the polygon of picked points (Enter or right-click).
func finish_measure() -> void:
	if tool != "area" or _clicks.size() < 3:
		return
	var poly := PackedVector2Array(_clicks)
	var a := Measure.polygon_area(poly)
	var per := Measure.polygon_perimeter(poly)
	_set_measure({"kind": "area", "poly": poly, "area": a, "perim": per},
			"Area %s   Perimeter %s" % [Measure.fmt_area(a), Measure.fmt_perimeter(per)])


## The last measure result (empty when none is showing).
func measure_result() -> Dictionary:
	return _measure


func _label_box(anchor: Vector2, lines: Array, fill := Color(0, 0, 0, 0), text_col := Color(0, 0, 0, 0)) -> Rect2:
	if _font == null or lines.is_empty():
		return Rect2()
	var fs := 13
	var w := 0.0
	for l in lines:
		var lt: String = l[0] if l is Array else String(l)
		w = maxf(w, _font.get_string_size(lt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x)
	var lh := _font.get_height(fs)
	var box := Rect2(anchor, Vector2(w + 16, lh * lines.size() + 8))
	box.position.x = clampf(box.position.x, 4.0, maxf(4.0, size.x - 4.0 - box.size.x))
	box.position.y = clampf(box.position.y, 4.0, maxf(4.0, size.y - 4.0 - box.size.y))
	var sb := StyleBoxFlat.new()
	sb.bg_color = fill if fill.a > 0.0 else Color(C_PAPER, 0.95)
	sb.border_color = C_INK
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(5)
	sb.shadow_color = C_PAPER_SHADOW
	sb.shadow_size = 3
	sb.shadow_offset = Vector2(1, 2)
	draw_style_box(sb, box)
	var tc := text_col if text_col.a > 0.0 else C_INK
	for i in lines.size():
		var c := tc
		if lines[i] is Array:  # [text, color]
			c = lines[i][1]
		var t: String = lines[i][0] if lines[i] is Array else String(lines[i])
		draw_string(_font, box.position + Vector2(8, 4 + _font.get_ascent(fs) + lh * i), t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, c)
	return box


func _tick(c: Vector2, dir: Vector2, col: Color) -> void:
	var n := dir.orthogonal().normalized() * 6.0
	draw_line(c - n, c + n, col, 2.0)


func _draw_measure() -> void:
	var col := C_PREVIEW
	# Half-done pick: rubber band and picked points.
	match tool:
		"dist":
			if _clicks.size() == 1:
				var a := to_screen(_clicks[0])
				draw_dashed_line(a, to_screen(_hover), col, 1.5, 6.0)
				_tick(a, to_screen(_hover) - a, col)
		"angle":
			if _clicks.size() >= 1:
				var v := to_screen(_clicks[0])
				for k in range(1, _clicks.size()):
					draw_dashed_line(v, to_screen(_clicks[k]), col, 1.5, 6.0)
				draw_dashed_line(v, to_screen(_hover), col, 1.0, 6.0)
			for l in _mline:
				_draw_shape({"type": "line", "a": l.a, "b": l.b}, C_SELECT, 4.0, true)
		"area":
			var sp := PackedVector2Array()
			for c in _clicks:
				sp.append(to_screen(c))
			if sp.size() >= 1:
				sp.append(to_screen(_hover))
				draw_polyline(sp, col, 1.5, true)
				if sp.size() >= 3:
					draw_dashed_line(sp[sp.size() - 1], sp[0], col, 1.0, 6.0)
	for c in _clicks:
		draw_circle(to_screen(c), 4.0, col)
	if _measure.is_empty():
		return
	match _measure.kind:
		"dist":
			var a := to_screen(_measure.a)
			var b := to_screen(_measure.b)
			var dir := (b - a)
			var d: Vector2 = Vector2(_measure.b) - Vector2(_measure.a)
			if absf(d.x) > 1e-6 and absf(d.y) > 1e-6:
				var corner := Vector2(b.x, a.y)
				draw_dashed_line(a, corner, Color(col, 0.45), 1.0, 5.0)
				draw_dashed_line(corner, b, Color(col, 0.45), 1.0, 5.0)
			draw_dashed_line(a, b, col, 2.0, 7.0)
			_tick(a, dir, col)
			_tick(b, dir, col)
			var mid := (a + b) * 0.5
			var nrm := dir.orthogonal().normalized() if dir.length() > 1.0 else Vector2(0, -1)
			if nrm.y > 0.0:
				nrm = -nrm
			var anchor := mid + nrm * 14.0 - Vector2(0, 0)
			_label_box(anchor, [[Measure.fmt_len(d.length()), col],
					"dx %s  dy %s" % [Measure.fmt_len(absf(d.x)), Measure.fmt_len(absf(d.y))],
					"∠ %s" % Measure.fmt_angle_deg(Measure.direction(_measure.a, _measure.b))])
		"radius":
			var c := to_screen(_measure.center)
			var rp: float = _measure.radius * scale_px()
			var dv := Vector2(cos(_measure.dir), -sin(_measure.dir))
			var e := c + dv * rp
			draw_line(c, e, col, 2.0)
			draw_line(c - Vector2(5, 0), c + Vector2(5, 0), col, 1.5)
			draw_line(c - Vector2(0, 5), c + Vector2(0, 5), col, 1.5)
			_arrow(e - dv * 14.0, e, col)
			_label_box((c + e) * 0.5 + Vector2(10, 10), [["R %s" % Measure.fmt_len(_measure.radius), col], "Ø %s" % Measure.fmt_len(_measure.radius * 2.0)])
		"angle":
			var v := to_screen(_measure.v)
			var s1 := to_screen(_measure.p1)
			var s2 := to_screen(_measure.p2)
			draw_line(v, s1, Color(col, 0.7), 1.5)
			draw_line(v, s2, Color(col, 0.7), 1.5)
			var a1 := (s1 - v).angle()
			var a2 := (s2 - v).angle()
			var sw := angle_difference(a1, a2)
			var ar := clampf(minf(v.distance_to(s1), v.distance_to(s2)) * 0.6, 22.0, 60.0)
			draw_arc(v, ar, a1, a1 + sw, 32, col, 2.0)
			var bis := Vector2.from_angle(a1 + sw * 0.5)
			_label_box(v + bis * (ar + 10.0) - Vector2(0, 8), [[Measure.fmt_angle_deg(_measure.angle), col]])
		"area":
			var sp := PackedVector2Array()
			for q in _measure.poly:
				sp.append(to_screen(q))
			if sp.size() >= 3 and not Geometry2D.triangulate_polygon(sp).is_empty():
				draw_colored_polygon(sp, Color(C_SELECT, 0.3))
			sp.append(sp[0])
			draw_polyline(sp, col, 2.0, true)
			var cen := Measure.polygon_centroid(_measure.poly)
			var ctr := to_screen(cen)
			var rowa := "A " + Measure.fmt_area(_measure.area)
			var rowp := "P " + Measure.fmt_perimeter(_measure.perim)
			var bw := _font.get_string_size(rowa, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x + 16 if _font else 0.0
			_label_box(ctr - Vector2(bw * 0.5, 18), [[rowa, col], rowp])


# ---------- cursor HUD ----------

## Text rows of the cursor tooltip (without the typed input row).
func hud_lines() -> Array[String]:
	var out: Array[String] = []
	var warn := safety_at(_hover_raw)
	if not warn.is_empty():
		out.append("Cut safety: " + String(warn.tip))
	var last: Variant = _last_point()
	if last != null:
		out.append(Measure.length_angle_text(last, _hover))
		if tool == "polygon" and _poly_stage != "edge":
			out.append("Polygon %d sides · %s · R %s in" % [polygon_sides, "inscribed" if polygon_inscribed else "circumscribed", String.num(Vector2(last).distance_to(_hover), 3)])
	elif tool in ["select", "area"] and _press.is_empty() and _mline.is_empty():
		if _hover_shape >= 0 and _hover_shape < project.shapes.size() and tool == "select":
			out.append(Measure.shape_text(project.shapes[_hover_shape]))
		elif _hover_piece >= 0 and _hover_piece < pieces.size():
			out.append(Measure.piece_text(pieces[_hover_piece].poly, pieces[_hover_piece].area))
	return out


func _draw_hud() -> void:
	if _font == null or _panning:
		return
	var rows: Array = []
	var typed := _buf != ""
	if typed:
		var pt: Variant = Coord.parse_point(_buf, _last_point(), _hover)
		if pt is Vector2:
			var c := to_screen(pt)
			draw_arc(c, 7.0, 0.0, TAU, 24, C_PREVIEW, 2.0)
			draw_circle(c, 2.0, C_PREVIEW)
		rows.append(["▸ " + _buf + "█", C_PREVIEW if pt != null else C_X])
	if show_hud and (_mouse_in or typed):
		for l in hud_lines():
			rows.append(l)
	if rows.is_empty():
		return
	var fs := 13
	var w := 0.0
	for r in rows:
		var t: String = r[0] if r is Array else String(r)
		w = maxf(w, _font.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x)
	var lh := _font.get_height(fs)
	var bsize := Vector2(w + 16, lh * rows.size() + 8)
	var cur := _mouse_px if (_mouse_in or not typed) else to_screen(_hover)
	var off := Measure.HUD_OFFSET + (Vector2(8, 8) if _snap_kind not in ["", "grid"] else Vector2.ZERO)
	var box := Measure.hud_place(cur, bsize, size, off)
	_label_box(box.position, rows)


# ---------- trace guides ----------

## Picks a preset trace guide by TraceGuides id ("" clears). Undoable. False for an unknown id.
func set_trace_guide(id: String) -> bool:
	if id != "" and not TraceGuides.has_guide(id):
		status_changed.emit("Unknown trace guide \"%s\"." % id)
		return false
	if id == trace_guide_id:
		return true
	_push_undo()
	trace_guide_id = id
	if id != "":
		trace_guide_visible = true
	trace_guide_sync()
	if id == "":
		status_changed.emit("Trace guide cleared.")
	else:
		var g := TraceGuides.get_guide(id)
		status_changed.emit("Trace guide: %s. Trace over the gray lines; snapping to the guide is %s." % [str(g.get("name", id)), "on" if trace_guide_snap else "off"])
	return true


func set_trace_guide_opacity(v: float) -> void:
	var now := Time.get_ticks_msec()
	if trace_guide_id != "" and now - _guide_op_tick > 700:
		_push_undo()
	_guide_op_tick = now
	trace_guide_opacity = clampf(v, 0.05, 1.0)
	trace_guide_sync()


func set_trace_guide_visible(on: bool) -> void:
	trace_guide_visible = on
	trace_guide_sync()


func set_trace_guide_snap(on: bool) -> void:
	trace_guide_snap = on
	trace_guide_sync()


## Copies the guide state into the project (saved with it), emits and redraws.
func trace_guide_sync() -> void:
	project.trace_guide = {} if trace_guide_id == "" else {"id": trace_guide_id, "opacity": trace_guide_opacity,
		"visible": trace_guide_visible, "snap": trace_guide_snap}
	trace_guide_changed.emit()
	queue_redraw()


func _guide_from_project(d: Dictionary) -> void:
	project.trace_guide = d.duplicate()
	var id := str(d.get("id", ""))
	trace_guide_id = id if TraceGuides.has_guide(id) else ""
	trace_guide_opacity = clampf(float(d.get("opacity", 0.3)), 0.05, 1.0)
	trace_guide_visible = bool(d.get("visible", true))
	trace_guide_snap = bool(d.get("snap", true))
	trace_guide_changed.emit()
	queue_redraw()


## The guide fitted to the current panel: {lines, fills, snaps} in inches (cached per id and size).
func trace_guide_geometry() -> Dictionary:
	if trace_guide_id == "":
		return {"lines": [], "fills": [], "snaps": PackedVector2Array()}
	var key := "%s|%s|%s" % [trace_guide_id, project.width_in, project.height_in]
	if _guide.get("key", "") != key:
		_guide = TraceGuides.build(trace_guide_id, project.width_in, project.height_in)
		_guide["key"] = key
	return _guide


func trace_guide_snap_points() -> PackedVector2Array:
	return trace_guide_geometry().snaps


## Theme-aware guide gray: the theme's line color, desaturated, so it reads on light paper
## (dark gray) and on the blueprint theme (pale gray) alike.
func trace_guide_color() -> Color:
	var l := C_LINE.get_luminance()
	var g := lerpf(l, C_PAPER.get_luminance(), 0.15)
	return Color(g, g, g, trace_guide_opacity)


func _draw_trace_guide() -> void:
	if trace_guide_id == "" or not trace_guide_visible:
		return
	var geo := trace_guide_geometry()
	var col := trace_guide_color()
	for f in geo.fills:
		var sp := PackedVector2Array()
		for q in f:
			sp.append(to_screen(q))
		if Geometry2D.triangulate_polygon(sp).size() > 0:
			draw_colored_polygon(sp, Color(col, col.a * 0.35))
	var w := maxf(2.5, 0.06 * scale_px())
	for pl in geo.lines:
		var sp := PackedVector2Array()
		for q in pl:
			sp.append(to_screen(q))
		draw_polyline(sp, Color(col, col.a * 0.45), w * 2.2, true)  # soft halo
		draw_polyline(sp, col, w, true)


# ---------- photo trace ----------

## Copies the photo's state into the project (saved with it) and redraws.
func photo_sync() -> void:
	project.photo = photo.to_dict() if photo != null else {}
	photo_changed.emit()
	queue_redraw()


## Attaches an image file as the underlay, fitted to the panel. If the current photo is missing
## (relinking), its transform is kept instead. Returns false when the file cannot be read.
func attach_photo(file: String) -> bool:
	if photo != null and photo.missing:
		if not photo.reload(file):
			status_changed.emit("Could not read the image %s." % file)
			return false
		_push_undo()
		photo_sync()
		status_changed.emit("Photo relinked: %s" % file.get_file())
		return true
	var p := PhotoTrace.from_file(file, project.width_in, project.height_in)
	if p == null:
		status_changed.emit("Could not read the image %s. Use PNG, JPG or WEBP." % file)
		return false
	_push_undo()
	photo = p
	photo_sync()
	status_changed.emit("Photo inserted at 45% opacity. Use Move photo or Calibrate in the Photo trace card.")
	return true


func remove_photo() -> void:
	if photo != null:
		_push_undo()
	photo = null
	_photo_cal.clear()
	_photo_drag = {}
	if tool in ["photo_move", "photo_cal"]:
		set_tool("select")
	photo_sync()


func set_photo_opacity(v: float) -> void:
	if photo != null:
		var now := Time.get_ticks_msec()
		if now - _photo_op_tick > 700:
			_push_undo()
		_photo_op_tick = now
		photo.opacity = clampf(v, 0.0, 1.0)
		photo_sync()


func set_photo_gray(on: bool) -> void:
	if photo != null:
		photo.grayscale = on
		photo_sync()


func set_photo_locked(on: bool) -> void:
	if photo != null:
		photo.locked = on
		if on and tool == "photo_move":
			set_tool("select")
		photo_sync()


func set_photo_visible(on: bool) -> void:
	if photo != null:
		photo.visible = on
		photo_sync()


func set_photo_rotation(deg: float) -> bool:
	if photo == null:
		return false
	_push_undo()
	if not photo.set_rotation(deg):
		return false
	photo_sync()
	return true


func photo_move_by(d: Vector2) -> bool:
	if photo == null:
		return false
	_push_undo()
	if not photo.move_by(d):
		return false
	photo_sync()
	return true


func photo_scale(factor: float) -> bool:
	if photo == null:
		return false
	_push_undo()
	if not photo.scale_about(photo.center, factor):
		return false
	photo_sync()
	return true


func _photo_cal_click(p: Vector2) -> void:
	if photo == null or photo.missing or not photo.contains(p) and _photo_cal.is_empty():
		status_changed.emit("Calibrate: click a point on the photo." if photo != null else "Insert a photo first.")
		return
	if photo.locked:
		status_changed.emit("The photo is locked. Unlock it to calibrate.")
		return
	if _photo_cal.size() >= 2:
		_photo_cal.clear()
	_photo_cal.append(p)
	if _photo_cal.size() == 2 and _photo_cal[0].distance_to(_photo_cal[1]) < 0.001:
		_photo_cal.pop_back()
		status_changed.emit("Pick a second point further from the first.")
	else:
		status_changed.emit(_tool_hint())
	queue_redraw()


## Typed real distance for the two calibration points. Scales the photo about the first point.
func photo_calibrate_typed(real_in: float) -> bool:
	_buf = ""
	if photo == null or _photo_cal.size() < 2 or real_in <= 0.0:
		status_changed.emit("Pick two points on the photo first, then type their real distance.")
		queue_redraw()
		return false
	var before := photo.width_in
	_push_undo()
	var ok := photo.calibrate(_photo_cal[0], _photo_cal[1], real_in)
	_photo_cal.clear()
	if ok:
		photo_sync()
		status_changed.emit("Photo calibrated: scaled x%s (%s in wide)." % [String.num(photo.width_in / before, 4), String.num(photo.width_in, 3)])
	else:
		status_changed.emit("The photo is locked. Unlock it to calibrate.")
	queue_redraw()
	return ok


func _photo_handles_px() -> Dictionary:
	var out := {}
	if photo == null:
		return out
	var cs := photo.corners()
	for i in 4:
		out["c%d" % i] = to_screen(cs[i])
	var top := (to_screen(cs[0]) + to_screen(cs[1])) * 0.5
	var up := (top - to_screen(photo.center)).normalized()
	out["rot"] = top + up * PHOTO_ROT_OFFSET_PX
	return out


func _photo_press(sp: Vector2) -> void:
	if photo == null or photo.missing or photo.locked:
		status_changed.emit(_tool_hint())
		return
	var hs := _photo_handles_px()
	for k in hs:
		if sp.distance_to(hs[k]) <= PHOTO_HANDLE_PX + 5.0:
			_push_undo()
			_photo_drag = {"mode": k, "w0": photo.width_in, "c0": photo.center}
			if k.begins_with("c"):
				var opp: Vector2 = photo.corners()[(int(k.substr(1)) + 2) % 4]
				_photo_drag["anchor"] = opp
				_photo_drag["d0"] = maxf(0.001, to_inches(hs[k]).distance_to(opp))
			return
	var p := to_inches(sp)
	if photo.contains(p):
		_push_undo()
		_photo_drag = {"mode": "move", "grab": p - photo.center}


func _photo_motion(sp: Vector2) -> void:
	if photo == null or photo.locked:
		return
	var p := to_inches(sp)
	var mode: String = _photo_drag.mode
	if mode == "move":
		photo.center = p - _photo_drag.grab
	elif mode == "rot":
		var v := p - photo.center
		if v.length() > 0.001:
			photo.set_rotation(rad_to_deg(v.angle()) - 90.0)
	else:
		var anchor: Vector2 = _photo_drag.anchor
		var f := maxf(0.02, p.distance_to(anchor) / _photo_drag.d0)
		photo.width_in = _photo_drag.w0 * f
		photo.center = anchor + (_photo_drag.c0 - anchor) * f
	queue_redraw()


func _photo_release() -> void:
	if not _photo_drag.is_empty():
		_photo_drag = {}
		photo_sync()


func _draw_photo() -> void:
	if photo == null or not photo.visible or photo.missing:
		return
	var tex: Texture2D = photo.gray_texture if photo.grayscale else photo.texture
	if tex == null:
		return
	var pts := PackedVector2Array()
	for c in photo.corners():
		pts.append(to_screen(c))
	if absf((pts[2] - pts[0]).cross(pts[3] - pts[1])) < 1.0:
		return  # degenerate quad: would log a triangulation error
	draw_colored_polygon(pts, Color(1, 1, 1, photo.opacity), PackedVector2Array([Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)]), tex)
	if tool == "photo_move" or tool == "photo_cal":
		var edge := Color(C_PREVIEW, 0.8)
		for i in 4:
			draw_line(pts[i], pts[(i + 1) % 4], edge, 1.5)


func _draw_photo_tools() -> void:
	if photo == null or photo.missing or not photo.visible:
		return
	if tool == "photo_move" and not photo.locked:
		var hs := _photo_handles_px()
		var top: Vector2 = (hs["c0"] + hs["c1"]) * 0.5
		draw_line(top, hs["rot"], C_INK, 1.5)
		for k in hs:
			var c: Vector2 = hs[k]
			if k == "rot":
				draw_circle(c, PHOTO_HANDLE_PX, C_HANDLE)
				draw_arc(c, PHOTO_HANDLE_PX, 0.0, TAU, 20, C_INK, 2.0)
			else:
				var r := Vector2(PHOTO_HANDLE_PX, PHOTO_HANDLE_PX)
				draw_rect(Rect2(c - r, r * 2.0), C_HANDLE)
				draw_rect(Rect2(c - r, r * 2.0), C_INK, false, 2.0)
	if tool == "photo_cal":
		for q in _photo_cal:
			var c := to_screen(q)
			draw_circle(c, 5.0, C_PREVIEW)
			draw_arc(c, 5.0, 0.0, TAU, 16, C_INK, 2.0)
		if _photo_cal.size() == 1:
			draw_line(to_screen(_photo_cal[0]), to_screen(_hover_raw), C_PREVIEW, 1.5)
		elif _photo_cal.size() == 2:
			draw_line(to_screen(_photo_cal[0]), to_screen(_photo_cal[1]), C_PREVIEW, 2.0)
			if _font:
				var mid := (to_screen(_photo_cal[0]) + to_screen(_photo_cal[1])) * 0.5
				draw_string(_font, mid + Vector2(10, -10), "type the real distance: %s" % _buf, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, C_PREVIEW)
