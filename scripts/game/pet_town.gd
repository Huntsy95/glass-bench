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
	return {"pets": (data().get("starter_pets", []) as Array).duplicate(), "wallet": w, "buildings": [], "last": now}


static func load_saved(path := SAVE_PATH) -> PetTown:
	var t := PetTown.new()
	t.save_path = path
	var now := Time.get_unix_time_from_system()
	var f := FileAccess.open(path, FileAccess.READ)
	var d: Variant = JSON.parse_string(f.get_as_text()) if f else null
	t.state = d if d is Dictionary else fresh_state(now)
	for k in ["pets", "buildings"]:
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
	return c


func interest_per_day() -> float:
	var r := 0.0
	for b in data().get("buildings", []):
		if b.get("kind", "") == "bank" and has_building(b.id):
			r = maxf(r, float(b.get("interest_per_day", 0.0)))
	return r


func amount(c: String) -> float:
	return float(state.wallet.get(c, 0.0))


func whole(c: String) -> int:
	return int(floor(amount(c) + 0.0001))


## Currency per minute for one pet (house bonus included).
func rate(pet_id: String) -> float:
	var p := pet_def(pet_id)
	var r := float(p.get("earn_per_min", 0.0))
	if has_building("house:" + pet_id):
		r *= float(building_def("house").get("earn_mult", 1.0))
	return r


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
		if b.has("requires") and not has_building(str(b.requires)):
			return "Needs the %s first" % building_def(str(b.requires)).get("name", b.requires)
		if b.get("per_pet", false) and not owns_pet(id.get_slice(":", 1)):
			return "Adopt this pet first"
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
	var gone := clampf(now - last, 0.0, float(data().get("offline_cap_hours", 8)) * 3600.0)
	tick(gone)
	state.last = now
	return gone


## A finished job pays every pet's currency by grade (end report).
func job_payout(grade: String) -> int:
	var v := int(data().get("job_payout", {}).get(grade, 0))
	for pid in state.pets:
		add(str(pet_def(pid).get("currency", "")), v)
	changed.emit()
	return v


## PROPOSED bonuses (not approved yet): 1.0 when an owned pet carries bonus_key, else 0.
## Gameplay code should go through this so the roster can change in data only.
func bonus(key: String) -> float:
	for pid in state.pets:
		if str(pet_def(pid).get("bonus_key", "")) == key and key != "":
			return 1.0
	return 0.0
