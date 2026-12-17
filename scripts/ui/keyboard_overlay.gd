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
const KB_UNITS := Vector2(18.4, 6.85)
const FOOTER := "Command line on: type aliases like L, TR, MI then Space. Typed input: 3,4  @2,0  @5<45  12*2"

## One row per binding. Ctrl-set keys are the letter pressed with Ctrl ("Shift+S" = Ctrl+Shift+S).
## Mouse-set keys are pseudo ids; "side" says which column the callout sits in.
const BINDINGS := [
	{"key": "V", "label": "Pointer", "cat": "draw", "set": "keys"},
	{"key": "L", "label": "Line", "cat": "draw", "set": "keys"},
	{"key": "A", "label": "Arc", "cat": "draw", "set": "keys"},
	{"key": "C", "label": "Circle", "cat": "draw", "set": "keys"},
	{"key": "B", "label": "Rectangle", "cat": "draw", "set": "keys"},
	{"key": "S", "label": "Spline", "cat": "draw", "set": "keys"},
	{"key": "N", "label": "Polygon", "cat": "draw", "set": "keys"},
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
	{"key": "MMB2", "label": "MMB×2: zoom fit", "cat": "view", "set": "mouse", "side": "R"},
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
## Keys whose label goes below although they sit high.
const BOTTOM_KEYS := ["Del"]
const ROW_Y := [0.0, 1.25, 2.25, 3.35, 4.6, 5.85]
const NAV := [["Ins", 15.4, 1.25], ["Home", 16.4, 1.25], ["PgUp", 17.4, 1.25], ["Del", 15.4, 2.25], ["End", 16.4, 2.25], ["PgDn", 17.4, 2.25]]
const CAPS := {"Back": "Bksp", "LShift": "Shift", "RShift": "Shift", "LCtrl": "Ctrl", "RCtrl": "Ctrl", "LAlt": "Alt", "RAlt": "Alt", "LWin": "Win", "RWin": "Win", "Space": ""}
## The card is this fraction of the full-window panel size, centered.
const CARD_SCALE := 0.86
## Keycap inset inside its grid cell (units): the gaps left are the leader channels.
const CAP_INS := 0.2
## Leader track offset inside a channel, route turn penalty, penalty for the non-preferred side (units).
const TRK := 0.135
const TURN := 8.0
const SIDE_BIAS := 2.0
## Leader routing costs (units of length): passing over an unmapped key is fine but a gutter is
## nicer; passing over a mapped (tinted) key, crossing another leader (sharing a grid node) or
## running along another leader are near-hard. HIST_COST is added to a node each pass it stays
## contested. ROUTE_PASSES bounds the rip-up-and-reroute passes.
const UNMAPPED_COST := 1.0
const MAPPED_COST := 40.0
const CROSS_COST := 60.0
const OVERLAP_COST := 300.0
const HIST_COST := 20.0
const ROUTE_PASSES := 8
## Pitch of the jog tracks between the keyboard edge and a label lane (pixels). The lane grows by
## one pitch per track the labels need, so there is no fixed track limit.
const TRACK_P := 6.0
## Leaders that still cross or pass over a mapped key take these colors instead (layout "alt").
const ALT_COLORS := [Color("ff5c7a"), Color("4fd8ff"), Color("f4f4f4"), Color("ffa53d"), Color("b28dff"), Color("7dff8a")]

static var _route_cache := {}
var view := "keys"
var _lay := {}
var _view_buttons := {}
var _title_dim: String = "Hold F1 to peek · double-tap F1 to keep it open · Esc closes"
## F1 behavior: holding F1 shows the overlay and letting go hides it; a second tap within
## DOUBLE_TAP_MS latches it open, and the next F1 (or Esc, or a click) closes it.
const DOUBLE_TAP_MS := 300
## True when the overlay stays open after F1 is let go (double-tap, the help icon, HELP).
var latched := false
var _last_f1_ms := -100000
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
	return text.length() * fs * 0.54 + 12.0


## Thin box around an axis-aligned segment (grown by g on every side).
static func _seg_box(a: Vector2, b: Vector2, g: float) -> Rect2:
	return Rect2(minf(a.x, b.x) - g, minf(a.y, b.y) - g, absf(a.x - b.x) + 2.0 * g, absf(a.y - b.y) + 2.0 * g)


## True when two axis-aligned segments touch or come within clr of each other.
static func segs_conflict(a: Vector2, b: Vector2, c: Vector2, d: Vector2, clr := 0.0) -> bool:
	return _seg_box(a, b, clr * 0.5 + 0.01).intersects(_seg_box(c, d, clr * 0.5 + 0.01))


## True when the segment passes through the rect (grown by g).
static func seg_hits_rect(a: Vector2, b: Vector2, r: Rect2, g := 0.0) -> bool:
	return _seg_box(a, b, 0.01).intersects(r.grow(g))


## Callout id used as the key of the baked routes.
static func _bid(b: Dictionary) -> String:
	return "%s|%s" % [b["key"], b["set"]]


## Keycap rect inside its grid cell (units); the gaps between caps are the leader channels.
static func caps_units() -> Dictionary:
	var d := {}
	var cells := _key_units()
	for k in cells:
		d[k] = (cells[k] as Rect2).grow(-CAP_INS)
	return d


## Static routing graph of a view (keycap channels), in key units. Cached per view.
static func _graph(view_name: String) -> Dictionary:
	if not _route_cache.has(view_name):
		_route_cache[view_name] = _build_graph(view_name)
	return _route_cache[view_name]


## Which side (true = above the keyboard) each binding's label goes: top rows up, bottom rows down.
static func _row_of(cell: Rect2) -> int:
	for r in ROW_Y.size():
		if absf(ROW_Y[r] - cell.position.y) < 0.01:
			return r
	return -1


static func side_up(b: Dictionary) -> bool:
	var cell := _rect_for(_key_units(), b["key"])
	var row := _row_of(cell)
	return (cell.get_center().y < 2.75 or (row == 2 and cell.get_center().x < 7.5)) and not BOTTOM_KEYS.has(b["key"])


## Unit x of a binding's dot (repeat bindings on one key shift sideways).
static func dot_xs(view_name: String) -> Dictionary:
	var d := {}
	var seen := {}
	var cells := _key_units()
	for b in bindings(view_name):
		var cell := _rect_for(cells, b["key"])
		var n: int = seen.get(cell.position, 0)
		seen[cell.position] = n + 1
		d[_bid(b)] = snappedf(cell.get_center().x + (0.0 if n == 0 else (0.22 if n % 2 == 1 else -0.22)), 0.001)
	return d


static func _tracks(c: float, half: float) -> Array:
	var t := [c - TRK, c, c + TRK]
	if half >= 0.32:
		t.append_array([c - 2.0 * TRK, c + 2.0 * TRK])
	return t


## Keys drawn tinted in a view (base key names) -> category.
static func mapped_keys(view_name: String) -> Dictionary:
	var d := {}
	for b in bindings(view_name):
		var k: String = b["key"]
		d[k.get_slice("+", k.get_slice_count("+") - 1)] = b["cat"]
	return d


static func _build_graph(view_name: String) -> Dictionary:
	var cells := _key_units()
	var mk := mapped_keys(view_name)
	var caps := []
	var cap_keys := []
	var cap_mapped := PackedByteArray()
	for k in cells:
		caps.append((cells[k] as Rect2).grow(-CAP_INS + 0.03))
		cap_keys.append(k)
		cap_mapped.append(1 if mk.has(k) else 0)
	var bs := bindings(view_name)
	# Dots: up dot near the cap's top, down dot near its bottom; repeat bindings on a key shift sideways.
	var items := []
	var seen := {}
	for b in bs:
		var cell := _rect_for(cells, b["key"])
		var n: int = seen.get(cell.position, 0)
		seen[cell.position] = n + 1
		var ax := cell.get_center().x + (0.0 if n == 0 else (0.22 if n % 2 == 1 else -0.22))
		var row := _row_of(cell)
		var kk: String = b["key"]
		var base := kk.get_slice("+", kk.get_slice_count("+") - 1)
		items.append({"id": _bid(b), "cell": cell, "ax": snappedf(ax, 0.001), "row": row, "up": side_up(b), "ci": cap_keys.find(base)})
	# Coordinates of the routing grid: bound-key centers, the gaps between caps, and the row gutters.
	var xset := {}
	var yset := {0.0: true, KB_UNITS.y: true}
	var x := 0.0
	var bx := [0.0]
	for r in ROWS.size():
		x = 0.0
		for e in ROWS[r]:
			if e[0] == "":
				xset[snappedf(x + e[1] * 0.5, 0.001)] = true
			x += e[1]
			bx.append(x)
	for nv in NAV:
		bx.append(nv[1])
		bx.append(nv[1] + 1.0)
	bx.append(15.2)
	var anchors := []
	for it in items:
		if not anchors.has(it["ax"]):
			anchors.append(it["ax"])
	var kept: Array = anchors.duplicate()
	var cand := []
	for v in bx:
		cand.append_array(_tracks(v, 0.0))
	for k in xset:
		cand.append(k)
	cand.sort()
	for t in cand:
		var tt := snappedf(t, 0.001)
		var ok := true
		for kx in kept:
			if absf(kx - tt) < 0.13:
				ok = false
				break
		if ok:
			kept.append(tt)
	xset = {}
	for k in kept:
		xset[k] = true
	for r in ROW_Y.size() - 1:
		var lo: float = ROW_Y[r] + 1.0
		var hi: float = ROW_Y[r + 1]
		for t in _tracks((lo + hi) * 0.5, (hi - lo) * 0.5 + CAP_INS):
			yset[snappedf(t, 0.001)] = true
	var xs: Array = xset.keys()
	xs.sort()
	var ys: Array = yset.keys()
	ys.sort()
	var nx := xs.size()
	var ny := ys.size()
	# Which caps a vertical line at x / a horizontal line at y can touch.
	var xcaps := []
	for xv in xs:
		var l := []
		for ci in caps.size():
			var c: Rect2 = caps[ci]
			if c.position.x < xv and xv < c.end.x:
				l.append(ci)
		xcaps.append(l)
	var ycaps := []
	for yv in ys:
		var l := []
		for ci in caps.size():
			var c: Rect2 = caps[ci]
			if c.position.y < yv and yv < c.end.y:
				l.append(ci)
		ycaps.append(l)
	# Edge tables: -1 no edge, 0 a free edge, ci + 1 the edge passes over cap ci (a mapped cap wins).
	var blocked := PackedByteArray()
	blocked.resize(nx * ny)
	var hcap := PackedInt32Array()  # edge (ix,iy)-(ix+1,iy)
	var vcap := PackedInt32Array()  # edge (ix,iy)-(ix,iy+1)
	hcap.resize(nx * ny)
	vcap.resize(nx * ny)
	hcap.fill(-1)
	vcap.fill(-1)
	for ix in nx:
		for iy in ny:
			var id := ix * ny + iy
			for ci in xcaps[ix]:
				if (caps[ci] as Rect2).position.y < ys[iy] and ys[iy] < (caps[ci] as Rect2).end.y:
					blocked[id] = 1
			if ix + 1 < nx and iy > 0 and iy < ny - 1:
				var hit := 0
				for ci in ycaps[iy]:
					var c: Rect2 = caps[ci]
					if c.position.x < xs[ix + 1] and xs[ix] < c.end.x and (hit == 0 or cap_mapped[ci] == 1):
						hit = ci + 1
				hcap[id] = hit
			if iy + 1 < ny:
				var hit2 := 0
				for ci in xcaps[ix]:
					var c: Rect2 = caps[ci]
					if c.position.y < ys[iy + 1] and ys[iy] < c.end.y and (hit2 == 0 or cap_mapped[ci] == 1):
						hit2 = ci + 1
				vcap[id] = hit2
	# Start nodes: the nearest track above / below each key's cap.
	for it in items:
		var cell: Rect2 = it["cell"]
		var ix := xs.find(it["ax"])
		var iu := 0
		var idn := ny - 1
		if it["row"] > 0:
			for iy in ny:
				if ys[iy] < cell.position.y + CAP_INS - 0.001:
					iu = iy
		if it["row"] < ROW_Y.size() - 1 or cell.position.y < float(ROW_Y[ROW_Y.size() - 1]) - 0.01:
			for iy in range(ny - 1, -1, -1):
				if ys[iy] > cell.end.y - CAP_INS + 0.001:
					idn = iy
		it["ix"] = ix
		it["iu"] = iu
		it["id_"] = idn
	return {"xs": xs, "ys": ys, "hcap": hcap, "vcap": vcap, "blocked": blocked, "items": items, "nx": nx, "ny": ny,
		"cap_keys": cap_keys, "cap_mapped": cap_mapped}


## Routes of a view with every port free (pixel independent, cached).
static func routes(view_name: String) -> Dictionary:
	var key := view_name + "#routes"
	if not _route_cache.has(key):
		var goals := {}
		for b in bindings(view_name):
			goals[_bid(b)] = [-1000.0, 1000.0]
		_route_cache[key] = route_items(view_name, goals)
	return _route_cache[key]


## Routes every binding of a view to a port on the keyboard's top or bottom edge inside its goal
## span. goals: {id: [gl, gr]} (unit x range). Cost-based: length and turns are cheap, passing over
## an unmapped key costs a little, passing over a mapped (tinted) key or sharing a grid node with
## another leader (a crossing) costs a lot. Negotiated rip-up and reroute: every pass reroutes each
## leader against the others, and nodes that stay contested get dearer each pass.
## Returns {routes: {id: {pts, up, over}}, fails, bad} (bad = crossings + mapped-key passes left).
static func route_items(view_name: String, goals: Dictionary) -> Dictionary:
	var g := _graph(view_name)
	var items := []
	for it0 in g["items"]:
		if goals.has(it0["id"]):
			var it: Dictionary = it0.duplicate()
			it["gl"] = goals[it0["id"]][0]
			it["gr"] = goals[it0["id"]][1]
			items.append(it)
	items.sort_custom(func(a, c): return _hard(a) < _hard(c))
	var nn: int = g["nx"] * g["ny"]
	var use := PackedInt32Array()
	use.resize(nn)
	var euse := PackedInt32Array()
	euse.resize(nn * 2)
	var hist := PackedFloat32Array()
	hist.resize(nn)
	var cur := {}
	var best := {}
	var best_bad := 1 << 30
	for _pass in ROUTE_PASSES:
		for it in items:
			var id: String = it["id"]
			if cur.has(id):
				_mark(cur[id], use, euse, -1)
				cur.erase(id)
			var r := _route_one(it, g, use, euse, hist)
			if not r.is_empty():
				cur[id] = r
				_mark(r, use, euse, 1)
		var bad := (items.size() - cur.size()) * 1000
		for n in nn:
			if use[n] > 1:
				bad += use[n] - 1
				hist[n] += HIST_COST
		for id in cur:
			bad += int(cur[id]["over"])
		if bad < best_bad:
			best_bad = bad
			best = cur.duplicate()
		if bad == 0:
			break
	var out := {}
	for id in best:
		out[id] = {"pts": best[id]["pts"], "up": best[id]["up"], "over": best[id]["over"]}
	return {"routes": out, "fails": items.size() - best.size(), "bad": best_bad}


static func _mark(r: Dictionary, use: PackedInt32Array, euse: PackedInt32Array, d: int) -> void:
	for n in r["nodes"]:
		use[n] += d
	for e in r["edges"]:
		euse[e] += d


static func _hard(it: Dictionary) -> float:
	var r: int = it["row"]
	return float(r if it["up"] else ROW_Y.size() - 1 - r) * 100.0 + it["ax"]


## A* over the track grid (state = node and heading, so turns can cost). Starts on the gutter node
## just above or below the key; ends on the top or bottom edge (the non-preferred side costs
## SIDE_BIAS). Returns {pts, up, nodes, edges, over} or {} when no path exists.
static func _route_one(it: Dictionary, g: Dictionary, use: PackedInt32Array, euse: PackedInt32Array, hist: PackedFloat32Array) -> Dictionary:
	var xs: Array = g["xs"]
	var ys: Array = g["ys"]
	var nx: int = g["nx"]
	var ny: int = g["ny"]
	var hcap: PackedInt32Array = g["hcap"]
	var vcap: PackedInt32Array = g["vcap"]
	var blocked: PackedByteArray = g["blocked"]
	var cap_mapped: PackedByteArray = g["cap_mapped"]
	var nn := nx * ny
	var ns := nn * 4
	var ix: int = it["ix"]
	var own: int = it["ci"]
	var top_y: float = ys[0]
	var bot_y: float = ys[ny - 1]
	var bu := 0.0 if it["up"] else SIDE_BIAS
	var bd := SIDE_BIAS if it["up"] else 0.0
	var gl: float = it["gl"]
	var gr: float = it["gr"]
	var dist := PackedFloat64Array()
	dist.resize(ns + nn)
	dist.fill(INF)
	var prev := PackedInt32Array()
	prev.resize(ns + nn)
	prev.fill(-1)
	var done := PackedByteArray()
	done.resize(ns + nn)
	var hf := PackedFloat64Array()
	var hs := PackedInt32Array()
	for s in [[it["iu"], 0], [it["id_"], 1]]:
		var node: int = ix * ny + s[0]
		var st: int = node * 4 + s[1]
		var c0: float = use[node] * CROSS_COST + hist[node]
		if c0 < dist[st]:
			dist[st] = c0
			_hpush(hf, hs, c0 + minf(absf(float(ys[s[0]]) - top_y) + bu, absf(bot_y - float(ys[s[0]])) + bd), st)
	var goal := -1
	var dxs := [0, 0, -1, 1]
	var dys := [-1, 1, 0, 0]
	while hs.size() > 0:
		var st := _hpop(hf, hs)
		if done[st] == 1:
			continue
		done[st] = 1
		if st >= ns:
			goal = st
			break
		var node := st >> 2
		var d := st & 3
		var cx := node / ny
		var cy := node % ny
		var gc: float = dist[st]
		if (cy == 0 or cy == ny - 1) and xs[cx] >= gl - 0.001 and xs[cx] <= gr + 0.001:
			var t := ns + node
			var tc := gc + (bu if cy == 0 else bd)
			if tc < dist[t]:
				dist[t] = tc
				prev[t] = st
				_hpush(hf, hs, tc, t)
			continue
		for nd in 4:
			var nxi: int = cx + dxs[nd]
			var nyi: int = cy + dys[nd]
			if nxi < 0 or nxi >= nx or nyi < 0 or nyi >= ny:
				continue
			var cap := -1
			var e := 0
			match nd:
				0:
					e = cx * ny + nyi
					cap = vcap[e]
					e += nn
				1:
					e = cx * ny + cy
					cap = vcap[e]
					e += nn
				2:
					e = nxi * ny + cy
					cap = hcap[e]
				3:
					e = cx * ny + cy
					cap = hcap[e]
			if cap < 0:
				continue
			var nnode := nxi * ny + nyi
			if blocked[nnode] == 1:
				continue
			var step := absf(float(ys[nyi]) - float(ys[cy])) + absf(float(xs[nxi]) - float(xs[cx]))
			if nd != d:
				step += TURN
			if cap > 0:
				step += MAPPED_COST if (cap_mapped[cap - 1] == 1 and cap - 1 != own) else UNMAPPED_COST
			step += use[nnode] * CROSS_COST + hist[nnode] + euse[e] * OVERLAP_COST
			var ng := gc + step
			var nst := nnode * 4 + nd
			if ng < dist[nst]:
				dist[nst] = ng
				prev[nst] = st
				var ry := float(ys[nyi])
				var hx := maxf(0.0, maxf(gl - float(xs[nxi]), float(xs[nxi]) - gr))
				_hpush(hf, hs, ng + hx + minf(ry - top_y + bu, bot_y - ry + bd), nst)
	if goal < 0:
		return {}
	var nodes := PackedInt32Array()
	var cur := prev[goal]
	while cur >= 0:
		nodes.insert(0, cur >> 2)
		cur = prev[cur]
	var edges := PackedInt32Array()
	var over := 0
	for i in range(1, nodes.size()):
		var a := nodes[i - 1]
		var b := nodes[i]
		var e := 0
		var cap := 0
		if a / ny == b / ny:
			e = mini(a, b)
			cap = vcap[e]
			e += nn
		else:
			e = mini(a, b)
			cap = hcap[e]
		edges.append(e)
		if cap > 0 and cap_mapped[cap - 1] == 1 and cap - 1 != own:
			over += 1
	var cell: Rect2 = it["cell"]
	var first_y: float = ys[nodes[0] % ny]
	var up_first: bool = first_y < cell.position.y + 0.5
	var pts := [Vector2(it["ax"], cell.position.y + (0.3 if up_first else 0.7))]
	for nd in nodes:
		var p := Vector2(xs[nd / ny], ys[nd % ny])
		if pts.size() >= 2:
			var a: Vector2 = pts[pts.size() - 2]
			var b: Vector2 = pts[pts.size() - 1]
			if (is_equal_approx(a.x, b.x) and is_equal_approx(b.x, p.x)) or (is_equal_approx(a.y, b.y) and is_equal_approx(b.y, p.y)):
				pts[pts.size() - 1] = p
				continue
		if pts.size() == 1 and is_equal_approx(pts[0].x, p.x):
			pts.append(p)
			continue
		pts.append(p)
	var last: Vector2 = pts[pts.size() - 1]
	return {"pts": pts, "up": last.y < KB_UNITS.y * 0.5, "nodes": nodes, "edges": edges, "over": over}

static func _hpush(hf: PackedFloat64Array, hs: PackedInt32Array, f: float, s: int) -> void:
	hf.append(f)
	hs.append(s)
	var i := hf.size() - 1
	while i > 0:
		var p := (i - 1) >> 1
		if hf[p] <= hf[i]:
			break
		var tf := hf[p]
		hf[p] = hf[i]
		hf[i] = tf
		var ts := hs[p]
		hs[p] = hs[i]
		hs[i] = ts
		i = p


static func _hpop(hf: PackedFloat64Array, hs: PackedInt32Array) -> int:
	var top := hs[0]
	var n := hf.size() - 1
	hf[0] = hf[n]
	hs[0] = hs[n]
	hf.resize(n)
	hs.resize(n)
	var i := 0
	while true:
		var l := 2 * i + 1
		var r := l + 1
		var m := i
		if l < n and hf[l] < hf[m]:
			m = l
		if r < n and hf[r] < hf[m]:
			m = r
		if m == i:
			break
		var tf := hf[m]
		hf[m] = hf[i]
		hf[i] = tf
		var ts := hs[m]
		hs[m] = hs[i]
		hs[i] = ts
		i = m
	return top


## Packs boxes left to right with the smallest total displacement from their desired left edges
## (clusters of touching boxes are centered on their wanted spots). Returns the lefts, or [] if
## they do not fit between lo and hi.
static func _pack(want: Array, ws: Array, lo: float, hi: float, gap: float) -> Array:
	var n := want.size()
	var blocks := []  # {first, last, left}
	for i in n:
		blocks.append({"first": i, "last": i, "left": want[i]})
		while true:
			var m := blocks.size()
			var cur: Dictionary = blocks[m - 1]
			var l_clamped := clampf(cur["left"], lo, maxf(lo, hi - _span(ws, cur["first"], cur["last"], gap)))
			cur["left"] = l_clamped
			if m < 2:
				break
			var prev: Dictionary = blocks[m - 2]
			if prev["left"] + _span(ws, prev["first"], prev["last"], gap) + gap <= cur["left"] + 0.001:
				break
			# merge: optimal start is the mean of (want_k - offset_k) over the merged members
			var f: int = prev["first"]
			var sum := 0.0
			var off := 0.0
			for k in range(f, i + 1):
				sum += want[k] - off
				off += ws[k] + gap
			blocks.pop_back()
			blocks.pop_back()
			blocks.append({"first": f, "last": i, "left": sum / float(i - f + 1)})
	var ls := []
	for bk in blocks:
		var x: float = bk["left"]
		for k in range(bk["first"], bk["last"] + 1):
			ls.append(x)
			x += ws[k] + gap
	if n > 0 and (ls[0] < lo - 0.01 or ls[n - 1] + ws[n - 1] > hi + 0.01):
		return []
	return ls


static func _span(ws: Array, first: int, last: int, gap: float) -> float:
	var t := 0.0
	for k in range(first, last + 1):
		t += ws[k] + gap
	return t - gap


## Everything the draw needs, in overlay pixels. Pure: depends only on size and view.
static func layout(size: Vector2, view_name := "keys") -> Dictionary:
	var m := clampf(size.x * 0.012, 8.0, 20.0)
	var full := Rect2(m, m, size.x - 2.0 * m, size.y - 2.0 * m)
	var psize := full.size * CARD_SCALE
	var panel := Rect2(full.get_center() - psize * 0.5, psize)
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


static func _tail(port: Vector2, ax: float, near: float, t: int, dir: float) -> Array:
	if is_equal_approx(ax, port.x):
		return [Vector2(ax, near)]
	var ty := (port.y - (4.0 + t * TRACK_P)) if dir < 0.0 else (port.y + 4.0 + t * TRACK_P)
	return [Vector2(port.x, ty), Vector2(ax, ty), Vector2(ax, near)]


static func _tails_conflict(pa: Vector2, ta: Array, pb: Vector2, tb: Array) -> bool:
	var a := pa
	for q in ta:
		var b := pb
		for p in tb:
			if segs_conflict(a, q, b, p, 4.5):
				return true
			b = p
		a = q
	return false


## One lane of labels beyond a keyboard edge. ports: [{port: Vector2, w: float}] (keyboard frame).
## Labels keep the left-to-right order of their ports, are packed near them, and every leader is
## port -> jog along a corridor track -> straight leg up to its label. Tracks are layered so that
## leaders never touch. Returns {rects: [Rect2], tails: [Array], edge} or {} when it cannot be done.
static func _place_lane(ports: Array, lo: float, hi: float, kb_h: float, dir: float, lh: float) -> Dictionary:
	var n := ports.size()
	if n == 0:
		return {"rects": [], "tails": [], "edge": 0.0}
	var order := range(n)
	order.sort_custom(func(a, c): return (ports[a]["port"] as Vector2).x < (ports[c]["port"] as Vector2).x)
	var ws := []
	var want := []
	for k in order:
		ws.append(ports[k]["w"])
		want.append((ports[k]["port"] as Vector2).x - ports[k]["w"] * 0.5)
	var ls := _pack(want, ws, lo, hi, 6.0)
	if ls.is_empty():
		return {}
	var ax := []
	var pp := []
	for i in n:
		var p: Vector2 = ports[order[i]]["port"]
		pp.append(p)
		ax.append(clampf(p.x, ls[i] + 10.0, ls[i] + ws[i] - 10.0))
	var straight := []
	for i in n:
		straight.append(is_equal_approx(ax[i], pp[i].x))
	var prov := 4.0 + 6.0 * TRACK_P + 3.0
	var near_p: float = -prov if dir < 0.0 else kb_h + prov
	var forced := []
	var either := []
	for i in n:
		for j in range(i + 1, n):
			var ti0 := _tail(pp[i], ax[i], near_p, 0, dir)
			var ti1 := _tail(pp[i], ax[i], near_p, 1, dir)
			var tj0 := _tail(pp[j], ax[j], near_p, 0, dir)
			var tj1 := _tail(pp[j], ax[j], near_p, 1, dir)
			if straight[i] or straight[j]:
				if _tails_conflict(pp[i], ti0, pp[j], tj0) and _tails_conflict(pp[i], ti1, pp[j], tj1):
					return {}
				continue
			if not _tails_conflict(pp[i], ti0, pp[j], tj0):
				continue
			var ok01 := not _tails_conflict(pp[i], ti0, pp[j], tj1)
			var ok10 := not _tails_conflict(pp[i], ti1, pp[j], tj0)
			if ok01 and ok10:
				either.append([i, j])
			elif ok01:
				forced.append([i, j])
			elif ok10:
				forced.append([j, i])
			else:
				return {}
	var lvl := []
	lvl.resize(n)
	lvl.fill(0)
	for _it in 4 * n + 8:
		var changed := false
		for f in forced:
			if lvl[f[1]] < lvl[f[0]] + 1:
				lvl[f[1]] = lvl[f[0]] + 1
				changed = true
		for e in either:
			if lvl[e[0]] == lvl[e[1]]:
				lvl[e[1]] += 1
				changed = true
		if not changed:
			break
		for k in n:
			if lvl[k] > n:  # a cycle in the "must be outside of" constraints: no layering exists
				return {}
	var tracks := 0
	for i in n:
		if not straight[i]:
			tracks = maxi(tracks, lvl[i] + 1)
	var edge := 4.0 + tracks * TRACK_P + 3.0
	var near: float = -edge if dir < 0.0 else kb_h + edge
	var rects := []
	rects.resize(n)
	var tails := []
	tails.resize(n)
	for i in n:
		tails[order[i]] = _tail(pp[i], ax[i], near, lvl[i], dir)
		rects[order[i]] = Rect2(ls[i], near - lh if dir < 0.0 else near, ws[i], lh)
	for i in n:
		var a: Vector2 = pp[i]
		for p in tails[order[i]]:
			for k in n:
				if k != order[i] and seg_hits_rect(a, p, rects[k], 3.0):
					return {}
			a = p
		for j in range(i + 1, n):
			if _tails_conflict(pp[i], tails[order[i]], pp[j], tails[order[j]]):
				return {}
	return {"rects": rects, "tails": tails, "edge": edge}


## Labels sit right under their own key: each keyboard row gets a label band below it, a label
## centers on its key's dot (sliding sideways only at the edges) and a short straight drop joins
## them. Crowded rows stack labels in more lines; a deeper label's drop never runs through a label
## above it, and no label sits on another's drop.
static func _layout_keys(lay: Dictionary, mid: Rect2, view_name: String) -> void:
	var bs := bindings(view_name)
	var panel: Rect2 = lay["panel"]
	var cells := _key_units()
	var dots := dot_xs(view_name)
	var u := minf(mid.size.x / KB_UNITS.x, 78.0)
	var best := {}
	for _i in 40:
		var fs := clampf(u * 0.22, 10.0, 13.0)
		var lh := fs + 6.0
		var gap := 4.0
		var x0 := mid.position.x + (mid.size.x - KB_UNITS.x * u) * 0.5
		var lo := maxf(panel.position.x + 10.0, x0 - u * 0.6)
		var hi := minf(panel.end.x - 10.0, x0 + KB_UNITS.x * u + u * 0.6)
		# per row: placed labels {rect (band-local, y from band top), x, line}
		var rows := {}
		for b in bs:
			var cell := _rect_for(cells, b["key"])
			var r := _row_of(cell)
			if not rows.has(r):
				rows[r] = []
			var w := _label_w(callout_text(b), fs)
			var off := float(dots[_bid(b)]) - cell.get_center().x  # repeat bindings on one key: keep their dots apart
			var dx := 0.0 if absf(off) < 0.001 else signf(off) * maxf(absf(off) * u, 12.0)
			(rows[r] as Array).append({"b": b, "x": x0 + cell.get_center().x * u + dx, "w": w})
		var band := {}  # row -> band height px
		var placed := {}  # bid -> {rect (band-local), x}
		for r in rows:
			# Rounds, one per line: a label may cover the dot of a key whose label sits higher up,
			# never one still waiting (its drop would run through this label).
			var waiting: Array = (rows[r] as Array).duplicate()
			var lines := 0
			while not waiting.is_empty() and lines < 40:
				var y := gap + lines * (lh + gap)
				var line_rects := []
				var left := []
				for it in waiting:
					var w: float = it.w
					var spot := Rect2()
					for cx in [it.x, it.x - w * 0.5 + 8.0, it.x + w * 0.5 - 8.0]:
						var c := clampf(clampf(cx, lo + w * 0.5, hi - w * 0.5), it.x - w * 0.5 + 6.0, it.x + w * 0.5 - 6.0)
						var rect := Rect2(c - w * 0.5, y, w, lh)
						var ok := true
						for o in waiting:
							if o != it and absf(float(o.x) - rect.position.x - w * 0.5) <= w * 0.5 + 3.0:
								ok = false
								break
						if ok:
							for lr in line_rects:
								if (lr as Rect2).grow(3.0).intersects(rect):
									ok = false
									break
						if ok:
							spot = rect
							break
					if spot.has_area():
						line_rects.append(spot)
						placed[_bid(it.b)] = {"rect": spot, "x": it.x}
					else:
						left.append(it)
				waiting = left
				lines += 1
			band[r] = gap + lines * (lh + gap) + gap
		# row tops, with every band pushed under its row
		var tops := []
		var extra := 0.0
		for r in ROW_Y.size():
			tops.append(ROW_Y[r] * u + extra)
			extra += float(band.get(r, 0.0))
		var total := KB_UNITS.y * u + extra
		var cur := {"u": u, "fs": fs, "x0": x0, "tops": tops, "band": band, "placed": placed, "total": total, "lh": lh}
		if best.is_empty() or total < best.total:
			best = cur
		if total <= mid.size.y or u < 20.0:
			best = cur
			break
		u *= 0.96
	u = best.u
	var x0: float = best.x0
	var y0: float = mid.position.y + (mid.size.y - best.total) * 0.5
	var tops: Array = best.tops
	var keys := {}
	var capr := {}
	for k in cells:
		var cr: Rect2 = cells[k]
		var ty: float = y0 + float(tops[_row_of(cr)])
		keys[k] = Rect2(x0 + cr.position.x * u, ty, cr.size.x * u, cr.size.y * u)
		var c: Rect2 = cr.grow(-CAP_INS)
		capr[k] = Rect2(x0 + c.position.x * u, ty + (c.position.y - cr.position.y) * u, c.size.x * u, c.size.y * u)
	var callouts := []
	var fails := 0
	for b in bs:
		var pl: Dictionary = best.placed.get(_bid(b), {})
		if pl.is_empty():
			fails += 1
			continue
		var cell := _rect_for(cells, b["key"])
		var r := _row_of(cell)
		var band_top: float = y0 + float(tops[r]) + u  # bottom of the row's cells
		var cap := _rect_for(capr, b["key"])
		var rect: Rect2 = pl.rect
		rect.position.y += band_top
		var from := Vector2(pl.x, rect.position.y)
		var to := Vector2(pl.x, cap.end.y)
		callouts.append({"binding": b, "key": b["key"], "cat": b["cat"], "text": callout_text(b), "rect": rect,
			"path": [to, from], "from": from, "to": to})
	var conf := leader_conflicts(callouts, capr, mapped_keys(view_name))
	_assign_alt_colors(callouts, conf)
	lay["u"] = u
	lay["fs"] = best.fs
	lay["fails"] = fails
	lay["keys"] = keys
	lay["caps"] = capr
	lay["callouts"] = callouts
	lay["conflicts"] = conf
	lay["kb_rect"] = Rect2(x0, y0, KB_UNITS.x * u, best.total)


static func _layout_keys_routed(lay: Dictionary, mid: Rect2, view_name: String) -> void:
	var bs := bindings(view_name)
	var panel: Rect2 = lay["panel"]
	var rt: Dictionary = routes(view_name)["routes"]
	var u := minf(mid.size.x / KB_UNITS.x, 78.0)
	var res := {}
	for _i in 40:
		var fs := clampf(u * 0.22, 10.0, 13.0)
		var lh := fs + 8.0
		var x0 := mid.position.x + (mid.size.x - KB_UNITS.x * u) * 0.5
		var kb_h := KB_UNITS.y * u
		var lo := panel.position.x + 10.0
		var hi := panel.end.x - 10.0
		var up := []
		var dn := []
		var up_b := []
		var dn_b := []
		for b in bs:
			var r: Dictionary = rt.get(_bid(b), {})
			if r.is_empty():
				continue
			var pts := []
			for p in r["pts"]:
				pts.append(Vector2(x0 + p.x * u, p.y * u))
			var item := {"port": pts[pts.size() - 1], "w": _label_w(callout_text(b), fs), "pts": pts}
			if r["up"]:
				up.append(item)
				up_b.append(b)
			else:
				dn.append(item)
				dn_b.append(b)
		var pu := _place_lane(up, lo, hi, kb_h, -1.0, lh)
		var pd := _place_lane(dn, lo, hi, kb_h, 1.0, lh)
		var ok := not pu.is_empty() and not pd.is_empty()
		var up_ext := 0.0
		var dn_ext := 0.0
		if ok:
			up_ext = (pu["edge"] + lh) if up.size() > 0 else 0.0
			dn_ext = (pd["edge"] + lh) if dn.size() > 0 else 0.0
		var total := kb_h + up_ext + dn_ext + (0.0 if ok else 5000.0)
		var cur := {"u": u, "fs": fs, "x0": x0, "kb_h": kb_h, "up": up, "dn": dn, "up_b": up_b, "dn_b": dn_b, "pu": pu, "pd": pd, "ok": ok, "up_ext": up_ext, "total": total}
		if res.is_empty() or total < res["total"]:
			res = cur
		if total <= mid.size.y or u < 20.0:
			break
		u *= 0.96
	u = res["u"]
	var x0: float = res["x0"]
	var y0: float = mid.position.y + (mid.size.y - (res["total"] if res["ok"] else res["kb_h"])) * 0.5 + res["up_ext"]
	var keys := {}
	var capr := {}
	var cells := _key_units()
	for k in cells:
		var r: Rect2 = cells[k]
		keys[k] = Rect2(x0 + r.position.x * u, y0 + r.position.y * u, r.size.x * u, r.size.y * u)
		var c: Rect2 = (cells[k] as Rect2).grow(-CAP_INS)
		capr[k] = Rect2(x0 + c.position.x * u, y0 + c.position.y * u, c.size.x * u, c.size.y * u)
	var callouts := []
	var dy := Vector2(0, y0)
	var fails := 0 if res["ok"] else bs.size()
	for side in ["up", "dn"]:
		var items: Array = res[side]
		var blist: Array = res[side + "_b"]
		var pl: Dictionary = res["pu"] if side == "up" else res["pd"]
		for i in blist.size():
			var b: Dictionary = blist[i]
			var path := []
			var rect := Rect2(panel.position.x + 10.0, y0, 10.0, 10.0)
			if res["ok"]:
				for p in items[i]["pts"]:
					path.append(p + dy)
				for p in pl["tails"][i]:
					path.append(p + dy)
				rect = pl["rects"][i]
				rect.position += dy
			else:
				path = [items[i]["pts"][0] + dy, items[i]["pts"][0] + dy]
			callouts.append({"binding": b, "key": b["key"], "cat": b["cat"], "text": callout_text(b), "rect": rect,
				"path": path, "from": path[path.size() - 1], "to": path[0]})
	var conf := leader_conflicts(callouts, capr, mapped_keys(view_name))
	_assign_alt_colors(callouts, conf)
	lay["u"] = u
	lay["fs"] = res["fs"]
	lay["fails"] = fails + (bs.size() - callouts.size())
	lay["keys"] = keys
	lay["caps"] = capr
	lay["callouts"] = callouts
	lay["conflicts"] = conf
	lay["kb_rect"] = Rect2(x0, y0, KB_UNITS.x * u, res["kb_h"])


## Leader problems left after routing, in pixels: {cross: [{a, b, at}], over: [{a, key}]} where
## a / b index callouts, at is where the pair meets, and key is a mapped keycap a passes over
## (its own key excluded).
static func leader_conflicts(callouts: Array, caps: Dictionary, mapped: Dictionary) -> Dictionary:
	var cross := []
	var over := []
	for i in callouts.size():
		var pi: Array = callouts[i]["path"]
		var kk: String = callouts[i]["key"]
		var own := kk.get_slice("+", kk.get_slice_count("+") - 1)
		for j in range(i + 1, callouts.size()):
			var pj: Array = callouts[j]["path"]
			var hit := false
			for a in range(pi.size() - 1):
				for b in range(pj.size() - 1):
					if segs_conflict(pi[a], pi[a + 1], pj[b], pj[b + 1], 0.0):
						var ra := _seg_box(pi[a], pi[a + 1], 0.01)
						cross.append({"a": i, "b": j, "at": ra.intersection(_seg_box(pj[b], pj[b + 1], 0.01)).get_center()})
						hit = true
						break
				if hit:
					break
		for k in mapped:
			if k == own or not caps.has(k):
				continue
			for a in range(pi.size() - 1):
				if seg_hits_rect(pi[a], pi[a + 1], caps[k], 0.0):
					over.append({"a": i, "key": k})
					break
	return {"cross": cross, "over": over}


## Gives every leader in a conflict an "alt" palette index (others keep -1 = category color) so
## that leaders that meet differ from each other, and differ from the key they pass over.
static func _assign_alt_colors(callouts: Array, conf: Dictionary) -> void:
	var nb := {}
	for c in callouts:
		c["alt"] = -1
	for x in conf["cross"]:
		nb[x["a"]] = (nb.get(x["a"], []) as Array) + [x["b"]]
		nb[x["b"]] = (nb.get(x["b"], []) as Array) + [x["a"]]
	for o in conf["over"]:
		if not nb.has(o["a"]):
			nb[o["a"]] = []
	var ids: Array = nb.keys()
	ids.sort()
	for i in ids:
		var taken := {}
		for j in nb[i]:
			taken[callouts[j]["alt"]] = true
		var k := 0
		while taken.has(k):
			k += 1
		callouts[i]["alt"] = k % ALT_COLORS.size()


static func _layout_mouse(lay: Dictionary, mid: Rect2) -> void:
	var h := minf(mid.size.y * 0.92, 440.0)
	var w := h * 0.62
	var mouse := Rect2(mid.get_center() - Vector2(w, h) * 0.5, Vector2(w, h))
	var fs := clampf(h * 0.045, 12.0, 16.0)
	var lh := fs + 12.0
	var pitch := minf(lh + 12.0, h * 0.36 / 3.0)
	lh = minf(lh, pitch - 5.0)
	var bs := bindings("mouse")
	var dot_x := {"LMB": 0.28, "Shift+LMB": 0.28, "DragR": 0.28, "DragL": 0.28, "Wheel": 0.5, "MMB": 0.5, "MMB2": 0.5, "RMB": 0.74}
	var keys := {}
	var callouts := []
	for side in ["L", "R"]:
		var list := []
		for b in bs:
			if b["side"] == side:
				list.append(b)
		for i in list.size():
			var b: Dictionary = list[i]
			var cy := mouse.position.y + h * 0.075 + i * pitch
			var target := Vector2(mouse.position.x + w * dot_x[b["key"]], cy)
			keys[b["key"]] = Rect2(target - Vector2(5, 5), Vector2(10, 10))
			var tw := _label_w(callout_text(b), fs)
			var lx: float = mouse.position.x - 56.0 - tw if side == "L" else mouse.end.x + 56.0
			var rect := Rect2(lx, cy - lh * 0.5, tw, lh)
			var from := Vector2(rect.end.x, cy) if side == "L" else Vector2(rect.position.x, cy)
			callouts.append({"binding": b, "key": b["key"], "cat": b["cat"], "text": callout_text(b), "rect": rect,
				"path": [target, from], "from": from, "to": target})
	lay["u"] = h / 6.0
	lay["fs"] = fs
	lay["keys"] = keys
	lay["caps"] = keys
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


## F1 went down while the overlay is shut (main calls this). Returns "latch" for the second tap of
## a double-tap, else "hold" (shown until F1 is let go). now_ms is for tests.
func f1_down(now_ms := -1) -> String:
	var t := Time.get_ticks_msec() if now_ms < 0 else now_ms
	var dbl := t - _last_f1_ms <= DOUBLE_TAP_MS
	_last_f1_ms = -100000 if dbl else t
	return "latch" if dbl else "hold"


## F1 while the overlay is up: press closes a latched overlay (or latches a held one on a quick
## second tap); release hides a held one. Echo repeats are ignored.
func _f1_event(k: InputEventKey, now_ms := -1) -> void:
	if k.echo:
		return
	var t := Time.get_ticks_msec() if now_ms < 0 else now_ms
	if k.pressed:
		if latched:
			close()
		elif t - _last_f1_ms <= DOUBLE_TAP_MS:
			latched = true
			_last_f1_ms = -100000
		else:
			close()  # the release went missing (focus lost): treat this press as the close
	elif not latched:
		close()


## latch = false: the F1 hold mode (closes when F1 is let go).
func open(latch := true) -> void:
	latched = latch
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
	latched = false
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
	if k.keycode == KEY_F1:
		_f1_event(k)
	elif k.pressed and not k.echo and k.keycode == KEY_ESCAPE:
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
	sb.shadow_offset = Vector2(0, 0 if pressed_in else 2)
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
	var bound := mapped_keys(view)
	if view == "mouse":
		_draw_mouse(pal, font, fs)
	else:
		var keys: Dictionary = _lay["caps"]
		for k in keys:
			var r: Rect2 = keys[k]
			var face: Color = pal["face"]
			var txt: Color = pal["dim"]
			if bound.has(k):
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
	# Every leader sits on an ink underlay; a leader in a conflict (layout "alt") takes a palette
	# color unlike the category colors and a wider halo, so it reads apart where it meets another.
	var alts := []
	for ac in ALT_COLORS:
		var far := true
		for cc in cats.values():
			var dc := Vector3(ac.r - cc.r, ac.g - cc.g, ac.b - cc.b)
			far = far and dc.length() > 0.3
		if far:
			alts.append(ac)
	if alts.size() < 2:
		alts = ALT_COLORS.duplicate()
	for c in _lay["callouts"]:
		var alt: int = c.get("alt", -1)
		var col: Color = cats[c["cat"]] if alt < 0 else alts[alt % alts.size()]
		var pl := PackedVector2Array(c["path"])
		draw_polyline(pl, ink, 4.0 if alt < 0 else 6.0, true)
		draw_polyline(pl, col, 2.0, true)
		draw_circle(c["to"], 4.5, ink)
		draw_circle(c["to"], 2.8, col)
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
