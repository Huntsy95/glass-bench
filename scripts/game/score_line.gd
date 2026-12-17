class_name ScoreLine
extends RefCounted
## Pure scoring math for the Score & Break cut minigame (CutMinigame). Inches throughout,
## sheet frame (Y-down, grain along +X). No nodes, no globals: everything here is testable headless.
##
## Vocabulary
##   edge    - one run of the piece outline between two corners (a PackedVector2Array polyline)
##   sample  - {"s": arc length along the score, "dev": distance from the pattern line,
##             "pressure": 0..1, "st": ST_OK / ST_LIGHT / ST_CRUSH}
##   gap     - a stretch where pressure was too light, so the wheel skipped (Vector2(s0, s1))
##   relief  - an extra straight score from an inside curve out to the sheet edge

const TOL := 1.0 / 16.0          ## drift beyond this costs accuracy (artisan)
const CORNER_DEG := 28.0          ## a turn sharper than this splits the outline into edges
const RELIEF_MIN_SAGITTA := 0.15  ## inside curves shallower than this need no relief
const STRAIGHT_RATIO := 0.035     ## sagitta / chord below this reads as a straight edge

const ST_OK := 0
const ST_LIGHT := 1
const ST_CRUSH := 2

## Break timing: a release at or past this fraction of the tension meter is a clean "on the peak"
## snap. Widened from 0.9 so the slower pliers slider has a slightly roomier good window.
const PEAK_ZONE := 0.86

## Cursor gauge (signal-strength bars beside the cutter tip). Inside the band but within this
## fraction of the half-band from either edge reads as "near the edge" (yellow, 2 bars).
const GAUGE_EDGE_FRAC := 0.3
const GAUGE_RED := 1     ## 1 bar: outside the band (skipping or crushing)
const GAUGE_YELLOW := 2  ## 2 bars: in the band but close to an edge
const GAUGE_GREEN := 3   ## 3 bars: sweet zone

const GRADE_S := 90.0
const GRADE_A := 78.0
const GRADE_B := 62.0

const TOOL_RUNNING := "running"
const TOOL_GROZING := "grozing"


# --- polyline basics -------------------------------------------------------------------------

static func polyline_length(poly: PackedVector2Array) -> float:
	var l := 0.0
	for i in poly.size() - 1:
		l += poly[i].distance_to(poly[i + 1])
	return l


## Closest point on the polyline. Returns {"dist", "s" (arc length to it), "point", "seg"}.
static func project_on_polyline(p: Vector2, poly: PackedVector2Array) -> Dictionary:
	var best := INF
	var best_s := 0.0
	var best_pt := poly[0] if poly.size() > 0 else Vector2.ZERO
	var best_seg := 0
	var acc := 0.0
	if poly.size() == 1:
		return {"dist": p.distance_to(poly[0]), "s": 0.0, "point": poly[0], "seg": 0}
	for i in poly.size() - 1:
		var a := poly[i]
		var b := poly[i + 1]
		var q := Geometry2D.get_closest_point_to_segment(p, a, b)
		var d := p.distance_to(q)
		if d < best - 1e-9:
			best = d
			best_s = acc + a.distance_to(q)
			best_pt = q
			best_seg = i
		acc += a.distance_to(b)
	return {"dist": best, "s": best_s, "point": best_pt, "seg": best_seg}


static func distance_to_polyline(p: Vector2, poly: PackedVector2Array) -> float:
	return float(project_on_polyline(p, poly)["dist"])


static func point_at(poly: PackedVector2Array, s: float) -> Vector2:
	if poly.is_empty():
		return Vector2.ZERO
	var acc := 0.0
	for i in poly.size() - 1:
		var l := poly[i].distance_to(poly[i + 1])
		if acc + l >= s and l > 0.0:
			return poly[i].lerp(poly[i + 1], clampf((s - acc) / l, 0.0, 1.0))
		acc += l
	return poly[poly.size() - 1]


static func tangent_at(poly: PackedVector2Array, s: float) -> Vector2:
	var acc := 0.0
	for i in poly.size() - 1:
		var l := poly[i].distance_to(poly[i + 1])
		if acc + l >= s and l > 0.0:
			return (poly[i + 1] - poly[i]) / l
		acc += l
	if poly.size() >= 2:
		return (poly[poly.size() - 1] - poly[poly.size() - 2]).normalized()
	return Vector2.RIGHT


## Sub-polyline between arc lengths s0 and s1 (used to draw remaining guide / gaps).
static func sub_polyline(poly: PackedVector2Array, s0: float, s1: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	if poly.size() < 2 or s1 <= s0:
		return out
	out.append(point_at(poly, s0))
	var acc := 0.0
	for i in range(1, poly.size()):
		acc += poly[i - 1].distance_to(poly[i])
		if acc > s0 and acc < s1:
			out.append(poly[i])
	out.append(point_at(poly, s1))
	return out


# --- accuracy, gaps, crush -------------------------------------------------------------------

## 1.0 inside the tolerance, falling linearly to 0 at twice the tolerance.
static func sample_accuracy(dev: float, tol := TOL) -> float:
	if dev <= tol:
		return 1.0
	return clampf(1.0 - (dev - tol) / tol, 0.0, 1.0)


static func pressure_state(pressure: float, low: float, high: float) -> int:
	if pressure < low:
		return ST_LIGHT
	if pressure > high:
		return ST_CRUSH
	return ST_OK


## Cursor gauge reading: {"bars": 1..3, "dir": correction}. dir is +1 = press harder (too light /
## close to the light edge), -1 = ease off (too heavy / close to the crush edge), 0 = hold steady.
static func gauge_state(pressure: float, low: float, high: float, edge_frac := GAUGE_EDGE_FRAC) -> Dictionary:
	if pressure < low:
		return {"bars": GAUGE_RED, "dir": 1}
	if pressure > high:
		return {"bars": GAUGE_RED, "dir": -1}
	var margin := (high - low) * 0.5 * edge_frac
	if pressure - low < margin:
		return {"bars": GAUGE_YELLOW, "dir": 1}
	if high - pressure < margin:
		return {"bars": GAUGE_YELLOW, "dir": -1}
	return {"bars": GAUGE_GREEN, "dir": 0}


## Runs of light-pressure samples, as arc-length intervals Vector2(s0, s1). Each run is widened
## to its neighbouring good samples, since the wheel skipped somewhere between them.
static func find_gaps(samples: Array, low: float) -> Array:
	var gaps: Array = []
	var n := samples.size()
	var i := 0
	while i < n:
		if _is_light(samples[i], low):
			var j := i
			while j + 1 < n and _is_light(samples[j + 1], low):
				j += 1
			var s0 := float(samples[maxi(i - 1, 0)]["s"])
			var s1 := float(samples[mini(j + 1, n - 1)]["s"])
			gaps.append(Vector2(minf(s0, s1), maxf(s0, s1)))
			i = j + 1
		else:
			i += 1
	return gaps


## Samples recorded in game carry "st" (judged against the drifting band at that moment);
## plain {s, pressure} samples are judged against the fixed threshold.
static func _is_light(smp: Dictionary, low: float) -> bool:
	if smp.has("st"):
		return int(smp["st"]) == ST_LIGHT
	return float(smp["pressure"]) < low


static func gap_length(gaps: Array) -> float:
	var l := 0.0
	for g in gaps:
		l += (g as Vector2).y - (g as Vector2).x
	return l


static func gap_fraction(gaps: Array, length: float) -> float:
	return clampf(gap_length(gaps) / maxf(length, 1e-6), 0.0, 1.0)


## Number of separate over-pressure events (each one crushes and throws chips).
static func count_crush(samples: Array, high: float) -> int:
	var c := 0
	var prev := false
	for smp in samples:
		var now: bool = int(smp["st"]) == ST_CRUSH if smp.has("st") else float(smp["pressure"]) > high
		if now and not prev:
			c += 1
		prev = now
	return c


## Mean sample accuracy; light (skipped) samples score zero, as nothing was scored there.
static func mean_accuracy(samples: Array, tol := TOL) -> float:
	if samples.is_empty():
		return 0.0
	var t := 0.0
	for smp in samples:
		if int(smp.get("st", ST_OK)) == ST_LIGHT:
			continue
		# "jdev" = judged deviation (outline samples judged against the grind allowance band);
		# falls back to the raw distance from the score line.
		t += sample_accuracy(float(smp.get("jdev", smp["dev"])), tol)
	return t / samples.size()


# --- piece analysis ----------------------------------------------------------------------------

static func signed_area(poly: PackedVector2Array) -> float:
	var a := 0.0
	var n := poly.size()
	for i in n:
		var p := poly[i]
		var q := poly[(i + 1) % n]
		a += p.x * q.y - q.x * p.y
	return a * 0.5


static func clean_polygon(poly: PackedVector2Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for p in poly:
		if out.is_empty() or out[out.size() - 1].distance_to(p) > 1e-5:
			out.append(p)
	if out.size() > 2 and out[0].distance_to(out[out.size() - 1]) <= 1e-5:
		out.remove_at(out.size() - 1)
	return out


## Indices of polygon vertices where the outline turns sharper than corner_deg.
static func corner_indices(poly: PackedVector2Array, corner_deg := CORNER_DEG) -> PackedInt32Array:
	var out := PackedInt32Array()
	var n := poly.size()
	for i in n:
		var a := poly[(i - 1 + n) % n]
		var b := poly[i]
		var c := poly[(i + 1) % n]
		var d1 := (b - a).normalized()
		var d2 := (c - b).normalized()
		if absf(rad_to_deg(d1.angle_to(d2))) > corner_deg:
			out.append(i)
	return out


## Splits a closed outline into edges at its corners. Smooth outlines (circles) get three edges.
static func split_edges(poly: PackedVector2Array, corner_deg := CORNER_DEG) -> Array:
	var n := poly.size()
	var corners := corner_indices(poly, corner_deg)
	if corners.size() < 2:
		corners = PackedInt32Array([0, n / 3, (2 * n) / 3])
	var edges: Array = []
	for k in corners.size():
		var i0 := corners[k]
		var i1 := corners[(k + 1) % corners.size()]
		var pts := PackedVector2Array()
		var i := i0
		pts.append(poly[i])
		while i != i1:
			i = (i + 1) % n
			pts.append(poly[i])
		edges.append(pts)
	return edges


## {"kind": "straight"|"convex"|"concave", "sagitta", "chord", "radius", "tightness" (1/radius)}.
## Concave = the edge bulges into the piece (an inside curve). Uses the orientation of the closed
## loop edge+chord against the piece's own orientation.
static func classify_edge(pts: PackedVector2Array, piece_area_sign: float) -> Dictionary:
	var a := pts[0]
	var b := pts[pts.size() - 1]
	var chord := a.distance_to(b)
	var sag := 0.0
	for p in pts:
		sag = maxf(sag, Geometry2D.get_closest_point_to_segment(p, a, b).distance_to(p))
	var info := {"chord": chord, "sagitta": sag, "radius": INF, "tightness": 0.0, "kind": "straight"}
	if pts.size() < 3 or sag < STRAIGHT_RATIO * chord + 0.01:
		return info
	var loop_area := signed_area(pts)
	info["kind"] = "convex" if signf(loop_area) == signf(piece_area_sign) else "concave"
	var r := chord * chord / (8.0 * sag) + sag * 0.5
	info["radius"] = r
	info["tightness"] = 1.0 / r
	return info


static func is_concave_edge(pts: PackedVector2Array, piece: PackedVector2Array) -> bool:
	return classify_edge(pts, signed_area(piece))["kind"] == "concave"


static func concave_edges(piece: PackedVector2Array) -> Array:
	var poly := clean_polygon(piece)
	var sgn := signed_area(poly)
	var out: Array = []
	var edges := split_edges(poly)
	for i in edges.size():
		if classify_edge(edges[i], sgn)["kind"] == "concave":
			out.append(i)
	return out


static func needs_relief(info: Dictionary) -> bool:
	return info["kind"] == "concave" and float(info["sagitta"]) >= RELIEF_MIN_SAGITTA


static func relief_count(sagitta: float) -> int:
	if sagitta < 0.5:
		return 1
	if sagitta < 1.4:
		return 2
	return 3


## Distance along `dir` from `p` (inside the rect) to the rect boundary.
static func ray_to_rect(p: Vector2, dir: Vector2, rect: Rect2) -> float:
	var t := INF
	if dir.x > 1e-6:
		t = minf(t, (rect.end.x - p.x) / dir.x)
	elif dir.x < -1e-6:
		t = minf(t, (rect.position.x - p.x) / dir.x)
	if dir.y > 1e-6:
		t = minf(t, (rect.end.y - p.y) / dir.y)
	elif dir.y < -1e-6:
		t = minf(t, (rect.position.y - p.y) / dir.y)
	return maxf(t, 0.0)


## Straight relief scores from an inside curve out to the sheet edge. They leave through the
## curve's opening (the chord's outward side) and fan apart slightly so they never cross.
static func relief_lines(edge: PackedVector2Array, piece: PackedVector2Array, sheet: Rect2, count: int) -> Array:
	var out: Array = []
	var length := polyline_length(edge)
	var a := edge[0]
	var b := edge[edge.size() - 1]
	var t_chord := (b - a).normalized()
	var n_chord := t_chord.orthogonal()
	var mid := point_at(edge, length * 0.5)
	if Geometry2D.is_point_in_polygon(mid + n_chord * 0.05, piece):
		n_chord = -n_chord
	for k in count:
		var f := float(k + 1) / float(count + 1)
		var p := point_at(edge, length * f)
		var dir := (n_chord + t_chord * (f - 0.5) * 0.9).normalized()
		var t := ray_to_rect(p, dir, sheet)
		if t > 0.05:
			out.append(PackedVector2Array([p, p + dir * t]))
	return out


## Full analysis: Array of edge dicts {pts, length, kind, sagitta, radius, tightness, needs_relief,
## reliefs (Array of 2-point polylines), tool (recommended)}.
static func analyze_piece(piece: PackedVector2Array, sheet: Rect2) -> Array:
	var poly := clean_polygon(piece)
	var sgn := signed_area(poly)
	var out: Array = []
	for pts in split_edges(poly):
		var info := classify_edge(pts, sgn)
		info["pts"] = pts
		info["length"] = polyline_length(pts)
		info["needs_relief"] = needs_relief(info)
		info["reliefs"] = relief_lines(pts, poly, sheet, relief_count(info["sagitta"])) if info["needs_relief"] else []
		info["tool"] = recommended_tool(info["kind"], info["tightness"])
		out.append(info)
	return out


static func recommended_tool(kind: String, tightness: float) -> String:
	if kind == "concave" or (kind == "convex" and tightness > 0.66):
		return TOOL_GROZING
	return TOOL_RUNNING


# --- grind allowance ---------------------------------------------------------------------------

## Outward unit normal of segment a->b of the closed outline `poly` (by an inside test).
static func outward_normal(a: Vector2, b: Vector2, poly: PackedVector2Array) -> Vector2:
	var t := (b - a).normalized()
	var n := t.orthogonal()
	var mid := (a + b) * 0.5
	if Geometry2D.is_point_in_polygon(mid + n * 0.01, poly) and not Geometry2D.is_point_in_polygon(mid - n * 0.01, poly):
		n = -n
	return n


## The edge polyline `pts` of outline `poly` pushed outward by `d` (mitered at inner vertices,
## the miter capped at 2x). Its ends move along their own segment's normal, so each edge's score
## line runs parallel to its pattern line and corners keep their shape for split_edges.
static func offset_edge(pts: PackedVector2Array, poly: PackedVector2Array, d: float) -> PackedVector2Array:
	if d <= 0.0 or pts.size() < 2:
		return pts.duplicate()
	var seg_n: Array = []
	var flip := 1.0
	# one orientation for the whole edge: decide from its longest segment
	var best := 0
	for i in pts.size() - 1:
		if pts[i].distance_squared_to(pts[i + 1]) > pts[best].distance_squared_to(pts[best + 1]):
			best = i
	var nb := outward_normal(pts[best], pts[best + 1], poly)
	if nb.dot((pts[best + 1] - pts[best]).normalized().orthogonal()) < 0.0:
		flip = -1.0
	for i in pts.size() - 1:
		var t := (pts[i + 1] - pts[i])
		seg_n.append(t.normalized().orthogonal() * flip if t.length() > 1e-9 else nb)
	var out := PackedVector2Array()
	for i in pts.size():
		var n: Vector2
		if i == 0:
			n = seg_n[0]
		elif i == pts.size() - 1:
			n = seg_n[seg_n.size() - 1]
		else:
			var m: Vector2 = (seg_n[i - 1] + seg_n[i])
			if m.length() < 1e-6:
				m = seg_n[i]
			m = m.normalized()
			n = m / maxf(0.5, m.dot(seg_n[i]))
		out.append(pts[i] + n * d)
	return out


## Signed distance from the closed outline `poly`: positive outside, negative inside.
static func signed_distance(p: Vector2, poly: PackedVector2Array) -> float:
	var ring := poly.duplicate()
	if ring.size() > 0:
		ring.append(ring[0])
	var d := distance_to_polyline(p, ring)
	return -d if Geometry2D.is_point_in_polygon(p, poly) else d


## Judged deviation of an outline sample from its signed distance `sd` to the pattern line.
## The fine band runs from u = -max(0, tol - allowance) to allowance + tol: anywhere in it is free
## (scored on the score line or wandered into the padding). Outside, it reads as tol + overshoot,
## so sample_accuracy falls off over one more tol as before. allowance 0 gives the old rule.
static func judged_dev(sd: float, allowance: float, tol: float) -> float:
	var lo := -maxf(0.0, tol - allowance)
	var hi := allowance + tol
	if sd < lo:
		return tol + (lo - sd)
	if sd > hi:
		return tol + (sd - hi)
	return 0.0


## Where a sample landed: "undercut" (past the pattern line), "proud" (out past the band) or "ok".
static func allowance_zone(sd: float, allowance: float, tol: float) -> String:
	if sd < -maxf(0.0, tol - allowance):
		return "undercut"
	if sd > allowance + tol:
		return "proud"
	return "ok"


# --- blowout -----------------------------------------------------------------------------------

## Chance (0..0.95) that breaking this score blows out (cracks into the piece).
## Keys (all optional): gap_fraction, crush, restarts, backtracks, kind, tightness, needs_relief,
## relief_done, tool_ok, timing (0..1, 1 = released exactly at the peak).
static func blowout_probability(f: Dictionary) -> float:
	var p := 0.0
	p += float(f.get("gap_fraction", 0.0)) * 1.4
	p += int(f.get("crush", 0)) * 0.04
	p += int(f.get("restarts", 0)) * 0.06 + int(f.get("backtracks", 0)) * 0.04
	var tight := float(f.get("tightness", 0.0))
	var kind := String(f.get("kind", "straight"))
	var relief_done := bool(f.get("relief_done", false))
	if kind == "concave":
		var w_done := Tuning.get_f("cut.blowout_relief_done", 0.25)
		var w_none := Tuning.get_f("cut.blowout_no_relief", 0.6)
		var w_miss := Tuning.get_f("cut.blowout_missing_relief", 0.18)
		var needs := bool(f.get("needs_relief", false))
		if f.has("relief_count") and needs:
			var r0 := tight * w_none + w_miss
			var r_rec := maxf(0.0, tight - 0.4) * w_done
			p += relief_curve(int(f["relief_count"]), int(f.get("relief_rec", 1)), r0, r_rec)
		else:
			p += maxf(0.0, tight - 0.4) * w_done if relief_done else tight * w_none
			if needs and not relief_done:
				p += w_miss
	elif kind == "convex":
		p += maxf(0.0, tight - 0.5) * 0.2
	if not bool(f.get("tool_ok", true)):
		p += 0.15
	p += maxf(0.0, PEAK_ZONE - float(f.get("timing", 1.0))) * 0.9
	return clampf(p, 0.0, 0.95)


## Inside-curve blowout term after `n` relief scores on that curve. `rec` is the suggested count
## (relief_count); r0 the risk with none, r_rec the risk at the suggested count. Each relief lowers
## it with diminishing returns: up to rec it eases from r0 to r_rec, past rec every extra relief
## takes RELIEF_DECAY of what is left down toward the floor r_rec * RELIEF_FLOOR. Unlimited reliefs
## are allowed; once another one would gain under 0.5 points the risk counts as minimized.
const RELIEF_DECAY := 0.5   ## TUNING: cut.relief_decay
const RELIEF_FLOOR := 0.3   ## TUNING: cut.relief_floor (fraction of the suggested-count risk)
const RELIEF_MAX := 12      ## most relief scores per inside curve (TUNING: cut.relief_max)


static func relief_curve(n: int, rec: int, r0: float, r_rec: float) -> float:
	rec = maxi(rec, 1)
	if n <= 0:
		return r0
	if n < rec:
		var u := 1.0 - float(n) / float(rec)
		return r0 + (r_rec - r0) * (1.0 - u * u)
	var floor_v := r_rec * Tuning.get_f("cut.relief_floor", RELIEF_FLOOR)
	return floor_v + (r_rec - floor_v) * pow(Tuning.get_f("cut.relief_decay", RELIEF_DECAY), float(n - rec))


## True when one more relief on that curve would lower its risk by less than half a point.
static func relief_minimized(n: int, rec: int, r0: float, r_rec: float) -> bool:
	return relief_curve(n, rec, r0, r_rec) - relief_curve(n + 1, rec, r0, r_rec) < 0.005


static func roll_blowout(prob: float, rng: RandomNumberGenerator) -> bool:
	return rng.randf() < prob


# --- grading -----------------------------------------------------------------------------------

## stats: accuracy (mean sample accuracy 0..1), restarts, backtracks, crush,
## breaks (Array of {"q": timing 0..1, "clean": bool}), time, par (seconds).
static func compute_score(stats: Dictionary) -> Dictionary:
	var acc := 100.0 * float(stats.get("accuracy", 0.0))
	acc -= 4.0 * int(stats.get("restarts", 0)) + 3.0 * int(stats.get("backtracks", 0)) + 2.0 * int(stats.get("crush", 0))
	acc = clampf(acc, 0.0, 100.0)
	var breaks: Array = stats.get("breaks", [])
	var clean := 0
	var q_sum := 0.0
	for b in breaks:
		if bool(b.get("clean", false)):
			clean += 1
		q_sum += float(b.get("q", 0.0))
	var n := maxi(breaks.size(), 1)
	var avg_q := q_sum / n
	var break_bonus := 15.0 * float(clean) / n * clampf((avg_q - 0.5) / 0.45, 0.0, 1.0)
	var t := maxf(float(stats.get("time", 0.0)), 0.01)
	var time_bonus := 10.0 * clampf(float(stats.get("par", t)) / t, 0.0, 1.0)
	var total := snappedf(acc * 0.75 + break_bonus + time_bonus, 0.1)
	return {
		"accuracy": snappedf(acc, 0.1), "break_bonus": snappedf(break_bonus, 0.1),
		"time_bonus": snappedf(time_bonus, 0.1), "total": total, "grade": grade_for(total),
		"clean_breaks": clean, "breaks": breaks.size(), "avg_timing": avg_q,
	}


static func grade_for(total: float) -> String:
	if total >= Tuning.get_f("score.grade_s", GRADE_S):
		return "S"
	if total >= Tuning.get_f("score.grade_a", GRADE_A):
		return "A"
	if total >= Tuning.get_f("score.grade_b", GRADE_B):
		return "B"
	return "C"


## Perfect run (for unlocks): no skips, chips, re-scores or blowout, every relief taken,
## every snap on the peak, and near-perfect line accuracy.
static func is_perfect(r: Dictionary) -> bool:
	return (not bool(r.get("cracked", false)) and float(r.get("accuracy", 0.0)) >= 97.0
		and float(r.get("gap_in", 0.0)) <= 0.0 and int(r.get("crush", 0)) == 0
		and int(r.get("restarts", 0)) == 0 and int(r.get("backtracks", 0)) == 0
		and bool(r.get("relief_ok", true)) and float(r.get("min_timing", 0.0)) >= PEAK_ZONE
		and int(r.get("stock_cracks", 0)) == 0 and int(r.get("undercut_flaws", 0)) == 0)
