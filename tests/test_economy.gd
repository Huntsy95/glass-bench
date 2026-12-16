extends SceneTree
## godot --headless --path . --script res://tests/test_economy.gd

var failures := 0


func check(cond: bool, label: String) -> void:
	if cond:
		print("  ok  ", label)
	else:
		failures += 1
		printerr("  FAIL ", label)


func _init() -> void:
	_test_generator()
	_test_evaluate()
	_test_economy()
	_test_shop()
	print("FAILED: %d" % failures if failures else "All tests passed.")
	quit(1 if failures else 0)


func _good(c: Dictionary) -> Dictionary:
	return {"width_in": c.width_in, "height_in": c.height_in, "piece_count": c.min_pieces,
		"glass_ids_used": c.required_glass_ids.duplicate(), "glass_types_used": c.required_glass_types.duplicate(),
		"has_circle": true, "symmetric": true, "waste_pct": 8.0, "blowouts": 0, "days_taken": 1, "grade": "A"}


func _test_generator() -> void:
	check(Contracts.templates().size() >= 15, "at least 15 templates")
	var rng := RandomNumberGenerator.new()
	var max_rep := 0
	for t in Contracts.templates():
		max_rep = maxi(max_rep, int(t.reputation_required))
	var ok := true
	var rich_seen := false
	for i in 200:
		rng.seed = i
		var c := Contracts.generate(rng, 0, 1)
		if c.is_empty() or c.reputation_required > 0:
			ok = false
	check(ok, "rep 0 only gets rep-0 contracts")
	ok = true
	for i in 200:
		rng.seed = i
		var c := Contracts.generate(rng, 3, 1)
		if c.reputation_required > 3:
			ok = false
		var c2 := Contracts.generate(rng, max_rep, 1)
		if c2.reputation_required >= 5:
			rich_seen = true
	check(ok, "rep 3 never exceeds gate")
	check(rich_seen, "high rep unlocks high-gate contracts")
	var a := RandomNumberGenerator.new()
	var b := RandomNumberGenerator.new()
	a.seed = 42
	b.seed = 42
	check(Contracts.generate(a, 4, 7) == Contracts.generate(b, 4, 7), "deterministic with seed")
	var c := Contracts.generate(a, 4, 7)
	check(c.deadline_day == 7 + c.deadline_days and c.budget > 0, "deadline/budget filled")


func _contract() -> Dictionary:
	return {"id": "t1", "width_in": 20, "height_in": 20, "min_pieces": 10, "max_pieces": 30,
		"required_glass_types": ["opalescent"], "required_glass_ids": [], "must_include_circle": true,
		"symmetric": true, "budget": 400, "deadline_days": 10, "bonus_amount": 80, "reputation_reward": 2,
		"bonus": {"max_waste_pct": 15, "no_blowouts": true, "min_grade": "B"}}


func _test_evaluate() -> void:
	var c := _contract()
	var r := Contracts.evaluate(c, _good(c))
	check(r.meets_requirements and r.payout == 400.0 and r.bonus == 80.0, "good job pays budget + bonus")
	check(r.reputation_delta == 3, "rep reward + bonus rep")
	var s := _good(c)
	s.waste_pct = 20.0
	r = Contracts.evaluate(c, s)
	check(r.meets_requirements and r.bonus == 0.0 and r.reputation_delta == 2, "high waste loses bonus only")
	s = _good(c)
	s.blowouts = 1
	check(Contracts.evaluate(c, s).bonus == 0.0, "blowout loses bonus")
	s = _good(c)
	s.grade = "C"
	check(Contracts.evaluate(c, s).bonus == 0.0, "low grade loses bonus")
	s = _good(c)
	s.days_taken = 12
	r = Contracts.evaluate(c, s)
	check(r.meets_requirements and r.payout == 320.0 and r.late, "late pays 80%")
	s = _good(c)
	s.piece_count = 5
	s.has_circle = false
	s.symmetric = false
	s.glass_types_used = []
	s.width_in = 30
	r = Contracts.evaluate(c, s)
	check(not r.meets_requirements and r.issues.size() == 5, "violations flagged (%d)" % r.issues.size())
	check(r.payout == 0.0 and r.reputation_delta == -2, "failure pays nothing, costs rep")
	s = _good(c)
	s.piece_count = 31
	check(not Contracts.evaluate(c, s).meets_requirements, "too many pieces flagged")


func _test_economy() -> void:
	var g := {"id": "x", "price_from_usd": 10.0}
	check(Economy.sheet_price(g, "8x10") == 10.0, "smallest size = price_from")
	check(Economy.sheet_price(g, "12x12") > 10.0 and Economy.sheet_price(g, "24x24") < 10.0 * 576 / 80.0, "bigger costs more but sub-linear")
	check(is_equal_approx(Economy.foil_cost_per_foot(0.25), 0.085), "foil cost by width")
	var cons := Economy.consumables([12.0, 24.0], 144.0)
	check(is_equal_approx(cons.foil_ft, 3.0) and is_equal_approx(cons.solder_lb, Economy.SOLDER_LB_PER_SQFT), "consumables math")
	check(Economy.job_profit(400, 100, 20) == 280.0, "job_profit")
	var area := 400.0
	var lo := Economy.job_profit(300, Economy.glass_cost_for(area, 10, g), 10)
	var hi := Economy.job_profit(300, Economy.glass_cost_for(area, 90, g), 10)
	check(hi < lo, "more waste, less profit")
	var big := {"price_from_usd": 40.0}
	check(Economy.job_profit(100, Economy.glass_cost_for(576, 85, big, "24x24") * 3, 10) < 0, "high waste on premium glass goes negative")


func _test_shop() -> void:
	var s := ShopState.new()
	var g := {"id": "os-black", "price_from_usd": 12.35}
	check(s.buy_sheet(g, "12x12", 2), "buy sheets")
	check(s.sheet_count("os-black", "12x12") == 2 and s.money < ShopState.START_MONEY, "inventory + money")
	check(not s.buy_sheet(g, "24x24", 100), "can't overspend")
	check(s.use_sheet("os-black", "12x12") and s.sheet_count("os-black", "12x12") == 1, "use sheet")
	check(not s.use_sheet("os-black", "8x10"), "can't use missing sheet")
	s.add_scrap("os-black", 30.0)
	s.add_scrap("os-black", 80.0)
	check(not s.add_scrap("os-black", 1.0), "tiny scrap discarded")
	var t := s.take_scrap("os-black", 25.0)
	check(is_equal_approx(GlassStock.usable_area(t), 30.0) and s.stock.size() == 1, "scrap reuse takes smallest fit")
	check(s.take_scrap("os-black", 200.0).is_empty(), "no scrap big enough")
	check(not s.buy_tool("ring_saw"), "tool too expensive")
	s.money = 1000.0
	check(s.buy_tool("grinder") and s.has_tool("grinder") and not s.buy_tool("grinder"), "buy tool once")
	check(s.tool_effects().waste_mult < 1.0, "tool effects apply")
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	s.refresh_offers(rng, 3)
	var id: String = s.offers[0].id
	check(s.accept_contract(id) and s.active_contracts.size() == 1, "accept contract")
	var c: Dictionary = s.active_contracts[0]
	var before := s.money
	var r := s.complete_contract(id, _good(c))
	check(r.meets_requirements and s.money > before and s.stats.contracts_completed == 1, "complete pays out")
	check(s.cosmetics.has("sticker_foil") and s.cosmetics.has("sticker_star"), "cosmetics unlocked")
	s.accept_contract(s.offers[0].id)
	for i in 30:
		s.advance_day()
	check(s.active_contracts.is_empty(), "contract lapses")
	var d := JSON.parse_string(JSON.stringify(s.to_dict())) as Dictionary
	var s2 := ShopState.from_dict(d)
	check(JSON.stringify(s2.to_dict(), "", true) == JSON.stringify(s.to_dict(), "", true), "save/load roundtrip via JSON")
	var shaped: Dictionary = GlassStock.cut(GlassStock.new_sheet("os-black", Vector2(12, 12)), [PackedVector2Array([Vector2(4, 4), Vector2(8, 4), Vector2(6, 8)])]).remaining[0]
	s.add_stock(shaped)
	check(s.remove_stock(shaped.id) and not s.remove_stock(shaped.id), "remove_stock once")
	s.add_stock(shaped)
	var s3 := ShopState.from_dict(JSON.parse_string(JSON.stringify(s.to_dict())))
	var got: Dictionary = s3.stock_for("os-black").filter(func(i): return i.id == shaped.id)[0]
	check(got.holes.size() == 1 and got.holes[0].size() == 3 and is_equal_approx(GlassStock.area_of(got.holes[0]), 8.0), "stock hole geometry survives save/load")
	var old := ShopState.from_dict({"scrap": [{"glass_id": "os-black", "area": 36.0}]})
	check(old.stock.size() == 1 and is_equal_approx(GlassStock.usable_area(old.stock[0]), 36.0) and old.stock[0].origin == "offcut", "old area-only scrap migrates to square offcut")
	check(is_equal_approx(GlassStock.bounds(old.stock[0]).size.x, 6.0), "migrated offcut is 6x6")
	var sorted := s3.stock_for("os-black")
	check(GlassStock.usable_area(sorted[0]) <= GlassStock.usable_area(sorted[sorted.size() - 1]), "stock_for sorted by usable area")
	check(s2.sheet_count("os-black", "12x12") == 1 and s2.scrap.size() == 1 and s2.day == s.day, "roundtrip fields")
