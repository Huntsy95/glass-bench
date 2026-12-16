class_name Accolades
extends RefCounted
## Job ribbons. Criteria are structured data in data/accolades.json: [{metric, op, value}],
## all of which must hold. Multipliers multiply and are capped (json "cap", 2.0).
## Accolades sharing a "group" (the time tiers) are tiers: only the best earned one counts.
##
## job_summary keys:
##   pieces: Array of per-piece dicts {grade, total, accuracy (0-100), perfect, cracked, time,
##           repaired (bool, optional), repair_quality ("great"/"good"/"bad", optional)}
##   waste_pct, grain_alignment_pct (0-100), offcuts_only (bool), factory_edge_in,
##   recuts, relief_missed, total_time (s), piece_count, cut_length_in
## Derived metrics: perfect_ratio, cracked_count, avg_accuracy, min_grade_rank, par_time,
## repaired_count, great_repairs,
## time_ratio (total_time / par_time, par = piece_count * sec_per_piece + cut_length_in * sec_per_inch).

const PATH := "res://data/accolades.json"
const ICON_DIR := "res://assets/icons/"


static func load_data() -> Dictionary:
	var f := FileAccess.open(PATH, FileAccess.READ)
	if f == null:
		return {"accolades": [], "cap": 2.0}
	var d: Variant = JSON.parse_string(f.get_as_text())
	return d if d is Dictionary else {"accolades": [], "cap": 2.0}


static func metrics(s: Dictionary, data: Dictionary = {}) -> Dictionary:
	if data.is_empty():
		data = load_data()
	var ranks: Dictionary = data.get("grade_rank", {})
	var par_cfg: Dictionary = data.get("par", {})
	var pcs: Array = s.get("pieces", [])
	var n := int(s.get("piece_count", pcs.size()))
	var perfect := 0
	var cracked := 0
	var acc := 0.0
	var minrank := 99
	var repaired := 0
	var great := 0
	for p in pcs:
		if bool(p.get("repaired", false)):
			repaired += 1
			if String(p.get("repair_quality", "")) == "great":
				great += 1
		if bool(p.get("perfect", false)):
			perfect += 1
		if bool(p.get("cracked", false)):
			cracked += 1
		acc += float(p.get("accuracy", 0.0))
		minrank = mini(minrank, int(ranks.get(String(p.get("grade", "C")), 1)))
	var par := n * float(par_cfg.get("sec_per_piece", 45)) + float(s.get("cut_length_in", 0.0)) * float(par_cfg.get("sec_per_inch", 4))
	var m := s.duplicate()
	m["perfect_ratio"] = float(perfect) / float(pcs.size()) if not pcs.is_empty() else 0.0
	m["cracked_count"] = cracked
	m["repaired_count"] = repaired
	m["great_repairs"] = great
	m["avg_accuracy"] = acc / float(pcs.size()) if not pcs.is_empty() else 0.0
	m["min_grade_rank"] = minrank if not pcs.is_empty() else 0
	m["par_time"] = par
	m["time_ratio"] = float(s.get("total_time", 0.0)) / par if par > 0.0 and s.has("total_time") else INF
	return m


static func _holds(c: Dictionary, m: Dictionary) -> bool:
	var key := String(c.get("metric", ""))
	if not m.has(key):
		return false
	var a: Variant = m[key]
	var b: Variant = c.get("value")
	if a is bool or b is bool:
		a = bool(a)
		b = bool(b)
	match String(c.get("op", "==")):
		">=": return a >= b
		">": return a > b
		"<=": return a <= b
		"<": return a < b
		"!=": return a != b
		_: return a == b


## -> {earned: [ids], multiplier, tiers: {group: tier id earned}}
static func evaluate(job_summary: Dictionary) -> Dictionary:
	var data := load_data()
	var m := metrics(job_summary, data)
	var earned: Array = []
	var best := {}  # group -> accolade dict with the highest tier
	for a in data.get("accolades", []):
		var ok := true
		for c in a.get("criteria", []):
			if not _holds(c, m):
				ok = false
				break
		if not ok:
			continue
		var g := String(a.get("group", ""))
		if g == "":
			earned.append(a.id)
		elif not best.has(g) or int(a.get("tier", "0")) > int(best[g].get("tier", "0")):
			best[g] = a
	var tiers := {}
	for g in best:
		earned.append(best[g].id)
		tiers[g] = best[g].id
	var mult := 1.0
	for id in earned:
		mult *= float(by_id(id, data).get("multiplier", 1.0))
	return {"earned": earned, "multiplier": minf(mult, float(data.get("cap", 2.0))), "tiers": tiers}


static func by_id(id: String, data: Dictionary = {}) -> Dictionary:
	if data.is_empty():
		data = load_data()
	for a in data.get("accolades", []):
		if a.id == id:
			return a
	return {}


## Small cel-style ribbon strip for the Finish/Cut cards (theme variations Card / DimLabel only).
static func ribbon_card(earned: Array) -> Control:
	var card := PanelContainer.new()
	card.theme_type_variation = "Card"
	var box := VBoxContainer.new()
	card.add_child(box)
	var title := Label.new()
	title.text = "Job ribbons"
	box.add_child(title)
	if earned.is_empty():
		var none := Label.new()
		none.text = "No ribbons yet"
		none.theme_type_variation = "DimLabel"
		box.add_child(none)
		return card
	var flow := HFlowContainer.new()
	box.add_child(flow)
	for id in earned:
		var a := by_id(String(id))
		if a.is_empty():
			continue
		var chip := PanelContainer.new()
		chip.tooltip_text = String(a.get("desc", ""))
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color.from_string(String(a.get("color", "#888888")), Color.GRAY)
		sb.set_corner_radius_all(8)
		sb.set_content_margin_all(4)
		sb.border_color = Color(0, 0, 0, 0.7)
		sb.set_border_width_all(2)
		chip.add_theme_stylebox_override("panel", sb)
		var row := HBoxContainer.new()
		chip.add_child(row)
		var p: String = ICON_DIR + String(a.get("icon", "")) + ".svg"
		if ResourceLoader.exists(p):
			var tr := TextureRect.new()
			tr.texture = load(p)
			tr.custom_minimum_size = Vector2(16, 16)
			tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			row.add_child(tr)
		var l := Label.new()
		l.text = String(a.get("name", id))
		# Dark ink on light ribbons (lime, gold), white on the rest: no outlined white-on-yellow.
		var light_chip := sb.bg_color.get_luminance() > 0.5
		l.add_theme_color_override("font_color", Color("14161c") if light_chip else Color.WHITE)
		if not light_chip:
			l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.6))
			l.add_theme_constant_override("outline_size", 2)
		row.add_child(l)
		flow.add_child(chip)
	return card
