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


func _init() -> void:
	super._init()
	clicker = false
	custom_minimum_size = Vector2(W * PX + DEPTH * DX + 24, H * PX + 40 + DEPTH * -DY)
	size = custom_minimum_size
	mouse_filter = Control.MOUSE_FILTER_STOP
	tooltip_text = ""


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
		_fly(dt)
		queue_redraw()
		return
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
	for h in _hearts:
		var a: float = 1.0 - h[0]
		_heart(Vector2(size.x * 0.5 + h[1], _origin().y - 10.0 - h[0] * 26.0), Color(Color("f2557a"), a))
