class_name DesignCanvas
extends Control
## Top-down drawing surface for the Design step.
## Mouse: left click uses the active tool, middle or right drag pans, wheel zooms.

signal status_changed(text: String)
signal shapes_changed

const PX_PER_IN := 48.0
const SNAP_RADIUS_PX := 10.0
const PICK_RADIUS_PX := 8.0
const GRID_MODES := ["off", "square", "hex", "polar"]

const C_BENCH := Color("23262d")
const C_PAPER := Color("fbfaf6")
const C_PAPER_EDGE := Color("0e1117")
const C_GRID := Color(0.23, 0.63, 1.0, 0.35)
const C_GRID_MAJOR := Color(0.23, 0.63, 1.0, 0.6)
const C_LINE := Color("2a2d33")
const C_SELECT := Color("f2b84b")
const C_PREVIEW := Color("e9576b")
const C_X := Color("e5484d")
const C_Y := Color("30a46c")
const C_Z := Color("3e63dd")

var project := ProjectData.new()
var tool := "line"
var grid_mode := "square"
var grid_step_in := 0.25
var snap_enabled := true
var show_axes := true
var zoom := 1.0
var pan := Vector2(120, 60)
var selected := -1

var _clicks: Array[Vector2] = []
var _hover := Vector2.ZERO
var _hover_snapped := false
var _panning := false
var _undo: Array = []
var _redo: Array = []
var _font: Font


func _ready() -> void:
	focus_mode = Control.FOCUS_ALL
	clip_contents = true
	mouse_default_cursor_shape = Control.CURSOR_CROSS
	_font = get_theme_default_font()
	resized.connect(queue_redraw)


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

func snap(p: Vector2) -> Vector2:
	_hover_snapped = false
	if not snap_enabled:
		return p
	var best := p
	var best_d := SNAP_RADIUS_PX / scale_px()
	for s in project.shapes:
		for q in Geo.snap_points(s):
			var d := p.distance_to(q)
			if d < best_d:
				best_d = d
				best = q
				_hover_snapped = true
	if _hover_snapped:
		return best
	match grid_mode:
		"square":
			return p.snapped(Vector2(grid_step_in, grid_step_in))
		"hex":
			return _snap_hex(p)
		"polar":
			return _snap_polar(p)
	return p


func _hex_size() -> float:
	return grid_step_in * 2.0


func _snap_hex(p: Vector2) -> Vector2:
	# Pointy-top hexes; snap to the nearest cell center or corner.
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


# ---------- editing ----------

func set_tool(t: String) -> void:
	tool = t
	_clicks.clear()
	mouse_default_cursor_shape = Control.CURSOR_ARROW if t == "select" else Control.CURSOR_CROSS
	status_changed.emit(_tool_hint())
	queue_redraw()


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
	if selected < 0 or selected >= project.shapes.size():
		return
	_push_undo()
	project.shapes.remove_at(selected)
	selected = -1
	shapes_changed.emit()
	queue_redraw()


func undo() -> void:
	if _undo.is_empty():
		return
	_redo.append(project.duplicate_shapes())
	project.shapes = _undo.pop_back()
	selected = -1
	shapes_changed.emit()
	queue_redraw()


func redo() -> void:
	if _redo.is_empty():
		return
	_undo.append(project.duplicate_shapes())
	project.shapes = _redo.pop_back()
	selected = -1
	shapes_changed.emit()
	queue_redraw()


func cancel() -> void:
	_clicks.clear()
	selected = -1
	queue_redraw()


func load_project(p: ProjectData) -> void:
	project = p
	_undo.clear()
	_redo.clear()
	cancel()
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


func _click(p: Vector2) -> void:
	match tool:
		"select":
			selected = pick(p)
		"line":
			_clicks.append(p)
			if _clicks.size() == 2:
				if _clicks[0] != _clicks[1]:
					add_shape({"type": "line", "a": _clicks[0], "b": _clicks[1]})
				# Keep chaining from the end point, like a polyline.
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
	queue_redraw()


func _tool_hint() -> String:
	match tool:
		"select":
			return "Select: click a line. Delete removes it."
		"line":
			return "Line: click start, then end. Keeps chaining. Esc or right-click to stop." if _clicks.is_empty() else "Line: click the end point."
		"box":
			return "Box: click one corner." if _clicks.is_empty() else "Box: click the opposite corner."
		"circle":
			return "Circle: click the center." if _clicks.is_empty() else "Circle: click to set the radius."
		"arc":
			return ["Arc: click the start point.", "Arc: click the end point.", "Arc: click a point the arc passes through."][_clicks.size()]
	return ""


# ---------- input ----------

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
			_zoom_at(mb.position, 1.12)
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			_zoom_at(mb.position, 1.0 / 1.12)
		elif mb.button_index == MOUSE_BUTTON_MIDDLE:
			_panning = mb.pressed
		elif mb.button_index == MOUSE_BUTTON_RIGHT:
			if mb.pressed and not _clicks.is_empty():
				cancel()
			else:
				_panning = mb.pressed
		elif mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed:
			grab_focus()
			_click(snap(to_inches(mb.position)))
		accept_event()
	elif event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		if _panning:
			pan += mm.relative
		_hover = snap(to_inches(mm.position))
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
	# Panel outline.
	var p0 := to_screen(Vector2(0, project.height_in))
	draw_rect(Rect2(p0, Vector2(project.width_in, project.height_in) * s), Color(0, 0, 0, 0.25), false, 1.0)

	_draw_grid(paper)

	for i in project.shapes.size():
		_draw_shape(project.shapes[i], C_SELECT if i == selected else C_LINE, 3.0 if i == selected else 2.0)

	_draw_preview()
	if show_axes:
		_draw_axes()
	# Cursor marker.
	var hs := to_screen(_hover)
	var mark := C_PREVIEW if _hover_snapped else C_GRID_MAJOR
	draw_rect(Rect2(hs - Vector2(4, 4), Vector2(8, 8)), mark, false, 2.0)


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


func _draw_grid(_paper: Rect2) -> void:
	if grid_mode == "off":
		return
	var step := grid_step_in
	var x0 := -0.5
	var x1 := project.width_in + 0.5
	var y0 := -0.5
	var y1 := project.height_in + 0.5
	match grid_mode:
		"square":
			# Every whole inch is drawn darker.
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
	draw_circle(o, 7.0, Color("0e1117"))
	draw_circle(o, 5.0, C_Z)
	draw_circle(o, 2.0, Color.WHITE)
	if _font:
		draw_string(_font, o + Vector2(axis_len + 8, 5), "X", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, C_X)
		draw_string(_font, o + Vector2(-5, -axis_len - 8), "Y", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, C_Y)


func _arrow(a: Vector2, b: Vector2, color: Color) -> void:
	draw_line(a, b, Color("0e1117"), 6.0)
	draw_line(a, b, color, 3.0)
	var dir := (b - a).normalized()
	var n := Vector2(-dir.y, dir.x)
	var tip := b + dir * 10.0
	draw_colored_polygon(PackedVector2Array([tip, b + n * 6.0, b - n * 6.0]), color)
