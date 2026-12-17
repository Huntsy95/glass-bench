class_name JobSummary
extends RefCounted
## Builds the job_summary dict documented in accolades.gd from the Cut step's data.
## layout: LayoutView.layout() (glass_id -> sheets with placements); stats: LayoutView.stats();
## results: piece index -> {grade, total, accuracy, perfect, cracked, time, relief_missed, recuts,
## repaired, repair_quality}.


static func perimeter(poly: PackedVector2Array) -> float:
	var s := 0.0
	for i in poly.size():
		s += poly[i].distance_to(poly[(i + 1) % poly.size()])
	return s


## True when the placement keeps the grain along +X (turned 0 or 180 degrees).
## Placements of grain-free glass (GlassLibrary.has_grain false) carry grain_free = true and
## always count as on grain.
static func grain_ok(pl: Dictionary) -> bool:
	if bool(pl.get("grain_free", false)):
		return true
	var xf: Transform2D = pl.get("xform", Transform2D.IDENTITY)
	return absf(xf.x.y) < 0.02


static func build(layout: Dictionary, stats: Dictionary, results: Dictionary, _issues: Array = []) -> Dictionary:
	var placed := 0
	var grain := 0
	var cut_len := 0.0
	var edge := 0.0
	var offcuts_only := true
	var any_sheet := false
	var indices: Array = []
	for g in layout:
		for sh in layout[g]:
			if (sh.placements as Array).is_empty():
				continue
			any_sheet = true
			if not sh.has("stock_id"):
				offcuts_only = false
			for pl in sh.placements:
				placed += 1
				indices.append(int(pl.index))
				if grain_ok(pl):
					grain += 1
				cut_len += perimeter(pl.poly_world)
				edge += SheetLayout.factory_edge_length_used(pl, sh)
	var used := 0.0
	var area := 0.0
	for g in stats:
		used += float(stats[g].get("used_area", 0.0))
		area += float(stats[g].get("sheet_area", 0.0))
	indices.sort()
	var pieces: Array = []
	var recuts := 0
	var missed := 0
	var time := 0.0
	for i in indices:
		var r: Dictionary = results.get(i, {})
		if r.is_empty():
			continue
		pieces.append({"grade": String(r.get("grade", "C")), "total": float(r.get("total", 0.0)),
			"accuracy": float(r.get("accuracy", 0.0)), "perfect": bool(r.get("perfect", false)),
			"cracked": bool(r.get("cracked", false)), "time": float(r.get("time", 0.0)),
			"repaired": bool(r.get("repaired", false)), "repair_quality": String(r.get("repair_quality", ""))})
		recuts += int(r.get("recuts", 0))
		missed += int(r.get("relief_missed", 0))
		time += float(r.get("time", 0.0))
	return {"pieces": pieces, "waste_pct": clampf(100.0 * (1.0 - used / area), 0.0, 100.0) if area > 0.0 else 0.0,
		"grain_alignment_pct": 100.0 * grain / placed if placed > 0 else 0.0,
		"offcuts_only": offcuts_only and any_sheet, "factory_edge_in": edge, "recuts": recuts,
		"relief_missed": missed, "total_time": time, "piece_count": placed, "cut_length_in": cut_len}
