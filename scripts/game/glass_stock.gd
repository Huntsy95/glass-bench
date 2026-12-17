class_name GlassStock
extends RefCounted
## Inventory glass that remembers its shape. A stock item is a Dictionary:
## {id, glass_id, outline: PackedVector2Array, holes: Array[PackedVector2Array],
##  factory_edges: Array of [Vector2, Vector2], origin: "new"|"offcut", created_day,
##  cracks (optional): Array[PackedVector2Array] stock-blowout cracks drawn on it}.
## Sheet frame: inches, Y down, grain along +X, bbox min of the outline at (0,0).
## Offcuts are re-normalized to that frame, so a piece's world coords are relative to the item.

const MIN_AREA := 4.0      ## sq in; smaller offcuts are discarded
const MIN_WIDTH := 0.75    ## in; thinner offcuts are discarded
const FACTORY_TOL := 0.07  ## in; piece edge this close to a factory edge counts as against it
const EPS := 1e-4
## Width of glass lost along a stock-blowout crack (in). TUNING: cut.stock_crack_width
const CRACK_DEAD := 0.06


static func _new_id() -> String:
	return "stk_%08x" % (randi() & 0x7fffffff)


static func rect_poly(size: Vector2) -> PackedVector2Array:
	return PackedVector2Array([Vector2(0, 0), Vector2(size.x, 0), Vector2(size.x, size.y), Vector2(0, size.y)])


static func rect_edges(size: Vector2) -> Array:
	var r := rect_poly(size)
	var out: Array = []
	for i in 4:
		out.append([r[i], r[(i + 1) % 4]])
	return out


static func area_of(poly: PackedVector2Array) -> float:
	var a := 0.0
	for i in poly.size():
		var p := poly[i]
		var q := poly[(i + 1) % poly.size()]
		a += p.x * q.y - q.x * p.y
	return absf(a * 0.5)


static func new_sheet(glass_id: String, size: Vector2, day := 1) -> Dictionary:
	return {"id": _new_id(), "glass_id": glass_id, "outline": rect_poly(size), "holes": [],
		"factory_edges": rect_edges(size), "origin": "new", "created_day": day}


## Square offcut of `area` (migration of old area-only scrap).
static func square_offcut(glass_id: String, area: float, day := 1) -> Dictionary:
	var s := sqrt(maxf(area, 0.0))
	var it := new_sheet(glass_id, Vector2(s, s), day)
	it.origin = "offcut"
	it.factory_edges = []
	return it


static func bounds(stock: Dictionary) -> Rect2:
	return SheetLayout.bounds_of(stock.outline)


static func usable_area(stock: Dictionary) -> float:
	var a := area_of(stock.outline)
	for h in stock.holes:
		a -= area_of(h)
	return a


static func _overlap(a: PackedVector2Array, b: PackedVector2Array) -> float:
	var s := 0.0
	for r in Geometry2D.intersect_polygons(a, b):
		s += area_of(r)
	return s


## True when `poly` (stock frame) lies inside the outline and clear of every hole.
static func fits(stock: Dictionary, poly: PackedVector2Array) -> bool:
	var a := area_of(poly)
	if a <= 0.0 or not bounds(stock).grow(EPS).encloses(SheetLayout.bounds_of(poly)):
		return false
	var pb := SheetLayout.bounds_of(poly)
	for h in stock.holes:
		if SheetLayout.bounds_of(h).intersects(pb):
			if Geometry2D.is_point_in_polygon(h[0], poly) or Geometry2D.is_point_in_polygon(poly[0], h) or _overlap(poly, h) > 1e-3:
				return false
	if stock.outline.size() == 4 and absf(area_of(stock.outline) - bounds(stock).get_area()) < EPS:
		return true  # rectangular outline: the bbox test above is exact
	return _overlap(poly, stock.outline) >= a - 1e-3


static func _union_all(polys: Array) -> Array:
	var list := polys.duplicate()
	var changed := true
	while changed:
		changed = false
		for i in list.size():
			for j in range(i + 1, list.size()):
				if not SheetLayout.bounds_of(list[i]).grow(EPS).intersects(SheetLayout.bounds_of(list[j]).grow(EPS)):
					continue
				var m := Geometry2D.merge_polygons(list[i], list[j])
				if m.size() == 1:
					list[i] = m[0]
					list.remove_at(j)
					changed = true
					break
			if changed:
				break
	return list


## Cut `piece_polys_world` (stock frame) out of `stock`. kerf grows each piece by kerf/2
## (pass 0 for shapes that already include it, e.g. SheetLayout.piece_shape).
## Returns {remaining: Array of stock items, discarded: area dropped as too small/thin}.
static func cut(stock: Dictionary, piece_polys_world: Array, kerf := 0.0, day := -1) -> Dictionary:
	var subs: Array = []
	for h in stock.holes:
		subs.append(h)
	for p in piece_polys_world:
		var q: PackedVector2Array = p
		if kerf > 0.0:
			for g in Geometry2D.offset_polygon(p, kerf * 0.5, Geometry2D.JOIN_ROUND):
				if not Geometry2D.is_polygon_clockwise(g):
					q = g
		subs.append(q)
	subs = _union_all(subs)
	var parts: Array = [stock.outline]
	var holes: Array = []
	for u in subs:
		var next: Array = []
		for r in parts:
			for x in Geometry2D.clip_polygons(r, u):
				if Geometry2D.is_polygon_clockwise(x):
					holes.append(x)
				else:
					next.append(x)
		parts = next
	var out: Array = []
	var shifts: Array = []  ## per remaining item: how far cut() moved it (parent frame - item frame)
	var discarded := 0.0
	for o in parts:
		var hs: Array = []
		for h in holes:
			if Geometry2D.is_point_in_polygon(h[0], o) or Geometry2D.is_point_in_polygon(h[h.size() / 2], o):
				hs.append(h)
		var it := _make_offcut(stock, o, hs, day)
		if it.is_empty():
			discarded += area_of(o)
			for h in hs:
				discarded -= area_of(h)
		else:
			out.append(it)
			shifts.append(SheetLayout.bounds_of(o).position)
	return {"remaining": out, "discarded": discarded, "shifts": shifts}


static func _make_offcut(parent: Dictionary, outline: PackedVector2Array, holes: Array, day: int) -> Dictionary:
	var area := area_of(outline)
	for h in holes:
		area -= area_of(h)
	if area < MIN_AREA or Geometry2D.offset_polygon(outline, -MIN_WIDTH * 0.5).is_empty():
		return {}
	var lo := SheetLayout.bounds_of(outline).position
	var shift := func(poly: PackedVector2Array) -> PackedVector2Array:
		var r := PackedVector2Array()
		for p in poly:
			r.append(p - lo)
		return r
	var hs: Array = []
	for h in holes:
		hs.append(shift.call(h))
	return {"id": _new_id(), "glass_id": parent.glass_id, "outline": shift.call(outline), "holes": hs,
		"factory_edges": _surviving_edges(parent.factory_edges, outline, lo),
		"origin": "offcut", "created_day": parent.created_day if day < 0 else day}


## --- Stock blowouts ---------------------------------------------------------------------------
## A blowout that ran into the stock around a piece rather than into the piece. Cracks run on to
## an edge, so the crack (stock frame) is extended from its end along its last direction to the
## outline, widened to `width`, and cut out: the item splits (or loses a notch) along it.
## Parts too small or thin to keep are dropped. Returns {remaining: Array of items, lost: sq in,
## crack: the extended polyline}. Each part keeps the stretch of crack on it in "cracks".
static func crack_stock(stock: Dictionary, crack: PackedVector2Array, width := CRACK_DEAD, day := -1) -> Dictionary:
	if crack.size() < 2:
		return {"remaining": [stock], "lost": 0.0, "crack": crack}
	var line := crack.duplicate()
	var n := line.size()
	var dir := (line[n - 1] - line[n - 2]).normalized()
	var hit := _ray_hit(stock.outline, line[n - 1], dir)
	if hit != Vector2.INF:
		line.append(hit + dir * 0.05)
	var back := (line[0] - line[1]).normalized()
	line.insert(0, line[0] + back * 0.1)
	var before := usable_area(stock)
	var zone: Array = Geometry2D.offset_polyline(line, maxf(width, 0.005) * 0.5, Geometry2D.JOIN_ROUND, Geometry2D.END_ROUND)
	var res := cut(stock, zone, 0.0, day)
	var after := 0.0
	for k in res.remaining.size():
		var it: Dictionary = res.remaining[k]
		var shift: Vector2 = res.shifts[k]
		var orig := PackedVector2Array()
		for p in it.outline:
			orig.append(p + shift)
		var grown := Geometry2D.offset_polygon(orig, width)
		var clip_to: PackedVector2Array = grown[0] if not grown.is_empty() else orig
		var on_part: Array = []
		for c in stock.get("cracks", []):
			on_part.append_array(Geometry2D.intersect_polyline_with_polygon(c, clip_to))
		on_part.append_array(Geometry2D.intersect_polyline_with_polygon(line, clip_to))
		var moved: Array = []
		for c in on_part:
			var q := PackedVector2Array()
			for p in c:
				q.append(p - shift)
			if q.size() >= 2:
				moved.append(q)
		it["cracks"] = moved
		after += usable_area(it)
	return {"remaining": res.remaining, "lost": maxf(0.0, before - after), "crack": line}


## First point where the ray from p along dir leaves `poly` (or Vector2.INF).
static func _ray_hit(poly: PackedVector2Array, p: Vector2, dir: Vector2) -> Vector2:
	var far := p + dir * 1000.0
	var best := Vector2.INF
	var best_d := INF
	for i in poly.size():
		var a := poly[i]
		var b := poly[(i + 1) % poly.size()]
		var x: Variant = Geometry2D.segment_intersects_segment(p, far, a, b)
		if x != null:
			var d := p.distance_to(x)
			if d > 1e-4 and d < best_d:
				best = x
				best_d = d
	return best


## --- Offcut saving tiers -------------------------------------------------------------------
## Which leftovers go back to inventory after a cut. Each tier keeps offcuts whose shape can hold
## an NxN-inch square: Little 3x3, More 2x2, Most 1x1 by default (sizes are user-editable and kept
## ordered Little >= More >= Most). "off" keeps nothing. Settings: section "ui" of
## user://settings.cfg, keys offcut_tier, offcut_little, offcut_more, offcut_most.
const OFFCUT_TIERS := ["off", "little", "more", "most"]
const OFFCUT_TIER_NAMES := ["Off", "Little", "More", "Most"]
const DEFAULT_OFFCUT_TIER := "more"
const DEFAULT_TIER_SIZES := {"little": 3.0, "more": 2.0, "most": 1.0}
const TIER_SIZE_MIN := 0.25
const TIER_SIZE_MAX := 12.0
const SETTINGS_PATH := "user://settings.cfg"


## Clamp sizes into range and force Little >= More >= Most. `changed` names the key the user
## just edited, which wins; the others move to keep the order.
static func ordered_tier_sizes(sizes: Dictionary, changed := "") -> Dictionary:
	var out := {}
	for k in DEFAULT_TIER_SIZES:
		out[k] = clampf(float(sizes.get(k, DEFAULT_TIER_SIZES[k])), TIER_SIZE_MIN, TIER_SIZE_MAX)
	match changed:
		"little":
			out.more = minf(out.more, out.little)
			out.most = minf(out.most, out.more)
		"most":
			out.more = maxf(out.more, out.most)
			out.little = maxf(out.little, out.more)
		_:
			out.little = maxf(out.little, out.more)
			out.most = minf(out.most, out.more)
	return out


## Side of the square a tier requires, or INF for "off" / unknown tiers.
static func tier_square(tier: String, sizes: Dictionary = {}) -> float:
	if not DEFAULT_TIER_SIZES.has(tier):
		return INF
	return float(ordered_tier_sizes(sizes)[tier])


## True when the stock item's shape (holes respected) can hold an axis-aligned n x n square.
## Cheap test: bounding box and area first, then try square centres on the inward offset.
static func holds_square(stock: Dictionary, n: float) -> bool:
	if n <= 0.0:
		return true
	var bb := bounds(stock)
	if minf(bb.size.x, bb.size.y) < n - EPS or usable_area(stock) < n * n - EPS:
		return false
	var s := n - 0.01  # a hair of slack so an exact n x n leftover still counts
	var half := Vector2(s, s) * 0.5
	var centres: Array = []
	for inner in Geometry2D.offset_polygon(stock.outline, -(n * 0.5 - 0.004), Geometry2D.JOIN_MITER):
		var c := Vector2.ZERO
		for p in inner:
			centres.append(p)
			c += p
		centres.append(c / inner.size())
		var ib := SheetLayout.bounds_of(inner)
		for i in 5:
			for j in 5:
				centres.append(ib.position + ib.size * Vector2(i / 4.0, j / 4.0))
	for c in centres:
		var sq := rect_poly(Vector2(s, s))
		for i in sq.size():
			sq[i] += c - half
		if fits(stock, sq):
			return true
	return false


## True when an offcut should be kept under `tier` ("off", "little", "more", "most").
static func keep_offcut(stock: Dictionary, tier: String, sizes: Dictionary = {}) -> bool:
	var n := tier_square(tier, sizes)
	return n < INF and holds_square(stock, n)


static func filter_offcuts(items: Array, tier: String, sizes: Dictionary = {}) -> Array:
	return items.filter(func(it: Dictionary) -> bool: return keep_offcut(it, tier, sizes))


## Current tier and sizes from user://settings.cfg -> {tier, sizes}.
static func saved_offcut_tier(path := SETTINGS_PATH) -> Dictionary:
	var cf := ConfigFile.new()
	var tier := DEFAULT_OFFCUT_TIER
	var sizes := DEFAULT_TIER_SIZES.duplicate()
	if cf.load(path) == OK:
		tier = String(cf.get_value("ui", "offcut_tier", tier))
		for k in sizes:
			sizes[k] = float(String(cf.get_value("ui", "offcut_" + k, str(sizes[k]))))
	if not OFFCUT_TIERS.has(tier):
		tier = DEFAULT_OFFCUT_TIER
	return {"tier": tier, "sizes": ordered_tier_sizes(sizes)}


## Length of segment a-b lying along segment f (collinear within tol), or 0.
static func _along(f: Array, a: Vector2, b: Vector2, tol: float) -> float:
	var d: Vector2 = f[1] - f[0]
	var len := d.length()
	if len < EPS:
		return 0.0
	var u := d / len
	var n := Vector2(-u.y, u.x)
	if absf((a - f[0]).dot(n)) > tol or absf((b - f[0]).dot(n)) > tol:
		return 0.0
	var t0 := clampf((a - f[0]).dot(u), 0.0, len)
	var t1 := clampf((b - f[0]).dot(u), 0.0, len)
	return absf(t1 - t0)


static func _surviving_edges(edges: Array, outline: PackedVector2Array, lo: Vector2) -> Array:
	var out: Array = []
	for f in edges:
		var d: Vector2 = f[1] - f[0]
		var len := d.length()
		if len < EPS:
			continue
		var u := d / len
		for i in outline.size():
			var a := outline[i]
			var b := outline[(i + 1) % outline.size()]
			if _along(f, a, b, EPS) > EPS:
				var t0 := clampf((a - f[0]).dot(u), 0.0, len)
				var t1 := clampf((b - f[0]).dot(u), 0.0, len)
				out.append([f[0] + u * minf(t0, t1) - lo, f[0] + u * maxf(t0, t1) - lo])
	return out


## Total length of `poly` edges lying against any of `factory_edges`.
static func factory_edge_length(poly: PackedVector2Array, factory_edges: Array, tol := FACTORY_TOL) -> float:
	var total := 0.0
	for f in factory_edges:
		var d: Vector2 = f[1] - f[0]
		if d.length() < EPS:
			continue
		var u := d.normalized()
		for i in poly.size():
			var a := poly[i]
			var b := poly[(i + 1) % poly.size()]
			var e := b - a
			if e.length() > EPS and absf(e.normalized().cross(u)) < 0.02:
				total += _along(f, a, b, tol)
	return total


static func to_dict(stock: Dictionary) -> Dictionary:
	var pts := func(poly: PackedVector2Array) -> Array:
		var r: Array = []
		for p in poly:
			r.append([p.x, p.y])
		return r
	var hs: Array = []
	for h in stock.holes:
		hs.append(pts.call(h))
	var fe: Array = []
	for f in stock.factory_edges:
		fe.append([f[0].x, f[0].y, f[1].x, f[1].y])
	var out := {"id": stock.id, "glass_id": stock.glass_id, "outline": pts.call(stock.outline), "holes": hs,
		"factory_edges": fe, "origin": stock.origin, "created_day": stock.created_day}
	if not stock.get("cracks", []).is_empty():
		out["cracks"] = stock.cracks.map(func(c: PackedVector2Array) -> Array: return pts.call(c))
	return out


static func from_dict(d: Dictionary) -> Dictionary:
	var poly := func(a: Array) -> PackedVector2Array:
		var r := PackedVector2Array()
		for p in a:
			r.append(Vector2(float(p[0]), float(p[1])))
		return r
	var hs: Array = []
	for h in d.get("holes", []):
		hs.append(poly.call(h))
	var fe: Array = []
	for f in d.get("factory_edges", []):
		fe.append([Vector2(float(f[0]), float(f[1])), Vector2(float(f[2]), float(f[3]))])
	var it := {"id": str(d.get("id", _new_id())), "glass_id": str(d.glass_id), "outline": poly.call(d.outline),
		"holes": hs, "factory_edges": fe, "origin": str(d.get("origin", "offcut")),
		"created_day": int(d.get("created_day", 1))}
	if d.get("cracks") is Array and not (d.cracks as Array).is_empty():
		var cs: Array = []
		for c in d.cracks:
			cs.append(poly.call(c))
		it["cracks"] = cs
	return it
