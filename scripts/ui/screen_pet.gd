class_name ScreenPet
extends TitlePet
## A desktop-pet style walker for the main window (Screen Pets feel): no panel behind it, a
## 2.5D sprite (the TitlePet pixel template extruded into little cubes, seen from a high
## three-quarter angle), walks the bottom bar. Clicks only land on the sprite itself.
## Left click: clicked (the pet town view shows this pet's buildings; a second click pets it).
## Drag: pick it up and drop it; it falls back to the floor. Right-click: town_requested.

signal town_requested
signal dropped

const DEPTH := 3  ## cube layers behind the front face
const DX := 2.4   ## screen offset per layer (up and right): the 2.5D slant
const DY := -2.0
const GRAVITY := 1800.0
const MAX_THROW := 2600.0  ## px/s cap on a throw
const FLOOR_BOUNCE := 0.45  ## share of speed kept bouncing off the floor
const WALL_BOUNCE := 0.6
const AIR_DRAG := 0.35      ## per second
const FLOOR_FRICTION := 4.0 ## per second while sliding
const DRAG_START := 6.0

var ground_y := 0.0  ## y of the control's top when standing on the floor
var held := false
var frozen := false  ## stands still (its buildings are showing)
var _press_at := Vector2.ZERO
var _pressed := false
var _grab := Vector2.ZERO
var _vy := 0.0
var _vx := 0.0
var _vel := Vector2.ZERO  ## mouse velocity while held (px/s), smoothed
var _last_move_us := 0
var _falling := false
var _tilt := 0.0
## Little idle acts the pet's buildings unlock ("coin", "stick", "checkbook"...). One plays every
## couple of minutes: it stops, does the act, then walks on.
var quirks: Array = []
var quirk := {}  ## the act playing now: {prop, t}
var _quirk_wait := 0.0
const QUIRK_SECS := 2.8
const QUIRK_FIRST := Vector2(25.0, 45.0)  ## seconds before the first act after unlocking one
const QUIRK_EVERY := Vector2(90.0, 150.0)
## Acts that are read/held up rather than picked off the floor.
const HELD_PROPS := ["checkbook", "goldbar", "note"]


func _init() -> void:
	super._init()
	clicker = false
	custom_minimum_size = Vector2(W * PX + DEPTH * DX + 24, H * PX + 40 + DEPTH * -DY)
	size = custom_minimum_size
	mouse_filter = Control.MOUSE_FILTER_STOP
	tooltip_text = ""


func set_quirks(list: Array) -> void:
	var had := not quirks.is_empty()
	quirks = list.duplicate()
	if not had and not quirks.is_empty():
		_quirk_wait = _rng.randf_range(QUIRK_FIRST.x, QUIRK_FIRST.y)


## Start an act now (also used by tests and the town view).
func play_quirk(prop: String) -> void:
	quirk = {"prop": prop, "t": 0.0}
	walking = false
	_state_left = QUIRK_SECS
	queue_redraw()


func _step_quirk(dt: float) -> void:
	if not quirk.is_empty():
		quirk.t = float(quirk.t) + dt
		var t: float = quirk.t
		walking = false
		_state_left = 0.5
		if not HELD_PROPS.has(String(quirk.prop)):  # peck: lean down twice, then straighten
			_tilt = facing * 0.32 * maxf(0.0, sin(clampf(t / 1.0, 0.0, 1.0) * TAU)) if t < 1.0 else lerpf(_tilt, 0.0, minf(1.0, dt * 8.0))
		if t >= QUIRK_SECS:
			quirk = {}
			_tilt = 0.0
			_quirk_wait = _rng.randf_range(QUIRK_EVERY.x, QUIRK_EVERY.y)
		return
	if quirks.is_empty() or frozen:
		return
	_quirk_wait -= dt
	if _quirk_wait <= 0.0:
		play_quirk(String(quirks[_rng.randi() % quirks.size()]))


func _origin() -> Vector2:
	var hop_y := 0.0
	if _hop > 0.0:
		hop_y = -sin((1.0 - _hop / 0.45) * PI) * 14.0
	return Vector2(12, size.y - H * PX - 6 + hop_y)


## Only the sprite catches the mouse; the empty corners of the box pass clicks through.
func _has_point(p: Vector2) -> bool:
	var o := _origin()
	for z in [0, DEPTH]:
		var q: Vector2 = p - o - Vector2(DX, DY) * z
		var x := int(floor(q.x / PX))
		var y := int(floor(q.y / PX))
		for dy in [-1, 0, 1]:
			for dx in [-1, 0, 1]:
				var sx: int = x + dx if facing > 0 else W - 1 - (x + dx)
				if _filled(sx, y + dy):
					return true
	return false


func pet() -> void:
	_hearts.append([0.0, _rng.randf_range(-8.0, 8.0)])
	if animate:
		_hop = 0.45
	walking = false
	_state_left = 1.4
	if is_inside_tree():
		Sfx.play("tink", 1.5 + _rng.randf_range(-0.1, 0.1), -10.0)
	petted.emit(0)
	queue_redraw()


func _gui_input(e: InputEvent) -> void:
	if e is InputEventMouseButton:
		var mb := e as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_RIGHT and mb.pressed:
			town_requested.emit()
			accept_event()
		elif mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				_pressed = true
				_press_at = mb.global_position
				_grab = mb.position
			else:
				if held:
					_drop()
				elif _pressed:
					clicked.emit()
				_pressed = false
			accept_event()
	elif e is InputEventMouseMotion and _pressed:
		var mm := e as InputEventMouseMotion
		if not held and mm.global_position.distance_to(_press_at) > DRAG_START:
			held = true
			walking = false
			mouse_default_cursor_shape = Control.CURSOR_DRAG
			if is_inside_tree():
				Sfx.play("drag_pick")
			_vel = Vector2.ZERO
			_last_move_us = Time.get_ticks_usec()
		if held:
			var now := Time.get_ticks_usec()
			var el := maxf((now - _last_move_us) / 1e6, 1.0 / 240.0)
			_last_move_us = now
			_vel = _vel.lerp(mm.relative / el, 0.5)
			var par := get_parent_control()
			var gp := mm.global_position - _grab
			position = gp - (par.global_position if par else Vector2.ZERO)
			_tilt = clampf(mm.relative.x * 0.02, -0.35, 0.35)
		accept_event()


func _drop() -> void:
	held = false
	_falling = true
	# keep the throw: the mouse's speed and direction when let go (none if it had stopped)
	var still := (Time.get_ticks_usec() - _last_move_us) > 80000
	var v := Vector2.ZERO if still else _vel.limit_length(MAX_THROW)
	_vx = v.x
	_vy = v.y
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	dropped.emit()


func step(dt: float) -> void:
	if held:
		_tilt = lerpf(_tilt, 0.0, minf(1.0, dt * 6.0))
		_state_left = 1.0
		queue_redraw()
		return
	if frozen and not _falling:
		walking = false
		_state_left = 1.0
	if _falling:
		quirk = {}
		_fly(dt)
		queue_redraw()
		return
	_step_quirk(dt)
	super.step(dt)


## Thrown or dropped: gravity, air drag, bounces off the floor and the window sides, then settles.
func _fly(dt: float) -> void:
	var par := get_parent_control()
	var left := 0.0
	var right := (par.size.x if par else 4000.0) - size.x
	_vy += GRAVITY * dt
	_vx *= maxf(0.0, 1.0 - AIR_DRAG * dt)
	position += Vector2(_vx, _vy) * dt
	_tilt = clampf(_vx * 0.0004, -0.5, 0.5)
	if position.x < left or position.x > right:
		position.x = clampf(position.x, left, right)
		_vx = -_vx * WALL_BOUNCE
		_thud(absf(_vx))
		facing = 1 if _vx > 0 else -1
	if position.y < -size.y * 0.5:  # off the top: bump the ceiling
		position.y = -size.y * 0.5
		_vy = absf(_vy) * WALL_BOUNCE
	if position.y >= ground_y:
		position.y = ground_y
		if _vy > 160.0:
			_thud(_vy)
			_vy = -_vy * FLOOR_BOUNCE
			_hop = 0.15
		else:
			_vy = 0.0
			_vx *= maxf(0.0, 1.0 - FLOOR_FRICTION * dt)  # slide to a stop
			if absf(_vx) < 25.0:
				_vx = 0.0
				_falling = false
				_tilt = 0.0
				position.x = clampf(position.x, walk_min, walk_max)
				if absf(_vx) > 1.0:
					facing = 1 if _vx > 0 else -1


func _thud(speed: float) -> void:
	if speed > 250.0 and is_inside_tree():
		Sfx.play("drop", 1.0, clampf(-14.0 + speed / 200.0, -14.0, -2.0))


## Rows of the template as seen now (legs animate while walking).
func _cell(x: int, y: int) -> String:
	var sx := x if facing > 0 else W - 1 - x
	if not _filled(sx, y):
		return ""
	return _row(y)[sx]


func _draw() -> void:
	var o := _origin()
	var dvec := Vector2(DX, DY)
	# soft floor shadow, slanted like the body
	var sh := PackedVector2Array([o + Vector2(PX * 2, H * PX + 1), o + Vector2(PX * (W - 2), H * PX + 1),
		o + Vector2(PX * (W - 2), H * PX + 1) + dvec * DEPTH, o + Vector2(PX * 2, H * PX + 1) + dvec * DEPTH])
	draw_colored_polygon(sh, Color(0, 0, 0, 0.22))
	if _tilt != 0.0:
		draw_set_transform(o + Vector2(W * PX * 0.5, 0), _tilt, Vector2.ONE)
		o = -Vector2(W * PX * 0.5, 0)
	# pass 1: ink silhouette of every cube, a little larger, so the whole critter gets one outline
	for z in range(DEPTH, -1, -1):
		for y in H:
			for x in W:
				if _cell(x, y) != "":
					var p := o + Vector2(x * PX, y * PX) + dvec * z
					draw_rect(Rect2(p - Vector2(1.5, 1.5), Vector2(PX + 3, PX + 3)), ink)
	# pass 2: cubes back to front; top and side faces only where nothing covers them
	for z in range(DEPTH, -1, -1):
		for y in H:
			for x in W:
				var ch := _cell(x, y)
				if ch == "":
					continue
				var front := z == 0
				var col: Color = colors[0]
				if front:
					match ch:
						"d": col = colors[1]
						"l": col = colors[2]
						"p": col = colors[3]
						"e": col = ink
				elif ch == "d":
					col = colors[1]
				var p := o + Vector2(x * PX, y * PX) + dvec * z
				var tl := p
				var tr := p + Vector2(PX, 0)
				if _cell(x, y - 1) == "":  # top face
					draw_colored_polygon(PackedVector2Array([tl, tr, tr + dvec, tl + dvec]), col.lightened(0.28))
				if _cell(x + 1, y) == "":  # right face
					var br := p + Vector2(PX, PX)
					draw_colored_polygon(PackedVector2Array([tr, tr + dvec, br + dvec, br]), col.darkened(0.3))
				draw_rect(Rect2(p, Vector2(PX, PX)), col if front else col.darkened(0.12))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	if not quirk.is_empty():
		_draw_quirk(_origin())
	for h in _hearts:
		var a: float = 1.0 - h[0]
		_heart(Vector2(size.x * 0.5 + h[1], _origin().y - 10.0 - h[0] * 26.0), Color(Color("f2557a"), a))



# ---------- idle acts ----------

## Where the eyes are on the front face (px, untilted), for the reading glasses.
func _eyes(o: Vector2) -> Array:
	var out: Array = []
	for y in H:
		for x in W:
			if _cell(x, y) == "e":
				out.append(o + Vector2(x * PX + PX * 0.5, y * PX + PX * 0.5))
	return out


func _draw_quirk(o: Vector2) -> void:
	var t: float = quirk.t
	var prop := String(quirk.prop)
	var front_x := o.x + (W * PX + 6.0 if facing > 0 else -8.0)
	var ground := o.y + H * PX - 3.0
	var fade := clampf((QUIRK_SECS - t) / 0.3, 0.0, 1.0)
	if HELD_PROPS.has(prop):
		# out it comes, a good look, then away again
		var up := clampf(t / 0.35, 0.0, 1.0)
		var at := Vector2(front_x, o.y + H * PX * 0.55 - 6.0 * up)
		if prop == "checkbook":
			var eyes := _eyes(o)
			if t > 0.3 and t < QUIRK_SECS - 0.3:
				for e in eyes:
					draw_arc(e, PX * 1.1, 0, TAU, 14, ink, 2.0, true)
					draw_circle(e, PX * 1.0, Color(0.85, 0.95, 1.0, 0.25))
				if eyes.size() >= 2:
					draw_line(eyes[0] + Vector2(PX * 1.1, 0), eyes[1] - Vector2(PX * 1.1, 0), ink, 2.0)
			var open := clampf((t - 0.4) / 0.25, 0.0, 1.0) * clampf((QUIRK_SECS - 0.35 - t) / 0.25, 0.0, 1.0)
			_prop_checkbook(at, open, fade)
		elif prop == "goldbar":
			_prop_goldbar(at + Vector2(0, -2.0 * sin(t * 9.0)), fade)
		else:
			_prop_note(at + Vector2(0, -10.0 * t), fade)
		return
	# peck props: on the ground, picked up at the second peck, carried, then tucked away
	var lift := clampf((t - 0.8) / 0.4, 0.0, 1.0)
	var mouth := Vector2(front_x - facing * 4.0, o.y + H * PX * 0.5)
	var at2 := Vector2(front_x, ground).lerp(mouth, lift)
	_prop(prop, at2, fade)


func _prop(prop: String, c: Vector2, a: float) -> void:
	var k := Color(ink, a)
	match prop:
		"coin":
			draw_circle(c, 5.5, k)
			draw_circle(c, 4.0, Color(Color("f2c14b"), a))
			draw_line(c + Vector2(-1.5, -2), c + Vector2(-1.5, 2), Color(1, 1, 0.8, a), 1.5)
		"stick":
			draw_line(c + Vector2(-8, 3), c + Vector2(8, -3), k, 4.5)
			draw_line(c + Vector2(-8, 3), c + Vector2(8, -3), Color(Color("8a5a35"), a), 2.5)
			draw_line(c + Vector2(2, -1), c + Vector2(5, -6), Color(Color("8a5a35"), a), 2.0)
		"bolt":
			draw_rect(Rect2(c - Vector2(4, 4), Vector2(8, 5)), k)
			draw_rect(Rect2(c - Vector2(3, 3), Vector2(6, 3)), Color(Color("aab3c2"), a))
			draw_line(c + Vector2(0, 1), c + Vector2(0, 8), k, 3.0)
		"battery":
			draw_rect(Rect2(c - Vector2(5, 3.5), Vector2(10, 7)), k)
			draw_rect(Rect2(c - Vector2(4, 2.5), Vector2(8, 5)), Color(Color("6bd18f"), a))
			draw_rect(Rect2(c + Vector2(5, -1.5), Vector2(2, 3)), k)
		"bone":
			draw_line(c + Vector2(-6, 0), c + Vector2(6, 0), k, 5.0)
			for e in [-6.0, 6.0]:
				draw_circle(c + Vector2(e, -2), 3.0, k)
				draw_circle(c + Vector2(e, 2), 3.0, k)
				draw_circle(c + Vector2(e, -2), 2.0, Color(Color("f4efe2"), a))
				draw_circle(c + Vector2(e, 2), 2.0, Color(Color("f4efe2"), a))
			draw_line(c + Vector2(-6, 0), c + Vector2(6, 0), Color(Color("f4efe2"), a), 3.0)
		"yarn":
			draw_circle(c, 6.0, k)
			draw_circle(c, 4.8, Color(Color("f28aa0"), a))
			draw_arc(c, 3.0, 0.3, 2.6, 8, Color(1, 1, 1, 0.6 * a), 1.0)
			draw_line(c + Vector2(4, 3), c + Vector2(10, 6), Color(Color("f28aa0"), a), 1.5)
		"leaf":
			draw_colored_polygon(PackedVector2Array([c + Vector2(-7, 0), c + Vector2(0, -4), c + Vector2(7, 0), c + Vector2(0, 4)]), Color(Color("5cb85c"), a))
			draw_line(c + Vector2(-7, 0), c + Vector2(7, 0), k, 1.0)
		"fish":
			draw_colored_polygon(PackedVector2Array([c + Vector2(-6, 0), c + Vector2(0, -4), c + Vector2(5, 0), c + Vector2(0, 4)]), Color(Color("7fb3e0"), a))
			draw_colored_polygon(PackedVector2Array([c + Vector2(5, 0), c + Vector2(9, -3), c + Vector2(9, 3)]), Color(Color("7fb3e0"), a))
			draw_circle(c + Vector2(-3, -1), 1.0, k)
		"gear":
			for i in 8:
				var d := Vector2.from_angle(TAU * i / 8.0)
				draw_line(c + d * 3.0, c + d * 7.0, k, 3.0)
			draw_circle(c, 5.0, k)
			draw_circle(c, 3.8, Color(Color("9aa3b2"), a))
			draw_circle(c, 1.4, k)
		"thread":
			draw_rect(Rect2(c - Vector2(4, 5), Vector2(8, 10)), k)
			draw_rect(Rect2(c - Vector2(3, 3), Vector2(6, 6)), Color(Color("f4f1e6"), a))
			draw_line(c + Vector2(3, 0), c + Vector2(9, 5), Color(Color("f4f1e6"), a), 1.0)
		_:
			draw_circle(c, 4.0, Color(Color("cfc6b8"), a))


func _prop_checkbook(c: Vector2, open: float, a: float) -> void:
	var w := 14.0 + 12.0 * open
	var r := Rect2(c - Vector2(w * 0.5, 8), Vector2(w, 14))
	draw_rect(r.grow(1.5), Color(ink, a))
	draw_rect(r, Color(Color("cfe8c8"), a))
	if open > 0.3:
		draw_line(Vector2(r.get_center().x, r.position.y), Vector2(r.get_center().x, r.end.y), Color(ink, 0.6 * a), 1.0)
		for i in 3:
			var y := r.position.y + 4.0 + i * 3.5
			draw_line(Vector2(r.position.x + 2, y), Vector2(r.get_center().x - 2, y), Color(ink, 0.5 * a), 1.0)
			draw_line(Vector2(r.get_center().x + 2, y), Vector2(r.end.x - 3, y), Color(ink, 0.5 * a), 1.0)
		draw_string(get_theme_default_font(), Vector2(r.end.x - 9, r.end.y - 2), "$", HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color(Color("2f8f46"), a))
	else:
		draw_rect(Rect2(r.position + Vector2(2, 3), Vector2(r.size.x - 4, 2)), Color(Color("2f8f46"), a))


func _prop_goldbar(c: Vector2, a: float) -> void:
	var pts := PackedVector2Array([c + Vector2(-8, 4), c + Vector2(8, 4), c + Vector2(5, -3), c + Vector2(-5, -3)])
	draw_colored_polygon(pts, Color(ink, a))
	var inner := PackedVector2Array([c + Vector2(-6.5, 3), c + Vector2(6.5, 3), c + Vector2(4, -2), c + Vector2(-4, -2)])
	draw_colored_polygon(inner, Color(Color("f2c14b"), a))
	draw_line(c + Vector2(-3, -1), c + Vector2(2, -1), Color(1, 1, 0.85, a), 1.0)


func _prop_note(c: Vector2, a: float) -> void:
	draw_circle(c + Vector2(-2, 4), 3.0, Color(ink, a))
	draw_line(c + Vector2(1, 4), c + Vector2(1, -6), Color(ink, a), 2.0)
	draw_line(c + Vector2(1, -6), c + Vector2(6, -3), Color(ink, a), 2.0)
