extends RefCounted
## Pure helpers for measuring and for the cursor HUD. Inches, Y up.

const HUD_OFFSET := Vector2(22, 26)
const HUD_CLEAR := 18.0
const HUD_MARGIN := 4.0


## 3.25 -> "3.25", 4 -> "4.00", 3.1256 -> "3.126": three decimals, trailing zeros trimmed down to two.
static func fmt_num(f: float) -> String:
	var s := "%.3f" % f
	if s.ends_with("0"):
		s = s.substr(0, s.length() - 1)
	if s == "-0.00":
		s = "0.00"
	return s


static func fmt_len(f: float) -> String:
	return fmt_num(f)


## Angle in degrees from radians: 45 -> "45°", 53.1301 -> "53.13°".
static func fmt_angle_deg(rad: float) -> String:
	var s := "%.2f" % rad_to_deg(rad)
	if s.contains("."):
		s = s.rstrip("0").rstrip(".")
	if s == "-0":
		s = "0"
	return s + "°"


static func fmt_area(a: float) -> String:
	return "%.2f in²" % a


static func fmt_perimeter(p: float) -> String:
	return "%.2f in" % p


static func polygon_perimeter(poly: PackedVector2Array) -> float:
	var n := poly.size()
	if n < 2:
		return 0.0
	var t := 0.0
	for i in n:
		t += poly[i].distance_to(poly[(i + 1) % n])
	return t


static func polygon_area(poly: PackedVector2Array) -> float:
	var n := poly.size()
	var a := 0.0
	for i in n:
		a += poly[i].cross(poly[(i + 1) % n])
	return absf(a) * 0.5


static func polygon_centroid(poly: PackedVector2Array) -> Vector2:
	if poly.is_empty():
		return Vector2.ZERO
	var c := Vector2.ZERO
	for q in poly:
		c += q
	return c / poly.size()


## Unsigned angle between two vectors, 0..PI. Zero vectors give 0.
static func angle_between(v1: Vector2, v2: Vector2) -> float:
	if v1.length() < 1e-9 or v2.length() < 1e-9:
		return 0.0
	return absf(v1.angle_to(v2))


## Direction a -> b in radians, normalized to 0..TAU (Y up).
static func direction(a: Vector2, b: Vector2) -> float:
	return wrapf((b - a).angle(), 0.0, TAU)


## "L 3.25  ∠ 45°" for a rubber band from a to b.
static func length_angle_text(a: Vector2, b: Vector2) -> String:
	return "L %s  ∠ %s" % [fmt_len(a.distance_to(b)), fmt_angle_deg(direction(a, b))]


## One-line key measure of a shape.
static func shape_text(s: Dictionary) -> String:
	match s.get("type", ""):
		"line":
			return "Len %s" % fmt_len(Vector2(s.a).distance_to(s.b))
		"arc":
			var sw := absf(float(s.sweep))
			return "R %s  Arc %s  ∠ %s" % [fmt_len(s.radius), fmt_len(s.radius * sw), fmt_angle_deg(sw)]
		"circle":
			return "R %s  Ø %s" % [fmt_len(s.radius), fmt_len(s.radius * 2.0)]
		"box":
			var d := (Vector2(s.b) - Vector2(s.a)).abs()
			return "W %s  H %s" % [fmt_len(d.x), fmt_len(d.y)]
	return ""


static func piece_text(poly: PackedVector2Array, area: float) -> String:
	return "Piece  A %s  P %s" % [fmt_area(area), fmt_perimeter(polygon_perimeter(poly))]


static func rect_distance(r: Rect2, p: Vector2) -> float:
	var dx := maxf(maxf(r.position.x - p.x, 0.0), p.x - r.end.x)
	var dy := maxf(maxf(r.position.y - p.y, 0.0), p.y - r.end.y)
	return sqrt(dx * dx + dy * dy)


## Where the HUD box goes: lower right of the cursor, flipping left/up near the canvas edges.
## Never closer than HUD_CLEAR px to the cursor when any quadrant can hold it.
static func hud_place(cursor: Vector2, box: Vector2, canvas: Vector2, offset := HUD_OFFSET) -> Rect2:
	var best := Rect2()
	var best_d := -1.0
	for flip in [Vector2(1, 1), Vector2(-1, 1), Vector2(1, -1), Vector2(-1, -1)]:
		var pos := cursor + Vector2(offset.x if flip.x > 0 else -offset.x - box.x, offset.y if flip.y > 0 else -offset.y - box.y)
		var r := Rect2(pos, box)
		var fits := r.position.x >= HUD_MARGIN and r.position.y >= HUD_MARGIN \
				and r.end.x <= canvas.x - HUD_MARGIN and r.end.y <= canvas.y - HUD_MARGIN
		if fits:
			return r
		# Clamp as a fallback and remember the quadrant that stays farthest from the cursor.
		r.position = Vector2(
				clampf(pos.x, HUD_MARGIN, maxf(HUD_MARGIN, canvas.x - HUD_MARGIN - box.x)),
				clampf(pos.y, HUD_MARGIN, maxf(HUD_MARGIN, canvas.y - HUD_MARGIN - box.y)))
		var d := rect_distance(r, cursor)
		if d > best_d:
			best_d = d
			best = r
	return best
