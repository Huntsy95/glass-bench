class_name Events
## Random shop events (data/events.json). Deterministic given the RandomNumberGenerator.
## Uses the business `extra` dict (save section "business"):
##   extra.events_seen {id: day last fired}, extra.modifiers [{kind, value, until_day}],
##   extra.bills (via Bills), extra.supplies, extra.pets (via Pets).
## Pending decision events are NOT saved; roll() then apply() in the same session.

const PATH := "res://data/events.json"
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
	return data().get("events", [])


static func _sheet_total(shop: Variant) -> int:
	var n := 0
	var sh: Dictionary = Equipment.sget(shop, "sheets", {})
	for g in sh:
		for sz in sh[g]:
			n += int(sh[g][sz])
	return n


static func conditions_met(ev: Dictionary, shop: Variant, day: int, extra: Dictionary) -> bool:
	var c: Dictionary = ev.get("conditions", {})
	if day < int(c.get("min_day", 0)):
		return false
	if float(Equipment.sget(shop, "money", 0.0)) < float(c.get("min_money", -1e9)):
		return false
	if float(Equipment.sget(shop, "money", 0.0)) > float(c.get("max_money", 1e9)):
		return false
	if int(Equipment.sget(shop, "reputation", 0)) < int(c.get("min_rep", 0)):
		return false
	if _sheet_total(shop) < int(c.get("min_sheets", 0)):
		return false
	var pets: Dictionary = extra.get("pets", {})
	if c.has("has_pet") and not pets.has(c.has_pet):
		return false
	if c.has("lacks_pet") and pets.has(c.lacks_pet):
		return false
	if c.get("has_any_pet", false) and pets.is_empty():
		return false
	if c.has("has_equipment") and not Equipment.has(shop, str(c.has_equipment)):
		return false
	if c.has("lacks_equipment") and Equipment.has(shop, str(c.lacks_equipment)):
		return false
	return true


## Roll for today's event. Returns an event Dictionary or null.
static func roll(rng: RandomNumberGenerator, shop: Variant, day: int, extra: Dictionary = {}) -> Variant:
	if rng.randf() >= float(data().get("chance_per_day", 0.35)):
		return null
	var cd := int(data().get("cooldown_days", 6))
	var seen: Dictionary = extra.get("events_seen", {})
	var pool: Array = []
	var total := 0.0
	for ev in all():
		if seen.has(ev.id) and day - int(seen[ev.id]) < cd:
			continue
		if conditions_met(ev, shop, day, extra):
			pool.append(ev)
			total += float(ev.weight)
	if pool.is_empty():
		return null
	var r := rng.randf() * total
	for ev in pool:
		r -= float(ev.weight)
		if r <= 0.0:
			return ev
	return pool[pool.size() - 1]


static func _lose_sheets(shop: Variant, n: int) -> int:
	var lost := 0
	var sh: Dictionary = Equipment.sget(shop, "sheets", {})
	for _i in n:
		var done := false
		for g in sh:
			for sz in sh[g]:
				if not done and int(sh[g][sz]) > 0:
					sh[g][sz] = int(sh[g][sz]) - 1
					done = true
					lost += 1
	return lost


## Apply a choice. Returns {text, money, reputation, sheets_lost, log:[]}. extra is mutated.
static func apply(shop: Variant, event: Dictionary, choice_index: int, extra: Dictionary = {}) -> Dictionary:
	var choices: Array = event.get("choices", [])
	var res := {"event": event.get("id", ""), "money": 0.0, "reputation": 0, "sheets_lost": 0, "log": []}
	if choice_index < 0 or choice_index >= choices.size():
		return res
	var ch: Dictionary = choices[choice_index]
	var out: Dictionary = ch.get("outcome", {})
	var alt: Dictionary = ch.get("if_owned", {})
	if not alt.is_empty() and Equipment.has(shop, str(alt.id)):
		out = alt.get("outcome", {})
	var day := int(Equipment.sget(shop, "day", 1))
	if out.has("money"):
		var m := float(out.money)
		Equipment.sset(shop, "money", float(Equipment.sget(shop, "money", 0.0)) + m)
		res.money = m
	if out.has("reputation") and int(out.reputation) != 0:
		var rp := int(out.reputation)
		Equipment.sset(shop, "reputation", maxi(0, int(Equipment.sget(shop, "reputation", 0)) + rp))
		res.reputation = rp
	if out.has("lose_sheet"):
		res.sheets_lost = _lose_sheets(shop, int(out.lose_sheet))
	for sid in out.get("supplies", {}):
		var s: Dictionary = extra.get("supplies", {})
		s[sid] = int(s.get(sid, 0)) + int(out.supplies[sid])
		extra["supplies"] = s
	if out.has("mood") and int(out.mood) != 0:
		Pets.add_mood(extra, int(out.mood))
	if out.has("modifier"):
		var md: Dictionary = out.modifier
		var mods: Array = extra.get("modifiers", [])
		mods.append({"kind": md.kind, "value": md.value, "until_day": day + int(md.get("days", 1))})
		extra["modifiers"] = mods
	if out.has("open_bill"):
		var ob: Dictionary = out.open_bill
		var bills: Array = extra.get("bills", [])
		var due_day := day + int(ob.get("due_in", 5))
		bills.append({"id": "%s-d%d" % [event.get("id", "evt"), day], "kind": "event", "label": ob.label,
			"amount": float(ob.amount), "due_day": due_day, "late": false, "overdue_days": 0})
		extra["bills"] = bills
	if out.has("offer"):
		var c: Dictionary = (out.offer as Dictionary).duplicate(true)
		c["id"] = "%s-d%d" % [c.id, day]
		c["offered_day"] = day
		c["deadline_day"] = day + int(c.get("deadline_days", 3))
		var offers: Array = Equipment.sget(shop, "offers", [])
		offers.append(c)
		Equipment.sset(shop, "offers", offers)
	var seen: Dictionary = extra.get("events_seen", {})
	seen[event.id] = day
	extra["events_seen"] = seen
	res["text"] = event.get("text", "")
	return res


## Active modifier value (sum) for a kind, e.g. "discount_streaky", "rent_add", "quality_mult" (product).
static func modifier(extra: Dictionary, kind: String, day: int) -> float:
	var v := 1.0 if kind.ends_with("_mult") else 0.0
	for m in extra.get("modifiers", []):
		if m.kind == kind and int(m.until_day) >= day:
			if kind.ends_with("_mult"):
				v *= float(m.value)
			else:
				v += float(m.value)
	return v
