class_name CutSafety
extends RefCounted
## Cut safety checker: flags pieces that are hard or risky to cut by hand.
## analyze(pieces) -> [{piece, kind, severity, pos, value, tip}] (pos in inches).
## kinds: tight_curve, sharp_corner, thin_neck, long_thin, tiny, weak_joint.

const SEV_INFO := "info"
const SEV_WARN := "warn"
const SEV_DANGER := "danger"
const RANK := {"info": 0, "warn": 1, "danger": 2}

const CURVE_WARN_R := 0.5  ## inside curve radius (in) below which a hand cut is risky
const CURVE_DANGER_R := 0.25
const CORNER_TURN := deg_to_rad(20.0)  ## reflex turn beyond which a vertex is a notch (interior angle > 200 deg)
const NECK_WARN := 0.25  ## narrowest section width (in)
const NECK_DANGER := 0.125
const LONG_ASPECT := 6.0
const TINY_WARN := 0.5  ## sq in
const TINY_DANGER := 0.1
const JOINT_PIECES := 4  ## more than this many pieces meeting at a vertex is a weak joint
const NECK_ARC_GAP := 0.6  ## edges closer than this along the outline are not "opposite" sides
const MAX_NECK_SAMPLES := 40


static func analyze(pieces: Array) -> Array:
	var out: Array = []
	var joints := {}
	for i in pieces.size():
		var poly: PackedVector2Array = pieces[i].poly
		if poly.size() < 3:
			continue
		var area := absf(float(pieces[i].get("outer_area", pieces[i].get("area", 0.0))))
		if area <= 0.0:
			area = _area(poly)
		_tiny(out, i, poly, pieces[i], area)
		_concave(out, i, poly)
		_neck(out, i, poly)
		_aspect(out, i, poly)
		for v in poly:
			var key := Vector2i(roundi(v.x * 500.0), roundi(v.y * 500.0))
			if not joints.has(key):
				joints[key] = {"p": v, "n": [i]}
			elif not (i in joints[key].n):
				joints[key].n.append(i)
	for key in joints:
		var j: Dictionary = joints[key]
		if j.n.size() > JOINT_PIECES:
			out.append(_issue(j.n[0], "weak_joint", SEV_INFO, j.p, float(j.n.size()),
				"%d pieces meet at this point. The lead joint is weak here; shift a line so fewer meet." % j.n.size()))
	return out


static func for_piece(issues: Array, piece: int) -> Array:
	return issues.filter(func(x: Dictionary) -> bool: return x.piece == piece)


## Highest severity among issues ("" when none).
static func worst(issues: Array) -> String:
	var best := -1
	for x in issues:
		best = maxi(best, RANK[x.severity])
	return "" if best < 0 else ["info", "warn", "danger"][best]


## 0 (easy) .. 1 (very risky) for one piece, for scaling Artisan difficulty later.
static func risk(issues: Array, piece: int) -> float:
	var r := 0.0
	for x in issues:
		if x.piece == piece:
			r += [0.05, 0.25, 0.5][RANK[x.severity]]
	return minf(r, 1.0)


static func _issue(piece: int, kind: String, sev: String, pos: Vector2, value: float, tip: String) -> Dictionary:
	return {"piece": piece, "kind": kind, "severity": sev, "pos": pos, "value": value, "tip": tip}


static func _area(poly: PackedVector2Array) -> float:
	var a := 0.0
	for i in poly.size():
		a += poly[i].cross(poly[(i + 1) % poly.size()])
	return absf(a) * 0.5


static func _tiny(out: Array, i: int, poly: PackedVector2Array, pc: Dictionary, area: float) -> void:
	if area >= TINY_WARN:
		return
	var c: Vector2 = pc.get("centroid", poly[0])
	out.append(_issue(i, "tiny", SEV_DANGER if area < TINY_DANGER else SEV_WARN, c, area,
		"Tiny piece (%.2f sq in): hard to grind and foil. Merge it with a neighbour if the design allows." % area))


static func _concave(out: Array, i: int, poly: PackedVector2Array) -> void:
	var n := poly.size()
	var sgn := 1.0 if _signed(poly) >= 0.0 else -1.0
	var turn := PackedFloat32Array()
	var span := PackedFloat32Array()
	turn.resize(n)
	span.resize(n)
	for k in n:
		var a := poly[(k + n - 1) % n]
		var b := poly[k]
		var c := poly[(k + 1) % n]
		var d1 := b - a
		var d2 := c - b
		var l1 := d1.length()
		var l2 := d2.length()
		span[k] = (l1 + l2) * 0.5
		if l1 < 1e-6 or l2 < 1e-6:
			continue
		# Signed turn; negative (given orientation) = reflex vertex = inside corner.
		var t := atan2(d1.cross(d2), d1.dot(d2)) * sgn
		turn[k] = -t if t < -1e-3 else 0.0  # concave amount, radians
	# Group consecutive concave vertices that are curve-like (turn under the notch limit).
	var start := 0
	while start < n and turn[start] > 0.0 and turn[start] <= CORNER_TURN:
		start += 1  # begin scanning at a vertex that is not mid-run
	var k0 := start
	var visited := 0
	var run: Array[int] = []
	while visited < n:
		var k := (k0 + visited) % n
		var t := turn[k]
		if t > CORNER_TURN:
			_flush(out, i, poly, turn, span, run)
			run = []
			var tipc := "Sharp inside corner (%d deg): nearly impossible to break out cleanly. Add a line or split the piece here." % roundi(rad_to_deg(t) + 180.0)
			out.append(_issue(i, "sharp_corner", SEV_DANGER, poly[k], rad_to_deg(t) + 180.0, tipc))
		elif t > 0.0:
			run.append(k)
		else:
			_flush(out, i, poly, turn, span, run)
			run = []
		visited += 1
	_flush(out, i, poly, turn, span, run)


static func _flush(out: Array, i: int, poly: PackedVector2Array, turn: PackedFloat32Array, span: PackedFloat32Array, run: Array[int]) -> void:
	if run.is_empty():
		return
	var tt := 0.0
	var ll := 0.0
	for k in run:
		tt += turn[k]
		ll += span[k]
	if tt < deg_to_rad(8.0):
		return  # a barely bent edge is not a curve
	var r := ll / tt
	if r >= CURVE_WARN_R:
		return
	var sev := SEV_DANGER if r < CURVE_DANGER_R else SEV_WARN
	var tip := "Tight inside curve (radius %.2f in). Make relief cuts and nibble it out in steps, or split the piece with a lead line." % r
	out.append(_issue(i, "tight_curve", sev, poly[run[run.size() / 2]], r, tip))


static func _signed(poly: PackedVector2Array) -> float:
	var a := 0.0
	for k in poly.size():
		a += poly[k].cross(poly[(k + 1) % poly.size()])
	return a


## Narrowest section: sample the outline, find the nearest far-along-the-outline edge.
static func _neck(out: Array, i: int, poly: PackedVector2Array) -> void:
	var n := poly.size()
	var cum := PackedFloat32Array()
	cum.resize(n + 1)
	for k in n:
		cum[k + 1] = cum[k] + poly[k].distance_to(poly[(k + 1) % n])
	var perim := cum[n]
	if perim < 1e-6:
		return
	var step := maxf(0.1, perim / MAX_NECK_SAMPLES)
	var best := INF
	var at := Vector2.ZERO
	var s := 0.0
	var e := 0
	while s < perim:
		while e < n - 1 and cum[e + 1] <= s:
			e += 1
		var seg := cum[e + 1] - cum[e]
		var p := poly[e].lerp(poly[(e + 1) % n], (s - cum[e]) / seg if seg > 1e-9 else 0.0)
		for k in n:
			# Along-outline gap between this sample and the edge (nearest edge end).
			var g1 := absf(s - cum[k])
			var g2 := absf(s - cum[k + 1])
			var g := minf(minf(g1, perim - g1), minf(g2, perim - g2))
			if g < NECK_ARC_GAP or (s >= cum[k] and s <= cum[k + 1]):
				continue
			var a := poly[k]
			var b := poly[(k + 1) % n]
			if minf(a.x, b.x) - NECK_WARN > p.x or maxf(a.x, b.x) + NECK_WARN < p.x or minf(a.y, b.y) - NECK_WARN > p.y or maxf(a.y, b.y) + NECK_WARN < p.y:
				continue
			var q := Geometry2D.get_closest_point_to_segment(p, a, b)
			var d := p.distance_to(q)
			if d < best:
				var mid := (p + q) * 0.5
				if Geometry2D.is_point_in_polygon(mid, poly):  # inside = a neck, outside = a narrow slot
					best = d
					at = mid
		s += step
	if best < NECK_WARN:
		out.append(_issue(i, "thin_neck", SEV_DANGER if best < NECK_DANGER else SEV_WARN, at, best,
			"Thin section (%.2f in wide): it will snap while cutting or grinding. Widen it or add a line to split the piece." % best))


## Long thin pieces by the tightest rotated bounding box.
static func _aspect(out: Array, i: int, poly: PackedVector2Array) -> void:
	var best_area := INF
	var ext := Vector2.ONE
	for d in 12:
		var ang := PI * d / 12.0
		var ax := Vector2.from_angle(ang)
		var ay := Vector2(-ax.y, ax.x)
		var lo := Vector2(INF, INF)
		var hi := Vector2(-INF, -INF)
		for v in poly:
			var u := Vector2(v.dot(ax), v.dot(ay))
			lo = lo.min(u)
			hi = hi.max(u)
		var sz := hi - lo
		if sz.x * sz.y < best_area:
			best_area = sz.x * sz.y
			ext = sz
	var short := minf(ext.x, ext.y)
	var long_ := maxf(ext.x, ext.y)
	if short < 1e-4 or long_ / short <= LONG_ASPECT:
		return
	var c := Vector2.ZERO
	for v in poly:
		c += v
	out.append(_issue(i, "long_thin", SEV_WARN, c / poly.size(), long_ / short,
		"Long thin piece (%.0f:1). Glass runs tend to break along its length; consider a wider shape or cutting it with the grain." % (long_ / short)))
