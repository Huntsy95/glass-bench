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
	{"key": "V", "label": "Select", "cat": "draw", "set": "keys"},
	{"key": "L", "label": "Line", "cat": "draw", "set": "keys"},
	{"key": "A", "label": "Arc", "cat": "draw", "set": "keys"},
	{"key": "C", "label": "Circle", "cat": "draw", "set": "keys"},
	{"key": "B", "label": "Box", "cat": "draw", "set": "keys"},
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
const TURN := 0.5
const SIDE_BIAS := 2.0
## Distance from the keyboard edge to the first label lane, and the gap between lanes (pixels).
const EDGE0 := 14.0
const LANE_GAP := 7.0
const MAX_TRACKS := 10
const TRACK_P := 6.0

static var _route_cache := {}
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


static func _build_graph(view_name: String) -> Dictionary:
	var cells := _key_units()
	var caps := []
	for k in cells:
		caps.append((cells[k] as Rect2).grow(-CAP_INS + 0.03))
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
		items.append({"id": _bid(b), "cell": cell, "ax": snappedf(ax, 0.001), "row": row, "up": side_up(b)})
	# Coordinates of the routing grid.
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
		for c in caps:
			if c.position.x < xv and xv < c.end.x:
				l.append(c)
		xcaps.append(l)
	var ycaps := []
	for yv in ys:
		var l := []
		for c in caps:
			if c.position.y < yv and yv < c.end.y:
				l.append(c)
		ycaps.append(l)
	var blocked := PackedByteArray()
	blocked.resize(nx * ny)
	var he := PackedByteArray()  # edge (ix,iy)-(ix+1,iy) free
	var ve := PackedByteArray()  # edge (ix,iy)-(ix,iy+1) free
	he.resize(nx * ny)
	ve.resize(nx * ny)
	for ix in nx:
		for iy in ny:
			var id := ix * ny + iy
			for c in xcaps[ix]:
				if c.position.y < ys[iy] and ys[iy] < c.end.y:
					blocked[id] = 1
			if ix + 1 < nx and iy > 0 and iy < ny - 1:
				var ok := true
				for c in ycaps[iy]:
					if c.position.x < xs[ix + 1] and xs[ix] < c.end.x:
						ok = false
						break
				he[id] = 1 if ok else 0
			if iy + 1 < ny:
				var ok2 := true
				for c in xcaps[ix]:
					if c.position.y < ys[iy + 1] and ys[iy] < c.end.y:
						ok2 = false
						break
				ve[id] = 1 if ok2 else 0
	# Start nodes: the nearest track above / below each key's cap.
	for it in items:
		var cell: Rect2 = it["cell"]
		var ix := xs.find(it["ax"])
		var iu := 0
		var idn := ny - 1
		if it["row"] > 0:
			iu = 0
			for iy in ny:
				if ys[iy] < cell.position.y + CAP_INS - 0.001:
					iu = iy
		if it["row"] < ROW_Y.size() - 1 or cell.position.y < float(ROW_Y[ROW_Y.size() - 1]) - 0.01:
			idn = ny - 1
			for iy in range(ny - 1, -1, -1):
				if ys[iy] > cell.end.y - CAP_INS + 0.001:
					idn = iy
		it["ix"] = ix
		it["iu"] = iu
		it["id_"] = idn
	var top_ports := []
	var bot_ports := []
	for ix in nx:
		if ve[ix * ny] == 1:
			top_ports.append(xs[ix])
		if ve[ix * ny + ny - 2] == 1:
			bot_ports.append(xs[ix])
	return {"xs": xs, "ys": ys, "he": he, "ve": ve, "blocked": blocked, "items": items, "nx": nx, "ny": ny,
		"top_ports": top_ports, "bot_ports": bot_ports}


## Routes of a view with every port free (pixel independent, cached).
static func routes(view_name: String) -> Dictionary:
	var key := view_name + "#routes"
	if not _route_cache.has(key):
		var goals := {}
		for b in bindings(view_name):
			goals[_bid(b)] = [-1000.0, 1000.0]
		_route_cache[key] = route_items(view_name, goals)
	return _route_cache[key]


## Routes every binding of a view to a port inside its label's span. goals: {id: [gl, gr]} (unit x
## range on the keyboard's top or bottom edge, per side_up). Returns {routes: {id: {pts, up}}, fails}.
static func route_items(view_name: String, goals: Dictionary) -> Dictionary:
	var g := _graph(view_name)
	var xs: Array = g["xs"]
	var ys: Array = g["ys"]
	var nx: int = g["nx"]
	var ny: int = g["ny"]
	var items: Array = g["items"]
	for it in items:
		if goals.has(it["id"]):
			it["gl"] = goals[it["id"]][0]
			it["gr"] = goals[it["id"]][1]
	var best := {}
	var best_fail := 1 << 30
	var rng := RandomNumberGenerator.new()
	var prio := {}
	for attempt in 60:
		var order := items.duplicate()
		rng.seed = attempt * 7919 + 1
		var noise := {}
		for it in items:
			noise[it["id"]] = _hard(it) * (0.0 if attempt == 0 else 1.0) + rng.randf() * 120.0 * minf(attempt, 4.0) - 5000.0 * prio.get(it["id"], 0)
		order.sort_custom(func(a, c): return noise[a["id"]] < noise[c["id"]])
		var blk: PackedByteArray = (g["blocked"] as PackedByteArray).duplicate()
		for it in items:
			blk[it["ix"] * ny + it["iu"]] = 1
			blk[it["ix"] * ny + it["id_"]] = 1
		var res := {}
		var fails := 0
		for it in order:
			if not goals.has(it["id"]):
				continue
			var flip: Dictionary = it.duplicate()
			flip["up"] = not it["up"]
			var pa: Dictionary = _route_one(it, xs, ys, g["he"], g["ve"], blk.duplicate(), nx, ny)
			var pb: Dictionary = _route_one(flip, xs, ys, g["he"], g["ve"], blk.duplicate(), nx, ny)
			var use: Dictionary = it
			if pa.is_empty() or (not pb.is_empty() and _plen(pb["pts"]) + SIDE_BIAS < _plen(pa["pts"])):
				use = flip
			var p: Dictionary = _route_one(use, xs, ys, g["he"], g["ve"], blk, nx, ny) if not (pa.is_empty() and pb.is_empty()) else {}
			if p.is_empty():
				fails += 1
				prio[it["id"]] = prio.get(it["id"], 0) + 1
			else:
				res[it["id"]] = p
		if fails < best_fail:
			best_fail = fails
			best = res
		if fails == 0:
			break
	return {"routes": best, "fails": best_fail}


static func _plen(pts: Array) -> float:
	var t := 0.0
	for i in range(1, pts.size()):
		t += absf(pts[i].x - pts[i - 1].x) + absf(pts[i].y - pts[i - 1].y)
	return t


static func _hard(it: Dictionary) -> float:
	var r: int = it["row"]
	return float(r if it["up"] else ROW_Y.size() - 1 - r) * 100.0 + it["ax"]


## A* over the track grid with a turn penalty; marks the nodes it uses in blk.
static func _route_one(it: Dictionary, xs: Array, ys: Array, he: PackedByteArray, ve: PackedByteArray, blk: PackedByteArray, nx: int, ny: int) -> Dictionary:
	var ix: int = it["ix"]
	var iu: int = it["iu"]
	var idn: int = it["id_"]
	var starts := []
	for s in [[iu, 0], [idn, 1]]:
		starts.append(s)
	# own start nodes are free for this route
	var saved := [blk[ix * ny + iu], blk[ix * ny + idn]]
	blk[ix * ny + iu] = 0
	blk[ix * ny + idn] = 0
	var dist := {}
	var prev := {}
	var hf := PackedFloat64Array()
	var hs := PackedInt32Array()
	var pref_up: bool = it["up"]
	var goal_iy := 0 if pref_up else ny - 1
	var gl: float = it["gl"]
	var gr: float = it["gr"]
	for s in starts:
		var st: int = (ix * ny + s[0]) * 4 + (0 if s[1] == 0 else 1)
		dist[st] = 0.0
		prev[st] = -1
		_hpush(hf, hs, _hh(float(xs[ix]), float(ys[s[0]]), float(ys[goal_iy]), gl, gr), st)
	var goal := -1
	var dxs := [0, 0, -1, 1]
	var dys := [-1, 1, 0, 0]
	while hs.size() > 0:
		var st := _hpop(hf, hs)
		var node := st >> 2
		var d := st & 3
		var cx := node / ny
		var cy := node % ny
		var g: float = dist[st]
		if cy == goal_iy and xs[cx] >= gl - 0.001 and xs[cx] <= gr + 0.001:
			goal = st
			break
		for nd in 4:
			var nxi: int = cx + dxs[nd]
			var nyi: int = cy + dys[nd]
			if nxi < 0 or nxi >= nx or nyi < 0 or nyi >= ny:
				continue
			var free := false
			match nd:
				0: free = ve[cx * ny + nyi] == 1
				1: free = ve[cx * ny + cy] == 1
				2: free = he[nxi * ny + cy] == 1
				3: free = he[cx * ny + cy] == 1
			if not free or blk[nxi * ny + nyi] == 1:
				continue
			var step := absf(float(ys[nyi]) - float(ys[cy])) + absf(float(xs[nxi]) - float(xs[cx]))
			var ng := g + step + (TURN if nd != d else 0.0)
			var ns := (nxi * ny + nyi) * 4 + nd
			if not dist.has(ns) or ng < dist[ns]:
				dist[ns] = ng
				prev[ns] = st
				_hpush(hf, hs, ng + _hh(float(xs[nxi]), float(ys[nyi]), float(ys[goal_iy]), gl, gr), ns)
	blk[ix * ny + iu] = saved[0]
	blk[ix * ny + idn] = saved[1]
	if goal < 0:
		return {}
	var nodes := []
	var cur := goal
	while cur >= 0:
		nodes.push_front(cur >> 2)
		cur = prev[cur]
	for nd in nodes:
		blk[nd] = 1
	blk[ix * ny + iu] = 1
	blk[ix * ny + idn] = 1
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
	return {"pts": pts, "up": last.y < KB_UNITS.y * 0.5}


static func _hh(x: float, y: float, gy: float, gl: float, gr: float) -> float:
	return absf(y - gy) + maxf(0.0, maxf(gl - x, x - gr))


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
			if lvl[k] > MAX_TRACKS:
				return {}
	var tracks := 0
	for i in n:
		if not straight[i]:
			tracks = maxi(tracks, lvl[i] + 1)
	if tracks > MAX_TRACKS:
		return {}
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


static func _layout_keys(lay: Dictionary, mid: Rect2, view_name: String) -> void:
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
	lay["u"] = u
	lay["fs"] = res["fs"]
	lay["fails"] = fails + (bs.size() - callouts.size())
	lay["keys"] = keys
	lay["caps"] = capr
	lay["callouts"] = callouts
	lay["kb_rect"] = Rect2(x0, y0, KB_UNITS.x * u, res["kb_h"])


static func _layout_mouse(lay: Dictionary, mid: Rect2) -> void:
	var h := minf(mid.size.y * 0.92, 440.0)
	var w := h * 0.62
	var mouse := Rect2(mid.get_center() - Vector2(w, h) * 0.5, Vector2(w, h))
	var fs := clampf(h * 0.045, 12.0, 16.0)
	var lh := fs + 12.0
	var pitch := minf(lh + 12.0, h * 0.36 / 3.0)
	lh = minf(lh, pitch - 5.0)
	var bs := bindings("mouse")
	var dot_x := {"LMB": 0.28, "Shift+LMB": 0.28, "DragR": 0.28, "DragL": 0.28, "Wheel": 0.5, "MMB": 0.5, "RMB": 0.74}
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
	var bound := {}
	for b in bindings(view):
		bound[b["key"]] = b["cat"]
		if view == "ctrl" and (b["key"] as String).begins_with("Shift+"):
			bound[(b["key"] as String).substr(6)] = b["cat"]
	if view == "mouse":
		_draw_mouse(pal, font, fs)
	else:
		var keys: Dictionary = _lay["caps"]
		for k in keys:
			var r: Rect2 = keys[k]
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
		var pl := PackedVector2Array(c["path"])
		draw_polyline(pl, ink, 4.0, true)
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
