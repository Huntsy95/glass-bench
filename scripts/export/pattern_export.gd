extends RefCounted
## Printable pattern export: 1:1 SVG, tiled SVG pages and a minimal vector PDF.
## All geometry is in inches; the project uses Y up, output uses Y down (flipped here).
##
## opts (all optional): numbers (true), labels (false), calibration (true), title (true),
## date (""), glass_names ({piece_index: name}); pages also take margin, overlap, landscape (-1 auto, 0, 1).

const HAIRLINE := 0.01
const DEFAULT_MARGIN := 0.25  ## most printers cannot print closer to the edge; 8x8 then fits one Letter page
const PAPERS := {"letter": Vector2(8.5, 11.0), "ledger": Vector2(11.0, 17.0)}
const FONT_FAMILY := "Helvetica, Arial, sans-serif"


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
static func page_layout(panel_w: float, panel_h: float, paper := "letter", margin_in := DEFAULT_MARGIN, overlap_in := 0.5, landscape := -1) -> Dictionary:
	var base: Vector2 = PAPERS.get(paper, PAPERS.letter)
	var best: Dictionary = {}
	var orients: Array = [false, true] if landscape < 0 else [landscape == 1]
	if landscape < 0 and panel_w > panel_h:
		orients = [true, false]
	for ls in orients:
		var pp: Vector2 = Vector2(base.y, base.x) if ls else base
		var pw := pp.x - 2.0 * margin_in
		var ph := pp.y - 2.0 * margin_in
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


static func tiles(panel_w: float, panel_h: float, paper := "letter", margin_in := DEFAULT_MARGIN, overlap_in := 0.5, landscape := -1) -> Array[Rect2]:
	return page_layout(panel_w, panel_h, paper, margin_in, overlap_in, landscape).tiles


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
	var ops: Array = []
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
		var names: Dictionary = opts.get("glass_names", {})
		for i in pieces.size():
			var p: Vector2 = info.points[i]
			var size := clampf(0.3 * sqrt(float(pieces[i].area)), 0.12, 0.5)
			if view.has_area() and not view.grow(size).has_point(p):
				continue
			var o := _pt(ctx, p)
			ops.append(_text_op(o + Vector2(0, size * 0.35), str(info.number[i]), size, "num"))
			if opts.get("labels", false) and names.has(i):
				var ls := maxf(0.08, size * 0.55)
				ops.append(_text_op(o + Vector2(0, size * 0.35 + ls * 1.3), str(names[i]), ls, "lbl", "middle", Color(0.25, 0.25, 0.25)))
	return ops


static func _cal_ops(x: float, y: float) -> Array:
	var r := Rect2(x, y, 1.0, 1.0)
	return [_path_op(_rect_segs(r), HAIRLINE * 2.0, Color.BLACK, [], 0, false),
		_text_op(Vector2(x + 0.5, y + 0.55), "1 in", 0.16, "meta", "middle", Color.BLACK, false)]


static func _title_lines(project, pieces: Array, opts: Dictionary) -> Array[String]:
	var lines: Array[String] = [str(project.name)]
	lines.append("%s x %s in  -  %d pieces" % [_f(project.width_in), _f(project.height_in), pieces.size()])
	if str(opts.get("date", "")) != "":
		lines.append(str(opts.date))
	return lines


## A scene: {"w","h" (output inches), "ops": Array, "clip": Rect2 (output inches, or empty)}.
static func single_scene(project, pieces: Array, opts: Dictionary) -> Dictionary:
	var W: float = project.width_in
	var H: float = project.height_in
	var extras: bool = opts.get("calibration", true) or opts.get("title", true)
	var pad := 0.5 if extras else 0.0
	var foot := 1.4 if extras else 0.0
	var cw := maxf(W + 2.0 * pad, 4.5) if extras else W
	var ch := H + 2.0 * pad + foot
	var ctx := {"ox": pad, "oy": pad + H}
	var info := piece_info(pieces)
	var ops := _content_ops(project, pieces, opts, ctx, Rect2(), info)
	if extras:
		ops.append(_path_op(_rect_segs(Rect2(pad, pad, W, H)), HAIRLINE, Color(0.55, 0.55, 0.55), [0.05, 0.05], 0, false))
	if opts.get("title", true):
		var y := pad + H + 0.4
		var lines := _title_lines(project, pieces, opts)
		for i in lines.size():
			ops.append(_text_op(Vector2(pad, y + i * 0.28), lines[i], 0.22 if i == 0 else 0.16, "meta", "start", Color.BLACK, false))
	if opts.get("calibration", true):
		ops.append_array(_cal_ops(cw - pad - 1.0, pad + H + 0.2))
	return {"w": cw, "h": ch, "ops": ops, "clip": Rect2()}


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
	# Page label.
	var cols: int = lay.cols
	var label := "%s%d" % [char(65 + idx / cols), idx % cols + 1]
	ops.append(_text_op(Vector2(m, m * 0.7), "%s  -  page %d of %d  -  %s" % [label, idx + 1, tiles_a.size(), project.name], minf(0.15, m * 0.55), "meta", "start", Color.BLACK, false))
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
	for p in pts:
		var key := Vector2i(roundi(p.x * 1000.0), roundi(p.y * 1000.0))
		if seen.has(key):
			continue
		seen[key] = true
		var o := _pt(ctx, p)
		var a := 0.12
		ops.append(_path_op([["M", o + Vector2(-a, 0)], ["L", o + Vector2(a, 0)], ["M", o + Vector2(0, -a)], ["L", o + Vector2(0, a)]], 0.01, Color(0.8, 0.1, 0.1), [], 0, false))
	if idx == 0 and opts.get("calibration", true):
		ops.append_array(_cal_ops(paper.x - 1.1, paper.y - 1.1))
	return {"w": paper.x, "h": paper.y, "ops": ops, "clip": clip}


static func _all_page_scenes(project, pieces: Array, paper: String, opts: Dictionary) -> Array:
	var o := opts.duplicate()
	o["margin"] = float(opts.get("margin", DEFAULT_MARGIN))
	o["overlap"] = float(opts.get("overlap", 0.5))
	var lay := page_layout(project.width_in, project.height_in, paper, o.margin, o.overlap, int(opts.get("landscape", -1)))
	var info := piece_info(pieces)
	var out: Array = []
	for i in lay.tiles.size():
		out.append(_page_scene(project, pieces, o, lay, i, info))
	return out


# ---------------------------------------------------------------- SVG

static func to_svg(project, pieces: Array, opts := {}) -> String:
	return _scene_to_svg(single_scene(project, pieces, opts))


static func to_svg_pages(project, pieces: Array, paper := "letter", opts := {}) -> Array[String]:
	var out: Array[String] = []
	for sc in _all_page_scenes(project, pieces, paper, opts):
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


static func _svg_op(op: Dictionary) -> String:
	var col := "#" + (op.color as Color).to_html(false)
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
	var weight := ' font-weight="bold"' if op.cls == "num" else ""
	return '<text class="%s" x="%s" y="%s" font-size="%s" font-family="%s" text-anchor="%s" fill="%s"%s>%s</text>\n' % [
		op.cls, _f(op.p.x), _f(op.p.y), _f(op.size), FONT_FAMILY, op.anchor, col, weight, _esc(op.s)]


static func _esc(t: String) -> String:
	return t.replace("&", "&amp;").replace("<", "&lt;").replace(">", "&gt;").replace('"', "&quot;")


static func _f(v: float) -> String:
	var s := "%.4f" % v
	if s.contains("."):
		s = s.rstrip("0").rstrip(".")
	return "0" if s == "-0" else s


# ---------------------------------------------------------------- PDF

static func to_pdf(project, pieces: Array, paper := "letter", opts := {}) -> PackedByteArray:
	return scenes_to_pdf(_all_page_scenes(project, pieces, paper, opts))


## Minimal PDF 1.4: catalog(1), pages(2), Helvetica(3), then page/content pairs.
static func scenes_to_pdf(scenes: Array) -> PackedByteArray:
	var objs: Array[PackedByteArray] = []
	var kids := PackedStringArray()
	for i in scenes.size():
		kids.append("%d 0 R" % (4 + i * 2))
	objs.append("<< /Type /Catalog /Pages 2 0 R >>".to_ascii_buffer())
	objs.append(("<< /Type /Pages /Kids [%s] /Count %d >>" % [" ".join(kids), scenes.size()]).to_ascii_buffer())
	objs.append("<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica /Encoding /WinAnsiEncoding >>".to_ascii_buffer())
	for i in scenes.size():
		var sc: Dictionary = scenes[i]
		var stream := _pdf_stream(sc).to_ascii_buffer()
		objs.append(("<< /Type /Page /Parent 2 0 R /MediaBox [0 0 %s %s] /Resources << /Font << /F1 3 0 R >> >> /Contents %d 0 R >>" % [_f(sc.w * 72.0), _f(sc.h * 72.0), 5 + i * 2]).to_ascii_buffer())
		var c := ("<< /Length %d >>\nstream\n" % stream.size()).to_ascii_buffer()
		c.append_array(stream)
		c.append_array("\nendstream".to_ascii_buffer())
		objs.append(c)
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


static func _pdf_op(op: Dictionary, H: float) -> String:
	var c: Color = op.color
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
