class_name EdgeRun
extends Control
## Artisan bench minigame shared by Grind, Foil and Solder: EDGE RUN.
##
## The piece's edge is a track. Hold SPACE / LMB to work along it at your own pace: nothing moves
## unless you hold, and there is no clock. A balance band drifts as you go (more on curves and
## tight corners); steer it back with A / D (or the arrow keys, or the mouse wheel). Distance
## worked inside the sweet zone is scored. Each corner is a beat: the run pauses on the marker, a
## pulse ring shrinks over it on a loop, and you press E (or click) as the ring closes. The ring
## loops until you press, so the game waits for you.
## Drifting out of the zone for SLIP_LEN inches is a slip (small score loss); a big slip in Grind
## leaves a notch in the glass.
##
## Skins (mode): "grind" = bit under the glass, band = push pressure, bad = notch;
## "foil" = copper tape, band = tape centring, beats = crimps; "solder" = iron and silver bead,
## band = heat, beats = tack joints, bad = flat or blobby bead.
##
## Mount: instance res://scenes/game/edge_run.tscn, set autostart_demo = false, add it, then call
## start(piece_poly_inches, glass_info, mode). Listen to finished / dismissed / cancelled.
## Game logic runs through public methods (set_advance, set_steer, nudge, beat_press, step) so
## tests can drive it without a window.

signal finished(result: Dictionary)
signal cancelled
signal dismissed(result: Dictionary)
signal sfx(name: String)  ## audio stub: "beat_perfect", "beat_good", "beat_miss", "slip", "notch", "done"

enum Phase { IDLE, RUN, BEAT, RESULT }

const SKINS := {
	"grind": {"tag": "GRIND", "title": "Grind the edge", "band": "PRESSURE", "lo": "LIGHT", "hi": "HARD",
		"beat": "CORNER", "beat_hint": "ease the corner round", "drift": 1.0, "zone": 0.30,
		"slip": "Over-ground!", "big": "Notch!", "tool": "bit", "color": Color("e8f3f8")},
	"foil": {"tag": "FOIL", "title": "Wrap the edge", "band": "CENTRING", "lo": "LEFT", "hi": "RIGHT",
		"beat": "CRIMP", "beat_hint": "crimp the tape round the corner", "drift": 0.85, "zone": 0.32,
		"slip": "Tape wandered!", "big": "Wrinkle!", "tool": "tape", "color": Color("d9823b")},
	"solder": {"tag": "SOLDER", "title": "Run the bead", "band": "HEAT", "lo": "COLD", "hi": "HOT",
		"beat": "TACK", "beat_hint": "tack the joint", "drift": 1.15, "zone": 0.28,
		"slip": "Bead went flat!", "big": "Blob!", "tool": "iron", "color": Color("cfd6e0")},
}
## Defaults below; the live values of the edge.* keys come from Tuning (debug menu, Ctrl+Shift+D) via tv().
const CORNER_DEG := 25.0      ## a turn sharper than this is a corner beat
const SLIP_LEN := 0.6         ## inches worked outside the zone = one slip
const BIG_SLIP := 0.85        ## |balance| reached during a slip = big slip (notch / blob / wrinkle)
const SUBSTEP := 0.02         ## inches per simulation substep
const SAMPLE_DS := 0.05       ## trail sample spacing, inches
const CURV_WINDOW := 0.6      ## curvature is averaged over this much edge, inches
const CURV_CAP := 3.0         ## rad / inch
const DRIFT_BASE := 0.22      ## balance drift per inch on a straight (wobble amplitude)
const DRIFT_CURVE := 0.4      ## extra drift per inch per rad/inch of curvature
const STEER_RATE := 1.7       ## balance per second while A / D is held
const WHEEL_NUDGE := 0.09     ## balance per wheel notch
const BEAT_PERIOD := 1.5      ## seconds for the ring to close (it loops; no penalty for waiting)
const BEAT_WINDOW := 0.25     ## ring-phase error that scores zero
const BEAT_PERFECT := 0.03    ## ring-phase error that still scores full marks
const SPEED_MIN := 1.4        ## inches / second while held (long pieces go a little faster)
const SLIP_COST := 2.0
const NOTCH_COST := 3.0
const HUD_W := 340.0
const TOP := 72.0
const BOTTOM := 60.0

const FONT := preload("res://assets/fonts/SpaceGrotesk.ttf")
const INK := Color("0e1117")
const BENCH := Color("23262d")
const PANEL := Color("2b3242")
const PANEL_DARK := Color("1f2430")
const BUTTON := Color("3a4357")
const ACCENT := Color("f2b84b")
const TEXT := Color("eef1f6")
const DIM := Color("a9b3c4")
const GREEN := Color("30a46c")
const RED := Color("e5484d")
const ORANGE := Color("f07c2b")
const BLUE := Color("3e8ed0")
const PAPER := Color("fbfaf6")
const MAT := Color("1d3b36")
const MARKER := Color("d6334a")
const COPPER := Color("d9823b")
const SILVER := Color("cfd6e0")

@export var autostart_demo := true
@export var rng_seed := 0  ## 0 = random wobble phase; set for reproducible drift

var phase: Phase = Phase.IDLE
var mode := "grind"
var skin: Dictionary = SKINS["grind"]
var piece := PackedVector2Array()
var glass: Dictionary = {}
var cum := PackedFloat32Array()   ## arc length at each vertex (closed, size n + 1)
var turns := PackedFloat32Array() ## signed turn at each vertex, radians
var length := 0.0
var corners: Array = []           ## [{index, s, turn_deg}] sorted by s
var speed := SPEED_MIN

var progress := 0.0               ## inches along the edge
var balance := 0.0                ## -1 (lo) .. +1 (hi), 0 = centre
var zone := 0.3
var advance_held := false
var steer := 0.0                  ## -1 .. 1 from A / D
var beat_i := 0                   ## next corner to hit
var beats: Array = []             ## accuracy 0..1 per corner hit
var ring_t := 0.0
var ring_looped := false
var dist_total := 0.0
var dist_in := 0.0
var slips := 0
var notches := 0
var marks: Array = []             ## [{s, kind: "slip" | "big"}]
var samples: Array = []           ## [{s, st: 0 ok, 1 off, 2 big}]
var result: Dictionary = {}

var _wobble_phase := 0.0
var _out_run := 0.0
var _excursion_big := false
var _excursion_slipped := false
var _next_sample := 0.0
var _time := 0.0
var _spin := 0.0
var _msg := ""
var _msg_color := TEXT
var _msg_t := 0.0
var _result_t := 0.0
var _buttons: Array = []
var _mouse := Vector2(-100, -100)
var _board := Rect2()
var _hud := Rect2()
var _org := Vector2.ZERO
var _sc := 100.0
var _view := Rect2()
var _lmb_advance := false


# --- pure helpers (static, testable) -------------------------------------------------------------

## Arc length at every vertex of a closed polygon; the last entry is the perimeter.
static func closed_lengths(poly: PackedVector2Array) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	var s := 0.0
	out.append(0.0)
	for i in poly.size():
		s += poly[i].distance_to(poly[(i + 1) % poly.size()])
		out.append(s)
	return out


static func perimeter(poly: PackedVector2Array) -> float:
	var c := closed_lengths(poly)
	return c[c.size() - 1] if c.size() > 0 else 0.0


static func _seg_at(cl: PackedFloat32Array, s: float) -> int:
	var n := cl.size() - 1
	var lo := 0
	var hi := n - 1
	while lo < hi:
		var mid := (lo + hi + 1) / 2
		if cl[mid] <= s:
			lo = mid
		else:
			hi = mid - 1
	return lo


## Point at arc length s on a closed polygon (s wraps).
static func point_at_s(poly: PackedVector2Array, cl: PackedFloat32Array, s: float) -> Vector2:
	if poly.is_empty():
		return Vector2.ZERO
	var total := cl[cl.size() - 1]
	if total <= 0.0:
		return poly[0]
	s = fposmod(s, total)
	var i := _seg_at(cl, s)
	var a := poly[i]
	var b := poly[(i + 1) % poly.size()]
	var seg := cl[i + 1] - cl[i]
	return a if seg <= 1e-9 else a.lerp(b, (s - cl[i]) / seg)


static func tangent_at_s(poly: PackedVector2Array, cl: PackedFloat32Array, s: float) -> Vector2:
	if poly.size() < 2:
		return Vector2.RIGHT
	var total := cl[cl.size() - 1]
	var i := _seg_at(cl, fposmod(s, total))
	return (poly[(i + 1) % poly.size()] - poly[i]).normalized()


## Evenly spaced points along a closed polygon (arc-length sampling).
static func sample_track(poly: PackedVector2Array, ds: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	var cl := closed_lengths(poly)
	var total := cl[cl.size() - 1]
	if total <= 0.0 or ds <= 0.0:
		return out
	var n := maxi(1, int(ceil(total / ds)))
	for k in n:
		out.append(point_at_s(poly, cl, total * k / n))
	return out


## Signed turn (radians) at each vertex of a closed polygon.
static func signed_turns(poly: PackedVector2Array) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	var n := poly.size()
	for i in n:
		var d1 := (poly[i] - poly[(i - 1 + n) % n]).normalized()
		var d2 := (poly[(i + 1) % n] - poly[i]).normalized()
		out.append(d1.angle_to(d2))
	return out


## Live value of a tunable from the debug tuning menu (key "edge.<name>"); the constant is the default.
static func tv(name: String, dflt: float) -> float:
	return Tuning.get_f("edge." + name, dflt)


## Corner beats: vertices turning sharper than deg. Sorted by arc length; vertex 0 (the start)
## is placed at the end of the lap so the run never opens on a beat.
static func find_corners(poly: PackedVector2Array, deg := CORNER_DEG) -> Array:
	var out: Array = []
	var cl := closed_lengths(poly)
	var tr := signed_turns(poly)
	var total := cl[cl.size() - 1]
	for i in poly.size():
		var td := absf(rad_to_deg(tr[i]))
		if td > deg:
			out.append({"index": i, "s": total if i == 0 else cl[i], "turn_deg": td})
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a.s) < float(b.s))
	return out


## Signed curvature (rad / inch) around arc length s: the turns within window, over window.
static func curvature_at(poly: PackedVector2Array, cl: PackedFloat32Array, tr: PackedFloat32Array, s: float, window := CURV_WINDOW) -> float:
	var total := cl[cl.size() - 1]
	if total <= 0.0 or window <= 0.0:
		return 0.0
	var half := window * 0.5
	var sum := 0.0
	for i in poly.size():
		var d := absf(fposmod(cl[i] - s + total * 0.5, total) - total * 0.5)
		if d <= half:
			sum += tr[i]
	return clampf(sum / window, -CURV_CAP, CURV_CAP)


## Balance drift per inch for a curvature: gentle on straights, stronger on curves and corners.
static func drift_rate(curv: float, mult := 1.0) -> float:
	return (tv("drift_base", DRIFT_BASE) + tv("drift_curve", DRIFT_CURVE) * minf(absf(curv), CURV_CAP)) * mult


## Beat accuracy from the ring phase t (0 = ring wide, 1 = ring on the marker). After the ring
## has looped once, a slightly late press (just past the close) also counts.
static func beat_accuracy(t: float, looped := false, window := -1.0) -> float:
	if window < 0.0:
		window = tv("beat_window", BEAT_WINDOW)
	var perfect := tv("beat_perfect", BEAT_PERFECT)
	var err := absf(1.0 - t)
	if looped:
		err = minf(err, absf(t))
	return clampf(1.0 - maxf(0.0, err - perfect) / maxf(window - perfect, 1e-6), 0.0, 1.0)


## Score 0..100: 70% band time (100% if there are no beats), 30% beat accuracy, minus modest
## per-slip and per-notch costs. Grades use the cut minigame thresholds.
static func compute_score(band_pct: float, beat_acc: float, n_beats: int, n_slips: int, n_notches: int) -> Dictionary:
	var band := clampf(band_pct / 100.0, 0.0, 1.0)
	var base := 100.0 * band if n_beats <= 0 else 70.0 * band + 30.0 * clampf(beat_acc, 0.0, 1.0)
	var total := clampf(base - tv("slip_cost", SLIP_COST) * n_slips - tv("notch_cost", NOTCH_COST) * n_notches, 0.0, 100.0)
	total = snappedf(total, 0.1)
	return {"score": total, "grade": ScoreLine.grade_for(total)}


## Accolade metrics from every Edge Run result: {mode: {piece index: result}}.
static func summary(results: Dictionary) -> Dictionary:
	var n := 0
	var sum := 0.0
	var sl := 0
	var no := 0
	for m in results:
		var per: Dictionary = results[m]
		for k in per:
			var r: Dictionary = per[k]
			n += 1
			sum += float(r.get("score", 0.0))
			sl += int(r.get("slips", 0))
			no += int(r.get("notches", 0))
	return {"edge_runs": n, "edge_avg_score": sum / n if n > 0 else 0.0, "edge_slips": sl, "edge_notches": no}


# --- demo ----------------------------------------------------------------------------------------

## A kite-ish piece with one curved side and four sharp corners (inches, Y down).
static func demo_piece() -> PackedVector2Array:
	var pts := PackedVector2Array([Vector2(1.0, 1.0), Vector2(5.0, 1.4)])
	var c := Vector2(4.4, 3.6)
	for i in range(1, 12):
		var a := lerpf(-1.2, 1.0, float(i) / 11.0)
		pts.append(c + Vector2(cos(a), sin(a)) * 2.0)
	pts.append(Vector2(1.6, 4.6))
	return pts


static func demo_glass() -> Dictionary:
	return {"name": "Amber Cathedral", "color": Color("e0a33a"), "piece_label": "3"}


func _ready() -> void:
	focus_mode = Control.FOCUS_ALL
	mouse_filter = Control.MOUSE_FILTER_STOP
	if autostart_demo and phase == Phase.IDLE:
		start(demo_piece(), demo_glass(), "grind")


# --- public API ----------------------------------------------------------------------------------

func start(piece_poly: PackedVector2Array, glass_info: Dictionary = {}, run_mode := "grind") -> void:
	piece = ScoreLine.clean_polygon(piece_poly)
	glass = {"name": "Clear Cathedral", "color": Color("a9cbe0"), "piece_label": ""}
	glass.merge(glass_info, true)
	mode = run_mode if SKINS.has(run_mode) else "grind"
	skin = SKINS[mode]
	zone = float(skin["zone"])
	cum = closed_lengths(piece)
	turns = signed_turns(piece)
	length = cum[cum.size() - 1]
	corners = find_corners(piece)
	speed = maxf(tv("speed_min", SPEED_MIN), length / 12.0)
	var rng := RandomNumberGenerator.new()
	if rng_seed != 0:
		rng.seed = rng_seed
	else:
		rng.randomize()
	_wobble_phase = rng.randf() * TAU
	restart()


## Same piece, fresh run.
func restart() -> void:
	progress = 0.0
	balance = 0.0
	advance_held = false
	_lmb_advance = false
	steer = 0.0
	beat_i = 0
	beats.clear()
	ring_t = 0.0
	ring_looped = false
	dist_total = 0.0
	dist_in = 0.0
	slips = 0
	notches = 0
	marks.clear()
	samples.clear()
	result = {}
	_out_run = 0.0
	_excursion_big = false
	_excursion_slipped = false
	_next_sample = 0.0
	_msg_t = 0.0
	phase = Phase.RUN if length > 0.0 else Phase.IDLE
	var b := _bounds(piece)
	_view = b.grow(0.9)
	_layout()
	queue_redraw()


func set_advance(on: bool) -> void:
	advance_held = on


func set_steer(v: float) -> void:
	steer = clampf(v, -1.0, 1.0)


## One wheel notch (or any instant correction): +right / hi, -left / lo.
func nudge(amount: float) -> void:
	if phase == Phase.RUN or phase == Phase.BEAT:
		balance = clampf(balance + amount, -1.0, 1.0)


func in_zone() -> bool:
	return absf(balance) <= zone


func band_pct() -> float:
	return 100.0 * dist_in / dist_total if dist_total > 0.0 else 100.0


func beat_accuracy_mean() -> float:
	if beats.is_empty():
		return 1.0 if corners.is_empty() else 0.0
	var s := 0.0
	for a in beats:
		s += float(a)
	return s / beats.size()


func current_corner() -> Dictionary:
	return corners[beat_i] if beat_i < corners.size() else {}


## Press the beat key. Returns the accuracy, or -1 when no beat is waiting.
func beat_press() -> float:
	if phase != Phase.BEAT:
		return -1.0
	var acc := beat_accuracy(ring_t, ring_looped)
	beats.append(acc)
	beat_i += 1
	if acc >= 0.85:
		_flash("Perfect %s!" % String(skin["beat"]).to_lower(), ACCENT)
		sfx.emit("beat_perfect")
	elif acc >= 0.5:
		_flash("Good", GREEN.lightened(0.3))
		sfx.emit("beat_good")
	elif acc > 0.0:
		_flash("Okay", BLUE.lightened(0.3))
		sfx.emit("beat_good")
	else:
		_flash("Missed the beat", DIM)
		sfx.emit("beat_miss")
	phase = Phase.RUN
	ring_t = 0.0
	ring_looped = false
	_check_finish()
	queue_redraw()
	return acc


func step(dt: float) -> void:
	_time += dt
	_msg_t = maxf(0.0, _msg_t - dt)
	if phase == Phase.RESULT:
		_result_t += dt
		return
	_result_t = 0.0
	if phase == Phase.RUN or phase == Phase.BEAT:
		balance = clampf(balance + steer * tv("steer_rate", STEER_RATE) * dt, -1.0, 1.0)
	if phase == Phase.BEAT:
		ring_t += dt / maxf(tv("beat_period", BEAT_PERIOD), 0.05)
		if ring_t >= 1.0:
			ring_t = fmod(ring_t, 1.0)
			ring_looped = true
		return
	if phase != Phase.RUN or not advance_held:
		return
	speed = maxf(tv("speed_min", SPEED_MIN), length / 12.0)  # live: the debug tuning menu
	var left := speed * dt
	_spin += left * 9.0
	while left > 1e-6 and phase == Phase.RUN:
		var ds := minf(SUBSTEP, left)
		var c := current_corner()
		var stop_at := float(c["s"]) if not c.is_empty() else length
		if progress + ds >= stop_at:
			ds = maxf(0.0, stop_at - progress)
		_advance(ds)
		left -= maxf(ds, 1e-6)
		if progress >= stop_at - 1e-6:
			progress = stop_at
			if not c.is_empty():
				phase = Phase.BEAT
				ring_t = 0.0
				ring_looped = false
				_lmb_advance = false  # the beat wants a fresh press
			else:
				_check_finish()
			break


func _advance(ds: float) -> void:
	if ds <= 0.0:
		return
	var mid := progress + ds * 0.5
	var curv := curvature_at(piece, cum, turns, mid)
	var mult := float(skin["drift"])
	var drift := (tv("drift_base", DRIFT_BASE) * sin(mid * 1.3 + _wobble_phase) + tv("drift_curve", DRIFT_CURVE) * curv) * mult
	balance = clampf(balance + drift * ds, -1.0, 1.0)
	progress += ds
	dist_total += ds
	var st := 0
	if in_zone():
		dist_in += ds
		_out_run = 0.0
		_excursion_big = false
		_excursion_slipped = false
	else:
		st = 1
		_out_run += ds
		var slip_len := maxf(tv("slip_len", SLIP_LEN), 0.01)
		if _out_run >= slip_len:
			_out_run -= slip_len
			slips += 1
			_excursion_slipped = true
			marks.append({"s": progress, "kind": "slip"})
			_flash(String(skin["slip"]), ORANGE)
			sfx.emit("slip")
		if absf(balance) >= tv("big_slip", BIG_SLIP):
			st = 2
			if not _excursion_big and _excursion_slipped:  # a big slip needs a slip first
				_excursion_big = true
				marks.append({"s": progress, "kind": "big"})
				if mode == "grind":
					notches += 1
					sfx.emit("notch")
				_flash(String(skin["big"]), RED.lightened(0.2))
	if progress >= _next_sample:
		samples.append({"s": progress, "st": st})
		_next_sample = progress + SAMPLE_DS


func _check_finish() -> void:
	if phase == Phase.RUN and progress >= length - 1e-6 and beat_i >= corners.size():
		_finish()


func _finish() -> void:
	advance_held = false
	_lmb_advance = false
	var bp := band_pct()
	var ba := beat_accuracy_mean()
	var sc := compute_score(bp, ba, corners.size(), slips, notches)
	result = {
		"mode": mode, "band_pct": snappedf(bp, 0.1), "beat_accuracy": snappedf(ba, 0.001),
		"beats": beats.size(), "slips": slips, "notches": notches,
		"score": float(sc["score"]), "total": float(sc["score"]), "grade": String(sc["grade"]),
		"perfect": slips == 0 and notches == 0 and bp >= 99.0 and ba >= 0.9,
		"length": snappedf(length, 0.01), "piece_label": String(glass.get("piece_label", "")),
	}
	phase = Phase.RESULT
	_result_t = 0.0
	sfx.emit("done")
	finished.emit(result)
	queue_redraw()


func _process(delta: float) -> void:
	if phase == Phase.IDLE:
		return
	step(delta)
	queue_redraw()


# --- input ---------------------------------------------------------------------------------------

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		_mouse = (event as InputEventMouseMotion).position
	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		_mouse = mb.position
		match mb.button_index:
			MOUSE_BUTTON_LEFT:
				if mb.pressed:
					for b in _buttons:
						if (b["rect"] as Rect2).has_point(mb.position):
							_on_button(String(b["id"]))
							accept_event()
							return
					if phase == Phase.BEAT:
						beat_press()
					elif phase == Phase.RUN:
						_lmb_advance = true
						set_advance(true)
				else:
					if _lmb_advance:
						_lmb_advance = false
						set_advance(Input.is_key_pressed(KEY_SPACE))
			MOUSE_BUTTON_WHEEL_UP:
				if mb.pressed:
					nudge(tv("wheel_nudge", WHEEL_NUDGE))
			MOUSE_BUTTON_WHEEL_DOWN:
				if mb.pressed:
					nudge(-tv("wheel_nudge", WHEEL_NUDGE))
	accept_event()


func _unhandled_input(event: InputEvent) -> void:
	if phase == Phase.IDLE or not is_visible_in_tree() or not (event is InputEventKey):
		return
	if handle_key(event as InputEventKey):
		get_viewport().set_input_as_handled()


## Keyboard controls; returns true when the key belongs to the minigame.
func handle_key(k: InputEventKey) -> bool:
	if k.echo:
		return true
	match k.keycode:
		KEY_SPACE:
			set_advance(k.pressed or _lmb_advance)
		KEY_A, KEY_LEFT, KEY_D, KEY_RIGHT:
			var l := Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT)
			var r := Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT)
			# Input may lag the event (and tests feed events directly): trust the event for its key.
			if k.keycode == KEY_A or k.keycode == KEY_LEFT:
				l = k.pressed
			else:
				r = k.pressed
			set_steer((1.0 if r else 0.0) - (1.0 if l else 0.0))
		KEY_E:
			if k.pressed:
				beat_press()
		KEY_R:
			if k.pressed and phase == Phase.RESULT:
				restart()
		KEY_ENTER, KEY_KP_ENTER:
			if k.pressed and phase == Phase.RESULT:
				_on_button("done")
		KEY_ESCAPE:
			if k.pressed:
				cancelled.emit()
		_:
			return false
	return true


func _on_button(id: String) -> void:
	match id:
		"again":
			restart()
		"done":
			dismissed.emit(result)
			if autostart_demo:
				restart()


func _flash(text: String, color: Color) -> void:
	_msg = text
	_msg_color = color
	_msg_t = 1.4


# --- layout --------------------------------------------------------------------------------------

static func _bounds(poly: PackedVector2Array) -> Rect2:
	if poly.is_empty():
		return Rect2(0, 0, 1, 1)
	var r := Rect2(poly[0], Vector2.ZERO)
	for p in poly:
		r = r.expand(p)
	return r


static func _centroid(poly: PackedVector2Array) -> Vector2:
	var c := Vector2.ZERO
	for p in poly:
		c += p
	return c / maxf(1.0, poly.size())


func _layout() -> void:
	var w := size.x if size.x > 10.0 else 1440.0
	var h := size.y if size.y > 10.0 else 900.0
	_board = Rect2(20, TOP, w - HUD_W - 60, h - TOP - BOTTOM)
	_hud = Rect2(w - HUD_W - 20, TOP, HUD_W, h - TOP - BOTTOM)
	if _view.has_area():
		_sc = minf(_board.size.x / _view.size.x, _board.size.y / _view.size.y) * 0.9
		_org = _board.get_center() - _view.get_center() * _sc


func to_px(p: Vector2) -> Vector2:
	return _org + p * _sc


func _px_poly(poly: PackedVector2Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for p in poly:
		out.append(to_px(p))
	return out


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		_layout()


func _pt(s: float) -> Vector2:
	return point_at_s(piece, cum, s)


## Pixel polyline of the edge between arc lengths s0 and s1 (s1 may pass the lap end).
func _track_px(s0: float, s1: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	if s1 <= s0:
		return out
	out.append(to_px(_pt(s0)))
	for i in range(1, piece.size() + 1):
		var vs := cum[i] if i < cum.size() else length
		if vs > s0 and vs < s1:
			out.append(to_px(piece[i % piece.size()]))
	out.append(to_px(_pt(minf(s1, length - 1e-5))))
	return out


func _inward(s: float) -> Vector2:
	var t := tangent_at_s(piece, cum, s)
	var n := t.orthogonal()
	if n.dot(_centroid(piece) - _pt(s)) < 0.0:
		n = -n
	return n


# --- drawing -------------------------------------------------------------------------------------

func _txt(pos: Vector2, s: String, fs: int, col: Color, align := HORIZONTAL_ALIGNMENT_LEFT, width := -1.0, outline := 0) -> void:
	if outline > 0:
		draw_string_outline(FONT, pos, s, align, width, fs, outline, INK)
	draw_string(FONT, pos, s, align, width, fs, col)


func _box(r: Rect2, fill: Color, border := INK, bw := 3.0, shadow := 5.0) -> void:
	if shadow > 0.0:
		draw_rect(Rect2(r.position + Vector2(shadow, shadow), r.size), Color(0, 0, 0, 0.45))
	draw_rect(r, fill)
	draw_rect(r, border, false, bw)


func _btn(id: String, r: Rect2, label: String, key: String, fill: Color, text_col := INK) -> void:
	var hover := r.has_point(_mouse)
	var rr := r
	if hover:
		rr.position -= Vector2(1, 1)
	_box(rr, fill.lightened(0.12) if hover else fill, INK, 3.0, 2.0 if hover else 5.0)
	var tx := rr.position.x + 14
	if key != "":
		var kr := Rect2(rr.position + Vector2(10, rr.size.y * 0.5 - 13), Vector2(26, 26))
		draw_rect(kr, Color(INK, 0.85))
		_txt(kr.position + Vector2(0, 19), key, 15, fill.lightened(0.3), HORIZONTAL_ALIGNMENT_CENTER, 26)
		tx = kr.end.x + 10
	_txt(Vector2(tx, rr.position.y + rr.size.y * 0.5 + 7), label, 18, text_col)
	_buttons.append({"id": id, "rect": r})


func _chunky(pts: PackedVector2Array, col: Color, w: float, closed := false) -> void:
	if pts.size() < 2:
		return
	var p := pts
	if closed:
		p = pts.duplicate()
		p.append(pts[0])
	draw_polyline(p, col, w, false)
	for q in p:
		draw_circle(q, w * 0.5, col)


func _draw() -> void:
	_layout()
	_buttons.clear()
	draw_rect(Rect2(Vector2.ZERO, size), BENCH)
	if phase == Phase.IDLE:
		return
	_draw_mat()
	_draw_piece()
	_draw_track()
	_draw_corners()
	if phase != Phase.RESULT:
		_draw_tool()
	_draw_title()
	_draw_hud()
	_draw_hint()
	if phase == Phase.BEAT:
		_draw_beat_banner()
	if phase == Phase.RESULT:
		_draw_grade_stamp()
	_draw_flash()


func _draw_mat() -> void:
	_box(_board, MAT, INK, 3.0, 0.0)
	var stp := _sc * 0.5
	if stp < 6.0:
		return
	var x := _org.x + ceilf((_board.position.x - _org.x) / stp) * stp
	while x < _board.end.x:
		draw_line(Vector2(x, _board.position.y + 2), Vector2(x, _board.end.y - 2), Color(1, 1, 1, 0.07), 1.0)
		x += stp
	var y := _org.y + ceilf((_board.position.y - _org.y) / stp) * stp
	while y < _board.end.y:
		draw_line(Vector2(_board.position.x + 2, y), Vector2(_board.end.x - 2, y), Color(1, 1, 1, 0.07), 1.0)
		y += stp


func _draw_piece() -> void:
	var ppx := _px_poly(piece)
	if ppx.size() < 3:
		return
	var gcol: Color = glass["color"]
	var sh := ppx.duplicate()
	for i in sh.size():
		sh[i] += Vector2(10, 12)
	draw_colored_polygon(sh, Color(0, 0, 0, 0.45))
	draw_colored_polygon(ppx, PAPER)
	draw_colored_polygon(ppx, Color(gcol, 0.8))
	# cel sheen band across the piece
	var bb := _bounds(ppx)
	var band := PackedVector2Array([bb.position + Vector2(bb.size.x * 0.2, 0), bb.position + Vector2(bb.size.x * 0.38, 0),
		bb.position + Vector2(bb.size.x * 0.14, bb.size.y), bb.position + Vector2(-bb.size.x * 0.04, bb.size.y)])
	for part in Geometry2D.intersect_polygons(band, ppx):
		draw_colored_polygon(part, Color(1, 1, 1, 0.14))
	if mode == "solder":
		# the panel's neighbouring pieces sit right against this seam
		draw_polyline(_closed(ppx), Color(INK, 0.35), 26.0)
	_chunky(ppx, INK, 5.0, true)
	if String(glass.get("piece_label", "")) != "":
		_txt(to_px(_centroid(piece)) + Vector2(-40, 14), String(glass["piece_label"]), int(clampf(0.5 * _sc, 14, 60)), Color(INK, 0.45), HORIZONTAL_ALIGNMENT_CENTER, 80)


func _closed(p: PackedVector2Array) -> PackedVector2Array:
	var q := p.duplicate()
	if q.size() > 0:
		q.append(q[0])
	return q


func _draw_track() -> void:
	# untouched edge: dashed guide
	var rest := _track_px(progress, length)
	if rest.size() >= 2:
		var dashed := Color(1, 1, 1, 0.55) if mode != "foil" else Color(COPPER.lightened(0.4), 0.6)
		for i in rest.size() - 1:
			draw_dashed_line(rest[i], rest[i + 1], dashed, 3.0, 10.0)
	# worked edge, in runs of the same state
	if samples.is_empty():
		return
	var run_start := 0.0
	var run_st := int(samples[0]["st"])
	for i in range(1, samples.size() + 1):
		var st := int(samples[i]["st"]) if i < samples.size() else -1
		var s_end := float(samples[i]["s"]) if i < samples.size() else progress
		if st != run_st or i == samples.size():
			_draw_worked(_track_px(run_start, s_end), run_st)
			run_start = s_end
			run_st = st
	for mk in marks:
		if String(mk["kind"]) == "big":
			_draw_big_mark(float(mk["s"]))


func _draw_worked(pts: PackedVector2Array, st: int) -> void:
	if pts.size() < 2:
		return
	match mode:
		"grind":
			var col := Color(1, 1, 1, 0.9) if st == 0 else (Color("ffd2a8") if st == 1 else Color("ff9d7a"))
			_chunky(pts, INK, 11.0)
			_chunky(pts, col, 6.0)
		"foil":
			var w := 14.0 if st == 0 else 11.0
			_chunky(pts, INK, w + 5.0)
			_chunky(pts, COPPER if st == 0 else COPPER.darkened(0.25), w)
			var hl := pts.duplicate()
			for k in hl.size():
				hl[k] += Vector2(-1.5, -2.5)
			draw_polyline(hl, Color(1, 0.85, 0.65, 0.65), 2.5)
			if st != 0:
				for k in range(0, pts.size() - 1):
					var a := pts[k]
					var b := pts[k + 1]
					var n := (b - a).orthogonal().normalized() * 5.0
					draw_line(a.lerp(b, 0.3) - n, a.lerp(b, 0.7) + n, Color(INK, 0.6), 2.0)
		"solder":
			var w2 := 14.0 if st == 0 else (8.0 if st == 1 else 18.0)
			_chunky(pts, INK, w2 + 5.0)
			_chunky(pts, SILVER if st == 0 else SILVER.darkened(0.25), w2)
			if st == 0:
				var hl2 := pts.duplicate()
				for k in hl2.size():
					hl2[k] += Vector2(-2, -3)
				draw_polyline(hl2, Color(1, 1, 1, 0.8), 3.0)


func _draw_big_mark(s: float) -> void:
	var p := to_px(_pt(s))
	var n := _inward(s)
	var t := n.orthogonal()
	match mode:
		"grind":
			var tri := PackedVector2Array([p + t * 10.0, p - t * 10.0, p + n * 14.0])
			var big := PackedVector2Array([p + t * 14.0, p - t * 14.0, p + n * 19.0])
			draw_colored_polygon(big, INK)
			draw_colored_polygon(tri, Color("ff9d7a"))
		"foil":
			draw_circle(p, 11.0, INK)
			draw_circle(p, 7.5, COPPER.darkened(0.35))
			draw_line(p - t * 6.0, p + t * 6.0, Color(1, 0.85, 0.65), 2.0)
		"solder":
			draw_circle(p, 15.0, INK)
			draw_circle(p, 11.5, SILVER.darkened(0.15))
			draw_circle(p + Vector2(-4, -4), 4.0, Color(1, 1, 1, 0.8))


func _draw_corners() -> void:
	for k in corners.size():
		var c: Dictionary = corners[k]
		var p := to_px(piece[int(c["index"])])
		var r := 9.0
		var dia := PackedVector2Array([p + Vector2(0, -r - 3), p + Vector2(r + 3, 0), p + Vector2(0, r + 3), p + Vector2(-r - 3, 0)])
		var inner := PackedVector2Array([p + Vector2(0, -r), p + Vector2(r, 0), p + Vector2(0, r), p + Vector2(-r, 0)])
		draw_colored_polygon(dia, INK)
		var col := MARKER
		if k < beats.size():
			var a := float(beats[k])
			col = ACCENT if a >= 0.85 else (GREEN if a >= 0.5 else (BLUE if a > 0.0 else Color("6b7385")))
		elif k == beat_i and phase == Phase.BEAT:
			col = ACCENT.lightened(0.2)
		draw_colored_polygon(inner, col)
		if k == beat_i and phase == Phase.BEAT:
			var rr := lerpf(110.0, r + 3.0, ring_t)
			draw_arc(p, r + 3.0, 0, TAU, 32, Color(TEXT, 0.6), 2.0)
			draw_arc(p, rr, 0, TAU, 48, INK, 9.0)
			var rc := ACCENT if absf(1.0 - ring_t) <= tv("beat_window", BEAT_WINDOW) else TEXT
			draw_arc(p, rr, 0, TAU, 48, rc, 4.5)


func _draw_tool() -> void:
	var s := progress
	var p := to_px(_pt(s))
	var t := tangent_at_s(piece, cum, s)
	if phase == Phase.BEAT and progress > 0.0:
		t = tangent_at_s(piece, cum, s - 0.01)
	var lean := balance * 14.0  # the tool visibly leans off centre
	var off := _inward(s) * -lean
	match String(skin["tool"]):
		"bit":
			var c := p + off
			draw_circle(c + Vector2(4, 5), 22.0, Color(0, 0, 0, 0.35))
			draw_circle(c, 22.0, INK)
			draw_circle(c, 18.0, Color("8c97a8"))
			for i in 6:
				var a := _spin + i * TAU / 6.0
				draw_line(c + Vector2(cos(a), sin(a)) * 6.0, c + Vector2(cos(a), sin(a)) * 16.0, Color("5d6778"), 3.0)
			draw_circle(c, 6.0, INK)
			draw_circle(c, 3.5, Color("dfe6ef"))
			# water splash flecks while working
			if advance_held and phase == Phase.RUN:
				for i in 3:
					var a2 := _time * 11.0 + i * 2.1
					draw_circle(c + Vector2(cos(a2), sin(a2)) * 28.0, 3.0, Color("9fd3e6"))
		"tape":
			var c2 := p + off - _inward(s) * 26.0
			draw_line(p + off, c2, INK, 9.0)
			draw_line(p + off, c2, COPPER, 5.0)
			draw_circle(c2 + Vector2(4, 5), 20.0, Color(0, 0, 0, 0.35))
			draw_circle(c2, 20.0, INK)
			draw_circle(c2, 16.0, COPPER)
			draw_arc(c2, 11.0, _spin, _spin + 4.0, 16, COPPER.lightened(0.35), 3.0)
			draw_circle(c2, 6.0, INK)
			draw_circle(c2, 3.5, Color("e9dcc8"))
		"iron":
			var dir := (Vector2(0.55, -1.0)).normalized()
			var tip := p + off
			var shaft := tip + dir * 50.0
			var handle := shaft + dir * 70.0
			if advance_held and phase == Phase.RUN:
				draw_circle(tip, 14.0, Color(1.0, 0.55, 0.2, 0.25 + 0.1 * sin(_time * 18.0)))
			draw_line(tip, shaft, INK, 12.0)
			draw_line(tip, shaft, Color("b9c0cc"), 7.0)
			draw_line(shaft, handle, INK, 22.0)
			draw_line(shaft, handle, Color("c2453b"), 16.0)
			draw_line(shaft + dir * 8.0, shaft + dir * 8.0 + dir.orthogonal() * 7.0, INK, 3.0)
			draw_circle(tip, 6.0, INK)
			draw_circle(tip, 3.5, Color(1.0, 0.75 + 0.25 * clampf(balance, 0, 1), 0.4))


func _draw_title() -> void:
	var w := size.x if size.x > 10.0 else 1440.0
	_box(Rect2(20, 12, 120, 44), ACCENT, INK, 3.0, 4.0)
	_txt(Vector2(20, 44), String(skin["tag"]), 24, INK, HORIZONTAL_ALIGNMENT_CENTER, 120)
	_txt(Vector2(156, 44), String(skin["title"]), 28, TEXT, HORIZONTAL_ALIGNMENT_LEFT, -1, 6)
	var chip := Rect2(420, 16, 300, 36)
	_box(chip, PANEL, INK, 3.0, 3.0)
	draw_rect(Rect2(chip.position + Vector2(8, 7), Vector2(22, 22)), glass["color"])
	draw_rect(Rect2(chip.position + Vector2(8, 7), Vector2(22, 22)), INK, false, 2.0)
	var nm := String(glass["name"])
	if String(glass.get("piece_label", "")) != "":
		nm = "#%s  %s" % [glass["piece_label"], nm]
	_txt(chip.position + Vector2(40, 25), nm, 17, TEXT, HORIZONTAL_ALIGNMENT_LEFT, 250)
	var tag := Rect2(w - HUD_W - 20, 16, 200, 36)
	_box(tag, Color("2d5a45"), INK, 3.0, 3.0)
	_txt(tag.position + Vector2(0, 25), "NO TIMER - YOUR PACE", 14, Color("d6f5e3"), HORIZONTAL_ALIGNMENT_CENTER, 200)


func _draw_hud() -> void:
	_box(_hud, PANEL, INK, 3.0, 6.0)
	var x := _hud.position.x + 16
	var y := _hud.position.y + 16
	var w := HUD_W - 32
	if phase == Phase.RESULT:
		_draw_result_hud(x, y, w)
		return
	# balance band
	_txt(Vector2(x, y + 14), String(skin["band"]), 14, DIM)
	var bar := Rect2(x, y + 26, w, 54)
	_box(bar, PANEL_DARK, INK, 3.0, 4.0)
	var inner := bar.grow(-6)
	var vx := func(v: float) -> float: return inner.position.x + (clampf(v, -1.0, 1.0) + 1.0) * 0.5 * inner.size.x
	draw_rect(Rect2(inner.position, Vector2(vx.call(-zone) - inner.position.x, inner.size.y)), Color("2a3f66"))
	draw_rect(Rect2(Vector2(vx.call(zone), inner.position.y), Vector2(inner.end.x - vx.call(zone), inner.size.y)), Color("5b2430"))
	var zr := Rect2(Vector2(vx.call(-zone), inner.position.y), Vector2(vx.call(zone) - vx.call(-zone), inner.size.y))
	draw_rect(zr, GREEN)
	draw_rect(Rect2(zr.position, Vector2(zr.size.x, 3)), Color(1, 1, 1, 0.35))
	for k in 11:
		var tx: float = vx.call(-1.0 + k * 0.2)
		draw_line(Vector2(tx, inner.end.y - 8), Vector2(tx, inner.end.y), Color(0, 0, 0, 0.4), 2.0)
	var nx: float = vx.call(balance)
	var ncol := GREEN.lightened(0.5) if in_zone() else (RED.lightened(0.3) if balance > 0.0 else Color("8fb8ff"))
	draw_rect(Rect2(nx - 7, bar.position.y - 8, 14, bar.size.y + 16), INK)
	draw_rect(Rect2(nx - 3, bar.position.y - 5, 6, bar.size.y + 10), ncol)
	_txt(Vector2(x, bar.end.y + 20), String(skin["lo"]), 12, Color("8fb8ff"))
	_txt(Vector2(x, bar.end.y + 20), "SWEET", 12, GREEN.lightened(0.4), HORIZONTAL_ALIGNMENT_CENTER, w)
	_txt(Vector2(x, bar.end.y + 20), String(skin["hi"]), 12, RED.lightened(0.3), HORIZONTAL_ALIGNMENT_RIGHT, w)
	y = bar.end.y + 44
	# progress
	_txt(Vector2(x, y + 12), "EDGE", 14, DIM)
	_txt(Vector2(x, y + 12), "%.1f / %.1f in" % [progress, length], 14, TEXT, HORIZONTAL_ALIGNMENT_RIGHT, w)
	var pb := Rect2(x, y + 22, w, 22)
	_box(pb, PANEL_DARK, INK, 3.0, 3.0)
	var f := progress / length if length > 0.0 else 0.0
	draw_rect(Rect2(pb.position + Vector2(4, 4), Vector2((pb.size.x - 8) * f, pb.size.y - 8)), ACCENT)
	for c in corners:
		var cx := pb.position.x + 4 + (pb.size.x - 8) * float(c["s"]) / length
		draw_rect(Rect2(cx - 2, pb.position.y - 4, 4, pb.size.y + 8), INK)
	y += 70
	var bp := band_pct()
	var rows := [
		["IN THE ZONE", "%d%%" % roundi(bp), GREEN.lightened(0.3) if bp >= 90 else (ACCENT if bp >= 70 else RED)],
		["%sS" % String(skin["beat"]), "%d / %d" % [beats.size(), corners.size()], TEXT],
		["BEAT ACCURACY", "%d%%" % roundi(beat_accuracy_mean() * 100.0) if not beats.is_empty() else "-", TEXT],
		["SLIPS", str(slips), TEXT if slips == 0 else ORANGE],
	]
	if mode == "grind":
		rows.append(["NOTCHES", str(notches), TEXT if notches == 0 else RED])
	for r in rows:
		_txt(Vector2(x, y), String(r[0]), 12, DIM)
		_txt(Vector2(x, y + 26), String(r[1]), 22, r[2], HORIZONTAL_ALIGNMENT_LEFT, -1, 4)
		y += 52
	y += 8
	if y + 150 < _hud.end.y:
		_txt(Vector2(x, y), "HOW IT WORKS", 14, DIM)
		var tips := "Hold to work along the edge. Curves and corners push the %s off centre: steer it back. Each %s pauses the run: press as the ring closes. Take your time." % [String(skin["band"]).to_lower(), String(skin["beat"]).to_lower()]
		draw_multiline_string(FONT, Vector2(x, y + 24), tips, HORIZONTAL_ALIGNMENT_LEFT, w, 15, -1, TEXT)


func _grade_color(g: String) -> Color:
	return {"S": ACCENT, "A": GREEN, "B": BLUE, "C": Color("8a93a6")}.get(g, DIM) as Color


func _draw_result_hud(x: float, y: float, w: float) -> void:
	var g := String(result.get("grade", "C"))
	var badge := Rect2(x, y, 110, 110)
	_box(badge, _grade_color(g), INK, 4.0, 5.0)
	draw_rect(Rect2(badge.position + Vector2(5, 5), Vector2(badge.size.x - 10, 8)), Color(1, 1, 1, 0.3))
	_txt(badge.position + Vector2(0, 92), g, 88, INK, HORIZONTAL_ALIGNMENT_CENTER, badge.size.x)
	var done_txt := {"grind": "Edge ground!", "foil": "Edge foiled!", "solder": "Seam soldered!"}
	_txt(Vector2(x + 128, y + 34), String(done_txt.get(mode, "Done!")), 24, TEXT, HORIZONTAL_ALIGNMENT_LEFT, -1, 5)
	_txt(Vector2(x + 128, y + 64), "Score %d / 100" % roundi(float(result.get("score", 0.0))), 18, ACCENT)
	if bool(result.get("perfect", false)):
		var rib := Rect2(x + 128, y + 76, w - 128, 30)
		_box(rib, Color("b04ad6"), INK, 3.0, 3.0)
		_txt(rib.position + Vector2(0, 21), "PERFECT RUN", 15, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, rib.size.x)
	y += 150
	var rows := [
		["In the zone", "%.1f%%" % float(result.get("band_pct", 0.0)), "x0.70"],
		["%ss" % String(skin["beat"]).capitalize(), "%d%%" % roundi(float(result.get("beat_accuracy", 0.0)) * 100.0), "x0.30" if not corners.is_empty() else "n/a"],
		["Slips", str(int(result.get("slips", 0))), "-%d" % roundi(tv("slip_cost", SLIP_COST) * int(result.get("slips", 0)))],
	]
	if mode == "grind":
		rows.append(["Notches", str(int(result.get("notches", 0))), "-%d" % roundi(tv("notch_cost", NOTCH_COST) * int(result.get("notches", 0)))])
	for row in rows:
		_txt(Vector2(x, y), String(row[0]), 16, DIM)
		_txt(Vector2(x + 150, y), String(row[1]), 17, TEXT)
		_txt(Vector2(x, y), String(row[2]), 16, ACCENT, HORIZONTAL_ALIGNMENT_RIGHT, w)
		draw_line(Vector2(x, y + 10), Vector2(x + w, y + 10), Color(INK, 0.5), 2.0)
		y += 34
	var by := _hud.end.y - 160
	_btn("again", Rect2(x, by, w, 62), "Run it again", "R", BUTTON, TEXT)
	_btn("done", Rect2(x, by + 78, w, 62), "Done", "", ACCENT)


func _draw_grade_stamp() -> void:
	var g := String(result.get("grade", "C"))
	var bb := _bounds(_px_poly(piece))
	var c := Vector2(minf(bb.end.x + 30, _board.end.x - 110), maxf(bb.position.y + 10, _board.position.y + 90))
	var k := clampf(_result_t / 0.25, 0.0, 1.0)
	var sc := lerpf(2.6, 1.0, k * k)
	var col := _grade_color(g)
	col.a = k
	draw_set_transform(c, -0.21, Vector2(sc, sc))
	var r := Rect2(-70, -70, 140, 140)
	draw_rect(Rect2(r.position + Vector2(8, 8), r.size), Color(0, 0, 0, 0.45 * k))
	draw_rect(r, col)
	draw_rect(r, Color(INK, k), false, 6.0)
	draw_rect(r.grow(-10), Color(INK, 0.5 * k), false, 2.0)
	draw_string(FONT, Vector2(-70, 44), g, HORIZONTAL_ALIGNMENT_CENTER, 140, 118, Color(INK, k))
	draw_string(FONT, Vector2(-70, -48), "GRADE", HORIZONTAL_ALIGNMENT_CENTER, 140, 14, Color(INK, k))
	draw_set_transform(Vector2.ZERO)


func _draw_beat_banner() -> void:
	var c := current_corner()
	if c.is_empty():
		return
	var p := to_px(piece[int(c["index"])])
	var w := 460.0
	var top := p.y > _board.get_center().y
	var r := Rect2(_board.get_center().x - w * 0.5, _board.position.y + 90 if top else _board.end.y - 110, w, 84)
	_box(r, PANEL, INK, 4.0, 6.0)
	draw_rect(Rect2(r.position, Vector2(r.size.x, 7)), ACCENT)
	_txt(r.position + Vector2(0, 40), "%s!  %s" % [String(skin["beat"]), String(skin["beat_hint"])], 22, TEXT, HORIZONTAL_ALIGNMENT_CENTER, w, 4)
	_txt(r.position + Vector2(0, 68), "Press E or click as the ring closes on the marker (it waits for you)", 14, DIM, HORIZONTAL_ALIGNMENT_CENTER, w)


func _draw_hint() -> void:
	var w := size.x if size.x > 10.0 else 1440.0
	var h := size.y if size.y > 10.0 else 900.0
	var r := Rect2(20, h - BOTTOM + 10, w - 40, 36)
	draw_rect(r, Color("161a22"))
	draw_rect(r, INK, false, 2.0)
	var hint := ""
	match phase:
		Phase.RUN:
			hint = "Hold SPACE / LMB: work along the edge      A / D, arrows or mouse wheel: steer the %s into the green      Esc: leave the bench" % String(skin["band"]).to_lower()
		Phase.BEAT:
			hint = "E / click: hit the %s as the ring closes      A / D: steer      no rush, the ring loops" % String(skin["beat"]).to_lower()
		Phase.RESULT:
			hint = "R: run it again      Enter: done"
	_txt(r.position + Vector2(14, 25), hint, 15, DIM)


func _draw_flash() -> void:
	if _msg_t <= 0.0 or _msg == "":
		return
	var a := clampf(_msg_t / 0.4, 0.0, 1.0)
	var fs := 26
	var c := Vector2(_board.get_center().x, _board.position.y + 58)
	var col := _msg_color
	col.a = a
	var tw := FONT.get_string_size(_msg, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var pill := Rect2(c.x - tw * 0.5 - 22, c.y - fs - 6, tw + 44, fs + 22)
	draw_rect(Rect2(pill.position + Vector2(4, 4), pill.size), Color(0, 0, 0, 0.4 * a))
	draw_rect(pill, Color(INK, 0.85 * a))
	draw_rect(pill, Color(col, 0.9 * a), false, 3.0)
	draw_string_outline(FONT, c + Vector2(-400, 0), _msg, HORIZONTAL_ALIGNMENT_CENTER, 800, fs, 8, Color(INK, a))
	draw_string(FONT, c + Vector2(-400, 0), _msg, HORIZONTAL_ALIGNMENT_CENTER, 800, fs, col)
