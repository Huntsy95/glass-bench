extends RefCounted
## Planar-arrangement piece finder: closed regions formed by all drawn shapes.
## Limitations: a face that has an island (e.g. circle inside a box) keeps only its
## outer boundary in "poly" (area is reduced by the island's area, and "holes" lists
## island polys). Overlapping collinear lines and exact tangencies are not handled.
## Intersections are exact (Geo.intersect_prims); curves are sampled every ~5 degrees.

const MERGE := 1e-4
const STEP := deg_to_rad(5.0)


## Returns [{"poly", "area", "centroid", "outer_area", "holes"}].
static func find_pieces(shapes: Array[Dictionary], border: Rect2 = Rect2()) -> Array[Dictionary]:
	var prims: Array[Dictionary] = []
	for s in shapes:
		prims.append_array(Geo.primitives(s))
	var has_border := border.has_area()
	if has_border:
		var r := border
		var c := [r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]
		for i in 4:
			prims.append({"seg": true, "a": c[i], "b": c[(i + 1) % 4]})
	# Per-primitive split points as [t, pos].
	var splits: Array = []
	for i in prims.size():
		splits.append([])
	var boxes: Array[Rect2] = []
	for p in prims:
		boxes.append(_prim_bounds(p))
	for i in prims.size():
		for j in range(i + 1, prims.size()):
			if not boxes[i].grow(MERGE).intersects(boxes[j].grow(MERGE)):
				continue
			for h in Geo.intersect_prims(prims[i], prims[j]):
				splits[i].append([_t(prims[i], h), h])
				splits[j].append([_t(prims[j], h), h])
			# endpoint touching (T-junctions within tolerance)
			if prims[i].seg and prims[j].seg:
				_touch(prims, splits, i, j)
				_touch(prims, splits, j, i)
	# Vertices and edges.
	var verts := PackedVector2Array()
	var grid := {}
	var edges := {}
	for i in prims.size():
		var pts: Array = _polyline(prims[i], splits[i])
		var prev := -1
		for q in pts:
			var v := _vertex(q, verts, grid)
			if prev != -1 and v != prev:
				edges[Vector2i(mini(prev, v), maxi(prev, v))] = true
			prev = v
	var adj: Array = []
	for i in verts.size():
		adj.append([])
	for e in edges:
		adj[e.x].append(e.y)
		adj[e.y].append(e.x)
	# Prune dangling edges.
	var stack: Array[int] = []
	for i in verts.size():
		if adj[i].size() == 1:
			stack.append(i)
	while not stack.is_empty():
		var u: int = stack.pop_back()
		if adj[u].size() != 1:
			continue
		var w: int = adj[u][0]
		adj[u].clear()
		adj[w].erase(u)
		if adj[w].size() == 1:
			stack.append(w)
	# Sort neighbours by angle.
	for i in verts.size():
		var a: Array = adj[i]
		var vi := verts[i]
		a.sort_custom(func(x: int, y: int) -> bool:
			return (verts[x] - vi).angle() < (verts[y] - vi).angle())
	# Face traversal.
	var used := {}
	var faces: Array[Dictionary] = []
	for u in verts.size():
		for v0 in adj[u]:
			var key0 := Vector2i(u, v0)
			if used.has(key0):
				continue
			var ids: Array[int] = []
			var a := u
			var b: int = v0
			var guard := 0
			while not used.has(Vector2i(a, b)) and guard < 100000:
				used[Vector2i(a, b)] = true
				ids.append(a)
				var nb: Array = adj[b]
				var k := nb.find(a)
				var c: int = nb[(k - 1 + nb.size()) % nb.size()]
				a = b
				b = c
				guard += 1
			if ids.size() < 3:
				continue
			var poly := PackedVector2Array()
			for id in ids:
				poly.append(verts[id])
			var ar := _signed_area(poly)
			if ar <= 1e-9:
				continue
			var vs := {}
			for id in ids:
				vs[id] = true
			faces.append({"poly": poly, "outer_area": ar, "area": ar, "verts": vs,
				"centroid": _centroid(poly, ar), "holes": []})
	# Connected components (only faces of different components can be nested islands).
	var comp := PackedInt32Array()
	comp.resize(verts.size())
	comp.fill(-1)
	var ncomp := 0
	for i in verts.size():
		if comp[i] != -1 or adj[i].is_empty():
			continue
		var st: Array[int] = [i]
		comp[i] = ncomp
		while not st.is_empty():
			var x: int = st.pop_back()
			for y in adj[x]:
				if comp[y] == -1:
					comp[y] = ncomp
					st.append(y)
		ncomp += 1
	for f in faces:
		f["comp"] = comp[f.verts.keys()[0]]
	# Islands: subtract faces nested in another (vertex-disjoint) face.
	for f in (faces if ncomp > 1 else []):
		var best: Dictionary = {}
		for g in faces:
			if g == f or g.outer_area <= f.outer_area:
				continue
			if f.comp == g.comp:
				continue
			if Geometry2D.is_point_in_polygon(_inner_point(f.poly), g.poly):
				if best.is_empty() or g.outer_area < best.outer_area:
					best = g
		if not best.is_empty():
			best.holes.append(f.poly)
			best.area -= f.outer_area
	var out: Array[Dictionary] = []
	for f in faces:
		if has_border and not border.grow(MERGE).has_point(f.centroid):
			continue
		f.erase("verts")
		f.erase("comp")
		out.append(f)
	return out


## Index of the smallest piece containing p, or -1.
static func piece_at(pieces: Array, p: Vector2) -> int:
	var best := -1
	var best_area := INF
	for i in pieces.size():
		var pc: Dictionary = pieces[i]
		var oa: float = pc.get("outer_area", pc.area)
		if oa < best_area and Geometry2D.is_point_in_polygon(p, pc.poly):
			best = i
			best_area = oa
	return best


static func _inner_point(poly: PackedVector2Array) -> Vector2:
	# A point just inside the polygon (left of its first non-degenerate edge).
	var best := poly[0]
	var best_len := 0.0
	for i in poly.size():
		var a := poly[i]
		var b := poly[(i + 1) % poly.size()]
		var l := a.distance_to(b)
		if l > best_len:
			best_len = l
			var d := (b - a) / l
			best = (a + b) * 0.5 + Vector2(-d.y, d.x) * minf(l * 0.01, 1e-3)
	return best


static func _signed_area(poly: PackedVector2Array) -> float:
	var s := 0.0
	for i in poly.size():
		var a := poly[i]
		var b := poly[(i + 1) % poly.size()]
		s += a.x * b.y - b.x * a.y
	return s * 0.5


static func _centroid(poly: PackedVector2Array, area: float) -> Vector2:
	var cx := 0.0
	var cy := 0.0
	for i in poly.size():
		var a := poly[i]
		var b := poly[(i + 1) % poly.size()]
		var cr := a.x * b.y - b.x * a.y
		cx += (a.x + b.x) * cr
		cy += (a.y + b.y) * cr
	return Vector2(cx, cy) / (6.0 * area)


static func _vertex(p: Vector2, verts: PackedVector2Array, grid: Dictionary) -> int:
	var cs := MERGE * 2.0
	var cx := int(floor(p.x / cs))
	var cy := int(floor(p.y / cs))
	for dx in range(-1, 2):
		for dy in range(-1, 2):
			var l: Variant = grid.get(Vector2i(cx + dx, cy + dy))
			if l != null:
				for id in l:
					if verts[id].distance_to(p) <= MERGE:
						return id
	verts.append(p)
	var k := Vector2i(cx, cy)
	if not grid.has(k):
		grid[k] = []
	grid[k].append(verts.size() - 1)
	return verts.size() - 1


static func _prim_bounds(p: Dictionary) -> Rect2:
	if p.seg:
		return Rect2(p.a, Vector2.ZERO).expand(p.b)
	return Rect2(p.c - Vector2(p.r, p.r), Vector2(p.r, p.r) * 2.0)


static func _t(p: Dictionary, h: Vector2) -> float:
	if p.seg:
		var d: Vector2 = p.b - p.a
		return (h - p.a).dot(d) / maxf(d.length_squared(), 1e-12)
	var ang: float = (h - p.c).angle()
	var t: float = wrapf(ang - p.start, 0.0, TAU) if p.sweep >= 0.0 else wrapf(p.start - ang, 0.0, TAU)
	if absf(p.sweep) < TAU - 1e-6 and t > absf(p.sweep) + 1e-6:
		t = 0.0 if t - absf(p.sweep) > TAU - t else absf(p.sweep)
	return t


static func _touch(prims: Array, splits: Array, i: int, j: int) -> void:
	# Endpoints of seg i lying on seg j's interior add split points to j.
	for e in [prims[i].a, prims[i].b]:
		if Geo.dist_point_segment(e, prims[j].a, prims[j].b) < MERGE:
			splits[j].append([_t(prims[j], e), e])


static func _polyline(p: Dictionary, sp: Array) -> Array:
	var items: Array = []
	if p.seg:
		items.append([0.0, p.a])
		items.append([1.0, p.b])
	else:
		var total := absf(p.sweep)
		var n := maxi(2, int(ceil(total / STEP)))
		for k in n + 1:
			var t: float = total * k / n
			var ang: float = p.start + signf(p.sweep) * t if p.sweep != 0.0 else p.start
			items.append([t, p.c + Vector2(cos(ang), sin(ang)) * p.r])
	items.append_array(sp)
	items.sort_custom(func(x: Array, y: Array) -> bool: return x[0] < y[0])
	var out: Array = []
	for it in items:
		out.append(it[1])
	if not p.seg and absf(p.sweep) >= TAU - 1e-6:
		out.append(out[0])
	return out
