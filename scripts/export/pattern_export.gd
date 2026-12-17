extends RefCounted
## Printable pattern export: 1:1 SVG, tiled SVG pages and a minimal vector PDF.
## All geometry is in inches; the project uses Y up, output uses Y down (flipped here).
##
## opts (all optional): numbers (true), labels (false), calibration (true), title (true),
## date (""), glass_names ({piece_index: name}), glass_colors ({piece_index: Color}),
## fill ("none" | "tint" | "hatch" | "outline", default "none"); pages also take margin, overlap, landscape (-1 auto, 0, 1).
## labels = glass key: pieces carry their number plus a short code ("A"); names live in a fixed-size key
## (below the design on a single sheet, or on its own final page when the print is tiled or it does not fit).

const HAIRLINE := 0.01
const DEFAULT_MARGIN := 0.25  ## most printers cannot print closer to the edge; 8x8 then fits one Letter page
const PAPERS := {"letter": Vector2(8.5, 11.0), "ledger": Vector2(11.0, 17.0)}
const FONT_FAMILY := "Helvetica, Arial, sans-serif"
const FILL_MODES := ["none", "tint", "hatch", "outline"]
const TINT_ALPHA := 0.14      ## light tint: ~14% of the glass colour
const OUTLINE_ALPHA := 0.65   ## inner colour band
const OUTLINE_BAND := 0.08    ## inches, just inside the cut line
const HATCH_W := 0.5 / 72.0   ## 0.5 pt
const HATCH_GAP := 0.14       ## inches between hatch lines
const KEY_PT := 8.5           ## key text size in points, never scaled with the design
const KEY_HEAD_PT := 10.0
const URL_PT := 6.5           ## product link under a key row
const TB_PT := 6.5            ## title block text
const TB_HEAD_PT := 8.0
const FOOTER_H := 0.42        ## band under the design on every page for the title block
const CAL_SIZE := Vector2(1.3, 1.42)  ## calibration block: 1 in square plus its note
const BRAND := "Made with Glass Bench"


# ---------------------------------------------------------------- numbering

## Returns {"points": Array[Vector2] (label point per piece), "number": Array[int] (1-based per piece index)}.
static func piece_info(pieces: Array) -> Dictionary:
	var pts: Array[Vector2] = []
	for pc in pieces:
		pts.append(label_point(pc.poly, pc.get("centroid", Vector2.ZERO), pc.get("holes", [])))
	var order: Array[int] = []
	for i in pieces.size():
		order.append(i)
	order.sort_custom(func(a: int, b: int) -> bool:
		if pts[a].y != pts[b].y:
			return pts[a].y > pts[b].y
		return pts[a].x < pts[b].x)
	# Group into rows (top to bottom), then left to right inside each row.
	var tol := 0.5
	if pieces.size() > 0:
		var areas: Array = []
		for pc in pieces:
			areas.append(float(pc.area))
		areas.sort()
		tol = maxf(0.1, 0.35 * sqrt(areas[areas.size() / 2]))
	var rows: Array = []
	for i in order:
		if rows.is_empty() or rows[-1][0] - pts[i].y > tol:
			rows.append([pts[i].y, [i]])
		else:
			rows[-1][1].append(i)
	var number: Array[int] = []
	number.resize(pieces.size())
	var n := 1
	for r in rows:
		var ids: Array = r[1]
		ids.sort_custom(func(a: int, b: int) -> bool: return pts[a].x < pts[b].x)
		for i in ids:
			number[i] = n
			n += 1
	return {"points": pts, "number": number}


static func _inside(p: Vector2, poly: PackedVector2Array, holes: Array) -> bool:
	if not Geometry2D.is_point_in_polygon(p, poly):
		return false
	for h in holes:
		if Geometry2D.is_point_in_polygon(p, h):
			return false
	return true


static func _edge_dist(p: Vector2, poly: PackedVector2Array, holes: Array) -> float:
	var d := INF
	for ring in [poly] + holes:
		var n: int = ring.size()
		for i in n:
			d = minf(d, Geo.dist_point_segment(p, ring[i], ring[(i + 1) % n]))
	return d


## A point inside `poly` and outside every hole, as far from the edges as a grid scan finds.
static func label_point(poly: PackedVector2Array, c: Vector2, holes: Array = []) -> Vector2:
	if poly.size() < 3:
		return c
	if _inside(c, poly, holes):
		return c
	var lo := poly[0]
	var hi := poly[0]
	for q in poly:
		lo = Vector2(minf(lo.x, q.x), minf(lo.y, q.y))
		hi = Vector2(maxf(hi.x, q.x), maxf(hi.y, q.y))
	const N := 24
	var best := c
	var best_d := -1.0
	for iy in N:
		for ix in N:
			var p := lo + (hi - lo) * Vector2((ix + 0.5) / N, (iy + 0.5) / N)
			if not _inside(p, poly, holes):
				continue
			var d := _edge_dist(p, poly, holes)
			if d > best_d:
				best_d = d
				best = p
	return best


# ---------------------------------------------------------------- tiling

## Returns {"tiles": Array[Rect2], "landscape": bool, "paper": Vector2 (as oriented), "cols", "rows"}.
## Tiles are ordered row by row from the TOP of the panel (A1, A2, ... B1, ...).
static func page_layout(panel_w: float, panel_h: float, paper := "letter", margin_in := DEFAULT_MARGIN, overlap_in := 0.5, landscape := -1, footer_in := 0.0) -> Dictionary:
	var base: Vector2 = PAPERS.get(paper, PAPERS.letter)
	var best: Dictionary = {}
	var orients: Array = [false, true] if landscape < 0 else [landscape == 1]
	if landscape < 0 and panel_w > panel_h:
		orients = [true, false]
	for ls in orients:
		var pp: Vector2 = Vector2(base.y, base.x) if ls else base
		var pw := pp.x - 2.0 * margin_in
		var ph := pp.y - 2.0 * margin_in - footer_in
		var cols := _count(panel_w, pw, overlap_in)
		var rows := _count(panel_h, ph, overlap_in)
		if best.is_empty() or cols * rows < best.cols * best.rows:
			best = {"landscape": ls, "paper": pp, "cols": cols, "rows": rows, "pw": pw, "ph": ph}
	var tiles: Array[Rect2] = []
	for r in best.rows:
		var y_top: float = panel_h - r * (best.ph - overlap_in)
		var y0 := maxf(0.0, y_top - best.ph)
		for c in best.cols:
			var x0: float = c * (best.pw - overlap_in)
			tiles.append(Rect2(x0, y0, minf(best.pw, panel_w - x0), y_top - y0))
	best["tiles"] = tiles
	return best


static func _count(total: float, page: float, overlap: float) -> int:
	if total <= page + 1e-6:
		return 1
	return int(ceil((total - overlap) / (page - overlap) - 1e-6))


static func tiles(panel_w: float, panel_h: float, paper := "letter", margin_in := DEFAULT_MARGIN, overlap_in := 0.5, landscape := -1, footer_in := 0.0) -> Array[Rect2]:
	return page_layout(panel_w, panel_h, paper, margin_in, overlap_in, landscape, footer_in).tiles


# ---------------------------------------------------------------- scene building

## ctx: {ox, oy} map project (x, y) to output (ox + x, oy - y).
static func _pt(ctx: Dictionary, p: Vector2) -> Vector2:
	return Vector2(ctx.ox + p.x, ctx.oy - p.y)


static func _shape_segs(ctx: Dictionary, s: Dictionary) -> Array:
	var segs: Array = []
	match s.get("type", ""):
		"line":
			segs = [["M", _pt(ctx, s.a)], ["L", _pt(ctx, s.b)]]
		"box":
			var a: Vector2 = s.a
			var b: Vector2 = s.b
			segs = [["M", _pt(ctx, a)], ["L", _pt(ctx, Vector2(b.x, a.y))], ["L", _pt(ctx, b)], ["L", _pt(ctx, Vector2(a.x, b.y))], ["Z"]]
		"circle":
			segs = _arc_segs(ctx, s.center, s.radius, 0.0, TAU)
			segs.append(["Z"])
		"arc":
			segs = _arc_segs(ctx, s.center, s.radius, s.start, s.sweep)
		_:
			# Splines (and any later shape type): the same sampled polyline the canvas draws.
			var pts := Geo.shape_points(s)
			for k in pts.size():
				segs.append(["M" if k == 0 else "L", _pt(ctx, pts[k])])
	return segs


## Arc as cubic béziers, at most 90 degrees each.
static func _arc_segs(ctx: Dictionary, c: Vector2, r: float, start: float, sweep: float) -> Array:
	var n := maxi(1, int(ceil(absf(sweep) / (PI * 0.5) - 1e-9)))
	var da := sweep / n
	var k := 4.0 / 3.0 * tan(da / 4.0)
	var segs: Array = []
	for i in n:
		var a0 := start + da * i
		var a1 := a0 + da
		var p0 := c + Vector2(cos(a0), sin(a0)) * r
		var p3 := c + Vector2(cos(a1), sin(a1)) * r
		var p1 := p0 + Vector2(-sin(a0), cos(a0)) * r * k
		var p2 := p3 - Vector2(-sin(a1), cos(a1)) * r * k
		if i == 0:
			segs.append(["M", _pt(ctx, p0)])
		segs.append(["C", _pt(ctx, p1), _pt(ctx, p2), _pt(ctx, p3)])
	return segs


static func _dash_for(linetype: String) -> Array:
	match linetype:
		"dashed":
			return [0.12, 0.07]
		"dotted":
			return [0.005, 0.05]
		"center":
			return [0.25, 0.05, 0.04, 0.05]
	return []


static func _path_op(segs: Array, w: float, color := Color.BLACK, dash := [], cap := 0, clip := true) -> Dictionary:
	return {"t": "path", "segs": segs, "w": w, "color": color, "dash": dash, "cap": cap, "clip": clip}


static func _text_op(p: Vector2, s: String, size: float, cls: String, anchor := "middle", color := Color.BLACK, clip := true) -> Dictionary:
	return {"t": "text", "p": p, "s": s, "size": size, "cls": cls, "anchor": anchor, "color": color, "clip": clip}


static func _rect_segs(r: Rect2) -> Array:
	return [["M", r.position], ["L", Vector2(r.end.x, r.position.y)], ["L", r.end], ["L", Vector2(r.position.x, r.end.y)], ["Z"]]


## Shapes and piece text for the region `view` (project inches; empty = everything).
static func _content_ops(project, pieces: Array, opts: Dictionary, ctx: Dictionary, view: Rect2, info: Dictionary) -> Array:
	var ops: Array = _fill_ops(pieces, opts, ctx, view)
	var border := Rect2(0, 0, project.width_in, project.height_in)
	if border_is_cut(pieces, border):
		var b0 := _pt(ctx, Vector2(0, border.end.y))
		ops.append(_path_op(_rect_segs(Rect2(b0, border.size)), HAIRLINE, Color.BLACK))
	for s in project.shapes:
		if not project.shape_visible(s):
			continue
		var layer: Dictionary = project.layers[project.layer_of(s)]
		var w := float(layer.get("weight", 0.0))
		if w <= 0.0:
			w = HAIRLINE
		var lt := str(layer.get("linetype", "solid"))
		var col: Color = Color.BLACK
		if layer.get("color") is Color:
			col = layer.color
		var segs := _shape_segs(ctx, s)
		if not segs.is_empty():
			ops.append(_path_op(segs, w, col, _dash_for(lt), 1 if lt == "dotted" else 0))
	if opts.get("numbers", true):
		var codes := key_codes(pieces, opts, info) if opts.get("labels", false) else {}
		for i in pieces.size():
			var p: Vector2 = info.points[i]
			var size := clampf(0.3 * sqrt(float(pieces[i].area)), 0.12, 0.5)
			if view.has_area() and not view.grow(size).has_point(p):
				continue
			var o := _pt(ctx, p)
			ops.append(_text_op(o + Vector2(0, size * 0.35), str(info.number[i]), size, "num"))
			if codes.has(i):
				var cs := clampf(size * 0.5, 0.08, 0.16)
				ops.append(_text_op(o + Vector2(0, size * 0.35 + cs * 1.25), str(codes[i]), cs, "code", "middle", Color(0.2, 0.2, 0.2)))
	return ops


## True when the panel border is a cut line: some piece runs along it (Rectangle panels, or a design
## that reaches the edge). A floating design whose background was dropped (panel shape Auto or
## Design outline) has no border to print.
static func border_is_cut(pieces: Array, border: Rect2) -> bool:
	var tol := 1e-3
	for pc in pieces:
		for q in pc.poly:
			if absf(q.x - border.position.x) < tol or absf(q.x - border.end.x) < tol or absf(q.y - border.position.y) < tol or absf(q.y - border.end.y) < tol:
				return true
	return false


## Ink-saving colour under the cut lines, one op per piece with a known glass colour.
static func _fill_ops(pieces: Array, opts: Dictionary, ctx: Dictionary, view: Rect2) -> Array:
	var mode := str(opts.get("fill", "none"))
	var cols: Dictionary = opts.get("glass_colors", {})
	var ops: Array = []
	if mode == "none" or cols.is_empty():
		return ops
	for i in pieces.size():
		if not cols.has(i) or not (cols[i] is Color):
			continue
		var pc: Dictionary = pieces[i]
		var poly: PackedVector2Array = pc.poly
		if poly.size() < 3:
			continue
		var r := Rect2(poly[0], Vector2.ZERO)
		for q in poly:
			r = r.expand(q)
		if view.has_area() and not view.grow(0.05).intersects(r):
			continue
		var rings: Array = []
		for ring in [poly] + Array(pc.get("holes", [])):
			var out := PackedVector2Array()
			for q in ring:
				out.append(_pt(ctx, q))
			rings.append(out)
		ops.append(_fill_op(rings, cols[i], mode, "pc%d" % i, ctx.ox + ctx.oy))
	return ops


static func _fill_op(rings: Array, c: Color, mode: String, id: String, phase := 0.0, clip := true) -> Dictionary:
	var lo: Vector2 = rings[0][0]
	var hi: Vector2 = lo
	for q in rings[0]:
		lo = Vector2(minf(lo.x, q.x), minf(lo.y, q.y))
		hi = Vector2(maxf(hi.x, q.x), maxf(hi.y, q.y))
	var op := {"t": "fill", "rings": rings, "color": _ink(c), "mode": mode, "id": id, "clip": clip, "hatch": []}
	if mode == "hatch":
		op.hatch = _hatch_segs(lo, hi, phase)
	return op


## Very pale glass (clear, white) gets a little darker so it still shows on white paper.
static func _ink(c: Color) -> Color:
	var col := Color(c.r, c.g, c.b, 1.0)
	return col.darkened(0.35) if col.get_luminance() > 0.8 else col


## 45-degree lines (x + y = phase + k * step) clipped to the box lo..hi (output inches).
static func _hatch_segs(lo: Vector2, hi: Vector2, phase: float) -> Array:
	var step := HATCH_GAP * sqrt(2.0)
	var segs: Array = []
	var k0 := int(floor((lo.x + lo.y - phase) / step))
	var k1 := int(ceil((hi.x + hi.y - phase) / step))
	for k in range(k0, k1 + 1):
		var c := phase + k * step
		var x0 := maxf(lo.x, c - hi.y)
		var x1 := minf(hi.x, c - lo.y)
		if x1 - x0 > 1e-4:
			segs.append([Vector2(x0, c - x0), Vector2(x1, c - x1)])
	return segs


# ---------------------------------------------------------------- glass key

## One entry per distinct glass, in order of its lowest piece number:
## [{"code": "A", "name", "color" (Color or null), "numbers": Array[int] (sorted), "pieces": Array[int] (indices)}].
static func key_entries(pieces: Array, opts: Dictionary, info := {}) -> Array:
	if info.is_empty():
		info = piece_info(pieces)
	var names: Dictionary = opts.get("glass_names", {})
	var cols: Dictionary = opts.get("glass_colors", {})
	var urls: Dictionary = opts.get("glass_urls", {})
	var by_name := {}
	var entries: Array = []
	for i in pieces.size():
		if not names.has(i):
			continue
		var nm := str(names[i])
		if not by_name.has(nm):
			by_name[nm] = {"name": nm, "color": cols.get(i), "numbers": [], "pieces": [], "url": str(urls.get(i, ""))}
			entries.append(by_name[nm])
		by_name[nm].numbers.append(int(info.number[i]))
		by_name[nm].pieces.append(i)
	for e in entries:
		e.numbers.sort()
	entries.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.numbers[0] < b.numbers[0])
	for k in entries.size():
		entries[k]["code"] = _code(k)
	return entries


## {piece_index: code} for the pieces that appear in the key.
static func key_codes(pieces: Array, opts: Dictionary, info := {}) -> Dictionary:
	var out := {}
	for e in key_entries(pieces, opts, info):
		for i in e.pieces:
			out[i] = e.code
	return out


static func _code(k: int) -> String:
	var s := ""
	k += 1
	while k > 0:
		k -= 1
		s = char(65 + k % 26) + s
		k /= 26
	return s


static func _wrap(t: String, size: float, width: float) -> Array[String]:
	var lines: Array[String] = []
	var cur := ""
	for w in t.split(" ", false):
		var trial := w if cur == "" else cur + " " + w
		if cur != "" and _text_width(trial) * size > width:
			lines.append(cur)
			cur = w
		else:
			cur = trial
	if cur != "":
		lines.append(cur)
	return lines


## Each entry as {"entry", "lines": Array[String], "h"} for a key column `width` inches wide.
static func _key_rows(entries: Array, width: float) -> Array:
	var size := KEY_PT / 72.0
	var rows: Array = []
	for e in entries:
		var nums := PackedStringArray()
		for n in e.numbers:
			nums.append(str(n))
		var t := "%s  -  piece%s %s" % [e.name, "" if nums.size() == 1 else "s", ", ".join(nums)]
		var lines := _wrap(t, size, maxf(1.0, width - 0.75))
		var url := short_url(str(e.get("url", "")), maxf(1.0, width - 0.75), URL_PT / 72.0)
		# The link rides after the last name line when it fits there, else on a line of its own.
		var url_x := _text_width(lines[-1]) * size + 0.15 if not lines.is_empty() else 0.0
		var same_line := url != "" and url_x + _text_width(url) * URL_PT / 72.0 <= width - 0.75
		var h := lines.size() * size * 1.3 + 0.08 + (URL_PT / 72.0 * 1.35 if url != "" and not same_line else 0.0)
		rows.append({"entry": e, "lines": lines, "url": url, "url_x": url_x if same_line else -1.0, "h": maxf(0.26, h)})
	return rows


## Product page URL shortened for print: no scheme or "www.", the middle of the path folded to
## ".../", trimmed to fit `width` inches at `size`. The link itself keeps the full URL.
static func short_url(url: String, width := 4.0, size := URL_PT / 72.0) -> String:
	var u := url.strip_edges()
	if u == "":
		return ""
	for pre in ["https://", "http://"]:
		if u.begins_with(pre):
			u = u.substr(pre.length())
	if u.begins_with("www."):
		u = u.substr(4)
	u = u.rstrip("/")
	var parts := u.split("/")
	if parts.size() > 2:
		u = parts[0] + "/.../" + parts[-1]
	while _text_width(u) * size > width and u.length() > 12:
		u = u.substr(0, u.length() - 4) + "..."
	return u


static func _key_head_h() -> float:
	return KEY_HEAD_PT / 72.0 * 1.6


## Draws `rows` from (x, y) down. Returns ops.
static func _key_ops(rows: Array, x: float, y: float, mode: String, title := "Glass key") -> Array:
	var size := KEY_PT / 72.0
	var ops: Array = []
	if title != "":
		ops.append(_text_op(Vector2(x, y + KEY_HEAD_PT / 72.0), title, KEY_HEAD_PT / 72.0, "keyhead", "start", Color.BLACK, false))
		y += _key_head_h()
	var sw_mode := "tint" if mode == "none" else mode
	for r in rows:
		var e: Dictionary = r.entry
		var sw := Rect2(x, y, 0.32, 0.2)
		if e.color is Color:
			var ring := PackedVector2Array([sw.position, Vector2(sw.end.x, sw.position.y), sw.end, Vector2(sw.position.x, sw.end.y)])
			ops.append(_fill_op([ring], e.color, sw_mode, "sw" + str(e.code), 0.0, false))
		ops.append(_path_op(_rect_segs(sw), HAIRLINE, Color.BLACK, [], 0, false))
		ops.append(_text_op(Vector2(x + 0.42, y + 0.1 + size * 0.36), str(e.code), size, "keycode", "start", Color.BLACK, false))
		var lines: Array = r.lines
		var url := str(e.get("url", ""))
		for li in lines.size():
			var t := _text_op(Vector2(x + 0.72, y + 0.1 + size * 0.36 + li * size * 1.3), lines[li], size, "key", "start", Color.BLACK, false)
			if url != "":
				t["url"] = url
			ops.append(t)
		if str(r.get("url", "")) != "":
			var uy := y + 0.1 + size * 0.36 + (lines.size() - 1) * size * 1.3
			var ux := x + 0.72
			if float(r.get("url_x", -1.0)) >= 0.0:
				ux += float(r.url_x)
			else:
				uy += URL_PT / 72.0 * 1.35
			var t := _text_op(Vector2(ux, uy), str(r.url), URL_PT / 72.0, "keyurl", "start", Color(0.1, 0.25, 0.6), false)
			t["url"] = url
			ops.append(t)
		y += r.h
	return ops


static func _rows_h(rows: Array) -> float:
	var h := _key_head_h()
	for r in rows:
		h += r.h
	return h


## Calibration block (CAL_SIZE) with its top-left at (x, y): a 1 in x 1 in square with 1/4 in
## ticks on every side, its label inside and a "measure me" note under it.
static func _cal_ops(x: float, y: float) -> Array:
	var sq := Rect2(x + (CAL_SIZE.x - 1.0) * 0.5, y, 1.0, 1.0)
	var ops: Array = [_path_op(_rect_segs(sq), 1.0 / 72.0, Color.BLACK, [], 0, false)]
	var segs: Array = []
	for k in [1, 2, 3]:
		var t: float = 0.25 * k
		var tl := 0.14 if k == 2 else 0.08
		segs.append_array([["M", sq.position + Vector2(t, 0)], ["L", sq.position + Vector2(t, tl)]])
		segs.append_array([["M", Vector2(sq.position.x + t, sq.end.y)], ["L", Vector2(sq.position.x + t, sq.end.y - tl)]])
		segs.append_array([["M", sq.position + Vector2(0, t)], ["L", sq.position + Vector2(tl, t)]])
		segs.append_array([["M", Vector2(sq.end.x, sq.position.y + t)], ["L", Vector2(sq.end.x - tl, sq.position.y + t)]])
	ops.append(_path_op(segs, 0.5 / 72.0, Color.BLACK, [], 0, false))
	var c := sq.get_center()
	ops.append(_text_op(c + Vector2(0, -0.02), "1 in x 1 in", 7.5 / 72.0, "cal", "middle", Color.BLACK, false))
	ops.append(_text_op(c + Vector2(0, 0.13), "ticks every 1/4 in", 5.5 / 72.0, "cal", "middle", Color(0.35, 0.35, 0.35), false))
	ops.append(_text_op(Vector2(c.x, sq.end.y + 0.15), "Measure me: each side", 6.0 / 72.0, "cal", "middle", Color(0.25, 0.25, 0.25), false))
	ops.append(_text_op(Vector2(c.x, sq.end.y + 0.27), "must be exactly 1 in (100% scale)", 6.0 / 72.0, "cal", "middle", Color(0.25, 0.25, 0.25), false))
	return ops


static func _title_lines(project, pieces: Array, opts: Dictionary) -> Array[String]:
	var lines: Array[String] = [str(project.name)]
	lines.append("%s x %s in  -  %d pieces" % [_f(project.width_in), _f(project.height_in), pieces.size()])
	if str(opts.get("date", "")) != "":
		lines.append(str(opts.date))
	lines.append(BRAND)
	return lines


## Small title block at the bottom-left of the footer band under `avail` (output inches):
## project name, then size / date / page N of M / "Made with Glass Bench"; `tag` (a tile label
## such as "A2") sits big at the right end of the band.
static func _title_block_ops(avail: Rect2, head: String, info_line: String, tag := "") -> Array:
	var x := avail.position.x + 0.3
	var y := avail.end.y + 0.08
	var hs := TB_HEAD_PT / 72.0
	var ts := TB_PT / 72.0
	var w := maxf(_text_width(head) * hs, _text_width(info_line) * ts) + 0.16
	w = minf(w, avail.size.x - 0.6 - (0.6 if tag != "" else 0.0))
	var box := Rect2(x, y, w, FOOTER_H - 0.12)
	var ops: Array = [_path_op(_rect_segs(box), 0.5 / 72.0, Color(0.55, 0.55, 0.55), [], 0, false)]
	ops.append(_text_op(Vector2(x + 0.08, y + 0.04 + hs), head, hs, "tb", "start", Color.BLACK, false))
	ops.append(_text_op(Vector2(x + 0.08, y + 0.08 + hs + ts * 1.1), info_line, ts, "tb", "start", Color(0.25, 0.25, 0.25), false))
	if tag != "":
		ops.append(_text_op(Vector2(avail.end.x - 0.3 - _text_width(tag) * 0.16, y + 0.2), tag, 0.16, "tbtag", "start", Color.BLACK, false))
	return ops


## Top-left corner of the first `size` rect inside `avail` that keeps 0.1 in clear of every
## rect in `blocked`, scanning from the bottom-right; null when there is no room.
static func _free_spot(avail: Rect2, blocked: Array, size: Vector2) -> Variant:
	const STEP := 0.125
	if avail.size.x < size.x or avail.size.y < size.y:
		return null
	var y := avail.end.y - size.y
	while y >= avail.position.y - 1e-6:
		var x := avail.end.x - size.x
		while x >= avail.position.x - 1e-6:
			var r := Rect2(x, y, size.x, size.y).grow(0.1)
			var ok := true
			for b in blocked:
				if (b as Rect2).intersects(r):
					ok = false
					break
			if ok:
				return Vector2(x, y)
			x -= STEP
		y -= STEP
	return null


## A scene: {"w","h" (output inches), "ops": Array, "clip": Rect2 (output inches, or empty)}.
static func single_scene(project, pieces: Array, opts: Dictionary) -> Dictionary:
	var W: float = project.width_in
	var H: float = project.height_in
	var extras: bool = opts.get("calibration", true) or opts.get("title", true)
	var pad := 0.5 if extras else 0.0
	var foot := 1.75 if extras else 0.0
	var cw := maxf(W + 2.0 * pad, 4.5) if extras else W
	var ch := H + 2.0 * pad + foot
	var ctx := {"ox": pad, "oy": pad + H}
	var info := piece_info(pieces)
	var ops := _content_ops(project, pieces, opts, ctx, Rect2(), info)
	var entries := key_entries(pieces, opts, info) if opts.get("labels", false) else []
	if not entries.is_empty():
		cw = maxf(cw, 4.5)
		var kx := maxf(pad, 0.25)
		var rows := _key_rows(entries, cw - 2.0 * kx)
		var ky := pad + H + (foot if extras else 0.3)
		ops.append_array(_key_ops(rows, kx, ky, str(opts.get("fill", "none"))))
		ch = ky + _rows_h(rows) + 0.3
	if extras:
		ops.append(_path_op(_rect_segs(Rect2(pad, pad, W, H)), HAIRLINE, Color(0.55, 0.55, 0.55), [0.05, 0.05], 0, false))
	if opts.get("title", true):
		var y := pad + H + 0.4
		var lines := _title_lines(project, pieces, opts)
		for i in lines.size():
			ops.append(_text_op(Vector2(pad, y + i * 0.28), lines[i], 0.22 if i == 0 else 0.16, "meta", "start", Color.BLACK, false))
	if opts.get("calibration", true):
		ops.append_array(_cal_ops(cw - pad - CAL_SIZE.x, pad + H + 0.2))
	return {"w": cw, "h": ch, "ops": ops, "clip": Rect2()}


## Printable area of a page (inside the margins, above the footer band).
static func _avail(paper: Vector2, m: float, footer: bool) -> Rect2:
	return Rect2(m, m, paper.x - 2.0 * m, paper.y - 2.0 * m - (FOOTER_H if footer else 0.0))


static func _page_scene(project, pieces: Array, opts: Dictionary, lay: Dictionary, idx: int, info: Dictionary) -> Dictionary:
	var tiles_a: Array = lay.tiles
	var tile: Rect2 = tiles_a[idx]
	var m: float = opts.get("margin", DEFAULT_MARGIN)
	var paper: Vector2 = lay.paper
	var ctx := {"ox": m - tile.position.x, "oy": m + tile.end.y}
	var ops := _content_ops(project, pieces, opts, ctx, tile, info)
	var clip := Rect2(m, m, tile.size.x, tile.size.y)
	# Crop marks: short L shapes in the margin at the tile corners.
	var gray := Color(0.2, 0.2, 0.2)
	var cm := minf(0.25, m * 0.9)
	for cx in [clip.position.x, clip.end.x]:
		for cy in [clip.position.y, clip.end.y]:
			var sx := -1.0 if cx == clip.position.x else 1.0
			var sy := -1.0 if cy == clip.position.y else 1.0
			ops.append(_path_op([["M", Vector2(cx, cy + sy * cm)], ["L", Vector2(cx, cy)], ["L", Vector2(cx + sx * cm, cy)]], 0.01, gray, [], 0, false))
	var cols: int = lay.cols
	# Alignment crosses at overlap centres (identical panel coordinates on neighbouring pages).
	var ov: float = opts.get("overlap", 0.5)
	var xs: Array[float] = []
	var ys: Array[float] = []   # panel Y
	if idx % cols > 0:
		xs.append(tile.position.x + ov * 0.5)
	if idx % cols < cols - 1:
		xs.append(tile.end.x - ov * 0.5)
	var r := idx / cols
	if r > 0:
		ys.append(tile.end.y - ov * 0.5)
	if r < int(lay.rows) - 1:
		ys.append(tile.position.y + ov * 0.5)
	var inset := ov * 0.5
	var all_x: Array[float] = [tile.position.x + inset, tile.get_center().x, tile.end.x - inset]
	var all_y: Array[float] = [tile.position.y + inset, tile.get_center().y, tile.end.y - inset]
	var pts: Array[Vector2] = []
	for x in xs:
		for y in all_y + ys:
			pts.append(Vector2(x, y))
	for y in ys:
		for x in all_x + xs:
			pts.append(Vector2(x, y))
	var seen := {}
	# Blocked for the calibration square / title block: crop-mark corners, crosses, and the
	# bounds of every piece and visible shape on this tile (empty panel area stays usable).
	var blocked: Array = []
	for cx in [clip.position.x, clip.end.x]:
		for cy in [clip.position.y, clip.end.y]:
			blocked.append(Rect2(cx - cm, cy - cm, 2.0 * cm, 2.0 * cm))
	for p in pts:
		var key := Vector2i(roundi(p.x * 1000.0), roundi(p.y * 1000.0))
		if seen.has(key):
			continue
		seen[key] = true
		var o := _pt(ctx, p)
		var a := 0.12
		ops.append(_path_op([["M", o + Vector2(-a, 0)], ["L", o + Vector2(a, 0)], ["M", o + Vector2(0, -a)], ["L", o + Vector2(0, a)]], 0.01, Color(0.8, 0.1, 0.1), [], 0, false))
		blocked.append(Rect2(o - Vector2(a, a), Vector2(2.0 * a, 2.0 * a)))
	for db in design_bounds(project, pieces):
		var rb: Rect2 = (db as Rect2).grow(0.01)
		if rb.intersects(tile):
			var tl := _pt(ctx, Vector2(rb.position.x, rb.end.y))
			blocked.append(Rect2(tl, rb.size).intersection(clip.grow(0.01)).grow(0.05))
	var label := "%s%d" % [char(65 + idx / cols), idx % cols + 1]
	return {"w": paper.x, "h": paper.y, "ops": ops, "clip": clip, "avail": _avail(paper, m, lay.get("footer", false)),
		"footer": lay.get("footer", false), "blocked": blocked, "tag": label}


## Panel-inch bounds of everything that prints on the design: each piece, each visible shape,
## and the panel border when it is a cut line.
static func design_bounds(project, pieces: Array) -> Array:
	var out: Array = []
	for pc in pieces:
		var poly: PackedVector2Array = pc.poly
		if poly.size() >= 3:
			out.append(_ring_bounds(poly))
	for s in project.shapes:
		if not project.shape_visible(s):
			continue
		var pts := Geo.shape_points(s)
		if pts.size() >= 2:
			out.append(_ring_bounds(pts))
	if border_is_cut(pieces, Rect2(0, 0, project.width_in, project.height_in)):
		out.append(Rect2(0, 0, project.width_in, project.height_in))
	return out


## Every page of a pattern print: design tiles, then any glass key pages, then (only when no page
## has room for it) a final page for the calibration square. Each page gets the title block.
static func _all_page_scenes(project, pieces: Array, paper: String, opts: Dictionary) -> Array:
	var o := opts.duplicate()
	o["margin"] = float(opts.get("margin", DEFAULT_MARGIN))
	o["overlap"] = float(opts.get("overlap", 0.5))
	var lay := layout_for(project, paper, o)
	var info := piece_info(pieces)
	var entries := key_entries(pieces, o, info) if o.get("labels", false) else []
	var paper_v: Vector2 = lay.paper
	var mode := str(o.get("fill", "none"))
	var m: float = o.margin
	var cal: bool = o.get("calibration", true)
	var out: Array = []
	for i in lay.tiles.size():
		out.append(_page_scene(project, pieces, o, lay, i, info))
	# Single sheet: key below the design when it fits beside the calibration square; otherwise own page(s).
	var key_pages: Array = []
	if not entries.is_empty():
		var inline := false
		if lay.tiles.size() == 1:
			var sc: Dictionary = out[0]
			var av: Rect2 = sc.avail
			var tile: Rect2 = lay.tiles[0]
			var kx := maxf(m, 0.25)
			var ky := m + tile.size.y + 0.25
			var kw := av.end.x - kx - (CAL_SIZE.x + 0.2 if cal else 0.0)
			var rows := _key_rows(entries, kw)
			if kw >= 3.0 and ky + _rows_h(rows) <= av.end.y + 1e-6:
				sc.ops.append_array(_key_ops(rows, kx, ky, mode))
				sc.blocked.append(Rect2(kx, ky, kw, _rows_h(rows)))
				inline = true
			elif kw >= 6.0:
				# Two columns when one is too tall.
				var cw := kw * 0.5 - 0.1
				var rows2 := _key_rows(entries, cw)
				var half := int(ceil(rows2.size() / 2.0))
				var a := rows2.slice(0, half)
				var b := rows2.slice(half)
				var h := maxf(_rows_h(a), _rows_h(b))
				if ky + h <= av.end.y + 1e-6:
					sc.ops.append_array(_key_ops(a, kx, ky, mode))
					sc.ops.append_array(_key_ops(b, kx + kw * 0.5 + 0.1, ky + _key_head_h(), mode, ""))
					sc.blocked.append(Rect2(kx, ky, kw, h))
					inline = true
		if not inline:
			key_pages = _key_page_chunks(entries, paper_v, m, true)
	for k in key_pages.size():
		var km := maxf(m, 0.5)
		var ops: Array = _key_ops(key_pages[k], km, km, mode, "Glass key" if k == 0 else "Glass key (continued)")
		out.append({"w": paper_v.x, "h": paper_v.y, "ops": ops, "clip": Rect2(), "avail": _avail(paper_v, m, true),
			"footer": true, "blocked": [Rect2(km, km, paper_v.x - 2.0 * km, _rows_h(key_pages[k]))], "tag": "Key"})
	if cal:
		_place_calibration(out, paper_v, m)
	_add_title_blocks(out, project, o, "%s x %s in  |  %d pieces" % [_f(project.width_in), _f(project.height_in), pieces.size()])
	return out


## The page layout a pattern print uses. A footer band is kept free for the title block when that
## costs no extra page ("footer": true); otherwise the title block shrinks to one line in the
## bottom margin. Page count is always the same as page_layout() without a footer.
static func layout_for(project, paper: String, opts: Dictionary) -> Dictionary:
	var m := float(opts.get("margin", DEFAULT_MARGIN))
	var ov := float(opts.get("overlap", 0.5))
	var ls := int(opts.get("landscape", -1))
	var bare := page_layout(project.width_in, project.height_in, paper, m, ov, ls)
	bare["footer"] = false
	if not opts.get("title", true):
		return bare
	var fl := page_layout(project.width_in, project.height_in, paper, m, ov, ls, FOOTER_H)
	if fl.tiles.size() > bare.tiles.size():
		return bare
	fl["footer"] = true
	return fl


## Puts the calibration block on the first page with room, clear of the design, the key and
## crop marks; adds a "Print check" page when none has room.
static func _place_calibration(pages: Array, paper: Vector2, m: float) -> void:
	for sc in pages:
		var at: Variant = _free_spot(sc.avail, sc.blocked, CAL_SIZE)
		if at != null:
			sc.ops.append_array(_cal_ops(at.x, at.y))
			sc.blocked.append(Rect2(at, CAL_SIZE))
			return
	var av := _avail(paper, m, true)
	var ops: Array = [_text_op(av.position + Vector2(0, KEY_HEAD_PT / 72.0), "Print check", KEY_HEAD_PT / 72.0, "keyhead", "start", Color.BLACK, false),
		_text_op(av.position + Vector2(0, KEY_HEAD_PT / 72.0 + 0.22), "Print every page at 100% (actual size, no fit-to-page). Measure the square: if it is not 1 in, fix the printer scale and reprint.", KEY_PT / 72.0, "key", "start", Color.BLACK, false)]
	ops.append_array(_cal_ops(av.position.x, av.position.y + 0.6))
	pages.append({"w": paper.x, "h": paper.y, "ops": ops, "clip": Rect2(), "avail": av, "footer": true, "blocked": [], "tag": "Check"})


## Title block (or, with title off, a bare page label) on every page; needs the final page count.
static func _add_title_blocks(pages: Array, project, opts: Dictionary, size_text: String) -> void:
	var total := pages.size()
	var date := str(opts.get("date", ""))
	for i in pages.size():
		var sc: Dictionary = pages[i]
		var tag := str(sc.get("tag", ""))
		if not opts.get("title", true):
			var m: float = opts.get("margin", DEFAULT_MARGIN)
			sc.ops.append(_text_op(Vector2(maxf(m, 0.05) + 0.3, sc.h - maxf(m, 0.15) * 0.35), "%s  -  page %d of %d" % [tag, i + 1, total], minf(0.12, maxf(m, 0.1) * 0.5), "meta", "start", Color.BLACK, false))
			continue
		var parts := PackedStringArray([size_text])
		if date != "":
			parts.append(date)
		parts.append(("%s  -  page %d of %d" % [tag, i + 1, total]) if tag != "" else "page %d of %d" % [i + 1, total])
		parts.append(BRAND)
		if sc.get("footer", true):
			sc.ops.append_array(_title_block_ops(sc.avail, str(project.name), "  |  ".join(parts), tag))
		else:
			# The design fills the page: one small line in the bottom margin, clear of the crop marks.
			var m: float = opts.get("margin", DEFAULT_MARGIN)
			var ts := minf(TB_PT / 72.0, maxf(m, 0.1) * 0.4)
			sc.ops.append(_text_op(Vector2(sc.avail.position.x + 0.3, sc.h - m * 0.38), str(project.name) + "  |  " + "  |  ".join(parts), ts, "tb", "start", Color(0.2, 0.2, 0.2), false))


## Splits the key into page-sized row chunks (a separate final page, or several for a long key).
static func _key_page_chunks(entries: Array, paper: Vector2, margin: float, footer := true) -> Array:
	var km := maxf(margin, 0.5)
	var rows := _key_rows(entries, paper.x - 2.0 * km)
	var avail := paper.y - 2.0 * km - _key_head_h() - (FOOTER_H if footer else 0.0)
	var pages: Array = []
	var cur: Array = []
	var h := 0.0
	for r in rows:
		if not cur.is_empty() and h + r.h > avail:
			pages.append(cur)
			cur = []
			h = 0.0
		cur.append(r)
		h += r.h
	if not cur.is_empty():
		pages.append(cur)
	return pages


## Pages an export writes: pattern pages (design tiles, key pages, maybe a print-check page),
## or piece-template sheets when opts.templates is true.
static func export_scenes(project, pieces: Array, paper := "letter", opts := {}) -> Array:
	if opts.get("templates", false):
		return template_scenes(project, pieces, opts)
	return _all_page_scenes(project, pieces, paper, opts)


## Pages a tiled export writes (design tiles plus any glass key pages).
static func page_count(project, pieces: Array, paper := "letter", opts := {}) -> int:
	return export_scenes(project, pieces, paper, opts).size()


# ---------------------------------------------------------------- SVG

static func to_svg(project, pieces: Array, opts := {}) -> String:
	return _scene_to_svg(single_scene(project, pieces, opts))


static func to_svg_pages(project, pieces: Array, paper := "letter", opts := {}) -> Array[String]:
	var out: Array[String] = []
	for sc in export_scenes(project, pieces, paper, opts):
		out.append(_scene_to_svg(sc))
	return out


static func _scene_to_svg(sc: Dictionary) -> String:
	var s := '<?xml version="1.0" encoding="UTF-8"?>\n'
	s += '<svg xmlns="http://www.w3.org/2000/svg" width="%sin" height="%sin" viewBox="0 0 %s %s">\n' % [_f(sc.w), _f(sc.h), _f(sc.w), _f(sc.h)]
	s += '<rect width="%s" height="%s" fill="#ffffff"/>\n' % [_f(sc.w), _f(sc.h)]
	var clip: Rect2 = sc.clip
	if clip.has_area():
		s += '<clipPath id="tile"><rect x="%s" y="%s" width="%s" height="%s"/></clipPath>\n' % [_f(clip.position.x), _f(clip.position.y), _f(clip.size.x), _f(clip.size.y)]
	s += '<g clip-path="url(#tile)">\n' if clip.has_area() else '<g>\n'
	for op in sc.ops:
		if op.clip:
			s += _svg_op(op)
	s += '</g>\n'
	for op in sc.ops:
		if not op.clip:
			s += _svg_op(op)
	return s + '</svg>\n'


static func _svg_ring_d(rings: Array) -> String:
	var d := PackedStringArray()
	for ring in rings:
		for k in ring.size():
			d.append("%s %s %s" % ["M" if k == 0 else "L", _f(ring[k].x), _f(ring[k].y)])
		d.append("Z")
	return " ".join(d)


static func _svg_op(op: Dictionary) -> String:
	var col := "#" + (op.color as Color).to_html(false)
	if op.t == "fill":
		var rd := _svg_ring_d(op.rings)
		match op.mode:
			"tint":
				return '<path class="fill-tint" d="%s" fill="%s" fill-opacity="%s" fill-rule="evenodd" stroke="none"/>\n' % [rd, col, _f(TINT_ALPHA)]
			"hatch", "outline":
				var s := '<clipPath id="%s"><path d="%s" clip-rule="evenodd"/></clipPath>\n' % [op.id, rd]
				if op.mode == "hatch":
					var hd := PackedStringArray()
					for sg in op.hatch:
						hd.append("M %s %s L %s %s" % [_f(sg[0].x), _f(sg[0].y), _f(sg[1].x), _f(sg[1].y)])
					s += '<path class="fill-hatch" clip-path="url(#%s)" d="%s" fill="none" stroke="%s" stroke-width="%s"/>\n' % [op.id, " ".join(hd), col, _f(HATCH_W)]
				else:
					s += '<path class="fill-outline" clip-path="url(#%s)" d="%s" fill="none" stroke="%s" stroke-opacity="%s" stroke-width="%s" stroke-linejoin="round"/>\n' % [op.id, rd, col, _f(OUTLINE_ALPHA), _f(OUTLINE_BAND * 2.0)]
				return s
		return ""
	if op.t == "path":
		var d := PackedStringArray()
		for sg in op.segs:
			match sg[0]:
				"M", "L":
					d.append("%s %s %s" % [sg[0], _f(sg[1].x), _f(sg[1].y)])
				"C":
					d.append("C %s %s %s %s %s %s" % [_f(sg[1].x), _f(sg[1].y), _f(sg[2].x), _f(sg[2].y), _f(sg[3].x), _f(sg[3].y)])
				"Z":
					d.append("Z")
		var extra := ""
		if not (op.dash as Array).is_empty():
			var ds := PackedStringArray()
			for v in op.dash:
				ds.append(_f(v))
			extra += ' stroke-dasharray="%s"' % " ".join(ds)
		if op.cap == 1:
			extra += ' stroke-linecap="round"'
		return '<path d="%s" fill="none" stroke="%s" stroke-width="%s"%s/>\n' % [" ".join(d), col, _f(op.w), extra]
	var weight := ' font-weight="bold"' if op.cls in ["num", "keycode", "keyhead", "tbtag", "tnum"] else ""
	var txt := '<text class="%s" x="%s" y="%s" font-size="%s" font-family="%s" text-anchor="%s" fill="%s"%s>%s</text>' % [
		op.cls, _f(op.p.x), _f(op.p.y), _f(op.size), FONT_FAMILY, op.anchor, col, weight, _esc(op.s)]
	if str(op.get("url", "")) != "":
		txt = '<a href="%s" target="_blank">%s</a>' % [_esc(op.url), txt]
	return txt + "\n"


static func _esc(t: String) -> String:
	return t.replace("&", "&amp;").replace("<", "&lt;").replace(">", "&gt;").replace('"', "&quot;")


static func _f(v: float) -> String:
	if not is_finite(v):
		return "0"  # never write nan / inf: PDF readers reject the whole page
	var s := "%.4f" % v
	if s.contains("."):
		s = s.rstrip("0").rstrip(".")
	return "0" if s == "-0" else s


# ---------------------------------------------------------------- PDF

static func to_pdf(project, pieces: Array, paper := "letter", opts := {}) -> PackedByteArray:
	return scenes_to_pdf(export_scenes(project, pieces, paper, opts))


## Minimal PDF 1.4: catalog(1), pages(2), Helvetica(3), then page/content pairs.
## Text ops with a "url" become /Link annotations (objects after the page/content pairs).
static func scenes_to_pdf(pages: Array) -> PackedByteArray:
	var objs: Array[PackedByteArray] = []
	var kids := PackedStringArray()
	var annots: Array[PackedByteArray] = []
	for i in pages.size():
		kids.append("%d 0 R" % (4 + i * 2))
	objs.append("<< /Type /Catalog /Pages 2 0 R >>".to_ascii_buffer())
	objs.append(("<< /Type /Pages /Kids [%s] /Count %d >>" % [" ".join(kids), pages.size()]).to_ascii_buffer())
	objs.append("<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica /Encoding /WinAnsiEncoding >>".to_ascii_buffer())
	for i in pages.size():
		var sc: Dictionary = pages[i]
		var stream := _pdf_stream(sc).to_ascii_buffer()
		var refs := PackedStringArray()
		for op in sc.ops:
			if op.t == "text" and str(op.get("url", "")) != "":
				refs.append("%d 0 R" % (4 + pages.size() * 2 + annots.size()))
				annots.append(_pdf_link(op, sc.h).to_ascii_buffer())
		var annot_s := " /Annots [%s]" % " ".join(refs) if not refs.is_empty() else ""
		objs.append(("<< /Type /Page /Parent 2 0 R /MediaBox [0 0 %s %s] /Resources << /Font << /F1 3 0 R >> >> /Contents %d 0 R%s >>" % [_f(sc.w * 72.0), _f(sc.h * 72.0), 5 + i * 2, annot_s]).to_ascii_buffer())
		var c := ("<< /Length %d >>\nstream\n" % stream.size()).to_ascii_buffer()
		c.append_array(stream)
		c.append_array("\nendstream".to_ascii_buffer())
		objs.append(c)
	objs.append_array(annots)
	var out := "%PDF-1.4\n".to_ascii_buffer()
	var offsets: Array[int] = []
	for i in objs.size():
		offsets.append(out.size())
		out.append_array(("%d 0 obj\n" % (i + 1)).to_ascii_buffer())
		out.append_array(objs[i])
		out.append_array("\nendobj\n".to_ascii_buffer())
	var xref_pos := out.size()
	var x := "xref\n0 %d\n0000000000 65535 f \n" % (objs.size() + 1)
	for o in offsets:
		x += "%010d 00000 n \n" % o
	x += "trailer\n<< /Size %d /Root 1 0 R >>\nstartxref\n%d\n%%%%EOF\n" % [objs.size() + 1, xref_pos]
	out.append_array(x.to_ascii_buffer())
	return out


## Link annotation over a text op's box (PDF points, Y up), opening its url.
static func _pdf_link(op: Dictionary, H: float) -> String:
	var size: float = op.size
	var w := _text_width(op.s) * size
	var x0: float = op.p.x - (w * 0.5 if op.anchor == "middle" else 0.0)
	var y0: float = H - op.p.y - size * 0.25
	return "<< /Type /Annot /Subtype /Link /Rect [%s %s %s %s] /Border [0 0 0] /A << /S /URI /URI (%s) >> >>" % [
		_n(x0 * 72.0), _n(y0 * 72.0), _n((x0 + w) * 72.0), _n((y0 + size * 1.2) * 72.0), _pdf_text(str(op.url))]


static func _pdf_stream(sc: Dictionary) -> String:
	var H: float = sc.h
	var s := ""
	var clip: Rect2 = sc.clip
	for pass_clip in [true, false]:
		var group_open := false
		if pass_clip and clip.has_area():
			s += "q %s %s %s %s re W n\n" % [_n(clip.position.x * 72.0), _n((H - clip.end.y) * 72.0), _n(clip.size.x * 72.0), _n(clip.size.y * 72.0)]
			group_open = true
		for op in sc.ops:
			if op.clip == pass_clip:
				s += _pdf_op(op, H)
		if group_open:
			s += "Q\n"
	return s


static func _n(v: float) -> String:
	return _f(v)


static func _pdf_rings(rings: Array, H: float) -> String:
	var s := ""
	for ring in rings:
		for k in ring.size():
			s += "%s %s %s\n" % [_n(ring[k].x * 72.0), _n((H - ring[k].y) * 72.0), "m" if k == 0 else "l"]
		s += "h\n"
	return s


## Opacity pre-blended with white paper (same ink as a transparent fill, no ExtGState needed).
static func _on_paper(c: Color, a: float) -> Color:
	return Color.WHITE.lerp(Color(c.r, c.g, c.b), a)


static func _pdf_op(op: Dictionary, H: float) -> String:
	var c: Color = op.color
	if op.t == "fill":
		var path := _pdf_rings(op.rings, H)
		match op.mode:
			"tint":
				var t := _on_paper(c, TINT_ALPHA)
				return "%s %s %s rg\n%sf*\n" % [_n(t.r), _n(t.g), _n(t.b), path]
			"hatch":
				var s := "q\n%sW* n\n%s %s %s RG %s w 0 J [] 0 d\n" % [path, _n(c.r), _n(c.g), _n(c.b), _n(HATCH_W * 72.0)]
				for sg in op.hatch:
					s += "%s %s m %s %s l\n" % [_n(sg[0].x * 72.0), _n((H - sg[0].y) * 72.0), _n(sg[1].x * 72.0), _n((H - sg[1].y) * 72.0)]
				return s + "S\nQ\n"
			"outline":
				var o := _on_paper(c, OUTLINE_ALPHA)
				return "q\n%sW* n\n%s %s %s RG %s w 0 J 1 j [] 0 d\n%sS\nQ\n" % [path, _n(o.r), _n(o.g), _n(o.b), _n(OUTLINE_BAND * 2.0 * 72.0), path]
		return ""
	if op.t == "path":
		var s := "%s %s %s RG %s w %d J " % [_n(c.r), _n(c.g), _n(c.b), _n(op.w * 72.0), op.cap]
		var ds := PackedStringArray()
		for v in op.dash:
			ds.append(_n(v * 72.0))
		s += "[%s] 0 d\n" % " ".join(ds)
		for sg in op.segs:
			match sg[0]:
				"M", "L":
					s += "%s %s %s\n" % [_n(sg[1].x * 72.0), _n((H - sg[1].y) * 72.0), "m" if sg[0] == "M" else "l"]
				"C":
					s += "%s %s %s %s %s %s c\n" % [_n(sg[1].x * 72.0), _n((H - sg[1].y) * 72.0), _n(sg[2].x * 72.0), _n((H - sg[2].y) * 72.0), _n(sg[3].x * 72.0), _n((H - sg[3].y) * 72.0)]
				"Z":
					s += "h\n"
		return s + "S\n"
	var txt := _pdf_text(op.s)
	var size_pt: float = op.size * 72.0
	var x: float = op.p.x * 72.0
	if op.anchor == "middle":
		x -= _text_width(op.s) * size_pt * 0.5
	return "BT %s %s %s rg /F1 %s Tf %s %s Td (%s) Tj ET\n" % [_n(c.r), _n(c.g), _n(c.b), _n(size_pt), _n(x), _n((H - op.p.y) * 72.0), txt]


## Helvetica advance in em (digits 0.556, others approximated).
static func _text_width(t: String) -> float:
	var w := 0.0
	for ch in t:
		if ch >= "0" and ch <= "9":
			w += 0.556
		elif ch == " " or ch == "." or ch == "," or ch == "i" or ch == "l" or ch == "'":
			w += 0.28
		elif ch == "m" or ch == "M" or ch == "W":
			w += 0.85
		else:
			w += 0.55
	return w


static func _pdf_text(t: String) -> String:
	var out := ""
	for ch in t:
		var u := ch.unicode_at(0)
		if u < 32 or u > 126:
			out += "?"
		elif ch == "(" or ch == ")" or ch == "\\":
			out += "\\" + ch
		else:
			out += ch
	return out


# ---------------------------------------------------------------- piece templates

const TEMPLATE_GAP := 0.12        ## inches between neighbouring templates on the sheet
const TEMPLATE_CUT_MARGIN := 0.125  ## "Cut-line margin": dashed scissor line this far outside


## Piece templates for full-sheet Letter label paper: each piece's target shape (the design outline
## shrunk by half the foil gap, PieceInstance.target_from_design) at 1:1 with its number, glass
## letter and grain arrow, shelf-packed over as many pages as it takes.
## opts: foil_gap (in; default Tuning piece.foil_gap), cut_margin (in; 0 = off), glass_names (for
## letters), grain ({piece_index: degrees, design frame}), date, title, calibration, margin.
static func template_scenes(project, pieces: Array, opts := {}) -> Array:
	var paper: Vector2 = PAPERS.letter
	var m := float(opts.get("margin", DEFAULT_MARGIN))
	var footer: bool = opts.get("title", true)
	var avail := _avail(paper, m, footer)
	var items := template_items(pieces, opts)
	var placed := pack_shelves(items, avail.size, TEMPLATE_GAP)
	var pages: Array = []
	var skipped: Array = []
	for it in items:
		if not placed.has(it.index):
			skipped.append(it.number)
	var n_pages := 0
	for k in placed:
		n_pages = maxi(n_pages, int(placed[k].page) + 1)
	for pg in maxi(1, n_pages):
		pages.append({"w": paper.x, "h": paper.y, "ops": [], "clip": Rect2(), "avail": avail, "footer": footer, "blocked": [], "tag": ""})
	if not skipped.is_empty():
		skipped.sort()
		var nums := PackedStringArray()
		for n in skipped:
			nums.append(str(n))
		pages[0].ops.append(_text_op(avail.position + Vector2(0, 0.12), "Too big for one Letter sheet, use the full pattern: piece%s %s" % ["" if nums.size() == 1 else "s", ", ".join(nums)], KEY_PT / 72.0, "key", "start", Color(0.6, 0.1, 0.1), false))
		pages[0].blocked.append(Rect2(avail.position, Vector2(avail.size.x, 0.2)))
	for it in items:
		if not placed.has(it.index):
			continue
		var pl: Dictionary = placed[it.index]
		var sc: Dictionary = pages[pl.page]
		var at: Vector2 = avail.position + pl.pos
		sc.ops.append_array(_template_ops(it, at))
		sc.blocked.append(Rect2(at, it.size))
	if opts.get("calibration", true):
		_place_calibration(pages, paper, m)
	_add_title_blocks(pages, project, opts, "Piece templates 1:1  |  foil gap %s in  |  %d pieces" % [fraction(float(it_gap(opts))), items.size()])
	return pages


static func it_gap(opts: Dictionary) -> float:
	if opts.has("foil_gap"):
		return maxf(0.0, float(opts.foil_gap))
	return Tuning.get_f("piece.foil_gap", PieceInstance.FOIL_GAP)


## One record per piece, in piece-number order: {"index", "number", "code", "grain" (deg),
## "rings": [outer, holes...] in the template's own frame (rotated 90 degrees when that is the
## only way it fits a sheet), "cut" (scissor ring or empty), "size" (with padding), "origin"}.
static func template_items(pieces: Array, opts := {}) -> Array:
	var info := piece_info(pieces)
	var codes := key_codes(pieces, opts, info)
	var grain: Dictionary = opts.get("grain", {})
	var gap := it_gap(opts)
	var cut := maxf(0.0, float(opts.get("cut_margin", 0.0)))
	var m := float(opts.get("margin", DEFAULT_MARGIN))
	var sheet := _avail(PAPERS.letter, m, opts.get("title", true)).size
	var pad := cut + 0.03
	var items: Array = []
	for i in pieces.size():
		var pc: Dictionary = pieces[i]
		var poly: PackedVector2Array = pc.poly
		if poly.size() < 3:
			continue
		var rings: Array = [PieceInstance.target_from_design(poly, gap)]
		for h in pc.get("holes", []):
			var grown := Geometry2D.offset_polygon(h, gap * 0.5, Geometry2D.JOIN_MITER)
			rings.append(grown[0] if gap > 0.0 and not grown.is_empty() else PackedVector2Array(h))
		var g := float(grain.get(i, 0.0))
		var b := _ring_bounds(rings[0])
		var fits := func(r: Rect2) -> bool: return r.size.x + 2.0 * pad <= sheet.x and r.size.y + 2.0 * pad <= sheet.y
		if not fits.call(b) and fits.call(Rect2(b.position, Vector2(b.size.y, b.size.x))):
			var rot: Array = []
			for r in rings:
				var o := PackedVector2Array()
				for q in r:
					o.append(Vector2(q.y, -q.x))  # 90 degrees clockwise
				rot.append(o)
			rings = rot
			g -= 90.0
			b = _ring_bounds(rings[0])
		var cut_ring := PackedVector2Array()
		if cut > 0.0:
			var grown := Geometry2D.offset_polygon(rings[0], cut, Geometry2D.JOIN_ROUND)
			if not grown.is_empty():
				cut_ring = grown[0]
		items.append({"index": i, "number": int(info.number[i]), "code": str(codes.get(i, "")), "grain": g,
			"rings": rings, "cut": cut_ring, "bounds": b, "pad": pad, "size": b.size + Vector2(pad, pad) * 2.0,
			"area": absf(float(pc.get("area", b.get_area())))})
	items.sort_custom(func(a: Dictionary, c: Dictionary) -> bool: return a.number < c.number)
	return items


static func _ring_bounds(r: PackedVector2Array) -> Rect2:
	var b := Rect2(r[0], Vector2.ZERO)
	for q in r:
		b = b.expand(q)
	return b


## Shelf packer: tallest first, left to right on shelves, a new shelf when the row is full and a
## new page when the sheet is. Returns {item index: {"page", "pos" (top-left, sheet inches)}};
## items larger than the sheet are left out.
static func pack_shelves(items: Array, sheet: Vector2, gap := TEMPLATE_GAP) -> Dictionary:
	var order := items.duplicate()
	order.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if absf(a.size.y - b.size.y) > 1e-6:
			return a.size.y > b.size.y
		return a.number < b.number)
	var out := {}
	var page := 0
	var x := 0.0
	var y := 0.0
	var shelf_h := 0.0
	for it in order:
		var s: Vector2 = it.size
		if s.x > sheet.x + 1e-6 or s.y > sheet.y + 1e-6:
			continue
		if x > 0.0 and x + s.x > sheet.x + 1e-6:
			x = 0.0
			y += shelf_h + gap
			shelf_h = 0.0
		if y + s.y > sheet.y + 1e-6:
			page += 1
			x = 0.0
			y = 0.0
			shelf_h = 0.0
		out[it.index] = {"page": page, "pos": Vector2(x, y)}
		x += s.x + gap
		shelf_h = maxf(shelf_h, s.y)
	return out


## Drawing for one template with its padded box at `at` (sheet inches, Y down).
static func _template_ops(it: Dictionary, at: Vector2) -> Array:
	var b: Rect2 = it.bounds
	var pad: float = it.pad
	var ctx := {"ox": at.x + pad - b.position.x, "oy": at.y + pad + b.end.y}
	var ops: Array = []
	if (it.cut as PackedVector2Array).size() >= 3:
		ops.append(_path_op(_ring_segs(ctx, it.cut), 0.5 / 72.0, Color(0.45, 0.45, 0.45), [0.06, 0.04], 0, false))
	for r in it.rings:
		ops.append(_path_op(_ring_segs(ctx, r), 0.75 / 72.0, Color.BLACK, [], 0, false))
	var outer: PackedVector2Array = it.rings[0]
	var holes: Array = it.rings.slice(1)
	var lp := label_point(outer, _ring_bounds(outer).end + Vector2.ONE, holes)  # outside: always scan for the roomiest spot
	var o := _pt(ctx, lp)
	var span := minf(b.size.x, b.size.y)
	var size := clampf(0.3 * sqrt(float(it.area)), 0.1, 0.4)
	size = minf(size, maxf(0.1, span * 0.45))
	var cs := clampf(size * 0.55, 0.07, 0.16)
	var g := deg_to_rad(float(it.grain))
	var d := Vector2(cos(g), -sin(g))
	var L := clampf(span * 0.5, 0.2, 0.9)
	var arrow_h := absf(d.y) * L + 0.06
	var top := o.y - (size + cs * 1.25 + 0.1 + arrow_h) * 0.5
	ops.append(_text_op(Vector2(o.x, top + size * 0.8), str(it.number), size, "tnum", "middle", Color.BLACK, false))
	var y := top + size * 0.8
	if str(it.code) != "":
		y += cs * 1.25
		ops.append(_text_op(Vector2(o.x, y), str(it.code), cs, "tcode", "middle", Color(0.2, 0.2, 0.2), false))
	# Grain arrow under the text (design-frame degrees; output is Y down).
	var c := Vector2(o.x, y + 0.1 + arrow_h * 0.5)
	var tip := c + d * L * 0.5
	var hd := minf(0.08, L * 0.3)
	ops.append(_path_op([["M", c - d * L * 0.5], ["L", tip], ["M", tip - d.rotated(0.45) * hd], ["L", tip], ["L", tip - d.rotated(-0.45) * hd]],
		0.6 / 72.0, Color(0.15, 0.15, 0.15), [], 1, false))
	return ops


static func _ring_segs(ctx: Dictionary, r: PackedVector2Array) -> Array:
	var segs: Array = []
	for k in r.size():
		segs.append(["M" if k == 0 else "L", _pt(ctx, r[k])])
	segs.append(["Z"])
	return segs


## 0.03125 -> "1/32"; other values as decimals.
static func fraction(v: float) -> String:
	if absf(v - roundf(v)) < 1e-6:
		return str(int(roundf(v)))
	for den in [2, 4, 8, 16, 32, 64]:
		var num: float = v * den
		if absf(num - roundf(num)) < 1e-6:
			return "%d/%d" % [int(roundf(num)), den]  # the first hit is already in lowest terms
	return _f(v)
