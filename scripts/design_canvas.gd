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

const Trim := preload("res://scripts/modify/trim.gd")
const Transform := preload("res://scripts/modify/transform.gd")
const Pieces := preload("res://scripts/pieces.gd")
const MODIFY_TOOLS := ["trim", "mirror", "rotate", "array", "polar", "offset", "scale"]
const Coord := preload("res://scripts/coord_input.gd")
const SELECTION_TOOLS := ["mirror", "rotate", "array", "polar", "scale"]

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
var tool := "select"
var extend_mode := false  ## trim tool: plain clicks extend instead of cut (EXTEND command)
var grid_mode := "square"
var grid_step_in := 0.25
var snap_enabled := true
var snaps := {"end": true, "mid": true, "center": true, "intersection": true, "tangent": true, "grid": true}
var show_axes := true
var zoom := 1.0
var pan := Vector2(120, 60)
var selection: Array[int] = []
var ortho := false
var show_pieces := true
var array_cols := 3
var array_rows := 1
var polar_count := 6
var offset_dist := 0.25
var pieces: Array = []

var _clicks: Array[Vector2] = []
var _hover := Vector2.ZERO
var _hover_raw := Vector2.ZERO
var _snap_kind := ""
var _hover_shape := -1
var _hover_handle := Vector2i(-1, -1)  # (shape index, handle index)
var _panning := false
var _press := {}  # active left-button gesture in the select tool
var _intersections := PackedVector2Array()
var _mod_shape := -1  # offset tool: shape waiting for its side click
var _undo: Array = []
var _redo: Array = []
var _font: Font
var _buf := ""  # typed-input buffer


func _init() -> void:
	shapes_changed.connect(_rebuild_cache)
	layers_changed.connect(_on_layers_changed)
	layer_list_changed.connect(_on_layers_changed)


func _ready() -> void:
	focus_mode = Control.FOCUS_ALL
	clip_contents = true
	_font = get_theme_default_font()
	resized.connect(refresh_pieces)
	_apply_cursor()


# ---------- coordinates ----------

func scale_px() -> float:
	return PX_PER_IN * zoom


func to_screen(p: Vector2) -> Vector2:
	return pan + Vector2(p.x, project.height_in - p.y) * scale_px()


func to_inches(sp: Vector2) -> Vector2:
	var q := (sp - pan) / scale_px()
	return Vector2(q.x, project.height_in - q.y)


func reset_view() -> void:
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
	layers_changed.emit()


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
	var out: Array[Dictionary] = []
	for sh in project.shapes:
		out.append_array(Transform.scale(sh, Vector2.ZERO, factor))
	project.shapes = out
	project.width_in *= factor
	project.height_in *= factor
	selection.clear()
	shapes_changed.emit()
	reset_view()
	return true


## Recomputes the closed pieces (glass patterns) from the current lines.
func refresh_pieces() -> void:
	if show_pieces:
		pieces = Pieces.find_pieces(project.cut_shapes(), Rect2(0, 0, project.width_in, project.height_in))
	else:
		pieces = []
	queue_redraw()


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
	if snaps.tangent and not _clicks.is_empty() and tool in ["line"]:
		for q in Geo.tangent_points(_clicks[_clicks.size() - 1], project.shapes):
			consider.call(q, "tangent")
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

func set_tool(t: String) -> void:
	tool = t
	extend_mode = false
	_buf = ""
	_clicks.clear()
	_press = {}
	_mod_shape = -1
	var msg := ""
	if t in SELECTION_TOOLS and selection.is_empty():
		msg = "Select shapes first, then pick %s again." % t.capitalize()
		tool = "select"
	elif t != "select" and t not in SELECTION_TOOLS:
		selection.clear()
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


func undo() -> void:
	if _undo.is_empty():
		return
	_redo.append(project.duplicate_shapes())
	project.shapes = _undo.pop_back()
	selection.clear()
	shapes_changed.emit()
	queue_redraw()


func redo() -> void:
	if _redo.is_empty():
		return
	_undo.append(project.duplicate_shapes())
	project.shapes = _redo.pop_back()
	selection.clear()
	shapes_changed.emit()
	queue_redraw()


## Esc: drop the half-drawn shape and go back to the glass cutter.
func cancel() -> void:
	_buf = ""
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
	selection.clear()
	_clicks.clear()
	_mod_shape = -1
	reset_view()
	layer_list_changed.emit()
	shapes_changed.emit()


func _push_undo() -> void:
	_undo.append(project.duplicate_shapes())
	if _undo.size() > 200:
		_undo.pop_front()
	_redo.clear()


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
	match tool:
		"line":
			_clicks.append(p)
			if _clicks.size() == 2:
				if _clicks[0] != _clicks[1]:
					add_shape({"type": "line", "a": _clicks[0], "b": _clicks[1]})
				_clicks = [p]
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
	status_changed.emit(_tool_hint())


func _tool_hint() -> String:
	match tool:
		"select":
			return "Glass cutter: click to select, Shift or Ctrl adds. Drag right to window select, left to crossing select."
		"line":
			return "Line: click the start. Keeps chaining. Esc goes back to the cutter." if _clicks.is_empty() else "Line: click the end point."
		"box":
			return "Box: click one corner." if _clicks.is_empty() else "Box: click the opposite corner."
		"circle":
			return "Circle: click the center." if _clicks.is_empty() else "Circle: click to set the radius."
		"arc":
			return ["Arc: click the start point.", "Arc: click the end point.", "Arc: click a point the arc passes through."][_clicks.size()]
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
		"scale":
			return "Scale: pick the base point" if _clicks.is_empty() else "Scale: type a factor (12/8), or click: factor = distance from base in inches"
	return ""


# ---------- modify tools ----------

func _ortho_point(p: Vector2) -> Vector2:
	if not ortho or _clicks.is_empty():
		return p
	var a := _clicks[0] if tool != "line" else _clicks[_clicks.size() - 1]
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
	if tool in MODIFY_TOOLS:
		_modify_click(p_in, shift, exact)
	else:
		var p := p_in if exact else snap(p_in)
		if tool == "line" and _clicks.size() == 1 and not exact:
			p = _ortho_point(p)
		_draw_click(p)


func _append_shapes(list: Array[Dictionary]) -> Array[int]:
	var idx: Array[int] = []
	for s in list:
		project.shapes.append(s)
		idx.append(project.shapes.size() - 1)
	return idx


func _modify_click(raw: Vector2, shift: bool, exact := false) -> void:
	match tool:
		"trim":
			var i := pick(raw)
			if i >= 0:
				var res: Array[Dictionary] = []
				if shift or extend_mode:
					res.append(Trim.extend(project.shapes, i, raw))
				else:
					res = Trim.trim(project.shapes, i, raw)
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
			if _clicks.size() == 1 and not exact:
				p = _ortho_point(p) if tool != "rotate" else p
			_clicks.append(p)
			if _clicks.size() == 2:
				_finish_two_point(_clicks[0], _clicks[1])
				_clicks.clear()
		"scale":
			_clicks.append(raw if exact else snap(raw))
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
	var h := _ortho_point(_hover) if tool in ["mirror", "array"] else _hover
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
		"offset":
			if _mod_shape >= 0 and _mod_shape < project.shapes.size():
				out = Transform.offset(project.shapes[_mod_shape], offset_dist, _hover)
	return out


# ---------- select tool ----------

func _select_press(sp: Vector2, additive: bool) -> void:
	var p := to_inches(sp)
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
			MOUSE_BUTTON_WHEEL_UP:
				if mb.pressed:
					_zoom_at(mb.position, 1.12)
			MOUSE_BUTTON_WHEEL_DOWN:
				if mb.pressed:
					_zoom_at(mb.position, 1.0 / 1.12)
			MOUSE_BUTTON_MIDDLE:
				_panning = mb.pressed
			MOUSE_BUTTON_RIGHT:
				if mb.pressed and (not _clicks.is_empty() or _mod_shape >= 0):
					_clicks.clear()
					_mod_shape = -1
					queue_redraw()
				else:
					_panning = mb.pressed
			MOUSE_BUTTON_LEFT:
				if mb.pressed:
					grab_focus()
					if tool == "select":
						_select_press(mb.position, mb.shift_pressed or mb.ctrl_pressed)
					else:
						click_at(to_inches(mb.position), mb.shift_pressed)
				elif tool == "select":
					_select_release()
		accept_event()
		queue_redraw()
	elif event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		if _panning:
			pan += mm.relative
		_hover_raw = to_inches(mm.position)
		if tool == "select":
			if not _press.is_empty():
				_select_drag(mm.position)
			else:
				_hover_handle = pick_handle(_hover_raw)
				_hover_shape = -1 if _hover_handle.x >= 0 else pick(_hover_raw)
				_hover = snap(_hover_raw)
				_apply_cursor()
		else:
			_hover = snap(_hover_raw)
			if tool in ["trim", "offset"]:
				_hover_shape = pick(_hover_raw)
			if tool == "line" and _clicks.size() == 1:
				_hover = _ortho_point(_hover)
		cursor_moved.emit(_hover, _last_point())
		queue_redraw()


func _zoom_at(sp: Vector2, factor: float) -> void:
	var before := to_inches(sp)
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

	_draw_grid()
	if show_pieces:
		for i in pieces.size():
			var poly: PackedVector2Array = pieces[i].poly
			var sp := PackedVector2Array()
			for q in poly:
				sp.append(to_screen(q))
			if sp.size() >= 3 and not Geometry2D.triangulate_polygon(sp).is_empty():
				var col: Color = PIECE_PALETTE[i % PIECE_PALETTE.size()]
				draw_colored_polygon(sp, Color(col, piece_alpha))

	if _hover_shape >= 0 and _hover_shape < project.shapes.size() and (tool == "select" or tool in ["trim", "offset"]):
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
	_draw_snap_marker()
	_draw_input_box()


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
	if tool in MODIFY_TOOLS:
		for g in _ghost_shapes():
			_draw_shape(g, C_PREVIEW, 1.0)
		for c in _clicks:
			draw_circle(to_screen(c), 4.0, C_PREVIEW)
		if tool == "scale" and _clicks.size() == 1 and _font:
			draw_line(to_screen(_clicks[0]), to_screen(_hover), C_PREVIEW, 1.0)
			draw_string(_font, to_screen(_hover) + Vector2(14, -12), "x%.2f" % _clicks[0].distance_to(_hover), HORIZONTAL_ALIGNMENT_LEFT, -1, 15, C_PREVIEW)
		return
	if _clicks.is_empty() or tool == "select":
		return
	var a := _clicks[0]
	var preview := {}
	match tool:
		"line":
			preview = {"type": "line", "a": a, "b": _hover}
		"box":
			preview = {"type": "box", "a": a, "b": _hover}
		"circle":
			preview = {"type": "circle", "center": a, "radius": a.distance_to(_hover)}
		"arc":
			if _clicks.size() == 1:
				preview = {"type": "line", "a": a, "b": _hover}
			else:
				preview = Geo.arc_from_three_points(a, _clicks[1], _hover)
	if not preview.is_empty():
		_draw_shape(preview, C_PREVIEW, 2.0)
	for c in _clicks:
		draw_circle(to_screen(c), 4.0, C_PREVIEW)


## Small glyph per snap type, like CAD object snaps.
func _draw_snap_marker() -> void:
	var c := to_screen(_hover)
	var r := 6.0
	match _snap_kind:
		"end":
			draw_rect(Rect2(c - Vector2(r, r), Vector2(r, r) * 2.0), C_SNAP, false, 2.0)
		"mid":
			draw_polyline(PackedVector2Array([c + Vector2(0, -r - 1), c + Vector2(r + 1, r), c + Vector2(-r - 1, r), c + Vector2(0, -r - 1)]), C_SNAP, 2.0)
		"center":
			draw_arc(c, r, 0.0, TAU, 24, C_SNAP, 2.0)
			draw_line(c - Vector2(3, 0), c + Vector2(3, 0), C_SNAP, 1.5)
			draw_line(c - Vector2(0, 3), c + Vector2(0, 3), C_SNAP, 1.5)
		"intersection":
			draw_line(c - Vector2(r, r), c + Vector2(r, r), C_SNAP, 2.5)
			draw_line(c + Vector2(-r, r), c + Vector2(r, -r), C_SNAP, 2.5)
		"tangent":
			draw_arc(c, r, 0.0, TAU, 24, C_SNAP, 2.0)
			draw_line(c + Vector2(-r - 3, -r), c + Vector2(r + 3, -r), C_SNAP, 2.0)
		"grid":
			if tool != "select":
				draw_rect(Rect2(c - Vector2(3, 3), Vector2(6, 6)), C_GRID_MAJOR, false, 1.5)
		_:
			if tool != "select":
				draw_circle(c, 2.5, C_GRID_MAJOR)
	if _snap_kind not in ["", "grid"] and _font:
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
	return k.unicode > 0 and INPUT_START.find(char(k.unicode)) >= 0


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
			commit_input()
		_:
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
	if plain != null and tool == "offset":
		offset_dist = maxf(float(plain), 0.001)
		option_changed.emit("offset_dist", offset_dist)
		_buf = ""
		status_changed.emit("Offset distance %s in." % String.num(offset_dist, 4))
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
	cursor_moved.emit(pt, _last_point())
	queue_redraw()
	return true


func _draw_input_box() -> void:
	if _buf == "" or _font == null:
		return
	var fs := 15
	var pt: Variant = Coord.parse_point(_buf, _last_point(), _hover)
	if pt is Vector2:
		var c := to_screen(pt)
		draw_arc(c, 7.0, 0.0, TAU, 24, C_PREVIEW, 2.0)
		draw_circle(c, 2.0, C_PREVIEW)
	var text := "\u25b8 " + _buf + "\u2588"
	var tw := _font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
	var pos := to_screen(_hover) + Vector2(18, 26)
	var box := Rect2(pos - Vector2(8, tw.y * 0.5 + 4), Vector2(tw.x + 16, tw.y + 8))
	if box.end.x > size.x - 4:
		box.position.x = size.x - 4 - box.size.x
	if box.end.y > size.y - 4:
		box.position.y = size.y - 4 - box.size.y
	draw_rect(Rect2(box.position + Vector2(2, 2), box.size), C_PAPER_SHADOW)
	draw_rect(box, Color(C_INK, 0.94))
	draw_rect(box, C_PREVIEW, false, 1.5)
	draw_string(_font, box.position + Vector2(8, 4 + _font.get_ascent(fs)), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, C_PAPER if pt != null else C_SELECT)
