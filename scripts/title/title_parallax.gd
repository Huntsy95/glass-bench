class_name TitleParallax
extends Control
## Title backdrop: a church interior drawn procedurally in three layers that shift with the
## mouse so the room feels 3D behind the workbench logo.
##   layer 0 (far)  back wall and tall lancet stained glass windows, glowing
##   layer 1 (mid)  stone columns and the colored light shafts falling from the windows
##   layer 2 (near) the floor with pools of colored light and the ends of the pews
## Each layer is its own Control and is drawn once (per resize / theme change); the mouse only
## moves layer positions, so the parallax costs nothing per frame. Juice.reduce_motion (or
## animate = false) holds every layer still.

const DEPTH := [7.0, 16.0, 30.0]  ## max px shift per layer at the screen edge
const MARGIN := 40.0  ## layers overhang the view on every side so their edges never show
const EASE := 6.0  ## smoothing rate (1/s) toward the mouse target
## Jewel tones of old cathedral glass (ruby, cobalt, amber, emerald, violet, rose).
const JEWELS := [Color("c8323c"), Color("2f5fc4"), Color("e7a52f"), Color("2f9a62"), Color("7a4cc0"), Color("d8607a")]
const WINDOWS := 5

var animate := true
var bg := Color("1f2430")
var stone := Color("2b3242")
var ink := Color("0e1117")
var accent := Color("f2b84b")
var layers: Array[Control] = []
var pointer := Vector2.ZERO  ## mouse, -1..1 from the view center (tests can set it)
var follow_mouse := true  ## false: pointer is only changed by set_pointer (tests)
var _cur := Vector2.ZERO


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = true
	for i in 3:
		var l := Control.new()
		l.name = "Layer%d" % i
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		l.draw.connect(_draw_layer.bind(l, i))
		add_child(l)
		layers.append(l)
	resized.connect(_relayout)


func set_colors(t: Dictionary) -> void:
	bg = t.get("panel_dark", bg)
	stone = t.get("panel", stone)
	ink = t.get("ink", ink)
	accent = t.get("accent", accent)
	for l in layers:
		l.queue_redraw()


func set_animate(on: bool) -> void:
	animate = on
	if not on:
		_cur = Vector2.ZERO
		_place()


## Pointer in -1..1 (0 = center). Turns off mouse following.
func set_pointer(p: Vector2) -> void:
	follow_mouse = false
	pointer = p.clamp(Vector2(-1, -1), Vector2(1, 1))


## Current pixel offset of a layer (0 far .. 2 near).
func layer_offset(i: int) -> Vector2:
	return -_cur * DEPTH[i]


## Moves the layers toward the pointer target. dt in seconds; called from _process.
func advance(dt: float) -> void:
	if not animate:
		if _cur != Vector2.ZERO:
			_cur = Vector2.ZERO
			_place()
		return
	if follow_mouse and is_inside_tree() and size.x > 0.0:
		var mp := get_local_mouse_position()
		pointer = ((mp / size) * 2.0 - Vector2.ONE).clamp(Vector2(-1, -1), Vector2(1, 1))
	var nxt := _cur.lerp(pointer, 1.0 - exp(-dt * EASE))
	if nxt.distance_to(_cur) > 0.0005:
		_cur = nxt
		_place()


func _process(dt: float) -> void:
	advance(dt)


func _relayout() -> void:
	for l in layers:
		l.size = size + Vector2.ONE * MARGIN * 2.0
		l.queue_redraw()
	_place()


func _place() -> void:
	for i in layers.size():
		layers[i].position = Vector2(-MARGIN, -MARGIN) + layer_offset(i)


# ---------- drawing ----------

static func _hash(i: int) -> float:
	var x := sin(float(i) * 12.9898 + 4.1414) * 43758.5453
	return x - floorf(x)


## Window rects in layer coordinates.
func _window_rects(area: Vector2) -> Array:
	var out: Array = []
	var ww := clampf(area.x * 0.07, 56.0, 120.0)
	var wh := area.y * 0.5
	var gap := area.x / float(WINDOWS)
	for i in WINDOWS:
		var cx := gap * (float(i) + 0.5)
		out.append(Rect2(cx - ww * 0.5, area.y * 0.1, ww, wh))
	return out


## Lancet outline: straight sides and a pointed arch on top.
func _lancet(r: Rect2) -> PackedVector2Array:
	var pts := PackedVector2Array()
	var spring := r.position.y + r.size.x * 0.75  # where the arch starts
	pts.append(Vector2(r.position.x, r.end.y))
	pts.append(Vector2(r.position.x, spring))
	var rad := r.size.x  # equilateral arch: each arc's radius = window width
	for k in range(0, 9):
		var a := lerpf(PI, PI + PI / 3.0, float(k) / 8.0)
		pts.append(Vector2(r.end.x, spring) + Vector2(cos(a), sin(a)) * rad)
	for k in range(1, 9):
		var a := lerpf(-PI / 3.0, 0.0, float(k) / 8.0)
		pts.append(Vector2(r.position.x, spring) + Vector2(cos(a), sin(a)) * rad)
	pts.append(Vector2(r.end.x, r.end.y))
	return pts


func _jewel(i: int) -> Color:
	return JEWELS[i % JEWELS.size()]


func _draw_layer(l: Control, i: int) -> void:
	var area := l.size
	match i:
		0: _draw_far(l, area)
		1: _draw_mid(l, area)
		_: _draw_near(l, area)


func _draw_far(l: Control, area: Vector2) -> void:
	l.draw_rect(Rect2(Vector2.ZERO, area), bg.darkened(0.12))
	# Ashlar courses on the back wall, very faint.
	var course := 34.0
	var y := 0.0
	var row := 0
	while y < area.y:
		l.draw_line(Vector2(0, y), Vector2(area.x, y), Color(stone, 0.35), 1.0)
		var x := fmod(float(row) * 47.0, 96.0)
		while x < area.x:
			l.draw_line(Vector2(x, y), Vector2(x, y + course), Color(stone, 0.25), 1.0)
			x += 96.0
		y += course
		row += 1
	var rects := _window_rects(area)
	for w in rects.size():
		var r: Rect2 = rects[w]
		var c := r.get_center()
		# Glow on the wall around the window.
		for k in 5:
			l.draw_circle(c, r.size.y * (0.75 - k * 0.12), Color(_jewel(w * 2 + 1).lerp(accent, 0.5), 0.022))
		var shape := _lancet(r.grow(6))
		l.draw_colored_polygon(shape, stone.darkened(0.25))  # stone surround
		var inner := _lancet(r)
		l.draw_colored_polygon(inner, Color(ink, 0.9))
		# Panes: a grid of jewel colored quarries, the arch one medallion.
		var cols := 3
		var rows := 7
		var spring := r.position.y + r.size.x * 0.75
		var pw := r.size.x / cols
		var ph := (r.end.y - spring) / rows
		for py in rows:
			for px in cols:
				var n := w * 97 + py * 7 + px
				var col := _jewel(int(_hash(n) * 60.0))
				col = col.lerp(Color(0.95, 0.9, 0.75), 0.15 + _hash(n + 3) * 0.2)
				var pr := Rect2(r.position.x + px * pw, spring + py * ph, pw, ph).grow(-2.0)
				l.draw_rect(pr, Color(col, 0.62))
				l.draw_rect(Rect2(pr.position, Vector2(pr.size.x, pr.size.y * 0.3)), Color(1, 1, 1, 0.08))
		var med := Vector2(r.get_center().x, r.position.y + r.size.x * 0.55)
		l.draw_circle(med, r.size.x * 0.3, Color(_jewel(w + 2), 0.85))
		l.draw_circle(med, r.size.x * 0.13, Color(accent.lerp(Color.WHITE, 0.3), 0.9))
		l.draw_arc(med, r.size.x * 0.3, 0, TAU, 24, ink, 3.0)
		# Arch spandrels either side of the medallion.
		l.draw_colored_polygon(PackedVector2Array([Vector2(r.position.x + 3, spring - 2), Vector2(med.x - r.size.x * 0.3, med.y),
			Vector2(med.x, spring - 2)]), Color(_jewel(w + 4), 0.6))
		l.draw_colored_polygon(PackedVector2Array([Vector2(r.end.x - 3, spring - 2), Vector2(med.x + r.size.x * 0.3, med.y),
			Vector2(med.x, spring - 2)]), Color(_jewel(w + 1), 0.6))
		var ol := inner.duplicate()
		ol.append(inner[0])
		l.draw_polyline(ol, ink, 4.0)
		# Saddle bars across the window.
		for k in 3:
			var by := spring + (r.end.y - spring) * (0.25 + k * 0.25)
			l.draw_line(Vector2(r.position.x - 4, by), Vector2(r.end.x + 4, by), ink, 3.0)
		# Sill.
		l.draw_rect(Rect2(r.position.x - 12, r.end.y + 4, r.size.x + 24, 8), stone.darkened(0.1))
		l.draw_rect(Rect2(r.position.x - 12, r.end.y + 4, r.size.x + 24, 8), ink, false, 2.0)
	# Dim the whole far wall a little so the UI on top always reads.
	l.draw_rect(Rect2(Vector2.ZERO, area), Color(bg, 0.4))


func _draw_mid(l: Control, area: Vector2) -> void:
	var rects := _window_rects(area)
	# Light shafts: from each window down to the floor, slanting with the sun.
	for w in rects.size():
		var r: Rect2 = rects[w]
		var slant := area.y * 0.32
		for b in 3:
			var col := _jewel(w * 3 + b)
			var x0 := r.position.x + r.size.x * (float(b) / 3.0)
			var x1 := x0 + r.size.x / 3.0
			var top_y := r.position.y + r.size.y * 0.45
			var bot := area.y * 0.94
			var spread := 1.0 + 0.6 * (bot - top_y) / area.y
			l.draw_colored_polygon(PackedVector2Array([Vector2(x0, top_y), Vector2(x1, top_y),
				Vector2(x1 + slant + r.size.x * 0.25 * spread, bot), Vector2(x0 + slant - r.size.x * 0.1, bot)]),
				Color(col, 0.05))
	# Columns between the windows: shaft, capital and base, cel shaded.
	var gap := area.x / float(WINDOWS)
	var cw := clampf(area.x * 0.032, 26.0, 52.0)
	for k in WINDOWS + 1:
		var cx := gap * float(k)
		var shaft := Rect2(cx - cw * 0.5, area.y * 0.04, cw, area.y * 0.9)
		var base := stone.darkened(0.18)
		l.draw_rect(shaft, base)
		l.draw_rect(Rect2(shaft.position, Vector2(cw * 0.32, shaft.size.y)), Color(stone.lightened(0.12), 0.8))
		l.draw_rect(Rect2(shaft.position + Vector2(cw * 0.72, 0), Vector2(cw * 0.28, shaft.size.y)), Color(0, 0, 0, 0.18))
		var cap := Rect2(cx - cw * 0.9, shaft.position.y, cw * 1.8, 16)
		l.draw_rect(cap, base.lightened(0.05))
		l.draw_rect(cap, ink, false, 2.0)
		var foot := Rect2(cx - cw * 0.8, shaft.end.y - 14, cw * 1.6, 14)
		l.draw_rect(foot, base.lightened(0.05))
		l.draw_rect(foot, ink, false, 2.0)
		l.draw_rect(shaft, ink, false, 3.0)
	# Vault ribs arching between column tops.
	for k in WINDOWS:
		var a := Vector2(gap * k, area.y * 0.04)
		var b := Vector2(gap * (k + 1), area.y * 0.04)
		var mid := (a + b) * 0.5 - Vector2(0, gap * 0.28)
		var pts := PackedVector2Array()
		for s in 13:
			var tt := float(s) / 12.0
			pts.append(a.lerp(mid, tt).lerp(mid.lerp(b, tt), tt))
		l.draw_polyline(pts, Color(stone.darkened(0.2), 0.9), 8.0)
		l.draw_polyline(pts, ink, 2.0)


func _draw_near(l: Control, area: Vector2) -> void:
	# Floor: a darker band with flagstone joints.
	var fy := area.y * 0.86
	l.draw_rect(Rect2(0, fy, area.x, area.y - fy), bg.darkened(0.2))
	l.draw_line(Vector2(0, fy), Vector2(area.x, fy), Color(ink, 0.8), 3.0)
	var x := 0.0
	while x < area.x:
		l.draw_line(Vector2(x, fy), Vector2(x - 40.0, area.y), Color(stone, 0.3), 1.0)
		x += 90.0
	# Pools of colored light where the shafts land.
	var rects := _window_rects(area)
	for w in rects.size():
		var r: Rect2 = rects[w]
		var c := Vector2(r.get_center().x + area.y * 0.32 + r.size.x * 0.2, area.y * 0.93)
		for b in 3:
			var col := _jewel(w * 3 + b)
			var pts := PackedVector2Array()
			var rx := r.size.x * (0.9 - b * 0.15)
			for s in 24:
				var a := TAU * float(s) / 24.0
				pts.append(c + Vector2(cos(a) * rx + (b - 1) * r.size.x * 0.35, sin(a) * rx * 0.22))
			l.draw_colored_polygon(pts, Color(col, 0.09))
	# Pew ends on both sides: rounded tops, chunky outline.
	var ph := area.y * 0.15
	var pw := clampf(area.x * 0.05, 40.0, 80.0)
	for side in [0, 1]:
		for k in 3:
			var px: float = (MARGIN + 40.0 + k * pw * 1.25) if side == 0 else (area.x - MARGIN - 40.0 - pw - k * pw * 1.25)
			var top := area.y - ph * (1.0 - k * 0.12)
			var pr := Rect2(px, top, pw, area.y - top)
			var wood := Color("5a3a24").lerp(bg, 0.45)
			l.draw_rect(pr, wood)
			l.draw_circle(Vector2(pr.get_center().x, top), pw * 0.5, wood)
			l.draw_arc(Vector2(pr.get_center().x, top), pw * 0.5, PI, TAU, 16, ink, 3.0)
			l.draw_line(pr.position, Vector2(pr.position.x, area.y), ink, 3.0)
			l.draw_line(Vector2(pr.end.x, top), Vector2(pr.end.x, area.y), ink, 3.0)
			l.draw_line(Vector2(pr.position.x + 6, top + 8), Vector2(pr.position.x + 6, area.y), Color(1, 0.9, 0.7, 0.12), 3.0)
