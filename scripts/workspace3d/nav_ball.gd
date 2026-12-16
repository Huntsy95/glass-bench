class_name BenchNavBall
extends Control
## CAD-style orbit gizmo: the world axes as seen by the camera (X red, Y green, Z blue).
## Click an axis ball to snap the view along it (+Y = top, +Z = front, +X = right);
## drag anywhere on the gizmo to orbit.

signal snap_requested(axis: Vector3)
signal orbit_requested(delta: Vector2)

const INK := Color("#0e1117")
const COLORS := [Color("#e5484d"), Color("#30a46c"), Color("#3e63dd")]
const NAMES := ["X", "Y", "Z"]

var basis := Basis()  ## camera basis (world)
var _press := Vector2(-1, -1)
var _dragged := false
var hover := -1  ## index into _balls() of the hovered ball


func _init() -> void:
	custom_minimum_size = Vector2(112, 112)
	size = custom_minimum_size
	mouse_filter = Control.MOUSE_FILTER_STOP
	tooltip_text = "Click an axis to snap the view (Y = top). Drag to orbit."


func set_camera_basis(b: Basis) -> void:
	basis = b
	queue_redraw()


## [{axis: Vector3, pos: Vector2 (local px), depth, color, label, r}] back to front.
func balls() -> Array:
	var c := size * 0.5
	var rad := minf(size.x, size.y) * 0.5 - 14.0
	var inv := basis.inverse()
	var out: Array = []
	for i in 3:
		for sgn in [1.0, -1.0]:
			var axis := Vector3.ZERO
			axis[i] = sgn
			var v := inv * axis
			out.append({"axis": axis, "pos": c + Vector2(v.x, -v.y) * rad, "depth": v.z,
				"color": COLORS[i], "label": NAMES[i] if sgn > 0 else "", "r": 11.0 if sgn > 0 else 7.0})
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.depth < b.depth)
	return out


func ball_at(p: Vector2) -> int:
	var bs := balls()
	for k in range(bs.size() - 1, -1, -1):  # front first
		if p.distance_to(bs[k].pos) <= bs[k].r + 3.0:
			return k
	return -1


func _draw() -> void:
	var c := size * 0.5
	var r := minf(size.x, size.y) * 0.5 - 2.0
	draw_circle(c, r, Color(0.06, 0.07, 0.09, 0.42))
	draw_arc(c, r, 0, TAU, 48, Color(1, 1, 1, 0.35), 1.5, true)
	var bs := balls()
	for k in bs.size():
		var b: Dictionary = bs[k]
		var col: Color = b.color
		if b.depth < 0.0:
			col = col.darkened(0.3)
		if b.label != "":
			draw_line(c, b.pos, INK, 5.0, true)
			draw_line(c, b.pos, col, 2.5, true)
		var rr: float = b.r + (2.0 if k == hover else 0.0)
		draw_circle(b.pos, rr + 2.0, INK)
		draw_circle(b.pos, rr, col if b.label != "" else col.lerp(Color.WHITE, 0.35))
		if b.label != "":
			var f := ThemeDB.fallback_font
			draw_string(f, b.pos + Vector2(-4.5, 5.0), b.label, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color.WHITE)
	draw_circle(c, 3.0, Color(1, 1, 1, 0.8))


func _gui_input(event: InputEvent) -> void:
	var mb := event as InputEventMouseButton
	if mb and mb.button_index == MOUSE_BUTTON_LEFT:
		if mb.pressed:
			_press = mb.position
			_dragged = false
		else:
			if not _dragged:
				var k := ball_at(mb.position)
				if k >= 0:
					snap_requested.emit(balls()[k].axis)
			_press = Vector2(-1, -1)
		accept_event()
	var mm := event as InputEventMouseMotion
	if mm:
		if _press.x >= 0.0 and (mm.button_mask & MOUSE_BUTTON_MASK_LEFT):
			if _dragged or mm.position.distance_to(_press) > 3.0:
				_dragged = true
				orbit_requested.emit(mm.relative)
			accept_event()
		var h := ball_at(mm.position)
		if h != hover:
			hover = h
			queue_redraw()
