extends RefCounted
## Trim / extend / split helpers for shapes (inches, Y up). All static.

const MIN_LEN := 1e-4
const T_EPS := 1e-9


static func box_to_lines(s: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var p := Geo.shape_points(s)
	for i in 4:
		var ln := {"type": "line", "a": p[i], "b": p[i + 1]}
		_keep_layer(ln, s)
		out.append(ln)
	return out


static func _keep_layer(dst: Dictionary, src: Dictionary) -> Dictionary:
	if src.has("layer"):
		dst["layer"] = src["layer"]
	return dst


## Parameter of point p on shape s: line/arc in 0..1, circle as an angle in 0..TAU.
static func _param(s: Dictionary, p: Vector2) -> float:
	match s.get("type", ""):
		"line":
			var a: Vector2 = s.a
			var ab: Vector2 = s.b - a
			return (p - a).dot(ab) / maxf(ab.length_squared(), 1e-12)
		"arc":
			var c: Vector2 = s.center
			var st: float = s.start
			var sw: float = s.sweep
			var ang := (p - c).angle()
			var off := wrapf(ang - st, 0.0, TAU) if sw >= 0.0 else wrapf(st - ang, 0.0, TAU)
			var full: float = absf(sw)
			if off > full + (TAU - full) * 0.5:
				off = 0.0 if sw >= 0.0 else 0.0
			return off / full
		"circle":
			var c2: Vector2 = s.center
			return wrapf((p - c2).angle(), 0.0, TAU)
	return 0.0


static func _length(s: Dictionary, t0: float, t1: float) -> float:
	match s.get("type", ""):
		"line":
			var a: Vector2 = s.a
			var b: Vector2 = s.b
			return a.distance_to(b) * (t1 - t0)
		"arc":
			var r: float = s.radius
			var sw: float = s.sweep
			return r * absf(sw) * (t1 - t0)
		"circle":
			var r2: float = s.radius
			return r2 * (t1 - t0)
	return 0.0


static func _piece(s: Dictionary, t0: float, t1: float) -> Dictionary:
	match s.get("type", ""):
		"line":
			var a: Vector2 = s.a
			var ab: Vector2 = s.b - a
			return _keep_layer({"type": "line", "a": a + ab * t0, "b": a + ab * t1}, s)
		"arc":
			var st: float = s.start
			var sw: float = s.sweep
			return _keep_layer({"type": "arc", "center": s.center, "radius": s.radius,
				"start": st + sw * t0, "sweep": sw * (t1 - t0)}, s)
		"circle":
			return _keep_layer({"type": "arc", "center": s.center, "radius": s.radius,
				"start": t0, "sweep": t1 - t0}, s)
	return s


## Sorted, deduplicated cut parameters. Line/arc: only strictly interior ones.
static func _clean_ts(s: Dictionary, ts: Array) -> Array[float]:
	var out: Array[float] = []
	ts.sort()
	var is_circle: bool = s.get("type", "") == "circle"
	var unit: float = TAU if is_circle else 1.0
	for t in ts:
		var tt: float = t
		if is_circle:
			tt = wrapf(tt, 0.0, TAU)
		elif _length(s, 0.0, tt) < MIN_LEN or _length(s, tt, 1.0) < MIN_LEN:
			continue
		if not out.is_empty() and _length(s, out[out.size() - 1], tt) < MIN_LEN:
			continue
		out.append(tt)
	if is_circle and out.size() > 1 and _length(s, out[0], out[out.size() - 1] - unit) > -MIN_LEN:
		out.remove_at(out.size() - 1)
	return out


## Pieces as [t0, t1] pairs for a shape cut at sorted params `ts`.
static func _spans(s: Dictionary, ts: Array[float]) -> Array:
	var spans := []
	if s.get("type", "") == "circle":
		for i in ts.size():
			var t1: float = ts[(i + 1) % ts.size()]
			if i == ts.size() - 1:
				t1 += TAU
			spans.append([ts[i], t1])
	else:
		var prev := 0.0
		for t in ts:
			spans.append([prev, t])
			prev = t
		spans.append([prev, 1.0])
	return spans


static func _split_one(s: Dictionary, pts: PackedVector2Array) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var raw := []
	for p in pts:
		raw.append(_param(s, p))
	var ts := _clean_ts(s, raw)
	if ts.size() < (2 if s.get("type", "") == "circle" else 1):
		out.append(s)
		return out
	for sp in _spans(s, ts):
		if _length(s, sp[0], sp[1]) >= MIN_LEN:
			out.append(_piece(s, sp[0], sp[1]))
	return out


static func _spline_pieces(s: Dictionary, cuts: PackedVector2Array) -> Array[PackedVector2Array]:
	return Geo.SplineLib.cut(Geo.shape_points(s), cuts)


static func _spline_shape(s: Dictionary, poly: PackedVector2Array) -> Dictionary:
	var o := s.duplicate(true)
	o["pts"] = Array(poly)
	return o


static func split_at(s: Dictionary, pts: PackedVector2Array) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if s.get("type", "") == "spline":
		for pc in _spline_pieces(s, pts):
			out.append(_spline_shape(s, pc))
		if out.is_empty():
			out.append(s)
		return out
	if s.get("type", "") == "box":
		for side in box_to_lines(s):
			var mine := PackedVector2Array()
			for p in pts:
				if Geo.dist_point_segment(p, side.a, side.b) < 1e-5:
					mine.append(p)
			out.append_array(_split_one(side, mine))
		return out
	return _split_one(s, pts)


static func _cut_points(s: Dictionary, cutters: Array[Dictionary]) -> PackedVector2Array:
	var pts := PackedVector2Array()
	var mine: Array[Dictionary] = Geo.primitives(s)
	if mine.is_empty():
		return pts
	for o in cutters:
		for q in Geo.primitives(o):
			pts.append_array(Geo.intersect_prims(mine[0], q))
	return pts


## Trims a line, arc or circle against cutters; returns replacement pieces.
static func _trim_simple(s: Dictionary, cutters: Array[Dictionary], click: Vector2) -> Array[Dictionary]:
	var unchanged: Array[Dictionary] = [s]
	if s.get("type", "") == "spline":
		var cuts := PackedVector2Array()
		for p in Geo.primitives(s):
			for o in cutters:
				for q in Geo.primitives(o):
					cuts.append_array(Geo.intersect_prims(p, q))
		var parts := _spline_pieces(s, cuts)
		if parts.size() < 2:
			return unchanged
		var poly := Geo.shape_points(s)
		var sc := Geo.SplineLib.param(poly, click)
		var hit := parts.size() - 1
		var run := 0.0
		for k in parts.size():
			run += Geo.SplineLib.length(parts[k])
			if sc <= run + 1e-9:
				hit = k
				break
		var res: Array[Dictionary] = []
		for k in parts.size():
			if k != hit:
				res.append(_spline_shape(s, parts[k]))
		return res
	var raw := []
	for p in _cut_points(s, cutters):
		raw.append(_param(s, p))
	var ts := _clean_ts(s, raw)
	var is_circle: bool = s.get("type", "") == "circle"
	if ts.size() < (2 if is_circle else 1):
		return unchanged
	var spans := _spans(s, ts)
	var tc := _param(s, click)
	var hit := -1
	if is_circle:
		for i in spans.size():
			var t0: float = spans[i][0]
			var tcc := tc
			if tcc < t0:
				tcc += TAU
			if tcc >= t0 and tcc <= spans[i][1]:
				hit = i
				break
	else:
		tc = clampf(tc, 0.0, 1.0)
		for i in spans.size():
			if tc >= spans[i][0] and tc <= spans[i][1]:
				hit = i
				break
	if hit < 0:
		return unchanged
	var out: Array[Dictionary] = []
	for i in spans.size():
		if i != hit and _length(s, spans[i][0], spans[i][1]) >= MIN_LEN:
			out.append(_piece(s, spans[i][0], spans[i][1]))
	return out


static func trim(shapes: Array[Dictionary], index: int, click: Vector2, hidden: Dictionary = {}) -> Array[Dictionary]:
	var s: Dictionary = shapes[index]
	var cutters: Array[Dictionary] = []
	for i in shapes.size():
		if i != index and not hidden.has(i):
			cutters.append(shapes[i])
	if s.get("type", "") == "box":
		var sides := box_to_lines(s)
		var best := 0
		var best_d := INF
		for i in 4:
			var d := Geo.dist_point_segment(click, sides[i].a, sides[i].b)
			if d < best_d:
				best_d = d
				best = i
		var cut2: Array[Dictionary] = cutters.duplicate()
		for i in 4:
			if i != best:
				cut2.append(sides[i])
		var res := _trim_simple(sides[best], cut2, click)
		if res.size() == 1 and res[0] == sides[best]:
			return [s]
		var out: Array[Dictionary] = []
		for i in 4:
			if i != best:
				out.append(sides[i])
		out.append_array(res)
		return out
	return _trim_simple(s, cutters, click)


static func extend(shapes: Array[Dictionary], index: int, click: Vector2, hidden: Dictionary = {}) -> Dictionary:
	var s: Dictionary = shapes[index]
	if s.get("type", "") != "line":
		return s
	var a: Vector2 = s.a
	var b: Vector2 = s.b
	var use_b := click.distance_to(b) <= click.distance_to(a)
	var from: Vector2 = b if use_b else a
	var other: Vector2 = a if use_b else b
	var dir := (from - other).normalized()
	if dir == Vector2.ZERO:
		return s
	var ray := {"seg": true, "a": from, "b": from + dir * 1e5}
	var best_d := INF
	var best_p := from
	for i in shapes.size():
		if i == index or hidden.has(i):
			continue
		for q in Geo.primitives(shapes[i]):
			for h in Geo.intersect_prims(ray, q):
				var d := (h - from).dot(dir)
				if d > 1e-6 and d < best_d:
					best_d = d
					best_p = h
	if best_d == INF:
		return s
	var out := s.duplicate(true)
	out["b" if use_b else "a"] = best_p
	return out
