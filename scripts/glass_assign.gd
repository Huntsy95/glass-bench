class_name GlassAssign
extends RefCounted
## Glass-to-piece assignments. Pieces are recomputed on every shapes change, so an
## assignment is keyed by an interior point {point: Vector2, glass_id, grain_deg}
## instead of a piece index; resolve() maps them back onto the current pieces.

const WASTE := 1.3
const SQFT_IN2 := 144.0


## A point strictly inside poly. Centroid if inside, else the midpoint of the widest
## horizontal scanline span through the polygon's vertical middle.
static func interior_point(poly: PackedVector2Array) -> Vector2:
	if poly.size() < 3:
		return poly[0] if poly.size() > 0 else Vector2.ZERO
	var c := Vector2.ZERO
	var a2 := 0.0
	for i in poly.size():
		var p := poly[i]
		var q := poly[(i + 1) % poly.size()]
		var cr := p.x * q.y - q.x * p.y
		a2 += cr
		c += (p + q) * cr
	if absf(a2) > 1e-9:
		c /= (3.0 * a2)
		if Geometry2D.is_point_in_polygon(c, poly):
			return c
	var lo := INF
	var hi := -INF
	for p in poly:
		lo = minf(lo, p.y)
		hi = maxf(hi, p.y)
	var best := poly[0]
	var best_w := -1.0
	for k in 7:
		var y := lerpf(lo, hi, [0.5, 0.35, 0.65, 0.2, 0.8, 0.1, 0.9][k])
		var xs: Array[float] = []
		for i in poly.size():
			var p := poly[i]
			var q := poly[(i + 1) % poly.size()]
			if (p.y <= y) != (q.y <= y):
				xs.append(p.x + (y - p.y) / (q.y - p.y) * (q.x - p.x))
		xs.sort()
		for j in range(0, xs.size() - 1, 2):
			var w := xs[j + 1] - xs[j]
			if w > best_w:
				best_w = w
				best = Vector2((xs[j] + xs[j + 1]) * 0.5, y)
	return best


## piece index -> assignment dict. Smallest containing piece wins; later assignments
## override earlier ones for the same piece.
static func resolve(pieces: Array, assignments: Array) -> Dictionary:
	var out := {}
	for a in assignments:
		var i := _piece_at(pieces, a.point)
		if i >= 0:
			out[i] = a
	return out


static func _piece_at(pieces: Array, p: Vector2) -> int:
	var best := -1
	var best_area := INF
	for i in pieces.size():
		var pc: Dictionary = pieces[i]
		var oa: float = pc.get("outer_area", pc.area)
		if oa < best_area and Geometry2D.is_point_in_polygon(p, pc.poly):
			best = i
			best_area = oa
	return best


## glass_id -> {area_in2, pieces, est_sheet_cost}. Cost = area * WASTE / 144 * price_from_usd.
static func usage(pieces: Array, assignments: Array, library: Array) -> Dictionary:
	var price := {}
	for g in library:
		price[str(g.get("id", ""))] = float(g.get("price_from_usd", 0.0))
	var out := {}
	var res := resolve(pieces, assignments)
	for i in res:
		var id := str(res[i].glass_id)
		var u: Dictionary = out.get(id, {"area_in2": 0.0, "pieces": 0, "est_sheet_cost": 0.0})
		u.area_in2 += float(pieces[i].area)
		u.pieces += 1
		u.est_sheet_cost = u.area_in2 * WASTE / SQFT_IN2 * float(price.get(id, 0.0))
		out[id] = u
	return out


## Returns assignments with any entry for the piece containing p removed.
static func without(pieces: Array, assignments: Array, p: Vector2) -> Array:
	var i := _piece_at(pieces, p)
	var out: Array = []
	for a in assignments:
		if i >= 0 and _piece_at(pieces, a.point) == i:
			continue
		out.append(a)
	return out
