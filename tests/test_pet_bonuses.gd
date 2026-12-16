extends SceneTree
## Pets: one passive bonus each, Pets.bonus(extra, key), cheap food, store discount wiring.
##   godot --headless --path . --script res://tests/test_pet_bonuses.gd

var failures := 0


func check(cond: bool, label: String) -> void:
	if cond:
		print("  ok  ", label)
	else:
		failures += 1
		printerr("  FAIL ", label)


func _init() -> void:
	_test_data()
	_test_bonus_api()
	_test_store_discount()
	_test_food()
	print("FAILED: %d" % failures if failures else "All tests passed.")
	quit(1 if failures else 0)


func _own(ids: Array) -> Dictionary:
	var ex := {"pets": {}}
	for id in ids:
		ex.pets[id] = {"days_unfed": 0, "happiness": 70, "days_owned": 0}
	return ex


func _test_data() -> void:
	var ok := true
	var cheap := true
	for p in Pets.all():
		var b: Dictionary = p.get("bonuses", {})
		ok = ok and b.size() == 1 and Pets.BONUS_KEYS.has(b.keys()[0])
		cheap = cheap and float(p.food_cost) <= 1.0
		ok = ok and Pets.bonus_label(p.id) != ""
	check(ok, "every pet has exactly one known bonus and a label")
	check(cheap, "food is cheap (<= $1/day each)")
	for id in ["shop_cat", "songbird", "studio_dog", "show_dog", "bearded_dragon"]:
		check(not Pets.pet(id).is_empty(), "pet %s exists" % id)
	check(Pets.pet("shop_cat").bonuses.has("beat_window"), "workshop cat: beat window")
	check(Pets.pet("songbird").bonuses.has("band_drift"), "songbird: band drift")
	check(Pets.pet("studio_dog").bonuses.has("overgrind_warn"), "shop dog: over-grind warning")
	check(Pets.pet("show_dog").bonuses.has("store_discount") and is_equal_approx(float(Pets.pet("show_dog").bonuses.store_discount), 0.10), "show dog: 10% off")
	check(is_equal_approx(float(Pets.pet("bearded_dragon").bonuses.get("first_slip_reduction", 0.0)), 0.20), "bearded dragon: 20% first slip")


func _test_bonus_api() -> void:
	var none := {}
	for k in Pets.BONUS_KEYS:
		check(Pets.bonus(none, k) == 0.0, "no pets -> %s 0" % k)
	var ex := _own(["shop_cat", "songbird", "studio_dog", "show_dog", "bearded_dragon"])
	check(is_equal_approx(Pets.bonus(ex, "beat_window"), 0.25), "beat_window 0.25")
	check(is_equal_approx(Pets.bonus(ex, "band_drift"), 0.30), "band_drift 0.30")
	check(Pets.has_bonus(ex, "overgrind_warn"), "overgrind warning on")
	check(is_equal_approx(Pets.bonus(ex, "store_discount"), 0.10), "store_discount 0.10")
	check(is_equal_approx(Pets.bonus(ex, "first_slip_reduction"), 0.20), "first_slip_reduction 0.20")
	check(Pets.bonus(ex, "nonsense") == 0.0, "unknown key is 0")
	ex.pets.songbird.days_unfed = 1
	check(is_equal_approx(Pets.bonus(ex, "band_drift"), 0.15), "hungry pet gives half")
	ex.pets.songbird.days_unfed = 2
	check(Pets.bonus(ex, "band_drift") == 0.0, "very hungry pet gives nothing")
	var b := Pets.bonuses(ex)
	check(b.has("beat_window") and b.has("client_rep"), "bonuses() aggregates every key")


func _test_store_discount() -> void:
	var glass := {"id": "g1", "price_from_usd": 10.0}
	var full := Economy.sheet_price(glass, "12x12")
	var ex := _own(["show_dog"])
	check(is_equal_approx(Pets.store_price(ex, glass, "12x12"), snappedf(full * 0.9, 0.01)), "Pets.store_price applies 10%")
	check(is_equal_approx(Economy.store_price(glass, "12x12", 0.9), snappedf(full * (1.0 - Economy.MAX_DISCOUNT), 0.01)), "discount capped")
	var s := ShopState.new()
	var m0 := s.money
	check(s.buy_sheet(glass, "12x12", 1, Pets.bonus(ex, "store_discount")), "buy with discount")
	check(is_equal_approx(m0 - s.money, snappedf(full * 0.9, 0.01)), "paid the discounted price")
	var s2 := ShopState.new()
	s2.buy_sheet(glass, "12x12")
	check(is_equal_approx(START - s2.money, full), "no discount by default")


const START := ShopState.START_MONEY


func _test_food() -> void:
	var shop := {"money": 50.0, "reputation": 0, "stats": {}}
	var ex := _own(["shop_cat", "songbird", "studio_dog", "show_dog", "bearded_dragon"])
	check(Pets.daily_food_cost(ex) <= 3.5, "five pets eat for under $3.50/day (%.2f)" % Pets.daily_food_cost(ex))
	var r := Pets.daily_tick(shop, ex)
	check(r.fed.size() == 5 and is_equal_approx(50.0 - float(shop.money), Pets.daily_food_cost(ex)), "daily tick feeds them all")
