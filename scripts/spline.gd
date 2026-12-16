extends RefCounted
## Centripetal Catmull-Rom splines through fit points (inches, Y up). Static, pure.

const STEPS := 24  ## samples per span


## Sampled curve through `fit`. Passes exactly through every fit point.
static func sample(fit: PackedVector2Array, steps: int = STEPS) -> PackedVector2Array:
	var out := PackedVector2Array()
	var n := fit.size()
	if n == 0:
		return out
	if n == 1:
		out.append(fit[0])
		return out
	if n == 2:
		out.append_array(fit)
		return out
	for i in n - 1:
		var p1 := fit[i]
		var p2 := fit[i + 1]
		var p0 := fit[i - 1] if i > 0 else p1 * 2.0 - p2
		var p3 := fit[i + 2] if i + 2 < n else p2 * 2.0 - p1
		var t0 := 0.0
		var t1 := t0 + _dt(p0, p1)
		var t2 := t1 + _dt(p1, p2)
		var t3 := t2 + _dt(p2, p3)
		for k in steps:
			var t := lerpf(t1, t2, float(k) / steps)
			var a1 := p0 * ((t1 - t) / (t1 - t0)) + p1 * ((t - t0) / (t1 - t0))
			var a2 := p1 * ((t2 - t) / (t2 - t1)) + p2 * ((t - t1) / (t2 - t1))
			var a3 := p2 * ((t3 - t) / (t3 - t2)) + p3 * ((t - t2) / (t3 - t2))
			var b1 := a1 * ((t2 - t) / (t2 - t0)) + a2 * ((t - t0) / (t2 - t0))
			var b2 := a2 * ((t3 - t) / (t3 - t1)) + a3 * ((t - t1) / (t3 - t1))
			out.append(b1 * ((t2 - t) / (t2 - t1)) + b2 * ((t - t1) / (t2 - t1)))
	out.append(fit[n - 1])
	return out


static func _dt(a: Vector2, b: Vector2) -> float:
	return maxf(sqrt(a.distance_to(b)), 1e-4)


## Arc-length position of the point on polyline `poly` nearest to p.
static func param(poly: PackedVector2Array, p: Vector2) -> float:
	var best := INF
	var best_s := 0.0
	var run := 0.0
	for i in poly.size() - 1:
		var a := poly[i]
		var ab := poly[i + 1] - a
		var l2 := ab.length_squared()
		var t := clampf((p - a).dot(ab) / l2, 0.0, 1.0) if l2 > 0.0 else 0.0
		var d := p.distance_to(a + ab * t)
		if d < best:
			best = d
			best_s = run + sqrt(l2) * t
		run += sqrt(l2)
	return best_s


static func length(poly: PackedVector2Array) -> float:
	var l := 0.0
	for i in poly.size() - 1:
		l += poly[i].distance_to(poly[i + 1])
	return l


## Sub-polyline between arc-length positions s0..s1.
static func slice(poly: PackedVector2Array, s0: float, s1: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	var run := 0.0
	for i in poly.size() - 1:
		var a := poly[i]
		var b := poly[i + 1]
		var l := a.distance_to(b)
		var e := run + l
		if e > s0 and run < s1 and l > 0.0:
			var ta := clampf((s0 - run) / l, 0.0, 1.0)
			var tb := clampf((s1 - run) / l, 0.0, 1.0)
			var pa := a.lerp(b, ta)
			if out.is_empty():
				out.append(pa)
			out.append(a.lerp(b, tb))
		run = e
	return out


## Cuts a polyline at the given points; returns the pieces (polylines) in order.
static func cut(poly: PackedVector2Array, pts: PackedVector2Array, min_len := 1e-4) -> Array[PackedVector2Array]:
	var total := length(poly)
	var ss: Array[float] = []
	for p in pts:
		var s := param(poly, p)
		if s > min_len and s < total - min_len:
			ss.append(s)
	ss.sort()
	var marks: Array[float] = [0.0]
	for s in ss:
		if s - marks[marks.size() - 1] >= min_len:
			marks.append(s)
	marks.append(total)
	var out: Array[PackedVector2Array] = []
	for i in marks.size() - 1:
		var pc := slice(poly, marks[i], marks[i + 1])
		if pc.size() >= 2:
			out.append(pc)
	return out


## Fit points moved sideways by `dist` along local normals; `side` is a point on the wanted side.
static func offset_fit(fit: PackedVector2Array, dist: float, side: Vector2) -> PackedVector2Array:
	var out := PackedVector2Array()
	var n := fit.size()
	if n < 2:
		return out
	var poly := sample(fit)
	var sgn := 1.0
	# Which side of the curve is `side` on (at the nearest sample)?
	var best := INF
	for i in poly.size() - 1:
		var d := Geo.dist_point_segment(side, poly[i], poly[i + 1])
		if d < best:
			best = d
			sgn = signf((poly[i + 1] - poly[i]).cross(side - poly[i]))
	if sgn == 0.0:
		sgn = 1.0
	for i in n:
		var prev := fit[maxi(i - 1, 0)]
		var next := fit[mini(i + 1, n - 1)]
		var tan := (next - prev).normalized()
		out.append(fit[i] + Vector2(-tan.y, tan.x) * sgn * dist)
	return out
