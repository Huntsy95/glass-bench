class_name ShopState
## Player shop: money, reputation, inventory, tools, cosmetics, contracts.
## Everything round-trips through to_dict/from_dict (JSON-safe).

const ITEMS_PATH := "res://data/shop_items.json"
const MIN_SCRAP_AREA := 4.0   ## sq in; smaller offcuts are discarded
const START_MONEY := 200.0
const LATE_GRACE_DAYS := 3    ## days past deadline before a contract lapses

var money := START_MONEY
var reputation := 0
var day := 1
## glass_id -> {size_key: count}
var sheets: Dictionary = {}
## Array of GlassStock items (offcuts remember their exact shape and holes).
var stock: Array = []
var scrap: Array:  ## legacy alias for stock
	get: return stock
var tools: Array = ["hand_cutter"]
var cosmetics: Array = []
var active_contracts: Array = []
var offers: Array = []
## Counters for cosmetic unlocks.
var stats := {"contracts_completed": 0, "perfect_grades": 0, "low_waste_jobs": 0}

static var _items: Dictionary = {}


static func items() -> Dictionary:
	if _items.is_empty():
		var f := FileAccess.open(ITEMS_PATH, FileAccess.READ)
		if f != null:
			var d: Variant = JSON.parse_string(f.get_as_text())
			if d is Dictionary:
				_items = d
	return _items


static func tool_def(id: String) -> Dictionary:
	for t in items().get("tools", []):
		if t.id == id:
			return t
	return {}


func has_tool(id: String) -> bool:
	return tools.has(id)


func buy_tool(id: String) -> bool:
	var d := tool_def(id)
	if d.is_empty() or has_tool(id) or money < float(d.price):
		return false
	money -= float(d.price)
	tools.append(id)
	return true


## Combined effect of owned tools: accuracy sums, cut_speed takes the best,
## waste_mult/blowout_mult multiply, enables_circles is any.
func tool_effects() -> Dictionary:
	var e := {"accuracy": 0.0, "cut_speed": 1.0, "waste_mult": 1.0, "blowout_mult": 1.0, "enables_circles": false}
	for id in tools:
		var fx: Dictionary = tool_def(id).get("effects", {})
		e.accuracy += float(fx.get("accuracy", 0.0))
		e.cut_speed = maxf(e.cut_speed, float(fx.get("cut_speed", 1.0)))
		e.waste_mult *= float(fx.get("waste_mult", 1.0))
		e.blowout_mult *= float(fx.get("blowout_mult", 1.0))
		if fx.get("enables_circles", false):
			e.enables_circles = true
	return e


## Buy `count` sheets of `glass` (library entry) at `size`. Returns false if too poor.
## discount: store discount fraction, e.g. Pets.bonus(extra, "store_discount").
func buy_sheet(glass: Dictionary, size: String, count: int = 1, discount := 0.0) -> bool:
	var cost := Economy.store_price(glass, size, discount) * count
	if count < 1 or money < cost:
		return false
	money -= cost
	var per: Dictionary = sheets.get(glass.id, {})
	per[size] = int(per.get(size, 0)) + count
	sheets[glass.id] = per
	return true


func sheet_count(glass_id: String, size: String) -> int:
	return int((sheets.get(glass_id, {}) as Dictionary).get(size, 0))


func use_sheet(glass_id: String, size: String) -> bool:
	if sheet_count(glass_id, size) < 1:
		return false
	sheets[glass_id][size] -= 1
	return true


## Add a stock item (see GlassStock). Returns false if it is too small / thin to keep.
func add_stock(item: Dictionary) -> bool:
	if GlassStock.usable_area(item) < MIN_SCRAP_AREA:
		return false
	stock.append(item)
	return true


## Store the leftovers of a cut, keeping only those that pass the offcut tier (GlassStock
## keep_offcut). tier "" reads the player's setting. Returns the items actually kept.
func store_offcuts(items: Array, tier := "", sizes: Dictionary = {}) -> Array:
	if tier == "":
		var t := GlassStock.saved_offcut_tier()
		tier = t.tier
		sizes = t.sizes
	var kept: Array = []
	for it in GlassStock.filter_offcuts(items, tier, sizes):
		if add_stock(it):
			kept.append(it)
	return kept


## Stock items of `glass_id`, smallest usable area first.
func stock_for(glass_id: String) -> Array:
	var out := stock.filter(func(it): return it.glass_id == glass_id)
	out.sort_custom(func(a, b) -> bool: return GlassStock.usable_area(a) < GlassStock.usable_area(b))
	return out


func remove_stock(id: String) -> bool:
	for i in stock.size():
		if stock[i].id == id:
			stock.remove_at(i)
			return true
	return false


## Area-only scrap -> square offcut.
func add_scrap(glass_id: String, area_sq_in: float) -> bool:
	return add_stock(GlassStock.square_offcut(glass_id, area_sq_in, day))


## Remove and return the smallest stock item of `glass_id` with usable area >= min_area, or {}.
func take_scrap(glass_id: String, min_area: float) -> Dictionary:
	for it in stock_for(glass_id):
		if GlassStock.usable_area(it) >= min_area:
			remove_stock(it.id)
			return it
	return {}


func scrap_area(glass_id: String) -> float:
	var a := 0.0
	for s in stock_for(glass_id):
		a += GlassStock.usable_area(s)
	return a


func refresh_offers(rng: RandomNumberGenerator, count: int = 3) -> void:
	offers.clear()
	for i in count:
		var c := Contracts.generate(rng, reputation, day)
		if not c.is_empty():
			offers.append(c)


func accept_contract(id: String) -> bool:
	for i in offers.size():
		if offers[i].id == id:
			var c: Dictionary = offers[i]
			offers.remove_at(i)
			c["deadline_day"] = day + int(c.deadline_days)
			c["accepted_day"] = day
			active_contracts.append(c)
			return true
	return false


func find_contract(id: String) -> Dictionary:
	for c in active_contracts:
		if c.id == id:
			return c
	return {}


## Evaluate and settle an active contract. Returns evaluate()'s dict (plus
## "unlocked" cosmetic ids), or {} if the contract isn't active.
## summary.days_taken is filled from accepted_day if missing.
func complete_contract(id: String, summary: Dictionary) -> Dictionary:
	var c := find_contract(id)
	if c.is_empty():
		return {}
	var s := summary.duplicate()
	if not s.has("days_taken"):
		s["days_taken"] = day - int(c.accepted_day)
	var r := Contracts.evaluate(c, s)
	active_contracts.erase(c)
	money += float(r.payout) + float(r.bonus)
	reputation = maxi(0, reputation + int(r.reputation_delta))
	if r.meets_requirements:
		stats.contracts_completed += 1
		if Contracts.grade_value(s.get("grade", "F")) >= 4:
			stats.perfect_grades += 1
		if float(s.get("waste_pct", 100.0)) <= 10.0:
			stats.low_waste_jobs += 1
	r["unlocked"] = check_unlocks()
	return r


## Advance one day; lapsed contracts (past deadline + grace) cost 1 reputation.
## Returns ids of lapsed contracts.
func advance_day() -> Array:
	day += 1
	var lapsed: Array = []
	for c in active_contracts.duplicate():
		if day > int(c.deadline_day) + LATE_GRACE_DAYS:
			active_contracts.erase(c)
			lapsed.append(c.id)
			reputation = maxi(0, reputation - 1)
	return lapsed


func _unlock_met(u: Dictionary) -> bool:
	match u.get("type", ""):
		"default": return true
		"reputation": return reputation >= int(u.count)
		_: return int(stats.get(u.type, 0)) >= int(u.count)


## Unlock any cosmetics whose conditions are met; returns newly unlocked ids.
func check_unlocks() -> Array:
	var out: Array = []
	for c in items().get("cosmetics", []):
		if not cosmetics.has(c.id) and _unlock_met(c.unlock):
			cosmetics.append(c.id)
			out.append(c.id)
	return out


func to_dict() -> Dictionary:
	return {"money": money, "reputation": reputation, "day": day, "sheets": sheets.duplicate(true),
		"stock": stock.map(GlassStock.to_dict), "tools": tools.duplicate(), "cosmetics": cosmetics.duplicate(),
		"active_contracts": active_contracts.duplicate(true), "offers": offers.duplicate(true),
		"stats": stats.duplicate()}


static func from_dict(d: Dictionary) -> ShopState:
	var s := ShopState.new()
	s.money = float(d.get("money", START_MONEY))
	s.reputation = int(d.get("reputation", 0))
	s.day = int(d.get("day", 1))
	s.sheets = (d.get("sheets", {}) as Dictionary).duplicate(true)
	for k in s.sheets:
		for sz in s.sheets[k]:
			s.sheets[k][sz] = int(s.sheets[k][sz])
	for it in d.get("stock", []):
		s.stock.append(GlassStock.from_dict(it))
	for it in d.get("scrap", []):  # old saves: {glass_id, area}
		s.add_scrap(str(it.glass_id), float(it.area))
	s.tools = (d.get("tools", ["hand_cutter"]) as Array).duplicate()
	s.cosmetics = (d.get("cosmetics", []) as Array).duplicate()
	s.active_contracts = (d.get("active_contracts", []) as Array).duplicate(true)
	s.offers = (d.get("offers", []) as Array).duplicate(true)
	var st: Dictionary = d.get("stats", {})
	for k in s.stats:
		s.stats[k] = int(st.get(k, 0))
	return s


## --- Save file ------------------------------------------------------------------------------
const SAVE_PATH := "user://shop.json"


static func load_saved(path := SAVE_PATH) -> ShopState:
	if FileAccess.file_exists(path):
		var f := FileAccess.open(path, FileAccess.READ)
		if f != null:
			var d: Variant = JSON.parse_string(f.get_as_text())
			if d is Dictionary:
				return from_dict(d)
	return ShopState.new()


func save(path := SAVE_PATH) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(to_dict()))


## True when the shop holds any stock (a sheet or an offcut) of `glass_id`.
func owns_glass(glass_id: String) -> bool:
	return not stock_for(glass_id).is_empty() or not (sheets.get(glass_id, {}) as Dictionary).is_empty()
