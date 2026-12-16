class_name KeyboardOverlay
extends Control
## Full-screen controls overlay: a drawn US keyboard with tinted bound keys, callout
## labels joined to their keycaps by leader lines, and Keys / Ctrl / Mouse views.
## Colors come from the live Theme (Card, Button, Label, DimLabel variations).
## Mount:  var kb := KeyboardOverlay.create(); add_child(kb); kb.open()

signal closed
signal full_list_requested

const VIEWS := ["keys", "ctrl", "mouse"]
const VIEW_NAMES := {"keys": "Keys", "ctrl": "Ctrl", "mouse": "Mouse"}
const CAT_ORDER := ["draw", "modify", "view", "files", "other"]
const CAT_NAMES := {"draw": "Draw", "modify": "Modify", "view": "View / toggles", "files": "Files", "other": "Other"}
const CAT_HUE := {"modify": 0.55, "view": 0.30, "files": 0.80}
const KB_UNITS := Vector2(18.4, 6.25)
const FOOTER := "Command line on: type aliases like L, TR, MI then Space. Typed input: 3,4  @2,0  @5<45  12*2"

## One row per binding. Ctrl-set keys are the letter pressed with Ctrl ("Shift+S" = Ctrl+Shift+S).
## Mouse-set keys are pseudo ids; "side" says which column the callout sits in.
const BINDINGS := [
	{"key": "V", "label": "Select", "cat": "draw", "set": "keys"},
	{"key": "L", "label": "Line", "cat": "draw", "set": "keys"},
	{"key": "A", "label": "Arc", "cat": "draw", "set": "keys"},
	{"key": "C", "label": "Circle", "cat": "draw", "set": "keys"},
	{"key": "B", "label": "Box", "cat": "draw", "set": "keys"},
	{"key": "S", "label": "Spline", "cat": "draw", "set": "keys"},
	{"key": "T", "label": "Trim", "cat": "modify", "set": "keys"},
	{"key": "M", "label": "Mirror", "cat": "modify", "set": "keys"},
	{"key": "Q", "label": "Rotate", "cat": "modify", "set": "keys"},
	{"key": "R", "label": "Array", "cat": "modify", "set": "keys"},
	{"key": "P", "label": "Polar", "cat": "modify", "set": "keys"},
	{"key": "O", "label": "Offset", "cat": "modify", "set": "keys"},
	{"key": "K", "label": "Scale", "cat": "modify", "set": "keys"},
	{"key": "F", "label": "Fillet", "cat": "modify", "set": "keys"},
	{"key": "E", "label": "Extend", "cat": "modify", "set": "keys"},
	{"key": "G", "label": "Grid mode", "cat": "view", "set": "keys"},
	{"key": "X", "label": "Axes", "cat": "view", "set": "keys"},
	{"key": "F3", "label": "Snaps", "cat": "view", "set": "keys"},
	{"key": "F6", "label": "Fill", "cat": "view", "set": "keys"},
	{"key": "F7", "label": "Grid", "cat": "view", "set": "keys"},
	{"key": "F8", "label": "Ortho", "cat": "view", "set": "keys"},
	{"key": "F9", "label": "Grid snap", "cat": "view", "set": "keys"},
	{"key": "F10", "label": "Theme", "cat": "view", "set": "keys"},
	{"key": "F12", "label": "HUD", "cat": "view", "set": "keys"},
	{"key": "Home", "label": "Fit view", "cat": "view", "set": "keys"},
	{"key": "Esc", "label": "Cancel", "cat": "other", "set": "keys"},
	{"key": "F1", "label": "Help", "cat": "other", "set": "keys"},
	{"key": "F2", "label": "Cmd history", "cat": "other", "set": "keys"},
	{"key": "Del", "label": "Delete", "cat": "other", "set": "keys"},
	{"key": "Enter", "label": "Place", "cat": "other", "set": "keys"},
	{"key": "Space", "label": "Commit", "cat": "other", "set": "keys"},
	{"key": "S", "label": "Save", "cat": "files", "set": "ctrl"},
	{"key": "Shift+S", "label": "Save as", "cat": "files", "set": "ctrl"},
	{"key": "O", "label": "Open", "cat": "files", "set": "ctrl"},
	{"key": "N", "label": "New", "cat": "files", "set": "ctrl"},
	{"key": "Z", "label": "Undo", "cat": "files", "set": "ctrl"},
	{"key": "Y", "label": "Redo", "cat": "files", "set": "ctrl"},
	{"key": "A", "label": "Select all", "cat": "files", "set": "ctrl"},
	{"key": "0", "label": "Ribbon", "cat": "files", "set": "ctrl"},
	{"key": "9", "label": "Command line", "cat": "files", "set": "ctrl"},
	{"key": "LMB", "label": "Click: select or draw", "cat": "draw", "set": "mouse", "side": "L"},
	{"key": "Shift+LMB", "label": "Shift or Ctrl click: add / remove", "cat": "draw", "set": "mouse", "side": "L"},
	{"key": "DragR", "label": "Drag right: window select", "cat": "draw", "set": "mouse", "side": "L"},
	{"key": "DragL", "label": "Drag left: crossing select", "cat": "draw", "set": "mouse", "side": "L"},
	{"key": "Wheel", "label": "Wheel: zoom", "cat": "view", "set": "mouse", "side": "R"},
	{"key": "MMB", "label": "Middle drag: pan", "cat": "view", "set": "mouse", "side": "R"},
	{"key": "RMB", "label": "Right click: end chain / clear", "cat": "other", "set": "mouse", "side": "R"},
]

## Keyboard rows: [id, width] in key units; an empty id is a gap. Row y positions in ROW_Y.
const ROWS := [
	[["Esc", 1.0], ["", 1.0], ["F1", 1.0], ["F2", 1.0], ["F3", 1.0], ["F4", 1.0], ["", 0.5], ["F5", 1.0], ["F6", 1.0], ["F7", 1.0], ["F8", 1.0], ["", 0.5], ["F9", 1.0], ["F10", 1.0], ["F11", 1.0], ["F12", 1.0]],
	[["`", 1.0], ["1", 1.0], ["2", 1.0], ["3", 1.0], ["4", 1.0], ["5", 1.0], ["6", 1.0], ["7", 1.0], ["8", 1.0], ["9", 1.0], ["0", 1.0], ["-", 1.0], ["=", 1.0], ["Back", 2.0]],
	[["Tab", 1.5], ["Q", 1.0], ["W", 1.0], ["E", 1.0], ["R", 1.0], ["T", 1.0], ["Y", 1.0], ["U", 1.0], ["I", 1.0], ["O", 1.0], ["P", 1.0], ["[", 1.0], ["]", 1.0], ["\\", 1.5]],
	[["Caps", 1.75], ["A", 1.0], ["S", 1.0], ["D", 1.0], ["F", 1.0], ["G", 1.0], ["H", 1.0], ["J", 1.0], ["K", 1.0], ["L", 1.0], [";", 1.0], ["'", 1.0], ["Enter", 2.25]],
	[["LShift", 2.25], ["Z", 1.0], ["X", 1.0], ["C", 1.0], ["V", 1.0], ["B", 1.0], ["N", 1.0], ["M", 1.0], [",", 1.0], [".", 1.0], ["/", 1.0], ["RShift", 2.75]],
	[["LCtrl", 1.25], ["LWin", 1.25], ["LAlt", 1.25], ["Space", 6.25], ["RAlt", 1.25], ["RWin", 1.25], ["Menu", 1.25], ["RCtrl", 1.25]],
]
## Keys whose label goes below although they sit high, and keys whose leader ends at a custom
## point inside the cap (fraction of the cap) with the label pushed right of that x (in units).
const BOTTOM_KEYS := ["Del"]
const LEAD_TO := {"Enter": {"frac": Vector2(1.0, 0.5), "min_x": 15.35}}
const ROW_Y := [0.0, 1.25, 2.25, 3.25, 4.25, 5.25]
const NAV := [["Ins", 15.4, 1.25], ["Home", 16.4, 1.25], ["PgUp", 17.4, 1.25], ["Del", 15.4, 2.25], ["End", 16.4, 2.25], ["PgDn", 17.4, 2.25]]
const CAPS := {"Back": "Bksp", "LShift": "Shift", "RShift": "Shift", "LCtrl": "Ctrl", "RCtrl": "Ctrl", "LAlt": "Alt", "RAlt": "Alt", "LWin": "Win", "RWin": "Win", "Space": ""}

var view := "keys"
var _lay := {}
var _view_buttons := {}
var _title_dim: String = "Click, Esc or F1 to close"
var _full_button: Button
var _close_button: Button
## When true, open() pops in (alpha + scale 0.92 -> 1) and close() plays it in reverse.
var animate := false
## Darkening drawn by the overlay itself (lower it when a blur backdrop sits behind it).
var dim_alpha := 0.62
## Opacity of the card behind the keyboard (below 1 lets a blurred backdrop show through).
var card_alpha := 1.0
## True while the close animation runs (the overlay is still visible but already closed).
var closing := false
var _tween: Tween


static func create() -> KeyboardOverlay:
	var o := KeyboardOverlay.new()
	o.name = "KeyboardOverlay"
	o.set_anchors_preset(Control.PRESET_FULL_RECT)
	o.mouse_filter = Control.MOUSE_FILTER_STOP
	o.visible = false
	return o


static func bindings(set_name := "") -> Array:
	if set_name == "":
		return BINDINGS.duplicate(true)
	var out := []
	for b in BINDINGS:
		if b["set"] == set_name:
			out.append(b.duplicate())
	return out


## Text shown in a callout. The Ctrl view marks Shift combos; Ctrl itself is lit on the keyboard.
static func callout_text(b: Dictionary) -> String:
	if b["set"] == "ctrl":
		return ("Shift: " if (b["key"] as String).begins_with("Shift+") else "") + b["label"]
	return b["label"]


# ---------------------------------------------------------------- layout (pure)

static func _key_units() -> Dictionary:
	var d := {}
	for r in ROWS.size():
		var x := 0.0
		for e in ROWS[r]:
			if e[0] != "":
				d[e[0]] = Rect2(x, ROW_Y[r], e[1], 1.0)
			x += e[1]
	for n in NAV:
		d[n[0]] = Rect2(n[1], n[2], 1.0, 1.0)
	return d


static func _rect_for(keys: Dictionary, key: String) -> Rect2:
	if keys.has(key):
		return keys[key]
	var base := key.get_slice("+", key.get_slice_count("+") - 1)
	return keys.get(base, Rect2())


static func _label_w(text: String, fs: float) -> float:
	return text.length() * fs * 0.6 + 18.0


static func _seg_hits(a: Vector2, b: Vector2, r: Rect2) -> bool:
	var g := r.grow(0.0)
	for i in 21:
		if g.has_point(a.lerp(b, i / 20.0)):
			return true
	return false


## Greedy lane assignment (items sorted by cx). Lane 0 is nearest the keyboard edge y0; dir is
## -1 for labels above, +1 below. Labels may slide sideways so their leader stays clear of every
## other label: a leader runs from the label's near edge to the key center (cx, cy).
## Returns [{lane, rect, from}] in item order.
static func _assign(items: Array, lo: float, hi: float, y0: float, dir: float, lh: float, step: float, gap: float) -> Array:
	var placed := []
	var out := []
	for it in items:
		var cx: float = it["cx"]
		var to := Vector2(cx, it["cy"])
		var w: float = it["w"]
		var best := {}
		# Pass 0: leaders must also stay clear of other labels (lanes 0-2). Pass 1: labels only,
		# leaders may pass behind a nearer label (labels are drawn over leaders).
		for pass_i in 2:
			if not best.is_empty():
				break
			for lane in (3 if pass_i == 0 else 16):
				var y := y0 - gap - lh - lane * step if dir < 0.0 else y0 + gap + lane * step
				for si in 21:
					var sh := ((si + 1) / 2) * 18.0 * (1.0 if si % 2 == 1 else -1.0)
					var l := cx - w * 0.5 + sh
					if l < lo or l + w > hi or l < it.get("min_l", -INF):
						continue
					var rect := Rect2(l, y, w, lh)
					var ax := clampf(cx, l + 8.0, l + w - 8.0)
					var from := Vector2(ax, rect.end.y if dir < 0.0 else rect.position.y)
					var ok := true
					for p in placed:
						var pr: Rect2 = p["rect"]
						if p["lane"] == lane:
							if rect.grow(5.0).intersects(pr):
								ok = false
						elif pass_i == 0 and (_seg_hits(from, to, pr) or _seg_hits(p["from"], p["to"], rect)):
							ok = false
						if not ok:
							break
					if ok:
						best = {"lane": lane, "rect": rect, "from": from, "to": to}
						break
				if not best.is_empty():
					break
		if best.is_empty():
			best = {"lane": 16, "rect": Rect2(lo, y0, w, lh), "from": to, "to": to}
		placed.append(best)
		out.append(best)
	return out


## Everything the draw needs, in overlay pixels. Pure: depends only on size and view.
static func layout(size: Vector2, view_name := "keys") -> Dictionary:
	var m := clampf(size.x * 0.012, 8.0, 20.0)
	var panel := Rect2(m, m, size.x - 2.0 * m, size.y - 2.0 * m)
	var pad := 16.0
	var header_h := 44.0
	var foot_h := 62.0
	var mid := Rect2(panel.position + Vector2(pad, pad + header_h), Vector2(panel.size.x - 2.0 * pad, panel.size.y - 2.0 * pad - header_h - foot_h))
	var lay := {"panel": panel, "mid": mid, "pad": pad, "header_h": header_h, "view": view_name,
		"legend_y": panel.end.y - pad - 38.0, "footer_y": panel.end.y - pad - 8.0}
	if view_name == "mouse":
		_layout_mouse(lay, mid)
	else:
		_layout_keys(lay, mid, view_name)
	return lay


static func _layout_keys(lay: Dictionary, mid: Rect2, view_name: String) -> void:
	var units := _key_units()
	var bs := bindings(view_name)
	var u := minf(mid.size.x / KB_UNITS.x, 78.0)
	var panel: Rect2 = lay["panel"]
	var res := {}
	var gap := 12.0
	for _i in 40:
		var fs := clampf(u * 0.26, 11.0, 15.0)
		var lh := fs + 9.0
		var step := lh + 4.0
		var x0 := mid.position.x + (mid.size.x - KB_UNITS.x * u) * 0.5
		# Relative frame: keyboard top is y = 0.
		var tops := []
		var bots := []
		var seen := {}
		for b in bs:
			var ur := _rect_for(units, b["key"])
			var n: int = seen.get(ur.position, 0)
			seen[ur.position] = n + 1
			var off := n * 16.0
			var is_top: bool = ur.get_center().y < 3.25 and not BOTTOM_KEYS.has(b["key"])
			var px := ur.get_center().x
			var py := ur.position.y + (0.16 if is_top else 0.8)
			var min_l := -INF
			if LEAD_TO.has(b["key"]):
				var lt: Dictionary = LEAD_TO[b["key"]]
				px = ur.position.x + ur.size.x * lt["frac"].x
				py = ur.position.y + ur.size.y * lt["frac"].y
				min_l = x0 + lt["min_x"] * u
			var item := {"b": b, "off": off, "cx": x0 + px * u + off, "cy": py * u, "min_l": min_l, "w": _label_w(callout_text(b), fs)}
			if is_top:
				tops.append(item)
			else:
				bots.append(item)
		tops.sort_custom(func(a, c): return a["cx"] < c["cx"])
		bots.sort_custom(func(a, c): return a["cx"] < c["cx"])
		var lo := panel.position.x + 10.0
		var hi := panel.end.x - 10.0
		var ta := _assign(tops, lo, hi, 0.0, -1.0, lh, step, gap)
		var ba := _assign(bots, lo, hi, KB_UNITS.y * u, 1.0, lh, step, gap)
		var tl := 0
		var bl := 0
		for a in ta:
			tl = maxi(tl, a["lane"] + 1)
		for a in ba:
			bl = maxi(bl, a["lane"] + 1)
		var total := KB_UNITS.y * u + (tl + bl) * step + gap * 2.0
		var cur := {"u": u, "fs": fs, "step": step, "x0": x0, "tops": tops, "bots": bots, "ta": ta, "ba": ba, "tl": tl, "total": total}
		if res.is_empty() or total - mid.size.y < res["total"] - mid.size.y:
			res = cur
		if total <= mid.size.y or u < 24.0:
			break
		u *= 0.96
	u = res["u"]
	var y0: float = mid.position.y + (mid.size.y - res["total"]) * 0.5 + res["tl"] * res["step"] + gap
	var x0: float = res["x0"]
	var keys := {}
	for k in units:
		var r: Rect2 = units[k]
		keys[k] = Rect2(x0 + r.position.x * u, y0 + r.position.y * u, r.size.x * u, r.size.y * u)
	var callouts := []
	var dy := Vector2(0, y0)
	for side in ["tops", "bots"]:
		var assigned: Array = res["ta"] if side == "tops" else res["ba"]
		for i in res[side].size():
			var it: Dictionary = res[side][i]
			var a: Dictionary = assigned[i]
			var b: Dictionary = it["b"]
			var rect: Rect2 = a["rect"]
			rect.position += dy
			callouts.append({"binding": b, "key": b["key"], "cat": b["cat"], "text": callout_text(b), "rect": rect,
				"from": a["from"] + dy, "to": a["to"] + dy})
	lay["u"] = u
	lay["fs"] = res["fs"]
	lay["keys"] = keys
	lay["callouts"] = callouts
	lay["kb_rect"] = Rect2(x0, y0, KB_UNITS.x * u, KB_UNITS.y * u)


static func _layout_mouse(lay: Dictionary, mid: Rect2) -> void:
	var h := minf(mid.size.y * 0.92, 440.0)
	var w := h * 0.62
	var mouse := Rect2(mid.get_center() - Vector2(w, h) * 0.5, Vector2(w, h))
	var fs := clampf(h * 0.045, 12.0, 16.0)
	var lh := fs + 14.0
	var bs := bindings("mouse")
	var targets := {
		"LMB": mouse.position + Vector2(w * 0.28, h * 0.07),
		"Shift+LMB": mouse.position + Vector2(w * 0.28, h * 0.14),
		"DragR": mouse.position + Vector2(w * 0.28, h * 0.21),
		"DragL": mouse.position + Vector2(w * 0.28, h * 0.28),
		"Wheel": mouse.position + Vector2(w * 0.5, h * 0.10),
		"MMB": mouse.position + Vector2(w * 0.5, h * 0.19),
		"RMB": mouse.position + Vector2(w * 0.74, h * 0.18),
	}
	var keys := {}
	for k in targets:
		keys[k] = Rect2(targets[k] - Vector2(5, 5), Vector2(10, 10))
	var callouts := []
	for side in ["L", "R"]:
		var list := []
		for b in bs:
			if b["side"] == side:
				list.append(b)
		var gap := 22.0
		var total: float = list.size() * lh + (list.size() - 1) * gap
		var y := mid.get_center().y - total * 0.5 - h * 0.08
		for b in list:
			var tw := _label_w(callout_text(b), fs)
			var lx: float = mouse.position.x - 80.0 - tw if side == "L" else mouse.end.x + 80.0
			var rect := Rect2(lx, y, tw, lh)
			var from := Vector2(rect.end.x, rect.get_center().y) if side == "L" else Vector2(rect.position.x, rect.get_center().y)
			callouts.append({"binding": b, "key": b["key"], "cat": b["cat"], "text": callout_text(b), "rect": rect, "from": from, "to": targets[b["key"]]})
			y += lh + gap
	lay["u"] = h / 6.0
	lay["fs"] = fs
	lay["keys"] = keys
	lay["callouts"] = callouts
	lay["mouse_rect"] = mouse
	lay["kb_rect"] = mouse


# ---------------------------------------------------------------- behavior

func _init() -> void:
	focus_mode = Control.FOCUS_ALL
	for v in VIEWS:
		var b := Button.new()
		b.text = VIEW_NAMES[v]
		b.toggle_mode = true
		b.theme_type_variation = "SmallButton"
		b.focus_mode = Control.FOCUS_NONE
		b.button_pressed = v == view
		b.pressed.connect(set_view.bind(v))
		add_child(b)
		_view_buttons[v] = b
	_full_button = Button.new()
	_full_button.text = "Full list"
	_full_button.theme_type_variation = "SmallButton"
	_full_button.focus_mode = Control.FOCUS_NONE
	_full_button.pressed.connect(func() -> void: full_list_requested.emit())
	add_child(_full_button)
	_close_button = Button.new()
	_close_button.text = "Close"
	_close_button.theme_type_variation = "SmallButton"
	_close_button.focus_mode = Control.FOCUS_NONE
	_close_button.pressed.connect(close)
	add_child(_close_button)
	resized.connect(_relayout)


func open() -> void:
	if _tween:
		_tween.kill()
	closing = false
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = true
	_relayout()
	if is_inside_tree():
		grab_focus()
		if animate:
			pivot_offset = size * 0.5
			modulate.a = 0.0
			scale = Vector2(0.92, 0.92)
			_tween = create_tween().set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
			_tween.tween_property(self, "modulate:a", 1.0, 0.18)
			_tween.tween_property(self, "scale", Vector2.ONE, 0.18)
			return
	modulate.a = 1.0
	scale = Vector2.ONE


func close() -> void:
	if not visible or closing:
		return
	if animate and is_inside_tree():
		closing = true
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		closed.emit()
		if _tween:
			_tween.kill()
		pivot_offset = size * 0.5
		_tween = create_tween().set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
		_tween.tween_property(self, "modulate:a", 0.0, 0.12)
		_tween.tween_property(self, "scale", Vector2(0.92, 0.92), 0.12)
		_tween.chain().tween_callback(func() -> void:
			closing = false
			visible = false
			modulate.a = 1.0
			scale = Vector2.ONE)
		return
	visible = false
	closed.emit()


func set_view(v: String) -> void:
	if not VIEWS.has(v):
		return
	view = v
	for k in _view_buttons:
		(_view_buttons[k] as Button).set_pressed_no_signal(k == v)
	_relayout()


func _relayout() -> void:
	_lay = layout(size, view)
	var panel: Rect2 = _lay["panel"]
	var pad: float = _lay["pad"]
	var hy := panel.position.y + pad
	var hh: float = _lay["header_h"]
	var x := panel.end.x - pad
	for b in [_close_button, _full_button]:
		var s: Vector2 = b.get_combined_minimum_size()
		x -= s.x
		b.position = Vector2(x, hy + (hh - s.y) * 0.5)
		b.size = s
		x -= 8.0
	var total := 0.0
	for v in VIEWS:
		total += (_view_buttons[v] as Button).get_combined_minimum_size().x + 6.0
	var bx: float = panel.get_center().x - total * 0.5
	for v in VIEWS:
		var b: Button = _view_buttons[v]
		var s: Vector2 = b.get_combined_minimum_size()
		b.position = Vector2(bx, hy + (hh - s.y) * 0.5)
		b.size = s
		bx += s.x + 6.0
	queue_redraw()


## True when the event was a key press this overlay consumed (all keys while open).
func _key_event(event: InputEvent) -> bool:
	if not visible or closing or not (event is InputEventKey):
		return false
	var k := event as InputEventKey
	if k.pressed and not k.echo and (k.keycode == KEY_ESCAPE or k.keycode == KEY_F1):
		close()
	return true


func _input(event: InputEvent) -> void:
	if _key_event(event) and is_inside_tree():
		get_viewport().set_input_as_handled()


func _unhandled_input(event: InputEvent) -> void:
	_key_event(event)


func _gui_input(event: InputEvent) -> void:
	if _key_event(event):
		accept_event()
		return
	if closing:
		return
	if event is InputEventMouseButton and event.pressed and (event.button_index == MOUSE_BUTTON_LEFT or event.button_index == MOUSE_BUTTON_RIGHT):
		close()
		accept_event()


# ---------------------------------------------------------------- drawing

func _flat(name: String, type: String, fallback: Color) -> Color:
	var sb := get_theme_stylebox(name, type)
	if sb is StyleBoxFlat:
		return (sb as StyleBoxFlat).bg_color
	return fallback


func _pal() -> Dictionary:
	var p := {}
	var card := get_theme_stylebox("panel", "Card")
	p["ink"] = (card as StyleBoxFlat).border_color if card is StyleBoxFlat else Color("0e1117")
	p["panel"] = _flat("panel", "Card", Color("1f2430"))
	p["face"] = _flat("normal", "Button", Color("3a4256"))
	p["accent"] = _flat("pressed", "Button", Color("f2b84b"))
	p["text"] = get_theme_color("font_color", "Label")
	p["dim"] = get_theme_color("font_color", "DimLabel")
	p["on_accent"] = get_theme_color("font_pressed_color", "Button")
	var acc: Color = p["accent"]
	var cats := {"draw": acc, "other": (p["face"] as Color).lerp(p["text"], 0.45)}
	for c in CAT_HUE:
		cats[c] = Color.from_hsv(fposmod(acc.h + CAT_HUE[c], 1.0), clampf(acc.s, 0.4, 0.55), 0.95)
	p["cats"] = cats
	return p


func _on(face: Color, pal: Dictionary) -> Color:
	return pal["ink"] if face.get_luminance() > 0.4 else pal["text"]


func _cap_style(face: Color, ink: Color, pressed_in: bool) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = face
	sb.border_color = ink
	sb.set_border_width_all(2 if size.x < 1400 else 3)
	sb.set_corner_radius_all(4)
	sb.shadow_color = ink
	sb.shadow_size = 0 if pressed_in else 1
	sb.shadow_offset = Vector2(0, 0 if pressed_in else 3)
	return sb


func _text_in(font: Font, text: String, rect: Rect2, fs: int, color: Color) -> void:
	var ss := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
	var f := fs
	while ss.x > rect.size.x - 4.0 and f > 8:
		f -= 1
		ss = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, f)
	var pos := Vector2(rect.position.x + (rect.size.x - ss.x) * 0.5, rect.position.y + (rect.size.y - ss.y) * 0.5 + font.get_ascent(f))
	draw_string(font, pos.round(), text, HORIZONTAL_ALIGNMENT_LEFT, -1, f, color)


func _draw() -> void:
	if _lay.is_empty():
		_lay = layout(size, view)
	var pal := _pal()
	var ink: Color = pal["ink"]
	var cats: Dictionary = pal["cats"]
	var font := get_theme_default_font()
	var base_fs := get_theme_default_font_size()
	var panel: Rect2 = _lay["panel"]
	var pad: float = _lay["pad"]
	var fs := int(_lay["fs"])
	if dim_alpha > 0.0:
		draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, dim_alpha))
	var card := get_theme_stylebox("panel", "Card")
	if card_alpha < 1.0 and card is StyleBoxFlat:
		var sbf := card.duplicate() as StyleBoxFlat
		sbf.bg_color = Color(sbf.bg_color, sbf.bg_color.a * card_alpha)
		sbf.shadow_size = 0  # an opaque shadow would fill in under the see-through card
		card = sbf
	draw_style_box(card, panel)
	# Title
	var ty := panel.position.y + pad + 30.0
	draw_string(font, Vector2(panel.position.x + pad, ty), "Controls", HORIZONTAL_ALIGNMENT_LEFT, -1, int(base_fs * 1.5), pal["text"])
	var tw := font.get_string_size("Controls", HORIZONTAL_ALIGNMENT_LEFT, -1, int(base_fs * 1.5)).x
	draw_string(font, Vector2(panel.position.x + pad + tw + 14.0, ty), _title_dim, HORIZONTAL_ALIGNMENT_LEFT, -1, maxi(11, base_fs - 3), pal["dim"])
	var bound := {}
	for b in bindings(view):
		bound[b["key"]] = b["cat"]
		if view == "ctrl" and (b["key"] as String).begins_with("Shift+"):
			bound[(b["key"] as String).substr(6)] = b["cat"]
	if view == "mouse":
		_draw_mouse(pal, font, fs)
	else:
		var keys: Dictionary = _lay["keys"]
		var inset := maxf(1.5, float(_lay["u"]) * 0.04)
		for k in keys:
			var r: Rect2 = (keys[k] as Rect2).grow(-inset)
			r.size.y -= 2.0
			var face: Color = pal["face"]
			var txt: Color = pal["dim"]
			if view == "ctrl" and (k == "LCtrl" or k == "RCtrl"):
				face = cats["files"]
				txt = _on(face, pal)
			elif bound.has(k):
				face = cats[bound[k]]
				txt = _on(face, pal)
			else:
				face = (pal["panel"] as Color).lerp(face, 0.55)
			draw_style_box(_cap_style(face, ink, false), r)
			var cap: String = CAPS.get(k, k)
			if k == "Space" and bound.has(k):
				cap = "Space"
			if cap != "":
				_text_in(font, cap, Rect2(r.position, r.size - Vector2(0, 3)), clampi(int(float(_lay["u"]) * 0.3), 10, 18), txt)
	# Leaders, dots, labels
	for c in _lay["callouts"]:
		var col: Color = cats[c["cat"]]
		draw_line(c["from"], c["to"], ink, 5.0, true)
		draw_line(c["from"], c["to"], col, 2.0, true)
		draw_circle(c["to"], 5.0, ink)
		draw_circle(c["to"], 3.0, col)
	for c in _lay["callouts"]:
		var col: Color = cats[c["cat"]]
		var sb := StyleBoxFlat.new()
		sb.bg_color = (pal["panel"] as Color).lerp(col, 0.18)
		sb.border_color = col
		sb.set_border_width_all(2)
		sb.set_corner_radius_all(4)
		draw_style_box(sb, c["rect"])
		_text_in(font, c["text"], c["rect"], fs, pal["text"])
	# Legend
	var items := []
	for cat in CAT_ORDER:
		if view == "keys" or view == "mouse" or cat == "files":
			items.append([CAT_NAMES[cat], cats[cat]])
	if view == "ctrl":
		items.append(["Hold Ctrl, then the key", cats["files"]])
	var lfs := maxi(11, base_fs - 2)
	var widths := []
	var total := 0.0
	for it in items:
		var w := font.get_string_size(it[0], HORIZONTAL_ALIGNMENT_LEFT, -1, lfs).x + 28.0
		widths.append(w)
		total += w + 18.0
	var lx := panel.get_center().x - (total - 18.0) * 0.5
	var ly: float = _lay["legend_y"]
	for i in items.size():
		var sw := Rect2(lx, ly - 8.0, 16, 16)
		draw_style_box(_cap_style(items[i][1], ink, true), sw)
		draw_string(font, Vector2(lx + 24.0, ly + lfs * 0.35), items[i][0], HORIZONTAL_ALIGNMENT_LEFT, -1, lfs, pal["text"])
		lx += widths[i] + 18.0
	var fw := font.get_string_size(FOOTER, HORIZONTAL_ALIGNMENT_LEFT, -1, lfs).x
	draw_string(font, Vector2(panel.get_center().x - fw * 0.5, _lay["footer_y"]), FOOTER, HORIZONTAL_ALIGNMENT_LEFT, -1, lfs, pal["dim"])


func _draw_mouse(pal: Dictionary, font: Font, _fs: int) -> void:
	var ink: Color = pal["ink"]
	var cats: Dictionary = pal["cats"]
	var m: Rect2 = _lay["mouse_rect"]
	var face: Color = pal["face"]
	var sb := _cap_style(face, ink, false)
	sb.set_corner_radius_all(int(m.size.x * 0.42))
	sb.corner_radius_bottom_left = int(m.size.x * 0.34)
	sb.corner_radius_bottom_right = int(m.size.x * 0.34)
	draw_style_box(sb, m)
	var bh := m.size.y * 0.42
	var lb := Rect2(m.position + Vector2(5, 5), Vector2(m.size.x * 0.5 - 7.0, bh))
	var rb := Rect2(m.position + Vector2(m.size.x * 0.5 + 2.0, 5), Vector2(m.size.x * 0.5 - 7.0, bh))
	var bs := _cap_style(cats["draw"], ink, false)
	bs.set_corner_radius_all(6)
	bs.corner_radius_top_left = int(m.size.x * 0.4)
	draw_style_box(bs, lb)
	var rs := _cap_style(cats["other"], ink, false)
	rs.set_corner_radius_all(6)
	rs.corner_radius_top_right = int(m.size.x * 0.4)
	draw_style_box(rs, rb)
	var ws := _cap_style(cats["view"], ink, false)
	ws.set_corner_radius_all(6)
	draw_style_box(ws, Rect2(m.position + Vector2(m.size.x * 0.5 - m.size.x * 0.06, m.size.y * 0.05), Vector2(m.size.x * 0.12, m.size.y * 0.2)))


func _notification(what: int) -> void:
	if what == NOTIFICATION_THEME_CHANGED:
		queue_redraw()
	elif what == NOTIFICATION_VISIBILITY_CHANGED and visible:
		_relayout()
