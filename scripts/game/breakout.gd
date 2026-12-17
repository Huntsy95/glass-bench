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

