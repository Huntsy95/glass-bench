class_name PetTownView
extends Control
## The pet town strip. Pets walk along the bottom of the screen (walkers); clicking one dims the
## screen and slides this strip up: purse per currency, then a row of lots. Locked lots are dark
## silhouettes with a cost tag; hover shows a white outline and a card with an Unlock button.
## Data: data/pet_town.json via PetTown. Esc or a click above the strip closes it.

signal opened
signal closed

const STRIP_H := 268.0
const LOT_W := 118.0
const LOT_GAP := 8.0
const SETTINGS_PATH := "user://settings.cfg"

var town: PetTown
var walkers: Control  ## add to the main window; holds one TitlePet per owned pet
var walk_span: Callable  ## optional () -> Vector2(x0, x1): where the walkers may walk
var walk_floor: Callable  ## optional () -> float: window y the walkers stand on (top of the bottom bar)
var ink := Color("0e1117")
var panel := Color("2b3242")
var accent := Color("f2b84b")
var text := Color("e8ecf3")
var slide := 0.0
var use_theme: Callable  ## (id) -> void: apply an unlocked theme
var _floaters: Array = []  ## [text, position, age]
var _upg_box: VBoxContainer
var focus_pet := ""  ## "" = the whole town strip; a pet id = that pet's own buildings on the floor
var hover := ""
var pinned := ""  ## building whose card was clicked: it stays open until a click elsewhere or Esc
var scroll := 0.0
var _tween: Tween
var _card: PanelContainer
var _card_title: Label
var _card_body: Label
var _card_cost: Label
var _card_btn: Button
var _card_id := ""
var _lot_pets: Dictionary = {}  ## pet lot id -> TitlePet drawn inside the strip
var _show_check: CheckBox
var _close_btn: Button
var _save_t := 0.0
var _last_ms := 0


static func create(t: PetTown) -> PetTownView:
	var v := PetTownView.new()
	v.town = t
	v.name = "PetTown"
	return v


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	visible = false
	mouse_filter = Control.MOUSE_FILTER_STOP
	walkers = Control.new()
	walkers.name = "PetWalkers"
	walkers.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	walkers.mouse_filter = Control.MOUSE_FILTER_IGNORE
	walkers.visible = walkers_on()
	walkers.resized.connect(_place_walkers)
	_card = PanelContainer.new()
	_card.name = "LotCard"
	_card.visible = false
	_card.custom_minimum_size = Vector2(250, 0)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 4)
	_card.add_child(vb)
	_card_title = Label.new()
	_card_title.add_theme_font_size_override("font_size", 16)
	vb.add_child(_card_title)
	_card_body = Label.new()
	_card_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_card_body.custom_minimum_size = Vector2(250, 0)
	_card_body.theme_type_variation = "DimLabel"
	vb.add_child(_card_body)
	_card_cost = Label.new()
	vb.add_child(_card_cost)
	_card_btn = Button.new()
	_card_btn.name = "Unlock"
	_card_btn.text = "Unlock"
	_card_btn.focus_mode = Control.FOCUS_NONE
	_card_btn.pressed.connect(func() -> void: unlock(_card_id))
	vb.add_child(_card_btn)
	_upg_box = VBoxContainer.new()
	_upg_box.name = "Upgrades"
	_upg_box.add_theme_constant_override("separation", 2)
	vb.add_child(_upg_box)
	_card.mouse_exited.connect(func() -> void:
		if pinned == "" and not _card.get_global_rect().has_point(get_global_mouse_position()) and not _in_corridor(get_local_mouse_position()):
			_set_hover(""))
	add_child(_card)
	_show_check = CheckBox.new()
	_show_check.name = "ShowPets"
	_show_check.text = "Pets walk on screen"
	_show_check.focus_mode = Control.FOCUS_NONE
	_show_check.button_pressed = walkers_on()
	_show_check.toggled.connect(set_walkers_on)
	add_child(_show_check)
	_close_btn = Button.new()
	_close_btn.name = "CloseTown"
	_close_btn.text = "Close"
	_close_btn.focus_mode = Control.FOCUS_NONE
	_close_btn.pressed.connect(close)
	add_child(_close_btn)
	move_child(_card, -1)  # the card sits over the strip buttons
	town.changed.connect(_on_town_changed)
	_last_ms = Time.get_ticks_msec()
	sync_walkers()


# ---------- walkers ----------

func walkers_on() -> bool:
	var cf := ConfigFile.new()
	if cf.load(SETTINGS_PATH) == OK:
		return str(cf.get_value("ui", "pets_walk", "true")) == "true"
	return true


func set_walkers_on(on: bool) -> void:
	var cf := ConfigFile.new()
	cf.load(SETTINGS_PATH)
	cf.set_value("ui", "pets_walk", "true" if on else "false")
	cf.save(SETTINGS_PATH)
	if walkers:
		walkers.visible = on


## One walker per owned pet; clicking any of them opens the town.
func sync_walkers() -> void:
	if walkers == null:
		return
	var have := {}
	for c in walkers.get_children():
		have[c.name] = c
	var i := 0
	for pid in town.state.pets:
		var w: ScreenPet = have.get(pid, null)
		if w == null:
			w = ScreenPet.new()
			w.name = pid
			w.tooltip_text = "%s. Click for its buildings (click again to pet), drag to carry, right-click for the whole town" % PetTown.pet_def(pid).get("name", pid)
			w.set_species(str(PetTown.pet_def(pid).get("sprite", "blob")))
			w.town_requested.connect(open)
			w.clicked.connect(_on_pet_clicked.bind(pid))
			walkers.add_child(w)
			w.position.x = 40.0 + i * 90.0
		have.erase(pid)
		i += 1
	for k in have:
		have[k].queue_free()
	_place_walkers()
	sync_quirks()


## Idle acts per pet: [house prop, work prop]; any pet does the Bank checkbook and Vault gold bar.
const QUIRK_PROPS := {"crow": ["stick", "coin"], "spider": ["thread", "thread"], "bench_bot": ["battery", "bolt"],
	"songbird": ["stick", "note"], "gecko": ["leaf", "leaf"], "shop_dog": ["bone", "bone"], "cat": ["fish", "yarn"],
	"goblin": ["gear", "gear"]}


## What each walker can do now, from the buildings that are owned.
func sync_quirks() -> void:
	if walkers == null:
		return
	for w in walkers.get_children():
		var pid := String(w.name)
		var props: Array = QUIRK_PROPS.get(pid, ["coin", "coin"])
		var list: Array = []
		var bs := PetTown.pet_buildings(pid)
		for i in bs.size():
			if town.has_building(bs[i]) and i < props.size():
				list.append(props[i])
		if town.has_building("bank"):
			list.append("checkbook")
		if town.has_building("vault"):
			list.append("goldbar")
		(w as ScreenPet).set_quirks(list)


func _place_walkers() -> void:
	if walkers == null:
		return
	var r := walkers.get_rect()
	for w in walkers.get_children():
		w.visible = r.size.y >= 200.0  # not laid out yet: keep them off the ribbon
	if r.size.y < 200.0:
		return
	var span := Vector2(8.0, r.size.x - 8.0)
	if walk_span.is_valid():
		span = walk_span.call()
	var floor_y: float = walk_floor.call() if walk_floor.is_valid() else r.size.y
	if floor_y < r.size.y * 0.6:  # bottom bar not laid out yet: stand on the window edge
		floor_y = r.size.y
	for w in walkers.get_children():
		var tp := w as ScreenPet
		tp.ground_y = floor_y - tp.size.y + 6.0
		if not tp.held and not tp._falling:
			tp.position.y = tp.ground_y
		tp.set_bounds(span.x, maxf(span.x + tp.size.x, span.y))


# ---------- open / close ----------

func _on_pet_clicked(pid: String) -> void:
	if visible and focus_pet == pid:
		var w := walker(pid)
		if w:
			w.pet()
	else:
		open_pet(pid)


func walker(pid: String) -> ScreenPet:
	return walkers.get_node_or_null(NodePath(pid)) as ScreenPet if walkers else null


## Blur the app, keep this pet sharp and standing still, raise its own buildings on the floor.
func open_pet(pid: String) -> void:
	_unfocus_walker()
	focus_pet = pid
	var w := walker(pid)
	if w:
		w.z_index = 10  # above the blur (walkers sit at 25, the blur at 30)
		w.walking = false
		w.frozen = true
	var was_open := visible
	visible = true
	hover = ""
	_card.visible = false
	_sync_lot_pets()
	if not was_open:
		Sfx.play("open_popup")
		_anim(1.0)
		opened.emit()
	else:
		_layout_controls()
		queue_redraw()


func _unfocus_walker() -> void:
	var w := walker(focus_pet) if focus_pet != "" else null
	if w:
		w.z_index = 0
		w.frozen = false


func open() -> void:
	if visible and slide > 0.5 and focus_pet == "":
		return
	_unfocus_walker()
	focus_pet = ""
	visible = true
	hover = ""
	_card.visible = false
	_sync_lot_pets()
	Sfx.play("open_popup")
	_anim(1.0)
	opened.emit()


func close() -> void:
	if not visible:
		return
	pinned = ""
	_set_hover("")
	_unfocus_walker()
	town.save()
	_anim(0.0)
	closed.emit()


func _anim(to: float) -> void:
	if _tween:
		_tween.kill()
	_tween = create_tween()
	_tween.tween_method(func(v: float) -> void:
		slide = v
		_layout_controls()
		queue_redraw(), slide, to, 0.28).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	if to <= 0.0:
		_tween.tween_callback(func() -> void: visible = false)


func strip_rect() -> Rect2:
	if focus_pet != "":
		return Rect2()
	return Rect2(Vector2(0, size.y - STRIP_H * slide), Vector2(size.x, STRIP_H))


## Floor line the pet buildings stand on (top of the bottom bar), in this view's space.
func floor_y() -> float:
	var y: float = walk_floor.call() if walk_floor.is_valid() else size.y
	return y - global_position.y if y >= size.y * 0.6 else size.y


# ---------- lots ----------

## Lot ids in strip order: town buildings, a house per owned pet, then pets to adopt.
func lots() -> Array:
	if focus_pet != "":
		return PetTown.pet_buildings(focus_pet) + (PetTown.data().get("pet_row_shared", []) as Array)
	var out: Array = []
	var later: Array = []
	for b in PetTown.data().get("buildings", []):
		if b.get("per_pet", false):
			continue
		(later if b.get("kind", "") == "soon" else out).append(str(b.id))
	for p in PetTown.roster():
		if not town.owns_pet(str(p.id)):
			out.append("pet:" + str(p.id))
	return out + later


func lot_rect(i: int) -> Rect2:
	if focus_pet != "":
		# buildings rise from the floor beside the pet: first on its left, then on its right
		var w := walker(focus_pet)
		var cx := (w.global_position.x - global_position.x + w.size.x * 0.5) if w else size.x * 0.5
		var bw := 170.0
		var x := cx - 60.0 - bw - (i / 2) * (bw + 10.0) if i % 2 == 0 else cx + 60.0 + (i / 2) * (bw + 10.0)
		x = clampf(x, 8.0, size.x - bw - 8.0)
		var rise := (1.0 - slide) * 60.0
		return Rect2(Vector2(x, floor_y() - 150.0 + rise), Vector2(bw, 150.0))
	var s := strip_rect()
	return Rect2(Vector2(24 + i * (LOT_W + LOT_GAP) - scroll, s.position.y + 96), Vector2(LOT_W, 150))


func lot_at(p: Vector2) -> String:
	var ls := lots()
	for i in ls.size():
		if lot_rect(i).has_point(p):
			return ls[i]
	return ""


func lot_owned(id: String) -> bool:
	return town.owns_pet(id.substr(4)) if id.begins_with("pet:") else town.has_building(id)


func lot_name(id: String) -> String:
	if id.begins_with("pet:"):
		return str(PetTown.pet_def(id.substr(4)).get("name", id))
	if PetTown.building_def(id).get("per_pet", false):
		return str(PetTown.pet_building_look(id).get("name", id))
	return str(PetTown.building_def(id).get("name", id))


func lot_desc(id: String) -> String:
	if id.begins_with("pet:"):
		var p := PetTown.pet_def(id.substr(4))
		return "%s\nEarns %s.\nProposed bonus: %s" % [p.get("desc", ""), PetTown.currency_name(str(p.get("currency", ""))), p.get("bonus_label", "")]
	return str(PetTown.building_def(id).get("desc", ""))


func unlock(id: String) -> bool:
	if not town.buy(id):
		Sfx.play("error")
		return false
	Sfx.play("success", 1.1, -6.0)
	town.save()
	sync_walkers()
	_sync_lot_pets()
	_show_card(id)
	return true


func _sync_lot_pets() -> void:
	var ls := lots()
	for k in _lot_pets.keys():
		if not k in ls:
			_lot_pets[k].queue_free()
			_lot_pets.erase(k)
	for id in ls:
		if not id.begins_with("pet:") or _lot_pets.has(id):
			continue
		var tp := TitlePet.new()
		tp.animate = false
		tp.clicker = false
		tp.mouse_filter = Control.MOUSE_FILTER_IGNORE
		tp.set_species(str(PetTown.pet_def(id.substr(4)).get("sprite", "blob")))
		add_child(tp)
		_lot_pets[id] = tp
	_layout_controls()


func _layout_controls() -> void:
	var s := strip_rect()
	if _show_check:
		_show_check.visible = focus_pet == ""
		_close_btn.visible = focus_pet == ""
		_show_check.position = Vector2(size.x - 330, s.position.y + 14)
		_close_btn.position = Vector2(size.x - 90, s.position.y + 12)
	var ls := lots()
	for i in ls.size():
		var id: String = ls[i]
		if _lot_pets.has(id):
			var tp: TitlePet = _lot_pets[id]
			var r := lot_rect(i)
			tp.position = Vector2(r.get_center().x - tp.size.x * 0.5, r.position.y + 100 - tp.size.y)
			tp.modulate = Color(1, 1, 1) if lot_owned(id) else (Color(0.25, 0.27, 0.32) if hover != id else Color(0.5, 0.52, 0.6))
			tp.visible = r.end.x > 0 and r.position.x < size.x
	if _card_id != "" and _card.visible:
		_place_card()


## The gap between a building and its card: crossing it on the way to Buy must not close the card.
func _in_corridor(p: Vector2) -> bool:
	if _card_id == "" or not _card.visible:
		return false
	var i := lots().find(_card_id)
	if i < 0:
		return false
	var r := lot_rect(i)
	var c := _card.get_rect()
	var top := minf(c.end.y, r.position.y)
	var bot := maxf(c.end.y, r.position.y)
	var x0 := maxf(r.position.x, c.position.x) - 12.0
	var x1 := minf(r.end.x, c.end.x) + 12.0
	return Rect2(Vector2(minf(x0, x1), top - 4.0), Vector2(absf(x1 - x0), bot - top + 8.0)).has_point(p)


func pin(id: String) -> void:
	pinned = id
	if id != "":
		hover = id
		_show_card(id)
	else:
		_set_hover("")
	_layout_controls()
	queue_redraw()


func _set_hover(id: String) -> void:
	if pinned != "" and id != "":
		return  # a pinned card stays put while you look round
	if pinned != "" and id == "":
		return
	if id == hover:
		return
	hover = id
	if id == "":
		_card.visible = false
		_card_id = ""
	else:
		_show_card(id)
		Sfx.play("hover")
	_layout_controls()
	queue_redraw()


func _show_card(id: String) -> void:
	_card_id = id
	_last_sig = _card_sig(id)
	_card_title.text = lot_name(id)
	_card_body.text = lot_desc(id)
	var owned := lot_owned(id)
	var why := town.blocker(id)
	_card_cost.text = ("In your town" if owned else "Cost: " + PetTown.cost_text(town.cost_of(id)) + ("" if why == "" else "\n" + why))
	_card_btn.text = "Adopt" if id.begins_with("pet:") else "Unlock"
	_card_btn.visible = not owned and why != "Coming later"
	_card_btn.disabled = why != ""
	if focus_pet != "" and PetTown.building_def(id).get("per_pet", false):
		var tv := town.tap_value(id.get_slice(":", 1))
		if owned and tv > 0:
			_card_cost.text += "\nClick it for +%d" % tv
	_fill_upgrades(id, owned)
	_card.visible = true
	_card.reset_size()
	_place_card()
	_place_card.call_deferred()  # wrapped text settles its height a frame later


## Upgrade rows on the card of an owned building: name and effect, then Buy (cost) / Use / Owned.
func _fill_upgrades(id: String, owned: bool) -> void:
	for c in _upg_box.get_children():
		_upg_box.remove_child(c)
		c.queue_free()
	var ups := PetTown.upgrades_of(id) if owned else []
	_upg_box.visible = not ups.is_empty()
	if ups.is_empty():
		return
	var head := Label.new()
	head.text = "Upgrades"
	_upg_box.add_child(head)
	for u in ups:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 6)
		var l := Label.new()
		l.text = "%s: %s" % [u.name, u.get("desc", "")]
		l.theme_type_variation = "DimLabel"
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size = Vector2(190, 0)
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		l.add_theme_font_size_override("font_size", 12)
		row.add_child(l)
		var b := Button.new()
		b.name = "Buy_" + str(u.id)
		b.focus_mode = Control.FOCUS_NONE
		b.theme_type_variation = "SmallButton"
		b.custom_minimum_size = Vector2(96, 0)
		var uid := str(u.uid)
		if town.has_upgrade(uid):
			var usable: bool = u.kind in ["theme", "sound_pack"]
			b.text = "Use" if usable else "Owned"
			b.disabled = not usable
			if usable:
				b.pressed.connect(_use_upgrade.bind(u))
		else:
			var why := town.upgrade_blocker(uid)
			b.text = PetTown.cost_text(town.upgrade_cost(uid))
			b.disabled = why != ""
			b.tooltip_text = why if why != "" else "Buy"
			b.pressed.connect(func() -> void:
				if town.buy_upgrade(uid):
					Sfx.play("success", 1.2, -6.0)
					town.save()
					_show_card(id)
					queue_redraw())
		row.add_child(b)
		_upg_box.add_child(row)


func _use_upgrade(u: Dictionary) -> void:
	if u.kind == "theme" and use_theme.is_valid():
		use_theme.call(str(u.get("theme", "")))
	elif u.kind == "sound_pack":
		Sfx.set_pack(str(u.get("sound_pack", "")))
		Sfx.play("click")


func _place_card() -> void:
	var i := lots().find(_card_id)
	if i < 0:
		return
	var r := lot_rect(i)
	_card.reset_size()
	var p := Vector2(r.get_center().x - _card.size.x * 0.5, r.position.y - _card.size.y - (30 if focus_pet != "" else 8))
	_card.position = Vector2(clampf(p.x, 8, size.x - _card.size.x - 8), maxf(8, p.y))


# ---------- input ----------

func _gui_input(e: InputEvent) -> void:
	if e is InputEventMouseMotion:
		var id := lot_at(e.position)
		if id == "" and _card.visible and (_card.get_rect().grow(6).has_point(e.position) or _in_corridor(e.position)):
			return
		_set_hover(id)
	elif e is InputEventMouseButton and e.pressed:
		var mb := e as InputEventMouseButton
		if mb.button_index in [MOUSE_BUTTON_WHEEL_DOWN, MOUSE_BUTTON_WHEEL_UP] and strip_rect().has_point(mb.position):
			var maxs := maxf(0.0, lots().size() * (LOT_W + LOT_GAP) + 48 - size.x)
			scroll = clampf(scroll + (60.0 if mb.button_index == MOUSE_BUTTON_WHEEL_DOWN else -60.0), 0.0, maxs)
			_layout_controls()
			queue_redraw()
		elif mb.button_index == MOUSE_BUTTON_LEFT:
			if focus_pet != "":
				var pid := lot_at(mb.position)
				if pid == "" and pinned != "":
					pin("")  # first click off a pinned card just unpins it
				elif pid == "":
					close()  # a click on the blurred app puts the buildings away
				elif pinned != pid:
					pin(pid)  # click a building: its card stays open
					Sfx.play("click")
				elif not lot_owned(pid) and town.blocker(pid) == "":
					unlock(pid)
				elif lot_owned(pid) and PetTown.building_def(pid).get("per_pet", false):
					var got := town.tap(pid.get_slice(":", 1))
					if got > 0:
						_floaters.append(["+%d" % got, mb.position, 0.0])
						Sfx.play("tink", 1.7, -12.0)
			elif not strip_rect().has_point(mb.position):
				close()
			else:
				var id := lot_at(mb.position)
				if id != "" and pinned != id:
					pin(id)
				elif id != "" and not lot_owned(id) and town.blocker(id) == "":
					unlock(id)
		accept_event()


func _unhandled_key_input(e: InputEvent) -> void:
	if visible and e is InputEventKey and e.pressed and not e.echo and e.keycode == KEY_ESCAPE:
		if pinned != "":
			pin("")
		else:
			close()
		get_viewport().set_input_as_handled()


# ---------- tick ----------

func _process(dt: float) -> void:
	if visible:
		for f in _floaters:
			f[2] += dt
		_floaters = _floaters.filter(func(f: Array) -> bool: return f[2] < 1.0)
		queue_redraw()
	var now := Time.get_ticks_msec()
	var el := (now - _last_ms) / 1000.0
	if el < 1.0:
		return
	_last_ms = now
	town.tick(el)
	_place_walkers()
	_save_t += el
	if _save_t >= 30.0:
		_save_t = 0.0
		town.save()


func _on_town_changed() -> void:
	sync_quirks()
	if visible:
		queue_redraw()
		if _card_id != "" and _card_sig(_card_id) != _last_sig:
			_show_card(_card_id)  # only when something became affordable or got bought: keeps buttons clickable


var _last_sig := ""


func _card_sig(id: String) -> String:
	var parts: Array = [town.blocker(id), lot_owned(id)]
	if lot_owned(id):
		for u in PetTown.upgrades_of(id):
			parts.append(town.upgrade_blocker(u.uid))
	return str(parts)


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		_place_walkers()
		_layout_controls()
	elif what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_PREDELETE:
		if town:
			town.save()


# ---------- drawing ----------

func _draw() -> void:
	var font := get_theme_default_font()
	if focus_pet != "":
		_draw_pet_mode(font)
		return
	var s := strip_rect()
	draw_rect(s, panel.darkened(0.25))
	draw_rect(Rect2(s.position, Vector2(s.size.x, 4)), ink)
	# ground line the buildings stand on
	draw_rect(Rect2(Vector2(0, s.position.y + 246), Vector2(size.x, 3)), ink.lightened(0.12))
	draw_string(font, s.position + Vector2(24, 34), "Pet town", HORIZONTAL_ALIGNMENT_LEFT, -1, 22, text)
	# purse: one chip per currency your pets earn
	var x := 150.0
	var shown := {}
	for pid in town.state.pets:
		var c := str(PetTown.pet_def(pid).get("currency", ""))
		if c == "" or shown.has(c):
			continue
		shown[c] = true
		var label := "%s %d / %d" % [PetTown.currency_name(c), town.whole(c), int(town.cap())]
		var w := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x + 30
		var chip := Rect2(Vector2(x, s.position.y + 16), Vector2(w, 24))
		draw_rect(chip, ink)
		draw_rect(chip.grow(-2), panel)
		draw_circle(chip.position + Vector2(13, 12), 6, PetTown.currency_color(c))
		var full := town.amount(c) >= town.cap() - 0.01
		draw_string(font, chip.position + Vector2(24, 17), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, accent if full else text)
		x += w + 8
	var sub := "Purse holds %d of each. %s" % [int(town.cap()),
		("Savings earn %d%% a day." % int(round(town.interest_per_day() * 100))) if town.interest_per_day() > 0 else "Build the Bank to hold more."]
	draw_string(font, s.position + Vector2(24, 64), sub, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, text.darkened(0.3))
	var ls := lots()
	for i in ls.size():
		_draw_lot(ls[i], lot_rect(i), font)
	var maxs := ls.size() * (LOT_W + LOT_GAP) + 48 - size.x
	if maxs > 0.0:
		var hint := "Wheel to see more buildings"
		draw_string(font, Vector2(size.x - 24 - font.get_string_size(hint, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x, s.position.y + 64), hint, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, text.darkened(0.35))


## Pet mode: no panel, just the pet's buildings on the floor, its purse and a hint above them.
func _draw_pet_mode(font: Font) -> void:
	var a := clampf(slide, 0.0, 1.0)
	var ls := lots()
	for i in ls.size():
		_draw_lot(ls[i], lot_rect(i), font)
	var w := walker(focus_pet)
	var p := PetTown.pet_def(focus_pet)
	var c := str(p.get("currency", ""))
	var cx := size.x * 0.5  # the coin readout sits top-centre, clear of the cards
	var top := 110.0
	var title := str(p.get("name", focus_pet))
	draw_string(font, Vector2(cx - 200, top), title, HORIZONTAL_ALIGNMENT_CENTER, 400, 22, Color(text, a))
	var label := "%s %d / %d   ·   +%.2f a second" % [PetTown.currency_name(c), town.whole(c), int(town.cap()), town.rate_per_sec(focus_pet)]
	var lw := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x + 30
	var chip := Rect2(Vector2(cx - lw * 0.5, top + 10), Vector2(lw, 24))
	draw_rect(chip, Color(ink, a))
	draw_rect(chip.grow(-2), Color(panel, a))
	draw_circle(chip.position + Vector2(13, 12), 6, Color(PetTown.currency_color(c), a))
	draw_string(font, chip.position + Vector2(24, 17), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(text, a))
	var hint := "Click %s to pet it  ·  hover a building for upgrades, click it to pin the card  ·  right-click a pet for the whole town  ·  Esc closes" % title
	var hw := font.get_string_size(hint, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x + 20
	draw_rect(Rect2(Vector2(cx - hw * 0.5, top + 38), Vector2(hw, 22)), Color(ink, 0.75 * a))
	draw_string(font, Vector2(cx - 340, top + 53), hint, HORIZONTAL_ALIGNMENT_CENTER, 680, 12, Color(text.darkened(0.1), a))
	for f in _floaters:
		var fa: float = 1.0 - f[2]
		draw_string(font, f[1] + Vector2(-10, -20 - f[2] * 40.0), f[0], HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color(accent, fa))


func _lot_color(id: String) -> Color:
	var base := id.get_slice(":", 0)
	var cols := {"bank": "d6a54a", "vault": "8a93a6", "adoption": "f28aa0", "house": "e8a050",
		"feed_shop": "7cc46a", "sticker_stand": "5aa0f2", "museum": "c9b8e8", "market": "e0704a"}
	if PetTown.building_def(id).get("per_pet", false):
		var c := PetTown.currency_color(str(PetTown.pet_def(id.get_slice(":", 1)).get("currency", "")))
		return c.darkened(0.1) if base == "house" else c.darkened(0.35)
	return Color(str(cols.get(base, "9fb4c8")))


func _draw_lot(id: String, r: Rect2, font: Font) -> void:
	if r.end.x < 0 or r.position.x > size.x:
		return
	var owned := lot_owned(id)
	var hot := hover == id
	var ground := r.end.y - 44.0 if focus_pet != "" else r.position.y + 100.0
	if not id.begins_with("pet:"):
		var k := 1.35 if focus_pet != "" else 1.0  # bigger on the floor row
		draw_set_transform(Vector2(r.get_center().x, ground) * (1.0 - k), 0.0, Vector2(k, k))
		_draw_building(id, r.get_center().x, ground, owned, hot)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	elif hot:
		var tp: TitlePet = _lot_pets.get(id, null)
		if tp:
			draw_rect(Rect2(tp.position + Vector2(8, 10), tp.size - Vector2(16, 14)), Color.WHITE, false, 2.0)
	# name and cost tag under the lot
	var name_s := lot_name(id)
	draw_string(font, Vector2(r.position.x, ground + 18), name_s, HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 13, text if owned else text.darkened(0.25))
	if not owned:
		var why := town.blocker(id)
		var tag := "Soon" if why == "Coming later" else PetTown.cost_text(town.cost_of(id))
		var tw := minf(font.get_string_size(tag, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x + 14, r.size.x)
		var tr := Rect2(Vector2(r.get_center().x - tw * 0.5, ground + 24), Vector2(tw, 20))
		var ready := why == ""
		draw_rect(tr, accent if ready else ink)
		draw_string(font, tr.position + Vector2(0, 14), tag, HORIZONTAL_ALIGNMENT_CENTER, tw, 12, ink if ready else text.darkened(0.2))


# ---------- building art: little isometric boxes, roofs and props, per style ----------

var _outlines: Array = []
const SIL := Color(0.13, 0.15, 0.19)  ## locked: dark silhouette


func _style_of(id: String) -> String:
	if PetTown.building_def(id).get("per_pet", false):
		return str(PetTown.pet_building_look(id).get("style", "house"))
	return {"bank": "bank", "vault": "vault", "adoption": "adoption"}.get(id.get_slice(":", 0), "house")


func _poly(pts: PackedVector2Array, col: Color) -> void:
	draw_colored_polygon(pts, col)
	_outlines.append(pts)


## Box standing on ground with its front-left corner at x; depth goes up-right. Returns its top y.
func _box(x: float, ground: float, w: float, h: float, d: float, col: Color) -> float:
	var dv := Vector2(d, -d * 0.5)
	var fl := Vector2(x, ground)
	_poly(PackedVector2Array([fl + Vector2(w, 0), fl + Vector2(w, 0) + dv, fl + Vector2(w, -h) + dv, fl + Vector2(w, -h)]), col.darkened(0.3))
	_poly(PackedVector2Array([fl, fl + Vector2(w, 0), fl + Vector2(w, -h), fl + Vector2(0, -h)]), col)
	_poly(PackedVector2Array([fl + Vector2(0, -h), fl + Vector2(w, -h), fl + Vector2(w, -h) + dv, fl + Vector2(0, -h) + dv]), col.lightened(0.2))
	return ground - h


func _gable(x: float, top: float, w: float, d: float, rise: float, col: Color) -> void:
	var dv := Vector2(d, -d * 0.5)
	var peak := Vector2(x + w * 0.5, top - rise)
	_poly(PackedVector2Array([Vector2(x + w + 3, top), Vector2(x + w + 3, top) + dv, peak + dv, peak]), col.darkened(0.25))
	_poly(PackedVector2Array([Vector2(x - 3, top), Vector2(x + w + 3, top), peak]), col)


func _dome(c: Vector2, rad: float, col: Color) -> void:
	var pts := PackedVector2Array()
	for i in 13:
		var t := PI + PI * i / 12.0
		pts.append(c + Vector2(cos(t), sin(t)) * rad)
	_poly(pts, col)


func _draw_building(id: String, cx: float, ground: float, owned: bool, hot: bool) -> void:
	_outlines.clear()
	var style := _style_of(id)
	var looks: Array = town.looks(id) if owned else []
	var base := _lot_color(id) if owned else SIL
	var roof := (Color("e8c35a") if "gold" in looks else base.darkened(0.35)) if owned else SIL.lightened(0.05)
	var glow := Color("fff2b0")
	var w := 70.0
	var x := cx - 46.0
	var top := 0.0
	match style:
		"nest", "cattower":
			top = _box(cx - 10, ground, 20, 70, 12, base.darkened(0.2) if owned else SIL)
			if style == "nest":
				_poly(PackedVector2Array([Vector2(cx - 34, top), Vector2(cx + 34, top), Vector2(cx + 24, top - 18), Vector2(cx - 24, top - 18)]), roof)
			else:
				_box(cx - 34, ground - 34, 58, 8, 18, base)
				_box(cx - 28, top, 46, 8, 16, base)
		"hoard", "heap":
			_poly(PackedVector2Array([Vector2(cx - 50, ground), Vector2(cx + 50, ground), Vector2(cx + 22, ground - 34), Vector2(cx - 4, ground - 52), Vector2(cx - 30, ground - 30)]), base)
			if owned:
				for i in 6:
					draw_circle(Vector2(cx - 30 + i * 12, ground - 12 - (i % 3) * 9), 5, Color("f2c94c") if style == "hoard" else Color("8a93a6"))
		"factory", "mill":
			top = _box(x - 6, ground, w + 12, 44, 20, base)
			for i in 3:  # sawtooth roof
				var sx := x - 6 + i * (w + 12) / 3.0
				_poly(PackedVector2Array([Vector2(sx, top), Vector2(sx + (w + 12) / 3.0, top), Vector2(sx + (w + 12) / 3.0, top - 16)]), roof)
			if style == "factory":
				_box(x + w - 8, top, 12, 34, 8, base.darkened(0.15))
			elif owned:
				draw_arc(Vector2(x - 12, ground - 22), 20, 0, TAU, 20, ink, 3.0)
		"terrarium":
			top = _box(x, ground, w, 50, 22, Color(0.62, 0.85, 0.95, 0.55) if owned else SIL)
			if owned:
				draw_rect(Rect2(Vector2(x + 18, ground - 22), Vector2(8, 22)), Color("3f7d3a"))
				draw_circle(Vector2(x + 22, ground - 26), 11, Color("7cc46a"))
		"rock":
			_poly(PackedVector2Array([Vector2(cx - 50, ground), Vector2(cx + 48, ground), Vector2(cx + 34, ground - 30), Vector2(cx - 6, ground - 42), Vector2(cx - 40, ground - 22)]), base)
			if owned:
				draw_circle(Vector2(cx + 36, ground - 74), 13, Color("f2c94c"))
		"hall", "bank", "vault":
			top = _box(x - 4, ground, w + 8, 46 if style != "vault" else 38, 22, base)
			if owned and style != "vault":
				for i in 4:
					draw_rect(Rect2(Vector2(x + 2 + i * 19, top + 4), Vector2(6, ground - top - 6)), base.lightened(0.35))
			if style == "hall":
				_dome(Vector2(x + w * 0.5, top), 26, roof)
			elif style == "bank":
				_poly(PackedVector2Array([Vector2(x - 8, top), Vector2(x + w + 8, top), Vector2(x + w * 0.5, top - 22)]), roof)
			else:
				if owned:
					draw_circle(Vector2(x + w * 0.5, ground - 19), 12, ink)
					draw_circle(Vector2(x + w * 0.5, ground - 19), 8, Color("8a93a6"))
			if "marble" in looks:
				draw_rect(Rect2(Vector2(x - 10, ground - 4), Vector2(w + 20, 6)), Color("f1ece2"))
		"birdhouse", "dock":
			_box(cx - 3, ground, 6, 40, 4, base.darkened(0.3) if owned else SIL)
			top = _box(cx - 24, ground - 40, 44, 34, 16, base)
			_gable(cx - 24, top, 44, 16, 20, roof)
			if owned:
				draw_circle(Vector2(cx - 2, top + 16), 6, ink)
			if style == "dock" and owned:
				draw_line(Vector2(cx, top - 20), Vector2(cx, top - 38), ink, 2.0)
				draw_circle(Vector2(cx, top - 40), 4, Color("f2c94c"))
		"yard":
			for i in 6:
				draw_rect(Rect2(Vector2(cx - 56 + i * 20, ground - 30), Vector2(6, 30)), base if owned else SIL)
			draw_rect(Rect2(Vector2(cx - 58, ground - 24), Vector2(116, 5)), base.darkened(0.2) if owned else SIL)
			if owned:
				draw_line(Vector2(cx - 12, ground - 8), Vector2(cx + 12, ground - 8), Color("f1ece2"), 5.0)
		_:  # house, loft, doghouse, hut, shop, adoption
			var hh := 30.0 if style == "doghouse" else 48.0
			top = _box(x, ground, w, hh, 22, base)
			_gable(x, top, w, 22, 30.0 if style != "loft" else 44.0, roof)
			if owned:
				if style == "doghouse":
					draw_circle(Vector2(x + w * 0.5, ground - 10), 12, ink)
				else:
					draw_rect(Rect2(Vector2(x + w * 0.5 - 8, ground - 22), Vector2(16, 22)), ink.lightened(0.1))
					draw_rect(Rect2(Vector2(x + 8, top + 8), Vector2(12, 10)), glow)
					draw_rect(Rect2(Vector2(x + w - 20, top + 8), Vector2(12, 10)), glow)
				if style == "shop":
					for i in 5:
						draw_rect(Rect2(Vector2(x + i * w / 5.0, top + 22), Vector2(w / 10.0, 8)), Color("f25a7a"))
	# vanity extras
	if owned:
		if "mat" in looks:
			draw_rect(Rect2(Vector2(cx - 22, ground), Vector2(30, 4)), Color("e05a5a"))
		if "flowers" in looks:
			for i in 5:
				draw_circle(Vector2(cx - 40 + i * 9, ground - 3), 3.5, [Color("f28aa0"), Color("f2c94c"), Color("b9a8e8")][i % 3])
		if "lights" in looks:
			var t := Time.get_ticks_msec() / 300
			for i in 8:
				draw_circle(Vector2(cx - 46 + i * 13, ground - 78 + absf(i - 3.5) * 4), 2.5, Color("fff2b0") if (i + t) % 2 == 0 else Color("f25a7a"))
		if "sign" in looks:
			draw_rect(Rect2(Vector2(cx + 30, ground - 26), Vector2(26, 14)), accent)
			draw_line(Vector2(cx + 43, ground - 12), Vector2(cx + 43, ground), ink, 2.0)
		if "smoke" in looks:
			var ph := fmod(Time.get_ticks_msec() / 1000.0, 2.0)
			for i in 3:
				draw_circle(Vector2(cx + 30 + i * 6, ground - 90 - i * 12 - ph * 6), 6 + i * 2, Color(0.85, 0.87, 0.9, 0.55 - i * 0.15))
	var outline := Color.WHITE if hot else ink
	for poly in _outlines:
		var pl := PackedVector2Array(poly)
		pl.append(poly[0])
		draw_polyline(pl, outline, 3.0 if hot else 2.0)
