class_name Pets
## Shop pets (data/pets.json): bonuses, daily food cost, hunger/happiness, leaving when neglected.
## SAVE: extra.pets {pet_id: {days_unfed:int, happiness:int(0..100), days_owned:int}} in the
## "business" save section. Numbers are game-balance ESTIMATES.

const PATH := "res://data/pets.json"
static var _cache: Dictionary = {}


static func data() -> Dictionary:
	if _cache.is_empty():
		var f := FileAccess.open(PATH, FileAccess.READ)
		if f != null:
			var d: Variant = JSON.parse_string(f.get_as_text())
			if d is Dictionary:
				_cache = d
	return _cache


static func all() -> Array:
	return data().get("pets", [])


static func pet(id: String) -> Dictionary:
	for p in all():
		if p.id == id:
			return p
	return {}


static func _unlock_met(u: Dictionary, shop: Variant) -> bool:
	if u.type == "reputation":
		return int(Equipment.sget(shop, "reputation", 0)) >= int(u.count)
	var st: Dictionary = Equipment.sget(shop, "stats", {})
	return int(st.get(u.type, 0)) >= int(u.count)


## Pet ids the player could adopt now (unlocked, not owned).
static func available(shop: Variant, extra: Dictionary) -> Array:
	var out: Array = []
	for p in all():
		if not extra.get("pets", {}).has(p.id) and _unlock_met(p.unlock, shop):
			out.append(p.id)
	return out


static func adopt(shop: Variant, extra: Dictionary, id: String) -> bool:
	var p := pet(id)
	if p.is_empty() or not available(shop, extra).has(id):
		return false
	var m := float(Equipment.sget(shop, "money", 0.0))
	if m < float(p.adopt_cost):
		return false
	Equipment.sset(shop, "money", m - float(p.adopt_cost))
	var pets: Dictionary = extra.get("pets", {})
	pets[id] = {"days_unfed": 0, "happiness": 70, "days_owned": 0}
	extra["pets"] = pets
	return true


## Bonus strength: 1.0 fed, 0.5 missed one day, 0.0 after two or more missed days.
static func strength(state: Dictionary) -> float:
	var d := int(state.get("days_unfed", 0))
	var base := 1.0 if d == 0 else (0.5 if d == 1 else 0.0)
	if int(state.get("happiness", 70)) < 25:
		base *= 0.5
	return base


## Aggregate bonuses: {accuracy_band, scrap_find_chance, calm_qte, client_rep:{type:int}}.
static func bonuses(extra: Dictionary) -> Dictionary:
	var out := {"accuracy_band": 0.0, "scrap_find_chance": 0.0, "calm_qte": 0.0, "client_rep": {}}
	var pets: Dictionary = extra.get("pets", {})
	for id in pets:
		var s := strength(pets[id])
		if s <= 0.0:
			continue
		var b: Dictionary = pet(str(id)).get("bonuses", {})
		out.accuracy_band += float(b.get("accuracy_band", 0.0)) * s
		out.scrap_find_chance += float(b.get("scrap_find_chance", 0.0)) * s
		out.calm_qte += float(b.get("calm_qte", 0.0)) * s
		if s >= 1.0:
			for ct in b.get("client_rep", {}):
				out.client_rep[ct] = int(out.client_rep.get(ct, 0)) + int(b.client_rep[ct])
	return out


static func daily_food_cost(extra: Dictionary) -> float:
	var t := 0.0
	for id in extra.get("pets", {}):
		t += float(pet(str(id)).get("food_cost", 0.0))
	return t


## Run once per day. Feeds each pet if `feed` and money allows (cheapest first), else the pet
## goes hungry; pets unfed for leave_after_days leave. Returns {fed:[], hungry:[], left:[], cost}.
static func daily_tick(shop: Variant, extra: Dictionary, feed: bool = true) -> Dictionary:
	var rep := {"fed": [], "hungry": [], "left": [], "cost": 0.0}
	var pets: Dictionary = extra.get("pets", {})
	var ids: Array = pets.keys()
	ids.sort_custom(func(a: Variant, b: Variant) -> bool: return float(pet(str(a)).food_cost) < float(pet(str(b)).food_cost))
	var leave := int(data().get("leave_after_days", 4))
	for id in ids:
		var st: Dictionary = pets[id]
		var cost := float(pet(str(id)).food_cost)
		st["days_owned"] = int(st.get("days_owned", 0)) + 1
		if feed and float(Equipment.sget(shop, "money", 0.0)) >= cost:
			Equipment.sset(shop, "money", float(Equipment.sget(shop, "money", 0.0)) - cost)
			rep.cost += cost
			st["days_unfed"] = 0
			st["happiness"] = mini(100, int(st.get("happiness", 70)) + 4)
			rep.fed.append(id)
		else:
			st["days_unfed"] = int(st.get("days_unfed", 0)) + 1
			st["happiness"] = maxi(0, int(st.get("happiness", 70)) - 15)
			rep.hungry.append(id)
			if int(st.days_unfed) >= leave:
				pets.erase(id)
				rep.left.append(id)
	extra["pets"] = pets
	return rep


static func add_mood(extra: Dictionary, delta: int) -> void:
	for id in extra.get("pets", {}):
		var st: Dictionary = extra.pets[id]
		st["happiness"] = clampi(int(st.get("happiness", 70)) + delta, 0, 100)


## Crow-style scrap finds. Returns {glass_id, area} or {} (caller may shop.add_scrap).
static func scrap_find(rng: RandomNumberGenerator, extra: Dictionary, glass_ids: Array) -> Dictionary:
	var ch := float(bonuses(extra).scrap_find_chance)
	if glass_ids.is_empty() or rng.randf() >= ch:
		return {}
	return {"glass_id": glass_ids[rng.randi_range(0, glass_ids.size() - 1)], "area": float(rng.randi_range(4, 9))}


## Extra reputation on completing a contract of `client_type` from pets.
static func client_rep_bonus(extra: Dictionary, client_type: String) -> int:
	return int(bonuses(extra).client_rep.get(client_type, 0))
