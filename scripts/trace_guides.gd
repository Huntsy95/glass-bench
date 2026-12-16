class_name TraceGuides
extends RefCounted
## Preset trace guides: simple line-art designs drawn faintly under the Design canvas so a
## beginner can trace over them. Data lives in data/trace_guides.json as vector strokes in
## inches (Y up), in each guide's own box; fit() scales a guide to sit centred inside a panel.
## Purely visual: never a shape, never a piece, never exported. Snapping may use its points.
##
## Stroke types: {type: "poly", pts: [[x, y]...], closed}, {type: "arc", c: [x, y], r, a0, a1}
## (degrees, counter-clockwise from a0 to a1), {type: "circle", c: [x, y], r}.
## fills: optional polygons drawn as a very light wash (Three Peaks shows its 3 triangles).

const DATA_PATH := "res://data/trace_guides.json"
const FIT_MARGIN := 0.08  ## fraction of the panel left clear on each side
const ARC_STEP_DEG := 6.0

static var _cache: Array = []


static func _all() -> Array:
	if _cache.is_empty():
		var f := FileAccess.open(DATA_PATH, FileAccess.READ)
		if f != null:
			var parsed: Variant = JSON.parse_string(f.get_as_text())
			if parsed is Dictionary and parsed.get("guides") is Array:
				for g in parsed.guides:
					if g is Dictionary and str(g.get("id", "")) != "" and g.get("strokes") is Array:
						_cache.append(g)
	return _cache


## Gallery listing: {id, name, difficulty, pieces_hint, blurb}, in file order.
static func list() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for g in _all():
		out.append({"id": str(g.id), "name": str(g.get("name", g.id)), "difficulty": str(g.get("difficulty", "Beginner")),
			"pieces_hint": int(g.get("pieces_hint", 0)), "blurb": str(g.get("blurb", ""))})
	return out


## The raw guide (deep copy), or {} for an unknown id.
static func get_guide(id: String) -> Dictionary:
	for g in _all():
		if str(g.id) == id:
			return (g as Dictionary).duplicate(true)
	return {}


static func has_guide(id: String) -> bool:
	return not get_guide(id).is_empty()


static func _v(a: Variant) -> Vector2:
	return Vector2(float(a[0]), float(a[1])) if a is Array and a.size() == 2 else Vector2.ZERO


## Polylines in the guide's own units (arcs and circles tessellated).
static func raw_polylines(g: Dictionary) -> Array[PackedVector2Array]:
	var out: Array[PackedVector2Array] = []
	for s in g.get("strokes", []):
		var pl := PackedVector2Array()
		match str(s.get("type", "")):
			"poly":
				for q in s.get("pts", []):
					pl.append(_v(q))
				if bool(s.get("closed", false)) and pl.size() > 2:
					pl.append(pl[0])
			"arc", "circle":
				var c := _v(s.c)
				var r := float(s.r)
				var a0 := 0.0 if s.type == "circle" else float(s.a0)
				var a1 := 360.0 if s.type == "circle" else float(s.a1)
				var n := maxi(2, ceili(absf(a1 - a0) / ARC_STEP_DEG))
				for i in n + 1:
					var a := deg_to_rad(lerpf(a0, a1, float(i) / n))
					pl.append(c + Vector2(cos(a), sin(a)) * r)
		if pl.size() >= 2:
			out.append(pl)
	return out


static func raw_bounds(g: Dictionary) -> Rect2:
	var r := Rect2()
	var first := true
	for pl in raw_polylines(g):
		for q in pl:
			if first:
				r = Rect2(q, Vector2.ZERO)
				first = false
			else:
				r = r.expand(q)
	return r


## Scale + offset that fits the guide centred inside a w x h rectangle at `origin`
## (margin = fraction left clear per side): {scale, offset}; p_out = p * scale + offset.
static func fit(g: Dictionary, w: float, h: float, margin := FIT_MARGIN, origin := Vector2.ZERO) -> Dictionary:
	var b := raw_bounds(g)
	var bw := maxf(b.size.x, 0.0001)
	var bh := maxf(b.size.y, 0.0001)
	var sc := minf(w * (1.0 - 2.0 * margin) / bw, h * (1.0 - 2.0 * margin) / bh)
	var off := origin + Vector2(w, h) * 0.5 - (b.position + b.size * 0.5) * sc
	return {"scale": sc, "offset": off}


## Everything the canvas needs for one guide in a w x h panel (inches):
## {lines: Array[PackedVector2Array], fills: Array[PackedVector2Array], snaps: PackedVector2Array}.
## Snap points are the true vertices (poly corners, arc ends, circle centres) plus every
## crossing between strokes.
static func build(id: String, w: float, h: float) -> Dictionary:
	var g := get_guide(id)
	var out := {"lines": [] as Array[PackedVector2Array], "fills": [] as Array[PackedVector2Array], "snaps": PackedVector2Array()}
	if g.is_empty():
		return out
	var t := fit(g, w, h)
	var sc: float = t.scale
	var off: Vector2 = t.offset
	for pl in raw_polylines(g):
		var q := PackedVector2Array()
		for p in pl:
			q.append(p * sc + off)
		out.lines.append(q)
	for f in g.get("fills", []):
		var q := PackedVector2Array()
		for p in f:
			q.append(_v(p) * sc + off)
		if q.size() >= 3:
			out.fills.append(q)
	var pts := PackedVector2Array()
	var add := func(p: Vector2) -> void:
		for e in pts:
			if e.distance_squared_to(p) < 1e-6:
				return
		pts.append(p)
	for s in g.get("strokes", []):
		match str(s.get("type", "")):
			"poly":
				for p in s.get("pts", []):
					add.call(_v(p) * sc + off)
			"arc":
				var c := _v(s.c)
				for a in [float(s.a0), float(s.a1)]:
					add.call((c + Vector2(cos(deg_to_rad(a)), sin(deg_to_rad(a))) * float(s.r)) * sc + off)
				add.call(c * sc + off)
			"circle":
				add.call(_v(s.c) * sc + off)
	var lines: Array[PackedVector2Array] = out.lines
	for i in lines.size():
		for j in range(i + 1, lines.size()):
			for a in lines[i].size() - 1:
				for b in lines[j].size() - 1:
					var x: Variant = Geometry2D.segment_intersects_segment(lines[i][a], lines[i][a + 1], lines[j][b], lines[j][b + 1])
					if x != null:
						add.call(x)
	out.snaps = pts
	return out


## Thumbnail drawing helper: polylines fitted into a pixel rect (Y flipped to screen down).
static func thumb_lines(id: String, rect: Rect2) -> Array[PackedVector2Array]:
	var out: Array[PackedVector2Array] = []
	var g := get_guide(id)
	if g.is_empty():
		return out
	var t := fit(g, rect.size.x, rect.size.y, 0.1)
	for pl in raw_polylines(g):
		var q := PackedVector2Array()
		for p in pl:
			var v: Vector2 = p * float(t.scale) + t.offset
			q.append(Vector2(rect.position.x + v.x, rect.position.y + rect.size.y - v.y))
		out.append(q)
	return out


static func thumb_fills(id: String, rect: Rect2) -> Array[PackedVector2Array]:
	var out: Array[PackedVector2Array] = []
	var g := get_guide(id)
	if g.is_empty():
		return out
	var t := fit(g, rect.size.x, rect.size.y, 0.1)
	for f in g.get("fills", []):
		var q := PackedVector2Array()
		for p in f:
			var v: Vector2 = _v(p) * float(t.scale) + t.offset
			q.append(Vector2(rect.position.x + v.x, rect.position.y + rect.size.y - v.y))
		out.append(q)
	return out
