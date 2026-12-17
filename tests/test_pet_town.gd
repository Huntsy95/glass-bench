extends SceneTree
## Pet town: earning into capped purses, Bank cap and interest, offline cap, buying, and the strip.

const Themes := preload("res://scripts/themes.gd")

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
	t.tick(60.0)
	var per_min := float(PetTown.pet_def("crow").earn_per_min)
	check(absf(t.amount("shinies") - per_min) < 0.01, "crow earns its rate in a minute: %s" % t.amount("shinies"))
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
	var sp := float(PetTown.pet_def("spider").earn_per_min)
	check(absf(t.rate("spider") - sp * 1.5) < 1e-6, "house speeds spider up 50%%: %s" % t.rate("spider"))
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

	# upgrades
	t.state.buildings.append("bank")
	t.state.wallet.silk = 500.0
	check(t.upgrade_blocker("house:spider/bed") == "", "bed buyable: " + t.upgrade_blocker("house:spider/bed"))
	check(t.buy_upgrade("house:spider/bed"), "buy the bed")
	check(absf(t.rate("spider") - sp * 1.5 * 1.25) < 1e-6, "bed adds 25%%: %s" % t.rate("spider"))
	check(t.upgrade_blocker("house:spider/treats2").begins_with("Needs"), "bigger jar needs the jar")
	check(t.tap("spider") == 0, "no jar, no tap")
	t.buy_upgrade("house:spider/treats")
	check(t.tap("spider") == 1, "jar gives 1 a click")
	t.buy_upgrade("house:spider/pet_theme")
	check(t.unlocked_themes() == ["moonsilk"], "spider unlocks Moonsilk: %s" % [t.unlocked_themes()])
	Themes.unlocked = t.unlocked_themes()
	check(Themes.ids().has("moonsilk") and Themes.get_theme("moonsilk").name == "Moonsilk", "theme shows up in Themes")
	Themes.unlocked = []
	t.buy_upgrade("house:spider/flowers")
	check(t.looks("house:spider") == ["flowers"], "vanity look recorded")
	t.state.wallet.shinies = 300.0
	var cap0 := t.cap()
	check(t.buy_upgrade("bank/deposit"), "buy deposit boxes")
	check(t.cap() == cap0 + 500.0, "deposit adds 500 to the purse")
	check(t.offline_hours() == 8.0, "offline starts at 8 h")
	check(PetTown.upgrades_of("work:bench_bot")[4].sound_pack == "robo", "per-pet sound pack resolves")
	Sfx.set_pack("robo", false)
	check(Sfx.pack.id == "robo" and Sfx.pack.pitch > 1.0, "sound pack applies")
	Sfx.set_pack("", false)

	# throwing: the pet keeps the mouse's velocity, bounces off the right wall and settles on the floor
	var box := Control.new()
	box.size = Vector2(800, 600)
	root.add_child(box)
	var tp := ScreenPet.new()
	box.add_child(tp)
	tp.ground_y = 600 - tp.size.y
	tp.set_bounds(0, 800)
	tp.position = Vector2(500, 200)
	tp.held = true
	tp._vel = Vector2(1500, -400)
	tp._last_move_us = Time.get_ticks_usec()
	tp._drop()
	check(tp._vx > 1000.0 and tp._vy < 0.0, "throw keeps the mouse velocity")
	var hit_wall := false
	var bounced := false
	var prev_vy := 0.0
	for i in 600:
		tp.step(1.0 / 60.0)
		hit_wall = hit_wall or tp._vx < 0.0
		bounced = bounced or (prev_vy > 0.0 and tp._vy < 0.0)
		prev_vy = tp._vy
	check(hit_wall, "bounces off the wall")
	check(bounced, "bounces off the floor")
	check(not tp._falling and absf(tp.position.y - tp.ground_y) < 0.5, "settles on the floor")
	box.queue_free()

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
	check(ls.has("bank") and not ls.has("house:crow") and ls.has("pet:spider"), "town lots: shared buildings and pets (homes live in the pet view): %s" % [ls])
	m.pet_town.state.wallet.shinies = 50.0
	var bi := ls.find("bank")
	var motion := InputEventMouseMotion.new()
	motion.position = v.lot_rect(bi).get_center()
	v._gui_input(motion)
	check(v.hover == "bank" and v._card.visible, "hover shows the card")
	check(not v._card_btn.disabled, "unlock enabled when affordable")
	v._card_btn.pressed.emit()
	check(m.pet_town.has_building("bank"), "unlock buys the bank")
	var crow := v.walkers.get_child(0) as ScreenPet
	check(crow.quirks.has("checkbook"), "bank gives the crow a checkbook act: %s" % [crow.quirks])
	check(not crow.quirks.has("stick"), "no stick before the Nest Tower")
	crow.play_quirk("coin")
	check(not crow.walking and crow.quirk.get("prop", "") == "coin", "a quirk stops the walk")
	for i in 40:
		crow.step(0.1)
	check(crow.quirk.is_empty(), "the quirk ends after a few seconds")
	# left click on a pet: its own buildings plus the bank row, no strip
	(v.walkers.get_child(0) as ScreenPet).clicked.emit()
	await create_timer(0.4).timeout
	check(v.focus_pet == "crow" and v.lots() == ["house:crow", "work:crow", "bank", "vault", "adoption"], "pet view lists its buildings: %s" % [v.lots()])
	check((v.walkers.get_child(0) as ScreenPet).frozen, "the clicked pet stands still")
	var hearts0: int = (v.walkers.get_child(0) as ScreenPet)._hearts.size()
	(v.walkers.get_child(0) as ScreenPet).clicked.emit()
	check((v.walkers.get_child(0) as ScreenPet)._hearts.size() == hearts0 + 1, "second click pets it")
	var esc := InputEventKey.new()
	esc.keycode = KEY_ESCAPE
	esc.pressed = true
	v._unhandled_key_input(esc)
	await create_timer(0.5).timeout
	check(not v.visible, "Esc closes the town")
	if fails == 0:
		print("All tests passed.")
	quit()
