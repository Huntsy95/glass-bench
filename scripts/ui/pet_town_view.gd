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
var hover := ""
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
	_card.mouse_exited.connect(func() -> void:
		if not _card.get_global_rect().has_point(get_global_mouse_position()):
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
			w.tooltip_text = "%s. Click to pet, drag to carry, right-click for the pet town" % PetTown.pet_def(pid).get("name", pid)
			w.set_species(str(PetTown.pet_def(pid).get("sprite", "blob")))
			w.town_requested.connect(open)
			walkers.add_child(w)
			w.position.x = 40.0 + i * 90.0
		have.erase(pid)
		i += 1
	for k in have:
		have[k].queue_free()
	_place_walkers()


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

func open() -> void:
	if visible and slide > 0.5:
		return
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
	_set_hover("")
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
	return Rect2(Vector2(0, size.y - STRIP_H * slide), Vector2(size.x, STRIP_H))


# ---------- lots ----------

## Lot ids in strip order: town buildings, a house per owned pet, then pets to adopt.
func lots() -> Array:
	var out: Array = []
	var later: Array = []
	for b in PetTown.data().get("buildings", []):
		if b.get("per_pet", false):
			continue
		(later if b.get("kind", "") == "soon" else out).append(str(b.id))
	for pid in town.state.pets:
		out.append("house:" + str(pid))
	for p in PetTown.roster():
		if not town.owns_pet(str(p.id)):
			out.append("pet:" + str(p.id))
	return out + later


func lot_rect(i: int) -> Rect2:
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
	if id.begins_with("house:"):
		return "%s's house" % PetTown.pet_def(id.get_slice(":", 1)).get("name", "")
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


func _set_hover(id: String) -> void:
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
	_card_title.text = lot_name(id)
	_card_body.text = lot_desc(id)
	var owned := lot_owned(id)
	var why := town.blocker(id)
	_card_cost.text = ("In your town" if owned else "Cost: " + PetTown.cost_text(town.cost_of(id)) + ("" if why == "" else "\n" + why))
	_card_btn.text = "Adopt" if id.begins_with("pet:") else "Unlock"
	_card_btn.visible = not owned and why != "Coming later"
	_card_btn.disabled = why != ""
	_card.visible = true
	_card.reset_size()
	_place_card()
	_place_card.call_deferred()  # wrapped text settles its height a frame later


func _place_card() -> void:
	var i := lots().find(_card_id)
	if i < 0:
		return
	var r := lot_rect(i)
	_card.reset_size()
	var p := Vector2(r.get_center().x - _card.size.x * 0.5, r.position.y - _card.size.y - 8)
	_card.position = Vector2(clampf(p.x, 8, size.x - _card.size.x - 8), maxf(8, p.y))


# ---------- input ----------

func _gui_input(e: InputEvent) -> void:
	if e is InputEventMouseMotion:
		var id := lot_at(e.position)
		if id == "" and _card.visible and _card.get_rect().grow(6).has_point(e.position):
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
			if not strip_rect().has_point(mb.position):
				close()
			else:
				var id := lot_at(mb.position)
				if id != "" and not lot_owned(id) and town.blocker(id) == "":
					unlock(id)
		accept_event()


func _unhandled_key_input(e: InputEvent) -> void:
	if visible and e is InputEventKey and e.pressed and not e.echo and e.keycode == KEY_ESCAPE:
		close()
		get_viewport().set_input_as_handled()


# ---------- tick ----------

func _process(_dt: float) -> void:
	var now := Time.get_ticks_msec()
	var dt := (now - _last_ms) / 1000.0
	if dt < 1.0:
		return
	_last_ms = now
	town.tick(dt)
	_place_walkers()
	_save_t += dt
	if _save_t >= 30.0:
		_save_t = 0.0
		town.save()


func _on_town_changed() -> void:
	if visible:
		queue_redraw()
		if _card_id != "":
			_show_card(_card_id)


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		_place_walkers()
		_layout_controls()
	elif what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_PREDELETE:
		if town:
			town.save()


# ---------- drawing ----------

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, 0.0))  # main's blur backdrop does the dimming
	var s := strip_rect()
	var font := get_theme_default_font()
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


func _lot_color(id: String) -> Color:
	var base := id.get_slice(":", 0)
	var cols := {"bank": "d6a54a", "vault": "8a93a6", "adoption": "f28aa0", "house": "e8a050",
		"feed_shop": "7cc46a", "sticker_stand": "5aa0f2", "museum": "c9b8e8", "market": "e0704a"}
	if id.begins_with("house:"):
		return PetTown.currency_color(str(PetTown.pet_def(id.get_slice(":", 1)).get("currency", ""))).darkened(0.1)
	return Color(str(cols.get(base, "9fb4c8")))


func _draw_lot(id: String, r: Rect2, font: Font) -> void:
	if r.end.x < 0 or r.position.x > size.x:
		return
	var owned := lot_owned(id)
	var hot := hover == id
	var ground := r.position.y + 100
	if not id.begins_with("pet:"):
		# a small isometric building: front, side and roof faces
		var col := _lot_color(id) if owned else Color(0.13, 0.15, 0.19)
		var w := 64.0
		var h := 46.0 if id.begins_with("house:") else 58.0
		var d := 22.0
		var fx := r.get_center().x - (w + d) * 0.5
		var front := PackedVector2Array([Vector2(fx, ground), Vector2(fx + w, ground), Vector2(fx + w, ground - h), Vector2(fx, ground - h)])
		var side := PackedVector2Array([Vector2(fx + w, ground), Vector2(fx + w + d, ground - d * 0.5), Vector2(fx + w + d, ground - h - d * 0.5), Vector2(fx + w, ground - h)])
		var roof := PackedVector2Array([Vector2(fx - 4, ground - h), Vector2(fx + w + 4, ground - h), Vector2(fx + w * 0.5, ground - h - 28)])
		var roof_side := PackedVector2Array([Vector2(fx + w + 4, ground - h), Vector2(fx + w + d + 2, ground - h - d * 0.5), Vector2(fx + w * 0.5 + d, ground - h - 28 - d * 0.5), Vector2(fx + w * 0.5, ground - h - 28)])
		draw_colored_polygon(side, col.darkened(0.3))
		draw_colored_polygon(front, col)
		draw_colored_polygon(roof_side, col.darkened(0.45) if owned else col.lightened(0.04))
		draw_colored_polygon(roof, col.darkened(0.2) if owned else col.lightened(0.06))
		if owned:
			draw_rect(Rect2(Vector2(fx + w * 0.5 - 8, ground - 22), Vector2(16, 22)), ink.lightened(0.1))  # door
			draw_rect(Rect2(Vector2(fx + 8, ground - h + 10), Vector2(12, 10)), Color("fff2b0"))  # lit window
			draw_rect(Rect2(Vector2(fx + w - 20, ground - h + 10), Vector2(12, 10)), Color("fff2b0"))
		var outline := Color.WHITE if hot else ink
		var wdt := 3.0 if hot else 2.0
		for poly in [side, front, roof_side, roof]:
			var pl := PackedVector2Array(poly)
			pl.append(poly[0])
			draw_polyline(pl, outline, wdt)
	elif hot:
		var tp: TitlePet = _lot_pets.get(id, null)
		if tp:
			draw_rect(Rect2(tp.position + Vector2(8, 10), tp.size - Vector2(16, 14)), Color.WHITE, false, 2.0)
	# name and cost tag under the lot
	var name_s := lot_name(id)
	draw_string(font, Vector2(r.position.x, ground + 22), name_s, HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 13, text if owned else text.darkened(0.25))
	if not owned:
		var why := town.blocker(id)
		var tag := "Soon" if why == "Coming later" else PetTown.cost_text(town.cost_of(id))
		var tw := minf(font.get_string_size(tag, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x + 14, r.size.x)
		var tr := Rect2(Vector2(r.get_center().x - tw * 0.5, ground + 30), Vector2(tw, 20))
		var ready := why == ""
		draw_rect(tr, accent if ready else ink)
		draw_string(font, tr.position + Vector2(0, 14), tag, HORIZONTAL_ALIGNMENT_CENTER, tw, 12, ink if ready else text.darkened(0.2))
