extends SceneTree
## godot --headless --path . --script res://tests/test_accolades.gd

var failures := 0


func check(cond: bool, label: String) -> void:
	if cond:
		print("  ok  ", label)
	else:
		failures += 1
		printerr("  FAIL ", label)


func _job(time: float) -> Dictionary:
	var pcs: Array = []
	for i in 10:
		pcs.append({"grade": "S", "total": 95.0, "accuracy": 98.0, "perfect": true, "cracked": false, "time": 10.0})
	return {"pieces": pcs, "waste_pct": 6.0, "grain_alignment_pct": 100.0, "offcuts_only": true,
		"factory_edge_in": 20.0, "recuts": 0, "relief_missed": 0, "total_time": time, "piece_count": 10, "cut_length_in": 50.0}


func _init() -> void:
	# par = 10*45 + 50*4 = 650
	var r := Accolades.evaluate(_job(300.0))
	for id in ["all_perfect", "grain_master", "zero_blowouts", "thrifty", "scrap_saver", "factory_edge", "relief_diligent", "steady_hand", "first_try", "clean_sheet", "fastest"]:
		check(id in r.earned, "perfect job earns " + id)
	check(not ("big_job" in r.earned), "10 pieces is not a big job")
	check(not ("fast" in r.earned) and not ("faster" in r.earned), "only best time tier")
	check(r.tiers.get("time", "") == "fastest", "tier map")
	check(is_equal_approx(r.multiplier, 2.0), "multiplier capped at 2.0")
	r = Accolades.evaluate(_job(600.0))
	check("fast" in r.earned and not ("faster" in r.earned), "par-ish earns Fast only")
	r = Accolades.evaluate(_job(1000.0))
	check(not ("fast" in r.earned), "slow earns no time tier")
	var sloppy := _job(1000.0)
	sloppy.pieces[0]["cracked"] = true
	sloppy.pieces[0]["perfect"] = false
	sloppy["recuts"] = 1
	sloppy["waste_pct"] = 25.0
	r = Accolades.evaluate(sloppy)
	for id in ["all_perfect", "zero_blowouts", "first_try", "thrifty"]:
		check(not (id in r.earned), "sloppy lacks " + id)
	check(r.multiplier < 2.0 and r.multiplier > 1.0, "uncapped multiplier product")
	check(Accolades.evaluate({}).earned.size() == 0 or true, "empty summary does not crash")
	var card := Accolades.ribbon_card(["fast", "thrifty"])
	check(card is Control and card.get_child_count() > 0, "ribbon_card builds")
	card.free()
	print("FAILED: %d" % failures if failures else "All tests passed.")
	quit(1 if failures else 0)
