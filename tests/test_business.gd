extends SceneTree
## godot --headless --path . --script res://tests/test_business.gd

var failures := 0


func _init() -> void:
	_test_tools_and_board()
	_test_bills()
	_test_events()
	_test_pets()
	_test_json()
	print("FAILED: %d" % failures if failures else "All tests passed.")
	quit(1 if failures else 0)


func check(cond: bool, label: String) -> void:
	if cond:
		print("  ok  ", label)
	else:
		failures += 1
		printerr("  FAIL ", label)


func _shop() -> Dictionary:
	return {"money": 500.0, "reputation": 5, "day": 1, "tools": ["hand_cutter"], "sheets": {"g1": {"12x12": 2}},
		"offers": [], "stats": {"contracts_completed": 0, "perfect_grades": 0, "low_waste_jobs": 0}}


func _test_tools_and_board() -> void:
	var s := _shop()
	check(not Equipment.allowed_tools(s).has("circle_2p"), "circle_2p blocked without cutter")
	check(not Equipment.allowed_tools(s).has("circle"), "circle blocked without cutter")
	check(Equipment.allowed_tools(s).has("line") and Equipment.allowed_tools(s).has("arc"), "line/arc allowed")
	check(Equipment.buy(s, "circle_cutter"), "buy circle cutter")
	for t in ["circle", "circle_d", "circle_2p", "circle_3p", "circle_ttr"]:
		check(Equipment.allowed_tools(s).has(t), "%s allowed with cutter" % t)
	check(Equipment.max_panel(_shop()) == Vector2(12, 12), "start board 12x12")
	var big := {"width_in": 20, "height_in": 10, "must_include_circle": false}
	var r := Equipment.can_take(big, _shop())
	check(not r.ok and r.reasons.size() == 1, "big contract gated by board")
	check(Equipment.buy(s, "board_18x24"), "buy bench")
	check(Equipment.can_take(big, s).ok, "bench allows 20x10 (rotated fit)")
	var circ := {"width_in": 10, "height_in": 10, "must_include_circle": true}
	check(not Equipment.can_take(circ, _shop()).ok, "circle contract needs cutter")
	check(Equipment.effects(_shop()).accuracy == 0.0, "no accuracy at start")
	Equipment.buy(s, "cutter_ergo")
	check(Equipment.effects(s).fatigue_mult < 0.7, "ergo cutter lowers fatigue")
	check(not Equipment.buy({"money": 1.0, "tools": []}, "grinder_pro"), "can't afford grinder")
	check(Equipment.job_supply_effects([]).quality_mult < 1.0, "no flux skimps quality")
	check(Equipment.job_supply_effects(["flux"]).quality_mult >= 1.0, "flux keeps quality")


func _test_bills() -> void:
	var s := _shop()
	var ex := Bills.new_extra(400.0)
	check(Bills.due(s, 6, ex).is_empty(), "nothing due day 6")
	var d7 := Bills.due(s, 7, ex)
	check(d7.size() == 2 and d7[0].kind == "rent", "rent + loan due day 7")
	check(Bills.due(s, 14, ex).size() == 3, "utilities day 14")
	s.day = 7
	Bills.tick(s, ex)
	check(ex.debt > 400.0, "debt interest accrued")
	check(Bills.open_bills(ex).size() == 2, "2 open bills")
	var rent: Dictionary = Bills.open_bills(ex)[0]
	var m0: float = s.money
	check(Bills.pay(s, rent, ex) and s.money == m0 - rent.amount, "pay rent")
	var loan: Dictionary = Bills.open_bills(ex)[0]
	var debt0: float = ex.debt
	Bills.pay(s, loan, ex)
	check(ex.debt < debt0, "loan payment reduces debt")
	# overdue
	var s2 := _shop()
	var e2 := Bills.new_extra(0.0)
	s2.day = 7
	Bills.tick(s2, e2)
	var amt: float = e2.bills[0].amount
	s2.day = 10
	var t := Bills.tick(s2, e2)
	check(t.penalties.size() == 1 and s2.reputation == 4, "late penalty: rep -1")
	check(e2.bills[0].amount > amt, "late fee added")
	check(Bills.status(e2) == "warning", "eviction warning")
	s2.day = 20
	e2.bills.append({"id": "rent-x", "kind": "rent", "label": "r", "amount": 45.0, "due_day": 10, "late": true, "overdue_days": 10})
	e2.bills.append({"id": "rent-y", "kind": "rent", "label": "r", "amount": 45.0, "due_day": 3, "late": true, "overdue_days": 10})
	check(Bills.status(e2) == "evicted", "evicted at 3 overdue rents")
	var s3 := _shop()
	s3.tools.append("board_24x36")
	check(Bills.rent_amount(s3) > Bills.rent_amount(_shop()), "rent escalates with bench")


func _test_events() -> void:
	var ex := Bills.new_extra()
	var a := RandomNumberGenerator.new()
	var b := RandomNumberGenerator.new()
	a.seed = 42
	b.seed = 42
	var ra: Array = []
	var rb: Array = []
	for d in range(1, 60):
		var e: Variant = Events.roll(a, _shop(), d, {})
		ra.append(e.id if e != null else "")
		var e2: Variant = Events.roll(b, _shop(), d, {})
		rb.append(e2.id if e2 != null else "")
	check(ra == rb, "roll deterministic by seed")
	check(ra.any(func(x: String) -> bool: return x != ""), "some events fire")
	# conditions: pet-only events never fire without the pet
	var bad := false
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for d in range(1, 400):
		var e: Variant = Events.roll(rng, _shop(), d, {})
		if e != null and e.conditions.has("has_pet"):
			bad = true
	check(not bad, "pet events not rolled without pet")
	check(not Events.conditions_met(_find("water_bill"), _shop(), 1, {}), "min_day respected")
	# apply
	var cat := _find("cat_sheet")
	var s := _shop()
	var ex2 := {"pets": {"shop_cat": {}}}
	Events.apply(s, cat, 0, ex2)
	check(s.sheets.g1["12x12"] == 1, "cat knocks a sheet")
	var s2 := _shop()
	s2.tools.append("sheet_rack")
	Events.apply(s2, cat, 0, {"pets": {"shop_cat": {}}})
	check(s2.sheets.g1["12x12"] == 2, "sheet rack protects")
	var wb := _find("water_bill")
	var s3 := _shop()
	Events.apply(s3, wb, 0, {})
	check(s3.money == 478.0, "water bill paid")
	var ex3 := Bills.new_extra()
	Events.apply(s3, wb, 1, ex3)
	check(ex3.bills.size() == 1, "water bill deferred to open bill")
	var k := _find("kid_suncatcher")
	Events.apply(s3, k, 0, ex3)
	check(s3.offers.size() == 1, "kid offer added")
	check(ex3.events_seen.has("kid_suncatcher"), "event recorded")
	var sale := _find("streaky_sale")
	Events.apply(s3, sale, 0, ex3)
	check(Events.modifier(ex3, "discount_streaky", 1) == 0.2, "sale modifier active")


func _find(id: String) -> Dictionary:
	for e in Events.all():
		if e.id == id:
			return e
	return {}


func _test_pets() -> void:
	var s := _shop()
	s.reputation = 8
	var ex := Bills.new_extra()
	check(Pets.available(s, ex).has("magpie_crow") and not Pets.available(s, ex).has("shop_cat"), "unlocks by stats/rep")
	check(Pets.adopt(s, ex, "magpie_crow") and ex.pets.has("magpie_crow"), "adopt crow")
	check(Pets.bonuses(ex).scrap_find_chance > 0.0, "crow bonus active")
	var m0: float = s.money
	var r := Pets.daily_tick(s, ex)
	check(is_equal_approx(s.money, m0 - 1.0), "food deducted daily")
	check(r.fed.size() == 1, "pet fed")
	s.money = 0.0
	Pets.daily_tick(s, ex)
	check(is_equal_approx(Pets.bonuses(ex).scrap_find_chance, 0.15), "bonus halves after 1 hungry day")
	Pets.daily_tick(s, ex)
	check(Pets.bonuses(ex).scrap_find_chance == 0.0, "bonus gone after 2 hungry days")
	Pets.daily_tick(s, ex)
	var r4 := Pets.daily_tick(s, ex)
	check(r4.left.has("magpie_crow") and ex.pets.is_empty(), "pet leaves after 4 unfed days")
	s.stats.contracts_completed = 3
	check(Pets.available(s, ex).has("shop_cat"), "cat unlocked at 3 contracts")


func _test_json() -> void:
	var raw := {}
	for n in ["equipment", "events", "pets"]:
		var f := FileAccess.open("res://data/%s.json" % n, FileAccess.READ)
		var d: Variant = JSON.parse_string(f.get_as_text()) if f != null else null
		check(d is Dictionary, "%s.json parses" % n)
		raw[n] = d if d is Dictionary else {}
	var eq_ids := {}
	for it in raw.equipment.items:
		eq_ids[it.id] = true
	var ok := true
	for al in raw.equipment.aliases.values():
		ok = ok and eq_ids.has(al)
	check(ok, "aliases resolve")
	var dt: Array = raw.equipment.draw_tools
	ok = true
	for it in raw.equipment.items:
		for u in it.get("unlocks", []):
			ok = ok and dt.has(u)
	check(ok, "unlock tool ids are draw tools")
	var pet_ids := {}
	for p in raw.pets.pets:
		pet_ids[p.id] = true
	check(raw.pets.pets.size() >= 6, ">= 6 pets")
	ok = true
	var ut := ["contracts_completed", "perfect_grades", "low_waste_jobs", "reputation"]
	for p in raw.pets.pets:
		ok = ok and ut.has(p.unlock.type)
	check(ok, "pet unlock types valid")
	ok = raw.events.events.size() >= 20
	check(ok, ">= 20 events")
	ok = true
	for e in raw.events.events:
		var c: Dictionary = e.conditions
		ok = ok and (not c.has("has_pet") or pet_ids.has(c.has_pet)) and (not c.has("lacks_pet") or pet_ids.has(c.lacks_pet))
		ok = ok and (not c.has("has_equipment") or eq_ids.has(c.has_equipment))
		for ch in e.choices:
			if ch.has("if_owned"):
				ok = ok and eq_ids.has(ch.if_owned.id)
			for out in [ch.outcome, ch.get("if_owned", {}).get("outcome", {})]:
				for sid in out.get("supplies", {}):
					ok = ok and eq_ids.has(sid)
	check(ok, "event references (pets/equipment/supplies) exist")
