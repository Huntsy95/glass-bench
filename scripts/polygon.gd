extends RefCounted
## Regular polygon math for the POLYGON tool (AutoCAD style).
## Inches, Y up, angles in radians counter-clockwise from +X. The tool emits the
## result as n plain "line" shapes, so pieces, trim, offset, export and save need nothing new.

const MIN_SIDES := 3
const MAX_SIDES := 64


static func clamp_sides(n: Variant) -> int:
	return clampi(int(round(float(n))), MIN_SIDES, MAX_SIDES)


## Vertices of a regular n-gon around c, counter-clockwise.
## Inscribed: r is the circumradius (vertices on the circle), rot the angle of the first vertex.
## Circumscribed: r is the apothem (edge midpoints on the circle), rot the angle of the first edge midpoint.
static func points(c: Vector2, r: float, n: int, rot: float, inscribed: bool) -> PackedVector2Array:
	var out := PackedVector2Array()
	n = clamp_sides(n)
	if r <= 0.0:
		return out
	var R := r if inscribed else r / cos(PI / n)
	var a0 := rot if inscribed else rot - PI / n
	for k in n:
		out.append(c + Vector2.from_angle(a0 + TAU * k / n) * R)
	return out


## Cursor sets both the radius and the rotation: inscribed puts a vertex under the
## cursor, circumscribed puts the middle of an edge under it.
static func from_cursor(c: Vector2, cursor: Vector2, n: int, inscribed: bool) -> PackedVector2Array:
	return points(c, c.distance_to(cursor), n, (cursor - c).angle(), inscribed)


## Rotation used for a typed radius: the bottom edge lies flat (horizontal).
static func typed_rot(n: int, inscribed: bool) -> float:
	n = clamp_sides(n)
	return -PI / 2.0 + (PI / n if inscribed else 0.0)


## Regular n-gon whose first edge runs a -> b; the polygon lies on the left of a -> b
## (counter-clockwise, Y up). Starts at a, the next vertex is b.
static func edge_points(a: Vector2, b: Vector2, n: int) -> PackedVector2Array:
	n = clamp_sides(n)
	var d := b - a
	var L := d.length()
	if L < 1e-9:
		return PackedVector2Array()
	var left := Vector2(-d.y, d.x) / L
	var c := (a + b) * 0.5 + left * (L / (2.0 * tan(PI / n)))
	var out := points(c, c.distance_to(a), n, (a - c).angle(), true)
	if out.size() > 1:
		out[0] = a
		out[1] = b
	return out


## A star with n points: tips on radius r, valleys on r * inner, first tip at angle rot.
static func star_points(c: Vector2, r: float, inner: float, n: int, rot: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	n = clamp_sides(n)
	if r <= 0.0:
		return out
	for k in n * 2:
		var rr := r if k % 2 == 0 else r * clampf(inner, 0.05, 0.99)
		out.append(c + Vector2.from_angle(rot + PI * k / n) * rr)
	return out


## Closed outline as line shapes (one per side).
static func to_lines(pts: PackedVector2Array) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if pts.size() < 3:
		return out
	for i in pts.size():
		out.append({"type": "line", "a": pts[i], "b": pts[(i + 1) % pts.size()]})
	return out
