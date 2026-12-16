class_name InfoPanel
extends VBoxContainer
## Side-panel info cards: Properties (editable selected shape), Panel stats, Bench placeholder.
## Uses only theme defaults and the DimLabel type variation so it follows live themes.

const STEP := 0.0625
const SOLDER_FT2_PER_LB := 9.0

var canvas: DesignCanvas
## Property spin boxes of the current single selection, keyed "x1","y1","x2","y2","x","y","w","h","cx","cy","r","start","sweep".
var fields: Dictionary = {}

var _props_body: VBoxContainer
var _stats_body: VBoxContainer
var _sig := ""
var _sel_hash := 0
var _dirty := false
var _timer := 0.0
## Glass sheets in the library (set by the host; -1 hides the row).
var library_count := -1


func setup(c: DesignCanvas) -> void:
	canvas = c
	build_cards()
	for sig in [c.shapes_changed, c.status_changed, c.layer_list_changed, c.layers_changed]:
		sig.connect(_mark_dirty)
	refresh()


func _mark_dirty(_a: Variant = null) -> void:
	_dirty = true


func _process(delta: float) -> void:
	if canvas == null:
		return
	_timer += delta
	if _timer < 0.15:
		return
	_timer = 0.0
	var h := hash(canvas.selection)
	if h != _sel_hash or _dirty:
		refresh()


# ---------------------------------------------------------------- layout

## Builds the cards once. Safe to call early so a host can insert its own cards with add_card().
func build_cards() -> void:
	if _props_body != null:
		return
	add_theme_constant_override("separation", 8)
	_props_body = _card("Properties")
	_stats_body = _card("Panel stats")
	var bench := _card("Bench")
	var skill_row := HBoxContainer.new()
	bench.add_child(skill_row)
	skill_row.add_child(_dim("Skill —"))
	var bar := ProgressBar.new()
	bar.value = 0
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(80, 14)
	bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	skill_row.add_child(bar)
	bench.add_child(_dim("Pets (TBD)"))
	var slots := HBoxContainer.new()
	bench.add_child(slots)
	for i in 3:
		var slot := PanelContainer.new()
		slot.custom_minimum_size = Vector2(32, 32)
		slots.add_child(slot)
	var note := _dim("Cut warnings, skill checks and bench pets will live here.")
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	bench.add_child(note)


## Adds a collapsible card (same look as the built-in ones) at child index `at` (-1 = end).
func add_card(title: String, at := -1) -> VBoxContainer:
	var body := _card(title)
	if at >= 0:
		move_child(body.get_parent().get_parent(), at)
	return body


func _card(title: String) -> VBoxContainer:
	var card := PanelContainer.new()
	card.theme_type_variation = "Card"
	add_child(card)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	card.add_child(box)
	var head := Button.new()
	head.theme_type_variation = "CardHeader"
	head.flat = true
	head.focus_mode = Control.FOCUS_NONE
	head.alignment = HORIZONTAL_ALIGNMENT_LEFT
	head.text = "▾ " + title
	head.tooltip_text = "Click to collapse or expand"
	box.add_child(head)
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 4)
	box.add_child(body)
	head.pressed.connect(func() -> void:
		body.visible = not body.visible
		head.text = ("▾ " if body.visible else "▸ ") + title)
	return body


func _dim(t: String) -> Label:
	var l := Label.new()
	l.theme_type_variation = "DimLabel"
	l.text = t
	return l


func _clear(body: Control) -> void:
	for ch in body.get_children():
		body.remove_child(ch)
		ch.queue_free()


# ---------------------------------------------------------------- refresh

func refresh() -> void:
	if canvas == null or _props_body == null:
		return
	_dirty = false
	_sel_hash = hash(canvas.selection)
	_refresh_props()
	_refresh_stats()


func _refresh_props() -> void:
	var sel := canvas.selection
	var shapes := canvas.project.shapes
	var valid: Array[int] = []
	for i in sel:
		if i >= 0 and i < shapes.size():
			valid.append(i)
	if valid.size() == 1:
		var s: Dictionary = shapes[valid[0]]
		var sig := "%d:%s" % [valid[0], s.get("type", "")]
		if sig == _sig and not fields.is_empty():
			_load_fields(s)
			return
		_sig = sig
		_build_single(valid[0], s)
		return
	_sig = "m%d" % valid.size()
	fields.clear()
	_clear(_props_body)
	if valid.is_empty():
		_props_body.add_child(_dim("Nothing selected"))
		return
	var total := 0.0
	for i in valid:
		total += shape_length(shapes[i])
	_props_body.add_child(_label("%d shapes selected" % valid.size()))
	_props_body.add_child(_dim("Total length %s" % _fmt_len(total)))


func _label(t: String) -> Label:
	var l := Label.new()
	l.text = t
	return l


func _build_single(idx: int, s: Dictionary) -> void:
	fields.clear()
	_clear(_props_body)
	var layer_name: String = canvas.project.layers[canvas.project.layer_of(s)].name
	_props_body.add_child(_label("%s  -  %s" % [String(s.get("type", "?")).capitalize(), layer_name]))
	var grid := GridContainer.new()
	grid.columns = 4
	_props_body.add_child(grid)
	match s.get("type", ""):
		"line":
			_field(grid, "x1", "X1", idx)
			_field(grid, "y1", "Y1", idx)
			_field(grid, "x2", "X2", idx)
			_field(grid, "y2", "Y2", idx)
		"box":
			_field(grid, "x", "X", idx)
			_field(grid, "y", "Y", idx)
			_field(grid, "w", "W", idx)
			_field(grid, "h", "H", idx)
		"circle":
			_field(grid, "cx", "CX", idx)
			_field(grid, "cy", "CY", idx)
			_field(grid, "r", "R", idx)
		"arc":
			_field(grid, "cx", "CX", idx)
			_field(grid, "cy", "CY", idx)
			_field(grid, "r", "R", idx)
			_field(grid, "start", "Start°", idx)
			_field(grid, "sweep", "Sweep°", idx)
	_props_body.add_child(_dim("Length"))
	var ro := _dim("")
	ro.name = "RO"
	_props_body.add_child(ro)
	_load_fields(s)


func _field(grid: GridContainer, key: String, title: String, idx: int) -> void:
	grid.add_child(_dim(title))
	var sb := SpinBox.new()
	sb.step = 0.0001
	sb.custom_arrow_step = STEP
	sb.allow_greater = true
	sb.allow_lesser = true
	sb.min_value = -100000.0
	sb.max_value = 100000.0
	sb.select_all_on_focus = true
	sb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_child(sb)
	fields[key] = sb
	sb.value_changed.connect(func(_v: float) -> void: _edited(idx, key))


func _values(s: Dictionary) -> Dictionary:
	match s.get("type", ""):
		"line":
			return {"x1": s.a.x, "y1": s.a.y, "x2": s.b.x, "y2": s.b.y}
		"box":
			return {"x": s.a.x, "y": s.a.y, "w": s.b.x - s.a.x, "h": s.b.y - s.a.y}
		"circle":
			return {"cx": s.center.x, "cy": s.center.y, "r": s.radius}
		"arc":
			return {"cx": s.center.x, "cy": s.center.y, "r": s.radius,
				"start": rad_to_deg(s.start), "sweep": rad_to_deg(s.sweep)}
	return {}


func _load_fields(s: Dictionary) -> void:
	var v := _values(s)
	for k in v:
		if fields.has(k):
			(fields[k] as SpinBox).set_value_no_signal(v[k])
	var ro := _props_body.get_node_or_null("RO") as Label
	if ro:
		var t := _fmt_len(shape_length(s))
		if s.get("type", "") == "line":
			var d: Vector2 = s.b - s.a
			t += "   Angle %.2f°" % fposmod(rad_to_deg(atan2(d.y, d.x)), 360.0)
		ro.text = t


func _edited(idx: int, key := "") -> void:
	var shapes := canvas.project.shapes
	if idx >= shapes.size():
		return
	var old: Dictionary = shapes[idx]
	var cur := _values(old)
	if key != "" and fields.has(key):
		cur[key] = (fields[key] as SpinBox).value
	else:
		for k in fields:
			cur[k] = (fields[k] as SpinBox).value
	var f := func(k: String) -> float: return float(cur[k])
	var n := old.duplicate()
	match old.get("type", ""):
		"line":
			n.a = Vector2(f.call("x1"), f.call("y1"))
			n.b = Vector2(f.call("x2"), f.call("y2"))
		"box":
			n.a = Vector2(f.call("x"), f.call("y"))
			n.b = n.a + Vector2(f.call("w"), f.call("h"))
		"circle":
			n.center = Vector2(f.call("cx"), f.call("cy"))
			n.radius = maxf(f.call("r"), 0.0)
		"arc":
			n.center = Vector2(f.call("cx"), f.call("cy"))
			n.radius = maxf(f.call("r"), 0.0)
			if key == "start" or key == "sweep" or key == "":
				n.start = deg_to_rad(f.call("start"))
				n.sweep = deg_to_rad(f.call("sweep"))
		_:
			return
	canvas._push_undo()
	shapes[idx] = n
	canvas.shapes_changed.emit()
	canvas.queue_redraw()


func _refresh_stats() -> void:
	_clear(_stats_body)
	var p := canvas.project
	var area := 0.0
	var foil := 0.0
	for pc in canvas.pieces:
		area += float(pc.area)
		foil += _perimeter(pc.poly)
		for h in pc.get("holes", []):
			foil += _perimeter(h)
	var cut := 0.0
	for s in p.cut_shapes():
		cut += shape_length(s)
	var rows := [
		["Shapes", str(p.shapes.size())],
		["Pieces", str(canvas.pieces.size())],
		["Panel", "%s x %s in" % [_n(p.width_in), _n(p.height_in)]],
		["Glass area", "%.1f in²  (%.2f ft²)" % [area, area / 144.0]],
		["Cut length", _fmt_len(cut)],
		["Foil (%s)" % p.foil, _fmt_len(foil)],
		["Foil +10%", _fmt_len(foil * 1.1)],
		["Solder (rough)", "%.2f lb" % (p.width_in * p.height_in / 144.0 / SOLDER_FT2_PER_LB)],
	]
	if library_count >= 0:
		rows.append(["Glass library", "%d sheets" % library_count])
	var grid := GridContainer.new()
	grid.columns = 2
	_stats_body.add_child(grid)
	for r in rows:
		grid.add_child(_dim(r[0]))
		var v := _label(r[1])
		v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		v.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		grid.add_child(v)
	_stats_body.add_child(_dim("Foil, waste and solder are estimates."))


# ---------------------------------------------------------------- math

static func shape_length(s: Dictionary) -> float:
	match s.get("type", ""):
		"line":
			return (s.a as Vector2).distance_to(s.b)
		"box":
			return 2.0 * (absf(s.b.x - s.a.x) + absf(s.b.y - s.a.y))
		"circle":
			return TAU * float(s.radius)
		"arc":
			return float(s.radius) * absf(float(s.sweep))
	return 0.0


static func _perimeter(poly: PackedVector2Array) -> float:
	var n := poly.size()
	var t := 0.0
	for i in n:
		t += poly[i].distance_to(poly[(i + 1) % n])
	return t


static func _n(v: float) -> String:
	return String.num(v, 3)


static func _fmt_len(inches: float) -> String:
	return "%.1f in  (%.2f ft)" % [inches, inches / 12.0]
