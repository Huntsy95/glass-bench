class_name TitlePet
extends Control
## Placeholder pixel pet for the title screen: idles and walks along the bottom edge; a click
## makes it hop with a heart and bumps a counter (a tiny clicker, saved as "title_pet_pets").
## SPRITE HOOK: set_species(id) takes a pets.json id (shop_cat, songbird, ...) or a shape name.
## Final pet art replaces _draw_sprite() / SHAPES; everything else (walking, hop, heart,
## counter, signals) stays.

signal petted(count: int)
signal clicked

const SETTINGS_PATH := "user://settings.cfg"
const PX := 5  ## screen pixels per sprite pixel
const W := 12
const H := 8
## Body templates facing right. b body, d darker, l light, e eye, p accent. Outline is automatic.
const SHAPES := {
	"cat": [".......b..b.", ".......bbbb.", "b......bebe.", "b......bbbbp", ".bbbbbbbbbb.", ".bdbbdbbbbb.", ".bbbbbbbbb..", "LEGS"],
	"dog": ["........bb..", "b......bbbbd", "b......bebbb", ".b.....bbbbp", ".bbbbbbbbbd.", ".bbbbbbbbb..", ".blllllbbb..", "LEGS"],
	"bird": ["............", "............", "......bbb...", ".....bbebp..", "..dbbbbbbb..", "...ldlbbb...", "....bbbb....", "LEGS"],
	"lizard": ["............", "............", "............", ".........bb.", "..bbbbbbbebb", "bbbdbdbdbbb.", "..bbbbbbbb..", "LEGS"],
	"fish": ["............", "............", "....bbbbb...", "d..bbbbbbb..", "ddbbbbbbebb.", "d..bllllbbp.", "....bbbbb...", "............"],
	"blob": ["............", "............", "....bbbb....", "...bbbbbb...", "..bbebbebb..", "..bbbbbbbb..", "..bllllllb..", "LEGS"],
	"spider": ["............", "....bbbb....", "...bbbbbb...", "d.bbebbebb.d", ".dbbbbbbbbd.", "d..bpbbpb..d", ".d..bbbb..d.", "LEGS"],
	"robot": [".....p......", ".....d......", "...bbbbbb...", "...bebbeb...", "...bbllbb...", "..dbbbbbbd..", "...bbbbbb...", "LEGS"],
	"goblin": ["............", "b..bbbbbb..b", ".bbbbbbbbbb.", "...bebbebb..", "...bblllbb..", "....bpbbb...", "...ddddddd..", "LEGS"],
}
const LEGS := {
	"cat": [".b.b...b.b..", "..b.b...b.b."], "dog": [".b.b...b.b..", "..b.b...b.b."],
	"bird": [".....b.b....", "....b...b..."], "lizard": ["..b..b..b.b.", ".b..b..b..b."],
	"blob": ["...b....b...", "....b..b...."],
	"spider": ["d.d......d.d", ".d.d....d.d."], "robot": ["...d....d...", "....d..d...."],
	"goblin": ["...b....b...", "....b..b...."],
}
## pets.json id -> shape and colors [body, dark, light, accent].
const SPECIES := {
	"shop_cat": ["cat", "e8a050", "b86b2a", "f6d7a8", "f28aa0"],
	"studio_dog": ["dog", "b07a4a", "6e4528", "ead2b0", "e05a5a"],
	"show_dog": ["dog", "f1ece2", "9b8f7e", "ffffff", "d6a54a"],
	"songbird": ["bird", "f2c94c", "c98a2b", "fff2b0", "f28a3a"],
	"magpie_crow": ["bird", "3b4150", "1f232c", "8a93a6", "f2b84b"],
	"bench_gecko": ["lizard", "7cc46a", "3f7d3a", "cdeeb5", "f28aa0"],
	"bearded_dragon": ["lizard", "d9a86a", "9c6b3a", "f1d9a8", "e0704a"],
	"goldfish": ["fish", "f28a3a", "c45a1a", "ffd2a0", "ffe08a"],
	"cat": ["cat", "e8a050", "b86b2a", "f6d7a8", "f28aa0"],
	"dog": ["dog", "b07a4a", "6e4528", "ead2b0", "e05a5a"],
	"bird": ["bird", "f2c94c", "c98a2b", "fff2b0", "f28a3a"],
	"lizard": ["lizard", "7cc46a", "3f7d3a", "cdeeb5", "f28aa0"],
	"fish": ["fish", "f28a3a", "c45a1a", "ffd2a0", "ffe08a"],
	"blob": ["blob", "9fd6f0", "5a9cc0", "e6f6ff", "f28aa0"],
	"crow": ["bird", "3b4150", "1f232c", "8a93a6", "f2b84b"],
	"spider": ["spider", "5a4a6e", "2e2540", "9a88b8", "f25a7a"],
	"robot": ["robot", "9fb4c8", "5d7084", "e2ecf5", "f2c94c"],
	"goblin": ["goblin", "8fa35a", "5a6b32", "c9d79a", "e0704a"],
}

var species := "blob"
var shape := "blob"
var colors: Array = [Color("9fd6f0"), Color("5a9cc0"), Color("e6f6ff"), Color("f28aa0")]
var ink := Color("0e1117")
var count := 0
var walk_min := 0.0
var walk_max := 400.0
var facing := 1  ## 1 right, -1 left
var walking := false
var animate := true
var clicker := true  ## false: a click only emits clicked (pet town walkers), no counter
var _state_left := 1.5
var _frame_t := 0.0
var _frame := 0
var _hop := 0.0  ## seconds left in the hop
var _hearts: Array = []  ## [age, x offset]
var _rng := RandomNumberGenerator.new()


func _init() -> void:
	custom_minimum_size = Vector2(W * PX + 24, H * PX + 40)
	size = custom_minimum_size
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	tooltip_text = "Pet me"
	_rng.seed = 2026
	count = int(str(_load("title_pet_pets", "0")))


## Sprite hook: a pets.json id or a shape name. Unknown ids get the blob.
func set_species(id: String) -> void:
	species = id
	var d: Array = SPECIES.get(id, SPECIES["blob"])
	shape = d[0]
	colors = [Color(d[1]), Color(d[2]), Color(d[3]), Color(d[4])]
	queue_redraw()


func set_bounds(x0: float, x1: float) -> void:
	walk_min = x0
	walk_max = maxf(x0, x1 - size.x)
	position.x = clampf(position.x, walk_min, walk_max)


func pet() -> void:
	count += 1
	_save("title_pet_pets", str(count))
	_hearts.append([0.0, _rng.randf_range(-8.0, 8.0)])
	if animate:
		_hop = 0.45 if count % 10 != 0 else 0.9  # every 10th pet: a bigger hop
	walking = false
	_state_left = 1.2
	if is_inside_tree():
		Sfx.play("tink", 1.5 + _rng.randf_range(-0.1, 0.1), -10.0)
		if count % 10 == 0:
			Sfx.play("success", 1.2, -10.0)
	petted.emit(count)
	queue_redraw()


func _gui_input(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
		if clicker:
			pet()
		else:
			_hearts.append([0.0, _rng.randf_range(-8.0, 8.0)])
			clicked.emit()
		accept_event()


func _process(dt: float) -> void:
	step(dt)


func step(dt: float) -> void:
	for h in _hearts:
		h[0] += dt
	_hearts = _hearts.filter(func(h: Array) -> bool: return h[0] < 1.0)
	_hop = maxf(0.0, _hop - dt)
	if animate:
		_state_left -= dt
		if _state_left <= 0.0:
			walking = not walking
			_state_left = _rng.randf_range(2.0, 5.0) if walking else _rng.randf_range(1.0, 3.0)
			if walking and _rng.randf() < 0.4:
				facing = -facing
		if walking:
			position.x += facing * 28.0 * dt
			if position.x <= walk_min or position.x >= walk_max:
				position.x = clampf(position.x, walk_min, walk_max)
				facing = -facing
			_frame_t += dt
			if _frame_t > 0.18:
				_frame_t = 0.0
				_frame = 1 - _frame
	queue_redraw()


func _row(y: int) -> String:
	var rows: Array = SHAPES.get(shape, SHAPES["blob"])
	var r: String = rows[y]
	if r == "LEGS":
		var legs: Array = LEGS.get(shape, LEGS["blob"])
		return legs[_frame if walking else 0]
	return r


func _filled(x: int, y: int) -> bool:
	if x < 0 or y < 0 or x >= W or y >= H:
		return false
	return _row(y)[x] != "."


func _draw() -> void:
	var hop_y := 0.0
	if _hop > 0.0:
		var dur := 0.9 if count % 10 == 0 else 0.45
		hop_y = -sin((1.0 - _hop / dur) * PI) * (26.0 if dur > 0.5 else 14.0)
	var bob := 1.0 if (shape == "fish" and fmod(Time.get_ticks_msec() / 400.0, 2.0) < 1.0 and animate) else 0.0
	var origin := Vector2(12, size.y - H * PX - 4 + hop_y + bob)
	# Shadow on the floor.
	draw_rect(Rect2(Vector2(12 + PX * 2, size.y - 5), Vector2((W - 4) * PX, 3)), Color(0, 0, 0, 0.25))
	for y in H:
		for x in W:
			var sx := x if facing > 0 else W - 1 - x
			var p := origin + Vector2(sx * PX, y * PX)
			if _filled(x, y):
				var ch := _row(y)[x]
				var col: Color = colors[0]
				match ch:
					"d": col = colors[1]
					"l": col = colors[2]
					"p": col = colors[3]
					"e": col = ink
				draw_rect(Rect2(p, Vector2(PX, PX)), col)
			elif _filled(x - 1, y) or _filled(x + 1, y) or _filled(x, y - 1) or _filled(x, y + 1):
				draw_rect(Rect2(p, Vector2(PX, PX)), ink)
	for h in _hearts:
		var a: float = 1.0 - h[0]
		_heart(Vector2(size.x * 0.5 + h[1], origin.y - 6.0 - h[0] * 26.0), Color(Color("f2557a"), a))
	if count > 0 and clicker:
		_heart(Vector2(8, 8), Color("f2557a"))
		var font := get_theme_default_font()
		draw_string(font, Vector2(20, 14), str(count), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(1, 1, 1, 0.85))


## Pixel heart, 7x6 at 2 px per pixel, centred on c.
func _heart(c: Vector2, col: Color) -> void:
	var rows := [".##.##.", "#######", "#######", ".#####.", "..###..", "...#..."]
	var o := c - Vector2(7, 6)
	for y in rows.size():
		for x in 7:
			if String(rows[y])[x] == "#":
				draw_rect(Rect2(o + Vector2(x * 2, y * 2), Vector2(2, 2)), col)


static func _load(key: String, fallback: String) -> String:
	var cf := ConfigFile.new()
	if cf.load(SETTINGS_PATH) == OK:
		return str(cf.get_value("ui", key, fallback))
	return fallback


static func _save(key: String, value: String) -> void:
	var cf := ConfigFile.new()
	cf.load(SETTINGS_PATH)
	cf.set_value("ui", key, value)
	cf.save(SETTINGS_PATH)
