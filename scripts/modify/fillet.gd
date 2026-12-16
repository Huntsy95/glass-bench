extends RefCounted
## Fillet (AutoCAD F) for two lines or two sides of a box. Static, pure (inches, Y up).
## Line + arc fillets are not supported.

const EPS := 1e-9


## Fillet of two lines. Each click picks the side of the corner that is kept.
## Returns {"ok", "a": line, "b": line, "arc": Dictionary (empty when r = 0), "msg"}.
static func fillet_lines(l1: Dictionary, l2: Dictionary, radius: float, c1: Vector2, c2: Vector2, chamfer := false) -> Dictionary:
	var a1: Vector2 = l1.a
	var b1: Vector2 = l1.b
	var a2: Vector2 = l2.a
	var b2: Vector2 = l2.b
	var d1 := b1 - a1
	var d2 := b2 - a2
	var den := d1.cross(d2)
	if absf(den) < 1e-9 * maxf(d1.length() * d2.length(), EPS):
		return {"ok": false, "msg": "Fillet: the lines are parallel."}
	var t := (a2 - a1).cross(d2) / den
	var corner := a1 + d1 * t
	var u1 := d1.normalized()
	var u2 := d2.normalized()
	# Direction from the corner toward the kept part of each line.
	var k1 := u1 if (c1 - corner).dot(u1) >= 0.0 else -u1
	var k2 := u2 if (c2 - corner).dot(u2) >= 0.0 else -u2
	var theta := acos(clampf(k1.dot(k2), -1.0, 1.0))
	if theta < 1e-6 or theta > PI - 1e-6:
		return {"ok": false, "msg": "Fillet: the lines do not form a corner."}
	var tan_len := 0.0 if radius <= 0.0 else (radius if chamfer else radius / tan(theta * 0.5))
	var t1 := corner + k1 * tan_len
	var t2 := corner + k2 * tan_len
	var n1 := _trimmed(l1, corner, k1, t1)
	var n2 := _trimmed(l2, corner, k2, t2)
	if n1.is_empty() or n2.is_empty():
		return {"ok": false, "msg": "Fillet: the radius is too large for these lines."}
	var arc := {}
	if radius > 0.0 and chamfer:
		arc = {"type": "line", "a": t1, "b": t2}
	elif radius > 0.0:
		var center := corner + (k1 + k2).normalized() * (radius / sin(theta * 0.5))
		var st := (t1 - center).angle()
		var en := (t2 - center).angle()
		arc = {"type": "arc", "center": center, "radius": radius, "start": st, "sweep": wrapf(en - st, -PI, PI)}
	return {"ok": true, "a": n1, "b": n2, "arc": arc, "msg": ""}


## The line cut back (or extended) to `tp`, keeping the end on the `keep` side of `corner`.
static func _trimmed(l: Dictionary, corner: Vector2, keep: Vector2, tp: Vector2) -> Dictionary:
	var pa: Vector2 = l.a
	var pb: Vector2 = l.b
	var sa := (pa - corner).dot(keep)
	var sb := (pb - corner).dot(keep)
	var far := pa if sa >= sb else pb
	if (far - corner).dot(keep) < (tp - corner).dot(keep) + 1e-6 and tp.distance_to(corner) > 1e-9:
		return {}  # the kept part is shorter than the tangent distance
	var out := l.duplicate(true)
	if sa >= sb:
		out["a"] = far
		out["b"] = tp
	else:
		out["a"] = tp
		out["b"] = far
	if far.distance_to(tp) < 1e-6:
		return {}
	return out


## Line standing in for shape `s` at click `c`: a line itself, or the nearest side of a box.
static func line_for(s: Dictionary, c: Vector2) -> Dictionary:
	match s.get("type", ""):
		"line":
			return s
		"box":
			var p := Geo.shape_points(s)
			var best := {}
			var best_d := INF
			for i in 4:
				var d := Geo.dist_point_segment(c, p[i], p[i + 1])
				if d < best_d:
					best_d = d
					best = {"type": "line", "a": p[i], "b": p[i + 1], "side": i}
			return best
	return {}


## Plans a fillet between shapes i and j at clicks ci / cj. Boxes are exploded into lines.
## Returns {"ok", "remove": [indices], "add": [shapes], "msg"}; nothing is mutated.
static func plan(shapes: Array[Dictionary], i: int, ci: Vector2, j: int, cj: Vector2, radius: float, chamfer := false) -> Dictionary:
	var fail := {"ok": false, "remove": [], "add": [], "msg": "Fillet: pick two lines or box sides."}
	if i < 0 or j < 0 or i >= shapes.size() or j >= shapes.size():
		return fail
	var s1: Dictionary = shapes[i]
	var s2: Dictionary = shapes[j]
	var l1 := line_for(s1, ci)
	var l2 := line_for(s2, cj)
	if l1.is_empty() or l2.is_empty():
		return fail
	if i == j:
		if s1.get("type", "") != "box" or l1.side == l2.side:
			return {"ok": false, "remove": [], "add": [], "msg": "Fillet: pick two different sides."}
	var res := fillet_lines(l1, l2, radius, ci, cj, chamfer)
	if not res.ok:
		return {"ok": false, "remove": [], "add": [], "msg": res.msg}
	var add: Array[Dictionary] = []
	var remove: Array = [i] if i == j else [i, j]
	# Untouched sides of exploded boxes stay as lines.
	var exploded := {}
	for e in [[i, s1, l1, res.a], [j, s2, l2, res.b]]:
		var idx: int = e[0]
		var src: Dictionary = e[1]
		var changed: Dictionary = e[3].duplicate(true)
		changed.erase("side")
		if src.get("type", "") == "box" and not exploded.has(idx):
			exploded[idx] = true
			var used := [l1.side if i == idx else -1, l2.side if j == idx else -1]
			var p := Geo.shape_points(src)
			for k in 4:
				if k not in used:
					add.append(_with_layer({"type": "line", "a": p[k], "b": p[k + 1]}, src))
		add.append(_with_layer(changed, src))
	if not res.arc.is_empty():
		add.append(_with_layer(res.arc, s1))
	return {"ok": true, "remove": remove, "add": add, "msg": ""}


static func _with_layer(s: Dictionary, src: Dictionary) -> Dictionary:
	if src.has("layer"):
		s["layer"] = src["layer"]
	return s
