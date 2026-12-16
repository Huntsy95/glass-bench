class_name Hardware
extends RefCounted
## Hanging hardware for a finished panel: frame, hooks, chain (catenary drape), beads, stands.
## Units are inches, Y up, origin at the panel's bottom-left (same as ProjectData).
## All weights, ratings and prices come from data/hardware.json and are ESTIMATES.

const PATH := "res://data/hardware.json"
const EDGE_TOL := 0.06  ## a hook this close (inches) to the outline counts as on it
const APEX_SLACK := 1.04  ## chain legs are this much longer than the straight line to the nail
const STAND_SAFETY := 1.5  ## estimate: stands and suction cups are checked against weight x this

static var _data: Dictionary = {}


static func data() -> Dictionary:
	if _data.is_empty():
		var f := FileAccess.open(PATH, FileAccess.READ)
		if f != null:
			var parsed: Variant = JSON.parse_string(f.get_as_text())
			if parsed is Dictionary:
				_data = parsed
	return _data


static func find(list_key: String, id: String) -> Dictionary:
	for e in data().get(list_key, []):
		if e.get("id", "") == id:
			return e
	return {}


static func ids(list_key: String) -> Array:
	var out: Array = []
	for e in data().get(list_key, []):
		out.append(e.id)
	return out


# ---------- model ----------

static func default_model(w: float, h: float) -> Dictionary:
	var m := {
		"frame": "none",
		"hooks": [],
		"chain": {"style": "cable", "material": "brass", "length_in": 0.0, "link_count": 0,
			"link_thickness_in": 0.04, "link_size_in": 0.35, "apex": true,
			"beads": {"on": false, "style": "round", "color": "#3e8ed0", "every_n_links": 4, "size_in": 0.22}},
		"stand": "",
	}
	m.hooks = [make_hook("solder_loop", Vector2(w * 0.15, h)), make_hook("solder_loop", Vector2(w * 0.85, h))]
	var c: Dictionary = m.chain
	c.length_in = maxf(8.0, w * 0.85 * 1.15)
	c.link_count = derive_link_count(c)
	return m


static func make_hook(type: String, pos: Vector2) -> Dictionary:
	return {"type": type, "pos": pos, "size": float(find("hooks", type).get("default_size_in", 0.3))}


## The model as plain JSON types (positions as [x, y]); what ProjectData stores.
static func to_json(m: Dictionary) -> Dictionary:
	var out: Dictionary = m.duplicate(true)
	out.erase("_outline")  # runtime only (set_outline), always re-derived from the pieces
	for h in out.hooks:
		var p: Vector2 = h.pos
		h.pos = [p.x, p.y]
	return out


## Tolerant loader: missing keys fall back to defaults, so older projects open fine.
static func from_json(d: Dictionary, w: float, h: float) -> Dictionary:
	var m := default_model(w, h)
	if d.is_empty():
		return m
	m.frame = str(d.get("frame", m.frame))
	m.stand = str(d.get("stand", m.stand))
	if d.get("hooks") is Array:
		var hooks: Array = []
		for e in d.hooks:
			if e is Dictionary and e.get("pos") is Array and e.pos.size() == 2:
				hooks.append({"type": str(e.get("type", "solder_loop")),
					"pos": Vector2(float(e.pos[0]), float(e.pos[1])), "size": float(e.get("size", 0.3))})
		m.hooks = hooks
	if d.get("chain") is Dictionary:
		var c: Dictionary = m.chain
		var s: Dictionary = d.chain
		for k in ["style", "material"]:
			c[k] = str(s.get(k, c[k]))
		for k in ["length_in", "link_thickness_in", "link_size_in"]:
			c[k] = float(s.get(k, c[k]))
		c.apex = bool(s.get("apex", c.apex))
		c.link_count = int(s.get("link_count", 0))
		if s.get("beads") is Dictionary:
			var b: Dictionary = c.beads
			var sb: Dictionary = s.beads
			b.on = bool(sb.get("on", b.on))
			b.style = str(sb.get("style", b.style))
			b.color = str(sb.get("color", b.color))
			b.every_n_links = maxi(1, int(sb.get("every_n_links", b.every_n_links)))
			b.size_in = float(sb.get("size_in", b.size_in))
		if c.link_count <= 0:
			c.link_count = derive_link_count(c)
	return m


# ---------- chain geometry ----------

## Spacing between link centres: link size x the style's overlap factor.
static func pitch_in(chain: Dictionary) -> float:
	var st := find("chains", str(chain.get("style", "cable")))
	return maxf(0.02, float(chain.get("link_size_in", 0.35)) * float(st.get("pitch", 0.8)))


## Links needed to make length_in (derived from length / link pitch).
static func derive_link_count(chain: Dictionary) -> int:
	return maxi(1, roundi(float(chain.get("length_in", 0.0)) / pitch_in(chain)))


static func set_length(chain: Dictionary, length_in: float) -> void:
	chain.length_in = maxf(0.5, length_in)
	chain.link_count = derive_link_count(chain)


static func set_link_count(chain: Dictionary, n: int) -> void:
	chain.link_count = maxi(1, n)
	chain.length_in = chain.link_count * pitch_in(chain)


static func _solve_a(d: float, target: float) -> float:
	## 2a sinh(d / 2a) = target (> d); the left side falls as a grows. Bisect on a log scale.
	var lo := d / 200.0
	var hi := 1.0e5
	for _i in 100:
		var mid := sqrt(lo * hi)
		if 2.0 * mid * sinh(d / (2.0 * mid)) > target:
			lo = mid
		else:
			hi = mid
	return sqrt(lo * hi)


## Catenary through a and b whose arc length is `length`. Returns
## {taut, a (shape param), x0, d, len, flip, p0, p1}; positions via catenary_at().
static func catenary(a: Vector2, b: Vector2, length: float) -> Dictionary:
	var flip := a.x > b.x
	var p0 := b if flip else a
	var p1 := a if flip else b
	var d := maxf(absf(p1.x - p0.x), 0.02)
	var hh := p1.y - p0.y
	var straight := sqrt(d * d + hh * hh)
	var res := {"taut": true, "a": 1.0, "x0": 0.0, "d": d, "len": maxf(length, straight),
		"flip": flip, "p0": p0, "p1": p1, "straight": straight}
	if length <= straight * 1.0005 or length * length <= hh * hh:
		return res
	var target := sqrt(length * length - hh * hh)
	if target <= d * 1.0000001:
		return res
	var ca := _solve_a(d, target)
	res.taut = false
	res.a = ca
	res.len = length
	res.x0 = d / 2.0 - ca * asinh(hh / (2.0 * ca * sinh(d / (2.0 * ca))))
	return res


## Position and tangent angle (radians, Y up, pointing from a toward b) at arc length s.
static func catenary_at(c: Dictionary, s: float) -> Dictionary:
	var p0: Vector2 = c.p0
	var p1: Vector2 = c.p1
	var t := clampf(s, 0.0, c.len)
	var pos: Vector2
	var ang: float
	if c.taut:
		var dir := (p1 - p0)
		pos = p0 + dir * (t / c.len)
		ang = dir.angle()
	else:
		var ca: float = c.a
		var x0: float = c.x0
		var u: float = x0 + ca * asinh(t / ca + sinh(-x0 / ca))
		var y: float = ca * (cosh((u - x0) / ca) - cosh(x0 / ca))
		pos = Vector2(lerpf(p0.x, p1.x, u / c.d), p0.y + y)
		ang = atan2(sinh((u - x0) / ca), 1.0)
		if absf(p1.x - p0.x) < 0.02:
			ang = PI / 2.0 if sinh((u - x0) / ca) > 0.0 else -PI / 2.0
	if c.flip:
		# Arc length was measured from p0 (= original b); mirror back to a-to-b order.
		ang += PI
	return {"pos": pos, "angle": ang}


## Dense polyline of the drape (for drawing and length checks).
static func catenary_polyline(a: Vector2, b: Vector2, length: float, n := 64) -> PackedVector2Array:
	var c := catenary(a, b, length)
	var out := PackedVector2Array()
	for i in n + 1:
		var s: float = c.len * float(i) / float(n)
		if c.flip:
			s = c.len - s
		out.append(catenary_at(c, s).pos)
	return out


## Link centres and orientations along the drape from hook a to hook b:
## [{pos, angle, index}], count links spaced evenly along the arc.
static func chain_points(a: Vector2, b: Vector2, length: float, count: int) -> Array:
	var c := catenary(a, b, length)
	var out: Array = []
	count = maxi(1, count)
	for i in count:
		var s: float = c.len * (float(i) + 0.5) / float(count)
		if c.flip:
			s = c.len - s
		var e := catenary_at(c, s)
		out.append({"pos": e.pos, "angle": e.angle, "index": i})
	return out


## Where the wall nail sits when the chain hangs from it: above the hooks' midpoint,
## high enough that each leg is APEX_SLACK x the straight run.
static func apex_pos(a: Vector2, b: Vector2, length: float) -> Vector2:
	var mid := (a + b) / 2.0
	var half := length / 2.0
	var run := a.distance_to(b) / 2.0
	var leg := minf(half / APEX_SLACK, half)
	var up := sqrt(maxf(0.0, leg * leg - run * run))
	return Vector2(mid.x, maxf(a.y, b.y) + up)


## The full chain as links: from hook a up to the nail and down to hook b (apex),
## or a free drape between the hooks. Returns {points, legs: [[a, b, length]], apex}.
static func chain_path(m: Dictionary) -> Dictionary:
	var hooks: Array = m.hooks
	var out := {"points": [], "legs": [], "apex": Vector2.ZERO, "has_apex": false}
	if hooks.size() < 2:
		return out
	var a: Vector2 = hooks[0].pos
	var b: Vector2 = hooks[hooks.size() - 1].pos
	var c: Dictionary = m.chain
	var length: float = c.length_in
	var count: int = maxi(2, int(c.link_count))
	if c.get("apex", true):
		var p := apex_pos(a, b, length)
		out.apex = p
		out.has_apex = true
		var n1 := maxi(1, count / 2)
		var n2 := maxi(1, count - n1)
		out.legs = [[a, p, length / 2.0], [p, b, length / 2.0]]
		var l1 := chain_points(a, p, length / 2.0, n1)
		var l2 := chain_points(p, b, length / 2.0, n2)
		for e in l1:
			out.points.append(e)
		for e in l2:
			var q: Dictionary = e.duplicate()
			q.index = n1 + int(e.index)
			out.points.append(q)
	else:
		out.legs = [[a, b, length]]
		out.points = chain_points(a, b, length, count)
	return out


# ---------- frame, perimeter and hooks ----------

static func frame_width(m: Dictionary) -> float:
	return float(find("frames", str(m.get("frame", "none"))).get("width_in", 0.0))


## The panel's real outer edge (Pieces.outline of the pieces, inches, counter-clockwise), so hooks
## and chain anchors sit on the glass, not on the square canvas. Runtime only: not saved.
## An empty poly means "use the w x h rectangle".
static func set_outline(m: Dictionary, poly: PackedVector2Array) -> void:
	m["_outline"] = poly if poly.size() >= 3 else PackedVector2Array()


## Panel edge without the frame: the outline from set_outline(), else the w x h rectangle.
static func panel_outline(m: Dictionary, w: float, h: float) -> PackedVector2Array:
	var o: Variant = m.get("_outline")
	if o is PackedVector2Array and (o as PackedVector2Array).size() >= 3:
		return o
	return PackedVector2Array([Vector2.ZERO, Vector2(w, 0), Vector2(w, h), Vector2(0, h)])


## Outer edge (panel plus frame) as a polygon, counter-clockwise.
static func outer_outline(m: Dictionary, w: float, h: float) -> PackedVector2Array:
	var po := panel_outline(m, w, h)
	var fw := frame_width(m)
	if fw <= 0.0:
		return po
	for g in Geometry2D.offset_polygon(po, fw, Geometry2D.JOIN_MITER):
		if not Geometry2D.is_polygon_clockwise(g):
			return g
	return po


## Bounds of the outer outline (panel plus frame) in panel inches.
static func outer_rect(m: Dictionary, w: float, h: float) -> Rect2:
	var o := outer_outline(m, w, h)
	var r := Rect2(o[0], Vector2.ZERO)
	for p in o:
		r = r.expand(p)
	return r


## Vertices of poly where the edge turns by more than 20 degrees (where a corner hook can sit).
static func corners(poly: PackedVector2Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	var n := poly.size()
	for i in n:
		var d0 := (poly[i] - poly[(i - 1 + n) % n]).normalized()
		var d1 := (poly[(i + 1) % n] - poly[i]).normalized()
		if d0.angle_to(d1) > deg_to_rad(20.0) or d0.angle_to(d1) < -deg_to_rad(20.0):
			out.append(poly[i])
	return out if not out.is_empty() else poly


static func _nearest_on_poly(poly: PackedVector2Array, p: Vector2) -> Vector2:
	var best := poly[0]
	var bd := INF
	for i in poly.size():
		var q := Geometry2D.get_closest_point_to_segment(p, poly[i], poly[(i + 1) % poly.size()])
		var d := q.distance_squared_to(p)
		if d < bd:
			bd = d
			best = q
	return best


## Outward unit normal of the outer outline at (or nearest to) p; corners average both sides.
static func outward_normal(p: Vector2, m: Dictionary, w: float, h: float) -> Vector2:
	var poly := outer_outline(m, w, h)
	var n := Vector2.ZERO
	var bd := INF
	for i in poly.size():
		var a := poly[i]
		var b := poly[(i + 1) % poly.size()]
		var d := p.distance_to(Geometry2D.get_closest_point_to_segment(p, a, b))
		var nrm := Vector2((b - a).y, -(b - a).x).normalized()  # CCW: right of the edge is outside
		if d < bd - 1e-3:
			bd = d
			n = nrm
		elif absf(d - bd) <= 1e-3:
			n += nrm
	return n.normalized() if n != Vector2.ZERO else Vector2.UP


static func _poly_area(poly: PackedVector2Array) -> float:
	var s := 0.0
	for i in poly.size():
		s += poly[i].cross(poly[(i + 1) % poly.size()])
	return absf(s) * 0.5


static func _poly_perimeter(poly: PackedVector2Array) -> float:
	var l := 0.0
	for i in poly.size():
		l += poly[i].distance_to(poly[(i + 1) % poly.size()])
	return l


## Snap p to the panel's outer edge (or the frame's outer edge): the real outline when one is set
## (set_outline), else the rectangle. Corner hooks snap to the nearest corner of that outline.
static func snap_to_perimeter(p: Vector2, m: Dictionary, w: float, h: float, hook_type := "") -> Vector2:
	var poly := outer_outline(m, w, h)
	if str(find("hooks", hook_type).get("snap", "edge")) == "corner":
		var cs := corners(poly)
		var best := cs[0]
		for c in cs:
			if p.distance_to(c) < p.distance_to(best):
				best = c
		return best
	return _nearest_on_poly(poly, p)


static func on_perimeter(p: Vector2, m: Dictionary, w: float, h: float) -> bool:
	return snap_to_perimeter(p, m, w, h).distance_to(p) <= EDGE_TOL


## Human-readable problems; empty = fine.
static func validate(m: Dictionary, w: float, h: float) -> Array:
	var out: Array = []
	if find("frames", str(m.get("frame", ""))).is_empty():
		out.append("Unknown frame.")
	var hooks: Array = m.hooks
	var hooks_used: bool = str(m.stand) in ["", "suction_hook"]
	for i in hooks.size():
		var hk: Dictionary = hooks[i]
		if find("hooks", str(hk.type)).is_empty():
			out.append("Hook %d has an unknown type." % (i + 1))
			continue
		if not on_perimeter(hk.pos, m, w, h):
			out.append("Hook %d is not on the panel edge." % (i + 1))
		elif str(find("hooks", hk.type).get("snap", "")) == "corner" \
				and snap_to_perimeter(hk.pos, m, w, h, hk.type).distance_to(hk.pos) > EDGE_TOL:
			out.append("Hook %d (corner hook) must sit on a corner." % (i + 1))
		if hk.type == "zinc_corner" and m.frame != "zinc":
			out.append("Hook %d needs a zinc came frame." % (i + 1))
	if hooks_used:
		if hooks.size() < 2:
			out.append("A chain needs two hooks.")
		else:
			var c: Dictionary = m.chain
			var a: Vector2 = hooks[0].pos
			var b: Vector2 = hooks[hooks.size() - 1].pos
			var need := a.distance_to(b)
			if float(c.length_in) < need:
				out.append("Chain is too short: needs at least %.1f in." % need)
	if find("chains", str(m.chain.style)).is_empty() or find("materials", str(m.chain.material)).is_empty():
		out.append("Unknown chain style or material.")
	if m.chain.beads.on and int(m.chain.beads.every_n_links) < 1:
		out.append("Beads: every N links must be 1 or more.")
	if m.stand != "" and find("stands", str(m.stand)).is_empty():
		out.append("Unknown stand.")
	return out


# ---------- weight and hold check (all ESTIMATES) ----------

static func weight_lb(m: Dictionary, w: float, h: float) -> Dictionary:
	var d := data()
	var po := panel_outline(m, w, h)
	var glass := _poly_area(po) / 144.0 * float(d.get("glass_lb_per_sqft", 1.5)) * float(d.get("assembly_factor", 1.15))
	var perim_ft := _poly_perimeter(po) / 12.0
	var fr := float(find("frames", str(m.frame)).get("lb_per_ft", 0.0)) * perim_ft
	return {"glass": glass, "frame": fr, "total": glass + fr}


static func chain_rated_lb(chain: Dictionary) -> float:
	var st := find("chains", str(chain.style))
	var mat := find("materials", str(chain.material))
	var t_mm := float(chain.link_thickness_in) * 25.4
	return 6.0 * t_mm * t_mm * float(st.get("strength", 1.0)) * float(mat.get("strength", 1.0))


## Will it hold? {ok, weight_lb, rows: [{what, load, rated, need, ok}], notes, text}.
static func hold_check(m: Dictionary, w: float, h: float) -> Dictionary:
	var wt: float = weight_lb(m, w, h).total
	var sf := float(data().get("safety_factor", 3.0))
	var rows: Array = []
	var notes: Array = []
	var stand := find("stands", str(m.stand))
	var hooks: Array = m.hooks
	if m.stand != "" and not bool(stand.get("needs_chain", false)):
		rows.append(_row(str(stand.get("name", "Stand")), wt, float(stand.get("rated_lb", 0.0)), STAND_SAFETY))
		if w < h * float(stand.get("min_base_ratio", 0.0)):
			notes.append("Narrow panel on this stand may tip over.")
	else:
		if m.stand == "suction_hook":
			rows.append(_row(str(stand.name), wt, float(stand.rated_lb), STAND_SAFETY))
		var n := hooks.size()
		var loads: Array = []
		if n >= 2:
			loads = _end_loads(m, wt)
		elif n == 1:
			loads = [wt]
			notes.append("One hook: the chain needs a second hook.")
		else:
			notes.append("No hooks to hang from.")
		for i in loads.size():
			var hk: Dictionary = hooks[0 if i == 0 else hooks.size() - 1] if n >= 2 else hooks[0]
			rows.append(_row("Hook %d (%s)" % [i + 1, find("hooks", str(hk.type)).get("name", "?")],
				loads[i], float(find("hooks", str(hk.type)).get("rated_lb", 0.0)), sf))
		if n >= 2:
			var mx := 0.0
			for l in loads:
				mx = maxf(mx, l)
			rows.append(_row("Chain", mx, chain_rated_lb(m.chain), sf))
	var ok := true
	var lines: Array = ["Panel weight about %.1f lb (estimate)." % wt]
	for r in rows:
		ok = ok and r.ok
		lines.append("%s: load %.1f lb, rated about %.1f lb (needs %.1f) - %s" % [r.what, r.load, r.rated, r.need, "ok" if r.ok else "TOO WEAK"])
	for n2 in notes:
		lines.append(str(n2))
	lines.append("Ratings and weights are rough estimates.")
	return {"ok": ok and not rows.is_empty(), "weight_lb": wt, "rows": rows, "notes": notes, "text": "\n".join(lines)}


static func _row(what: String, load: float, rated: float, safety: float) -> Dictionary:
	return {"what": what, "load": load, "rated": rated, "need": load * safety, "ok": rated >= load * safety}


## Pull on each end hook: the panel's weight shared through the leg angles.
static func _end_loads(m: Dictionary, wt: float) -> Array:
	var hooks: Array = m.hooks
	var a: Vector2 = hooks[0].pos
	var b: Vector2 = hooks[hooks.size() - 1].pos
	var c: Dictionary = m.chain
	if c.get("apex", true):
		var p := apex_pos(a, b, c.length_in)
		var ua := (p - a).normalized()
		var ub := (p - b).normalized()
		# Ta*ua + Tb*ub = (0, wt)
		var det := ua.x * ub.y - ub.x * ua.y
		if absf(det) < 0.02:
			return [wt, wt]
		var ta := (0.0 * ub.y - ub.x * wt) / det
		var tb := (ua.x * wt - 0.0 * ua.y) / det
		return [absf(ta), absf(tb)]
	var cat := catenary(a, b, c.length_in)
	var sa := 1.0
	var sb := 1.0
	if not cat.taut:
		var ca: float = cat.a
		sa = absf(tanh_slope(-cat.x0 / ca))
		sb = absf(tanh_slope((cat.d - cat.x0) / ca))
	var th_a := maxf(0.05, sin(atan(sa)))
	var th_b := maxf(0.05, sin(atan(sb)))
	return [wt / 2.0 / th_a, wt / 2.0 / th_b]


static func tanh_slope(z: float) -> float:
	return sinh(z)


## Rough shopping estimate for the hardware (ESTIMATE), dollars.
static func price_estimate(m: Dictionary, w: float, h: float) -> float:
	var total := 0.0
	for hk in m.hooks:
		total += float(find("hooks", str(hk.type)).get("price", 0.0))
	var fr := find("frames", str(m.frame))
	total += float(fr.get("price_per_ft", 0.0)) * _poly_perimeter(panel_outline(m, w, h)) / 12.0
	if m.stand != "":
		total += float(find("stands", str(m.stand)).get("price", 0.0))
	if str(m.stand) in ["", "suction_hook"]:
		var st := find("chains", str(m.chain.style))
		var mat := find("materials", str(m.chain.material))
		total += float(st.get("price_per_ft", 0.0)) * float(mat.get("price_mult", 1.0)) * float(m.chain.length_in) / 12.0
		if m.chain.beads.on:
			var every := maxi(1, int(m.chain.beads.every_n_links))
			total += floorf(float(m.chain.link_count) / every) * float(find("beads", str(m.chain.beads.style)).get("price_each", 0.2))
	return total
