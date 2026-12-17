class_name BreakOut
## Break-out cuts on the bench (Layout + Cut tab). After a piece is scored and snapped along its
## pattern line it is still locked in the sheet: you free it with straight sacrificial breaks
## that run all the way across the piece of glass you click in (glass only breaks edge to edge).
## A sheet is tracked as fragments (simple polygons, inches, sheet frame). A scored piece is free
## once the fragment around it is no bigger than the piece's convex hull (plus a little slack),
## so a circle needs a ring of tangent breaks and a square in a corner needs two.

const FREE_SLACK := 0.12  ## inches of waste a free piece may still carry around its hull
const FREE_AREA := 0.05  ## sq in of leftover outside that slack still counts as free
const FAR := 1000.0
const PIECE_TOL := 0.03  ## a break may graze a piece edge by this much


## The two halves of `frag` on either side of the infinite line through a and b. Empty halves
## (the line misses the fragment) are dropped, so a miss returns [frag].
static func split(frag: PackedVector2Array, a: Vector2, b: Vector2) -> Array:
	var d := (b - a).normalized()
	if d == Vector2.ZERO:
		return [frag]
	var n := d.orthogonal()
	var p0 := a - d * FAR
	var p1 := a + d * FAR
	var out: Array = []
	for s in [1.0, -1.0]:
		var half := PackedVector2Array([p0, p1, p1 + n * FAR * s, p0 + n * FAR * s])
		for q in Geometry2D.intersect_polygons(frag, half):
			if absf(area(q)) > 1e-4:
				out.append(q)
	return out if not out.is_empty() else [frag]


## The stretch of the infinite line through a, b that lies inside `frag` (where it breaks).
static func chords(frag: PackedVector2Array, a: Vector2, b: Vector2) -> Array:
	var d := (b - a).normalized()
	if d == Vector2.ZERO:
		return []
	return Geometry2D.intersect_polyline_with_polygon(PackedVector2Array([a - d * FAR, a + d * FAR]), frag)


## True when breaking `frag` along a-b would run through the inside of `piece`.
static func hits_piece(frag: PackedVector2Array, a: Vector2, b: Vector2, piece: PackedVector2Array) -> bool:
	var inner := Geometry2D.offset_polygon(piece, -PIECE_TOL)
	if inner.is_empty():
		return false
	for c in chords(frag, a, b):
		for q in inner:
			if not Geometry2D.intersect_polyline_with_polygon(c, q).is_empty():
				return true
	return false


static func fragment_at(frags: Array, p: Vector2) -> int:
	for i in frags.size():
		if Geometry2D.is_point_in_polygon(p, frags[i]):
			return i
	return -1


## Is `piece` free inside `frag`? Either the fragment is hardly bigger than the piece's convex
## hull, or every leftover chunk around the piece can snap off along the score: it does not wrap
## round the piece (seen from the piece's middle it spans at most FREE_SPAN degrees) and the score
## it leaves along has no sharp inside corner (glass will not break round one). So a circle needs
## breaks along both sides, and a square in a corner needs a break along an inner side.
const FREE_SPAN := 190.0
const SHARP_DEG := 200.0  ## a chunk corner this far past straight, on the score, locks it


static func is_free(frag: PackedVector2Array, piece: PackedVector2Array) -> bool:
	var hull := Geometry2D.convex_hull(piece)
	var grown := Geometry2D.offset_polygon(hull, FREE_SLACK)
	if grown.is_empty():
		return false
	var left := 0.0
	for q in Geometry2D.clip_polygons(frag, grown[0]):
		left += absf(area(q))
	if left <= FREE_AREA:
		return true
	var cut := Geometry2D.offset_polygon(piece, FREE_SLACK, Geometry2D.JOIN_MITER)  # slivers thinner than this snap off
	if cut.is_empty():
		return false
	var parts := Geometry2D.clip_polygons(frag, cut[0])
	var biggest := 0
	for i in parts.size():
		if absf(area(parts[i])) > absf(area(parts[biggest])):
			biggest = i
	var c := GlassAssign.interior_point(piece)
	for q in parts:
		if signf(area(q)) != signf(area(parts[biggest])):
			return false  # a hole: the leftover still rings the piece
		if absf(area(q)) > FREE_AREA and (span_deg(q, c) > FREE_SPAN or _sharp_on(q, cut[0])):
			return false
	return true


## Does chunk `q` have a sharp inside corner where it meets the scored piece (`edge`)?
static func _sharp_on(q: PackedVector2Array, edge: PackedVector2Array) -> bool:
	var s := signf(area(q))
	for i in q.size():
		var p0 := q[(i - 1 + q.size()) % q.size()]
		var p1 := q[i]
		var p2 := q[(i + 1) % q.size()]
		if p0.distance_to(p1) < 0.02 or p1.distance_to(p2) < 0.02:
			continue  # clipping crumbs, not a real corner
		var turn := rad_to_deg((p1 - p0).angle_to(p2 - p1))  # + = left turn
		var interior := 180.0 - turn * s  # degrees inside the chunk at p1
		if interior > SHARP_DEG and _near(edge, p1, 0.02):
			return true
	return false


static func _near(poly: PackedVector2Array, p: Vector2, d: float) -> bool:
	for i in poly.size():
		if Geometry2D.get_closest_point_to_segment(p, poly[i], poly[(i + 1) % poly.size()]).distance_to(p) <= d:
			return true
	return false


## How far round `c` the polygon reaches, in degrees (360 when it wraps all the way).
static func span_deg(poly: PackedVector2Array, c: Vector2) -> float:
	if Geometry2D.is_point_in_polygon(c, poly):
		return 360.0
	var angs: Array = []
	# sample along the edges too: a long edge can sweep past the gap between its two corners
	for i in poly.size():
		var a := poly[i]
		var b := poly[(i + 1) % poly.size()]
		for k in 8:
			angs.append(fposmod(rad_to_deg((a.lerp(b, k / 8.0) - c).angle()), 360.0))
	angs.sort()
	var gap := 360.0 - float(angs[-1]) + float(angs[0])
	for i in angs.size() - 1:
		gap = maxf(gap, float(angs[i + 1]) - float(angs[i]))
	return 360.0 - gap


static func area(p: PackedVector2Array) -> float:
	var s := 0.0
	for i in p.size():
		var q := p[(i + 1) % p.size()]
		s += p[i].x * q.y - q.x * p[i].y
	return s * 0.5



## --- Traced rough cuts --------------------------------------------------------------------------
## A traced score is a freehand path. Glass still breaks edge to edge, so the path's ends run on
## straight along their last direction until they leave the fragment. Bends carry break risk:
## tight bends and long sweeps can make the break run off straight instead.

const TRACE_STEP := 0.06  ## inches between kept trace points
const TRACE_SIMPLIFY := 0.025  ## Douglas-Peucker tolerance, inches
const TRACE_KERF := 0.004  ## half-width of the cut a trace splits along (keeps parts apart)
const SAFE_R := 1.5  ## inches: bends gentler than this radius are free
const RISK_MAX := 0.9


## Raw mouse samples (inches) -> a clean path: spaced out, then simplified.
static func clean_trace(raw: PackedVector2Array) -> PackedVector2Array:
	var spaced := PackedVector2Array()
	for p in raw:
		if spaced.is_empty() or spaced[spaced.size() - 1].distance_to(p) >= TRACE_STEP:
			spaced.append(p)
	if raw.size() > 0 and spaced.size() > 0 and spaced[spaced.size() - 1] != raw[raw.size() - 1] and spaced[spaced.size() - 1].distance_to(raw[raw.size() - 1]) > 0.01:
		spaced.append(raw[raw.size() - 1])
	return _dp(spaced, TRACE_SIMPLIFY)


static func _dp(pts: PackedVector2Array, tol: float) -> PackedVector2Array:
	if pts.size() < 3:
		return pts
	var a := pts[0]
	var b := pts[pts.size() - 1]
	var far_i := -1
	var far_d := 0.0
	for i in range(1, pts.size() - 1):
		var d := Geometry2D.get_closest_point_to_segment(pts[i], a, b).distance_to(pts[i])
		if d > far_d:
			far_d = d
			far_i = i
	if far_d <= tol:
		return PackedVector2Array([a, b])
	var left := _dp(pts.slice(0, far_i + 1), tol)
	var right := _dp(pts.slice(far_i), tol)
	left.remove_at(left.size() - 1)
	left.append_array(right)
	return left


## The path with both ends carried on straight far past the glass (edge to edge).
static func extend_path(path: PackedVector2Array) -> PackedVector2Array:
	if path.size() < 2:
		return path
	var out := path.duplicate()
	var n := out.size()
	var d0 := (out[0] - out[1]).normalized()
	var d1 := (out[n - 1] - out[n - 2]).normalized()
	out.insert(0, out[0] + d0 * FAR)
	out.append(out[out.size() - 1] + d1 * FAR)
	return out


## Does the path cross itself? (A score can't.)
static func self_crosses(path: PackedVector2Array) -> bool:
	for i in path.size() - 1:
		for j in range(i + 2, path.size() - 1):
			if Geometry2D.segment_intersects_segment(path[i], path[i + 1], path[j], path[j + 1]) != null:
				return true
	return false


## The stretch of the (extended) path that lies on `frag`.
static func trace_chords(frag: PackedVector2Array, ext: PackedVector2Array) -> Array:
	return Geometry2D.intersect_polyline_with_polygon(ext, frag)


## `frag` split along the extended path (a hair-thin cut). One part back means it missed.
static func split_path(frag: PackedVector2Array, ext: PackedVector2Array) -> Array:
	var thin := Geometry2D.offset_polyline(ext, TRACE_KERF, Geometry2D.JOIN_MITER, Geometry2D.END_BUTT)
	if thin.is_empty():
		return [frag]
	var parts: Array = [frag]
	for t in thin:
		var next: Array = []
		for q in parts:
			for r in Geometry2D.clip_polygons(q, t):
				if not Geometry2D.is_polygon_clockwise(r) == Geometry2D.is_polygon_clockwise(q):
					continue  # a hole can't happen on an edge-to-edge cut; drop strays
				if absf(area(r)) > 1e-3:
					next.append(r)
		parts = next
	return parts if parts.size() >= 2 else [frag]


## True when the extended path runs through the inside of `piece` within `frag`.
static func trace_hits_piece(frag: PackedVector2Array, ext: PackedVector2Array, piece: PackedVector2Array) -> bool:
	var inner := Geometry2D.offset_polygon(piece, -PIECE_TOL)
	if inner.is_empty():
		return false
	for c in trace_chords(frag, ext):
		for q in inner:
			if not Geometry2D.intersect_polyline_with_polygon(c, q).is_empty():
				return true
	return false


## Chance (0..RISK_MAX) that a traced break runs off. Each bend tighter than SAFE_R adds risk,
## more the tighter it is; a long total sweep adds a little too. Straight traces are free.
static func trace_risk(path: PackedVector2Array) -> float:
	if path.size() < 3:
		return 0.0
	var risk := 0.0
	var sweep := 0.0
	for i in range(1, path.size() - 1):
		var a := path[i - 1]
		var b := path[i]
		var c := path[i + 1]
		var turn := absf((b - a).angle_to(c - b))
		sweep += turn
		var seg := 0.5 * (a.distance_to(b) + b.distance_to(c))
		if turn < 1e-3 or seg < 1e-4:
			continue
		var r := seg / turn  # local bend radius
		if r < SAFE_R:
			var t := (SAFE_R - r) / SAFE_R
			risk += t * t * turn * 0.45
	risk += maxf(0.0, rad_to_deg(sweep) - 90.0) / 900.0
	return clampf(risk, 0.0, RISK_MAX)


## Where the tightest bend is (for the warning marker), or Vector2.INF on a straight path.
static func tightest_bend(path: PackedVector2Array) -> Vector2:
	var best := INF
	var at := Vector2.INF
	for i in range(1, path.size() - 1):
		var turn := absf((path[i] - path[i - 1]).angle_to(path[i + 1] - path[i]))
		if turn < 1e-3:
			continue
		var r := 0.5 * (path[i - 1].distance_to(path[i]) + path[i].distance_to(path[i + 1])) / turn
		if r < best:
			best = r
			at = path[i]
	return at if best < SAFE_R else Vector2.INF
