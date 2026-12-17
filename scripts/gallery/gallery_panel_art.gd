class_name GalleryPanelArt
extends Node2D
## The finished panel as lit glass, drawn once per change inside the Gallery's SubViewport.
## Pieces are flat cel-shaded swatches with a sheen band, glass texture marks, solder lines
## at foil weight with a highlight, and the perimeter came (plus a frame when one is chosen).

const INK := Color("#0e1117")

var panel_size := Vector2(8, 8)  ## inches
var ppi := 60.0  ## texture pixels per inch
var pad := 8.0  ## pixels around the panel (room for the came / frame)
var frame_in := 0.0
var bead_in := 0.19  ## solder bead width in inches (foil weight)
var patina := "silver"
var light_level := 1.0  ## 0..1, dims the sheen and solder highlights at night
var pieces: Array = []  ## {poly: PackedVector2Array (inches), color: Color, opacity: String, lines: Array, dots: PackedVector2Array}
var base_color := Color("#cfd8da")  ## lit clear glass, shown where no piece covers the panel
## The panel's real outer edge (Pieces.outline, inches). Empty = the panel_size rectangle. A shaped
## design (a triangle inside the square canvas) renders as that shape, with no background glass.
var outline := PackedVector2Array()


func to_px(p: Vector2) -> Vector2:
	return Vector2(pad + (frame_in + p.x) * ppi, pad + (frame_in + panel_size.y - p.y) * ppi)


func texture_size() -> Vector2i:
	var s := (panel_size + Vector2.ONE * frame_in * 2.0) * ppi + Vector2.ONE * pad * 2.0
	return Vector2i(ceili(s.x), ceili(s.y))


func _draw() -> void:
	var r := Rect2(to_px(Vector2(0, panel_size.y)), panel_size * ppi)
	var shaped := outline.size() >= 3
	if shaped:
		var op := _screen(outline)
		var tris := Geometry2D.triangulate_polygon(op)
		for k in range(0, tris.size(), 3):
			draw_colored_polygon(PackedVector2Array([op[tris[k]], op[tris[k + 1]], op[tris[k + 2]]]), base_color)
	else:
		draw_rect(r, base_color)
	var pat: Dictionary = GalleryLight.PATINAS.get(patina, GalleryLight.PATINAS.silver)
	var lead := Color(pat.base)
	var hi := Color(pat.hi).lerp(lead, 1.0 - clampf(light_level, 0.15, 1.0))
	for pc in pieces:
		_draw_piece(pc)
	var bead := maxf(2.0, bead_in * ppi)
	for pc in pieces:
		var sp := _screen(pc.poly)
		if sp.size() < 3:
			continue
		sp.append(sp[0])
		draw_polyline(sp, INK, bead + 3.0, true)
	for pc in pieces:
		var sp := _screen(pc.poly)
		if sp.size() < 3:
			continue
		sp.append(sp[0])
		draw_polyline(sp, lead, bead, true)
		var hp := PackedVector2Array()
		for q in sp:
			hp.append(q + Vector2(-bead * 0.18, -bead * 0.18))
		draw_polyline(hp, Color(hi, 0.75), maxf(1.0, bead * 0.22), true)
	# perimeter came (U channel), then the frame
	var came := bead * 1.5
	if shaped:
		var oc := _screen(outline)
		oc.append(oc[0])
		draw_polyline(oc, INK, came + 3.0, true)
		draw_polyline(oc, lead, came, true)
		if frame_in > 0.0:
			var fw := frame_in * ppi
			var grown := Geometry2D.offset_polygon(_screen(outline), fw * 0.5 + came * 0.5, Geometry2D.JOIN_MITER)
			if not grown.is_empty():
				var fc: PackedVector2Array = grown[0]
				fc.append(fc[0])
				var zinc_s := Color("#8d939b").lerp(lead, 0.35) * Color(light_level * 0.7 + 0.3, light_level * 0.7 + 0.3, light_level * 0.7 + 0.3)
				draw_polyline(fc, INK, fw + 4.0, true)
				draw_polyline(fc, zinc_s, fw, true)
		return
	var cr := r.grow(came * 0.3)
	draw_rect(cr, INK, false, came + 3.0)
	draw_rect(cr, lead, false, came)
	draw_rect(cr.grow(-came * 0.25), Color(hi, 0.55), false, maxf(1.0, came * 0.18))
	if frame_in > 0.0:
		var fw := frame_in * ppi
		var fr := r.grow(fw * 0.5 + came * 0.5)
		var zinc := Color("#8d939b").lerp(lead, 0.35) * Color(light_level * 0.7 + 0.3, light_level * 0.7 + 0.3, light_level * 0.7 + 0.3)
		draw_rect(fr, INK, false, fw + 4.0)
		draw_rect(fr, zinc, false, fw)
		draw_rect(fr.grow(-fw * 0.3), Color(hi, 0.5), false, maxf(1.0, fw * 0.15))


func _screen(poly: PackedVector2Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for q in poly:
		out.append(to_px(q))
	return out


func _draw_piece(pc: Dictionary) -> void:
	var sp := _screen(pc.poly)
	if sp.size() < 3:
		return
	var col: Color = pc.color
	var tris := Geometry2D.triangulate_polygon(sp)
	_fill(sp, tris, col)
	# cel sheen: a lighter diagonal band and a darker lower corner, clipped to the piece
	var rr := Rect2(sp[0], Vector2.ZERO)
	for q in sp:
		rr = rr.expand(q)
	var opal := str(pc.get("opacity", "clear")) == "opaque"
	var sheen := (0.10 if opal else 0.2) * light_level
	var c := rr.get_center()
	var d := rr.size.length()
	var band := PackedVector2Array([c + Vector2(-d, -d * 0.2), c + Vector2(-d * 0.2, -d), c + Vector2(0.15 * d, -d), c + Vector2(-d, 0.15 * d)])
	for part in Geometry2D.intersect_polygons(sp, band):
		draw_colored_polygon(part, Color(col.lightened(0.5), sheen))
	var shade := PackedVector2Array([c + Vector2(d * 0.1, d), c + Vector2(d, d * 0.1), c + Vector2(d, d)])
	for part in Geometry2D.intersect_polygons(sp, shade):
		draw_colored_polygon(part, Color(col.darkened(0.35), 0.35))
	var mark := Color(col.lightened(0.35), 0.45 + 0.2 * light_level)
	for line in pc.get("lines", []):
		var pl := _screen(line)
		if pl.size() >= 2:
			draw_polyline(pl, mark, maxf(1.5, ppi * 0.03), true)
	for q in pc.get("dots", PackedVector2Array()):
		var p := to_px(q)
		draw_circle(p, maxf(1.5, ppi * 0.035), Color(col.lightened(0.6), 0.8))
		draw_arc(p, maxf(1.5, ppi * 0.035), 0, TAU, 8, Color(col.darkened(0.4), 0.6), 1.0)


func _fill(sp: PackedVector2Array, tris: PackedInt32Array, col: Color) -> void:
	if tris.is_empty():
		draw_colored_polygon(sp, col)
		return
	var cols := PackedColorArray([col, col, col])
	var k := 0
	while k + 2 < tris.size():
		draw_polygon(PackedVector2Array([sp[tris[k]], sp[tris[k + 1]], sp[tris[k + 2]]]), cols)
		k += 3


## Glass texture marks for a piece (inch polylines / points), by catalog texture and type.
static func texture_marks(poly: PackedVector2Array, info: Dictionary, grain_deg: float, seed_i: int) -> Dictionary:
	var out := {"lines": [], "dots": PackedVector2Array()}
	if poly.size() < 3:
		return out
	var tex := str(info.get("texture", "smooth"))
	var typ := str(info.get("type", ""))
	if tex == "seedy":
		out.dots = _dots(poly, seed_i)
	elif tex in ["ripple", "flemish", "krinkle", "muffle", "granite", "glue chip", "mottle"]:
		out.lines = _lines(poly, grain_deg, 0.3, 0.05)
	elif typ in ["streaky", "wispy"]:
		out.lines = _lines(poly, grain_deg, 0.45 if typ == "streaky" else 0.7, 0.0)
	return out


static func _lines(poly: PackedVector2Array, grain_deg: float, spacing: float, wave: float) -> Array:
	var out: Array = []
	var r := Rect2(poly[0], Vector2.ZERO)
	for q in poly:
		r = r.expand(q)
	var c := r.get_center()
	var rad := r.size.length() * 0.5 + 0.1
	var d := Vector2.from_angle(deg_to_rad(grain_deg))
	var n := d.orthogonal()
	var count := mini(int(rad * 2.0 / spacing), 60)
	for k in count + 1:
		var off := -rad + k * spacing
		var line := PackedVector2Array()
		var steps := 24 if wave > 0.0 else 2
		for s in steps + 1:
			var t := float(s) / steps
			var w := sin(t * TAU * 3.0 + k) * wave if wave > 0.0 else 0.0
			line.append(c + n * (off + w) + d * lerpf(-rad, rad, t))
		for seg in Geometry2D.intersect_polyline_with_polygon(line, poly):
			out.append(seg)
	return out


static func _dots(poly: PackedVector2Array, seed_i: int) -> PackedVector2Array:
	var out := PackedVector2Array()
	var r := Rect2(poly[0], Vector2.ZERO)
	for q in poly:
		r = r.expand(q)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7919 + seed_i
	var step := maxf(0.28, sqrt(r.get_area() / 120.0))
	var y := r.position.y + step * 0.5
	while y < r.end.y:
		var x := r.position.x + step * 0.5
		while x < r.end.x:
			var p := Vector2(x + rng.randf_range(-0.4, 0.4) * step, y + rng.randf_range(-0.4, 0.4) * step)
			if Geometry2D.is_point_in_polygon(p, poly):
				out.append(p)
			x += step
		y += step
	return out
