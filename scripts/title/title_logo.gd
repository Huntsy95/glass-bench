class_name TitleLogo
extends Control
## Animated title wordmark, three procedural variants (no external art):
##   "leaded"    Leaded light: the wordmark is built from glass pieces. Came lines draw in,
##               the panes fill with color, then a glint of light sweeps across.
##   "workbench" Workbench: top-down bench, a glass cutter scores the letter outlines (tink),
##               then the letters snap apart from the sheet.
##   "sun"       Sun window: a round rose window whose light slowly turns, with god rays
##               falling on the wordmark below it.
## The wordmark is a 5x7 pixel font: every lit cell is glass, adjacent cells are merged into
## pieces, and grid corners get a small fixed wobble so the lead looks hand-made.
## Juice.reduce_motion (or animate = false) shows the settled frame, no motion, no sounds.

signal settled

const VARIANTS := ["leaded", "workbench", "sun"]
const DEFAULT := "workbench"  ## the user's pick: the green-grid cutting mat on the bench
const VARIANT_NAMES := {"leaded": "Leaded light", "workbench": "Workbench", "sun": "Sun window"}
## Seconds until each variant's intro has finished (idle motion may continue after).
const INTRO := {"leaded": 4.4, "workbench": 4.6, "sun": 3.4}
const WORDS := ["GLASS", "BENCH"]
const GLYPHS := {
	"G": [".###.", "#...#", "#....", "#.###", "#...#", "#...#", ".###."],
	"L": ["#....", "#....", "#....", "#....", "#....", "#....", "#####"],
	"A": [".###.", "#...#", "#...#", "#####", "#...#", "#...#", "#...#"],
	"S": [".####", "#....", "#....", ".###.", "....#", "....#", "####."],
	"B": ["####.", "#...#", "#...#", "####.", "#...#", "#...#", "####."],
	"E": ["#####", "#....", "#....", "####.", "#....", "#....", "#####"],
	"N": ["#...#", "##..#", "#.#.#", "#..##", "#...#", "#...#", "#...#"],
	"C": [".###.", "#...#", "#....", "#....", "#....", "#...#", ".###."],
	"H": ["#...#", "#...#", "#...#", "#####", "#...#", "#...#", "#...#"],
}
const COLS := 29  ## 5 letters x 6 columns - 1
const ROWS := 16  ## 2 lines x 7 rows + 2 gap rows
const FALLBACK_PALETTE := [Color(0.97, 0.60, 0.65), Color(0.60, 0.80, 0.97), Color(0.70, 0.93, 0.65),
	Color(0.99, 0.86, 0.55), Color(0.80, 0.70, 0.96), Color(0.62, 0.92, 0.88)]

var variant := DEFAULT
var t := 0.0  ## seconds since restart
var animate := true  ## false = static settled frame (reduce motion)
var frames_drawn := 0
var ink := Color("0e1117")
var accent := Color("f2b84b")
var text_color := Color("eef1f6")
var palette: Array = FALLBACK_PALETTE

var _lit := {}  ## Vector2i cell -> true
var _piece := {}  ## Vector2i cell -> piece id
var _letter := {}  ## Vector2i cell -> letter index 0..9
var _piece_color: Array = []
var _edges: Array = []  ## [Vector2i a, Vector2i b, outer: bool, letter: int]
var _chain: Array = []  ## outer edges ordered for the cutter: [Vector2i a, Vector2i b, letter]
var _cues_done := {}
var _settled_sent := false


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_cells()


func _ready() -> void:
	set_process(true)


## Picks a variant ("leaded", "workbench", "sun"); unknown ids fall back to DEFAULT.
func set_variant(id: String) -> void:
	variant = id if VARIANTS.has(id) else DEFAULT
	restart()


func restart() -> void:
	t = 0.0 if animate else intro_length()
	_cues_done.clear()
	_settled_sent = not animate
	queue_redraw()


func set_animate(on: bool) -> void:
	animate = on
	if not on:
		t = intro_length()
		_settled_sent = true
	queue_redraw()


func intro_length() -> float:
	return float(INTRO.get(variant, 4.0))


func is_settled() -> bool:
	return t >= intro_length()


## Jumps to the end of the intro (click / Esc on the title).
func skip() -> void:
	if t < intro_length():
		t = intro_length()
		_cues_done = {"a": true, "b": true, "c": true}
		queue_redraw()


func set_colors(theme_dict: Dictionary) -> void:
	ink = theme_dict.get("ink", ink)
	accent = theme_dict.get("accent", accent)
	text_color = theme_dict.get("text", text_color)
	var pal: Variant = theme_dict.get("piece_palette", FALLBACK_PALETTE)
	palette = pal if pal is Array and not (pal as Array).is_empty() else FALLBACK_PALETTE
	_color_pieces()
	queue_redraw()


func advance(dt: float) -> void:
	if not animate:
		return
	t += dt
	_cues()
	if not _settled_sent and is_settled():
		_settled_sent = true
		settled.emit()
	queue_redraw()


func _process(dt: float) -> void:
	advance(dt)


# ---------- wordmark cells ----------

func _build_cells() -> void:
	var letter := 0
	for row in WORDS.size():
		var word: String = WORDS[row]
		for li in word.length():
			var g: Array = GLYPHS[word[li]]
			for y in 7:
				for x in 5:
					if String(g[y])[x] == "#":
						var c := Vector2i(li * 6 + x, row * 9 + y)
						_lit[c] = true
						_letter[c] = letter
			letter += 1
	# Merge neighbours into pieces of 1-3 cells (fixed seed: same lead every launch).
	var rng := RandomNumberGenerator.new()
	rng.seed = 7341
	var cells: Array = _lit.keys()
	cells.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return a.y < b.y or (a.y == b.y and a.x < b.x))
	var next := 0
	for c: Vector2i in cells:
		if _piece.has(c):
			continue
		_piece[c] = next
		var size := 1
		for dir: Vector2i in [Vector2i.RIGHT, Vector2i.DOWN]:
			var n: Vector2i = c + dir
			if size < 3 and rng.randf() < 0.55 and _lit.has(n) and not _piece.has(n) and _letter[n] == _letter[c]:
				_piece[n] = next
				size += 1
		next += 1
	_color_pieces()
	# Lead lines: every outline edge once, plus edges between different pieces.
	var sides := [[Vector2i(0, -1), Vector2i(0, 0), Vector2i(1, 0)], [Vector2i(0, 1), Vector2i(0, 1), Vector2i(1, 1)],
		[Vector2i(-1, 0), Vector2i(0, 0), Vector2i(0, 1)], [Vector2i(1, 0), Vector2i(1, 0), Vector2i(1, 1)]]
	for c: Vector2i in cells:
		for s in sides:
			var n: Vector2i = c + s[0]
			var a: Vector2i = c + s[1]
			var b: Vector2i = c + s[2]
			if not _lit.has(n):
				_edges.append([a, b, true, _letter[c]])
			elif _piece[n] != _piece[c] and _piece[c] < _piece[n]:
				_edges.append([a, b, false, _letter[c]])
	_build_chain()


func _color_pieces() -> void:
	_piece_color.clear()
	var rng := RandomNumberGenerator.new()
	rng.seed = 99
	var n := 0
	for v in _piece.values():
		n = maxi(n, int(v) + 1)
	var last := -1
	for i in n:
		var k := rng.randi_range(0, palette.size() - 1)
		if k == last:
			k = (k + 1) % palette.size()
		last = k
		_piece_color.append(palette[k])


## Orders outline edges into connected runs (letter by letter) for the cutter to follow.
func _build_chain() -> void:
	var left: Array = []
	for e in _edges:
		if e[2]:
			left.append(e)
	left.sort_custom(func(a: Array, b: Array) -> bool: return a[3] < b[3] or (a[3] == b[3] and (a[0].x + a[0].y * 100) < (b[0].x + b[0].y * 100)))
	var tip := Vector2i(-99, -99)
	while not left.is_empty():
		var pick := -1
		var flip := false
		for i in left.size():
			if left[i][0] == tip:
				pick = i
				break
			if left[i][1] == tip:
				pick = i
				flip = true
				break
		if pick < 0:
			pick = 0
		var e: Array = left[pick]
		left.remove_at(pick)
		var a: Vector2i = e[1] if flip else e[0]
		var b: Vector2i = e[0] if flip else e[1]
		_chain.append([a, b, e[3]])
		tip = b


func piece_count() -> int:
	return _piece_color.size()


func edge_count() -> int:
	return _edges.size()


# ---------- geometry helpers ----------

func _cell_size(area: Rect2) -> float:
	return minf(area.size.x / COLS, area.size.y / ROWS)


func _wobble(v: Vector2i) -> Vector2:
	var h := absi((v.x * 73856093) ^ (v.y * 19349663))
	return Vector2(float(h % 97) / 97.0 - 0.5, float((h / 97) % 89) / 89.0 - 0.5) * 0.16


func _pt(v: Vector2i, origin: Vector2, cell: float) -> Vector2:
	return origin + (Vector2(v) + _wobble(v)) * cell


func _quad(c: Vector2i, origin: Vector2, cell: float) -> PackedVector2Array:
	return PackedVector2Array([_pt(c, origin, cell), _pt(c + Vector2i(1, 0), origin, cell),
		_pt(c + Vector2i(1, 1), origin, cell), _pt(c + Vector2i(0, 1), origin, cell)])


func _ease_out(x: float) -> float:
	x = clampf(x, 0.0, 1.0)
	return 1.0 - pow(1.0 - x, 3.0)


func _back_out(x: float) -> float:
	x = clampf(x, 0.0, 1.0)
	var c1 := 1.70158
	return 1.0 + (c1 + 1.0) * pow(x - 1.0, 3.0) + c1 * pow(x - 1.0, 2.0)


func _noise(i: int) -> float:
	return float(absi(i * 2654435761) % 1000) / 1000.0


# ---------- sounds ----------

func _cue(key: String, at: float, sfx: String, pitch := 1.0, db := 0.0) -> void:
	if t >= at and not _cues_done.has(key):
		_cues_done[key] = true
		if animate and is_inside_tree():
			Sfx.play(sfx, pitch, db)


func _cues() -> void:
	match variant:
		"leaded":
			_cue("a", 1.7, "tink", 0.8, -8.0)
			_cue("b", 3.2, "tink", 1.3, -10.0)
		"workbench":
			_cue("a", 0.45, "tink", 1.0, -6.0)
			_cue("b", 3.35, "snap", 1.1, -6.0)
			_cue("c", 3.5, "tink", 1.4, -10.0)
		"sun":
			_cue("a", 0.3, "tink", 0.7, -10.0)
			_cue("b", 1.8, "tink", 1.05, -12.0)


# ---------- drawing ----------

func _draw() -> void:
	frames_drawn += 1
	var area := Rect2(Vector2.ZERO, size)
	if area.size.x < 4 or area.size.y < 4:
		return
	match variant:
		"workbench":
			_draw_workbench(area)
		"sun":
			_draw_sun(area)
		_:
			_draw_leaded(area)


func _word_origin(area: Rect2, cell: float) -> Vector2:
	return area.position + (area.size - Vector2(COLS, ROWS) * cell) * 0.5


## (a) Leaded light.
func _draw_leaded(area: Rect2) -> void:
	var cell := _cell_size(area) * 0.94
	var o := _word_origin(area, cell)
	var w := float(COLS) * cell
	var lead := maxf(2.0, cell * 0.22)
	# Panes fill left to right once the lead is in.
	for c: Vector2i in _piece:
		var col: Color = _piece_color[_piece[c]]
		var f := _ease_out((t - 1.6 - float(c.x) / COLS * 1.0 - _noise(_piece[c]) * 0.3) / 0.5)
		if f <= 0.0:
			continue
		var q := _quad(c, o, cell)
		draw_colored_polygon(q, Color(col, 0.92 * f))
		# Cel highlight: a lighter corner triangle on the top-left of each cell.
		draw_colored_polygon(PackedVector2Array([q[0], q[0].lerp(q[1], 0.55), q[0].lerp(q[3], 0.55)]), Color(1, 1, 1, 0.28 * f))
	# Glint: a soft diagonal band, then once every 8 s while idle.
	var gt := t - 3.2
	if gt > 8.0:
		gt = fmod(gt - 8.0, 8.0)
	if animate and gt > 0.0 and gt < 1.2:
		var pos := lerpf(-0.25, 1.25, gt / 1.2) * (w + cell * ROWS * 0.5)
		for c: Vector2i in _piece:
			var center := Vector2(c) + Vector2(0.5, 0.5)
			var d := absf(center.x * cell + center.y * cell * 0.5 - pos)
			var a := clampf(1.0 - d / (cell * 2.6), 0.0, 1.0)
			if a > 0.0:
				draw_colored_polygon(_quad(c, o, cell), Color(1, 1, 0.94, 0.55 * a))
	# Came lines draw in left to right (outline a touch heavier).
	for i in _edges.size():
		var e: Array = _edges[i]
		var a := _pt(e[0], o, cell)
		var b := _pt(e[1], o, cell)
		var f := _ease_out((t - (a.x - o.x) / w * 1.3 - _noise(i) * 0.25) / 0.35)
		if f <= 0.0:
			continue
		var lw := lead * (1.35 if e[2] else 1.0)
		draw_line(a, a.lerp(b, f), ink, lw, true)
		draw_circle(a, lw * 0.5, ink)
		if f >= 1.0:
			draw_circle(b, lw * 0.5, ink)


## (b) Workbench.
func _draw_workbench(area: Rect2) -> void:
	var cell := _cell_size(area) * 0.78
	var o := _word_origin(area, cell)
	var word := Rect2(o, Vector2(COLS, ROWS) * cell)
	# Bench top: wood with grain, then a green cutting mat with a grid.
	var bench := area.grow(-4)
	# Soft drop shadow so the bench sits in the room, not on the screen.
	for k in 4:
		draw_rect(Rect2(bench.position + Vector2(10 + k * 3, 14 + k * 3), bench.size), Color(0, 0, 0, 0.1))
	draw_rect(bench, Color("8a5a35"))
	for i in 14:
		var y := bench.position.y + bench.size.y * (float(i) + 0.5) / 14.0
		var pts := PackedVector2Array()
		for k in 25:
			var x := bench.position.x + bench.size.x * float(k) / 24.0
			pts.append(Vector2(x, y + sin(float(k) * 0.7 + float(i) * 1.9) * 3.0))
		draw_polyline(pts, Color("6f4527"), 2.0)
	# Front-edge bevel: a lit lip along the top, a dark one along the bottom.
	draw_line(bench.position + Vector2(4, 5), Vector2(bench.end.x - 4, bench.position.y + 5), Color(1, 0.9, 0.7, 0.25), 3.0)
	draw_line(Vector2(bench.position.x + 4, bench.end.y - 6), bench.end - Vector2(4, 6), Color(0, 0, 0, 0.25), 5.0)
	draw_rect(bench, ink, false, 4.0)
	var mat := word.grow(cell * 1.6)
	draw_rect(mat, Color("2f6f55"))
	var g := cell
	var gx := mat.position.x + g
	while gx < mat.end.x:
		draw_line(Vector2(gx, mat.position.y), Vector2(gx, mat.end.y), Color(1, 1, 1, 0.12), 1.0)
		gx += g
	var gy := mat.position.y + g
	while gy < mat.end.y:
		draw_line(Vector2(mat.position.x, gy), Vector2(mat.end.x, gy), Color(1, 1, 1, 0.12), 1.0)
		gy += g
	# Every fourth line is a major (inch) line, like a real self-healing mat.
	var k4 := 4
	gx = mat.position.x + g * k4
	while gx < mat.end.x:
		draw_line(Vector2(gx, mat.position.y), Vector2(gx, mat.end.y), Color(0.85, 1, 0.85, 0.22), 2.0)
		gx += g * k4
	gy = mat.position.y + g * k4
	while gy < mat.end.y:
		draw_line(Vector2(mat.position.x, gy), Vector2(mat.end.x, gy), Color(0.85, 1, 0.85, 0.22), 2.0)
		gy += g * k4
	# Ruler ticks along the mat's top edge.
	var tx := mat.position.x
	var ti := 0
	while tx < mat.end.x:
		var tl := cell * (0.55 if ti % 4 == 0 else 0.28)
		draw_line(Vector2(tx, mat.position.y), Vector2(tx, mat.position.y + tl), Color(0.9, 1, 0.9, 0.5), 1.5)
		tx += g
		ti += 1
	draw_rect(mat, ink, false, 3.0)
	# Colored window light washing across the bench (from the church behind).
	var wash := [Color(0.98, 0.55, 0.45, 0.07), Color(0.98, 0.86, 0.45, 0.07), Color(0.5, 0.7, 1.0, 0.07)]
	for i in wash.size():
		var x0 := bench.position.x + bench.size.x * (0.08 + i * 0.12)
		var band := PackedVector2Array([Vector2(x0, bench.position.y), Vector2(x0 + bench.size.x * 0.1, bench.position.y),
			Vector2(x0 + bench.size.x * 0.32, bench.end.y), Vector2(x0 + bench.size.x * 0.22, bench.end.y)])
		draw_colored_polygon(band, wash[i])
	# Clear glass sheet over the mat.
	var sheet := word.grow(cell * 0.9)
	draw_rect(sheet, Color(0.82, 0.93, 1.0, 0.22))
	draw_line(sheet.position + Vector2(sheet.size.x * 0.1, 0), sheet.position + Vector2(0, sheet.size.y * 0.25), Color(1, 1, 1, 0.35), 3.0)
	draw_line(sheet.position + Vector2(sheet.size.x * 0.22, 0), sheet.position + Vector2(0, sheet.size.y * 0.55), Color(1, 1, 1, 0.2), 2.0)
	draw_rect(sheet, Color(1, 1, 1, 0.55), false, 2.0)
	# Score: the cutter follows the outline runs between 0.4 s and 3.2 s.
	var prog := clampf((t - 0.4) / 2.8, 0.0, 1.0) * _chain.size()
	var snap := _back_out((t - 3.35) / 0.55)
	var center := word.get_center()
	var letter_off := func(li: int) -> Vector2:
		var lc := Vector2((li % 5) * 6 + 2.5, (li / 5) * 9 + 3.5) * cell + o
		return (lc - center).normalized() * cell * 0.45 * snap if snap > 0.0 else Vector2.ZERO
	if snap > 0.0:
		for c: Vector2i in _piece:
			var col: Color = _piece_color[_piece[c]]
			var q := _quad(c, o, cell)
			var off: Vector2 = letter_off.call(_letter[c])
			for k in 4:
				q[k] += off
			draw_colored_polygon(q, Color(col.lerp(Color(0.85, 0.95, 1.0), 0.35), 0.85 * clampf(snap * 1.5, 0.0, 1.0)))
	var tip := Vector2.ZERO
	var tip_dir := Vector2.RIGHT
	for i in _chain.size():
		if float(i) >= prog:
			break
		var e: Array = _chain[i]
		var off: Vector2 = letter_off.call(int(e[2]))
		var a := _pt(e[0], o, cell) + off
		var b := _pt(e[1], o, cell) + off
		var f := clampf(prog - float(i), 0.0, 1.0)
		var end := a.lerp(b, f)
		if snap > 0.0:
			draw_line(a, end, ink, maxf(2.0, cell * 0.16), true)
			draw_circle(a, maxf(1.0, cell * 0.08), ink)
		else:
			draw_line(a, end, Color(1, 1, 1, 0.9), 2.0, true)
		tip = end
		if b != a:
			tip_dir = (b - a).normalized()
	# The cutter: brass handle with a steel wheel at the tip.
	if prog > 0.0 and t < 3.6:
		var fade := clampf((3.6 - t) / 0.3, 0.0, 1.0)
		var up := Vector2(0.55, -1.0).normalized()
		var hl := cell * 4.5
		var hw := cell * 0.55
		var side := Vector2(-up.y, up.x) * hw
		var base := tip + up * cell * 0.5
		var handle := PackedVector2Array([base + side * 0.6, base - side * 0.6, base + up * hl - side, base + up * hl + side])
		draw_colored_polygon(handle, Color(Color("d6a54a"), fade))
		var outline := handle.duplicate()
		outline.append(handle[0])
		draw_polyline(outline, Color(ink, fade), 3.0)
		draw_line(tip, base, Color(ink, fade), 3.0)
		draw_circle(tip, cell * 0.32, Color(Color("c9d1db"), fade))
		draw_arc(tip, cell * 0.32, 0, TAU, 16, Color(ink, fade), 2.0)
		if t < 3.2:  # sparkle on the score line
			var s := cell * (0.3 + 0.2 * sin(t * 40.0))
			draw_line(tip - tip_dir * s, tip + tip_dir * s, Color(1, 1, 0.9, 0.9), 2.0)
			draw_line(tip - Vector2(-tip_dir.y, tip_dir.x) * s, tip + Vector2(-tip_dir.y, tip_dir.x) * s, Color(1, 1, 0.9, 0.9), 2.0)


## (c) Sun window.
func _draw_sun(area: Rect2) -> void:
	var r := minf(area.size.y * 0.36, area.size.x * 0.2)
	var c := Vector2(area.get_center().x, area.position.y + r + 6.0)
	var intro := _ease_out(t / 1.2)
	var rot := (t - 1.0) * 0.35 if animate else 0.9
	var font := get_theme_default_font()
	var fs := int(clampf(area.size.y * 0.2, 28.0, 96.0))
	var text := "GLASS BENCH"
	var tw := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var base := Vector2(area.get_center().x - tw * 0.5, area.end.y - fs * 0.35)
	# God rays fall from the lower half of the window over the wordmark.
	var ray_a := clampf((t - 1.4) / 1.6, 0.0, 1.0)
	if ray_a > 0.0:
		for i in 7:
			var ang := PI * 0.5 + (float(i) - 3.0) * 0.16
			var lit := _light(ang, rot)
			var col: Color = palette[i % palette.size()].lerp(Color(1, 0.96, 0.8), 0.45)
			var dir := Vector2(cos(ang), sin(ang))
			var perp := Vector2(-dir.y, dir.x)
			var p0 := c + dir * r * 0.75
			var p1 := c + dir * (area.end.y - c.y + 30.0) / maxf(0.3, dir.y)
			var w0 := r * 0.12
			var w1 := r * 0.45
			var a := 0.22 * ray_a * (0.35 + 0.65 * lit)
			draw_polygon(PackedVector2Array([p0 - perp * w0, p0 + perp * w0, p1 + perp * w1, p1 - perp * w1]),
				PackedColorArray([Color(col, a), Color(col, a), Color(col, 0.0), Color(col, 0.0)]))
	# Rose window: centre, 8 petals, 16 outer panes; brightness follows the turning light.
	var s := r * (0.85 + 0.15 * intro)
	draw_circle(c, s * 1.06, Color(ink, intro))
	var rings := [[0.0, 0.26, 1], [0.3, 0.62, 8], [0.66, 0.98, 16]]
	for ri in rings.size():
		var ring: Array = rings[ri]
		var on := _ease_out((t - 0.3 - float(ri) * 0.35) / 0.6)
		if on <= 0.0:
			continue
		var n: int = ring[2]
		for k in n:
			var a0 := TAU * float(k) / n - PI * 0.5
			var a1 := TAU * float(k + 1) / n - PI * 0.5
			var mid := (a0 + a1) * 0.5
			var col: Color = palette[(k + ri * 2) % palette.size()]
			var lit := _light(mid, rot)
			var shade := col.darkened(0.45).lerp(col.lightened(0.25), lit)
			var poly := PackedVector2Array()
			if ring[0] == 0.0:
				for m in 24:
					poly.append(c + Vector2.from_angle(TAU * m / 24.0) * s * ring[1])
				shade = accent.lerp(Color(1, 0.97, 0.85), 0.3 + 0.4 * (0.5 + 0.5 * sin(t * 0.8)))
			else:
				for m in 7:
					poly.append(c + Vector2.from_angle(lerpf(a0, a1, m / 6.0)) * s * ring[1])
				for m in 7:
					poly.append(c + Vector2.from_angle(lerpf(a1, a0, m / 6.0)) * s * ring[0])
			draw_colored_polygon(poly, Color(shade, on))
			if ring[0] > 0.0:
				draw_line(c + Vector2.from_angle(a0) * s * ring[0], c + Vector2.from_angle(a0) * s * ring[1], Color(ink, on), maxf(2.0, s * 0.035))
		draw_arc(c, s * ring[1], 0, TAU, 48, Color(ink, on), maxf(2.0, s * 0.045))
	draw_arc(c, s * 1.02, 0, TAU, 64, Color(ink, intro), maxf(3.0, s * 0.07))
	# Wordmark with a chunky outline; the rays tint it where they land.
	var ta := _ease_out((t - 0.8) / 1.0)
	draw_string_outline(font, base, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, maxi(6, fs / 7), Color(ink, ta))
	draw_string(font, base, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(text_color.lerp(Color(1, 0.95, 0.8), 0.35), ta))
	if ray_a > 0.0:
		var glow := 0.5 + 0.5 * sin(rot * 2.0)
		draw_string(font, base, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(accent, 0.25 * ray_a * glow))


func _light(ang: float, rot: float) -> float:
	return pow(maxf(0.0, cos(ang - rot)), 3.0)
