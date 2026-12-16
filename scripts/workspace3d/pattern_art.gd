class_name BenchPatternArt
extends Node2D
## The printed pattern on the bench: ink lines and piece numbers on white paper,
## drawn into a SubViewport (1 px = 1/ppi in). Its texture maps onto the paper mesh.

const INK := Color("#0e1117")

var panel_size := Vector2(8, 8)
var ppi := 64.0
var polys: Array = []  ## PackedVector2Array per piece (inches)
var numbers: Array = []  ## {text, at: Vector2 inches}


func _draw() -> void:
	var px := panel_size * ppi
	draw_rect(Rect2(Vector2.ZERO, px), Color.WHITE)
	var w := maxf(2.0, 0.07 * ppi)
	for poly in polys:
		var p: PackedVector2Array = poly
		if p.size() < 2:
			continue
		var pts := PackedVector2Array()
		for q in p:
			pts.append(q * ppi)
		pts.append(p[0] * ppi)
		draw_polyline(pts, INK, w, true)
	draw_rect(Rect2(Vector2.ONE * w * 0.5, px - Vector2.ONE * w), INK, false, w * 1.4)
	var font := ThemeDB.fallback_font
	var fs := int(clampf(0.55 * ppi, 10.0, 96.0))
	for n in numbers:
		var t := str(n.text)
		var sz := font.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
		var at: Vector2 = n.at * ppi
		draw_string(font, at + Vector2(-sz.x * 0.5, fs * 0.35), t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, INK)
