extends SceneTree
## Pet town: earning into capped purses, Bank cap and interest, offline cap, buying, and the strip.

var fails := 0


func check(cond: bool, msg: String) -> void:
	if not cond:
		fails += 1
		print("FAIL: ", msg)


func _init() -> void:
	var t := PetTown.new()
	t.save_path = "user://pet_town_unit.json"
	t.state = PetTown.fresh_state(1000.0)
	check(t.owns_pet("crow"), "crow is the starter pet")
	check(t.cap() == 50.0, "purse cap starts at 50")
	t.tick(60.0 * 10)
	check(absf(t.amount("shinies") - 10.0) < 0.01, "crow earns 1 shiny a minute: %s" % t.amount("shinies"))
	t.tick(60.0 * 100)
	check(t.amount("shinies") == 50.0, "purse stops at the cap")
	check(t.blocker("bank") == "", "bank affordable at 50: " + t.blocker("bank"))
	check(t.blocker("pet:spider") != "", "adoption needs the Adoption Center")
	check(t.buy("bank"), "buy the bank")
	check(t.amount("shinies") == 0.0, "bank spent 50")
	check(t.cap() == 1000.0, "bank raises cap to 1000")
	check(absf(t.interest_per_day() - 0.2) < 1e-6, "bank pays 20% a day")
	t.state.wallet.shinies = 100.0
	t.state.pets = []  # interest only
	t.tick(PetTown.DAY)
	check(absf(t.amount("shinies") - 120.0) < 0.05, "one day of interest: %s" % t.amount("shinies"))
	t.state.pets = ["crow"]
	# offline cap: 2 days away pays 8 hours
	t.state.wallet.shinies = 0.0
	t.state.buildings = []
	t.state.last = 0.0
	var got := t.catch_up(2 * PetTown.DAY)
	check(absf(got - 8 * 3600.0) < 0.1, "offline capped at 8 h: %s" % got)
	check(t.amount("shinies") == 50.0, "offline earnings still capped by the purse")
	check(t.buy("adoption"), "buy adoption center")
	t.state.wallet.shinies = 40.0
	check(t.blocker("pet:spider") == "", "spider adoptable: " + t.blocker("pet:spider"))
	check(t.buy("pet:spider"), "adopt spider")
	check(t.owns_pet("spider") and t.amount("shinies") == 0.0, "spider paid in shinies")
	check(t.blocker("house:spider") == "Not enough yet", "house needs silk")
	t.state.wallet.silk = 30.0
	check(t.buy("house:spider"), "buy spider house")
	check(absf(t.rate("spider") - 1.2) < 1e-6, "house speeds spider up 50%: %s" % t.rate("spider"))
	check(t.blocker("vault").begins_with("Needs"), "vault needs the bank")
	check(t.blocker("museum") == "Coming later", "museum is coming later")
	t.state.wallet.shinies = 0.0
	t.job_payout("A")
	check(t.amount("shinies") == 15.0 and t.amount("silk") == 15.0, "job pays every pet's currency")
	check(t.bonus("free_offcut") == 1.0 and t.bonus("aim_assist") == 0.0, "bonus lookup by owned pets")
	var data_ok := true
	for p in PetTown.roster():
		data_ok = data_ok and PetTown.data().currencies.has(p.currency) and TitlePet.SPECIES.has(p.sprite)
	check(data_ok, "every pet has a known currency and sprite")

	# strip UI inside the main scene
	var m = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(m)
	for i in 5:
		await process_frame
	root.size = Vector2i(1440, 900)
	for i in 3:
		await process_frame
	var v: PetTownView = m.pet_town_view
	check(v != null and v.walkers.get_child_count() == 1, "one walker for the starter pet")
	(v.walkers.get_child(0) as ScreenPet).town_requested.emit()
	await create_timer(0.4).timeout
	check(v.visible and v.slide > 0.9, "clicking a pet opens the town")
	var ls := v.lots()
	check(ls.has("bank") and ls.has("house:crow") and ls.has("pet:spider"), "lots list buildings, houses and pets: %s" % [ls])
	m.pet_town.state.wallet.shinies = 50.0
	var bi := ls.find("bank")
	var motion := InputEventMouseMotion.new()
	motion.position = v.lot_rect(bi).get_center()
	v._gui_input(motion)
	check(v.hover == "bank" and v._card.visible, "hover shows the card")
	check(not v._card_btn.disabled, "unlock enabled when affordable")
	v._card_btn.pressed.emit()
	check(m.pet_town.has_building("bank"), "unlock buys the bank")
	var esc := InputEventKey.new()
	esc.keycode = KEY_ESCAPE
	esc.pressed = true
	v._unhandled_key_input(esc)
	await create_timer(0.5).timeout
	check(not v.visible, "Esc closes the town")
	if fails == 0:
		print("All tests passed.")
	quit()
