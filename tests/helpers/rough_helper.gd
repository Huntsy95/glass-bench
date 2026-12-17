extends RefCounted
## Test helper: rough cut a blank round one placed piece with straight breaks along its convex
## hull edges, nudged out a little, tight where a neighbour sits close.


static func rough_cut(lv: LayoutView, idx: int) -> void:
	lv.gid = lv._glass_of[idx]
	for _pass in 2:
		var poly: PackedVector2Array = lv._placement(idx).poly_world
		var hull := Geometry2D.convex_hull(poly)
		var c := GlassAssign.interior_point(poly)
		for e in hull.size() - 1:
			var a := hull[e]
			var b := hull[e + 1]
			if a.distance_to(b) < 0.05:
				continue
			var n := (b - a).orthogonal().normalized()
			if n.dot(a - c) < 0.0:
				n = -n
			for off in [0.1, 0.03, 0.0]:
				var p: Vector2 = a.lerp(b, 0.5) + n * off
				# start just inside the piece's own fragment so the break splits that one
				var start: Vector2 = p - n * 0.02
				var d := (b - a).normalized()
				if lv.apply_break(start, start + d) == "ok":
					break
