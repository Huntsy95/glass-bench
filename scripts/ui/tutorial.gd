class_name Tutorial
extends Control
## First-run tour: coach-mark cards that walk a new player through one simple panel
## (Three Peaks) from Design to Finish. Text lives in data/tutorial.json.
## Each step: a card (title, a short body, progress dots, Back / Next / Skip tutorial) and an
## optional target that gets a spotlight: everything else is dimmed and blurred
## (spotlight_backdrop.gdshader, the F1 overlay's blur with holes), clicks outside the holes are
## held, and a leader line runs from the card to the target. A step's "clear" specs stay sharp and
## clickable too, and so do the canvas on a tool step and the active tool's button on a drawing
## step. The card slides and fades in, the spotlight morphs from one target to the next.
## Juice.reduce_motion makes every change instant.
## Keys: Enter or Space = Next (not while the canvas or command line wants them). Esc never ends
## the tour (it is left to the canvas); only Skip tutorial does, after a quick confirm.
## Settings (section "ui" of user://settings.cfg): tutorial_done ("true" once finished or skipped).
## Mount: var t := Tutorial.create(main); main.add_child(t); t.start()  (or t.offer() on first run)
##
## Target specs (first one that resolves to a visible control wins; "a+b" is the union of a and b):
## mode_pill, step_bar, step:N, tool:ID, canvas, picker, pattern_export, layout_view, cut_start,
## cut_card, tour_button, a node path from the host, or any id in `resolvers` (id -> Callable).
## Waits: tool:ID, pieces:N, step:N, glass_all, placed_any, cut_any, artisan. "auto" advances when met.

signal finished(skipped: bool)

const DATA_PATH := "res://data/tutorial.json"
const SETTINGS_PATH := "user://settings.cfg"
const SHADER := "res://scripts/ui/spotlight_backdrop.gdshader"
const CARD_W := 340.0
const MARGIN := 16.0
const GAP := 34.0  ## card to target distance (room for the leader)
const PAD := 6.0  ## spotlight padding around the target
const T_CARD := 0.18
const T_MORPH := 0.22
const T_FADE := 0.16
const SKIP_NOTE := "Tutorial skipped. Restart it from the ? menu or Settings > Help."
const Z := 100  ## above the header's z-indexed bits (the step tab underline is z 5)
const IDLE_TOOLS := ["select", "pointer", "cutter", "glass", ""]

static var _data := {}

var host: Node
var steps: Array = []
var index := -1
var active := false
var offering := false  ## showing the first-run "Start tour / Skip" card
var paused := false  ## a full-window minigame or the F1 overlay is up: the tour steps aside
var resolvers := {}
var hole := Rect2()  ## current (animated) spotlight rect, global
var target := Rect2()  ## where the spotlight is heading
var leader := PackedVector2Array()  ## [card end, target end] when drawn
var extras: Array[Rect2] = []  ## extra clear cut-outs this step (global, padded)
var _avoid: Array[Rect2] = []  ## what the card should keep off: the cut-outs (the paper, for the canvas)
var confirming := false  ## the "Skip tutorial?" confirm row is showing
var amount := 0.0  ## backdrop blur / dim 0..1

var backdrop: ColorRect
var blocker: _Blocker
var ink: _Ink
var card: PanelContainer
var toast: Label
var _count: Label
var _dots: _Dots
var _title: Label
var _body: Label
var _wait: Label
var _action: Button
var _gloss: Button
var _back: Button
var _next: Button
var _skip: Button
var _row: HBoxContainer
var _confirm_row: HBoxContainer
var _confirm_yes: Button
var _confirm_no: Button
var _hole_from := Rect2()
var _morph := 1.0
var _slide := Vector2.ZERO
var _card_a := 1.0
var _tw: Tween
var _amount_tw: Tween
var _toast_tw: Tween
var _met := false
var _auto_t := -1.0
var _glossary: PopupPanel


static func load_data() -> Dictionary:
	if _data.is_empty():
		var f := FileAccess.open(DATA_PATH, FileAccess.READ)
		if f != null:
			var d: Variant = JSON.parse_string(f.get_as_text())
			if d is Dictionary:
				_data = d
	return _data


static func step_list() -> Array:
	return load_data().get("steps", [])


static func glossary() -> Array:
	return load_data().get("glossary", [])


static func is_done() -> bool:
	var cf := ConfigFile.new()
	return cf.load(SETTINGS_PATH) == OK and str(cf.get_value("ui", "tutorial_done", "false")) == "true"


static func set_done(on: bool) -> void:
	var cf := ConfigFile.new()
	cf.load(SETTINGS_PATH)
	cf.set_value("ui", "tutorial_done", "true" if on else "false")
	cf.save(SETTINGS_PATH)


static func reduce_motion() -> bool:
	return Juice.reduce_motion


static func create(p_host: Node) -> Tutorial:
	var t := Tutorial.new()
	t.host = p_host
	return t


func _init() -> void:
	name = "Tutorial"
	z_index = Z
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	steps = step_list()
	_build()
	_show_layers(false)


# ---------- construction ----------

func _build() -> void:
	backdrop = ColorRect.new()
	backdrop.name = "Spotlight"
	backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if ResourceLoader.exists(SHADER):
		var mat := ShaderMaterial.new()
		mat.shader = load(SHADER)
		backdrop.material = mat
		backdrop.color = Color.WHITE
	else:
		backdrop.color = Color(0, 0, 0, 0)
	add_child(backdrop)
	blocker = _Blocker.new()
	blocker.tut = self
	blocker.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(blocker)
	ink = _Ink.new()
	ink.tut = self
	ink.set_anchors_preset(Control.PRESET_FULL_RECT)
	ink.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(ink)

	card = PanelContainer.new()
	card.name = "TutorialCard"
	card.theme_type_variation = "Card"
	card.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(card)
	var m := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		m.add_theme_constant_override("margin_" + side, 8)
	card.add_child(m)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	v.custom_minimum_size.x = CARD_W - 28
	m.add_child(v)
	var top := HBoxContainer.new()
	v.add_child(top)
	_count = Label.new()
	_count.theme_type_variation = "DimLabel"
	_count.add_theme_font_size_override("font_size", 12)
	_count.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(_count)
	_dots = _Dots.new()
	_dots.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	top.add_child(_dots)
	_title = Label.new()
	_title.add_theme_font_size_override("font_size", 19)
	_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(_title)
	_body = Label.new()
	_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_body.custom_minimum_size.x = CARD_W - 28
	v.add_child(_body)
	_wait = Label.new()
	_wait.theme_type_variation = "DimLabel"
	_wait.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(_wait)
	var extra := HBoxContainer.new()
	extra.add_theme_constant_override("separation", 6)
	v.add_child(extra)
	_action = _button("", "SmallButton")
	_action.pressed.connect(_on_action)
	extra.add_child(_action)
	_gloss = _button("Glass terms", "SmallButton")
	_gloss.tooltip_text = "What's came? What's flux? A quick glossary"
	_gloss.pressed.connect(open_glossary)
	extra.add_child(_gloss)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	v.add_child(row)
	_row = row
	_skip = _button("Skip tutorial", "SmallButton")
	_skip.flat = true
	_skip.pressed.connect(_on_skip_pressed)
	row.add_child(_skip)
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(sp)
	_back = _button("Back", "")
	_back.pressed.connect(back)
	row.add_child(_back)
	_next = _button("Next", "")
	_next.custom_minimum_size.x = 84
	_next.icon = enter_icon()
	_next.icon_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_next.add_theme_constant_override("h_separation", 6)
	_next.tooltip_text = "Next (Enter or Space)"
	_next.pressed.connect(_on_next_pressed)
	row.add_child(_next)

	_confirm_row = HBoxContainer.new()
	_confirm_row.name = "SkipConfirm"
	_confirm_row.add_theme_constant_override("separation", 6)
	_confirm_row.visible = false
	v.add_child(_confirm_row)
	var q := Label.new()
	q.text = "Skip tutorial?"
	q.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_confirm_row.add_child(q)
	_confirm_no = _button("Keep going", "")
	_confirm_no.pressed.connect(cancel_skip)
	_confirm_row.add_child(_confirm_no)
	_confirm_yes = _button("Skip", "")
	_confirm_yes.pressed.connect(skip)
	_confirm_row.add_child(_confirm_yes)

	toast = Label.new()
	toast.name = "TutorialToast"
	toast.theme_type_variation = "DimLabel"
	toast.mouse_filter = Control.MOUSE_FILTER_IGNORE
	toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	toast.visible = false
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.06, 0.07, 0.09, 0.92)
	sb.set_corner_radius_all(6)
	sb.content_margin_left = 14
	sb.content_margin_right = 14
	sb.content_margin_top = 8
	sb.content_margin_bottom = 8
	toast.add_theme_stylebox_override("normal", sb)
	toast.add_theme_color_override("font_color", Color(0.95, 0.96, 0.98))
	add_child(toast)


func _button(text: String, variation: String) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	if variation != "":
		b.theme_type_variation = variation
	return b


## A small pixel Enter-arrow (the ↵ glyph) for the Next button: Space Grotesk has no arrow.
static func enter_icon() -> ImageTexture:
	var img := Image.create(12, 10, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var w := Color.WHITE
	for y in range(0, 6):
		img.set_pixel(10, y, w)
		img.set_pixel(11, y, w)
	for x in range(2, 12):
		img.set_pixel(x, 5, w)
		img.set_pixel(x, 6, w)
	for d in range(1, 4):
		img.set_pixel(1 + d, 5 - d, w)
		img.set_pixel(1 + d, 6 + d, w)
		img.set_pixel(2 + d, 5 - d, w)
		img.set_pixel(2 + d, 6 + d, w)
	img.set_pixel(1, 5, w)
	img.set_pixel(1, 6, w)
	return ImageTexture.create_from_image(img)


func _show_layers(on: bool) -> void:
	for n in [backdrop, blocker, ink, card]:
		n.visible = on


# ---------- flow ----------

## First-run card: Start tour / Skip, nothing spotlighted.
func offer() -> void:
	offering = true
	active = true
	paused = false
	index = -1
	_set_confirm(false)
	_open_layers()
	var o: Dictionary = load_data().get("offer", {})
	_count.text = "Welcome"
	_dots.count = 0
	_dots.update_minimum_size()
	_title.text = String(o.get("title", "New to the bench?"))
	_body.text = String(o.get("body", ""))
	_wait.visible = false
	_action.visible = false
	_gloss.visible = true
	_back.visible = false
	_skip.text = String(o.get("skip", "Skip"))
	_skip.flat = false
	_next.text = String(o.get("start", "Start tour"))
	_set_target(Rect2())
	_animate_card()


func start(at := 0) -> void:
	offering = false
	active = true
	paused = false
	_set_confirm(false)
	_open_layers()
	_skip.text = "Skip tutorial"
	_skip.flat = true
	_back.visible = true
	go_to(at)


func _open_layers() -> void:
	_show_layers(true)
	if amount < 1.0:
		_tween_amount(1.0, T_FADE)


func go_to(i: int) -> void:
	if steps.is_empty():
		return
	index = clampi(i, 0, steps.size() - 1)
	var s: Dictionary = steps[index]
	for a in s.get("enter", []):
		run_action(String(a))
	_fill_card(s)
	_met = wait_met(String(s.get("wait", "")))
	_auto_t = -1.0
	_sync_wait()
	_set_target(_resolve_rect(s.get("target", [])))
	_update_extras()
	_animate_card()


func next() -> void:
	if not active:
		return
	if offering:
		start(0)
		return
	if index >= steps.size() - 1:
		finish()
		return
	go_to(index + 1)


func back() -> void:
	if active and not offering and index > 0:
		go_to(index - 1)


## Skip (or decline the offer): the flag is set so the tour is not offered again.
func skip() -> void:
	if not active:
		return
	_close(true)
	show_toast(SKIP_NOTE)


func finish() -> void:
	if active:
		_close(false)


func _close(skipped: bool) -> void:
	active = false
	offering = false
	_set_confirm(false)
	set_done(true)
	blocker.hole = Rect2()
	blocker.extra = []
	extras = []
	if reduce_motion() or not is_inside_tree():
		_show_layers(false)
		_set_amount(0.0)
	else:
		if _tw:
			_tw.kill()
		_tw = create_tween().set_parallel(true)
		_tw.tween_property(card, "modulate:a", 0.0, T_FADE)
		_tw.tween_property(card, "scale", Vector2(0.96, 0.96), T_FADE)
		_tween_amount(0.0, T_FADE)
		_tw.chain().tween_callback(func() -> void:
			if not active:
				_show_layers(false)
				card.scale = Vector2.ONE)
	finished.emit(skipped)


func _on_next_pressed() -> void:
	next()


## The card's Skip button: the offer skips at once, a tour step asks first.
func _on_skip_pressed() -> void:
	if offering:
		skip()
	else:
		_set_confirm(true)


func cancel_skip() -> void:
	_set_confirm(false)


func _set_confirm(on: bool) -> void:
	confirming = on
	if _confirm_row == null:
		return
	_confirm_row.visible = on
	_row.visible = not on
	if is_inside_tree():
		_layout_card()


func _fill_card(s: Dictionary) -> void:
	var art := _host_mode() == "artisan"
	_count.text = "Step %d of %d" % [index + 1, steps.size()]
	_dots.count = steps.size()
	_dots.current = index
	_dots.update_minimum_size()
	_dots.queue_redraw()
	_title.text = String(s.get("title", ""))
	var body := String(s.get("body", ""))
	if String(s.get("id", "")) == "guide" and not _guide_available():
		body = String(s.get("body_no_guide", body))
	if bool(s.get("artisan", false)) and not art:
		body = String(s.get("body_designer", body))
	if art and s.has("body_artisan"):
		body = String(s["body_artisan"])
	_body.text = body
	var act: Dictionary = s.get("action", {})
	_action.visible = not act.is_empty() and String(act.get("hide_in", "")) != _host_mode()
	_action.text = String(act.get("text", ""))
	_gloss.visible = bool(s.get("glossary", false))
	_back.disabled = index == 0
	_next.text = "Done" if index == steps.size() - 1 else "Next"


func _sync_wait() -> void:
	var s: Dictionary = steps[index] if index >= 0 and index < steps.size() else {}
	var w := String(s.get("wait", ""))
	_wait.visible = w != ""
	if w == "":
		return
	var t := String(s.get("wait_text", ""))
	var prog := _wait_progress(w)
	_wait.text = ("✓ " if _met else "○ ") + t + prog
	_wait.add_theme_color_override("font_color", _accent() if _met else _dim())


func _on_action() -> void:
	if index < 0 or index >= steps.size():
		return
	var act: Dictionary = (steps[index] as Dictionary).get("action", {})
	if act.is_empty():
		return
	run_action(String(act.get("do", "")))
	go_to(index)


# ---------- host hooks ----------

func _host_mode() -> String:
	return String(host.get("mode")) if host != null and host.get("mode") != null else "designer"


func _guide_available() -> bool:
	return host != null and host.get("canvas") != null and host.canvas.has_method("set_trace_guide")


func run_action(a: String) -> void:
	if host == null or a == "":
		return
	var p := a.split(":", true, 1)
	var arg := p[1] if p.size() > 1 else ""
	match p[0]:
		"step":
			var n := int(arg)
			if n >= 4 and n != 8 and _host_mode() != "artisan":
				return
			if host.has_method("show_step") and int(host.get("step")) != n:
				host.show_step(n)
		"trace":
			if _guide_available():
				host.canvas.call("set_trace_guide", arg)
		"mode":
			if host.has_method("set_mode"):
				host.set_mode(arg)
		"tool":
			if host.has_method("_pick_tool"):
				host.call("_pick_tool", arg)


func wait_met(w: String) -> bool:
	if w == "" or host == null:
		return false
	var p := w.split(":", true, 1)
	var arg := p[1] if p.size() > 1 else ""
	var c: Node = host.get("canvas")
	match p[0]:
		"tool":
			return c != null and tool_matches(String(c.get("tool")), arg)
		"pieces":
			return c != null and (c.get("pieces") as Array).size() >= int(arg)
		"step":
			return int(host.get("step")) == int(arg)
		"glass_all":
			return c != null and _glassed(c) >= (c.get("pieces") as Array).size() and (c.get("pieces") as Array).size() > 0
		"placed_any":
			var lv: Node = host.get("layout_view")
			return lv != null and _placed(lv) > 0
		"cut_any":
			return not (host.get("cut_results") as Dictionary).is_empty() or host.get("cut_game") != null
		"artisan":
			return _host_mode() == "artisan"
	return false


## A tool id counts as `want` when it is that tool or one of its ribbon variants
## (polyline and line_al are Line tools, box_center is a Rectangle tool).
static func tool_matches(t: String, want: String) -> bool:
	return t == want or t.begins_with(want + "_") or (want == "line" and t == "polyline")


func _wait_progress(w: String) -> String:
	var c: Node = host.get("canvas") if host != null else null
	if c == null:
		return ""
	if w.begins_with("pieces:"):
		return "  (%d / %d)" % [mini((c.get("pieces") as Array).size(), int(w.get_slice(":", 1))), int(w.get_slice(":", 1))]
	if w == "glass_all":
		return "  (%d / %d)" % [mini(_glassed(c), (c.get("pieces") as Array).size()), (c.get("pieces") as Array).size()]
	return ""


func _glassed(c: Node) -> int:
	return GlassAssign.resolve(c.get("pieces"), c.project.glass_assignments).size()


func _placed(lv: Node) -> int:
	var n := 0
	var lay: Dictionary = lv.call("layout")
	for g in lay:
		for sh in lay[g]:
			n += (sh.placements as Array).size()
	return n


# ---------- targets ----------

## The first spec in `specs` that resolves to visible controls, as one global rect (zero = none).
func _resolve_rect(specs: Variant) -> Rect2:
	if specs is String:
		specs = [specs]
	for spec in specs:
		var r := Rect2()
		var ok := true
		for part in String(spec).split("+"):
			var c := resolve(part)
			if c == null:
				ok = false
				break
			var cr := c.get_global_rect()
			r = cr if r.size == Vector2.ZERO else r.merge(cr)
		if ok:
			r = r.intersection(get_viewport_rect() if is_inside_tree() else Rect2(Vector2.ZERO, Vector2(1440, 900)))
		if ok and r.size.x > 0 and r.size.y > 0:
			return r
	return Rect2()


## The visible control behind one target id, or null.
func resolve(id: String) -> Control:
	var c := _lookup(id)
	if c == null or not c.is_visible_in_tree() or c.size.x <= 0 or c.size.y <= 0:
		return null
	var vp := get_viewport_rect() if is_inside_tree() else Rect2(Vector2.ZERO, Vector2(1440, 900))
	if not vp.intersects(c.get_global_rect()):
		return null
	return c


func _lookup(id: String) -> Control:
	if resolvers.has(id):
		return (resolvers[id] as Callable).call() as Control
	if host == null:
		return null
	var p := id.split(":", true, 1)
	var arg := p[1] if p.size() > 1 else ""
	match p[0]:
		"mode_pill":
			return host.get("mode_pill")
		"step_bar":
			var sb: Array = host.get("step_buttons")
			return sb[0].get_parent() if not sb.is_empty() else null
		"step":
			var sb: Array = host.get("step_buttons")
			var n := int(arg)
			return sb[n] if n >= 0 and n < sb.size() else null
		"tool":
			var tb: Dictionary = host.get("tool_buttons") if host.get("tool_buttons") != null else {}
			return tb.get(arg, null)
		"canvas":
			return host.get("canvas_frame")
		"picker":
			return host.get("picker")
		"layout_view":
			return host.get("layout_view")
		"cut_card":
			return host.get("cut_card")
		"tour_button":
			return host.get("tour_button")
		"pattern_export":
			return _find_button(host.get("pattern_card"), "Pattern PDF", true)
		"cut_start":
			var cl: Node = host.get("cut_list")
			if cl != null:
				for row in cl.get_children():
					if row.has_meta("start_prompt"):
						return row as Control
			return null
	if id.contains("/"):
		return host.get_node_or_null(NodePath(id)) as Control
	return null


static func _find_button(n: Node, text: String, parent := false) -> Control:
	if n == null:
		return null
	if n is Button and (n as Button).text == text:
		return (n.get_parent() if parent else n) as Control
	for c in n.get_children():
		var r := _find_button(c, text, parent)
		if r != null:
			return r
	return null


## The specs that stay clear (sharp, clickable) on step `s` besides its target: its "clear"
## list, the canvas when the target is a tool button, and the active tool's button while drawing.
func clear_specs(s: Dictionary) -> Array:
	var out: Array = []
	for c in s.get("clear", []):
		out.append(String(c))
	var tg: Variant = s.get("target", [])
	var first := ""
	if tg is Array and not (tg as Array).is_empty():
		first = String(tg[0])
	elif tg is String:
		first = tg
	if first.begins_with("tool:") and not out.has("canvas"):
		out.append("canvas")
	var c: Node = host.get("canvas") if host != null else null
	if bool(s.get("canvas", false)) and c != null:
		var t := String(c.get("tool"))
		if not IDLE_TOOLS.has(t):
			out.append("tool:" + t)
		var w := String(s.get("wait", ""))
		if w.begins_with("tool:") and not out.has(w):
			out.append(w)
	return out


func _update_extras() -> void:
	var out: Array[Rect2] = []
	var avoid: Array[Rect2] = []
	if index >= 0 and index < steps.size() and not offering:
		var s: Dictionary = steps[index]
		for spec in clear_specs(s):
			var r := _resolve_rect([spec])
			if r.size == Vector2.ZERO:
				continue
			r = r.grow(PAD)
			if target.size != Vector2.ZERO and target.encloses(r):
				continue
			out.append(r)
			var pr := _paper_rect() if spec == "canvas" else Rect2()
			avoid.append(pr.intersection(r) if pr.size != Vector2.ZERO and pr.intersects(r) else r)
			if out.size() >= 3:
				break
	extras = out
	_avoid = avoid


## The design paper on screen (the panel's rect inside the canvas), or zero.
func _paper_rect() -> Rect2:
	var c: Node = host.get("canvas") if host != null else null
	if not (c is Control) or not c.has_method("to_screen") or c.get("project") == null:
		return Rect2()
	var pj: Variant = c.get("project")
	var a: Vector2 = c.call("to_screen", Vector2(0, float(pj.get("height_in"))))
	var b: Vector2 = c.call("to_screen", Vector2(float(pj.get("width_in")), 0))
	var xf := (c as Control).get_global_transform()
	return Rect2(xf * a, Vector2.ZERO).expand(xf * b)


func _set_target(r: Rect2) -> void:
	var to := r.grow(PAD) if r.size != Vector2.ZERO else Rect2()
	if to == target and _morph >= 1.0:
		return
	_hole_from = hole
	if _hole_from.size == Vector2.ZERO:
		_hole_from = Rect2(to.get_center(), Vector2.ZERO) if to.size != Vector2.ZERO else Rect2()
	if to.size == Vector2.ZERO and hole.size != Vector2.ZERO:
		to = Rect2(hole.get_center(), Vector2.ZERO)
	target = to
	_morph = 0.0
	if reduce_motion() or not is_inside_tree():
		_morph = 1.0
		hole = target
		_apply_hole()


# ---------- animation ----------

func _animate_card() -> void:
	_layout_card()
	if _tw:
		_tw.kill()
	card.scale = Vector2.ONE
	if reduce_motion() or not is_inside_tree():
		_slide = Vector2.ZERO
		_card_a = 1.0
		card.modulate.a = 1.0
		return
	var dir := Vector2(0, 12)
	if target.size != Vector2.ZERO:
		var d := card.get_global_rect().get_center() - target.get_center()
		dir = d.normalized() * 14.0 if d.length() > 1.0 else dir
	_slide = dir
	_card_a = 0.0
	card.modulate.a = 0.0
	_tw = create_tween().set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_tw.tween_property(self, "_slide", Vector2.ZERO, T_CARD)
	_tw.tween_property(card, "modulate:a", 1.0, T_CARD)


func _tween_amount(to: float, secs: float) -> void:
	if _amount_tw:
		_amount_tw.kill()
	if reduce_motion() or not is_inside_tree():
		_set_amount(to)
		return
	_amount_tw = create_tween()
	_amount_tw.tween_method(_set_amount, amount, to, secs).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


func _set_amount(a: float) -> void:
	amount = a
	var mat := backdrop.material as ShaderMaterial
	if mat:
		mat.set_shader_parameter("amount", a)
		var ink_c: Color = host.get("INK") if host != null and host.get("INK") != null else Color.BLACK
		mat.set_shader_parameter("tint", Color(ink_c, 1.0))
	else:
		backdrop.color = Color(0, 0, 0, 0.5 * a)
	ink.queue_redraw()


func _apply_hole() -> void:
	var mat := backdrop.material as ShaderMaterial
	var vp := get_viewport_rect().size if is_inside_tree() else Vector2(1440, 900)
	if mat and vp.x > 0 and vp.y > 0:
		mat.set_shader_parameter("hole", Vector4(hole.position.x / vp.x, hole.position.y / vp.y, hole.size.x / vp.x, hole.size.y / vp.y))
		var ex: Array[Vector4] = []
		for e in extras:
			ex.append(Vector4(e.position.x / vp.x, e.position.y / vp.y, e.size.x / vp.x, e.size.y / vp.y))
		while ex.size() < 3:
			ex.append(Vector4.ZERO)
		mat.set_shader_parameter("extra", ex)
		mat.set_shader_parameter("extra_count", extras.size())
	blocker.hole = hole if _morph >= 1.0 else Rect2()
	blocker.extra = extras
	ink.queue_redraw()


func show_toast(text: String) -> void:
	if host != null and host.has_method("_set_status"):
		host.call("_set_status", text)
	toast.text = text
	toast.visible = true
	toast.reset_size()
	var vp := get_viewport_rect().size if is_inside_tree() else Vector2(1440, 900)
	toast.position = Vector2((vp.x - toast.size.x) * 0.5, vp.y - toast.size.y - 64)
	toast.modulate.a = 1.0
	if _toast_tw:
		_toast_tw.kill()
	if not is_inside_tree():
		return
	_toast_tw = create_tween()
	if not reduce_motion():
		toast.modulate.a = 0.0
		_toast_tw.tween_property(toast, "modulate:a", 1.0, T_FADE)
	_toast_tw.tween_interval(3.5)
	_toast_tw.tween_property(toast, "modulate:a", 0.0, 0.0 if reduce_motion() else 0.4)
	_toast_tw.tween_callback(func() -> void: toast.visible = false)


# ---------- layout ----------

## Places the card next to the target (below, right, left, above; else inside its top-right
## corner, else centered) and computes the leader between them.
func _layout_card() -> void:
	card.reset_size()
	var cs := card.get_combined_minimum_size()
	cs.x = maxf(cs.x, CARD_W)
	card.size = cs
	var vp := get_viewport_rect() if is_inside_tree() else Rect2(Vector2.ZERO, Vector2(1440, 900))
	var area := vp.grow(-MARGIN)
	var t := target
	var pos := vp.get_center() - cs * 0.5
	leader = PackedVector2Array()
	if t.size.x > 1.0 and t.size.y > 1.0:
		var cands := [
			Vector2(t.get_center().x - cs.x * 0.5, t.end.y + GAP),
			Vector2(t.end.x + GAP, t.get_center().y - cs.y * 0.5),
			Vector2(t.position.x - GAP - cs.x, t.get_center().y - cs.y * 0.5),
			Vector2(t.get_center().x - cs.x * 0.5, t.position.y - GAP - cs.y),
		]
		if not extras.is_empty():
			# Clear cut-outs (the canvas) should stay in view: also try the window's corners.
			cands.append_array([area.position, Vector2(area.end.x - cs.x, area.position.y),
				Vector2(area.position.x, area.end.y - cs.y), area.end - cs,
				Vector2(t.position.x - GAP - cs.x, area.position.y), Vector2(t.position.x - GAP - cs.x, area.end.y - cs.y),
				Vector2(t.end.x + GAP, area.position.y), Vector2(t.end.x + GAP, area.end.y - cs.y)])
		var best := Vector2.INF
		var best_d := INF
		for c in cands:
			var p := _clamp_pos(c, cs, area)
			var r := Rect2(p, cs)
			if r.intersects(t.grow(8)):
				continue
			var d := r.get_center().distance_to(t.get_center()) + _cover(r) / 15.0
			if d < best_d - 40.0:
				best_d = d
				best = p
		if best != Vector2.INF:
			pos = best
			var tp := _closest_on(t, Rect2(pos, cs).get_center())
			var cp := _closest_on(Rect2(pos, cs), tp)
			leader = PackedVector2Array([cp, tp])
		else:
			# A big target (the canvas): sit inside its top-right corner.
			pos = _clamp_pos(Vector2(t.end.x - cs.x - 18, t.position.y + 18), cs, area)
	card.position = pos + _slide


## How much of the clear cut-outs a card at `r` would cover (px²).
func _cover(r: Rect2) -> float:
	var a := 0.0
	for e in _avoid:
		a += r.intersection(e).get_area()
	return a


func _clamp_pos(p: Vector2, s: Vector2, area: Rect2) -> Vector2:
	return Vector2(clampf(p.x, area.position.x, maxf(area.position.x, area.end.x - s.x)),
		clampf(p.y, area.position.y, maxf(area.position.y, area.end.y - s.y)))


static func _closest_on(r: Rect2, p: Vector2) -> Vector2:
	return Vector2(clampf(p.x, r.position.x, r.end.x), clampf(p.y, r.position.y, r.end.y))


# ---------- per frame ----------

func _process(dt: float) -> void:
	if not active:
		return
	var want_pause := _host_busy()
	if want_pause != paused:
		paused = want_pause
		_show_layers(not paused)
		if not paused and index >= 0:
			go_to(index)  # re-resolve: the step tab may have changed behind the minigame
	if paused:
		return
	if index >= 0 and index < steps.size():
		var s: Dictionary = steps[index]
		var r := _resolve_rect(s.get("target", []))
		var to := r.grow(PAD) if r.size != Vector2.ZERO else Rect2()
		if to.size != Vector2.ZERO and to != target:
			if _morph >= 1.0 and not reduce_motion() and (to.position.distance_to(target.position) > 24.0 or to.size.distance_to(target.size) > 24.0):
				_hole_from = hole
				_morph = 0.0
			target = to
		_update_extras()
		var w := String(s.get("wait", ""))
		if w != "":
			var met := wait_met(w)
			if met != _met:
				_met = met
				if met and bool(s.get("auto", false)):
					_auto_t = 0.0 if reduce_motion() else 0.45
			_sync_wait()
		if _auto_t >= 0.0:
			_auto_t -= dt
			if _auto_t < 0.0:
				_auto_t = -1.0
				next()
				return
	if _morph < 1.0:
		_morph = minf(1.0, _morph + dt / T_MORPH)
		var e := ease(_morph, -2.2)
		hole = Rect2(_hole_from.position.lerp(target.position, e), _hole_from.size.lerp(target.size, e))
		if _morph >= 1.0 and target.size == Vector2.ZERO:
			hole = Rect2()
	elif hole != target:
		hole = target
	_apply_hole()
	_layout_card()
	ink.queue_redraw()


func _host_busy() -> bool:
	if host == null:
		return false
	if bool(host.get("overlay_active")):
		return true
	var kb: Variant = host.get("kb_overlay")
	return kb != null and is_instance_valid(kb) and (kb as Control).visible


func _unhandled_key_input(event: InputEvent) -> void:
	var k := event as InputEventKey
	if not active or paused or k == null or not k.pressed or k.echo:
		return
	if k.keycode == KEY_ESCAPE:
		# Esc never ends the tour: it backs out of the skip confirm, else it is the canvas's
		# (put the active tool down).
		if confirming:
			cancel_skip()
			get_viewport().set_input_as_handled()
		return
	if k.keycode in [KEY_ENTER, KEY_KP_ENTER, KEY_SPACE] and not k.ctrl_pressed and not k.alt_pressed and not k.meta_pressed:
		if not advance_key_ok(k):
			return
		if confirming:
			cancel_skip()
		else:
			next()
		get_viewport().set_input_as_handled()


## Whether Enter / Space should press Next now: not while a text field has focus, the command
## line holds typed text, or the canvas wants the key (a spline or polygon in progress); Space
## also not while a drawing step has a tool in hand.
func advance_key_ok(k: InputEventKey) -> bool:
	var vp := get_viewport() if is_inside_tree() else null
	var f := vp.gui_get_focus_owner() if vp != null else null
	if f is LineEdit or f is TextEdit:
		return false
	if host != null:
		if bool(host.get("cmdline_on")) and String(host.get("cmd_buf")) != "":
			return false
		var c: Node = host.get("canvas")
		if c != null and int(host.get("step")) == 0:
			if c.has_method("wants_key") and bool(c.call("wants_key", k)):
				return false
			if k.keycode == KEY_SPACE and not offering and index >= 0 and index < steps.size() \
					and bool((steps[index] as Dictionary).get("canvas", false)) and not IDLE_TOOLS.has(String(c.get("tool"))):
				return false
	return true


# ---------- glossary ----------

func open_glossary() -> PopupPanel:
	if _glossary == null or not is_instance_valid(_glossary):
		_glossary = GlassGlossary.new()
		(host if host != null else self).add_child(_glossary)
	(_glossary as GlassGlossary).open()
	return _glossary


func _accent() -> Color:
	return host.get("ACCENT") if host != null and host.get("ACCENT") != null else Color("f2b84b")


func _dim() -> Color:
	return host.get("TEXT_DIM") if host != null and host.get("TEXT_DIM") != null else Color(0.66, 0.7, 0.77)


# ---------- inner nodes ----------

## Holds clicks everywhere except inside the spotlight hole.
class _Blocker extends Control:
	var tut: Tutorial
	var hole := Rect2()
	var extra: Array[Rect2] = []

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_STOP

	func _has_point(p: Vector2) -> bool:
		var g := get_global_transform() * p
		if hole.size != Vector2.ZERO and hole.has_point(g):
			return false
		for e in extra:
			if e.has_point(g):
				return false
		return true

	func _gui_input(ev: InputEvent) -> void:
		var mb := ev as InputEventMouseButton
		if mb and mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT and tut and not Tutorial.reduce_motion():
			var c := tut.card
			var tw := c.create_tween()
			c.pivot_offset = c.size * 0.5
			tw.tween_property(c, "scale", Vector2(1.03, 1.03), 0.06)
			tw.tween_property(c, "scale", Vector2.ONE, 0.1)
		accept_event()


## Spotlight ring and the leader line from the card to the target.
class _Ink extends Control:
	var tut: Tutorial

	func _draw() -> void:
		if tut == null or tut.amount <= 0.01:
			return
		var acc := tut._accent()
		var h := tut.hole
		if h.size.x > 2 and h.size.y > 2:
			var pulse := 1.0 if Tutorial.reduce_motion() else 0.75 + 0.25 * sin(Time.get_ticks_msec() * 0.006)
			var sb := StyleBoxFlat.new()
			sb.draw_center = false
			sb.set_corner_radius_all(8)
			sb.set_border_width_all(2)
			sb.border_color = Color(acc, 0.95 * pulse * tut.amount)
			sb.anti_aliasing = true
			draw_style_box(sb, h)
		for e in tut.extras:
			# Clear cut-outs get a quiet outline so the sharp area reads as intentional.
			var sb2 := StyleBoxFlat.new()
			sb2.draw_center = false
			sb2.set_corner_radius_all(8)
			sb2.set_border_width_all(1)
			sb2.border_color = Color(acc, 0.35 * tut.amount)
			sb2.anti_aliasing = true
			draw_style_box(sb2, e)
		if tut.leader.size() == 2 and tut._morph >= 1.0 and tut.card.visible:
			var a := tut.leader[0] - get_global_position()
			var b := tut.leader[1] - get_global_position()
			var col := Color(acc, tut.card.modulate.a * tut.amount)
			draw_line(a, b, Color(0, 0, 0, col.a * 0.45), 5.0, true)
			draw_line(a, b, col, 2.0, true)
			draw_circle(a, 4.0, col)
			draw_circle(b, 5.0, col)
			draw_circle(b, 2.0, Color(0, 0, 0, col.a * 0.6))


## Progress dots: done, current (a wider dash), to go.
class _Dots extends Control:
	var count := 0
	var current := 0

	func _get_minimum_size() -> Vector2:
		return Vector2(maxf(0, count * 9.0 + 8.0), 10)

	func _draw() -> void:
		var fg: Color = get_theme_color("font_color", "Label")
		var x := 0.0
		for i in count:
			var w := 12.0 if i == current else 5.0
			var col := Color(fg, 0.95 if i <= current else 0.3)
			draw_rect(Rect2(x, 2.5, w, 5), col)
			x += w + 4.0
