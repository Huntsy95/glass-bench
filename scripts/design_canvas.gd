class_name DesignCanvas
extends Control
## Top-down drawing surface for the Design step.
## Select tool (the glass cutter): hover outlines, click selects, Shift or Ctrl adds,
## drag moves, drag a handle to reshape, drag on empty space to box select.
## Draw tools: left click places points. Middle or right drag pans, wheel zooms.

signal status_changed(text: String)
signal shapes_changed

const PX_PER_IN := 48.0
const SNAP_RADIUS_PX := 12.0
const PICK_RADIUS_PX := 8.0
const HANDLE_PX := 6.0
const DRAG_START_PX := 4.0
const GRID_MODES := ["off", "square", "hex", "polar"]
const SNAP_KINDS := ["end", "mid", "center", "intersection", "tangent", "grid"]

const C_BENCH := Color("23262d")
const C_PAPER := Color("fbfaf6")
const C_PAPER_EDGE := Color("0e1117")
const C_GRID := Color(0.23, 0.63, 1.0, 0.35)
const C_GRID_MAJOR := Color(0.23, 0.63, 1.0, 0.6)
const C_LINE := Color("2a2d33")
const C_HOVER := Color(0.95, 0.72, 0.29, 0.55)
const C_SELECT := Color("f2b84b")
const C_PREVIEW := Color("e9576b")
const C_SNAP := Color("e9576b")
const C_BOX := Color(0.23, 0.63, 1.0, 0.15)
const C_CROSS := Color(0.19, 0.64, 0.42, 0.15)
const C_CROSS_EDGE := Color("30a46c")
const C_X := Color("e5484d")
const C_Y := Color("30a46c")
const C_Z := Color("3e63dd")
const C_INK := Color("0e1117")

var project := ProjectData.new()
var tool := "select"
var grid_mode := "square"
var grid_step_in := 0.25
var snap_enabled := true
var snaps := {"end": true, "mid": true, "center": true, "intersection": true, "tangent": true, "grid": true}
var show_axes := true
var zoom := 1.0
var pan := Vector2(120, 60)
var selection: Array[int] = []

var _clicks: Array[Vector2] = []
var _hover := Vector2.ZERO
var _hover_raw := Vector2.ZERO
var _snap_kind := ""
var _hover_shape := -1
var _hover_handle := Vector2i(-1, -1)  # (shape index, handle index)
var _panning := false
var _press := {}  # active left-button gesture in the select tool
var _intersections := PackedVector2Array()
var _undo: Array = []
var _redo: Array = []
var _font: Font


func _ready() -> void:
	focus_mode = Control.FOCUS_ALL
	clip_contents = true
	_font = get_theme_default_font()
	resized.connect(queue_redraw)
	shapes_changed.connect(_rebuild_cache)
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
	_intersections = Geo.all_intersections(project.shapes)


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
	_clicks.clear()
	_press = {}
	if t != "select":
		selection.clear()
	_apply_cursor()
	status_changed.emit(_tool_hint())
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
	_clicks.clear()
	_press = {}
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
	reset_view()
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
	return ""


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
				if mb.pressed and not _clicks.is_empty():
					_clicks.clear()
					queue_redraw()
				else:
					_panning = mb.pressed
			MOUSE_BUTTON_LEFT:
				if mb.pressed:
					grab_focus()
					if tool == "select":
						_select_press(mb.position, mb.shift_pressed or mb.ctrl_pressed)
					else:
						_draw_click(snap(to_inches(mb.position)))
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
		queue_redraw()


func _zoom_at(sp: Vector2, factor: float) -> void:
	var before := to_inches(sp)
	zoom = clampf(zoom * factor, 0.15, 12.0)
	pan += sp - to_screen(before)
	queue_redraw()


# ---------- drawing ----------

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), C_BENCH)
	var s := scale_px()
	var margin := 0.5
	var tl := to_screen(Vector2(-margin, project.height_in + margin))
	var br := to_screen(Vector2(project.width_in + margin, -margin))
	var paper := Rect2(tl, br - tl)
	draw_rect(Rect2(paper.position + Vector2(5, 5), paper.size), Color(0, 0, 0, 0.35))
	draw_rect(paper, C_PAPER)
	draw_rect(paper, C_PAPER_EDGE, false, 2.5)
	var p0 := to_screen(Vector2(0, project.height_in))
	draw_rect(Rect2(p0, Vector2(project.width_in, project.height_in) * s), Color(0, 0, 0, 0.25), false, 1.0)

	_draw_grid()

	if _hover_shape >= 0 and _hover_shape < project.shapes.size() and tool == "select":
		_draw_shape(project.shapes[_hover_shape], C_HOVER, 9.0)
	for i in project.shapes.size():
		if i in selection:
			_draw_shape(project.shapes[i], C_INK, 6.0)
			_draw_shape(project.shapes[i], C_SELECT, 3.0)
		else:
			_draw_shape(project.shapes[i], C_LINE, 2.0)
	for i in selection:
		if i < project.shapes.size():
			var hs := Geo.handles(project.shapes[i])
			for j in hs.size():
				var hot := _hover_handle == Vector2i(i, j)
				var c := to_screen(hs[j])
				var r := HANDLE_PX + (2.0 if hot else 0.0)
				draw_rect(Rect2(c - Vector2(r, r), Vector2(r, r) * 2.0), C_SELECT if hot else Color.WHITE)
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


func _draw_shape(sh: Dictionary, color: Color, width: float) -> void:
	var pts := Geo.shape_points(sh)
	var sp := PackedVector2Array()
	for q in pts:
		sp.append(to_screen(q))
	if sp.size() >= 2:
		draw_polyline(sp, color, width, true)


func _draw_preview() -> void:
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
