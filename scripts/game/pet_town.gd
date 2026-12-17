class_name PetTown
extends RefCounted
## Pet town idle layer: each pet earns its own currency over time into a capped purse.
## Buildings (Bank, Vault, pet houses, Adoption Center...) cost pet currency.
## Everything tunable lives in data/pet_town.json; the state is a plain Dictionary saved to
## user://pet_town.json so tests can run on their own state without touching the save.
## State: {"pets": [ids], "wallet": {currency: float}, "buildings": [ids, "house:<pet>"], "last": unix}

signal changed

const PATH := "res://data/pet_town.json"
const SAVE_PATH := "user://pet_town.json"
const DAY := 86400.0

static var _cache: Dictionary = {}

var state: Dictionary = {}
var save_path := SAVE_PATH


static func data() -> Dictionary:
	if _cache.is_empty():
		var f := FileAccess.open(PATH, FileAccess.READ)
		if f:
			var d: Variant = JSON.parse_string(f.get_as_text())
			if d is Dictionary:
				_cache = d
	return _cache


static func roster() -> Array:
	return data().get("pets", [])


static func pet_def(id: String) -> Dictionary:
	for p in roster():
		if p.id == id:
			return p
	return {}


static func building_def(id: String) -> Dictionary:
	var base := id.split(":")[0]
	for b in data().get("buildings", []):
		if b.id == base:
			return b
	return {}


static func currency_name(c: String) -> String:
	return str(data().get("currencies", {}).get(c, {}).get("name", c.capitalize()))


static func currency_color(c: String) -> Color:
	return Color.from_string(str(data().get("currencies", {}).get(c, {}).get("color", "#cccccc")), Color.GRAY)


static func fresh_state(now: float) -> Dictionary:
	var w := {}
	for c in data().get("currencies", {}):
		w[c] = 0.0
	return {"pets": (data().get("starter_pets", []) as Array).duplicate(), "wallet": w, "buildings": [], "upgrades": [], "last": now}


static func load_saved(path := SAVE_PATH) -> PetTown:
	var t := PetTown.new()
	t.save_path = path
	var now := Time.get_unix_time_from_system()
	var f := FileAccess.open(path, FileAccess.READ)
	var d: Variant = JSON.parse_string(f.get_as_text()) if f else null
	t.state = d if d is Dictionary else fresh_state(now)
	for k in ["pets", "buildings", "upgrades"]:
		if not t.state.has(k):
			t.state[k] = []
	if not t.state.has("wallet"):
		t.state.wallet = {}
	t.catch_up(now)
	return t


func save() -> void:
	var f := FileAccess.open(save_path, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(state, " "))


# ---------- queries ----------

func owns_pet(id: String) -> bool:
	return id in state.pets


func has_building(id: String) -> bool:
	return id in state.buildings


## The biggest cap and its daily interest among owned bank-kind buildings (town-wide Bank).
func cap() -> float:
	var c := float(data().get("purse_cap", 50))
	for b in data().get("buildings", []):
		if b.get("kind", "") == "bank" and has_building(b.id):
			c = maxf(c, float(b.get("cap", c)))
	return c + upgrade_sum("cap_add")


func interest_per_day() -> float:
	var r := 0.0
	for b in data().get("buildings", []):
		if b.get("kind", "") == "bank" and has_building(b.id):
			r = maxf(r, float(b.get("interest_per_day", 0.0)))
	return r + (upgrade_sum("interest_add") if r > 0.0 else 0.0)


func amount(c: String) -> float:
	return float(state.wallet.get(c, 0.0))


func whole(c: String) -> int:
	return int(floor(amount(c) + 0.0001))


## Currency per minute for one pet (house bonus included).
func rate(pet_id: String) -> float:
	var p := pet_def(pet_id)
	var r := float(p.get("earn_per_min", 0.0))
	for b in data().get("buildings", []):
		if b.get("per_pet", false) and has_building("%s:%s" % [b.id, pet_id]):
			r *= float(b.get("earn_mult", 1.0))
	return r * upgrade_mult("rate", pet_id)


## Coins per second for one pet (the idle readout).
func rate_per_sec(pet_id: String) -> float:
	return rate(pet_id) / 60.0


# ---------- upgrades ----------
## Upgrade ids are "<building>/<upgrade>", e.g. "house:crow/bed" or "bank/deposit".

## Upgrade defs of a building id, resolved for per-pet themes and sound packs.
static func upgrades_of(building: String) -> Array:
	var set_name := str(building_def(building).get("upgrades", ""))
	var out: Array = []
	for u in data().get("upgrade_sets", {}).get(set_name, []):
		var d: Dictionary = (u as Dictionary).duplicate()
		d["uid"] = "%s/%s" % [building, u.id]
		if d.get("from_pet", false):
			var pet := pet_def(building.get_slice(":", 1))
			if d.kind == "theme":
				d["theme"] = str(pet.get("theme", {}).get("id", ""))
				d["name"] = "%s theme" % pet.get("theme", {}).get("name", "")
			elif d.kind == "sound_pack":
				d["sound_pack"] = str(pet.get("sound_pack", {}).get("id", ""))
				d["name"] = "%s sounds" % pet.get("sound_pack", {}).get("name", "")
		out.append(d)
	return out


static func upgrade_def(uid: String) -> Dictionary:
	for u in upgrades_of(uid.get_slice("/", 0)):
		if u.uid == uid:
			return u
	return {}


func has_upgrade(uid: String) -> bool:
	return uid in state.get("upgrades", [])


## Owned upgrades of a kind. pet_id "" = every owned upgrade of that kind.
func _owned_upgrades(kind: String) -> Array:
	var out: Array = []
	for uid in state.get("upgrades", []):
		var u := upgrade_def(str(uid))
		if u.get("kind", "") == kind:
			out.append(u)
	return out


func upgrade_sum(kind: String) -> float:
	var t := 0.0
	for u in _owned_upgrades(kind):
		t += float(u.get("value", 0.0))
	return t


## Product of owned multipliers of a kind that apply to this pet: its own buildings' and the
## town-wide ones (upgrades on buildings that are not per-pet).
func upgrade_mult(kind: String, pet_id: String) -> float:
	var m := 1.0
	for u in _owned_upgrades(kind):
		var b := str(u.uid).get_slice("/", 0)
		var owner := b.get_slice(":", 1) if b.contains(":") else ""
		if owner == "" or owner == pet_id:
			m *= float(u.get("value", 1.0))
	return m


## Coins a click on this pet's home gives (Treat jar upgrades). 0 = clicking does nothing.
func tap_value(pet_id: String) -> int:
	var v := 0.0
	for u in _owned_upgrades("tap"):
		if str(u.uid).get_slice("/", 0).get_slice(":", 1) == pet_id:
			v += float(u.get("value", 0))
	return int(v)


func tap(pet_id: String) -> int:
	var v := tap_value(pet_id)
	if v > 0:
		add(str(pet_def(pet_id).get("currency", "")), v)
		changed.emit()
	return v


func offline_hours() -> float:
	return float(data().get("offline_cap_hours", 8)) + upgrade_sum("offline_add")


## Vanity looks owned on a building ("mat", "flowers", "gold"...).
func looks(building: String) -> Array:
	var out: Array = []
	for u in upgrades_of(building):
		if u.get("kind", "") == "vanity" and has_upgrade(u.uid):
			out.append(str(u.get("look", "")))
	return out


func unlocked_themes() -> Array:
	return _owned_upgrades("theme").map(func(u: Dictionary) -> String: return str(u.get("theme", "")))


func unlocked_sound_packs() -> Array:
	return _owned_upgrades("sound_pack").map(func(u: Dictionary) -> String: return str(u.get("sound_pack", "")))


## Theme definitions for Themes (id, name, primary, dark) from pets and the shared list.
static func theme_defs() -> Array:
	var out: Array = (data().get("themes", []) as Array).duplicate()
	for p in roster():
		if p.has("theme"):
			out.append(p.theme)
	return out


static func sound_pack_defs() -> Array:
	var out: Array = (data().get("sound_packs", []) as Array).duplicate()
	for p in roster():
		if p.has("sound_pack"):
			out.append(p.sound_pack)
	return out


func upgrade_cost(uid: String) -> Dictionary:
	var u := upgrade_def(uid)
	var c: Variant = u.get("cost", {})
	if c is Dictionary:
		return c
	var b := uid.get_slice("/", 0)
	return {str(pet_def(b.get_slice(":", 1)).get("currency", "")): float(c)}


func upgrade_blocker(uid: String) -> String:
	var u := upgrade_def(uid)
	if u.is_empty():
		return "Unknown"
	if has_upgrade(uid):
		return "Owned"
	var b := uid.get_slice("/", 0)
	if not has_building(b):
		return "Build it first"
	if u.has("requires") and not has_upgrade("%s/%s" % [b, u.requires]):
		return "Needs %s first" % upgrade_def("%s/%s" % [b, u.requires]).get("name", u.requires)
	var cost := upgrade_cost(uid)
	for c in cost:
		if float(cost[c]) > cap() + 0.0001:
			return "Purse too small (%d max)" % int(cap())
	if not can_afford(cost):
		return "Not enough yet"
	return ""


func buy_upgrade(uid: String) -> bool:
	if upgrade_blocker(uid) != "":
		return false
	var cost := upgrade_cost(uid)
	for c in cost:
		state.wallet[c] = amount(c) - float(cost[c])
	state.upgrades.append(uid)
	changed.emit()
	return true


## A pet's own buildings, in order: ["house:crow", "work:crow"].
static func pet_buildings(pet_id: String) -> Array:
	var out: Array = []
	for b in data().get("buildings", []):
		if b.get("per_pet", false):
			out.append("%s:%s" % [b.id, pet_id])
	return out


## Themed name and drawing style of a pet building ("house:crow" -> Nest Tower / nest).
static func pet_building_look(id: String) -> Dictionary:
	var b := building_def(id)
	var homes: Array = pet_def(id.get_slice(":", 1)).get("homes", [])
	var slot := int(b.get("slot", 0))
	if slot < homes.size():
		return homes[slot]
	return {"name": str(b.get("name", id)), "style": "house"}


## Cost dictionary of a building id ("bank", "house:crow") or of adopting a pet ("pet:spider").
func cost_of(id: String) -> Dictionary:
	if id.begins_with("pet:"):
		return pet_def(id.substr(4)).get("adopt_cost", {})
	var b := building_def(id)
	if b.get("per_pet", false):
		var pid := id.get_slice(":", 1)
		return {str(pet_def(pid).get("currency", "")): float(b.get("cost_own", 0))}
	return b.get("cost", {})


func can_afford(cost: Dictionary) -> bool:
	for c in cost:
		if amount(c) + 0.0001 < float(cost[c]):
			return false
	return true


## "" when id can be bought now, otherwise why not (shown in the tooltip).
func blocker(id: String) -> String:
	if id.begins_with("pet:"):
		var pid := id.substr(4)
		if owns_pet(pid):
			return "Already in your town"
		if not has_building("adoption"):
			return "Build the Adoption Center first"
	else:
		if has_building(id):
			return "Built"
		var b := building_def(id)
		if b.is_empty():
			return "Unknown"
		if b.get("kind", "") == "soon":
			return "Coming later"
		if b.get("per_pet", false):
			var pid := id.get_slice(":", 1)
			if not owns_pet(pid):
				return "Adopt this pet first"
			if b.has("requires") and not has_building("%s:%s" % [b.requires, pid]):
				return "Needs the %s first" % pet_building_look("%s:%s" % [b.requires, pid]).get("name", "")
		elif b.has("requires") and not has_building(str(b.requires)):
			return "Needs the %s first" % building_def(str(b.requires)).get("name", b.requires)
	var cost := cost_of(id)
	for c in cost:
		if float(cost[c]) > cap() + 0.0001:
			return "Your purse holds only %d %s. Build the Bank" % [int(cap()), currency_name(c)]
	if not can_afford(cost):
		return "Not enough yet"
	return ""


static func cost_text(cost: Dictionary) -> String:
	if cost.is_empty():
		return "Free"
	var parts: Array = []
	for c in cost:
		parts.append("%d %s" % [int(cost[c]), currency_name(c)])
	return ", ".join(parts)


# ---------- changes ----------

func buy(id: String) -> bool:
	if blocker(id) != "":
		return false
	var cost := cost_of(id)
	for c in cost:
		state.wallet[c] = amount(c) - float(cost[c])
	if id.begins_with("pet:"):
		state.pets.append(id.substr(4))
	else:
		state.buildings.append(id)
	changed.emit()
	return true


func add(c: String, v: float) -> void:
	state.wallet[c] = clampf(amount(c) + v, 0.0, maxf(cap(), amount(c)))


## Advance the town by dt seconds: every pet earns into its purse, then savings earn interest.
## Purses never pass the cap (anything over it is lost, which is why the Bank matters).
func tick(dt: float) -> void:
	if dt <= 0.0:
		return
	for pid in state.pets:
		var c := str(pet_def(pid).get("currency", ""))
		if c != "":
			add(c, rate(pid) * dt / 60.0)
	var r := interest_per_day()
	if r > 0.0:
		var f := pow(1.0 + r, dt / DAY)
		for c in state.wallet:
			add(c, amount(c) * (f - 1.0))
	state.last = float(state.get("last", 0.0)) + dt
	changed.emit()


## Earnings for the time the app was closed, capped at offline_cap_hours. Returns seconds credited.
func catch_up(now: float) -> float:
	var last := float(state.get("last", now))
	var gone := clampf(now - last, 0.0, offline_hours() * 3600.0)
	tick(gone)
	state.last = now
	return gone


## A finished job pays every pet's currency by grade (end report).
func job_payout(grade: String) -> int:
	var v := int(data().get("job_payout", {}).get(grade, 0))
	for pid in state.pets:
		add(str(pet_def(pid).get("currency", "")), v * upgrade_mult("payout_mult", pid))
	changed.emit()
	return v


## PROPOSED bonuses (not approved yet): 1.0 when an owned pet carries bonus_key, else 0.
## Gameplay code should go through this so the roster can change in data only.
func bonus(key: String) -> float:
	for pid in state.pets:
		if str(pet_def(pid).get("bonus_key", "")) == key and key != "":
			return 1.0
	return 0.0
