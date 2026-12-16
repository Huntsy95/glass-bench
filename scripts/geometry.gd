class_name Geo
extends RefCounted
## Pure geometry helpers. Everything here works in inches, with Y pointing up.

const ARC_STEPS := 48
const CIRCLE_STEPS := 72


static func dist_point_segment(p: Vector2, a: Vector2, b: Vector2) -> float:
	var ab := b - a
	var len_sq := ab.length_squared()
	if len_sq == 0.0:
		return p.distance_to(a)
	var t := clampf((p - a).dot(ab) / len_sq, 0.0, 1.0)
	return p.distance_to(a + ab * t)


## Center of the circle through three points. Returns null if they are collinear.
static func circumcenter(a: Vector2, b: Vector2, c: Vector2) -> Variant:
	var d := 2.0 * (a.x * (b.y - c.y) + b.x * (c.y - a.y) + c.x * (a.y - b.y))
	if absf(d) < 1e-9:
		return null
	var a2 := a.length_squared()
	var b2 := b.length_squared()
	var c2 := c.length_squared()
	var ux := (a2 * (b.y - c.y) + b2 * (c.y - a.y) + c2 * (a.y - b.y)) / d
	var uy := (a2 * (c.x - b.x) + b2 * (a.x - c.x) + c2 * (b.x - a.x)) / d
	return Vector2(ux, uy)


## Builds an arc shape that starts at `a`, ends at `b` and passes through `through`.
## Returns an empty Dictionary when the points are collinear.
static func arc_from_three_points(a: Vector2, b: Vector2, through: Vector2) -> Dictionary:
	var center: Variant = circumcenter(a, b, through)
	if center == null:
		return {}
	var c: Vector2 = center
	var a0 := (a - c).angle()
	var a1 := (b - c).angle()
	var am := (through - c).angle()
	# Sweep counter-clockwise from a0; flip direction if the through point is not on that sweep.
	var sweep := wrapf(a1 - a0, 0.0, TAU)
	var to_mid := wrapf(am - a0, 0.0, TAU)
	if to_mid > sweep:
		sweep = sweep - TAU
	return {"type": "arc", "center": c, "radius": c.distance_to(a), "start": a0, "sweep": sweep}


## Polyline (inches) that traces a shape. Closed shapes repeat their first point at the end.
static func shape_points(s: Dictionary) -> PackedVector2Array:
	var pts := PackedVector2Array()
	match s.get("type", ""):
		"line":
			pts.append(s.a)
			pts.append(s.b)
		"box":
			var a: Vector2 = s.a
			var b: Vector2 = s.b
			pts.append_array([a, Vector2(b.x, a.y), b, Vector2(a.x, b.y), a])
		"circle":
			for i in CIRCLE_STEPS + 1:
				var t := TAU * i / CIRCLE_STEPS
				pts.append(s.center + Vector2(cos(t), sin(t)) * s.radius)
		"arc":
			for i in ARC_STEPS + 1:
				var t: float = s.start + s.sweep * i / ARC_STEPS
				pts.append(s.center + Vector2(cos(t), sin(t)) * s.radius)
	return pts


## Points worth snapping to: ends, corners, centers.
static func snap_points(s: Dictionary) -> PackedVector2Array:
	var pts := PackedVector2Array()
	match s.get("type", ""):
		"line":
			pts.append_array([s.a, s.b, (s.a + s.b) * 0.5])
		"box":
			var a: Vector2 = s.a
			var b: Vector2 = s.b
			pts.append_array([a, Vector2(b.x, a.y), b, Vector2(a.x, b.y)])
		"circle":
			pts.append(s.center)
			for i in 4:
				pts.append(s.center + Vector2.from_angle(PI * 0.5 * i) * s.radius)
		"arc":
			var p := shape_points(s)
			pts.append_array([p[0], p[p.size() - 1], s.center])
	return pts


## Distance from a point to the drawn outline of a shape.
static func distance_to_shape(p: Vector2, s: Dictionary) -> float:
	if s.get("type", "") == "circle":
		return absf(p.distance_to(s.center) - s.radius)
	var pts := shape_points(s)
	var best := INF
	for i in pts.size() - 1:
		best = minf(best, dist_point_segment(p, pts[i], pts[i + 1]))
	return best
