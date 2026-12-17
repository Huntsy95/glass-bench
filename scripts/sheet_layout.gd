class_name SheetLayout
extends RefCounted
## "Layout on sheets": places numbered pieces on store-size sheets of their assigned glass,
## grain along the sheet's +X axis. Inches throughout. The sheet frame is Y-down (screen-like);
## piece_shape() flips the design's Y-up polygon so the result is not mirrored.
##
## Sheet sizes: 12x12 is the common retail/Etsy "scrap" size and 12x24 / 8x12 / 8x10 are
## typical small packs, but a single web search did not give a firm size list: the
## sizes below are common-practice guesses, not confirmed against a vendor catalog.
const SHEET_SIZES := [Vector2(8, 10), Vector2(8, 12), Vector2(12, 12), Vector2(12, 24)]
const DEFAULT_SIZE := Vector2(12, 12)
const KERF := 0.0625
const GRID := 0.125
const EPS_AREA := 1e-3


## Piece polygon (design inches, Y up) -> sheet-frame polygon: Y flipped, rotated so the
## grain direction becomes +X, grown by kerf/2 for grinding, then moved so its bbox min is (0,0).
static func piece_shape(poly: PackedVector2Array, grain_deg: float, kerf := KERF) -> PackedVector2Array:
	var t := Transform2D(deg_to_rad(grain_deg), Vector2.ZERO)  # grain (cos,-sin) after flip -> +X
	var pts := PackedVector2Array()
	for p in poly:
		pts.append(t * Vector2(p.x, -p.y))
	if kerf > 0.0:
		var best := PackedVector2Array()
		var best_a := -1.0
		for q in Geometry2D.offset_polygon(pts, kerf * 0.5, Geometry2D.JOIN_MITER):
			var a := absf(area_of(q))
			if a > best_a:
				best = q
				best_a = a
		if best.size() >= 3:
			pts = best
	var lo := Vector2(INF, INF)
	for p in pts:
		lo = Vector2(minf(lo.x, p.x), minf(lo.y, p.y))
	for i in pts.size():
		pts[i] -= lo
	return pts


static func area_of(poly: PackedVector2Array) -> float:
	var a := 0.0
	for i in poly.size():
		var p := poly[i]
		var q := poly[(i + 1) % poly.size()]
		a += p.x * q.y - q.x * p.y
	return a * 0.5


static func bounds_of(poly: PackedVector2Array) -> Rect2:
	if poly.is_empty():
		return Rect2()
	var lo := poly[0]
	var hi := poly[0]
	for p in poly:
		lo = Vector2(minf(lo.x, p.x), minf(lo.y, p.y))
		hi = Vector2(maxf(hi.x, p.x), maxf(hi.y, p.y))
	return Rect2(lo, hi - lo)


## Transform placing a normalized shape (bbox min at 0,0) turned by `rot` with the turned
## shape's bbox top-left at `pos`. rot: bool (true = 180 degrees, the auto-layout turn) or
## degrees as a float (sheet frame is Y-down, so positive turns clockwise on screen).
static func place_xform(shape: PackedVector2Array, pos: Vector2, rot: Variant = false) -> Transform2D:
	var deg := rot_of(rot)
	if deg == 0.0:
		return Transform2D(0.0, pos)
	if deg == 180.0:
		return Transform2D(PI, pos + bounds_of(shape).size)
	var r := Transform2D(deg_to_rad(deg), Vector2.ZERO)
	return Transform2D(deg_to_rad(deg), pos - bounds_of(r * shape).position)


## Rotation argument (bool or degrees) -> degrees in [0, 360), rounded to 1/1000 degree.
static func rot_of(rot: Variant) -> float:
	if rot is bool:
		return 180.0 if rot else 0.0
	var d := fposmod(snappedf(float(rot), 0.001), 360.0)
	return 0.0 if is_equal_approx(d, 360.0) else d


static func is_rot180(xf: Transform2D) -> bool:
	return xf.x.x < 0.0


## Turn of a placement transform in degrees [0, 360).
static func rot_deg(xf: Transform2D) -> float:
	return rot_of(rad_to_deg(xf.get_rotation()))


## Placement record for a normalized `shape` at `pos` (rot: see place_xform).
static func make_placement(index: int, shape: PackedVector2Array, pos: Vector2, rot: Variant = false) -> Dictionary:
	var xf := place_xform(shape, pos, rot)
	return {"index": index, "xform": xf, "poly_world": xf * shape}


## Input for auto_layout from canvas data: glass_id -> [{index, poly (shaped), area}].
## Pieces without a glass assignment are skipped.
static func group_pieces(pieces: Array, assignments: Array, kerf := KERF) -> Dictionary:
	var by_glass := {}
	var res := GlassAssign.resolve(pieces, assignments)
	for i in res:
		var a: Dictionary = res[i]
		var gid: String = a.get("glass_id", "")
		if gid == "":
			continue
		var shape := piece_shape(pieces[i].poly, float(a.get("grain_deg", 0.0)), kerf)
		if not by_glass.has(gid):
			by_glass[gid] = []
		by_glass[gid].append({"index": i, "poly": shape})
	return by_glass


static func _overlap_area(a: PackedVector2Array, b: PackedVector2Array) -> float:
	var s := 0.0
	for r in Geometry2D.intersect_polygons(a, b):
		s += absf(area_of(r))
	return s


static func _fits(poly: PackedVector2Array, ra: Rect2, placed: Array) -> bool:
	for pl in placed:
		if ra.intersects(pl.rect) and _overlap_area(poly, pl.poly) > EPS_AREA:
			return false
	return true


## Greedy bottom-left fill. pieces_by_glass: glass_id -> [{index, poly}] (poly shaped, see
## piece_shape/group_pieces). sheet_size is a Vector2 or a Dictionary glass_id -> Vector2.
## Returns glass_id -> [{size, placements: [{index, xform, poly_world}]}].
## stock: glass_id -> [GlassStock items] to fill first (smallest that fits, then new sheets).
## Offcut sheets also carry {stock_id, outline, holes, factory_edges, area}; new sheets carry
## factory_edges (the rectangle). Offcuts ignore `margin` so pieces can sit against factory edges.
## allow_rotate_180: true / false (0 and 180 or 0 only), an Array of turns in degrees to try, or
## a Dictionary glass_id -> either of those. gap: extra clear space (inches) kept between
## pieces on top of the kerf (0 = pieces may touch kerf to kerf).
static func auto_layout(pieces_by_glass: Dictionary, sheet_size: Variant = DEFAULT_SIZE, allow_rotate_180: Variant = true, margin := 0.25, stock := {}, gap := 0.0) -> Dictionary:
	var out := {}
	for gid in pieces_by_glass:
		var size: Vector2 = sheet_size.get(gid, DEFAULT_SIZE) if sheet_size is Dictionary else sheet_size
		var rot: Variant = allow_rotate_180.get(gid, true) if allow_rotate_180 is Dictionary else allow_rotate_180
		out[gid] = _layout_one(pieces_by_glass[gid], size, rot, margin, stock.get(gid, []), gap)
	return out


## Turns (degrees) auto-layout tries for an orientation choice:
## "keep" grain (0 / 180), "quarter" (90 degree steps), "free" (45 degree steps).
const ORIENT_TURNS := {"keep": [0.0, 180.0], "quarter": [0.0, 90.0, 180.0, 270.0],
	"free": [0.0, 45.0, 90.0, 135.0, 180.0, 225.0, 270.0, 315.0]}


static func turns_for(rot: Variant) -> Array:
	if rot is Array:
		return rot if not rot.is_empty() else [0.0]
	if rot is String:
		return ORIENT_TURNS.get(rot, [0.0, 180.0])
	return [0.0, 180.0] if bool(rot) else [0.0]


static func offcut_sheet(item: Dictionary) -> Dictionary:
	return {"size": GlassStock.bounds(item).size, "placements": [], "stock_id": item.id, "outline": item.outline,
		"holes": item.holes, "factory_edges": item.factory_edges, "area": GlassStock.usable_area(item)}


## Edge length of a placement lying against the sheet's factory edges (easy-cut bonus).
static func factory_edge_length_used(placement: Dictionary, sheet: Dictionary) -> float:
	var fe: Array = sheet.get("factory_edges", GlassStock.rect_edges(sheet.size))
	return GlassStock.factory_edge_length(placement.poly_world, fe)


static func _region(sheet: Dictionary) -> Dictionary:
	return {"outline": sheet.outline, "holes": sheet.holes} if sheet.has("outline") else {}


static func _layout_one(items: Array, size: Vector2, rot: Variant, margin: float, offcuts: Array = [], gap := 0.0) -> Array:
	var list := items.duplicate()
	list.sort_custom(func(a, b) -> bool: return absf(area_of(a.poly)) > absf(area_of(b.poly)))
	var sheets: Array = []
	var states: Array = []  # per sheet: {placed: [{rect, poly}], free: float}
	var usable := (size.x - 2 * margin) * (size.y - 2 * margin)
	var unopened := offcuts.duplicate()
	unopened.sort_custom(func(a, b) -> bool: return GlassStock.usable_area(a) < GlassStock.usable_area(b))
	for it in list:
		var shape: PackedVector2Array = it.poly
		var area := absf(area_of(shape))
		var done := false
		# order: opened offcuts, unopened offcuts (smallest first), opened new sheets
		var order: Array = []
		for si in sheets.size():
			if sheets[si].has("stock_id"):
				order.append(si)
		for oi in unopened.size():
			if GlassStock.usable_area(unopened[oi]) >= area:
				order.append(-1 - oi)
		for si in sheets.size():
			if not sheets[si].has("stock_id"):
				order.append(si)
		for si in order:
			if si < 0:
				var sh := offcut_sheet(unopened[-1 - si])
				var st := {"placed": [], "free": sh.area}
				var pl: Variant = _find_spot(it.index, shape, sh.size, 0.0, rot, st.placed, _region(sh), gap)
				if pl != null:
					unopened.remove_at(-1 - si)
					sh.placements.append(pl)
					st.free -= area
					sheets.append(sh)
					states.append(st)
					done = true
					break
				continue
			if area > states[si].free:
				continue
			var pl: Variant = _find_spot(it.index, shape, sheets[si].size, 0.0 if sheets[si].has("stock_id") else margin, rot, states[si].placed, _region(sheets[si]), gap)
			if pl != null:
				sheets[si].placements.append(pl)
				states[si].free -= area
				done = true
				break
		if not done:
			var sheet := {"size": size, "placements": [], "factory_edges": GlassStock.rect_edges(size)}
			var st := {"placed": [], "free": usable}
			sheets.append(sheet)
			states.append(st)
			var pl: Variant = _find_spot(it.index, shape, size, margin, rot, st.placed, {}, gap)
			if pl == null:  # larger than the sheet: park it at the margin so it shows as out of bounds
				pl = make_placement(it.index, shape, Vector2(margin, margin))
				st.placed.append({"rect": bounds_of(pl.poly_world), "poly": pl.poly_world})
			sheet.placements.append(pl)
			st.free -= area
	return sheets


## Grown copy of a polygon (largest outline) for gap checks; the polygon itself when d <= 0.
static func _grown(poly: PackedVector2Array, d: float) -> PackedVector2Array:
	if d <= 1e-6:
		return poly
	var best := poly
	var best_a := -1.0
	for q in Geometry2D.offset_polygon(poly, d, Geometry2D.JOIN_MITER):
		if absf(area_of(q)) > best_a:
			best = q
			best_a = absf(area_of(q))
	return best


static func _find_spot(index: int, shape: PackedVector2Array, size: Vector2, margin: float, rot: Variant, placed: Array, region := {}, gap := 0.0) -> Variant:
	var variants: Array = turns_for(rot)
	var best: Variant = null
	var best_key := Vector2(INF, INF)
	var half := maxf(0.0, gap) * 0.5
	for turn in variants:
		var r180: Variant = float(turn)
		var xf0 := place_xform(shape, Vector2.ZERO, r180)
		var base: PackedVector2Array = xf0 * shape
		var bb := bounds_of(base)  # at origin either way
		var probe := _grown(base, half)  # pieces keep `gap` apart: each is grown by half of it
		var max_x := size.x - margin - bb.size.x
		var max_y := size.y - margin - bb.size.y
		if max_x < margin - 1e-6 or max_y < margin - 1e-6:
			continue
		# Scan rows top to bottom, left to right; stop at the first fit (a later row cannot
		# beat it for this orientation).
		var y := margin
		var found := false
		while y <= max_y + 1e-6 and not found:
			if Vector2(0, y).y > best_key.y:
				break
			var x := margin
			while x <= max_x + 1e-6:
				var ra := Rect2(Vector2(x, y), bb.size).grow(half)
				var poly := PackedVector2Array()
				poly.resize(base.size())
				for i in base.size():
					poly[i] = base[i] + Vector2(x, y)
				var test := poly
				if half > 0.0:
					test = PackedVector2Array()
					test.resize(probe.size())
					for i in probe.size():
						test[i] = probe[i] + Vector2(x, y)
				if _fits(test, ra, placed) and (region.is_empty() or GlassStock.fits(region, poly)):
					var key := Vector2(y, x)
					if key < best_key:
						best_key = key
						best = make_placement(index, shape, Vector2(x, y), r180)
						best["_probe"] = test
					found = true
					break
				x += GRID
			y += GRID
	if best != null:
		var pr: PackedVector2Array = best["_probe"]
		best.erase("_probe")
		placed.append({"rect": bounds_of(pr), "poly": pr})
	return best


## layout: glass_id -> sheets. library: GlassLibrary.load_all() entries.
## Returns glass_id -> {sheets, used_area, sheet_area, waste_pct, cost}.
static func stats(layout: Dictionary, library: Array) -> Dictionary:
	var out := {}
	for gid in layout:
		var sheets: Array = layout[gid]
		var used := 0.0
		var total := 0.0
		var new_sheets := 0
		for s in sheets:
			if not s.has("stock_id"):
				new_sheets += 1
			total += s.get("area", s.size.x * s.size.y)
			for pl in s.placements:
				used += absf(area_of(pl.poly_world))
		var price := 0.0
		for g in library:
			if g.get("id", "") == gid:
				price = float(g.get("price_from_usd", 0.0))
		out[gid] = {
			"sheets": sheets.size(),
			"used_area": used,
			"sheet_area": total,
			"waste_pct": clampf(100.0 * (1.0 - used / total), 0.0, 100.0) if total > 0.0 else 0.0,
			"cost": price * new_sheets,
			"offcuts_used": sheets.size() - new_sheets,
		}
	return out


## Problems on one sheet: {overlaps: [[index_a, index_b]], out_of_bounds: [index]}.
static func validate(sheet: Dictionary, margin := 0.0) -> Dictionary:
	var overlaps: Array = []
	var oob: Array = []
	var pls: Array = sheet.placements
	if sheet.has("outline"):
		margin = 0.0  # offcuts are checked against their real outline
	var inner := Rect2(Vector2(margin, margin), sheet.size - Vector2(2, 2) * margin).grow(1e-4)
	var region := _region(sheet)
	var rects: Array[Rect2] = []
	for pl in pls:
		var r := bounds_of(pl.poly_world)
		rects.append(r)
		if not inner.encloses(r) or (not region.is_empty() and not GlassStock.fits(region, pl.poly_world)):
			oob.append(pl.index)
	for i in pls.size():
		for j in range(i + 1, pls.size()):
			if rects[i].intersects(rects[j]) and _overlap_area(pls[i].poly_world, pls[j].poly_world) > EPS_AREA:
				overlaps.append([pls[i].index, pls[j].index])
	return {"overlaps": overlaps, "out_of_bounds": oob}
