class_name LayoutView
extends Control
## "Layout on sheets": numbered pieces placed on store-size sheets of their assigned glass,
## grain along +X. Auto-layout (Designer) plus manual drag / R (180 turn) / Q-E or the wheel
## while dragging (free turn, ROTATE_STEP_DEG, Shift = ROTATE_FINE_DEG) / right-click to
## the tray (Artisan base). Mount full-rect over main; listen for layout_changed and
## close_requested. Theme: type variations only (Card, DimLabel, SmallButton).

signal layout_changed
signal close_requested
## Emitted by cut_pieces(): every stock item left after the cuts (offcuts of used sheets).
signal stock_changed(remaining: Array)
## Bench (Artisan): double-click a placed piece to cut it; main runs the cut and zooms.
signal cut_requested(index: int)
## A scored piece broke free of its sheet (it slides into the Finished list).
signal piece_finished(index: int)
## "Complete sheet": the leftover fragments (GlassStock items, tier-filtered) and the stock id
## the sheet came from ("" for a new store sheet).
signal sheet_completed(remaining: Array, from_stock_id: String)

const TRAY_H := 112.0
const TRAY_SLIM := 30.0  ## empty tray: one line
const PAD := 18.0
const ROTATE_STEP_DEG := 5.0  ## Q / E / wheel turn per press or notch (default; "Rotate step" box)
const ROTATE_FINE_DEG := 1.0  ## with Shift held
const ROTATE_STEP_KEY := "layout_rotate_step"  ## section "ui" of user://settings.cfg

var canvas: Node
var library: Array = []
var gid := ""  ## current glass tab
var sheet_i := 0
var pieces: Array = []
var numbers: Array = []
var _by_glass := {}  ## glass_id -> [{index, poly}]
var _shape := {}  ## piece index -> normalized shaped poly
var _glass_of := {}  ## piece index -> glass_id
var _rot := {}  ## piece index -> turn in degrees [0, 360) (bools from older code read as 0 / 180)
var rotate_step := ROTATE_STEP_DEG  ## Q / E / wheel step in degrees; Shift uses ROTATE_FINE_DEG
var _step_spin: SpinBox
var _state := {}  ## glass_id -> {size: Vector2, sheets: Array}
var _tab_box: HFlowContainer  ## wraps onto more rows when there are many glasses
var _tabs := {}
var _size_opt: OptionButton
var _sheet_label: Label
var _board: Board
var _info: Label
var use_offcuts := true  ## auto_layout fills stock offcuts before new sheets
var offcut_tier := ""  ## "" = the saved setting; else "off"/"little"/"more"/"most" (see GlassStock)
var offcut_sizes: Dictionary = {}
var _stock: Array = []  ## GlassStock items available to lay out on
var consumed_ids: Array = []  ## stock ids used up by the last cut_pieces()
var _bench := Color("1b1e27")
var _cut_btn: Button
var _break_btn: Button
var _place_btn: Button
var _complete_btn: Button
var _opts_btn: Button
var _trace_btn: Button
var _opts_pop: PopupPanel
var _hint: Label
var _off_btn: CheckButton
var _bg_sb: StyleBoxFlat
## Bench flow (Artisan): place, double-click to cut, then drag straight break lines across the
## glass to free each scored piece, then Complete sheet. Off in Designer (buying layout only).
var bench_mode := false
var tool_mode := "place"  ## "place" (drag pieces) or "break" (drag break lines)
var finished: Array = []  ## piece indices cut out and freed, in the order they came out
var waste_area := 0.0  ## sq in thrown away while breaking pieces out
var done_sheets := {}  ## glass_id -> completed sheets (kept for stats and the cut list)
const BLANK_MARGIN := 0.25  ## default padding (inches) a rough-cut blank may keep round its piece (cut.blank_margin)
const BLANK_SLACK := 0.15  ## sq in of glass allowed past the padding (corners of straight cuts)
var _ready_seen := {}  ## piece index -> true once its blank was announced ready
var _stock_provided := false  ## true once set_stock() was called; the offcut controls stay hidden until then
# Auto-place options. Changing one while auto-place is on re-packs live (debounced).
const GAP_MAX := 0.5  ## spacing slider top, inches
const ORIENTS := ["free", "keep", "quarter"]
const ORIENT_NAMES := {"free": "Keep grain, turn grain-free glass freely", "keep": "Keep grain on every glass", "quarter": "Allow 90° turns on every glass"}
const REPACK_DELAY := 0.15
var gap := 0.0  ## extra space between pieces on top of the kerf (inches)
var orient := "free"  ## see ORIENTS / turns_for()
var auto_place := false  ## true while the sheets show an auto-layout (no hand moves since)
var repacks := 0  ## auto-layout runs (tests watch the debounce)
var _repack_timer: Timer
var _gap_slider: HSlider
var _gap_label: Label
var _orient_opt: OptionButton


## Drawing and mouse handling for the sheet and the tray strip.
class Board extends Control:
	var view
	var drag := {}  ## {index, from_sheet, grab: Vector2 (inches), pos: Vector2 (inches), pos_px}
	var hover := -1
	var mouse_px := Vector2(-1, -1)  ## last cursor position over the board (Q / E pivot when not dragging)
	var tray_scroll := 0.0
	var _bad := {}  ## piece index -> true when overlapping / out of bounds
	var brk := {}  ## break line being dragged: {a, b} (inches)
	var anims: Array = []  ## {kind: "pop" | "slide", poly / frags, t0 (ms), size}
	var focus_t := 0.0  ## 0 = whole sheet, 1 = zoomed on focus_rect (cutting a piece)
	var focus_rect := Rect2()  ## inches
	const ANIM_MS := 650.0

	func pop_out(poly: PackedVector2Array) -> void:
		anims.append({"kind": "pop", "poly": poly, "t0": Time.get_ticks_msec(), "size": sheet_rect().size, "rect": sheet_rect(), "sc": scale_px()})
		set_process(true)

	## The rest of a blank falls away round a piece that snapped out (piece empty: the whole blank).
	func crumble(blank: PackedVector2Array, piece: PackedVector2Array) -> void:
		if blank.size() < 3:
			return
		var bits: Array = [blank] if piece.size() < 3 else Geometry2D.clip_polygons(blank, Geometry2D.offset_polygon(piece, 0.01, Geometry2D.JOIN_MITER)[0])
		bits = bits.filter(func(q): return Geometry2D.is_polygon_clockwise(q) == Geometry2D.is_polygon_clockwise(blank))
		if bits.is_empty():
			return
		anims.append({"kind": "crumble", "frags": bits, "t0": Time.get_ticks_msec(), "rect": sheet_rect(), "sc": scale_px(), "c": SheetLayout.bounds_of(blank).get_center()})
		set_process(true)

	var _toast := ""
	var _toast_t0 := 0
	const TOAST_MS := 4500

	func toast(msg: String) -> void:
		_toast = msg
		_toast_t0 = Time.get_ticks_msec()
		set_process(true)
		queue_redraw()

	## Rough cut aim: the drag end, straightened with Shift, then snapped onto a dashed blank-box
	## side or a straight piece edge when the line runs close and nearly parallel (Alt: free).
	func aim(a: Vector2, b: Vector2, shift: bool, alt: bool) -> Array:
		if shift:
			var d := b - a
			b = a + (Vector2(d.x, 0) if absf(d.x) >= absf(d.y) else Vector2(0, d.y))
		if alt or a.distance_to(b) < 0.2:
			return [a, b, ""]
		var best := SNAP_IN / maxf(scale_px() / 40.0, 0.5)
		var hit := []
		var sh: Variant = sheet()
		var fr: Array = view.frags(sh) if sh != null else []
		var fk := BreakOut.fragment_at(fr, a)
		for cand in snap_lines():
			if fk >= 0 and _would_hit(fr[fk], cand[0], cand[1]):
				continue  # never pull a line onto one that runs through a piece
			var p: Vector2 = cand[0]
			var q: Vector2 = cand[1]
			var u := (q - p).normalized()
			var dir := (b - a).normalized()
			if absf(u.cross(dir)) > sin(deg_to_rad(SNAP_DEG)):
				continue
			var n := u.orthogonal()
			var da := absf((a - p).dot(n))
			var db := absf((b - p).dot(n))
			var dd := maxf(da, db)
			if dd < best:
				best = dd
				hit = cand
		if hit.is_empty():
			return [a, b, ""]
		var p0: Vector2 = hit[0]
		var u0: Vector2 = (hit[1] - hit[0]).normalized()
		var a2: Vector2 = p0 + u0 * (a - p0).dot(u0)
		var b2: Vector2 = p0 + u0 * (b - p0).dot(u0)
		return [a2, b2, String(hit[2])]

	func _would_hit(frag: PackedVector2Array, p: Vector2, q: Vector2) -> bool:
		for pl in sheet().placements:
			if String(pl.get("cut", "")) != "free" and BreakOut.hits_piece(frag, p, q, pl.poly_world):
				return true
		return false

	const SNAP_IN := 0.22  ## inches (at ~40 px per inch) a line end may sit off a snap line
	const SNAP_DEG := 8.0

	## [a, b, label] lines worth snapping a rough cut to on the current sheet.
	func snap_lines() -> Array:
		var out: Array = []
		var sh: Variant = sheet()
		if sh == null:
			return out
		for pl in sh.placements:
			if String(pl.get("cut", "")) != "":
				continue
			var i := int(pl.index)
			var z: PackedVector2Array = view.blank_zone(i)
			for e in z.size():  # straight stretches of the padding line
				if z[e].distance_to(z[(e + 1) % z.size()]) >= 0.5:
					out.append([z[e], z[(e + 1) % z.size()], "blank"])
			var pb := SheetLayout.bounds_of(pl.poly_world)
			var pc := [pb.position, Vector2(pb.end.x, pb.position.y), pb.end, Vector2(pb.position.x, pb.end.y)]
			for e in 4:
				out.append([pc[e], pc[(e + 1) % 4], "hug"])
			var poly: PackedVector2Array = pl.poly_world
			for e in poly.size():  # long straight piece edges (glass breaks well along them)
				var p: Vector2 = poly[e]
				var q: Vector2 = poly[(e + 1) % poly.size()]
				if p.distance_to(q) >= 1.0:
					out.append([p, q, "edge"])
		return out

	## Pieces a break along a-b would leave ready (alone in a small enough blank).
	func would_free(a: Vector2, b: Vector2) -> Array:
		var sh: Variant = sheet()
		if sh == null:
			return []
		var fr: Array = view.frags(sh)
		var k := BreakOut.fragment_at(fr, a)
		if k < 0:
			return []
		var parts := BreakOut.split(fr[k], a, b)
		if parts.size() < 2:
			return []
		var out: Array = []
		for pl in sh.placements:
			var i := int(pl.index)
			if String(pl.get("cut", "")) != "" or view.blank_state(i) == "ready":
				continue
			var ip := GlassAssign.interior_point(pl.poly_world)
			for q in parts:
				if not Geometry2D.is_point_in_polygon(ip, q):
					continue
				var alone := true
				for o in sh.placements:
					if o != pl and String(o.get("cut", "")) == "" and Geometry2D.is_point_in_polygon(GlassAssign.interior_point(o.poly_world), q):
						alone = false
				if alone and view.fits_blank(i, q):
					out.append(i)
		return out

	## A rough cut just snapped: flash the line it ran along.
	func snap_line(chord: Array) -> void:
		if chord.is_empty():
			return
		anims.append({"kind": "snap", "lines": chord, "t0": Time.get_ticks_msec(), "rect": sheet_rect(), "sc": scale_px()})
		set_process(true)

	func slide_away(frags: Array) -> void:
		anims.append({"kind": "slide", "frags": frags.duplicate(), "t0": Time.get_ticks_msec(), "rect": sheet_rect(), "sc": scale_px()})
		set_process(true)

	func _process(_dt: float) -> void:
		var now := Time.get_ticks_msec()
		anims = anims.filter(func(a): return now - int(a.t0) < ANIM_MS)
		if _toast != "" and now - _toast_t0 > TOAST_MS:
			_toast = ""
		if anims.is_empty() and _toast == "":
			set_process(false)
		queue_redraw()

	func zoom_to(rect: Rect2, on: bool, secs := 0.35) -> Tween:
		if on:
			focus_rect = rect
		var tw := create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
		tw.tween_property(self, "focus_t", 1.0 if on else 0.0, secs if not Juice.reduce_motion else 0.01)
		tw.parallel().tween_callback(queue_redraw)
		tw.finished.connect(queue_redraw)
		set_process(true)
		return tw
	## Wheel buttons that turn a lifted piece -> direction (-1 counter-clockwise, +1 clockwise).
	## Horizontal wheel: macOS sends Shift+wheel as horizontal scroll, so it is the fine step.
	const WHEEL_TURN := {MOUSE_BUTTON_WHEEL_UP: -1.0, MOUSE_BUTTON_WHEEL_DOWN: 1.0,
		MOUSE_BUTTON_WHEEL_LEFT: -1.0, MOUSE_BUTTON_WHEEL_RIGHT: 1.0}

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_STOP
		focus_mode = Control.FOCUS_CLICK
		clip_contents = true

	func sheet() -> Variant:
		var s: Array = view.sheets()
		return s[view.sheet_i] if view.sheet_i < s.size() else null

	func sheet_rect() -> Rect2:
		var sh: Variant = sheet()
		var size: Vector2 = sh.size if sh != null else view.cur_size()
		var avail := Rect2(Vector2(PAD, PAD + 18), Vector2(self.size.x - 2 * PAD, self.size.y - tray_h() - 2 * PAD - 18))
		var sc := maxf(minf(avail.size.x / size.x, avail.size.y / size.y), 1.0)
		var sz := size * sc
		var whole := Rect2(avail.position + (avail.size - sz) * 0.5, sz)
		if focus_t <= 0.0 or not focus_rect.has_area():
			return whole
		# zoomed: focus_rect (inches) fills the board, the sheet scales with it
		var fr := focus_rect.grow(maxf(focus_rect.size.x, focus_rect.size.y) * 0.35)
		var zs := minf(avail.size.x / fr.size.x, avail.size.y / fr.size.y)
		var zoomed := Rect2(avail.get_center() - fr.get_center() * zs, size * zs)
		return Rect2(whole.position.lerp(zoomed.position, focus_t), whole.size.lerp(zoomed.size, focus_t))

	func scale_px() -> float:
		var sh: Variant = sheet()
		var size: Vector2 = sh.size if sh != null else view.cur_size()
		return sheet_rect().size.x / size.x

	## The tray shrinks to a thin strip once it is empty, giving the sheet the room.
	func tray_h() -> float:
		return TRAY_SLIM if view.tray_all().is_empty() else TRAY_H

	func tray_rect() -> Rect2:
		var h := tray_h()
		return Rect2(Vector2(PAD, size.y - h), Vector2(size.x - 2 * PAD, h - 8))

	func tray_items() -> Array:
		var out: Array = []
		for it in view.tray():
			if not drag.is_empty() and drag.index == it.index:
				continue
			out.append(it.index)
		return out

	func tray_scale() -> float:
		var m := 1.0
		for i in view.tray_all():
			var b := SheetLayout.bounds_of(view._shape[i])
			m = maxf(m, maxf(b.size.x, b.size.y))
		return minf((TRAY_H - 36.0) / m, scale_px())

	## [{index, rect(px), poly(px)}] for the tray, left to right.
	func tray_layout() -> Array:
		var out: Array = []
		var ts := tray_scale()
		var x := tray_rect().position.x + 10.0 - tray_scroll
		for i in tray_items():
			var shape: PackedVector2Array = view._shape[i]
			var xf := SheetLayout.place_xform(shape, Vector2.ZERO, view.rot_of(i))
			var pts := xf * shape
			var b := SheetLayout.bounds_of(pts)
			var origin := Vector2(x, tray_rect().position.y + 22.0 + (TRAY_H - 36.0 - b.size.y * ts) * 0.5)
			var px := PackedVector2Array()
			for p in pts:
				px.append(origin + p * ts)
			out.append({"index": i, "rect": Rect2(origin, b.size * ts), "poly": px})
			x += b.size.x * ts + 14.0
		return out

	func to_px(p: Vector2) -> Vector2:
		return sheet_rect().position + p * scale_px()

	func to_in(p: Vector2) -> Vector2:
		return (p - sheet_rect().position) / scale_px()

	func _poly_px(poly: PackedVector2Array) -> PackedVector2Array:
		var out := PackedVector2Array()
		var r := sheet_rect().position
		var s := scale_px()
		for p in poly:
			out.append(r + p * s)
		return out

	func _hit_sheet(pos: Vector2) -> int:
		var sh: Variant = sheet()
		if sh == null:
			return -1
		var p := to_in(pos)
		for k in range(sh.placements.size() - 1, -1, -1):
			if Geometry2D.is_point_in_polygon(p, sh.placements[k].poly_world):
				return k
		return -1

	func _hit_tray(pos: Vector2) -> int:
		for t in tray_layout():
			if t.rect.grow(4).has_point(pos):
				return t.index
		return -1

	func refresh_bad() -> void:
		_bad.clear()
		var sh: Variant = sheet()
		if sh == null:
			queue_redraw()  # still redraw: a lifted piece must follow the cursor even with no sheet
			return
		var tmp: Dictionary = sh.duplicate()
		tmp.placements = sh.placements.duplicate()
		if not drag.is_empty():
			tmp.placements = tmp.placements.filter(func(p): return p.index != drag.index)
			tmp.placements.append(drag_placement())
		var v := SheetLayout.validate(tmp, view.margin())
		for pr in v.overlaps:
			_bad[pr[0]] = true
			_bad[pr[1]] = true
		for i in v.out_of_bounds:
			_bad[i] = true
		if view.bench_mode and sh.has("frags"):  # rough cut sheet: a piece must sit on one fragment
			for pl in tmp.placements:
				if String(pl.get("cut", "")) == "free":
					continue
				var inner := Geometry2D.offset_polygon(pl.poly_world, -BreakOut.PIECE_TOL)
				if inner.is_empty():
					continue
				var k := BreakOut.fragment_at(sh.frags, GlassAssign.interior_point(pl.poly_world))
				if k < 0 or not Geometry2D.clip_polygons(inner[0], sh.frags[k]).is_empty():
					_bad[pl.index] = true
		queue_redraw()

	func drag_placement() -> Dictionary:
		return SheetLayout.make_placement(drag.index, view._shape[drag.index], drag.pos, view.rot_of(drag.index))

	func _drag_to(pos: Vector2) -> void:
		drag.pos_px = pos
		drag.pos = (to_in(pos) - drag.grab).snappedf(SheetLayout.GRID)
		refresh_bad()

	## While a piece is lifted, follow the mouse and drop it from _input, not _gui_input: the
	## viewport forgets which control has the mouse when the OS window focus flickers (the
	## first click into the window on Windows, X11 without a WM...). The release then reaches
	## no control and the piece stayed stuck on the cursor, so dragging "did nothing".
	func _input(ev: InputEvent) -> void:
		if drag.is_empty() or not is_visible_in_tree():
			return
		if ev is InputEventMouseMotion:
			var local := make_input_local(ev) as InputEventMouseMotion
			if not (ev.button_mask & MOUSE_BUTTON_MASK_LEFT):
				_drop()  # the release was lost: drop where the piece is now
			else:
				_drag_to(local.position)
			get_viewport().set_input_as_handled()
		elif ev is InputEventMouseButton and ev.button_index == MOUSE_BUTTON_LEFT and not ev.pressed:
			_drag_to((make_input_local(ev) as InputEventMouseButton).position)
			_drop()
			get_viewport().set_input_as_handled()
		elif ev is InputEventMouseButton and ev.button_index in WHEEL_TURN:
			# wheel while holding a piece turns it about the cursor (up = counter-clockwise)
			if ev.pressed:
				var n: float = WHEEL_TURN[ev.button_index]
				rotate_by(n * view.step_for(ev.shift_pressed or ev.button_index in [MOUSE_BUTTON_WHEEL_LEFT, MOUSE_BUTTON_WHEEL_RIGHT]), drag.pos_px)
			get_viewport().set_input_as_handled()
		elif ev is InputEventKey and ev.pressed and view.turn_dir(ev) != 0:
			rotate_by(view.turn_dir(ev) * view.step_for(ev.shift_pressed), drag.pos_px)
			get_viewport().set_input_as_handled()

	func _gui_input(ev: InputEvent) -> void:
		if ev is InputEventMouse:
			mouse_px = ev.position
		if view.bench_mode and view.tool_mode == "break":
			_break_input(ev)
			return
		if ev is InputEventMouseMotion:
			if not drag.is_empty():
				_drag_to(ev.position)
			else:
				var h := -1
				var k := _hit_sheet(ev.position)
				if k >= 0:
					h = sheet().placements[k].index
				else:
					h = _hit_tray(ev.position)
				if h != hover:
					hover = h
					queue_redraw()
		elif ev is InputEventMouseButton:
			if ev.button_index == MOUSE_BUTTON_LEFT and ev.pressed:
				grab_focus()
				var k := _hit_sheet(ev.position)
				if k >= 0 and view.bench_mode and ev.double_click and String(sheet().placements[k].get("cut", "")) == "":
					view.cut_requested.emit(int(sheet().placements[k].index))
					return
				if k >= 0 and String(sheet().placements[k].get("cut", "")) != "":
					return  # scored or cut out: it stays where it was cut
				if k >= 0:
					var pl: Dictionary = sheet().placements[k]
					var origin := SheetLayout.bounds_of(pl.poly_world).position
					drag = {"index": pl.index, "from_sheet": true, "grab": to_in(ev.position) - origin, "pos": origin, "pos_px": ev.position}
					view._rot[pl.index] = SheetLayout.rot_deg(pl.xform)
				else:
					var i := _hit_tray(ev.position)
					if i >= 0:
						var b := SheetLayout.bounds_of(SheetLayout.place_xform(view._shape[i], Vector2.ZERO, view.rot_of(i)) * view._shape[i])
						drag = {"index": i, "from_sheet": false, "grab": b.size * 0.5, "pos": to_in(ev.position) - b.size * 0.5, "pos_px": ev.position}
				refresh_bad()
			elif ev.button_index == MOUSE_BUTTON_LEFT and not ev.pressed and not drag.is_empty():
				_drop()
			elif ev.button_index == MOUSE_BUTTON_MIDDLE and ev.pressed and ev.double_click:
				tray_scroll = 0.0  # double-click the wheel: back to the fitted view (the sheet always fits)
				queue_redraw()
			elif ev.button_index == MOUSE_BUTTON_RIGHT and ev.pressed:
				var k := _hit_sheet(ev.position)
				if k >= 0:
					view.unplace(sheet().placements[k].index)
			elif ev.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN] and tray_rect().has_point(ev.position):
				tray_scroll = maxf(0.0, tray_scroll + (60.0 if ev.button_index == MOUSE_BUTTON_WHEEL_DOWN else -60.0))
				queue_redraw()

	func _break_input(ev: InputEvent) -> void:
		if ev is InputEventMouseButton and ev.button_index == MOUSE_BUTTON_LEFT and ev.pressed and ev.double_click:
			var k := _hit_sheet(ev.position)
			if k >= 0 and view.blank_state(int(sheet().placements[k].index)) == "ready":
				brk = {}
				view.cut_requested.emit(int(sheet().placements[k].index))
				return
		if ev is InputEventMouseMotion:
			var k2 := _hit_sheet(ev.position)
			var h := int(sheet().placements[k2].index) if k2 >= 0 else -1
			if h != hover:
				hover = h
				queue_redraw()
		if view.rough_style == "trace":
			if _trace_input(ev):
				return
		if ev is InputEventMouseButton and ev.button_index == MOUSE_BUTTON_LEFT:
			if ev.pressed:
				grab_focus()
				brk = {"a": to_in(ev.position), "b": to_in(ev.position), "raw_a": to_in(ev.position), "snap": ""}
			elif not brk.is_empty():
				_aim_to(to_in(ev.position), ev.shift_pressed, ev.alt_pressed)
				var res: String = view.apply_break(brk.a, brk.b) if brk.a.distance_to(brk.b) >= 0.15 else "short"
				brk = {}
				if res == "piece":
					Sfx.play("error")
					view.flash("That line would run through a piece. Glass breaks edge to edge, so line it up beside the piece.")
				elif res == "miss":
					view.flash("Start the line on the glass and drag across it.")
				elif res == "short":
					pass  # a click, not a line
				else:
					Sfx.play("snap")
			queue_redraw()
		elif ev is InputEventMouseMotion and not brk.is_empty():
			_aim_to(to_in(ev.position), ev.shift_pressed, ev.alt_pressed)
			queue_redraw()
		elif ev is InputEventMouseButton and ev.button_index == MOUSE_BUTTON_RIGHT and ev.pressed:
			view.set_tool_mode("place")

	## Freehand rough cut: hold and draw, release to break. Returns true when it used the event.
	func _trace_input(ev: InputEvent) -> bool:
		if ev is InputEventMouseButton and ev.button_index == MOUSE_BUTTON_LEFT:
			if ev.pressed:
				grab_focus()
				brk = {"trace": PackedVector2Array([to_in(ev.position)])}
				_trace_preview()
			elif brk.has("trace"):
				var raw: PackedVector2Array = brk.trace
				raw.append(to_in(ev.position))
				brk = {}
				var r: Dictionary = view.apply_trace(raw)
				match String(r.res):
					"piece":
						Sfx.play("error")
						view.flash("That trace (or its straight run-out to the edges) goes through a piece.")
					"cross":
						Sfx.play("error")
						view.flash("A score can't cross itself.")
					"miss":
						view.flash("Start the trace on the glass and draw across it.")
			queue_redraw()
			return true
		if ev is InputEventMouseMotion and brk.has("trace"):
			var t: PackedVector2Array = brk.trace
			var p := to_in(ev.position)
			if t[t.size() - 1].distance_to(p) >= 0.02:
				t.append(p)
				brk.trace = t
				_trace_preview()
			queue_redraw()
			return true
		return false

	## Live trace read-out: cleaned path, run-out, risk, pieces it would free, blocked or not.
	func _trace_preview() -> void:
		var path := BreakOut.clean_trace(brk.trace)
		brk.path = path
		brk.ext = BreakOut.extend_path(path) if path.size() >= 2 else PackedVector2Array()
		brk.risk = BreakOut.trace_risk(path)
		brk.bend = BreakOut.tightest_bend(path)
		brk.bad = false
		brk.frees = []
		var sh: Variant = sheet()
		if sh == null or path.size() < 2:
			return
		var fr: Array = view.frags(sh)
		var k := BreakOut.fragment_at(fr, path[0])
		if k < 0:
			return
		brk.frag = fr[k]
		brk.bad = BreakOut.self_crosses(path)
		for pl in sh.placements:
			if String(pl.get("cut", "")) != "free" and BreakOut.trace_hits_piece(fr[k], brk.ext, pl.poly_world):
				brk.bad = true
		if not brk.bad:
			brk.frees = _frees_in(BreakOut.split_path(fr[k], brk.ext))

	## Pieces that would sit alone in a small enough blank among `parts`.
	func _frees_in(parts: Array) -> Array:
		var sh: Variant = sheet()
		var out: Array = []
		if parts.size() < 2:
			return out
		for pl in sh.placements:
			var i := int(pl.index)
			if String(pl.get("cut", "")) != "" or view.blank_state(i) == "ready":
				continue
			var ip := GlassAssign.interior_point(pl.poly_world)
			for q in parts:
				if not Geometry2D.is_point_in_polygon(ip, q):
					continue
				var alone := true
				for o in sh.placements:
					if o != pl and String(o.get("cut", "")) == "" and Geometry2D.is_point_in_polygon(GlassAssign.interior_point(o.poly_world), q):
						alone = false
				if alone and view.fits_blank(i, q):
					out.append(i)
		return out

	func _aim_to(p: Vector2, shift: bool, alt: bool) -> void:
		var r := aim(brk.raw_a, p, shift, alt)
		brk.a = r[0]
		brk.b = r[1]
		brk.snap = r[2]
		brk.frees = would_free(brk.a, brk.b) if brk.a.distance_to(brk.b) >= 0.15 else []

	func _drop() -> void:
		var d := drag
		drag = {}
		var center: Vector2 = SheetLayout.bounds_of(SheetLayout.place_xform(view._shape[d.index], d.pos, view.rot_of(d.index)) * view._shape[d.index]).get_center()
		var sh: Variant = sheet()
		if sh != null and Rect2(Vector2.ZERO, sh.size).has_point(center):
			view.place(d.index, d.pos, view.rot_of(d.index))
		elif d.from_sheet:
			view.unplace(d.index)
		refresh_bad()

	func rotate_at_cursor() -> void:
		var i: int = drag.index if not drag.is_empty() else hover
		if i < 0:
			return
		view._rot[i] = SheetLayout.rot_of(view.rot_of(i) + 180.0)
		if drag.is_empty():
			var sh: Variant = sheet()
			for pl in sh.placements if sh != null else []:
				if pl.index == i:
					view.place(i, SheetLayout.bounds_of(pl.poly_world).position, view._rot[i])
					return
		refresh_bad()

	## Turn the lifted piece (else the hovered one) by `deg` (positive = clockwise on screen)
	## about the point under `at_px`, so the spot you hold stays under the cursor.
	func rotate_by(deg: float, at_px: Vector2) -> void:
		var i: int = drag.index if not drag.is_empty() else hover
		if i < 0 or deg == 0.0 or not view._shape.has(i):
			return
		var shape: PackedVector2Array = view._shape[i]
		var old: float = view.rot_of(i)
		var new_rot := SheetLayout.rot_of(old + deg)
		var pos := Vector2.ZERO
		if not drag.is_empty():
			pos = drag.pos
		else:
			var found := false
			var sh: Variant = sheet()
			for pl in sh.placements if sh != null else []:
				if pl.index == i:
					pos = SheetLayout.bounds_of(pl.poly_world).position
					found = true
			if not found:  # in the tray: just turn it
				view._rot[i] = new_rot
				queue_redraw()
				return
		var p := to_in(at_px)
		var turned := Transform2D(0.0, p) * Transform2D(deg_to_rad(deg), Vector2.ZERO) * Transform2D(0.0, -p) * SheetLayout.place_xform(shape, pos, old)
		var new_pos := SheetLayout.bounds_of(turned * shape).position
		view._rot[i] = new_rot
		if drag.is_empty():
			view.place(i, new_pos, new_rot)
			return
		drag.pos = new_pos
		drag.grab = p - new_pos
		refresh_bad()

	func _draw_piece(poly: PackedVector2Array, i: int, bad: bool, lifted: bool) -> void:
		var base: Color = view.glass_color(view._glass_of[i])
		var ink: Color = view.ink()
		var fill := base.lerp(Color("f4f1e6"), 0.38)
		fill.a = 1.0
		if bad:
			fill = fill.lerp(Color("e0443c"), 0.65)
		if lifted:
			var sh := PackedVector2Array()
			for p in poly:
				sh.append(p + Vector2(4, 4))
			_fill(sh, Color(0, 0, 0, 0.35))
		_fill(poly, fill)
		# cel highlight: lighter band along the top edge
		var closed := poly.duplicate()
		closed.append(poly[0])
		draw_polyline(closed, Color("e0443c") if bad else ink, 2.0, true)
		var c := GlassAssign.interior_point(poly)
		var font := get_theme_default_font()
		var fs := int(clampf(scale_px() * 0.55, 11.0, 20.0))
		var txt := str(view.numbers[i]) if i < view.numbers.size() else str(i)
		var lum := fill.get_luminance()
		var tc := ink if lum > 0.45 else Color("f4f1e6")
		var oc := Color("f4f1e6") if lum > 0.45 else ink
		var w := font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var at := c + Vector2(-w * 0.5, fs * 0.35)
		draw_string_outline(font, at, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 3, Color(oc, 0.8))
		draw_string(font, at, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, tc)

	## The piece's own grain direction (its xform's +X) as a short arrow, when it is turned off
	## the sheet's grain (or always while lifted), plus the turn in degrees while lifted.
	func _draw_grain(pl: Dictionary, px: PackedVector2Array, lifted: bool) -> void:
		var xf: Transform2D = pl.xform
		var free: bool = not view.grain_matters(int(pl.index))
		var ok: bool = not view.is_off_grain(pl)
		if (ok and not lifted) or (free and not lifted):
			return
		var c := GlassAssign.interior_point(px)
		var dir := xf.x.normalized()
		var col := Color("f4f1e6", 0.9) if ok else Color("f0b43c")
		if free:
			col = Color("f4f1e6", 0.45)  # grain-free glass: a faint arrow, never a warning
		var half := clampf(scale_px() * 0.6, 12.0, 30.0)
		var a := c - dir * half
		var off := dir.orthogonal() * clampf(scale_px() * 0.35, 9.0, 16.0)
		var b := c + dir * half
		draw_line(a + off, b + off, Color(0, 0, 0, 0.5), 4.0)
		draw_line(a + off, b + off, col, 2.0)
		draw_colored_polygon(PackedVector2Array([b + off + dir * 6.0, b + off - dir + dir.orthogonal() * 4.0, b + off - dir - dir.orthogonal() * 4.0]), col)
		if lifted:
			var deg := SheetLayout.rot_deg(xf)
			var txt := "%s°%s" % [_n(deg if deg <= 180.0 else deg - 360.0), "  no grain, any turn is fine" if free else ("" if ok else "  off grain")]
			var font := get_theme_default_font()
			var at := c + Vector2(-font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x * 0.5, -half - 14.0)
			draw_string_outline(font, at, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, 3, Color(0, 0, 0, 0.7))
			draw_string(font, at, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, col)

	## Parallel hatch lines (pixels) clipped to `poly`.
	func _hatch(poly: PackedVector2Array, angle: float, gap: float, col: Color, w: float) -> void:
		var b := SheetLayout.bounds_of(poly).grow(4.0)
		var dir := Vector2.from_angle(angle)
		var nrm := dir.orthogonal()
		var c := b.get_center()
		var half := b.size.length() * 0.5
		var t := -half
		while t <= half:
			var a := c + nrm * t - dir * half
			for seg in Geometry2D.intersect_polyline_with_polygon(PackedVector2Array([a, a + dir * half * 2.0]), poly):
				draw_polyline(seg, col, w)
			t += gap

	func _fill(poly: PackedVector2Array, col: Color) -> void:
		if poly.size() >= 3 and not Geometry2D.triangulate_polygon(poly).is_empty():
			draw_colored_polygon(poly, col)

	func _draw() -> void:
		if view == null or view.gid == "":
			var f := get_theme_default_font()
			draw_string(f, Vector2(PAD, 60), "Assign glass to pieces first, then lay them out on sheets.", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, view.ink().lightened(0.5) if view else Color.WHITE)
			return
		var ink: Color = view.ink()
		var font := get_theme_default_font()
		var r := sheet_rect()
		var gcol: Color = view.glass_color(view.gid)
		var sh: Variant = sheet()
		var dim: Color = view.dim_color()
		if sh == null and view.bench_mode and not view.finished.is_empty():
			var msg := "Every piece of this glass is out of the stock."
			draw_string(font, Vector2(r.get_center().x - font.get_string_size(msg, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x * 0.5, r.get_center().y), msg, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, view.dim_color())
		else:
			# sheet: hard shadow, glass, grain streaks, sheen, ink edge
			var irregular: bool = sh != null and sh.has("outline")
			var outline_px := _poly_px(sh.outline) if irregular else PackedVector2Array()
			if irregular:
				var shadow := PackedVector2Array()
				for p in outline_px:
					shadow.append(p + Vector2(6, 6))
				_fill(shadow, Color(0, 0, 0, 0.4))
				_fill(outline_px, gcol)
			else:
				draw_rect(Rect2(r.position + Vector2(6, 6), r.size), Color(0, 0, 0, 0.4))
				draw_rect(r, gcol)
			var streak := gcol.lightened(0.18) if gcol.get_luminance() < 0.6 else gcol.darkened(0.12)
			streak.a = 0.35
			var y := r.position.y + 7.0
			var k := 0
			while y < r.end.y - 3.0:
				var x0 := r.position.x + float((k * 53) % 40)
				var len := 60.0 + float((k * 97) % 140)
				if not irregular:
					draw_line(Vector2(x0, y), Vector2(minf(x0 + len, r.end.x), y), streak, 1.0 + float(k % 2))
				y += 9.0 + float((k * 7) % 11)
				k += 1
			if irregular:
				streak.a = 0.3
				_hatch(outline_px, 0.0, 11.0, streak, 1.0)
				# previous cuts: bench shows through, ink edge, faint hatch
				for h in sh.holes:
					var hp := _poly_px(h)
					_fill(hp, view._bench)
					_hatch(hp, -PI / 4.0, 7.0, Color(ink, 0.35), 1.0)
					var hc := hp.duplicate()
					hc.append(hp[0])
					draw_polyline(hc, ink, 2.0, true)
				var oc := outline_px.duplicate()
				oc.append(outline_px[0])
				draw_polyline(oc, ink, 3.0, true)
				for f in sh.get("factory_edges", []):  # intact factory edges: bright rim
					draw_line(to_px(f[0]), to_px(f[1]), Color("f4f1e6", 0.85), 3.0)
			else:
				draw_colored_polygon(PackedVector2Array([r.position, r.position + Vector2(r.size.x * 0.35, 0), r.position + Vector2(0, r.size.y * 0.5)]), Color(1, 1, 1, 0.10))
				var m: float = view.margin() * scale_px()
				if m > 0.0:
					draw_rect(Rect2(r.position + Vector2(m, m), r.size - Vector2(m, m) * 2), Color(0, 0, 0, 0.25), false, 1.0)
				draw_rect(r, ink, false, 3.0)
			# header line: grain arrow + size
			var ay := r.position.y - 11.0
			var a0 := Vector2(r.position.x, ay)
			var a1 := a0 + Vector2(64, 0)
			draw_line(a0, a1, dim, 2.0)
			draw_colored_polygon(PackedVector2Array([a1 + Vector2(7, 0), a1 + Vector2(-1, -5), a1 + Vector2(-1, 5)]), dim)
			draw_string(font, a1 + Vector2(14, 5), "grain", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, dim)
			var size: Vector2 = sh.size if sh != null else view.cur_size()
			var st := "%s x %s in  (%s %d of %d)" % [_n(size.x), _n(size.y), "offcut" if irregular else "sheet", view.sheet_i + 1, maxi(1, view.sheets().size())]
			draw_string(font, Vector2(r.end.x - font.get_string_size(st, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x, ay + 5), st, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, dim)
			if sh != null and sh.has("frags") and (not (sh.breaks as Array).is_empty() or not (sh.get("traces", []) as Array).is_empty() or (sh.frags as Array).size() != 1):
				_draw_frags(sh, gcol, ink, r)
			if sh != null:
				for pl in sh.placements:
					if not drag.is_empty() and drag.index == pl.index:
						continue
					var cs := String(pl.get("cut", ""))
					if cs == "free":
						continue
					var ppx := _poly_px(pl.poly_world)
					_draw_piece(ppx, pl.index, _bad.has(pl.index), false)
					_draw_grain(pl, ppx, false)
					if view.bench_mode and drag.is_empty():
						var bs: String = view.blank_state(int(pl.index))
						if bs == "ready":  # free in its blank: accent ring, double-click to shape cut
							var ring := ppx.duplicate()
							ring.append(ppx[0])
							draw_polyline(ring, view.accent(), 3.0, true)
						elif bs == "big" or bs == "shared":  # the box the blank has to fit in
							var zp := _poly_px(view.blank_zone(int(pl.index)))
							var hot := hover == int(pl.index)
							for e in zp.size():  # pale under dark so it reads on any glass
								var q0 := zp[e]
								var q1 := zp[(e + 1) % zp.size()]
								draw_line(q0, q1, Color(1, 1, 1, 0.35 if hot else 0.12), 3.5)
								draw_dashed_line(q0, q1, Color(ink, 0.95 if hot else 0.4), 2.0 if hot else 1.2, 6.0)
			if brk.has("trace") and sh != null:
				_draw_trace_preview(ink)
			elif not brk.is_empty() and sh != null:
				var fr: Array = view.frags(sh)
				var fk := BreakOut.fragment_at(fr, brk.a)
				var col := Color(1, 1, 1, 0.9)
				for pl in sh.placements:
					if fk >= 0 and String(pl.get("cut", "")) != "free" and BreakOut.hits_piece(fr[fk], brk.a, brk.b, pl.poly_world):
						col = Color("e0443c")
				for i in brk.get("frees", []):  # pieces this line would leave ready
					var fp := _poly_px(view._placement(i).poly_world)
					_fill(fp, Color(view.accent(), 0.35))
					var fr3 := fp.duplicate()
					fr3.append(fp[0])
					draw_polyline(fr3, view.accent(), 3.0, true)
				if String(brk.get("snap", "")) != "" and col != Color("e0443c"):
					col = view.accent()
				if fk >= 0:
					for c in BreakOut.chords(fr[fk], brk.a, brk.b):
						for e in (c as PackedVector2Array).size() - 1:
							draw_dashed_line(to_px(c[e]), to_px(c[e + 1]), col, 2.5, 8.0)
				draw_line(to_px(brk.a), to_px(brk.b), col, 1.5)
				if brk.a.distance_to(brk.b) >= 0.15:
					var tag := ""
					if col == Color("e0443c"):
						tag = "runs through a piece"
					elif not (brk.get("frees", []) as Array).is_empty():
						tag = "frees #%s" % ", #".join((brk.frees as Array).map(func(i): return str(view.numbers[i]) if i < view.numbers.size() else str(i + 1)))
					elif String(brk.snap) != "":
						tag = {"blank": "on the padding line", "hug": "hugs the piece", "edge": "along a piece edge"}.get(String(brk.snap), "")
					if tag != "":
						_tag(to_px(brk.b) + Vector2(14, -10), tag, col)
		_draw_anims(ink)
		if view.bench_mode and brk.is_empty() and drag.is_empty() and hover >= 0 and sh != null:
			var hp: Dictionary = view._placement(hover)
			if not hp.is_empty() and view._sheet_of(hover) == sh and String(hp.get("cut", "")) == "":
				var st: String = view.blank_state(hover)
				var txt: String = {"ready": "Ready: double-click or Enter to shape cut", "big": "Rough cut closer: inside the dashed padding",
					"shared": "Rough cut between it and its neighbour", "off": "Crosses a break: move it onto one piece of glass"}.get(st, "")
				if txt != "":
					var hb := SheetLayout.bounds_of(_poly_px(hp.poly_world))
					_tag(Vector2(hb.position.x, hb.end.y + 16), "#%s  %s" % [str(view.numbers[hover]) if hover < view.numbers.size() else str(hover + 1), txt], view.accent() if st == "ready" else Color(1, 1, 1))
		if _toast != "":
			var age := Time.get_ticks_msec() - _toast_t0
			var al := clampf(float(TOAST_MS - age) / 600.0, 0.0, 1.0)
			var fs := 15
			var tw := font.get_string_size(_toast, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
			var maxw := size.x - 80.0
			var tw2 := minf(tw, maxw)
			var tr2 := Rect2(Vector2(size.x * 0.5 - tw2 * 0.5 - 12, 6), Vector2(tw2 + 24, 28))
			draw_rect(tr2, Color(0, 0, 0, 0.75 * al))
			draw_rect(tr2, Color(view.accent(), al), false, 2.0)
			draw_string(font, tr2.position + Vector2(12, 19), _toast, HORIZONTAL_ALIGNMENT_LEFT, maxw, fs, Color(1, 1, 1, al))
		# tray
		var tr := tray_rect()
		draw_rect(tr, Color(0, 0, 0, 0.22 if view == null or view._bench.get_luminance() < 0.5 else 0.06))
		draw_rect(tr, ink.lightened(0.15), false, 2.0)
		var left: int = view.tray_all().size()
		draw_string(font, tr.position + Vector2(8, 15), ("Tray: %d unplaced (wheel scrolls)" % left) if left > 0 else ("Tray empty" if not view.finished.is_empty() else "Tray empty: every piece is on a sheet"), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, dim)
		var clip := tr.grow(-2)
		for t in tray_layout():
			if t.rect.end.x < clip.position.x or t.rect.position.x > clip.end.x:
				continue
			_draw_piece(t.poly, t.index, false, t.index == hover)
		if not drag.is_empty():
			var dp := drag_placement()
			var dpx := _poly_px(dp.poly_world)
			_draw_piece(dpx, drag.index, _bad.has(drag.index), true)
			_draw_grain(dp, dpx, true)

	## A broken-up sheet: bench shows where glass is gone, each fragment drawn on its own with the
	## break lines as pale cracks.
	func _draw_frags(sh: Dictionary, gcol: Color, ink: Color, r: Rect2) -> void:
		var outline: PackedVector2Array = _poly_px(sh.outline) if sh.has("outline") else PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)])
		_fill(outline, view._bench)
		for f in sh.frags:
			var fp := _poly_px(f)
			_fill(fp, gcol)
			_hatch(fp, 0.0, 11.0, Color(gcol.lightened(0.18), 0.3), 1.0)
			var fc := fp.duplicate()
			fc.append(fp[0])
			draw_polyline(fc, ink, 2.0, true)
		var sheet_poly: PackedVector2Array = sh.outline if sh.has("outline") else GlassStock.rect_poly(sh.size)
		for t in sh.get("traces", []):
			for c in Geometry2D.intersect_polyline_with_polygon(BreakOut.extend_path(t), sheet_poly):
				var cp := PackedVector2Array()
				for q in c:
					cp.append(to_px(q))
				draw_polyline(cp, Color("f4f1e6", 0.6), 1.0, true)
		for bl in sh.breaks:
			for f in sh.frags:
				for c in BreakOut.chords(f, bl[0], bl[1]):
					if (c as PackedVector2Array).size() >= 2:
						draw_line(to_px(c[0]), to_px(c[c.size() - 1]), Color("f4f1e6", 0.6), 1.0, true)

	func _draw_anims(ink: Color) -> void:
		var now := Time.get_ticks_msec()
		for a in anims:
			var t := clampf(float(now - int(a.t0)) / ANIM_MS, 0.0, 1.0)
			var rr: Rect2 = a.rect
			var sc: float = a.sc
			if a.kind == "pop":
				# up and out, then off to the right toward the Finished list
				var lift := sin(minf(t * 2.0, 1.0) * PI * 0.5)
				var slide := maxf(0.0, t - 0.4) / 0.6
				var off := Vector2(slide * slide * (size.x - rr.position.x), -18.0 * lift)
				var pts := PackedVector2Array()
				var c := SheetLayout.bounds_of(a.poly).get_center()
				var grow := 1.0 + 0.12 * lift
				for q in a.poly:
					pts.append(rr.position + (c + (q - c) * grow) * sc + off)
				var col := Color(view.glass_color(view.gid), 1.0 - slide)
				draw_colored_polygon(pts, col)
				var ring := pts.duplicate()
				ring.append(pts[0])
				draw_polyline(ring, Color(ink, 1.0 - slide), 3.0, true)
			elif a.kind == "crumble":
				# waste chips drop and spin a little, then fade
				var ci := 0
				for f in a.frags:
					var fc := SheetLayout.bounds_of(f).get_center()
					var away: Vector2 = (fc - a.c).normalized() if fc != a.c else Vector2(0.3, 0)
					var drift := away * 0.6 * t + Vector2(0, 2.4 * t * t)
					var rot := (0.6 if ci % 2 == 0 else -0.6) * t
					var fp := PackedVector2Array()
					for q in f:
						fp.append(rr.position + (fc + (q - fc).rotated(rot) + drift) * sc)
					draw_colored_polygon(fp, Color(view.glass_color(view.gid).darkened(0.15), 0.9 * (1.0 - t)))
					var fr2 := fp.duplicate()
					fr2.append(fp[0])
					draw_polyline(fr2, Color(ink, 1.0 - t), 1.5, true)
					ci += 1
			elif a.kind == "snap":
				for c in a.lines:
					if (c as PackedVector2Array).size() >= 2:
						draw_line(rr.position + c[0] * sc, rr.position + c[c.size() - 1] * sc, Color(1, 1, 1, 1.0 - t), 2.0 + 4.0 * (1.0 - t), true)
			else:
				var off2 := Vector2(-t * t * (rr.end.x + 40.0), 0.0)
				for f in a.frags:
					var fp := PackedVector2Array()
					for q in f:
						fp.append(rr.position + q * sc + off2)
					draw_colored_polygon(fp, Color(view.glass_color(view.gid), 1.0 - t))

	func _draw_trace_preview(_ink: Color) -> void:
		var path: PackedVector2Array = brk.get("path", PackedVector2Array())
		var risk: float = brk.get("risk", 0.0)
		var col := Color("e0443c") if bool(brk.get("bad", false)) else (Color(1, 1, 1, 0.95) if risk < 0.05 else Color("f2b84b") if risk < 0.3 else Color("ff7a3d"))
		for i in brk.get("frees", []):
			var fp := _poly_px(view._placement(i).poly_world)
			_fill(fp, Color(view.accent(), 0.35))
		var raw: PackedVector2Array = brk.trace
		if raw.size() >= 2:
			var rp := PackedVector2Array()
			for q in raw:
				rp.append(to_px(q))
			draw_polyline(rp, Color(col, 0.35), 1.0, true)
		if path.size() >= 2:
			var pp := PackedVector2Array()
			for q in path:
				pp.append(to_px(q))
			draw_polyline(pp, col, 2.5, true)
			if brk.has("frag"):
				for c in BreakOut.trace_chords(brk.frag, brk.ext):
					for e in (c as PackedVector2Array).size() - 1:
						draw_dashed_line(to_px(c[e]), to_px(c[e + 1]), Color(col, 0.8), 1.5, 7.0)
			var bend: Vector2 = brk.get("bend", Vector2.INF)
			if bend != Vector2.INF and risk >= 0.05:
				draw_arc(to_px(bend), 9.0, 0.0, TAU, 20, Color("ff7a3d"), 2.0, true)
			var tag := "goes through a piece" if bool(brk.bad) else ("%d%% break risk" % roundi(risk * 100.0) if risk >= 0.01 else "safe curve")
			if not (brk.get("frees", []) as Array).is_empty() and not bool(brk.bad):
				tag += "  ·  frees #%s" % ", #".join((brk.frees as Array).map(func(i): return str(view._num_of(i))))
			_tag(to_px(path[path.size() - 1]) + Vector2(14, -10), tag, col)

	## A small label with a dark backing (hover help, rough cut aim).
	func _tag(at: Vector2, txt: String, col: Color) -> void:
		var f := get_theme_default_font()
		var w := f.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x
		var x := clampf(at.x, 4.0, maxf(4.0, size.x - w - 16.0))
		draw_rect(Rect2(Vector2(x - 6, at.y - 14), Vector2(w + 12, 20)), Color(0, 0, 0, 0.72))
		draw_string(f, Vector2(x, at.y), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, col)

	static func _n(v: float) -> String:
		return str(int(v)) if is_equal_approx(v, roundf(v)) else "%.1f" % v


const MARGIN := 0.25
const _PE = preload("res://scripts/export/pattern_export.gd")


func _notification(what: int) -> void:
	if what == NOTIFICATION_THEME_CHANGED:
		_restyle()


## Re-reads the theme colors that are baked into the backdrop and the sheet drawing.
func _restyle() -> void:
	if _bg_sb == null:
		return
	var card := get_theme_stylebox("panel", "Card")
	_bg_sb.bg_color = _bench_of(card.bg_color if card is StyleBoxFlat else Color("1b1e27"))
	_bench = _bg_sb.bg_color
	if _board != null:
		_board.queue_redraw()


## Forgets placements, sheet state, rotations and stock (a different project was opened).
func reset_state() -> void:
	_state.clear()
	_rot.clear()
	_stock = []
	_stock_provided = false
	consumed_ids = []
	pieces = []
	numbers = []
	_by_glass = {}
	_shape.clear()
	_glass_of.clear()
	gid = ""
	sheet_i = 0
	_ready_seen.clear()
	if _off_btn != null:
		_off_btn.visible = false
	if _cut_btn != null:
		_cut_btn.visible = false
	if _board != null:
		_rebuild_tabs()
		_board.refresh_bad()
		_board.queue_redraw()


func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP


func setup(p_canvas: Node, p_library: Array) -> void:
	canvas = p_canvas
	library = p_library
	if _board == null:
		_build_ui()
	refresh(true)


## Re-read pieces and glass from the canvas. keep=false (or first call) runs auto-layout.
func refresh(auto := false) -> void:
	if canvas == null:
		return
	pieces = canvas.pieces
	numbers = _PE.piece_info(pieces).number if pieces.size() > 0 else []
	var asg: Array = canvas.project.glass_assignments
	_by_glass = SheetLayout.group_pieces(pieces, asg)
	_shape.clear()
	_glass_of.clear()
	for g in _by_glass:
		for it in _by_glass[g]:
			_shape[it.index] = it.poly
			_glass_of[it.index] = g
	for g in _by_glass:
		if not _state.has(g):
			_state[g] = {"size": SheetLayout.DEFAULT_SIZE, "sheets": []}
	for g in _state.keys():
		if not _by_glass.has(g):
			_state.erase(g)
	if auto and not (bench_mode and cutting_started()):
		auto_layout()
	else:
		_drop_stale()
		_ensure_sheet()
		_rebuild_tabs()
		_board.refresh_bad()


## Manual layout (Artisan) starts with every piece in the tray. A glass with no sheet yet gets one
## empty sheet so there is somewhere to drop pieces: without it a tray drag never landed and the
## lifted piece did not follow the cursor.
func _ensure_sheet() -> void:
	if _state.has(gid) and _state[gid].sheets.is_empty() and not tray().is_empty():
		_state[gid].sheets.append(_empty_sheet(_state[gid].size))
		sheet_i = 0


func _empty_sheet(sz: Vector2) -> Dictionary:
	return {"size": sz, "placements": [], "factory_edges": GlassStock.rect_edges(sz)}


## Backdrop behind the sheets: a darker card tone, gentler on light themes so it stays airy.
static func _bench_of(c: Color) -> Color:
	return c.darkened(0.3 if c.get_luminance() < 0.5 else 0.1)


func ink() -> Color:
	return canvas.C_INK if canvas != null and "C_INK" in canvas else Color("0e1117")


var last_flash := ""
var rough_style := "line"  ## rough cut: "line" (straight, snaps) or "trace" (freehand, T toggles)
var trace_roll := -1.0  ## tests: force the break-risk roll (0..1); -1 = random
var _rng := RandomNumberGenerator.new()
var accent_color := Color("f2b84b")  ## set by main from the theme


func accent() -> Color:
	return accent_color


func dim_color() -> Color:
	return get_theme_color("font_color", "DimLabel") if has_theme_color("font_color", "DimLabel") else Color(0.7, 0.7, 0.7)


func glass_color(id: String) -> Color:
	for g in library:
		if g.get("id", "") == id:
			return Color.from_string(str(g.get("color", "#888888")), Color.GRAY)
	return Color.GRAY


func glass_name(id: String) -> String:
	for g in library:
		if g.get("id", "") == id:
			return Brands.display(str(g.get("name", id)))
	return id


func cur_size() -> Vector2:
	return _state[gid].size if _state.has(gid) else SheetLayout.DEFAULT_SIZE


func sheets() -> Array:
	return _state[gid].sheets if _state.has(gid) else []


## Pieces of the current glass not on any sheet: [{index, poly}].
func tray() -> Array:
	var placed := {}
	for s in sheets():
		for pl in s.placements:
			placed[pl.index] = true
	return _by_glass.get(gid, []).filter(func(it): return not placed.has(it.index) and not finished.has(it.index))


func tray_all() -> Array:
	return tray().map(func(it): return it.index)


func layout() -> Dictionary:
	var out := {}
	for g in _state:
		out[g] = _state[g].sheets
	return out


## Every sheet, completed ones too (stats, the cut list, the job summary).
func layout_all() -> Dictionary:
	var out := layout()
	for g in done_sheets:
		out[g] = (out.get(g, []) as Array) + (done_sheets[g] as Array)
	return out


# ---------- bench: cut, break out, complete ----------

## True once any piece on a current sheet is scored or broken out (re-packing would lose that).
func cutting_started() -> bool:
	for g in _state:
		for sh in _state[g].sheets:
			if not (sh.get("breaks", []) as Array).is_empty() or not (sh.get("traces", []) as Array).is_empty():
				return true
			for pl in sh.placements:
				if String(pl.get("cut", "")) != "":
					return true
	return false

## "" placed (not cut yet) or "free" (cut and out of the glass).
func cut_state(index: int) -> String:
	for g in _state:
		for sh in _state[g].sheets:
			for pl in sh.placements:
				if int(pl.index) == index:
					return String(pl.get("cut", ""))
	return "free" if finished.has(index) else ""


func _placement(index: int) -> Dictionary:
	for g in _state:
		for sh in _state[g].sheets:
			for pl in sh.placements:
				if int(pl.index) == index:
					return pl
	return {}


func _sheet_of(index: int) -> Dictionary:
	for g in _state:
		for sh in _state[g].sheets:
			for pl in sh.placements:
				if int(pl.index) == index:
					return sh
	return {}


## The sheet as fragments: its outline at first, then whatever the rough cuts left. An old offcut
## with a hole in it is opened up first: a straight break runs through each hole to the edge (real
## glass can't hold a closed hole), so every fragment is one simple outline.
func frags(sh: Dictionary) -> Array:
	if not sh.has("frags"):
		var fr: Array = [sh.outline if sh.has("outline") else GlassStock.rect_poly(sh.size)]
		sh["breaks"] = []
		for h in sh.get("holes", []):
			var hp: PackedVector2Array = h
			if hp.size() < 3:
				continue
			var c := SheetLayout.bounds_of(hp).get_center()
			var k := BreakOut.fragment_at(fr, c)
			if k < 0:
				k = BreakOut.fragment_at(fr, hp[0])
			if k < 0:
				continue
			var parts := BreakOut.split(fr[k], c, c + Vector2(0, 1))
			fr.remove_at(k)
			for q in parts:
				for r in Geometry2D.clip_polygons(q, hp):
					if not Geometry2D.is_polygon_clockwise(r) == Geometry2D.is_polygon_clockwise(q):
						continue
					if absf(BreakOut.area(r)) > 0.05:
						fr.append(r)
			(sh.breaks as Array).append([c, c + Vector2(0, 1)])
		sh["frags"] = fr
	return sh.frags


## How far a blank may reach past the piece's bounding box on any side before the shape cut is
## allowed (inches). Real rough cuts leave about an inch.
func blank_margin() -> float:
	return Tuning.get_f("cut.blank_margin", BLANK_MARGIN)


## The fragment of glass piece `index` sits in (empty when it is not wholly inside one).
func blank_of(index: int) -> PackedVector2Array:
	var sh := _sheet_of(index)
	var pl := _placement(index)
	if sh.is_empty() or pl.is_empty():
		return PackedVector2Array()
	var fr := frags(sh)
	var k := BreakOut.fragment_at(fr, GlassAssign.interior_point(pl.poly_world))
	if k < 0:
		return PackedVector2Array()
	var inner := Geometry2D.offset_polygon(pl.poly_world, -BreakOut.PIECE_TOL)
	if not inner.is_empty() and not Geometry2D.clip_polygons(inner[0], fr[k]).is_empty():
		return PackedVector2Array()  # it hangs over a break or off the glass
	return fr[k]


## Bounding box of the padding zone (snap targets, zoom).
func blank_box(index: int) -> Rect2:
	var z := blank_zone(index)
	return SheetLayout.bounds_of(z) if z.size() >= 3 else Rect2()


## The padding the blank must stay inside: the piece outline grown by blank_margin().
func blank_zone(index: int) -> PackedVector2Array:
	var pl := _placement(index)
	if pl.is_empty():
		return PackedVector2Array()
	var g := Geometry2D.offset_polygon(pl.poly_world, blank_margin(), Geometry2D.JOIN_MITER)
	return g[0] if not g.is_empty() else pl.poly_world


## Glass in `frag` sticking out past piece `index`'s padding, sq in.
func blank_overflow(index: int, frag: PackedVector2Array) -> float:
	var z := blank_zone(index)
	var over := 0.0
	for q in Geometry2D.clip_polygons(frag, z):
		if Geometry2D.is_polygon_clockwise(q) == Geometry2D.is_polygon_clockwise(frag):
			over += absf(BreakOut.area(q))
	return over


## A blank fits when almost nothing sticks out past the padding. Straight cuts round a curve leave
## small corners, so a little slack (BLANK_SLACK sq in plus 3% of the piece) is allowed.
func fits_blank(index: int, frag: PackedVector2Array) -> bool:
	var pl := _placement(index)
	if pl.is_empty():
		return false
	return blank_overflow(index, frag) <= BLANK_SLACK + 0.03 * absf(BreakOut.area(pl.poly_world))


## Can piece `index` be shape cut yet? "ready", "big" (rough cut more glass away first),
## "shared" (another piece is in the same fragment), "off" (it crosses a break or the edge),
## "done" (already cut) or "" (not placed).
func blank_state(index: int) -> String:
	var pl := _placement(index)
	if pl.is_empty():
		return ""
	if String(pl.get("cut", "")) != "":
		return "done"
	var b := blank_of(index)
	if b.is_empty():
		return "off"
	var sh := _sheet_of(index)
	for o in sh.placements:
		if o != pl and String(o.get("cut", "")) != "free" and Geometry2D.is_point_in_polygon(GlassAssign.interior_point(o.poly_world), b):
			return "shared"
	if not fits_blank(index, b):
		return "big"
	return "ready"


## Rough cut along a traced path (inches, raw mouse samples). The path runs on straight past both
## ends so the glass still breaks edge to edge. Bends carry break risk: if the roll fails, the break
## runs off straight between the trace's ends, the glass between the two is lost, and a piece in the
## way cracks and goes back to the tray. Returns {res: ok | failed | miss | piece | cross, risk}.
func apply_trace(raw: PackedVector2Array) -> Dictionary:
	var s := sheets()
	var path := BreakOut.clean_trace(raw)
	if sheet_i >= s.size() or path.size() < 2 or path[0].distance_to(path[path.size() - 1]) < 0.15:
		return {"res": "miss", "risk": 0.0}
	if BreakOut.self_crosses(path):
		return {"res": "cross", "risk": 0.0}
	var sh: Dictionary = s[sheet_i]
	var fr := frags(sh)
	var k := BreakOut.fragment_at(fr, path[0])
	if k < 0:
		k = BreakOut.fragment_at(fr, path[path.size() / 2])
	if k < 0:
		return {"res": "miss", "risk": 0.0}
	var ext := BreakOut.extend_path(path)
	for pl in sh.placements:
		if String(pl.get("cut", "")) != "free" and BreakOut.trace_hits_piece(fr[k], ext, pl.poly_world):
			return {"res": "piece", "risk": 0.0}
	var parts := BreakOut.split_path(fr[k], ext)
	if parts.size() < 2:
		return {"res": "miss", "risk": 0.0}
	var risk := BreakOut.trace_risk(path)
	var roll := trace_roll if trace_roll >= 0.0 else _rng.randf()
	var frag: PackedVector2Array = fr[k]
	fr.remove_at(k)
	if roll >= risk:
		fr.append_array(parts)
		if not sh.has("traces"):
			sh["traces"] = []
		(sh.traces as Array).append(path)
		_board.snap_line(BreakOut.trace_chords(frag, ext))
		Sfx.play("snap")
		_after_rough(sh)
		return {"res": "ok", "risk": risk}
	# ran off: the break follows the straight line between the ends instead
	var a := path[0]
	var b := path[path.size() - 1]
	var straight := BreakOut.split(frag, a, b)
	var keep: Array = []
	for q in straight:
		for t in parts:
			for r in Geometry2D.intersect_polygons(q, t):
				if absf(BreakOut.area(r)) > 0.01:
					keep.append(r)
	var lost := absf(BreakOut.area(frag))
	for q in keep:
		lost -= absf(BreakOut.area(q))
	waste_area += maxf(0.0, lost)
	var bulge: Array = []
	for t in parts:
		for q in straight:
			for r in Geometry2D.clip_polygons(t, q):
				if absf(BreakOut.area(r)) > 0.01 and Geometry2D.is_polygon_clockwise(r) == Geometry2D.is_polygon_clockwise(t):
					bulge.append(r)
	fr.append_array(keep)
	(sh.breaks as Array).append([a, b])
	for bq in bulge:
		_board.crumble(bq, PackedVector2Array())
	var ruined: Array = []
	for pl in sh.placements.duplicate():
		if String(pl.get("cut", "")) == "free":
			continue
		if BreakOut.fragment_at(fr, GlassAssign.interior_point(pl.poly_world)) < 0 or BreakOut.hits_piece(frag, a, b, pl.poly_world):
			ruined.append(_num_of(int(pl.index)))
			sh.placements = sh.placements.filter(func(p): return p != pl)
	Sfx.play("crunch")
	flash(("The break ran off straight (%d%% risk). " % roundi(risk * 100.0)) + (("Piece #%s cracked and went back to the tray." % ", #".join(ruined.map(func(x): return str(x)))) if not ruined.is_empty() else "The glass between the trace and the straight line is lost."))
	_after_rough(sh)
	return {"res": "failed", "risk": risk}


## After any rough cut: announce newly ready blanks, refresh.
func _after_rough(sh: Dictionary) -> void:
	var ready: Array = []
	for pl in sh.placements:
		if blank_state(int(pl.index)) == "ready" and not _ready_seen.has(int(pl.index)):
			_ready_seen[int(pl.index)] = true
			ready.append(_num_of(int(pl.index)))
	if not ready.is_empty():
		flash("Blank ready for #%s. Double-click it to shape cut." % ", #".join(ready.map(func(x): return str(x))))
		Sfx.play("success")
	_sync_bench_ui()
	_board.refresh_bad()
	layout_changed.emit()


## The piece Enter would shape cut: the hovered one if ready, else the lowest-numbered ready
## piece on this sheet, else on any sheet. -1 when none is ready.
func next_ready() -> int:
	if _board.hover >= 0 and blank_state(_board.hover) == "ready":
		return _board.hover
	var best := -1
	for pass_i in 2:
		var pool: Array = sheets() if pass_i == 0 else layout_all().values().reduce(func(acc, v): return acc + v, [])
		for sh in pool:
			for pl in sh.placements:
				var i := int(pl.index)
				if blank_state(i) == "ready" and (best < 0 or _num_of(i) < _num_of(best)):
					best = i
		if best >= 0:
			return best
	return best


func _num_of(i: int) -> int:
	return int(numbers[i]) if i < numbers.size() else i + 1


## Show piece `index` on the board: switch to its glass and sheet. Returns false if not placed.
func focus_piece(index: int) -> bool:
	for g in _state:
		var ss: Array = _state[g].sheets
		for k in ss.size():
			for pl in ss[k].placements:
				if int(pl.index) == index:
					if g != gid or k != sheet_i:
						gid = g
						sheet_i = k
						_rebuild_tabs()
						_sync_bench_ui()
					_board.hover = index
					_board.queue_redraw()
					return true
	return false


## Plain words for a blank_state that is not ready.
func blank_hint(index: int) -> String:
	var n := int(numbers[index]) if index < numbers.size() else index + 1
	match blank_state(index):
		"big":
			return "Rough cut first: break lines or traces across the glass until piece #%d sits in a blank within %s in of its outline (the dashed line)." % [n, _num(blank_margin())]
		"shared":
			return "Rough cut first: piece #%d shares its glass with another piece. Break a line between them." % n
		"off":
			return "Piece #%d hangs over a break or the edge. Move it onto one piece of glass." % n
	return ""


static func _num(v: float) -> String:
	return str(int(v)) if is_equal_approx(v, roundf(v)) else "%.2f" % v


## The shape cut on piece `index` is over. Clean: the piece snaps out of its blank and slides to
## Finished. Cracked: the blank is ruined and the piece goes back to the tray to be laid out again.
## Either way the blank leaves the stock; whatever is left of it is waste.
func break_out(index: int, cracked := false) -> void:
	var pl := _placement(index)
	var sh := _sheet_of(index)
	if pl.is_empty() or String(pl.get("cut", "")) == "free":
		return
	var own := blank_state(index) == "ready"
	var fr := frags(sh)
	var k := BreakOut.fragment_at(fr, GlassAssign.interior_point(pl.poly_world))
	var blank: PackedVector2Array = fr[k] if k >= 0 else PackedVector2Array()
	if k >= 0 and own:
		fr.remove_at(k)
	elif k >= 0:
		# no blank of its own (cut started some other way): take just the piece out of the glass
		var rest := Geometry2D.clip_polygons(fr[k], pl.poly_world)
		fr.remove_at(k)
		for q in rest:
			if Geometry2D.is_polygon_clockwise(q) == Geometry2D.is_polygon_clockwise(blank) and absf(BreakOut.area(q)) > 0.05:
				fr.append(q)
		blank = pl.poly_world if not cracked else PackedVector2Array()
	var piece_area := absf(BreakOut.area(pl.poly_world))
	waste_area += maxf(0.0, absf(BreakOut.area(blank)) - (0.0 if cracked else piece_area))
	if cracked:
		_board.crumble(blank, PackedVector2Array())
		sh.placements = sh.placements.filter(func(p): return p != pl)
		Sfx.play("crunch")
		flash("The blank cracked. Piece #%d went back to the tray: place it on fresh glass and cut it again." % (int(numbers[index]) if index < numbers.size() else index + 1))
	else:
		pl["cut"] = "free"
		if not finished.has(index):
			finished.append(index)
		_board.crumble(blank, pl.poly_world)
		_board.pop_out(pl.poly_world)
		Sfx.play("snap")
		piece_finished.emit(index)
	_sync_bench_ui()
	_board.refresh_bad()
	layout_changed.emit()


## Old name: a clean cut. Kept for callers that only know "scored".
func set_scored(index: int) -> void:
	break_out(index)


## Straight line or freehand trace for rough cuts (switches to rough cut mode too).
func set_rough_style(st: String) -> void:
	rough_style = st if st in ["line", "trace"] else "line"
	if _trace_btn != null:
		_trace_btn.set_pressed_no_signal(rough_style == "trace")
	if tool_mode != "break":
		set_tool_mode("break")
	else:
		_sync_bench_ui()
	_board.queue_redraw()


func set_tool_mode(m: String) -> void:
	tool_mode = m if m in ["place", "break"] else "place"
	if _break_btn != null:
		_break_btn.set_pressed_no_signal(tool_mode == "break")
		_place_btn.set_pressed_no_signal(tool_mode == "place")
	_sync_bench_ui()
	_board.queue_redraw()


## Rough cut the glass on the current sheet along the line through a and b (inches). The break runs
## across the whole fragment you started in. Returns "ok", "miss" (not on the glass) or "piece"
## (it would run through a piece that is still wanted).
func apply_break(a: Vector2, b: Vector2) -> String:
	var s := sheets()
	if sheet_i >= s.size() or a.distance_to(b) < 0.05:
		return "miss"
	var sh: Dictionary = s[sheet_i]
	var fr := frags(sh)
	var k := BreakOut.fragment_at(fr, a)
	if k < 0:
		k = BreakOut.fragment_at(fr, a.lerp(b, 0.5))
	if k < 0:
		return "miss"
	for pl in sh.placements:
		if String(pl.get("cut", "")) != "free" and BreakOut.hits_piece(fr[k], a, b, pl.poly_world):
			return "piece"
	var chord := BreakOut.chords(fr[k], a, b)
	var parts := BreakOut.split(fr[k], a, b)
	if parts.size() < 2:
		return "miss"
	fr.remove_at(k)
	fr.append_array(parts)
	(sh.breaks as Array).append([a, b])
	_board.snap_line(chord)
	var ready: Array = []
	for pl in sh.placements:
		if blank_state(int(pl.index)) == "ready" and not _ready_seen.has(int(pl.index)):
			_ready_seen[int(pl.index)] = true
			ready.append(int(numbers[int(pl.index)]) if int(pl.index) < numbers.size() else int(pl.index) + 1)
	if not ready.is_empty():
		flash("Blank ready for #%s. Double-click it to shape cut." % ", #".join(ready.map(func(x): return str(x))))
		Sfx.play("success")
	_sync_bench_ui()
	_board.refresh_bad()
	layout_changed.emit()
	return "ok"


## Done with this sheet: what is left becomes stock (offcut tier applies) and the sheet leaves
## the bench. Placed pieces that were never cut go back to the tray. Returns the kept items.
func complete_sheet() -> Array:
	var s := sheets()
	if sheet_i >= s.size():
		return []
	var sh: Dictionary = s[sheet_i]
	var fr := frags(sh)
	var factory: Array = sh.get("factory_edges", GlassStock.rect_edges(sh.size))
	var parent := {"glass_id": gid, "factory_edges": factory, "created_day": 1}
	var items: Array = []
	for f in fr:
		var it := GlassStock._make_offcut(parent, f, [], -1)  # re-normalized; keeps surviving factory edges
		if not it.is_empty():
			items.append(it)
	var t := GlassStock.saved_offcut_tier() if offcut_tier == "" else {"tier": offcut_tier, "sizes": offcut_sizes}
	var kept := GlassStock.filter_offcuts(items, t.tier, t.sizes)
	sh.placements = sh.placements.filter(func(p): return String(p.get("cut", "")) == "free")
	if not done_sheets.has(gid):
		done_sheets[gid] = []
	(done_sheets[gid] as Array).append(sh)
	s.remove_at(sheet_i)
	_board.slide_away(fr)
	sheet_i = clampi(sheet_i, 0, maxi(0, s.size() - 1))
	_ensure_sheet()
	_after_change()
	sheet_completed.emit(kept, String(sh.get("stock_id", "")))
	return kept


## A short note over the board (rough cut feedback); fades on its own.
func flash(msg: String) -> void:
	last_flash = msg
	if _board != null:
		_board.toast(msg)


func _sync_bench_ui() -> void:
	if _break_btn == null:
		return
	_break_btn.visible = bench_mode
	_place_btn.visible = bench_mode
	_trace_btn.visible = bench_mode and tool_mode == "break"
	_complete_btn.visible = bench_mode
	var s := sheets()
	var sh: Dictionary = s[sheet_i] if sheet_i < s.size() else {}
	var any_free := false
	for pl in sh.get("placements", []):
		any_free = any_free or String(pl.get("cut", "")) == "free"
	_complete_btn.disabled = not any_free and (sh.get("breaks", []) as Array).is_empty() and (sh.get("traces", []) as Array).is_empty()
	if _cut_btn != null and bench_mode:
		_cut_btn.visible = false
	if _hint != null and bench_mode:
		_hint.text = ("Trace a path across the glass: its ends run on straight to the edges. Gentle curves are safe; tight bends show a break risk. T: straight lines.  Right-click: Place"
			if tool_mode == "break" and rough_style == "trace" else
			"Drag a straight line across the glass: it breaks edge to edge. It snaps to the dashed padding and piece edges (Alt: no snap, Shift: straight). T: trace instead. Enter shape cuts a ready piece.  Right-click: Place"
			if tool_mode == "break" else
			"Drag pieces on  |  Q/E or wheel rotate (Shift = 1°)  |  right-click: back to the tray  |  B: rough cut  |  double-click or Enter on a lit piece: shape cut")


func stats() -> Dictionary:
	return SheetLayout.stats(layout(), library)


## Edge margin new sheets keep clear. Store sheets have clean factory edges, so pieces always
## pack flush against them (one less score per edge). The grind allowance still pads each piece.
func margin() -> float:
	return 0.0


func glass_entry(id: String) -> Dictionary:
	for g in library:
		if g.get("id", "") == id:
			return g
	return {}


## Whether grain direction matters for piece `index` (its glass, GlassLibrary.has_grain).
func grain_matters(index: int) -> bool:
	return GlassLibrary.has_grain(glass_entry(String(_glass_of.get(index, ""))))


## Off grain only counts on glass that has a grain.
func is_off_grain(pl: Dictionary) -> bool:
	return grain_matters(int(pl.index)) and not JobSummary.grain_ok(pl)


## Placed pieces of grain glass turned off the grain (Layout warning).
func off_grain_count() -> int:
	var n := 0
	for g in _state:
		for sh in _state[g].sheets:
			for pl in sh.placements:
				if is_off_grain(pl):
					n += 1
	return n


## Turns auto-layout may try for glass `g` under the current orientation choice.
func turns_for(g: String) -> Array:
	match orient:
		"keep":
			return SheetLayout.turns_for("keep")
		"quarter":
			return SheetLayout.turns_for("quarter")
	return SheetLayout.turns_for("free" if not GlassLibrary.has_grain(glass_entry(g)) else "keep")


func _turns_map(ids: Array) -> Dictionary:
	var m := {}
	for g in ids:
		m[g] = turns_for(g)
	return m


func set_gap(v: float) -> void:
	gap = clampf(v, 0.0, GAP_MAX)
	_sync_options()
	_options_changed()


func set_orient(o: String) -> void:
	if o in ORIENTS:
		orient = o
	_sync_options()
	_options_changed()


## Option changed: while auto-place is on, re-pack after a short pause (slider drags fire a lot).
func _options_changed() -> void:
	if not auto_place or canvas == null or _board == null:
		return
	if _repack_timer != null and _repack_timer.is_inside_tree():
		_repack_timer.start(REPACK_DELAY)
	else:
		auto_layout()


func _sync_options() -> void:
	if _gap_slider == null:
		return
	_gap_slider.set_value_no_signal(gap)
	_gap_label.text = "%s in" % Board._n(gap)
	_orient_opt.select(ORIENTS.find(orient))


func auto_layout() -> void:
	if bench_mode and cutting_started():
		flash("Re-packing would undo your cuts. Complete the sheets you've started first.")
		Sfx.play("error")
		return
	var sizes := {}
	for g in _state:
		sizes[g] = _state[g].size
	var todo := {}  # finished pieces are out of the glass already; never lay them out again
	for g in _by_glass:
		todo[g] = (_by_glass[g] as Array).filter(func(it): return not finished.has(it.index))
	var res := SheetLayout.auto_layout(todo, sizes, _turns_map(_by_glass.keys()), margin(), _stock_map(), gap)
	repacks += 1
	auto_place = true
	for g in _state:
		_state[g].sheets = res.get(g, [])
	for i in _shape:
		_rot[i] = 0.0
	for g in _state:
		for sh in _state[g].sheets:
			for pl in sh.placements:
				_rot[pl.index] = SheetLayout.rot_deg(pl.xform)
	if not _by_glass.has(gid):
		gid = _by_glass.keys()[0] if not _by_glass.is_empty() else ""
	sheet_i = 0
	_after_change()


func _stock_map() -> Dictionary:
	var m := {}
	if use_offcuts:
		for it in _stock:
			if not m.has(it.glass_id):
				m[it.glass_id] = []
			m[it.glass_id].append(it)
	return m


## Inventory to lay out on (GlassStock items). Re-runs auto-layout.
func set_stock(items: Array, relayout := true) -> void:
	_stock = items
	_stock_provided = true
	if _off_btn != null:
		_off_btn.visible = true
	if _cut_btn != null:
		_cut_btn.visible = not bench_mode
	if relayout and canvas != null and _board != null:
		auto_layout()


func set_use_offcuts(on: bool) -> void:
	use_offcuts = on
	auto_layout()


## Factory-edge length (inches) a placement lies against on the current sheet.
func factory_edge_length_used(placement: Dictionary) -> float:
	var s := sheets()
	return SheetLayout.factory_edge_length_used(placement, s[sheet_i]) if sheet_i < s.size() else 0.0


## Commit: cut every placed piece out of its sheet/offcut with GlassStock.cut. Returns (and
## emits stock_changed with) the remaining stock items the offcut tier keeps. consumed_ids lists the offcuts used up.
func cut_pieces() -> Array:
	var remaining: Array = []
	consumed_ids = []
	for g in _state:
		for sh in _state[g].sheets:
			if sh.placements.is_empty():
				continue
			var item: Dictionary = {}
			if sh.has("stock_id"):
				consumed_ids.append(sh.stock_id)
				for it in _stock:
					if it.id == sh.stock_id:
						item = it
			else:
				item = GlassStock.new_sheet(g, sh.size)
			if item.is_empty():
				continue
			var polys: Array = sh.placements.map(func(p): return p.poly_world)
			remaining.append_array(GlassStock.cut(item, polys, 0.0).remaining)  # shapes already include kerf
	var t := GlassStock.saved_offcut_tier() if offcut_tier == "" else {"tier": offcut_tier, "sizes": offcut_sizes}
	remaining = GlassStock.filter_offcuts(remaining, t.tier, t.sizes)  # offcut saving tier
	_cut_btn.disabled = true
	stock_changed.emit(remaining)
	return remaining


## Shape signature of a normalized piece polygon: area plus a hash of the rounded vertices.
static func poly_sig(poly: PackedVector2Array) -> String:
	var a := 0.0
	var h := 17
	for i in poly.size():
		var q := poly[(i + 1) % poly.size()]
		a += poly[i].x * q.y - q.x * poly[i].y
		h = (h * 31 + roundi(poly[i].x * 100.0)) % 1000000007
		h = (h * 31 + roundi(poly[i].y * 100.0)) % 1000000007
	return "%d:%d:%d" % [poly.size(), roundi(absf(a) * 50.0), h]


func _stamp_sigs() -> void:
	for g in _state:
		var free := not GlassLibrary.has_grain(glass_entry(g))
		for s in _state[g].sheets:
			for p in s.placements:
				if not p.has("sig") and _shape.has(p.index):
					p["sig"] = poly_sig(_shape[p.index])
				p["grain_free"] = free  # JobSummary.grain_ok reads it


func _drop_stale() -> void:
	for g in _state:
		for s in _state[g].sheets:
			s.placements = s.placements.filter(func(p):
				if not _shape.has(p.index) or _glass_of[p.index] != g:
					return false
				return not p.has("sig") or p.sig == poly_sig(_shape[p.index]))
	if not _by_glass.has(gid):
		gid = _by_glass.keys()[0] if not _by_glass.is_empty() else ""


## rot: bool (true = 180) or degrees, see SheetLayout.place_xform.
func place(index: int, pos: Vector2, rot: Variant = 0.0) -> void:
	auto_place = false  # a hand move: options no longer re-pack over it
	for g in _state:
		for s in _state[g].sheets:
			s.placements = s.placements.filter(func(p): return p.index != index)
	var s: Array = sheets()
	if sheet_i < s.size():
		_rot[index] = SheetLayout.rot_of(rot)
		var pl := SheetLayout.make_placement(index, _shape[index], pos, rot)
		s[sheet_i].placements.append(pl)
	_after_change()


func unplace(index: int) -> void:
	auto_place = false
	for s in sheets():
		s.placements = s.placements.filter(func(p): return p.index != index)
	_after_change()


func _after_change() -> void:
	_stamp_sigs()
	_sync_bench_ui()
	var s := sheets()
	var keep: Array = []
	for k in s.size():
		if not s[k].placements.is_empty() or k == sheet_i:
			keep.append(s[k])
	if _state.has(gid):
		_state[gid].sheets = keep
	sheet_i = clampi(sheet_i, 0, maxi(0, keep.size() - 1))
	_rebuild_tabs()
	_board.refresh_bad()
	if _cut_btn != null:
		_cut_btn.disabled = false
	layout_changed.emit()


func _build_ui() -> void:
	var bg := Panel.new()  # opaque backdrop so the design underneath does not show through
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	var card := get_theme_stylebox("panel", "Card")
	sb.bg_color = _bench_of(card.bg_color if card is StyleBoxFlat else Color("1b1e27"))
	_bench = sb.bg_color
	_bg_sb = sb
	bg.add_theme_stylebox_override("panel", sb)
	add_child(bg)
	var root := VBoxContainer.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.offset_left = 12
	root.offset_top = 10
	root.offset_right = -12
	root.offset_bottom = -10
	add_child(root)
	var head := HBoxContainer.new()
	head.name = "Head"
	head.add_theme_constant_override("separation", 6)
	root.add_child(head)
	var auto := _btn("Auto-layout", "Pack every piece on sheets, flush against the factory edges")
	auto.name = "AutoLayout"
	auto.pressed.connect(auto_layout)
	head.add_child(auto)
	_opts_btn = _btn("Options", "Auto-layout spacing and turning, offcuts first, rotate step")
	_opts_btn.name = "OptionsButton"
	_opts_btn.toggle_mode = true
	head.add_child(_opts_btn)
	_size_opt = OptionButton.new()
	_size_opt.theme_type_variation = "SmallButton"
	_size_opt.tooltip_text = "Size of new sheets for this glass"
	for sz in SheetLayout.SHEET_SIZES:
		_size_opt.add_item("%s x %s in" % [Board._n(sz.x), Board._n(sz.y)])
	_size_opt.select(SheetLayout.SHEET_SIZES.find(SheetLayout.DEFAULT_SIZE))
	_size_opt.item_selected.connect(_on_size)
	head.add_child(_size_opt)
	var prev := _btn("<", "Previous sheet ( [ )")
	prev.pressed.connect(func() -> void: _go(-1))
	head.add_child(prev)
	_sheet_label = Label.new()
	_sheet_label.theme_type_variation = "DimLabel"
	head.add_child(_sheet_label)
	var nxt := _btn(">", "Next sheet ( ] )")
	nxt.pressed.connect(func() -> void: _go(1))
	head.add_child(nxt)
	var add := _btn("+ Sheet", "Add an empty sheet")
	add.pressed.connect(_add_sheet)
	head.add_child(add)
	_cut_btn = _btn("Cut these pieces", "Commit: cut the placed pieces and keep the leftover glass")
	_cut_btn.pressed.connect(cut_pieces)
	_cut_btn.visible = _stock_provided
	head.add_child(_cut_btn)
	_info = Label.new()
	_info.name = "Summary"
	_info.theme_type_variation = "DimLabel"
	_info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_info.clip_text = true
	_info.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	head.add_child(_info)
	# options live in a popover under their button
	_opts_pop = PopupPanel.new()
	_opts_pop.name = "OptionsPopup"
	var ob := VBoxContainer.new()
	ob.add_theme_constant_override("separation", 8)
	_opts_pop.add_child(ob)
	ob.add_child(_options_row())
	var off := CheckButton.new()
	off.text = "Use offcuts first"
	off.tooltip_text = "Auto-layout fills leftover glass from your stock before new sheets"
	off.button_pressed = use_offcuts
	off.toggled.connect(set_use_offcuts)
	off.visible = _stock_provided
	_off_btn = off
	ob.add_child(off)
	var rs := HBoxContainer.new()
	var sl := Label.new()
	sl.theme_type_variation = "DimLabel"
	sl.text = "Rotate step (deg)"
	rs.add_child(sl)
	_step_spin = SpinBox.new()
	_step_spin.min_value = 1.0
	_step_spin.max_value = 90.0
	_step_spin.step = 1.0
	_step_spin.tooltip_text = "Degrees per Q / E press or wheel notch while dragging. Shift turns 1 degree."
	rotate_step = _load_rotate_step()
	_step_spin.value = rotate_step
	_step_spin.value_changed.connect(set_rotate_step)
	rs.add_child(_step_spin)
	ob.add_child(rs)
	add_child(_opts_pop)
	_opts_btn.toggled.connect(func(on: bool) -> void:
		if on:
			var r := _opts_btn.get_global_rect()
			_opts_pop.popup(Rect2i(Vector2i(r.position + Vector2(0, r.size.y + 4)), Vector2i(10, 10)))
		else:
			_opts_pop.hide())
	_opts_pop.popup_hide.connect(func() -> void: _opts_btn.set_pressed_no_signal(false))
	var tabs_card := PanelContainer.new()
	tabs_card.theme_type_variation = "Card"
	root.add_child(tabs_card)
	_tab_box = HFlowContainer.new()
	_tab_box.add_theme_constant_override("v_separation", 4)
	tabs_card.add_child(_tab_box)
	_board = Board.new()
	_board.view = self
	_board.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(_board)
	var foot := HBoxContainer.new()
	foot.name = "Foot"
	foot.add_theme_constant_override("separation", 6)
	root.add_child(foot)
	_place_btn = _btn("Place  V", "Drag pieces on and off the sheets, turn them with Q / E or the wheel (V)")
	_place_btn.name = "PlaceTool"
	_place_btn.toggle_mode = true
	_place_btn.button_pressed = true
	_place_btn.pressed.connect(func() -> void: set_tool_mode("place"))
	_place_btn.visible = false
	foot.add_child(_place_btn)
	_break_btn = _btn("Rough cut  B", "Score and snap straight lines across the glass to free a blank around a piece (B)")
	_break_btn.name = "BreakOut"
	_break_btn.toggle_mode = true
	_break_btn.pressed.connect(func() -> void: set_tool_mode("break"))
	_break_btn.visible = false
	foot.add_child(_break_btn)
	_trace_btn = _btn("Trace  T", "Rough cut along a freehand trace instead of a straight line (T). Saves glass; tight bends can make the break run off.")
	_trace_btn.name = "TraceToggle"
	_trace_btn.toggle_mode = true
	_trace_btn.toggled.connect(func(on: bool) -> void: set_rough_style("trace" if on else "line"))
	_trace_btn.visible = false
	foot.add_child(_trace_btn)
	var hint := Label.new()
	hint.name = "Hint"
	_hint = hint
	hint.theme_type_variation = "DimLabel"
	hint.text = "Drag pieces to move  |  Q/E or wheel rotate (Shift = 1°)  |  R turns 180 degrees  |  right-click returns a piece to the tray  |  red = overlap or off the sheet"
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hint.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	foot.add_child(hint)
	_complete_btn = _btn("Complete sheet", "Done with this sheet: the leftover glass goes to your stock with its rough-cut edges")
	_complete_btn.name = "CompleteSheet"
	_complete_btn.pressed.connect(complete_sheet)
	_complete_btn.visible = false
	foot.add_child(_complete_btn)


## Auto-layout options: spacing slider and orientation.
func _options_row() -> Control:
	var row := HFlowContainer.new()  # wraps on narrow windows instead of running off the side
	row.name = "AutoOptions"
	row.add_theme_constant_override("separation", 8)
	var gl := Label.new()
	gl.theme_type_variation = "DimLabel"
	gl.text = "Auto-layout spacing"
	row.add_child(gl)
	_gap_slider = HSlider.new()
	_gap_slider.name = "GapSlider"
	_gap_slider.min_value = 0.0
	_gap_slider.max_value = GAP_MAX
	_gap_slider.step = 0.03125
	_gap_slider.custom_minimum_size = Vector2(120, 0)
	_gap_slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_gap_slider.focus_mode = Control.FOCUS_NONE
	_gap_slider.tooltip_text = "Space left between pieces, on top of the grinding allowance. Left packs tight; right leaves room to score and break."
	_gap_slider.value_changed.connect(set_gap)
	row.add_child(_gap_slider)
	_gap_label = Label.new()
	_gap_label.theme_type_variation = "DimLabel"
	_gap_label.custom_minimum_size = Vector2(56, 0)
	row.add_child(_gap_label)
	_orient_opt = OptionButton.new()
	_orient_opt.name = "OrientOption"
	_orient_opt.theme_type_variation = "SmallButton"
	_orient_opt.focus_mode = Control.FOCUS_NONE
	for o in ORIENTS:
		_orient_opt.add_item(ORIENT_NAMES[o])
	_orient_opt.tooltip_text = "How auto-place may turn pieces. Clear smooth glass has no grain, so it can turn any way."
	_orient_opt.item_selected.connect(func(i: int) -> void: set_orient(ORIENTS[i]))
	row.add_child(_orient_opt)
	_repack_timer = Timer.new()
	_repack_timer.one_shot = true
	_repack_timer.timeout.connect(func() -> void:
		if auto_place:
			auto_layout())
	row.add_child(_repack_timer)
	_sync_options()
	return row


## Current turn of piece `i` in degrees [0, 360).
func rot_of(i: int) -> float:
	return SheetLayout.rot_of(_rot.get(i, 0.0))


## Degrees for one Q / E press or wheel notch.
func step_for(fine: bool) -> float:
	return ROTATE_FINE_DEG if fine else rotate_step


## -1 for Q (counter-clockwise), +1 for E (clockwise), 0 for any other key or with Ctrl / Alt / Meta.
static func turn_dir(ev: InputEventKey) -> int:
	if ev.ctrl_pressed or ev.alt_pressed or ev.meta_pressed:
		return 0
	match ev.keycode:
		KEY_Q: return -1
		KEY_E: return 1
	return 0


func set_rotate_step(deg: float, save := true) -> void:
	rotate_step = clampf(roundf(deg), 1.0, 90.0)
	if _step_spin != null and _step_spin.value != rotate_step:
		_step_spin.set_value_no_signal(rotate_step)
	if save:
		var cf := ConfigFile.new()
		cf.load("user://settings.cfg")
		cf.set_value("ui", ROTATE_STEP_KEY, str(rotate_step))
		cf.save("user://settings.cfg")


static func _load_rotate_step() -> float:
	var cf := ConfigFile.new()
	if cf.load("user://settings.cfg") != OK:
		return ROTATE_STEP_DEG
	var v := float(str(cf.get_value("ui", ROTATE_STEP_KEY, ROTATE_STEP_DEG)))
	return clampf(v, 1.0, 90.0) if v > 0.0 else ROTATE_STEP_DEG


func _btn(text: String, tip := "") -> Button:
	var b := Button.new()
	b.text = text
	b.tooltip_text = tip
	b.theme_type_variation = "SmallButton"
	return b


func _swatch(c: Color) -> ImageTexture:
	var img := Image.create(16, 16, false, Image.FORMAT_RGBA8)
	img.fill(ink())
	img.fill_rect(Rect2i(2, 2, 12, 12), c)
	return ImageTexture.create_from_image(img)


func _rebuild_tabs() -> void:
	for c in _tab_box.get_children():
		_tab_box.remove_child(c)  # gone this frame: no doubled tabs while the old ones wait to free
		c.queue_free()
	_tabs.clear()
	var st := stats()
	var total_cost := 0.0
	var total_sheets := 0
	for g in _by_glass:
		var s: Dictionary = st.get(g, {"sheets": 0, "waste_pct": 0.0, "cost": 0.0})
		total_cost += s.cost
		total_sheets += s.sheets
		var b := Button.new()
		b.theme_type_variation = "SmallButton"
		b.toggle_mode = true
		b.button_pressed = g == gid
		b.icon = _swatch(glass_color(g))
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		var left: int = _by_glass[g].size()
		b.text = "%s\n%d sheet%s · %d%% waste · $%.2f" % [glass_name(g), s.sheets, "" if s.sheets == 1 else "s", roundi(s.waste_pct), s.cost]
		b.pressed.connect(_select.bind(g))
		_tab_box.add_child(b)
		_tabs[g] = b
	if _by_glass.is_empty():
		var l := Label.new()
		l.theme_type_variation = "DimLabel"
		l.text = "No glass assigned yet."
		_tab_box.add_child(l)
	var used := 0.0
	var area := 0.0
	for g in st:
		used += float(st[g].get("used_area", 0.0))
		area += float(st[g].get("sheet_area", 0.0))
	_info.text = ("%d sheet%s · about $%.2f%s" % [total_sheets, "" if total_sheets == 1 else "s", total_cost,
		(" · %d%% waste" % roundi(100.0 * (1.0 - used / area))) if area > 0.0 else ""]) if not _by_glass.is_empty() else ""
	_sheet_label.text = "%d / %d" % [sheet_i + 1, maxi(1, sheets().size())]
	if _state.has(gid):
		_size_opt.select(maxi(0, SheetLayout.SHEET_SIZES.find(_state[gid].size)))


func _select(g: String) -> void:
	gid = g
	sheet_i = 0
	_ensure_sheet()
	_rebuild_tabs()
	_board.refresh_bad()


func _go(d: int) -> void:
	sheet_i = clampi(sheet_i + d, 0, maxi(0, sheets().size() - 1))
	_rebuild_tabs()
	_sync_bench_ui()
	_board.refresh_bad()


func _add_sheet() -> void:
	if not _state.has(gid):
		return
	_state[gid].sheets.append(_empty_sheet(_state[gid].size))
	sheet_i = _state[gid].sheets.size() - 1
	_after_change()


func _on_size(idx: int) -> void:
	if not _state.has(gid):
		return
	_state[gid].size = SheetLayout.SHEET_SIZES[idx]
	var res := SheetLayout.auto_layout({gid: _by_glass[gid]}, _state[gid].size, _turns_map([gid]), margin(), _stock_map(), gap)
	_state[gid].sheets = res[gid]
	sheet_i = 0
	_after_change()


func _unhandled_key_input(ev: InputEvent) -> void:
	if not is_visible_in_tree() or not ev is InputEventKey or not ev.pressed:
		return
	if ev.keycode == KEY_B and bench_mode and not ev.ctrl_pressed:
		set_tool_mode("place" if tool_mode == "break" else "break")
		get_viewport().set_input_as_handled()
	elif ev.keycode == KEY_T and bench_mode and not ev.ctrl_pressed:
		set_rough_style("line" if rough_style == "trace" else "trace")
		get_viewport().set_input_as_handled()
	elif ev.keycode == KEY_V and bench_mode and not ev.ctrl_pressed:
		set_tool_mode("place")
		get_viewport().set_input_as_handled()
	elif ev.keycode in [KEY_ENTER, KEY_KP_ENTER] and bench_mode:
		var i := next_ready()
		if i >= 0:
			cut_requested.emit(i)
		else:
			flash("No piece is ready yet. Rough cut a blank around one first (B).")
			Sfx.play("error")
		get_viewport().set_input_as_handled()
	elif ev.keycode == KEY_BRACKETLEFT or ev.keycode == KEY_BRACKETRIGHT:
		_go(-1 if ev.keycode == KEY_BRACKETLEFT else 1)
		get_viewport().set_input_as_handled()
	elif ev.keycode == KEY_R and not ev.ctrl_pressed:
		_board.rotate_at_cursor()
		get_viewport().set_input_as_handled()
	elif turn_dir(ev) != 0:  # not dragging (the board's _input takes Q / E mid-drag): turn the hovered piece
		_board.rotate_by(turn_dir(ev) * step_for(ev.shift_pressed), _board.mouse_px if _board.mouse_px.x >= 0.0 else _board.get_local_mouse_position())
		get_viewport().set_input_as_handled()
	elif ev.keycode == KEY_ESCAPE:
		close_requested.emit()
		get_viewport().set_input_as_handled()
