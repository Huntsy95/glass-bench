extends RefCounted
## Mirror, rotate, array and offset helpers. Static, pure: inputs are never mutated.

const EPS := 1e-6
const Geo := preload("res://scripts/geometry.gd")


static func _box_lines(a: Vector2, b: Vector2) -> Array[Dictionary]:
	var c1 := Vector2(b.x, a.y)
	var c2 := Vector2(a.x, b.y)
	var out: Array[Dictionary] = []
	for pr in [[a, c1], [c1, b], [b, c2], [c2, a]]:
		out.append({"type": "line", "a": pr[0], "b": pr[1]})
	return out


static func _map(s: Dictionary, f_pt: Callable, f_ang: Callable, keeps_box: bool, sweep_sign: float) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	match s.get("type", ""):
		"line":
			var l := s.duplicate(true)
			l["a"] = f_pt.call(s["a"])
			l["b"] = f_pt.call(s["b"])
			out.append(l)
		"box":
			var pa: Vector2 = f_pt.call(s["a"])
			var pb: Vector2 = f_pt.call(s["b"])
			if keeps_box:
				var bx := s.duplicate(true)
				bx["a"] = Vector2(minf(pa.x, pb.x), minf(pa.y, pb.y))
				bx["b"] = Vector2(maxf(pa.x, pb.x), maxf(pa.y, pb.y))
				out.append(bx)
			else:
				var a: Vector2 = s["a"]
				var b: Vector2 = s["b"]
				var cs: Array[Vector2] = [a, Vector2(b.x, a.y), b, Vector2(a.x, b.y)]
				for i in 4:
					var ln := {"type": "line", "a": f_pt.call(cs[i]), "b": f_pt.call(cs[(i + 1) % 4])}
					if s.has("layer"):
						ln["layer"] = s["layer"]
					out.append(ln)
		"circle":
			var c := s.duplicate(true)
			c["center"] = f_pt.call(s["center"])
			out.append(c)
		"arc":
			var ar := s.duplicate(true)
			var st: float = s["start"]
			var sw: float = s["sweep"]
			ar["center"] = f_pt.call(s["center"])
			ar["start"] = f_ang.call(st)
			ar["sweep"] = sw * sweep_sign
			out.append(ar)
		"spline":
			var sp := s.duplicate(true)
			var mp: Array = []
			for q in s["pts"]:
				mp.append(f_pt.call(q))
			sp["pts"] = mp
			out.append(sp)
		_:
			out.append(s.duplicate(true))
	return out


## Uniform scale about `base`. Circles and arcs scale their radius; boxes stay boxes.
static func scale(s: Dictionary, base: Vector2, factor: float) -> Array[Dictionary]:
	if factor <= 0.0:
		return [s]
	var out := s.duplicate(true)
	for k in ["a", "b", "center"]:
		if out.has(k):
			out[k] = base + (out[k] - base) * factor
	if out.has("radius"):
		out["radius"] = float(out["radius"]) * factor
	if out.has("pts"):
		var sp: Array = []
		for q in out["pts"]:
			sp.append(base + (q - base) * factor)
		out["pts"] = sp
	return [out]


static func mirror(s: Dictionary, p0: Vector2, p1: Vector2) -> Array[Dictionary]:
	var d := p1 - p0
	if d.length_squared() < EPS * EPS:
		return [s.duplicate(true)]
	var theta := d.angle()
	var f_pt := func(p: Vector2) -> Vector2:
		var v := p - p0
		var along := d.normalized() * v.dot(d.normalized())
		return p0 + along * 2.0 - v
	var f_ang := func(a: float) -> float:
		return 2.0 * theta - a
	var axis_aligned := absf(d.x) < EPS or absf(d.y) < EPS
	return _map(s, f_pt, f_ang, axis_aligned, -1.0)


static func rotate(s: Dictionary, pivot: Vector2, angle: float) -> Array[Dictionary]:
	var f_pt := func(p: Vector2) -> Vector2:
		return pivot + (p - pivot).rotated(angle)
	var f_ang := func(a: float) -> float:
		return a + angle
	var q := angle / (PI * 0.5)
	var keeps := absf(q - roundf(q)) < 1e-9
	return _map(s, f_pt, f_ang, keeps, 1.0)


static func rect_array(shapes: Array[Dictionary], cols: int, rows: int, dx: float, dy: float) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for r in rows:
		for c in cols:
			if r == 0 and c == 0:
				continue
			var off := Vector2(c * dx, r * dy)
			for s in shapes:
				out.append_array(_translate(s, off))
	return out


static func _translate(s: Dictionary, off: Vector2) -> Array[Dictionary]:
	var f_pt := func(p: Vector2) -> Vector2:
		return p + off
	var f_ang := func(a: float) -> float:
		return a
	return _map(s, f_pt, f_ang, true, 1.0)


static func polar_array(shapes: Array[Dictionary], center: Vector2, count: int, total_angle: float = TAU) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if count < 2:
		return out
	var step := total_angle / count if is_equal_approx(absf(total_angle), TAU) else total_angle / (count - 1)
	for i in range(1, count):
		for s in shapes:
			out.append_array(rotate(s, center, step * i))
	return out


static func offset(s: Dictionary, dist: float, side_point: Vector2) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	match s.get("type", ""):
		"line":
			var a: Vector2 = s["a"]
			var b: Vector2 = s["b"]
			var d := b - a
			if d.length_squared() < EPS * EPS:
				return out
			var n := d.orthogonal().normalized()
			if (side_point - a).dot(n) < 0.0:
				n = -n
			var l := s.duplicate(true)
			l["a"] = a + n * dist
			l["b"] = b + n * dist
			out.append(l)
		"circle", "arc":
			var c: Vector2 = s["center"]
			var r: float = s["radius"]
			var nr := r + dist if side_point.distance_to(c) > r else r - dist
			if nr <= 0.0:
				return out
			var o := s.duplicate(true)
			o["radius"] = nr
			out.append(o)
		"spline":
			var np := Geo.SplineLib.offset_fit(PackedVector2Array(s["pts"]), dist, side_point)
			if np.size() >= 2:
				var so := s.duplicate(true)
				so["pts"] = Array(np)
				out.append(so)
		"box":
			var a: Vector2 = s["a"]
			var b: Vector2 = s["b"]
			var lo := Vector2(minf(a.x, b.x), minf(a.y, b.y))
			var hi := Vector2(maxf(a.x, b.x), maxf(a.y, b.y))
			var inside := side_point.x > lo.x and side_point.x < hi.x and side_point.y > lo.y and side_point.y < hi.y
			var g := -dist if inside else dist
			var nlo := lo - Vector2(g, g)
			var nhi := hi + Vector2(g, g)
			if nhi.x - nlo.x <= 0.0 or nhi.y - nlo.y <= 0.0:
				return out
			var bx := s.duplicate(true)
			bx["a"] = nlo
			bx["b"] = nhi
			out.append(bx)
	return out


## Copies of `shapes` spaced evenly along `path` (line, arc, circle, spline, box). The base point
## (usually the selection's center) lands on each path point; with `align` the copies turn with the
## path tangent (relative to its start). Open paths put the first copy at the start and the last at
## the end; closed ones spread `count` copies around.
static func path_array(shapes: Array[Dictionary], base: Vector2, path_shape: Dictionary, count: int, align := true) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var pts := Geo.shape_points(path_shape)
	if count < 1 or pts.size() < 2 or shapes.is_empty():
		return out
	var total := 0.0
	for i in pts.size() - 1:
		total += pts[i].distance_to(pts[i + 1])
	if total < 1e-9:
		return out
	var closed: bool = path_shape.get("type", "") in ["circle", "box"]
	var steps := count if closed else count - 1
	var ang0 := 0.0
	for k in count:
		var dist := total * (float(k) / steps if steps > 0 else 0.0)
		var at := _along(pts, dist)
		if k == 0:
			ang0 = at[1]
		var rot: float = at[1] - ang0 if align else 0.0
		for s in shapes:
			var cs: Array[Dictionary] = [s.duplicate(true)]
			if absf(rot) > 1e-12:
				cs = rotate(s, base, rot)
			for c in cs:
				out.append_array(_translate(c, at[0] - base))
	return out


## [point, tangent angle] at arc length `dist` along polyline `pts`.
static func _along(pts: PackedVector2Array, dist: float) -> Array:
	var left := dist
	for i in pts.size() - 1:
		var seg := pts[i].distance_to(pts[i + 1])
		if seg < 1e-12:
			continue
		if left <= seg + 1e-9 or i == pts.size() - 2:
			var t := clampf(left / seg, 0.0, 1.0)
			return [pts[i].lerp(pts[i + 1], t), (pts[i + 1] - pts[i]).angle()]
		left -= seg
	return [pts[pts.size() - 1], 0.0]
