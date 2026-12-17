class_name Juice
extends Node
## Motion layer: hover lift and press squash on buttons, a sliding pill under the active step tab,
## a quick fade-in of the new step's content, and a scale+fade pop for popup contents.
##
## Install once from main: Juice.install(self). One Juice node goes under the tree root and hooks
## Buttons (not check boxes) as they enter the tree. Only `scale`, `pivot_offset`, `self_modulate`
## and `modulate` are tweened, never position or size, so container layout is untouched (a
## container re-sort resets scale to 1 anyway).
## Opt-out: node meta "juice_off" = true. Setting "reduce_motion" (section "ui") turns every tween
## off. Test hook: Juice.tweens_started.

const SETTINGS_PATH := "user://settings.cfg"
const HOVER_SCALE := 1.04
const PRESS_SCALE := 0.95
const T_HOVER := 0.10
const T_PRESS := 0.08
const T_STEP := 0.15
const T_POP := 0.12
const MAX_SIZE := Vector2(280, 90)  ## bigger buttons (tiles, canvases) are left still

static var instance: Juice
static var reduce_motion := false
static var tweens_started := 0

var host: Node  ## main: read for `step`, `step_buttons`, `side_title`, `layout_view`, `finish_view`
var pill: Panel
var _pill_btn: Button
var _pill_tw: Tween
var _last_step := -1


static func install(from: Node) -> Juice:
	load_settings()
	if is_instance_valid(instance) and instance.is_inside_tree():
		instance.host = from
		instance._last_step = -1
		return instance
	var tree := from.get_tree()
	if tree == null:
		return null
	instance = Juice.new()
	instance.name = "Juice"
	instance.host = from
	tree.root.add_child.call_deferred(instance)
	return instance


static func load_settings() -> void:
	var cf := ConfigFile.new()
	reduce_motion = cf.load(SETTINGS_PATH) == OK and str(cf.get_value("ui", "reduce_motion", "false")) == "true"


static func set_reduce_motion(on: bool, persist := true) -> void:
	reduce_motion = on
	if persist:
		var cf := ConfigFile.new()
		cf.load(SETTINGS_PATH)
		cf.set_value("ui", "reduce_motion", "true" if on else "false")
		cf.save(SETTINGS_PATH)
	if on and is_instance_valid(instance):
		instance._settle_all(instance.get_tree().root)


## Tween helper used by every effect: returns null (and does nothing) under reduce motion.
static func tween_on(n: Node) -> Tween:
	if reduce_motion or not n.is_inside_tree():
		return null
	var old: Tween = n.get_meta("_juice_tw") if n.has_meta("_juice_tw") else null
	if old != null and old.is_valid():
		old.kill()
	var tw := n.create_tween()
	tw.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	n.set_meta("_juice_tw", tw)
	tweens_started += 1
	return tw


## Pops a control in (scale 0.92 -> 1, fade 0 -> 1). Safe on anything not sized by a container.
static func pop_in(c: Control) -> void:
	var tw := tween_on(c)
	if tw == null:
		return
	c.pivot_offset = c.size * 0.5
	c.scale = Vector2(0.92, 0.92)
	c.set_meta("_juice_fade", true)
	c.modulate.a = 0.0
	tw.set_parallel(true)
	tw.tween_property(c, "scale", Vector2.ONE, T_POP).set_trans(Tween.TRANS_BACK)
	tw.tween_property(c, "modulate:a", 1.0, T_POP * 0.8)


static func fade_in(c: CanvasItem, dur := T_STEP) -> void:
	var tw := tween_on(c)
	if tw == null:
		return
	c.set_meta("_juice_fade", true)
	c.modulate.a = 0.0
	tw.tween_property(c, "modulate:a", 1.0, dur)


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var tree := get_tree()
	tree.node_added.connect(_on_node_added)
	_walk(tree.root)


func _walk(n: Node) -> void:
	_on_node_added(n)
	for c in n.get_children(true):
		_walk(c)


func _on_node_added(n: Node) -> void:
	if n.has_meta("_juice_hooked"):
		return
	if n is Button and not (n is CheckBox or n is CheckButton):
		n.set_meta("_juice_hooked", true)
		var b := n as Button
		b.mouse_entered.connect(_hover.bind(b, true))
		b.mouse_exited.connect(_hover.bind(b, false))
		b.button_down.connect(_press.bind(b, true))
		b.button_up.connect(_press.bind(b, false))
	elif n is PopupPanel and n.get_class() != "TooltipPanel":
		n.set_meta("_juice_hooked", true)
		var w := n as PopupPanel
		w.about_to_popup.connect(func() -> void: _pop_window.call_deferred(w))


func _eligible(b: Button) -> bool:
	return not b.disabled and not b.has_meta("juice_off") and b.size.x <= MAX_SIZE.x and b.size.y <= MAX_SIZE.y


func _hover(b: Button, on: bool) -> void:
	if not is_instance_valid(b) or not _eligible(b):
		return
	var tw := tween_on(b)
	if tw == null:
		return
	if not b.has_meta("_juice_sm"):
		b.set_meta("_juice_sm", b.self_modulate)
	var base: Color = b.get_meta("_juice_sm")
	b.pivot_offset = b.size * 0.5
	tw.set_parallel(true)
	tw.tween_property(b, "scale", Vector2.ONE * (HOVER_SCALE if on else 1.0), T_HOVER)
	tw.tween_property(b, "self_modulate", Color(base.r * 1.08, base.g * 1.08, base.b * 1.08, base.a) if on else base, T_HOVER)


func _press(b: Button, down: bool) -> void:
	if not is_instance_valid(b) or b.has_meta("juice_off") or b.size.x > MAX_SIZE.x or b.size.y > MAX_SIZE.y:
		return
	var tw := tween_on(b)
	if tw == null:
		return
	b.pivot_offset = b.size * 0.5
	if down:
		tw.tween_property(b, "scale", Vector2(PRESS_SCALE, PRESS_SCALE), T_PRESS * 0.6)
	else:
		var rest := HOVER_SCALE if b.is_hovered() else 1.0
		tw.tween_property(b, "scale", Vector2.ONE * rest, T_PRESS * 1.5).set_trans(Tween.TRANS_BACK)


func _pop_window(w: PopupPanel) -> void:
	if not is_instance_valid(w) or not w.visible or w.has_meta("juice_off"):
		return
	for c in w.get_children():
		if c is Control:
			pop_in(c)


## Puts every hooked control back at rest (used when reduce motion turns on).
func _settle_all(n: Node) -> void:
	if n.has_meta("_juice_tw"):
		var tw: Tween = n.get_meta("_juice_tw")
		if tw != null and tw.is_valid():
			tw.kill()
		if n is CanvasItem and n.has_meta("_juice_fade"):
			(n as CanvasItem).modulate.a = 1.0
		if n is Control:
			(n as Control).scale = Vector2.ONE
			if n.has_meta("_juice_sm"):
				(n as Control).self_modulate = n.get_meta("_juice_sm")
	for c in n.get_children(true):
		_settle_all(c)


# ---------- step bar: sliding pill + content fade ----------

func _process(_dt: float) -> void:
	if not is_instance_valid(host) or not host.is_inside_tree() or host.get("step_buttons") == null:
		return
	var btns: Array = host.get("step_buttons")
	if btns.is_empty() or not is_instance_valid(btns[0]):
		return
	var cur: Button = null
	for b in btns:
		if is_instance_valid(b) and (b as Button).button_pressed:
			cur = b
	_ensure_pill(btns[0] as Button)
	# The pill is top-level with a z_index, so it would draw over full-window views like the
	# Gallery: hide it while one is open.
	var covered: bool = "gallery" in host and is_instance_valid(host.get("gallery"))
	if cur == null or not cur.is_visible_in_tree() or covered:
		pill.visible = false
		return
	pill.visible = true
	var target := _pill_rect(cur)
	if cur != _pill_btn:
		var first := _pill_btn == null
		_pill_btn = cur
		if _pill_tw != null and _pill_tw.is_valid():
			_pill_tw.kill()
		_pill_tw = null if first else tween_on(pill)
		if _pill_tw == null:
			pill.position = target.position
			pill.size = target.size
		else:
			_pill_tw.set_parallel(true)
			_pill_tw.tween_property(pill, "position", target.position, T_STEP)
			_pill_tw.tween_property(pill, "size", target.size, T_STEP)
	elif _pill_tw == null or not _pill_tw.is_valid() or not _pill_tw.is_running():
		pill.position = target.position  # follow resizes / ribbon moves
		pill.size = target.size
	var st := int(host.get("step"))
	if st != _last_step:
		if _last_step >= 0:
			_on_step_changed()
		_last_step = st


func _pill_rect(b: Button) -> Rect2:
	var r := b.get_global_rect()
	return Rect2(Vector2(r.position.x + 8, r.end.y - 5), Vector2(maxf(4.0, r.size.x - 16), 3))


func _ensure_pill(first: Button) -> void:
	if is_instance_valid(pill) and pill.get_parent() == first.get_parent():
		return
	if is_instance_valid(pill):
		pill.queue_free()
	_pill_btn = null
	pill = Panel.new()
	pill.name = "StepPill"
	pill.top_level = true  # containers skip top-level children: no layout effect
	pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pill.z_index = 5
	var sb := StyleBoxFlat.new()
	var ink = host.get("INK")
	sb.bg_color = ink if ink is Color else Color("0e1117")
	sb.set_corner_radius_all(2)
	pill.add_theme_stylebox_override("panel", sb)
	first.get_parent().add_child(pill, false, Node.INTERNAL_MODE_BACK)


## No sound here: the tab swish was dropped; the step tab's own button press plays the click.
func _on_step_changed() -> void:
	var targets := []
	var st = host.get("side_title")
	if st is Control and is_instance_valid(st) and (st as Control).get_parent() is Control:
		targets.append((st as Control).get_parent())
	for k in ["layout_view", "finish_view"]:
		var v = host.get(k)
		if v is CanvasItem and is_instance_valid(v) and (v as CanvasItem).visible:
			targets.append(v)
	for t in targets:
		fade_in(t)
