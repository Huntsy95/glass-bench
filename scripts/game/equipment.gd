class_name Equipment
## Artisan-mode equipment: workbench size, cutters, grinders, circle cutter, saw, etc.
## Operates on a ShopState or a plain Dictionary shop ({money, tools, reputation, day, stats}).
## Ownership is stored in shop.tools (already saved by ShopState). Consumable supplies live in
## the business `extra` dict under extra.supplies {id: count}.
## SAVE: store `extra` (see Bills.new_extra) as top-level save section "business".
## Prices/effects are game-balance ESTIMATES (see data/equipment.json).

const PATH := "res://data/equipment.json"
static var _cache: Dictionary = {}


static func data() -> Dictionary:
	if _cache.is_empty():
		var f := FileAccess.open(PATH, FileAccess.READ)
		if f != null:
			var d: Variant = JSON.parse_string(f.get_as_text())
			if d is Dictionary:
				_cache = d
	return _cache


static func items() -> Array:
	return data().get("items", [])


static func item(id: String) -> Dictionary:
	id = str(data().get("aliases", {}).get(id, id))
	for it in items():
		if it.id == id:
			return it
	return {}


## Generic shop field access for ShopState or Dictionary.
static func sget(shop: Variant, key: String, def: Variant = null) -> Variant:
	if shop is Dictionary:
		return (shop as Dictionary).get(key, def)
	if shop is Object:
		var v: Variant = (shop as Object).get(key)
		return def if v == null else v
	return def


static func sset(shop: Variant, key: String, v: Variant) -> void:
	if shop is Dictionary:
		(shop as Dictionary)[key] = v
	elif shop is Object:
		(shop as Object).set(key, v)


## Ids of owned (non-supply) equipment, including free starting gear and legacy aliases.
static func owned(shop: Variant) -> Array:
	var out: Array = []
	for it in items():
		if it.get("start", false):
			out.append(it.id)
	for t in sget(shop, "tools", []):
		var it := item(str(t))
		if not it.is_empty() and not it.get("supply", false) and not out.has(it.id):
			out.append(it.id)
	return out


static func has(shop: Variant, id: String) -> bool:
	return owned(shop).has(str(data().get("aliases", {}).get(id, id)))


## Best owned item of a category (highest tier), or {}.
static func best_in(shop: Variant, category: String) -> Dictionary:
	var best: Dictionary = {}
	for id in owned(shop):
		var it := item(id)
		if it.category == category and (best.is_empty() or int(it.tier) > int(best.tier)):
			best = it
	return best


static func _merge(e: Dictionary, fx: Dictionary) -> void:
	for k in fx:
		var v: Variant = fx[k]
		if v is bool:
			e[k] = bool(e.get(k, false)) or v
		elif v is Array:
			var a: Array = e.get(k, [])
			for x in v:
				if not a.has(x):
					a.append(x)
			e[k] = a
		elif str(k).ends_with("_mult"):
			e[k] = float(e.get(k, 1.0)) * float(v)
		else:
			e[k] = float(e.get(k, 0.0)) + float(v)


## Aggregate effects: the best tier of each category is applied, categories combined
## (sum; *_mult multiply; bools OR; arrays union).
static func effects(shop: Variant) -> Dictionary:
	var e := {"accuracy": 0.0, "fatigue_mult": 1.0, "wobble_mult": 1.0, "blowout_mult": 1.0, "grind_speed": 0.0,
		"fit_bonus": 0.0, "bead_quality": 0.0, "straight_bonus": 0.0, "tight_curves": false,
		"protects_sheets": false, "bit_sizes": []}
	var cats := {}
	for it in items():
		if not it.get("supply", false):
			cats[it.category] = true
	for c in cats:
		var b := best_in(shop, str(c))
		if not b.is_empty():
			_merge(e, b.get("effects", {}))
	return e


static func board_tier(shop: Variant) -> int:
	return int(best_in(shop, "board").get("tier", 0))


## Max panel size in inches as Vector2 (w, h) from the best workbench.
static func max_panel(shop: Variant) -> Vector2:
	var a: Array = best_in(shop, "board").get("max_panel_in", [12, 12])
	return Vector2(float(a[0]), float(a[1]))


static func gated_tools() -> Array:
	var out: Array = []
	for it in items():
		for t in it.get("unlocks", []):
			if not out.has(t):
				out.append(t)
	return out


## Canvas tool ids allowed in Artisan mode: all draw tools minus gated ones, plus owned unlocks.
static func allowed_tools(shop: Variant) -> Array:
	var gated := gated_tools()
	var unlocked: Array = []
	for id in owned(shop):
		for t in item(id).get("unlocks", []):
			unlocked.append(t)
	var out: Array = []
	for t in data().get("draw_tools", []):
		if not gated.has(t) or unlocked.has(t):
			out.append(t)
	return out


static func tool_allowed(shop: Variant, tool_id: String) -> bool:
	return allowed_tools(shop).has(tool_id)


## Can this shop take the contract? Returns {ok: bool, reasons: Array[String]}.
static func can_take(contract: Dictionary, shop: Variant) -> Dictionary:
	var reasons: Array = []
	var w := float(contract.get("width_in", 0.0))
	var h := float(contract.get("height_in", 0.0))
	var m := max_panel(shop)
	var fits := (w <= m.x and h <= m.y) or (w <= m.y and h <= m.x)
	if not fits:
		reasons.append("Panel %dx%d in is bigger than your bench (%dx%d in)." % [w, h, m.x, m.y])
	if contract.get("must_include_circle", false) and not has(shop, "circle_cutter"):
		reasons.append("Needs a circle cutter.")
	for id in contract.get("requires_equipment", []):
		if not has(shop, str(id)):
			reasons.append("Needs %s." % str(item(str(id)).get("name", id)))
	return {"ok": reasons.is_empty(), "reasons": reasons}


## Buy a durable item (adds id to shop.tools). Returns false if unknown, owned, or too poor.
static func buy(shop: Variant, id: String) -> bool:
	var it := item(id)
	if it.is_empty() or it.get("supply", false) or has(shop, it.id):
		return false
	if float(sget(shop, "money", 0.0)) < float(it.price):
		return false
	sset(shop, "money", float(sget(shop, "money", 0.0)) - float(it.price))
	var t: Array = sget(shop, "tools", [])
	t.append(it.id)
	sset(shop, "tools", t)
	return true


## Buy `n` units of a supply into extra.supplies.
static func buy_supply(shop: Variant, extra: Dictionary, id: String, n: int = 1) -> bool:
	var it := item(id)
	if it.is_empty() or not it.get("supply", false) or n < 1:
		return false
	var cost := float(it.price) * n
	if float(sget(shop, "money", 0.0)) < cost:
		return false
	sset(shop, "money", float(sget(shop, "money", 0.0)) - cost)
	var s: Dictionary = extra.get("supplies", {})
	s[id] = int(s.get(id, 0)) + n
	extra["supplies"] = s
	return true


static func supply_count(extra: Dictionary, id: String) -> int:
	return int((extra.get("supplies", {}) as Dictionary).get(id, 0))


static func use_supply(extra: Dictionary, id: String) -> bool:
	if supply_count(extra, id) < 1:
		return false
	extra.supplies[id] -= 1
	return true


## Per-job quality/payout modifiers given which supplies the player applied this job.
## Flux is optional: leaving it out applies the skimp penalty (quality_mult 0.85).
## Returns {quality_mult, payout_bonus, finishes:[], embellishments:[]}.
static func job_supply_effects(used_ids: Array) -> Dictionary:
	var r := {"quality_mult": 1.0, "payout_bonus": 0.0, "finishes": [], "embellishments": []}
	if not used_ids.has("flux"):
		r.quality_mult *= float(item("flux").get("skimp", {}).get("quality_mult", 1.0))
	for id in used_ids:
		var u: Dictionary = item(str(id)).get("use", {})
		r.payout_bonus += float(u.get("payout_bonus", 0.0))
		r.quality_mult += float(u.get("quality_bonus", 0.0))
		if u.has("finish"):
			r.finishes.append(u.finish)
		if u.has("embellish"):
			r.embellishments.append(u.embellish)
	return r
