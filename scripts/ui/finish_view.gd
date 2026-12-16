class_name FinishView
extends Control
## Finish step: the panel hanging from (or standing on) its hardware, with a control card.
## Drag a hook along the panel edge to move it. Model and rules live in Hardware.

signal changed

const INK := Color("0e1117")
const PiecesLib := preload("res://scripts/pieces.gd")
const MOUNTS := ["", "easel", "wood_base", "suction_hook"]
const MOUNT_NAMES := ["Chain and hooks", "Easel stand", "Wooden base groove", "Suction cup hook and chain"]

var canvas: Node
var model: Dictionary = {}
var selected := 0  ## selected hook index
var _dragging := false
var _busy := false  ## true while controls are being set from the model

var _stage: Control
var _side: PanelContainer
var _c := {}  ## control name -> Control
var _info: Label
var _chain_box: Control
var _bead_box: Control
var _sc := 1.0
var _origin := Vector2.ZERO
var _min := Vector2.ZERO
var _max := Vector2.ONE


func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	var row := HBoxContainer.new()
	row.set_anchors_preset(Control.PRESET_FULL_RECT)
	row.add_theme_constant_override("separation", 8)
	add_child(row)
	_stage = Control.new()
	_stage.name = "Stage"
	_stage.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_stage.clip_contents = true
	_stage.custom_minimum_size = Vector2(300, 300)
	_stage.draw.connect(_paint)
	_stage.gui_input.connect(_stage_input)
	_stage.resized.connect(_stage.queue_redraw)
	row.add_child(_stage)
	_side = PanelContainer.new()
	_side.theme_type_variation = "Card"
	_side.custom_minimum_size = Vector2(300, 0)
	row.add_child(_side)
	_build_controls()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color("1b1e27"))


func setup(p_canvas: Node) -> void:
	canvas = p_canvas
	refresh()


func _pw() -> float:
	return canvas.project.width_in if canvas else 8.0


func _ph() -> float:
	return canvas.project.height_in if canvas else 8.0


## Reload from the project (call when the step opens).
func refresh() -> void:
	if canvas == null:
		return
	model = Hardware.from_json(canvas.project.hardware, _pw(), _ph())
	_apply_outline()
	selected = clampi(selected, 0, maxi(0, model.hooks.size() - 1))
	_snap_all()
	_sync_controls()
	_update_info()  # display only: the model is written to the project on user edits (_commit)
	_stage.queue_redraw()


## Forgets the selection and re-reads the model from the project without writing it back.
func reset_state() -> void:
	selected = 0
	_dragging = false
	if canvas != null and _stage != null:
		refresh()


## Hooks snap to the assembled panel's real outer edge (the outline of its pieces, which leaves
## out background the panel-shape rule drops), not to the square canvas.
func _apply_outline() -> void:
	var o := PiecesLib.outline(canvas.pieces) if canvas != null and "pieces" in canvas else PackedVector2Array()
	if o.size() == 4:  # the plain w x h rectangle: keep the rectangle path (bevelled frame)
		var r := Rect2(o[0], Vector2.ZERO)
		for p in o:
			r = r.expand(p)
		if r.position.is_zero_approx() and r.size.is_equal_approx(Vector2(_pw(), _ph())):
			o = PackedVector2Array()
	Hardware.set_outline(model, o)


## Panel edge polygon in inches (no frame).
func _panel_poly() -> PackedVector2Array:
	return Hardware.panel_outline(model, _pw(), _ph())


func _screen_poly(poly: PackedVector2Array, shift := Vector2.ZERO) -> PackedVector2Array:
	var out := PackedVector2Array()
	for p in poly:
		out.append(_to_screen(p) + shift)
	return out


func _fill_poly(s: Control, pts: PackedVector2Array, col: Color) -> void:
	var tris := Geometry2D.triangulate_polygon(pts)
	for k in range(0, tris.size(), 3):
		s.draw_colored_polygon(PackedVector2Array([pts[tris[k]], pts[tris[k + 1]], pts[tris[k + 2]]]), col)


func _closed(pts: PackedVector2Array) -> PackedVector2Array:
	var c := pts.duplicate()
	if not c.is_empty():
		c.append(c[0])
	return c


func _snap_all() -> void:
	for hk in model.hooks:
		hk.pos = Hardware.snap_to_perimeter(hk.pos, model, _pw(), _ph(), str(hk.type))


## Store the model in the project and refresh the drawing and text.
func _commit(notify := true) -> void:
	if canvas != null:
		canvas.project.hardware = Hardware.to_json(model)
	_update_info()
	_stage.queue_redraw()
	if notify:
		changed.emit()


func summary_text() -> String:
	var probs := Hardware.validate(model, _pw(), _ph())
	var hc := Hardware.hold_check(model, _pw(), _ph())
	var t := "%s\n" % ("WILL HOLD (estimate)" if hc.ok else "CHECK THIS: may not hold")
	t += hc.text
	for p in probs:
		t += "\n! " + str(p)
	t += "\nHardware cost about $%.2f (estimate)." % Hardware.price_estimate(model, _pw(), _ph())
	return t


func _update_info() -> void:
	if _info:
		_info.text = summary_text()


# ---------- public edits (used by the controls and tests) ----------

func set_frame(id: String) -> void:
	model.frame = id
	_snap_all()
	_sync_controls()
	_commit()


func set_mount(id: String) -> void:
	model.stand = id
	_sync_controls()
	_commit()


func add_hook() -> void:
	var r := Hardware.outer_rect(model, _pw(), _ph())
	var pos := Vector2(r.position.x + r.size.x * (0.3 if model.hooks.size() % 2 == 0 else 0.7), r.end.y)
	var type := str(model.hooks[selected].type) if not model.hooks.is_empty() else "solder_loop"
	var hk := Hardware.make_hook(type, Hardware.snap_to_perimeter(pos, model, _pw(), _ph(), type))
	model.hooks.append(hk)
	selected = model.hooks.size() - 1
	_sync_controls()
	_commit()


func remove_hook() -> void:
	if model.hooks.is_empty():
		return
	model.hooks.remove_at(selected)
	selected = clampi(selected, 0, maxi(0, model.hooks.size() - 1))
	_sync_controls()
	_commit()


## Move hook i toward p (inches); it snaps to the perimeter.
func move_hook(i: int, p: Vector2) -> void:
	if i < 0 or i >= model.hooks.size():
		return
	var hk: Dictionary = model.hooks[i]
	hk.pos = Hardware.snap_to_perimeter(p, model, _pw(), _ph(), str(hk.type))
	_commit()


func set_hook_type(id: String) -> void:
	if model.hooks.is_empty():
		return
	var hk: Dictionary = model.hooks[selected]
	hk.type = id
	hk.size = float(Hardware.find("hooks", id).get("default_size_in", 0.3))
	hk.pos = Hardware.snap_to_perimeter(hk.pos, model, _pw(), _ph(), id)
	_commit()


func set_chain_length(v: float) -> void:
	Hardware.set_length(model.chain, v)
	_sync_controls()
	_commit()


func set_loop_count(n: int) -> void:
	Hardware.set_link_count(model.chain, n)
	_sync_controls()
	_commit()


func set_chain_style(id: String) -> void:
	var c: Dictionary = model.chain
	c.style = id
	var st := Hardware.find("chains", id)
	c.link_size_in = float(st.get("default_link_in", 0.35))
	c.link_thickness_in = float(st.get("default_thick_in", 0.04))
	if id == "beaded":
		c.beads.on = true
	c.link_count = Hardware.derive_link_count(c)
	_sync_controls()
	_commit()


# ---------- controls ----------

func _label(t: String, dim := true) -> Label:
	var l := Label.new()
	l.text = t
	if dim:
		l.theme_type_variation = "DimLabel"
	return l


func _opt(key: String, items: Array, cb: Callable) -> OptionButton:
	var o := OptionButton.new()
	o.focus_mode = Control.FOCUS_NONE
	o.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for it in items:
		o.add_item(str(it))
	o.item_selected.connect(func(i: int) -> void:
		if not _busy:
			cb.call(i))
	_c[key] = o
	return o


func _slider(key: String, lo: float, hi: float, step: float, cb: Callable) -> HBoxContainer:
	var h := HBoxContainer.new()
	var s := HSlider.new()
	s.min_value = lo
	s.max_value = hi
	s.step = step
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.custom_minimum_size = Vector2(100, 0)
	var v := Label.new()
	v.custom_minimum_size = Vector2(58, 0)
	v.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	s.value_changed.connect(func(x: float) -> void:
		v.text = "%.2f" % x
		if not _busy:
			cb.call(x))
	h.add_child(s)
	h.add_child(v)
	_c[key] = s
	_c[key + "_val"] = v
	return h


func _check(key: String, text: String, cb: Callable) -> CheckBox:
	var c := CheckBox.new()
	c.text = text
	c.focus_mode = Control.FOCUS_NONE
	c.toggled.connect(func(on: bool) -> void:
		if not _busy:
			cb.call(on))
	_c[key] = c
	return c


func _small_button(text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.theme_type_variation = "SmallButton"
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(cb)
	return b


func _ids(list_key: String) -> Array:
	return Hardware.ids(list_key)


func _names(list_key: String) -> Array:
	var out: Array = []
	for e in Hardware.data().get(list_key, []):
		out.append(e.name)
	return out


func _build_controls() -> void:
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_side.add_child(scroll)
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 5)
	scroll.add_child(v)
	var title := Label.new()
	title.text = "Hanging hardware"
	v.add_child(title)
	v.add_child(_label("Frame"))
	v.add_child(_opt("frame", _names("frames"), func(i: int) -> void: set_frame(_ids("frames")[i])))
	v.add_child(_label("Hang or stand with"))
	v.add_child(_opt("mount", MOUNT_NAMES, func(i: int) -> void: set_mount(MOUNTS[i])))
	v.add_child(_label("Hooks (drag one along the edge)"))
	v.add_child(_opt("hook_sel", ["Hook 1"], func(i: int) -> void:
		selected = i
		_sync_controls()
		_stage.queue_redraw()))
	v.add_child(_opt("hook_type", _names("hooks"), func(i: int) -> void: set_hook_type(_ids("hooks")[i])))
	var hb := HBoxContainer.new()
	hb.add_child(_small_button("Add hook", add_hook))
	hb.add_child(_small_button("Remove hook", remove_hook))
	v.add_child(hb)
	_chain_box = VBoxContainer.new()
	_chain_box.add_theme_constant_override("separation", 5)
	v.add_child(_chain_box)
	var cb := _chain_box
	cb.add_child(_label("Chain style"))
	cb.add_child(_opt("style", _names("chains"), func(i: int) -> void: set_chain_style(_ids("chains")[i])))
	cb.add_child(_label("Material"))
	cb.add_child(_opt("material", _names("materials"), func(i: int) -> void:
		model.chain.material = _ids("materials")[i]
		_commit()))
	cb.add_child(_check("apex", "Hang from a wall nail", func(on: bool) -> void:
		model.chain.apex = on
		_commit()))
	cb.add_child(_label("Length (inches)"))
	cb.add_child(_slider("length", 2.0, 48.0, 0.25, func(x: float) -> void: set_chain_length(x)))
	cb.add_child(_label("Loops (links)"))
	var sp := SpinBox.new()
	sp.min_value = 1
	sp.max_value = 400
	sp.step = 1
	sp.value_changed.connect(func(x: float) -> void:
		if not _busy:
			set_loop_count(int(x)))
	_c["links"] = sp
	cb.add_child(sp)
	cb.add_child(_label("Loop thickness (inches)"))
	cb.add_child(_slider("thick", 0.02, 0.12, 0.005, func(x: float) -> void:
		model.chain.link_thickness_in = x
		_commit()))
	cb.add_child(_label("Link size (inches)"))
	cb.add_child(_slider("size", 0.12, 0.8, 0.01, func(x: float) -> void:
		model.chain.link_size_in = x
		model.chain.link_count = Hardware.derive_link_count(model.chain)
		_sync_controls()
		_commit()))
	cb.add_child(_check("beads", "Beads", func(on: bool) -> void:
		model.chain.beads.on = on
		_sync_controls()
		_commit()))
	_bead_box = VBoxContainer.new()
	_bead_box.add_theme_constant_override("separation", 5)
	cb.add_child(_bead_box)
	_bead_box.add_child(_opt("bead_style", _names("beads"), func(i: int) -> void:
		model.chain.beads.style = _ids("beads")[i]
		_commit()))
	_bead_box.add_child(_label("A bead every N links"))
	var sp2 := SpinBox.new()
	sp2.min_value = 1
	sp2.max_value = 40
	sp2.step = 1
	sp2.value_changed.connect(func(x: float) -> void:
		if not _busy:
			model.chain.beads.every_n_links = int(x)
			_commit())
	_c["every"] = sp2
	_bead_box.add_child(sp2)
	_bead_box.add_child(_label("Bead size (inches)"))
	_bead_box.add_child(_slider("bead_size", 0.08, 0.5, 0.01, func(x: float) -> void:
		model.chain.beads.size_in = x
		_commit()))
	var cp := ColorPickerButton.new()
	cp.custom_minimum_size = Vector2(0, 26)
	cp.edit_alpha = false
	cp.color_changed.connect(func(col: Color) -> void:
		if not _busy:
			model.chain.beads.color = col.to_html(false)
			_commit())
	_c["bead_color"] = cp
	_bead_box.add_child(cp)
	_info = Label.new()
	_info.theme_type_variation = "DimLabel"
	_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_info.custom_minimum_size = Vector2(250, 0)
	v.add_child(_info)
	# Room to scroll the last rows clear of the floating status pills.
	var pad := Control.new()
	pad.custom_minimum_size = Vector2(0, 56)
	v.add_child(pad)


func _sync_controls() -> void:
	if _c.is_empty() or model.is_empty():
		return
	_busy = true
	var m := model
	var c: Dictionary = m.chain
	(_c.frame as OptionButton).select(maxi(0, _ids("frames").find(m.frame)))
	(_c.mount as OptionButton).select(maxi(0, MOUNTS.find(m.stand)))
	var hs: OptionButton = _c.hook_sel
	hs.clear()
	for i in m.hooks.size():
		hs.add_item("Hook %d" % (i + 1))
	if not m.hooks.is_empty():
		hs.select(selected)
		(_c.hook_type as OptionButton).select(maxi(0, _ids("hooks").find(m.hooks[selected].type)))
	(_c.style as OptionButton).select(maxi(0, _ids("chains").find(c.style)))
	(_c.material as OptionButton).select(maxi(0, _ids("materials").find(c.material)))
	(_c.apex as CheckBox).button_pressed = c.apex
	(_c.length as HSlider).value = c.length_in
	(_c.length_val as Label).text = "%.2f" % c.length_in
	(_c.links as SpinBox).value = c.link_count
	(_c.thick as HSlider).value = c.link_thickness_in
	(_c.thick_val as Label).text = "%.3f" % c.link_thickness_in
	(_c.size as HSlider).value = c.link_size_in
	(_c.size_val as Label).text = "%.2f" % c.link_size_in
	(_c.beads as CheckBox).button_pressed = c.beads.on
	_bead_box.visible = c.beads.on
	(_c.bead_style as OptionButton).select(maxi(0, _ids("beads").find(c.beads.style)))
	(_c.every as SpinBox).value = c.beads.every_n_links
	(_c.bead_size as HSlider).value = c.beads.size_in
	(_c.bead_size_val as Label).text = "%.2f" % c.beads.size_in
	(_c.bead_color as ColorPickerButton).color = Color.from_string(str(c.beads.color), Color.WHITE)
	var chain_used: bool = str(m.stand) in ["", "suction_hook"]
	_chain_box.visible = chain_used
	(_c.apex as CheckBox).visible = m.stand != "suction_hook"
	_busy = false


# ---------- input ----------

func _to_screen(p: Vector2) -> Vector2:
	return _origin + Vector2((p.x - _min.x) * _sc, (_max.y - p.y) * _sc)


func _from_screen(s: Vector2) -> Vector2:
	return Vector2((s.x - _origin.x) / _sc + _min.x, _max.y - (s.y - _origin.y) / _sc)


func _stage_input(ev: InputEvent) -> void:
	if model.is_empty():
		return
	if ev is InputEventMouseButton and ev.button_index == MOUSE_BUTTON_LEFT:
		if ev.pressed:
			var best := -1
			var bd := 16.0
			for i in model.hooks.size():
				var d := _to_screen(model.hooks[i].pos).distance_to(ev.position)
				if d < bd:
					bd = d
					best = i
			if best >= 0:
				selected = best
				_dragging = true
				_sync_controls()
				_stage.queue_redraw()
		elif _dragging:
			_dragging = false
			_commit()
	elif ev is InputEventMouseMotion and _dragging:
		move_hook(selected, _from_screen(ev.position))


# ---------- drawing ----------

func _material_colors() -> Dictionary:
	var mat := Hardware.find("materials", str(model.chain.material))
	return {"base": Color.from_string(str(mat.get("color", "d9a73a")), Color.GOLD),
		"dark": Color.from_string(str(mat.get("dark", "8c6618")), Color.DARK_GOLDENROD),
		"light": Color.from_string(str(mat.get("light", "fff0a8")), Color.WHITE)}


func _fit(path: Dictionary) -> void:
	var w := _pw()
	var h := _ph()
	var r := Hardware.outer_rect(model, w, h)
	var lo := r.position - Vector2(1.0, 1.0)
	var hi := r.end + Vector2(1.0, 1.0)
	for e in path.points:
		lo = lo.min(e.pos - Vector2(0.4, 0.4))
		hi = hi.max(e.pos + Vector2(0.4, 0.8))
	if path.has_apex:
		hi.y = maxf(hi.y, path.apex.y + 0.8)
	if model.stand == "easel" or model.stand == "wood_base":
		lo.y = r.position.y - 2.0
	var sz := _stage.size - Vector2(40, 40)
	var span := hi - lo
	_sc = maxf(1.0, minf(sz.x / span.x, sz.y / span.y))
	_min = lo
	_max = hi
	_origin = Vector2(20, 20) + (sz - span * _sc) / 2.0


func _paint() -> void:
	if model.is_empty() or canvas == null:
		return
	var s := _stage
	var w := _pw()
	var h := _ph()
	var path: Dictionary = {"points": [], "has_apex": false, "apex": Vector2.ZERO}
	var chain_used: bool = str(model.stand) in ["", "suction_hook"]
	if chain_used:
		path = Hardware.chain_path(model)
	_fit(path)
	# Wall.
	var sz := s.size
	s.draw_rect(Rect2(Vector2.ZERO, sz), Color("3a3f4c"))
	for i in 12:
		var y := sz.y * float(i) / 12.0
		s.draw_rect(Rect2(0, y, sz.x, sz.y / 12.0 + 1.0), Color("4a5163").lerp(Color("2b303c"), float(i) / 11.0))
	var r := Hardware.outer_rect(model, w, h)
	var stand: String = model.stand
	var floor_y := r.position.y - (1.9 if stand in ["easel", "wood_base"] else 0.0)
	if stand in ["easel", "wood_base"]:
		var fy := _to_screen(Vector2(0, floor_y)).y
		s.draw_rect(Rect2(0, fy, sz.x, sz.y - fy), Color("2a1f1a"))
		s.draw_rect(Rect2(0, fy, sz.x, 3), Color("0e1117"))
	_draw_shadow(s, r)
	if stand == "easel":
		_draw_easel(s, r, floor_y, true)
	_draw_frame(s, r)
	_draw_glass(s)
	if stand == "wood_base":
		_draw_base(s, r, floor_y)
	if stand == "easel":
		_draw_easel(s, r, floor_y, false)
	# Hooks, chain, beads.
	if chain_used:
		_draw_chain(s, path)
	if chain_used:
		for i in model.hooks.size():
			_draw_hook(s, i)


func _draw_shadow(s: Control, r: Rect2) -> void:
	_fill_poly(s, _screen_poly(Hardware.outer_outline(model, _pw(), _ph()), Vector2(10, 12)), Color(0, 0, 0, 0.3))


func _draw_frame(s: Control, r: Rect2) -> void:
	var fr := Hardware.find("frames", str(model.frame))
	var fw := float(fr.get("width_in", 0.0))
	var tl := _to_screen(Vector2(r.position.x, r.end.y))
	var br := _to_screen(Vector2(r.end.x, r.position.y))
	if fw <= 0.0:
		return
	var col := Color.from_string(str(fr.color), Color.GRAY)
	if not (model.get("_outline", PackedVector2Array()) as PackedVector2Array).is_empty():
		# shaped panel: the frame follows the real outline
		var outer := _screen_poly(Hardware.outer_outline(model, _pw(), _ph()))
		var t2 := fw * _sc
		_fill_poly(s, outer, INK)
		var mid := Geometry2D.offset_polygon(outer, -1.5, Geometry2D.JOIN_MITER)
		if not mid.is_empty():
			_fill_poly(s, mid[0], col)
		var inner := Geometry2D.offset_polygon(outer, -t2, Geometry2D.JOIN_MITER)
		if not inner.is_empty():
			_fill_poly(s, inner[0], INK)
		s.draw_polyline(_closed(outer), col.lightened(0.35), 2.0, true)
		return
	var rect := Rect2(tl, br - tl)
	var t := fw * _sc
	s.draw_rect(rect, INK)
	s.draw_rect(rect.grow(-1.5), col)
	s.draw_rect(rect.grow(-t), INK)
	# Bevel: light top/left, dark bottom/right.
	s.draw_line(tl + Vector2(2, 2), Vector2(br.x - 2, tl.y + 2), col.lightened(0.45), 2.0)
	s.draw_line(tl + Vector2(2, 2), Vector2(tl.x + 2, br.y - 2), col.lightened(0.3), 2.0)
	s.draw_line(Vector2(tl.x + 2, br.y - 2), br - Vector2(2, 2), col.darkened(0.45), 2.0)
	s.draw_line(Vector2(br.x - 2, tl.y + 2), br - Vector2(2, 2), col.darkened(0.35), 2.0)
	if model.frame == "wood":
		for i in 5:
			var y := tl.y + t * 0.2 + t * 0.15 * i
			s.draw_line(Vector2(tl.x + 3, y), Vector2(br.x - 3, y), col.darkened(0.2), 1.0)
	if model.frame == "lead" or model.frame == "zinc":
		var inner := Rect2(tl + Vector2(t * 0.3, t * 0.3), (br - tl) - Vector2(t * 0.6, t * 0.6))
		s.draw_rect(inner, col.lightened(0.15), false, 1.0)


func _draw_glass(s: Control) -> void:
	var w := _pw()
	var h := _ph()
	var tl := _to_screen(Vector2(0, h))
	var br := _to_screen(Vector2(w, 0))
	var edge := _screen_poly(_panel_poly())
	_fill_poly(s, edge, Color("dfe9f2"))
	var res := GlassAssign.resolve(canvas.pieces, canvas.project.glass_assignments)
	for i in canvas.pieces.size():
		var poly: PackedVector2Array = canvas.pieces[i].poly
		var pts := PackedVector2Array()
		for p in poly:
			pts.append(_to_screen(p))
		var col := Color(0.82, 0.9, 0.95, 0.55)
		if res.has(i):
			var g: Dictionary = canvas.glass_info(str(res[i].glass_id))
			if not g.is_empty():
				col = Color.from_string(str(g.get("color", "#888888")), Color.GRAY)
				col.a = 0.5 if str(g.get("opacity", "")) == "clear" else 0.82
		var tris := Geometry2D.triangulate_polygon(pts)
		for k in range(0, tris.size(), 3):
			s.draw_colored_polygon(PackedVector2Array([pts[tris[k]], pts[tris[k + 1]], pts[tris[k + 2]]]), col)
		# Cel highlight: a lighter sliver along the top-left of each piece.
		var cen := Vector2.ZERO
		for p in pts:
			cen += p
		cen /= maxf(1.0, pts.size())
		var inner := PackedVector2Array()
		for p in pts:
			inner.append(p.lerp(cen, 0.12) + Vector2(2, 2))
		s.draw_polyline(inner, Color(1, 1, 1, 0.12), 2.0)
	if canvas.pieces.is_empty():
		s.draw_line(tl + Vector2(10, (br.y - tl.y) * 0.5), tl + Vector2((br.x - tl.x) * 0.5, 10), Color(1, 1, 1, 0.5), 3.0)
	# Lead lines last.
	var lw := clampf(_sc * 0.1, 2.0, 7.0)
	for pc in canvas.pieces:
		var pp := PackedVector2Array()
		for p in pc.poly:
			pp.append(_to_screen(p))
		if pp.size() > 1:
			pp.append(pp[0])
			s.draw_polyline(pp, Color("23262d"), lw + 1.5, true)
			s.draw_polyline(pp, Color("7c8493"), lw * 0.35, true)
	s.draw_polyline(_closed(edge), Color("23262d"), lw + 1.0, true)


func _draw_easel(s: Control, r: Rect2, floor_y: float, behind: bool) -> void:
	var wood := Color("8a5a34")
	var l := _to_screen(Vector2(r.position.x + r.size.x * 0.1, r.position.y))
	var rr := _to_screen(Vector2(r.end.x - r.size.x * 0.1, r.position.y))
	var fl := _to_screen(Vector2(r.position.x - 0.8, floor_y))
	var fr := _to_screen(Vector2(r.end.x + 0.8, floor_y))
	if behind:
		# Rear strut seen between the panel and the floor.
		var top := _to_screen(Vector2(r.get_center().x, r.position.y + r.size.y * 0.25))
		var foot := _to_screen(Vector2(r.get_center().x, floor_y))
		s.draw_line(top, foot, INK, 9.0)
		s.draw_line(top, foot, wood.darkened(0.2), 6.0)
		return
	s.draw_line(l, fl, INK, 9.0)
	s.draw_line(l, fl, wood, 6.0)
	s.draw_line(rr, fr, INK, 9.0)
	s.draw_line(rr, fr, wood, 6.0)
	var ty := _to_screen(Vector2(0, r.position.y)).y
	var ledge := Rect2(Vector2(l.x - 14, ty - 2), Vector2(rr.x - l.x + 28, 12))
	s.draw_rect(ledge, INK)
	s.draw_rect(ledge.grow(-2), wood.lightened(0.1))
	s.draw_line(ledge.position + Vector2(3, 3), Vector2(ledge.end.x - 3, ledge.position.y + 3), wood.lightened(0.4), 1.5)


func _draw_base(s: Control, r: Rect2, floor_y: float) -> void:
	var wood := Color("8a5a34")
	var tl := _to_screen(Vector2(r.position.x - 0.8, r.position.y + 0.7))
	var br := _to_screen(Vector2(r.end.x + 0.8, floor_y))
	var rect := Rect2(tl, br - tl)
	s.draw_rect(rect, INK)
	s.draw_rect(rect.grow(-2), wood)
	for i in 4:
		var y := rect.position.y + rect.size.y * (0.25 + 0.17 * i)
		s.draw_line(Vector2(rect.position.x + 4, y), Vector2(rect.end.x - 4, y + 2), wood.darkened(0.25), 1.5)
	s.draw_line(rect.position + Vector2(3, 3), Vector2(rect.end.x - 3, rect.position.y + 3), wood.lightened(0.45), 2.0)
	# Groove lip the panel sits in.
	s.draw_line(Vector2(rect.position.x + 6, rect.position.y + 8), Vector2(rect.end.x - 6, rect.position.y + 8), INK, 2.0)


func _hook_normal(p: Vector2) -> Vector2:
	## Outward direction (inches, Y up) from the outline at p.
	return Hardware.outward_normal(p, model, _pw(), _ph())


func _draw_hook(s: Control, i: int) -> void:
	var hk: Dictionary = model.hooks[i]
	var mc := _material_colors()
	var base: Color = mc.base
	var type := str(hk.type)
	if type == "zinc_corner":
		base = Color("9aa3ad")
	elif type == "brass_hook":
		base = Color("d9a73a")
	var n := _hook_normal(hk.pos)
	var ns := Vector2(n.x, -n.y)
	var p := _to_screen(hk.pos)
	var rad := maxf(4.0, float(hk.size) * _sc * 0.5)
	var ctr := p + ns * rad * 0.6
	var wire := maxf(2.0, rad * 0.35)
	match type:
		"zinc_corner":
			var tab := PackedVector2Array([p + ns.orthogonal() * rad * 0.9, p - ns.orthogonal() * rad * 0.9, p + ns * rad * 1.8])
			s.draw_colored_polygon(tab, base)
			s.draw_polyline(PackedVector2Array([tab[0], tab[1], tab[2], tab[0]]), INK, 2.0)
			s.draw_circle(p + ns * rad * 0.8, rad * 0.35, INK)
		"brass_hook":
			s.draw_arc(ctr + ns * rad * 0.3, rad * 0.8, 0.0, TAU * 0.78, 24, INK, wire + 3.0)
			s.draw_arc(ctr + ns * rad * 0.3, rad * 0.8, 0.0, TAU * 0.78, 24, base, wire)
			s.draw_line(p, ctr, INK, wire + 3.0)
			s.draw_line(p, ctr, base, wire)
		"jump_ring":
			s.draw_arc(ctr, rad, 0.3, TAU - 0.3, 24, INK, wire + 3.0)
			s.draw_arc(ctr, rad, 0.3, TAU - 0.3, 24, base.lerp(Color.WHITE, 0.25), wire)
		_:
			s.draw_arc(ctr, rad, 0.0, TAU, 24, INK, wire + 3.0)
			s.draw_arc(ctr, rad, 0.0, TAU, 24, base, wire)
			s.draw_arc(ctr, rad, PI * 1.1, PI * 1.6, 8, mc.light, maxf(1.0, wire * 0.4))
			s.draw_circle(p, wire * 0.9, base.darkened(0.3))  # solder blob
	if i == selected:
		s.draw_arc(ctr, rad + 7.0, 0.0, TAU, 28, Color("f2b84b"), 2.0)


func _draw_chain(s: Control, path: Dictionary) -> void:
	var c: Dictionary = model.chain
	var mc := _material_colors()
	var st := str(c.style)
	var size_px := maxf(5.0, float(c.link_size_in) * _sc)
	var thick := maxf(1.5, float(c.link_thickness_in) * _sc)
	var ratio := float(Hardware.find("chains", st).get("link_ratio", 0.62))
	# Nail or suction cup behind the links.
	if path.has_apex:
		_draw_nail(s, _to_screen(path.apex))
	var pts: Array = path.points
	# Back to front: draw odd (edge-on) links first so face links overlap them.
	for pass_i in 2:
		for e in pts:
			var idx: int = e.index
			var face := _is_face(st, idx)
			if (pass_i == 0) == face:
				continue
			_draw_link(s, _to_screen(e.pos), -float(e.angle), idx, st, size_px, thick, ratio, mc, face)
	var b: Dictionary = c.beads
	if b.on:
		var every := maxi(1, int(b.every_n_links))
		for e in pts:
			if (int(e.index) + 1) % every == 0:
				_draw_bead(s, _to_screen(e.pos), str(b.style), float(b.size_in) * _sc,
					Color.from_string(str(b.color), Color.CORNFLOWER_BLUE), -float(e.angle))


func _is_face(style: String, idx: int) -> bool:
	if style == "curb" or style == "ball":
		return true
	if style == "figaro":
		return idx % 4 == 3 or idx % 2 == 0
	return idx % 2 == 0


func _draw_nail(s: Control, p: Vector2) -> void:
	if model.stand == "suction_hook":
		s.draw_circle(p + Vector2(0, -10), 20.0, Color(0.8, 0.9, 1.0, 0.35))
		s.draw_arc(p + Vector2(0, -10), 20.0, 0, TAU, 28, INK, 2.0)
		s.draw_arc(p + Vector2(-4, -14), 11.0, PI * 1.05, PI * 1.55, 8, Color(1, 1, 1, 0.8), 2.0)
		s.draw_circle(p, 5.0, Color("8f94a3"))
		s.draw_arc(p, 5.0, 0, TAU, 12, INK, 2.0)
	else:
		s.draw_circle(p + Vector2(3, 4), 7.0, Color(0, 0, 0, 0.35))
		s.draw_circle(p, 7.0, INK)
		s.draw_circle(p, 5.5, Color("b6bcc8"))
		s.draw_circle(p + Vector2(-2, -2), 2.0, Color.WHITE)


## One link at p, rotated by ang (screen radians). face = ring seen face-on, else edge-on.
func _draw_link(s: Control, p: Vector2, ang: float, idx: int, style: String, size_px: float,
		thick: float, ratio: float, mc: Dictionary, face: bool) -> void:
	var base: Color = mc.base
	var dark: Color = mc.dark
	var light: Color = mc.light
	var ol := 2.0
	s.draw_set_transform(p, ang, Vector2.ONE)
	if style == "ball":
		var r := size_px * 0.5
		s.draw_line(Vector2(-size_px, 0), Vector2(size_px, 0), INK, maxf(2.0, thick * 0.6) + 2.0)
		s.draw_circle(Vector2.ZERO, r + 1.5, INK)
		s.draw_circle(Vector2.ZERO, r, dark)
		s.draw_circle(Vector2(-r * 0.12, -r * 0.12), r * 0.82, base)
		s.draw_circle(Vector2(-r * 0.35, -r * 0.38), r * 0.3, light)
	else:
		var len_px := size_px
		var wid := size_px * ratio
		var tilt := 0.0
		if style == "figaro" and idx % 4 == 3:
			len_px = size_px * 1.9
			wid = size_px * 0.7
		elif style == "figaro" or style == "rolo":
			wid = len_px * 0.85
		if style == "curb":
			tilt = 0.45 if idx % 2 == 0 else -0.45
			wid = size_px * 0.7
			s.draw_set_transform(p, ang + tilt, Vector2.ONE)
		var th := thick * (1.3 if style == "curb" else 1.0)
		if face:
			var ring := _stadium(len_px, wid)
			s.draw_polyline(ring, INK, th + ol * 2.0, true)
			s.draw_polyline(ring, dark, th + 1.0, true)
			s.draw_polyline(ring, base, th * 0.75, true)
			# Metallic highlight along the upper half.
			var hi := PackedVector2Array()
			for q in ring:
				if q.y < -wid * 0.12:
					hi.append(q + Vector2(0, th * 0.12))
			if hi.size() > 1:
				s.draw_polyline(hi, light, maxf(1.0, th * 0.28))
		else:
			var half := len_px * 0.5 - th * 0.3
			s.draw_line(Vector2(-half, 0), Vector2(half, 0), INK, th * 1.6 + ol * 2.0)
			s.draw_circle(Vector2(-half, 0), th * 0.8 + ol, INK)
			s.draw_circle(Vector2(half, 0), th * 0.8 + ol, INK)
			s.draw_line(Vector2(-half, 0), Vector2(half, 0), base, th * 1.6)
			s.draw_line(Vector2(-half, -th * 0.35), Vector2(half, -th * 0.35), light, maxf(1.0, th * 0.4))
	s.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _stadium(len_px: float, wid: float) -> PackedVector2Array:
	var r := wid * 0.5
	var half := maxf(0.0, len_px * 0.5 - r)
	var out := PackedVector2Array()
	for k in 11:
		var a := -PI / 2.0 + PI * float(k) / 10.0
		out.append(Vector2(half + cos(a) * r, sin(a) * r))
	for k in 11:
		var a := PI / 2.0 + PI * float(k) / 10.0
		out.append(Vector2(-half + cos(a) * r, sin(a) * r))
	out.append(out[0])
	return out


func _draw_bead(s: Control, p: Vector2, style: String, size_px: float, col: Color, ang: float) -> void:
	var r := maxf(3.0, size_px * 0.5)
	var dark := col.darkened(0.45)
	var lite := col.lightened(0.5)
	match style:
		"faceted":
			var oct := PackedVector2Array()
			for k in 8:
				oct.append(p + Vector2.from_angle(TAU * k / 8.0 + PI / 8.0) * r)
			for k in 8:
				var tri := PackedVector2Array([p, oct[k], oct[(k + 1) % 8]])
				var tone := col.lightened(0.35) if k in [4, 5] else (col.darkened(0.35) if k in [0, 1] else col)
				s.draw_colored_polygon(tri, tone)
				s.draw_line(p, oct[k], dark, 1.0)
			oct.append(oct[0])
			s.draw_polyline(oct, INK, 2.0)
			s.draw_circle(p + Vector2(-r * 0.35, -r * 0.4), r * 0.14, Color.WHITE)
		"seed":
			s.draw_set_transform(p, ang, Vector2.ONE)
			var rr := r * 0.75
			s.draw_circle(Vector2.ZERO, rr + 1.5, INK)
			s.draw_set_transform(p, ang, Vector2(1.5, 1.0))
			s.draw_circle(Vector2.ZERO, rr + 1.0, INK)
			s.draw_circle(Vector2.ZERO, rr, dark)
			s.draw_circle(Vector2(0, -rr * 0.12), rr * 0.82, col)
			s.draw_set_transform(p, ang, Vector2.ONE)
			s.draw_circle(Vector2(-rr * 0.3, -rr * 0.4), rr * 0.2, Color.WHITE)
			s.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		"drop":
			var c0 := p + Vector2(0, r * 1.15)
			var tear := PackedVector2Array([c0 + Vector2(0, r * 1.7)])
			for k in range(1, 24):
				var a := PI * 0.5 + TAU * float(k) / 24.0
				tear.append(c0 + Vector2(cos(a), sin(a)) * r)
			var tri := Geometry2D.triangulate_polygon(tear)
			for k in range(0, tri.size(), 3):
				s.draw_colored_polygon(PackedVector2Array([tear[tri[k]], tear[tri[k + 1]], tear[tri[k + 2]]]), col)
			tear.append(tear[0])
			s.draw_polyline(tear, INK, 2.0)
			s.draw_circle(c0 + Vector2(-r * 0.3, -r * 0.2), r * 0.22, Color(1, 1, 1, 0.9))
			s.draw_arc(c0, r * 0.75, 0.2, 1.5, 8, dark, 2.0)
		_:
			s.draw_circle(p, r + 1.5, INK)
			s.draw_circle(p, r, dark)
			s.draw_circle(p + Vector2(-r * 0.1, -r * 0.1), r * 0.85, col)
			s.draw_circle(p + Vector2(-r * 0.12, -r * 0.14), r * 0.55, col.lerp(lite, 0.25))
			s.draw_circle(p + Vector2(-r * 0.38, -r * 0.42), r * 0.2, Color.WHITE)
			s.draw_arc(p, r * 0.8, 0.2, 1.2, 8, lite.lerp(col, 0.5), maxf(1.0, r * 0.12))
