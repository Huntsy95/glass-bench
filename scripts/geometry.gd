class_name Geo
extends RefCounted
## Pure geometry helpers. Everything here works in inches, with Y pointing up.

const SplineLib := preload("res://scripts/spline.gd")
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
		"spline":
			pts = SplineLib.sample(_fit(s))
	return pts


## Fit points of a spline shape as a packed array.
static func _fit(s: Dictionary) -> PackedVector2Array:
	return PackedVector2Array(s.get("pts", []))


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
		"spline":
			pts = _fit(s)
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


# ---------- primitives and intersections ----------
# A shape breaks down into segments {"seg": true, "a", "b"} and circular pieces
# {"seg": false, "c", "r", "start", "sweep"} (a full circle has sweep TAU).

static func primitives(s: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	match s.get("type", ""):
		"line":
			out.append({"seg": true, "a": s.a, "b": s.b})
		"box":
			var p := shape_points(s)
			for i in 4:
				out.append({"seg": true, "a": p[i], "b": p[i + 1]})
		"circle":
			out.append({"seg": false, "c": s.center, "r": s.radius, "start": 0.0, "sweep": TAU})
		"arc":
			out.append({"seg": false, "c": s.center, "r": s.radius, "start": s.start, "sweep": s.sweep})
		"spline":
			var sp := shape_points(s)
			for i in sp.size() - 1:
				if sp[i] != sp[i + 1]:
					out.append({"seg": true, "a": sp[i], "b": sp[i + 1]})
	return out


static func angle_on_arc(ang: float, start: float, sweep: float) -> bool:
	if absf(sweep) >= TAU - 1e-6:
		return true
	var eps := 1e-6
	if sweep >= 0.0:
		return wrapf(ang - start, 0.0, TAU) <= sweep + eps
	return wrapf(start - ang, 0.0, TAU) <= -sweep + eps


static func _on_prim(p: Vector2, prim: Dictionary) -> bool:
	if prim.seg:
		return dist_point_segment(p, prim.a, prim.b) < 1e-6
	return angle_on_arc((p - prim.c).angle(), prim.start, prim.sweep)


static func intersect_prims(p: Dictionary, q: Dictionary) -> PackedVector2Array:
	var raw := PackedVector2Array()
	if p.seg and q.seg:
		var hit: Variant = Geometry2D.segment_intersects_segment(p.a, p.b, q.a, q.b)
		if hit != null:
			raw.append(hit)
		return raw
	if p.seg != q.seg:
		var s: Dictionary = p if p.seg else q
		var c: Dictionary = q if p.seg else p
		raw = _line_circle(s.a, s.b, c.c, c.r)
	else:
		raw = _circle_circle(p.c, p.r, q.c, q.r)
	var out := PackedVector2Array()
	for h in raw:
		if _on_prim(h, p) and _on_prim(h, q):
			out.append(h)
	return out


static func _line_circle(a: Vector2, b: Vector2, c: Vector2, r: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	var d := b - a
	var f := a - c
	var A := d.dot(d)
	if A == 0.0:
		return out
	var B := 2.0 * f.dot(d)
	var C := f.dot(f) - r * r
	var disc := B * B - 4.0 * A * C
	if disc < 0.0:
		return out
	var sq := sqrt(disc)
	for t in [(-B - sq) / (2.0 * A), (-B + sq) / (2.0 * A)]:
		if t >= -1e-9 and t <= 1.0 + 1e-9:
			out.append(a + d * t)
	return out


static func _circle_circle(c0: Vector2, r0: float, c1: Vector2, r1: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	var d := c0.distance_to(c1)
	if d == 0.0 or d > r0 + r1 or d < absf(r0 - r1):
		return out
	var a := (r0 * r0 - r1 * r1 + d * d) / (2.0 * d)
	var h := sqrt(maxf(0.0, r0 * r0 - a * a))
	var m := c0 + (c1 - c0) * (a / d)
	var n := Vector2(-(c1.y - c0.y), c1.x - c0.x) / d
	out.append(m + n * h)
	if h > 1e-9:
		out.append(m - n * h)
	return out


## Every point where two different parts of the drawing cross or touch.
static func all_intersections(shapes: Array[Dictionary]) -> PackedVector2Array:
	var prims: Array[Dictionary] = []
	var owners: Array[int] = []
	for i in shapes.size():
		for p in primitives(shapes[i]):
			prims.append(p)
			owners.append(i)
	var out := PackedVector2Array()
	for i in prims.size():
		for j in range(i + 1, prims.size()):
			# Box edges meeting at their own corners are not interesting.
			if owners[i] == owners[j] and shapes[owners[i]].type == "box":
				continue
			for h in intersect_prims(prims[i], prims[j]):
				out.append(h)
	return out


## Points on circles and arcs where a line from `from` would touch tangentially.
static func tangent_points(from: Vector2, shapes: Array[Dictionary]) -> PackedVector2Array:
	var out := PackedVector2Array()
	for s in shapes:
		for p in primitives(s):
			if p.seg:
				continue
			var d: float = from.distance_to(p.c)
			if d <= p.r:
				continue
			var base: float = (from - p.c).angle()
			var off: float = acos(p.r / d)
			for ang in [base + off, base - off]:
				if angle_on_arc(ang, p.start, p.sweep):
					out.append(p.c + Vector2.from_angle(ang) * p.r)
	return out


static func midpoints(s: Dictionary) -> PackedVector2Array:
	var out := PackedVector2Array()
	match s.get("type", ""):
		"line":
			out.append((s.a + s.b) * 0.5)
		"box":
			var p := shape_points(s)
			for i in 4:
				out.append((p[i] + p[i + 1]) * 0.5)
		"arc":
			out.append(s.center + Vector2.from_angle(s.start + s.sweep * 0.5) * s.radius)
		"spline":
			var sp := shape_points(s)
			if sp.size() > 0:
				out.append(sp[sp.size() / 2])
	return out


static func endpoints(s: Dictionary) -> PackedVector2Array:
	var out := PackedVector2Array()
	match s.get("type", ""):
		"line":
			out.append_array([s.a, s.b])
		"box":
			var p := shape_points(s)
			out.append_array([p[0], p[1], p[2], p[3]])
		"circle":
			for i in 4:
				out.append(s.center + Vector2.from_angle(PI * 0.5 * i) * s.radius)
		"arc":
			var p := shape_points(s)
			out.append_array([p[0], p[p.size() - 1]])
		"spline":
			var f := _fit(s)
			if f.size() > 0:
				out.append_array([f[0], f[f.size() - 1]])
	return out


# ---------- editing ----------

## Draggable points of a shape, in a fixed order per type.
static func handles(s: Dictionary) -> PackedVector2Array:
	match s.get("type", ""):
		"line":
			return PackedVector2Array([s.a, s.b])
		"box":
			var p := shape_points(s)
			return PackedVector2Array([p[0], p[1], p[2], p[3]])
		"circle":
			return PackedVector2Array([s.center, s.center + Vector2(s.radius, 0)])
		"arc":
			var p := shape_points(s)
			return PackedVector2Array([p[0], p[p.size() - 1], midpoints(s)[0]])
		"spline":
			return _fit(s)
	return PackedVector2Array()


## Returns a copy of the shape with handle `i` moved to `pos`.
static func with_handle(s: Dictionary, i: int, pos: Vector2) -> Dictionary:
	var out := s.duplicate(true)
	match s.get("type", ""):
		"line":
			out["a" if i == 0 else "b"] = pos
		"box":
			var corners := handles(s)
			var opposite := corners[(i + 2) % 4]
			out.a = Vector2(minf(opposite.x, pos.x), minf(opposite.y, pos.y))
			out.b = Vector2(maxf(opposite.x, pos.x), maxf(opposite.y, pos.y))
		"circle":
			if i == 0:
				out.center = pos
			else:
				out.radius = maxf(0.01, pos.distance_to(s.center))
		"arc":
			var h := handles(s)
			h[i] = pos
			var rebuilt := arc_from_three_points(h[0], h[1], h[2])
			if not rebuilt.is_empty():
				for k in s:
					if not rebuilt.has(k):
						rebuilt[k] = s[k]
				out = rebuilt
		"spline":
			var f := _fit(s)
			if i >= 0 and i < f.size():
				f[i] = pos
				out["pts"] = Array(f)
	return out


static func moved(s: Dictionary, delta: Vector2) -> Dictionary:
	var out := s.duplicate(true)
	for k in ["a", "b", "center"]:
		if out.has(k):
			out[k] = out[k] + delta
	if out.has("pts"):
		var moved_pts: Array = []
		for q in out["pts"]:
			moved_pts.append(q + delta)
		out["pts"] = moved_pts
	return out


static func bounds(s: Dictionary) -> Rect2:
	var pts := shape_points(s)
	var r := Rect2(pts[0], Vector2.ZERO)
	for p in pts:
		r = r.expand(p)
	return r


## True when any part of the shape's outline lies inside or crosses the rectangle.
static func touches_rect(s: Dictionary, r: Rect2) -> bool:
	var pts := shape_points(s)
	for p in pts:
		if r.has_point(p):
			return true
	var c := [r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]
	for i in pts.size() - 1:
		for k in 4:
			if Geometry2D.segment_intersects_segment(pts[i], pts[i + 1], c[k], c[(k + 1) % 4]) != null:
				return true
	return false


## Circle of radius r tangent to two shapes (lines, circles, arcs as full circles), the solution whose
## tangent points lie nearest the picks p1 / p2. Returns {center, radius} or {} when none exists.
static func ttr_circle(s1: Dictionary, s2: Dictionary, r: float, p1: Vector2, p2: Vector2) -> Dictionary:
	if r <= 0.0:
		return {}
	var loci: Array = []  # per shape: array of {line: [a, b]} or {circle: [c, R]}
	for s in [s1, s2]:
		var l: Array = []
		match s.get("type", ""):
			"line":
				var a: Vector2 = s.a
				var d: Vector2 = (s.b - a).normalized()
				var n := Vector2(-d.y, d.x) * r
				l = [{"p": a + n, "d": d}, {"p": a - n, "d": d}]
			"circle", "arc":
				var c: Vector2 = s.center
				l = [{"c": c, "r": s.radius + r}]
				if s.radius > r:
					l.append({"c": c, "r": s.radius - r})
				else:
					l.append({"c": c, "r": r - s.radius})
			_:
				return {}
		loci.append(l)
	var best := {}
	var best_cost := INF
	for u in loci[0]:
		for v in loci[1]:
			for c in _locus_hits(u, v):
				var cost: float = _tangent_point(s1, c, p1).distance_to(p1) + _tangent_point(s2, c, p2).distance_to(p2)
				if cost < best_cost:
					best_cost = cost
					best = {"center": c, "radius": r}
	return best


static func _tangent_point(s: Dictionary, c: Vector2, near: Vector2) -> Vector2:
	if s.get("type", "") == "line":
		var a: Vector2 = s.a
		var d: Vector2 = s.b - a
		return a + d * ((c - a).dot(d) / d.length_squared())
	var o: Vector2 = s.center
	var dir := c - o
	if dir.length() < 1e-12:
		return near
	return o + dir.normalized() * s.radius


static func _locus_hits(u: Dictionary, v: Dictionary) -> PackedVector2Array:
	var out := PackedVector2Array()
	if u.has("p") and v.has("p"):
		var h: Variant = Geometry2D.line_intersects_line(u.p, u.d, v.p, v.d)
		if h != null:
			out.append(h)
	elif u.has("p") or v.has("p"):
		var ln: Dictionary = u if u.has("p") else v
		var ci: Dictionary = v if u.has("p") else u
		var f: Vector2 = ln.p - ci.c
		var d: Vector2 = ln.d
		var b := f.dot(d)
		var disc: float = b * b - (f.dot(f) - ci.r * ci.r)
		if disc >= 0.0:
			var sq := sqrt(disc)
			out.append(ln.p + d * (-b - sq))
			if sq > 1e-12:
				out.append(ln.p + d * (-b + sq))
	else:
		out = _circle_circle(u.c, u.r, v.c, v.r)
	return out
