class_name CutMinigame
extends Control
## Artisan mode, first minigame: SCORE & BREAK.
##
## Phase 1 SCORE: trace every edge of the piece with the cutter (LMB held) in one pass each, keeping
## the pressure needle (SPACE / RMB adds pressure, it decays) inside a drifting green band. Too light
## skips (gaps), too hard crushes (chips). Too fast wobbles the wheel off the line.
## Inside curves prompt for relief scores first: as many as you like (+ / -), each one lowers that
## curve's blowout risk with diminishing returns toward a floor, and each is one more score + break.
## GRIND ALLOWANCE: `piece` is the pattern line (target_poly, sheet frame). The score line you
## trace runs `allowance` outside it (score_poly; none on factory edges, which need no score).
## Wandering into the padding is free; past the pattern line is an undercut flaw (-30 x fraction,
## -3 each); far out past the band is proud (-10 x fraction).
## PRESSURE GRACE: out of the band, samples still count as good for cut.pressure_grace seconds
## (0.4 s) so there is time to react. pressure_state ("good"/"heavy"/"light", immediate) and
## edge_proximity (0 centre .. 1 at the band edge) are exposed for scripts/audio/sfx.gd.
## Phase 2 BREAK: per score pick running pliers or grozing pliers, then hold the squeeze and
## release inside the green window of the tension meter (smaller and off-centre on risky breaks).
## Skips, missing reliefs, tight curves, the wrong tool and bad timing all raise the blowout chance.
## A blowout crack either runs into the piece (it cracks: repair or recut) or out into the
## surrounding stock: then the piece is kept, the break counts as not clean, and the crack is
## reported in result.stock_crack_lines (sheet frame) so the offcut can be split (GlassStock.crack_stock).
## SIMPLE (Designer, simple_mode = true): trace the line only. No pressure, no break timing, no
## blowouts; the trace still becomes cut_poly and the undercut rule still applies.
## RESULT GEOMETRY: result.cut_poly (built from the score traces), score_poly, edge_tags, flaws,
## cracks, all in the sheet frame; PieceInstance.from_cut brings them into the piece's frame.
##
## Mount: instance res://scenes/game/cut_minigame.tscn, set autostart_demo = false, add it, then
## call start(piece_poly_inches, glass_info). Listen to finished / blowout / kintsugi_requested.
## REPAIR (after a blowout): "Repair and use it": click and drag straight seam segments along the
## crack, as many as you like, no timer; Enter / "Seal it" finishes (or covering it all does).
## Quality = fraction of the crack path covered within cut.repair_tol, checked against how much of
## the laid seam is on the crack (repair_quality_from); great and good cost nothing (great earns
## the "Saved it" ribbon), bad costs REPAIR_BAD_PENALTY.
## The repaired piece finishes with result.repaired = true and result.repair_quality.
## All game logic runs through public methods (cutter_press/move/release, set_pressure_held,
## choose_relief, relief_more / relief_less, choose_tool, tension_hold, repair_drag_*, step) so
## tests can drive it without a window.

signal finished(result: Dictionary)
signal blowout(result: Dictionary)
signal kintsugi_requested(result: Dictionary)  ## the player chose "Repair and use it" (repair starts)
signal cancelled
signal dismissed(result: Dictionary)
signal sfx(name: String)  ## audio stub: "tink", "snap", "crunch", "crack", "stock_crack", "score_done"
## Live scoring feel changed: state "good" / "heavy" / "light", proximity 0..1 to the band edge.
signal pressure_feel(state: String, proximity: float)

enum Phase { IDLE, RELIEF, SCORE, BREAK_TOOL, BREAK_TENSION, BREAK_FX, RESULT, CRACKED, REPAIR }

## Per-difficulty tuning. rise / decay are the pressure needle's climb while SPACE / RMB is held and
## its fall when released (meter units per second); drift is the sweet band's wander amplitude.
## Slowed ~40% (rise 1.3/1.5/1.7, decay 0.8/0.95/1.1, drift 0.04/0.075/0.1 before) so balancing
## pressure against the line is learnable; harder modes still rise, fall and drift faster.
## Decay then cut another 60% (x0.4 of 0.48/0.57/0.66) after playtest: "the bar falls too fast".
const DIFFICULTY := {
	"apprentice": {"band": 0.15, "vmax": 4.5, "tol": 3.0 / 32.0, "drift": 0.035, "rise": 0.78, "decay": 0.192, "qte": 0.8, "label": "APPRENTICE"},
	"artisan": {"band": 0.105, "vmax": 3.2, "tol": 1.0 / 16.0, "drift": 0.065, "rise": 0.9, "decay": 0.228, "qte": 1.0, "label": "ARTISAN"},
	"master": {"band": 0.08, "vmax": 2.5, "tol": 1.0 / 20.0, "drift": 0.085, "rise": 1.02, "decay": 0.264, "qte": 1.25, "label": "MASTER"},
}
## Band wander: two sines (rad/s). Were 1.25 and 3.3; softened so the band glides, not jitters.
const DRIFT_FREQ_SLOW := 1.0
const DRIFT_FREQ_FAST := 2.6
## Pliers tension meter phase speed (rad/s) = (BASE + ACCEL * seconds held) * cfg.qte.
## Were 2.4 and 1.1; slowed ~45% so the hold-and-release break is readable.
const TENSION_BASE := 1.3
const TENSION_ACCEL := 0.6
## Pliers target window (the green SNAP zone) scales with break risk: a safe break gets a wide
## window in the middle of the meter; a risky one (sharp inside curve, skipped relief, gappy or
## wobbly score, long thin piece) a narrow window pushed off to one side.
const TARGET_W_SAFE := 0.28
const TARGET_W_RISKY := 0.08
## Crit zone inside the SNAP window: its share of the window grows with how well that score line
## was cut (accuracy x time in the pressure band), from CRIT_MIN (bad score) to CRIT_MAX (max
## score), shaped by CRIT_CURVE. A crit snap always breaks clean and adds CRIT_BONUS points.
## Plier picker text: what each tool is for at a real bench, and what it does in the game.
const TOOL_USES := {
	ScoreLine.TOOL_RUNNING: ["Straight lines and gentle", "outside curves. Even squeeze.", "One squeeze. Risky on tight curves."],
	ScoreLine.TOOL_GROZING: ["Inside curves, notches and", "tight bits. Nibbles the edge.", "Bit by bit. Slow on long lines."],
}
const CRIT_MIN := 0.06
const CRIT_MAX := 0.6
const CRIT_CURVE := 1.6
const CRIT_BONUS := 3.0
const TARGET_OFFSET_MAX := 0.32
const RISK_WORDS := ["SAFE", "TRICKY", "RISKY", "DANGER"]
## Cursor gauge (bars beside the cutter); toggled with G, saved as settings key cut_gauge.
const GAUGE_SETTING := "cut_gauge"
const SETTINGS_PATH := "user://settings.cfg"
const START_RADIUS := 0.3
const CONTINUE_RADIUS := 0.2
const SUBSTEP := 0.04
const PEAK_ZONE := ScoreLine.PEAK_ZONE
const HUD_W := 340.0
## Repair seam: a crack sample counts as covered when a laid segment passes within REPAIR_TOL.
const REPAIR_TOL := 0.08            ## in. TUNING: cut.repair_tol
const REPAIR_COVER_GREAT := 0.9     ## covered fraction for a great repair. TUNING: cut.repair_cover_great
const REPAIR_COVER_GOOD := 0.65     ## ... for a good one (less is bad). TUNING: cut.repair_cover_good
const REPAIR_PRECISION_GREAT := 0.75  ## laid seam on the crack (within 2x tol) needed for great
const REPAIR_PRECISION_GOOD := 0.5    ## ... and for good
const REPAIR_SAMPLE := 0.02         ## in between coverage samples
const REPAIR_MIN_SEG := 0.04        ## in; shorter drags are ignored (a plain click)
const REPAIR_BAD_PENALTY := 6.0   ## points off the piece score for a bad repair
## Pressure grace: seconds out of the band before samples skip / crush. TUNING: cut.pressure_grace
const PRESSURE_GRACE := 0.4
## Chance a blowout on an outline score runs out into the stock instead of the piece, and on a
## relief score (those sit in the waste). An inside curve broken with no reliefs nearly always
## runs into the piece. TUNING: cut.stock_side_outline / cut.stock_side_relief
const STOCK_SIDE_OUTLINE := 0.35
const STOCK_SIDE_RELIEF := 0.8
const STOCK_SIDE_NO_RELIEF := 0.1
## Cut score penalties (spec "Step scores"). TUNING: score.cut_proud / cut_undercut / cut_undercut_flaw
const PROUD_PENALTY := 10.0
const UNDERCUT_PENALTY := 30.0
const UNDERCUT_FLAW_PENALTY := 3.0
const FACTORY_TOL := GlassStock.FACTORY_TOL
const SEAM_GOLD := Color("e0b23a")
const TOP := 72.0
const BOTTOM := 60.0

## Cutter scale on screen (x the 32 px cursor art). Drawn as vector shapes, so it stays crisp.
const CUTTER_SCALE := 1.9
const FONT := preload("res://assets/fonts/SpaceGrotesk.ttf")

const INK := Color("0e1117")
const BENCH := Color("23262d")
const PANEL := Color("2b3242")
const PANEL_DARK := Color("1f2430")
const BUTTON := Color("3a4357")
const BUTTON_HOVER := Color("46506a")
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

@export var autostart_demo := true
@export var rng_seed := 0  ## 0 = random; set for reproducible blowout rolls

var phase: Phase = Phase.IDLE
var piece := PackedVector2Array()
var glass: Dictionary = {}
var diff_id := "artisan"
var cfg: Dictionary = DIFFICULTY["artisan"]
var sheet := Rect2()
var edges: Array = []
var scores: Array = []
var cur := 0
var relief_used := false
var relief_needed := false
var relief_counts := {}        ## edge index -> relief scores planned on that inside curve
## Designer's simple Cut: set before start() (or glass_info.simple). No pressure, timing, blowouts.
var simple_mode := false
var simple := false
var allowance := PieceInstance.GRIND_ALLOWANCE  ## in; score line distance outside the pattern line
var score_poly := PackedVector2Array()  ## sheet frame: the line to trace (closed, round joins)
var factory_rect := Rect2()     ## the real sheet (glass_info.sheet_rect); its sides are factory edges
var instance_id := ""           ## PieceInstance id for this cut (kept through a repair)
var stock_cracks: Array = []    ## [{pts: PackedVector2Array (sheet frame), score: int}]
var prior_cracks: Array = []    ## stock cracks left on this sheet by earlier pieces (drawn only)
var force_crack_side := ""      ## tests: "piece" / "stock" forces where a blowout crack runs
var cut_geom: Dictionary = {}   ## last built {cut_poly, edge_tags, flaws, ...}

## Live scoring feel for the sound (scripts/audio/sfx.gd reads these): the raw pressure state
## ("good" / "heavy" / "light"), how close to the band edge (0 centre .. 1 at or past the edge),
## which side is out (-1 light, +1 heavy, 0 in) and how much grace is left (1 .. 0).
var pressure_state := "good"
var edge_proximity := 0.0
var out_of_band_side := 0
var grace_left := 1.0
var _out_t := 0.0

var cutter_down := false
var cutter_pos := Vector2.ZERO
var pressure := 0.0
var hold := false
var speed := 0.0
var band_center := 0.56

## PROTOTYPE (Settings > "Try the pressure dial"): a balance dial instead of the hold-to-press meter.
## Click once to start a line (the cutter then follows the mouse); hold left = more pressure, right =
## less. The needle tips away from the sweet spot on its own (balance, like a grind meter) and the
## sweet spot drifts with jitter, leaning with the angle of the line being cut. The needle's offset
## from the sweet spot feeds the same pressure / band logic as the classic meter, so scoring is shared.
const DIAL_SETTING := "cut_dial"
const DIAL_GRAVITY := 4.0    ## the needle always falls back toward "less" (dial units / s^2)
const DIAL_PUSH := 14.0      ## left-hold pushes it up against gravity (net up = PUSH - GRAVITY)
const DIAL_PULL := 4.5       ## right-hold drags it down faster than gravity alone
const DIAL_TIP := 0.6        ## a little extra fall away from the sweet spot
const DIAL_DAMP := 1.8       ## velocity damping per second (higher = snappier)
const DIAL_JITTER := 0.7     ## random shove strength
const DIAL_BOUNCE := 0.35    ## the needle bounces this much off either stop
const DIAL_ZONE := 0.26      ## half-width of the sweet spot (dial runs -1 .. 1)
var dial_mode := false
var dial_needle := 0.0
var dial_vel := 0.0
var dial_zone := 0.0
var dial_more := false
var dial_less := false
var _dial_jump := 0.0       ## random offset the sweet spot hops to every few seconds
var _dial_jump_t := 0.0
var score_time := 0.0

var break_queue: Array = []
var bi := 0
var tool := ""
var tension := 0.0
var tension_held := false
var target := Vector2(0.36, 0.64)  ## current break's SNAP window on the tension meter (lo, hi)
var crit := Vector2(0.46, 0.54)  ## crit zone inside `target`, sized by the score line's quality
var target_risk := 0.0             ## 0 (safe) .. 1 (very risky) for the current break
var breaks: Array = []
var result: Dictionary = {}
var crack_lines: Array = []
var repair_segments: Array = []  ## laid seam segments [{a: Vector2, b: Vector2}] (inches)
var repair_dragging := false
var _drag_a := Vector2.ZERO
var _drag_b := Vector2.ZERO

var rng := RandomNumberGenerator.new()
var fx := RandomNumberGenerator.new()

var _time := 0.0
var _last := Vector2.ZERO
var _crushing := false
var _backtracking := false
var _off_line := false
var _tphase := 0.0
var _thold_t := 0.0
var _fx_timer := 0.0
var _shake := 0.0
var _particles: Array = []
var _msg := ""
var _msg_color := TEXT
var _msg_t := 0.0
var _result_t := 0.0
var _streaks: Array = []
var _specks: Array = []
var _tex_phase := 0.0
var _buttons: Array = []
var _mouse := Vector2(-100, -100)
var _hid_mouse := false
var _board := Rect2()
var _hud := Rect2()
var _org := Vector2.ZERO
var _sc := 100.0
var gauge_enabled := true  ## draw the 3-bar pressure gauge beside the cutter


# --- demo --------------------------------------------------------------------------------------

## A 4-edge piece with one inside curve on top (sheet frame, inches, Y down).
static func demo_piece() -> PackedVector2Array:
	var pts := PackedVector2Array()
	var a := Vector2(1.0, 1.2)
	var b := Vector2(5.4, 1.0)
	var n := (b - a).orthogonal().normalized()
	if n.y < 0.0:
		n = -n
	for i in 21:
		var t := float(i) / 20.0
		pts.append(a.lerp(b, t) + n * 1.1 * sin(PI * t))
	var c := Vector2(5.8, 4.6)
	var d := Vector2(0.7, 4.9)
	var m := (d - c).orthogonal().normalized()
	if m.y < 0.0:
		m = -m
	for i in 13:
		var t := float(i) / 12.0
		pts.append(c.lerp(d, t) + m * 0.45 * sin(PI * t))
	return pts


static func demo_glass() -> Dictionary:
	return {"name": "Cobalt Streaky", "color": Color("3f7fd9"), "texture": "streaky", "grain_deg": 0.0, "piece_label": "7"}


func _ready() -> void:
	focus_mode = Control.FOCUS_ALL
	mouse_filter = Control.MOUSE_FILTER_STOP
	var cf := ConfigFile.new()
	if cf.load(SETTINGS_PATH) == OK:
		gauge_enabled = String(cf.get_value("ui", GAUGE_SETTING, "true")) != "false"
		dial_mode = String(cf.get_value("ui", DIAL_SETTING, "false")) == "true"
	if autostart_demo and phase == Phase.IDLE:
		start(demo_piece(), demo_glass())


func _exit_tree() -> void:
	if _hid_mouse:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		_hid_mouse = false


# --- public API ----------------------------------------------------------------------------------

## Declares this minigame's tunables in the debug menu (safe to call again).
static func register_tuning() -> void:
	Tuning.register("cut.dial_gravity", DIAL_GRAVITY, 0.0, 10.0, "Dial gravity (falls to less)", "Cut", 0.1, "")
	Tuning.register("cut.dial_push", DIAL_PUSH, 1.0, 20.0, "Dial push (left hold)", "Cut", 0.1, "")
	Tuning.register("cut.blank_margin", 0.25, 0.0, 1.5, "Rough cut padding round a piece", "Cut", 0.0625, "in")
	Tuning.register("cut.pressure_grace", PRESSURE_GRACE, 0.0, 0.8, "Pressure grace out of band", "Cut", 0.01, "s")
	Tuning.register("cut.relief_decay", ScoreLine.RELIEF_DECAY, 0.05, 0.95, "Each extra relief keeps this much risk", "Cut", 0.01, "")
	Tuning.register("cut.relief_floor", ScoreLine.RELIEF_FLOOR, 0.0, 1.0, "Relief risk floor (x suggested)", "Cut", 0.01, "")
	Tuning.register("cut.relief_max", float(ScoreLine.RELIEF_MAX), 1.0, 20.0, "Most reliefs per curve", "Cut", 1.0, "")
	Tuning.register("cut.stock_side_outline", STOCK_SIDE_OUTLINE, 0.0, 1.0, "Blowout runs into stock (outline)", "Cut", 0.01, "")
	Tuning.register("cut.stock_side_relief", STOCK_SIDE_RELIEF, 0.0, 1.0, "Blowout runs into stock (relief)", "Cut", 0.01, "")
	Tuning.register("cut.stock_crack_width", GlassStock.CRACK_DEAD, 0.0, 0.5, "Stock lost along a crack", "Cut", 0.01, "in")
	Tuning.register("cut.repair_tol", REPAIR_TOL, 0.01, 0.3, "Repair seam tolerance", "Cut", 0.005, "in")
	Tuning.register("cut.repair_cover_great", REPAIR_COVER_GREAT, 0.0, 1.0, "Repair great: crack covered", "Cut", 0.01, "")
	Tuning.register("cut.repair_cover_good", REPAIR_COVER_GOOD, 0.0, 1.0, "Repair good: crack covered", "Cut", 0.01, "")
	Tuning.register("piece.foil_gap", PieceInstance.FOIL_GAP, 0.0, 1.0 / 16.0, "Foil gap (target = design - gap/2)", "Cut", 1.0 / 256.0, "in")
	Tuning.register("score.cut_proud", PROUD_PENALTY, 0.0, 50.0, "Cut: x proud fraction", "Scoring", 0.5, "pts")
	Tuning.register("score.cut_undercut", UNDERCUT_PENALTY, 0.0, 100.0, "Cut: x undercut fraction", "Scoring", 0.5, "pts")
	Tuning.register("score.cut_undercut_flaw", UNDERCUT_FLAW_PENALTY, 0.0, 20.0, "Cut: per undercut flaw", "Scoring", 0.5, "pts")


## Difficulty values, read live from the tuning menu (cut.<mode>.<field>).
static func cfg_for(id: String) -> Dictionary:
	var d: Dictionary = (DIFFICULTY.get(id, DIFFICULTY["artisan"]) as Dictionary).duplicate()
	for k in ["band", "vmax", "tol", "drift", "rise", "decay", "qte"]:
		d[k] = Tuning.get_f("cut.%s.%s" % [id, k], float(d[k]))
	return d


## piece_poly: the pattern line (target) in the sheet frame. glass_info keys besides the look:
## risk, sheet_rect (the real sheet: its sides are factory edges), allowance (in; default the
## tuned grind allowance), simple (Designer trace-only cut).
func start(piece_poly: PackedVector2Array, glass_info: Dictionary = {}, difficulty := "artisan") -> void:
	register_tuning()
	piece = ScoreLine.clean_polygon(piece_poly)
	glass = {"name": "Clear Cathedral", "color": Color("a9cbe0"), "texture": "smooth", "grain_deg": 0.0, "piece_label": ""}
	glass.merge(glass_info, true)
	diff_id = difficulty if DIFFICULTY.has(difficulty) else "artisan"
	cfg = cfg_for(diff_id)
	simple = simple_mode or bool(glass.get("simple", false))
	allowance = maxf(0.0, float(glass["allowance"]) if glass.has("allowance") else Tuning.get_f("cut.grind_allowance", PieceInstance.GRIND_ALLOWANCE))
	instance_id = PieceInstance.new_id()
	if rng_seed != 0:
		rng.seed = rng_seed
	else:
		rng.randomize()
	fx.seed = hash(String(glass["name"])) + 17
	var bb := _bounds(piece).grow(1.25)
	sheet = bb
	factory_rect = Rect2()
	if glass.get("sheet_rect") is Rect2:
		var clip: Rect2 = (glass["sheet_rect"] as Rect2).intersection(bb)
		if clip.has_area():
			sheet = clip
		if bool(glass.get("factory", true)):
			factory_rect = glass["sheet_rect"]
	if glass.get("blank_rect") is Rect2 and (glass["blank_rect"] as Rect2).has_area():
		sheet = glass["blank_rect"]  # rough cut on the bench: the cut starts from this blank
	prior_cracks = []
	for c in glass.get("prior_stock_cracks", []):
		if c is PackedVector2Array and (c as PackedVector2Array).size() >= 2:
			prior_cracks.append(c)
	score_poly = PieceInstance.score_from_target(piece, allowance, _rect_poly(factory_rect) if factory_rect.has_area() else PackedVector2Array())
	edges = _analyze_edges()
	relief_needed = false
	relief_counts = {}
	if not simple:
		for i in edges.size():
			if bool(edges[i]["needs_relief"]):
				relief_needed = true
				relief_counts[i] = int(edges[i]["relief_rec"])
	_refresh_reliefs()
	relief_used = false
	cutter_down = false
	hold = false
	dial_more = false
	dial_less = false
	pressure = 0.0
	speed = 0.0
	score_time = 0.0
	breaks.clear()
	break_queue.clear()
	crack_lines.clear()
	stock_cracks.clear()
	repair_segments.clear()
	repair_dragging = false
	cut_geom = {}
	_particles.clear()
	_reset_feel()
	result = {}
	bi = 0
	tool = ""
	tension = 0.0
	tension_held = false
	_make_texture()
	_build_queue(false)
	phase = Phase.RELIEF if relief_needed else Phase.SCORE
	if not relief_needed:
		_flash("Trace each line in one pass", ACCENT)
	if is_inside_tree():
		grab_focus()
	if scores.is_empty():  # every edge is a factory edge: nothing to score
		_begin_break()
	queue_redraw()


## Edge analysis on the pattern line, then each edge's score line pushed out by the allowance.
## Edges lying on a factory edge of the real sheet keep no score (straight and clean already).
func _analyze_edges() -> Array:
	var out := ScoreLine.analyze_piece(piece, sheet)
	for e in out:
		var pat: PackedVector2Array = e["pts"]
		e["pattern"] = pat
		e["factory"] = _on_factory(pat)
		e["relief_rec"] = ScoreLine.relief_count(float(e["sagitta"]))
		if bool(e["factory"]):
			e["needs_relief"] = false
		elif allowance > 0.0:
			e["pts"] = ScoreLine.offset_edge(pat, piece, allowance)
	# where two neighbouring score lines cross (inside corners), meet at the crossing
	var n := out.size()
	for i in n:
		var ea: Dictionary = out[i]
		var eb: Dictionary = out[(i + 1) % n]
		if n < 2 or bool(ea["factory"]) or bool(eb["factory"]) or allowance <= 0.0:
			continue
		_join_at_crossing(ea, eb)
	for e in out:
		e["length"] = ScoreLine.polyline_length(e["pts"])
		e["reliefs"] = []
	return out


## Trims the end of ea's score line and the start of eb's to the point where they cross, if they do
## (checks the last / first few segments).
func _join_at_crossing(ea: Dictionary, eb: Dictionary) -> void:
	var pa: PackedVector2Array = ea["pts"]
	var pb: PackedVector2Array = eb["pts"]
	for i in range(pa.size() - 2, maxi(-1, pa.size() - 6), -1):
		for j in mini(4, pb.size() - 1):
			var x: Variant = Geometry2D.segment_intersects_segment(pa[i], pa[i + 1], pb[j], pb[j + 1])
			if x != null:
				var na := pa.slice(0, i + 1)
				na.append(x)
				var nb := PackedVector2Array([x])
				nb.append_array(pb.slice(j + 1))
				if na.size() >= 2 and nb.size() >= 2:
					ea["pts"] = na
					eb["pts"] = nb
				return


## True when every point of the pattern edge lies along one side of the real sheet.
func _on_factory(pat: PackedVector2Array) -> bool:
	if not factory_rect.has_area() or pat.size() < 2:
		return false
	var r := factory_rect
	var sides := [[r.position, Vector2(r.end.x, r.position.y)], [Vector2(r.end.x, r.position.y), r.end],
		[r.end, Vector2(r.position.x, r.end.y)], [Vector2(r.position.x, r.end.y), r.position]]
	for sd in sides:
		var ok := true
		for p in pat:
			if Geometry2D.get_closest_point_to_segment(p, sd[0], sd[1]).distance_to(p) > FACTORY_TOL:
				ok = false
				break
		if ok and ScoreLine.polyline_length(pat) > 0.05:
			return true
	return false


func recut() -> void:
	start(piece, glass, diff_id)


## Answer to the inside-curve prompt: add the planned relief scores (relief_counts, default the
## suggested number; change it with relief_more / relief_less first) or skip them all.
func choose_relief(add: bool) -> void:
	if phase != Phase.RELIEF:
		return
	if not add:
		for k in relief_counts:
			relief_counts[k] = 0
	_refresh_reliefs()
	relief_used = relief_total() > 0
	_build_queue(relief_used)
	phase = Phase.SCORE
	_flash("%d relief score%s marked in red" % [relief_total(), "" if relief_total() == 1 else "s"] if relief_used else "No reliefs: careful on that curve", ACCENT if relief_used else ORANGE)


static func relief_max() -> int:
	return maxi(1, Tuning.get_i("cut.relief_max", ScoreLine.RELIEF_MAX))


## One more relief score on every inside curve (up to relief_max). Returns the new total.
func relief_more() -> int:
	if phase == Phase.RELIEF:
		for k in relief_counts:
			if not bool(relief_preview(int(k))["minimized"]):  # no more once that curve is at 0% (or its floor)
				relief_counts[k] = mini(relief_max(), int(relief_counts[k]) + 1)
		_refresh_reliefs()
		queue_redraw()
	return relief_total()


## One fewer on every inside curve; curves stay together, so all reach 0 at the same press.
func relief_less() -> int:
	if phase == Phase.RELIEF:
		var all_one := true
		for k in relief_counts:
			if int(relief_counts[k]) > 1:
				all_one = false
		for k in relief_counts:
			relief_counts[k] = 0 if all_one else maxi(1, int(relief_counts[k]) - 1)
		_refresh_reliefs()
		queue_redraw()
	return relief_total()


## Sets the relief count on one inside curve (edge index), or on all of them (edge -1).
func set_relief_count(n: int, edge := -1) -> void:
	for k in relief_counts:
		if edge < 0 or int(k) == edge:
			relief_counts[k] = clampi(n, 0, relief_max())
	_refresh_reliefs()
	queue_redraw()


func relief_total() -> int:
	var t := 0
	for k in relief_counts:
		t += int(relief_counts[k])
	return t


## Regenerates each inside curve's planned relief lines for its current count.
func _refresh_reliefs() -> void:
	for i in edges.size():
		var e: Dictionary = edges[i]
		var n := int(relief_counts.get(i, 0))
		e["reliefs"] = ScoreLine.relief_lines(e["pts"], score_poly if score_poly.size() >= 3 else piece, sheet, n) if bool(e["needs_relief"]) and n > 0 else []


## Blowout risk of inside curve `edge` (right pliers, perfect release) with `n` reliefs
## (n < 0: its current count). {risk, minimized (one more would not help), count, rec}.
func relief_preview(edge: int, n := -1) -> Dictionary:
	var e: Dictionary = edges[edge]
	var cnt := int(relief_counts.get(edge, 0)) if n < 0 else n
	var f := {"kind": "concave", "tightness": e["tightness"], "needs_relief": true, "timing": 1.0, "tool_ok": true,
		"relief_count": cnt, "relief_rec": int(e["relief_rec"]), "relief_done": cnt > 0}
	var risk := ScoreLine.blowout_probability(f)
	f["relief_count"] = cnt + 1
	var nxt := ScoreLine.blowout_probability(f)
	# capped once the risk shows 0%: more reliefs past that are just extra work
	return {"risk": risk, "minimized": risk - nxt < 0.005 or cnt >= relief_max() or roundi(risk * 100.0) <= 0, "count": cnt, "rec": int(e["relief_rec"])}


func current_score() -> Dictionary:
	return scores[cur] if cur < scores.size() else {}


func cutter_anchor() -> Vector2:
	var sc := current_score()
	if sc.is_empty():
		return cutter_pos
	return ScoreLine.point_at(sc["pts"], float(sc["s"]))


func cutter_press(p: Vector2) -> bool:
	if phase != Phase.SCORE or cutter_down:
		return false
	var sc := current_score()
	if p.distance_to(cutter_anchor()) > Tuning.get_f("cut.start_radius", START_RADIUS):
		_flash("Set the wheel down on the marker", ORANGE)
		return false
	if bool(sc["started"]):
		sc["restarts"] = int(sc["restarts"]) + 1
		_flash("Re-scored the same line!  -4", RED)
	sc["started"] = true
	cutter_down = true
	cutter_pos = p
	_last = p
	pressure = band_center
	_out_t = 0.0
	dial_needle = dial_zone
	dial_vel = 0.0
	return true


func cutter_move(p: Vector2) -> void:
	cutter_pos = p


func cutter_release() -> void:
	if not cutter_down:
		return
	cutter_down = false
	_reset_feel()
	var sc := current_score()
	if phase == Phase.SCORE and not sc.is_empty() and not bool(sc["done"]):
		_flash("Lifted mid-line: one pass per line!", ORANGE)


func set_pressure_held(h: bool) -> void:
	hold = h


func band_low() -> float:
	return band_center - float(cfg["band"])


func band_high() -> float:
	return band_center + float(cfg["band"])


## Current cursor gauge reading ({"bars", "dir"}, see ScoreLine.gauge_state).
func gauge() -> Dictionary:
	return ScoreLine.gauge_state(pressure, band_low(), band_high())


## Seconds of grace out of the band (live tunable).
static func pressure_grace() -> float:
	return maxf(0.0, Tuning.get_f("cut.pressure_grace", PRESSURE_GRACE))


func _reset_feel() -> void:
	_out_t = 0.0
	grace_left = 1.0
	out_of_band_side = 0
	edge_proximity = 0.0
	if pressure_state != "good":
		pressure_state = "good"
		pressure_feel.emit("good", 0.0)


## Updates pressure_state / edge_proximity / grace for this frame (cutter down while scoring).
func _update_feel(dt: float) -> void:
	if simple or not cutter_down:
		_reset_feel()
		return
	var lo := band_low()
	var hi := band_high()
	var half := maxf((hi - lo) * 0.5, 1e-4)
	var st := "light" if pressure < lo else ("heavy" if pressure > hi else "good")
	edge_proximity = clampf(absf(pressure - band_center) / half, 0.0, 1.0)
	out_of_band_side = -1 if st == "light" else (1 if st == "heavy" else 0)
	_out_t = _out_t + dt if st != "good" else 0.0
	var g := pressure_grace()
	grace_left = 1.0 if st == "good" else (clampf(1.0 - _out_t / g, 0.0, 1.0) if g > 0.0 else 0.0)
	if st != pressure_state:
		pressure_state = st
		pressure_feel.emit(st, edge_proximity)


## True while the pressure is out of the band but still inside the grace time.
func in_grace() -> bool:
	return pressure_state != "good" and _out_t <= pressure_grace()


func set_gauge_enabled(on: bool, persist := true) -> void:
	gauge_enabled = on
	if persist:
		var cf := ConfigFile.new()
		cf.load(SETTINGS_PATH)
		cf.set_value("ui", GAUGE_SETTING, "true" if on else "false")
		cf.save(SETTINGS_PATH)
	_flash("Cursor gauge on" if on else "Cursor gauge off  (G to show)", DIM)
	queue_redraw()


func current_break_score() -> Dictionary:
	return scores[int(break_queue[bi])] if bi < break_queue.size() else {}


func choose_tool(t: String) -> void:
	if phase != Phase.BREAK_TOOL:
		return
	tool = t
	tension = 0.0
	var sc := current_break_score()
	target_risk = break_risk(sc) if not sc.is_empty() else 0.0
	target = break_target(sc) if not sc.is_empty() else Vector2(0.36, 0.64)
	crit = crit_zone(target, score_quality(sc) if not sc.is_empty() else 0.5)
	_tphase = 0.0
	_thold_t = 0.0
	tension_held = false
	phase = Phase.BREAK_TENSION


func tension_hold(down: bool) -> void:
	if phase != Phase.BREAK_TENSION:
		return
	if down:
		tension_held = true
	elif tension_held:
		tension_held = false
		_snap()


# --- repair ----------------------------------------------------------------------------------------

## Start the repair of a blown-out piece. Returns false unless the piece is cracked.
func begin_repair() -> bool:
	if phase != Phase.CRACKED:
		return false
	if crack_lines.is_empty() or (crack_lines[0] as PackedVector2Array).size() < 2:
		var c := _centroid(piece)
		crack_lines = [PackedVector2Array([c - Vector2(0.6, 0.2), c + Vector2(0.6, 0.2)])]
	repair_segments.clear()
	repair_dragging = false
	phase = Phase.REPAIR
	kintsugi_requested.emit(result)
	_flash("Lay the seam: drag lines along the crack", SEAM_GOLD)
	queue_redraw()
	return true


func repair_drag_start(p: Vector2) -> bool:
	if phase != Phase.REPAIR:
		return false
	repair_dragging = true
	_drag_a = p
	_drag_b = p
	queue_redraw()
	return true


func repair_drag_move(p: Vector2) -> void:
	if repair_dragging:
		_drag_b = p
		queue_redraw()


## Ends the drag: lays a straight seam segment from the press to `p` (inches). Returns the
## segment {a, b, on (fraction of it on the crack)}, or {} for a click or outside the repair.
func repair_drag_end(p: Vector2) -> Dictionary:
	if phase != Phase.REPAIR or not repair_dragging:
		return {}
	repair_dragging = false
	_drag_b = p
	if _drag_a.distance_to(p) < REPAIR_MIN_SEG:
		queue_redraw()
		return {}
	var seg := {"a": _drag_a, "b": p}
	seg["on"] = _segment_on_crack(seg)
	repair_segments.append(seg)
	_spawn_chips(p, 3, 120.0, SEAM_GOLD)
	sfx.emit("tink")
	var cov := repair_coverage()
	if float(seg["on"]) >= 0.8:
		_flash("On the crack  %d%% covered" % roundi(cov * 100.0), SEAM_GOLD)
	elif float(seg["on"]) >= 0.4:
		_flash("A little off  %d%% covered" % roundi(cov * 100.0), ACCENT)
	else:
		_flash("Missed the crack", ORANGE)
	if cov >= 0.999:
		repair_finish()
	queue_redraw()
	return seg


## Convenience for tests and scripts: one whole drag from a to b.
func repair_lay(a: Vector2, b: Vector2) -> Dictionary:
	if not repair_drag_start(a):
		return {}
	repair_drag_move(b)
	return repair_drag_end(b)


## Takes back the last segment (right-click / Backspace).
func repair_undo() -> bool:
	if phase != Phase.REPAIR or repair_segments.is_empty():
		return false
	repair_segments.pop_back()
	queue_redraw()
	return true


## Crack sample points every REPAIR_SAMPLE in along all crack lines.
func _crack_samples() -> PackedVector2Array:
	var out := PackedVector2Array()
	for cl in crack_lines:
		var pl: PackedVector2Array = cl
		if pl.size() < 2:
			continue
		var l := ScoreLine.polyline_length(pl)
		var n := maxi(1, ceili(l / REPAIR_SAMPLE))
		for k in n + 1:
			out.append(ScoreLine.point_at(pl, l * float(k) / n))
	return out


static func repair_tol() -> float:
	return Tuning.get_f("cut.repair_tol", REPAIR_TOL)


## Fraction of the crack path within the seam tolerance of a laid segment (0..1).
func repair_coverage() -> float:
	var pts := _crack_samples()
	if pts.is_empty():
		return 0.0
	var tol := repair_tol()
	var hit := 0
	for p in pts:
		for sg in repair_segments:
			if Geometry2D.get_closest_point_to_segment(p, sg["a"], sg["b"]).distance_to(p) <= tol:
				hit += 1
				break
	return float(hit) / pts.size()


func _segment_on_crack(sg: Dictionary) -> float:
	var a: Vector2 = sg["a"]
	var b: Vector2 = sg["b"]
	var n := maxi(1, ceili(a.distance_to(b) / REPAIR_SAMPLE))
	var on := 0
	for k in n + 1:
		var p := a.lerp(b, float(k) / n)
		var d := INF
		for cl in crack_lines:
			if (cl as PackedVector2Array).size() >= 2:
				d = minf(d, ScoreLine.distance_to_polyline(p, cl))
		if d <= repair_tol() * 2.0:
			on += 1
	return float(on) / (n + 1)


## Length-weighted fraction of the laid seam lying on the crack (1 with nothing laid).
func repair_precision() -> float:
	var tot := 0.0
	var on := 0.0
	for sg in repair_segments:
		var l := (sg["a"] as Vector2).distance_to(sg["b"])
		tot += l
		on += l * float(sg.get("on", _segment_on_crack(sg)))
	return on / tot if tot > 0.0 else 1.0


## great: crack covered >= cut.repair_cover_great with most of the seam on it; good: covered >=
## cut.repair_cover_good with at least half on it; anything else is bad.
static func repair_quality_from(coverage: float, precision := 1.0) -> String:
	if coverage >= Tuning.get_f("cut.repair_cover_great", REPAIR_COVER_GREAT) and precision >= REPAIR_PRECISION_GREAT:
		return "great"
	if coverage >= Tuning.get_f("cut.repair_cover_good", REPAIR_COVER_GOOD) and precision >= REPAIR_PRECISION_GOOD:
		return "good"
	return "bad"


## Seal the seam with what is laid (Enter / "Seal it").
func repair_finish() -> bool:
	if phase != Phase.REPAIR:
		return false
	repair_dragging = false
	_finish_repair()
	return true


func _finish_repair() -> void:
	var cov := repair_coverage()
	var prec := repair_precision()
	var q := repair_quality_from(cov, prec)
	for b in breaks:
		if not bool(b["clean"]) and not bool(b.get("stock", false)):
			b["clean"] = true  # the seam holds the break together
			b["repaired"] = true
	var pen := REPAIR_BAD_PENALTY if q == "bad" else 0.0
	result = _make_result(false, {"repaired": true, "repair_quality": q})
	result.merge({"repaired": true, "repair_quality": q, "repair_coverage": snappedf(cov, 0.001),
		"repair_precision": snappedf(prec, 0.001), "repair_penalty": pen, "saved_it": q == "great", "perfect": false}, true)
	if pen > 0.0:
		result["total"] = maxf(0.0, float(result["total"]) - pen)
		result["grade"] = ScoreLine.grade_for(float(result["total"]))
	phase = Phase.RESULT
	_result_t = 0.0
	match q:
		"great": _flash("Saved it! Gold seam", SEAM_GOLD)
		"good": _flash("Repaired: solid seam", GREEN)
		_: _flash("Repaired, but the seam is rough  -%d" % roundi(pen), ORANGE)
	finished.emit(result)


## Blowout factors for breaking `sc` with the current tool at the given timing.
func break_factors(sc: Dictionary, timing: float, with_tool := "") -> Dictionary:
	var t := with_tool if with_tool != "" else tool
	var ei := int(sc.get("edge", -1))
	var e: Dictionary = edges[ei] if ei >= 0 and ei < edges.size() else {}
	var n := int(relief_counts.get(ei, 0))
	if n == 0 and relief_used and bool(sc.get("needs_relief", false)):
		n = int(e.get("relief_rec", 1))  # relief_used set by hand: the suggested count
	return {
		"gap_fraction": ScoreLine.gap_fraction(sc["gaps"], float(sc["length"])),
		"crush": sc["crush"], "restarts": sc["restarts"], "backtracks": sc["backtracks"],
		"kind": sc["kind"], "tightness": sc["tightness"], "needs_relief": sc["needs_relief"],
		"relief_done": n > 0, "relief_count": n, "relief_rec": int(e.get("relief_rec", 1)),
		"tool_ok": t == String(sc["tool"]), "timing": timing,
	}


## 0 (safe) .. 1 (very risky) for breaking score `sc`: the blowout odds with the right tool and a
## perfect release (curve tightness, skipped relief, gaps, crush, restarts), plus wobble off the
## line and the job's CutSafety risk (long thin pieces, necks, tight curves) from glass["risk"].
func break_risk(sc: Dictionary) -> float:
	var p := ScoreLine.blowout_probability(break_factors(sc, 1.0, String(sc.get("tool", ScoreLine.TOOL_RUNNING))))
	var smp: Array = sc.get("samples", [])
	if not smp.is_empty():
		p += (1.0 - ScoreLine.mean_accuracy(smp, float(cfg["tol"]))) * 0.3
	var job := clampf(float(glass.get("risk", 0.0)), 0.0, 1.0)
	p = p * (1.0 + job) + job * 0.3
	return clampf(p / 0.5, 0.0, 1.0)


## One word for a 0..1 break risk: SAFE, TRICKY, RISKY, DANGER.
static func risk_word(r: float) -> String:
	return RISK_WORDS[clampi(int(r * 4.0), 0, 3)]


static func risk_color(r: float) -> Color:
	return [GREEN.lightened(0.25), Color("f5c518"), ORANGE, RED][clampi(int(r * 4.0), 0, 3)]


## SNAP window (lo, hi) on the tension meter for `sc`: wide and centred when safe, narrow and
## off-centre when risky. The side alternates by score so the player cannot autopilot.
func break_target(sc: Dictionary) -> Vector2:
	var r := break_risk(sc)
	var w := lerpf(Tuning.get_f("cut.target_w_safe", TARGET_W_SAFE), Tuning.get_f("cut.target_w_risky", TARGET_W_RISKY), r)
	var idx := scores.find(sc)
	var side := -1.0 if (maxi(idx, 0) + int(sc.get("edge", 0))) % 2 == 1 else 1.0
	var c := clampf(0.5 + side * Tuning.get_f("cut.target_offset_max", TARGET_OFFSET_MAX) * r, w * 0.5, 1.0 - w * 0.5)
	return Vector2(c - w * 0.5, c + w * 0.5)


## Release quality 0..1 for tension `t` against window `win`: 1 at the window centre, PEAK_ZONE at
## its edges (no timing risk inside), falling off outside it.
static func timing_for(t: float, win: Vector2) -> float:
	var c := (win.x + win.y) * 0.5
	var hw := maxf((win.y - win.x) * 0.5, 0.001)
	var d := absf(t - c)
	if d <= hw:
		return 1.0 - (1.0 - PEAK_ZONE) * (d / hw) * (d / hw)
	return clampf(PEAK_ZONE - (d - hw) * 1.5, 0.0, PEAK_ZONE - 0.001)


func in_target(t: float) -> bool:
	return t >= target.x and t <= target.y


func in_crit(t: float) -> bool:
	return t >= crit.x and t <= crit.y


## How well score line `sc` was cut, 0..1: line accuracy times the share of it scored with the
## pressure in the band.
func score_quality(sc: Dictionary) -> float:
	var smp: Array = sc.get("samples", [])
	if smp.is_empty():
		return 0.5
	var ok := 0
	for s in smp:
		if int(s.get("st", ScoreLine.ST_OK)) == ScoreLine.ST_OK:
			ok += 1
	return clampf(ScoreLine.mean_accuracy(smp, float(cfg["tol"])) * float(ok) / smp.size(), 0.0, 1.0)


## Crit window centred in `win`: CRIT_MIN of its width for a bad score up to CRIT_MAX for a
## perfect one (tunable: cut.crit_min / cut.crit_max / cut.crit_curve).
static func crit_zone(win: Vector2, quality: float) -> Vector2:
	var f := lerpf(Tuning.get_f("cut.crit_min", CRIT_MIN), Tuning.get_f("cut.crit_max", CRIT_MAX),
		pow(clampf(quality, 0.0, 1.0), maxf(0.1, Tuning.get_f("cut.crit_curve", CRIT_CURVE))))
	var c := (win.x + win.y) * 0.5
	var hw := (win.y - win.x) * 0.5 * f
	return Vector2(c - hw, c + hw)


## Advance the simulation (called from _process; tests call it directly).
func step(dt: float) -> void:
	cfg = cfg_for(diff_id)  # live tuning
	_time += dt
	_step_fx(dt)
	match phase:
		Phase.SCORE:
			_step_score(dt)
		Phase.BREAK_TENSION:
			_step_tension(dt)
		Phase.BREAK_FX:
			_fx_timer -= dt
			if _fx_timer <= 0.0:
				_next_break()
	queue_redraw()


func _process(delta: float) -> void:
	if phase != Phase.IDLE:
		step(delta)


# --- scoring ----------------------------------------------------------------------------------

func _new_score(pts: PackedVector2Array, kind: String, edge: int, relief: bool, e: Dictionary) -> Dictionary:
	return {
		"pattern": PackedVector2Array() if relief else e.get("pattern", pts),
		"pts": pts, "length": ScoreLine.polyline_length(pts), "kind": kind, "edge": edge, "relief": relief,
		"samples": [], "s": 0.0, "done": false, "started": false, "restarts": 0, "backtracks": 0,
		"crush": 0, "gaps": [], "broken": false, "chips": [],
		"tightness": 0.0 if relief else float(e["tightness"]),
		"needs_relief": false if relief else bool(e["needs_relief"]),
		"tool": ScoreLine.TOOL_RUNNING if relief else String(e["tool"]),
	}


func _build_queue(with_relief: bool) -> void:
	scores.clear()
	for i in edges.size():
		var e: Dictionary = edges[i]
		if bool(e.get("factory", false)):
			continue  # lies on the sheet's factory edge: already straight and clean
		scores.append(_new_score(e["pts"], e["kind"], i, false, e))
		if with_relief and bool(e["needs_relief"]):
			for r in e["reliefs"]:
				scores.append(_new_score(r, "relief", i, true, e))
	cur = 0


func _step_score(dt: float) -> void:
	var drift := float(cfg["drift"])
	band_center = 0.56 + drift * sin(_time * Tuning.get_f("cut.drift_freq_slow", DRIFT_FREQ_SLOW) + _tex_phase) + drift * 0.45 * sin(_time * Tuning.get_f("cut.drift_freq_fast", DRIFT_FREQ_FAST))
	if scores.is_empty():
		return
	if bool(scores[0]["started"]):
		score_time += dt
	if simple:
		pressure = band_center  # trace-only: no pressure to manage
	if cutter_down:
		if dial_mode and not simple:
			_step_dial(dt)
		elif not simple:
			pressure = clampf(pressure + (float(cfg["rise"]) if hold else -float(cfg["decay"])) * dt, 0.0, 1.0)
		_update_feel(dt)
		var d := _last.distance_to(cutter_pos)
		speed = lerpf(speed, d / maxf(dt, 1e-4), clampf(dt * 12.0, 0.0, 1.0))
		if d > 0.0005:
			_trace(_last, cutter_pos)
		_last = cutter_pos
	else:
		pressure = maxf(0.0, pressure - 2.0 * dt)
		speed = lerpf(speed, 0.0, clampf(dt * 8.0, 0.0, 1.0))


## Dial physics for one frame, then the needle's offset from the sweet spot becomes `pressure`.
func _step_dial(dt: float) -> void:
	var sc := current_score()
	var ang := 0.0
	if not sc.is_empty():
		var t := ScoreLine.tangent_at(sc["pts"], float(sc["s"]))
		ang = t.angle()
	_dial_jump_t -= dt
	if _dial_jump_t <= 0.0:  # the sweet spot hops now and then
		_dial_jump_t = fx.randf_range(1.6, 3.2)
		_dial_jump = fx.randf_range(-0.35, 0.35)
	var target := clampf(0.45 * sin(ang) + _dial_jump + 0.06 * sin(_time * 7.3), -0.7, 0.7)
	dial_zone = lerpf(dial_zone, target, clampf(dt * 1.2, 0.0, 1.0))
	# gravity pulls the needle down to "less"; holding left pushes it back up, right pulls it down
	var push := (Tuning.get_f("cut.dial_push", DIAL_PUSH) if dial_more or hold else 0.0) - (DIAL_PULL if dial_less else 0.0)
	var grav := -Tuning.get_f("cut.dial_gravity", DIAL_GRAVITY)
	var tip := (dial_needle - dial_zone) * DIAL_TIP * float(cfg["rise"]) / 1.5
	dial_vel += (push + grav + tip + fx.randf_range(-1.0, 1.0) * DIAL_JITTER) * dt
	dial_vel *= maxf(0.0, 1.0 - DIAL_DAMP * dt)
	dial_needle += dial_vel * dt
	if absf(dial_needle) > 1.0:
		dial_needle = signf(dial_needle)
		dial_vel = -dial_vel * DIAL_BOUNCE
	var half := float(cfg["band"])
	pressure = clampf(band_center + (dial_needle - dial_zone) / DIAL_ZONE * half, 0.0, 1.0)


## Dial drawn at the cutter: a half-circle, the sweet spot wedge, the needle.
func _draw_dial(p: Vector2) -> void:
	var c := p + Vector2(0, -72)
	var rad := 46.0
	_box(Rect2(c - Vector2(rad + 10, rad + 10), Vector2(rad * 2 + 20, rad + 26)), PANEL_DARK.darkened(0.35), INK, 3.0, 6.0)
	draw_arc(c, rad, PI, TAU, 32, Color(RED, 0.8), 8.0)
	var a0 := -PI * 0.5 + (dial_zone - DIAL_ZONE) * PI * 0.5
	var a1 := -PI * 0.5 + (dial_zone + DIAL_ZONE) * PI * 0.5
	draw_arc(c, rad, a0, a1, 12, GREEN, 9.0)
	var na := -PI * 0.5 + dial_needle * PI * 0.5
	var tip := c + Vector2.from_angle(na) * (rad - 4)
	draw_line(c, tip, INK, 6.0)
	draw_line(c, tip, Color.WHITE, 3.0)
	draw_circle(c, 5, INK)
	_txt(c + Vector2(-rad - 4, 14), "less", 11, DIM)
	_txt(c + Vector2(rad - 24, 14), "more", 11, DIM)


func _trace(a: Vector2, b: Vector2) -> void:
	var n := maxi(1, ceili(a.distance_to(b) / SUBSTEP))
	for k in n:
		if phase != Phase.SCORE or not cutter_down:
			return
		_trace_point(a.lerp(b, float(k + 1) / n))


func _trace_point(q: Vector2) -> void:
	var sc := current_score()
	var pts: PackedVector2Array = sc["pts"]
	var over := speed - float(cfg["vmax"])
	if over > 0.0:
		var tan := ScoreLine.tangent_at(pts, float(sc["s"]))
		q += tan.orthogonal() * fx.randf_range(-1.0, 1.0) * minf(0.2, over * 0.04)
	var pr := ScoreLine.project_on_polyline(q, pts)
	var s: float = pr["s"]
	var dev: float = pr["dist"]
	var prev_s: float = sc["s"]
	if s < prev_s - 0.2 and dev < 0.5:
		if not _backtracking:
			sc["backtracks"] = int(sc["backtracks"]) + 1
			_flash("Never run the wheel back over a score!", RED)
		_backtracking = true
		return
	_backtracking = false
	if dev > 0.5:
		if not _off_line:
			_flash("Off the line!", RED)
		_off_line = true
		s = prev_s
	else:
		_off_line = false
		s = minf(s, prev_s + 0.3)
	var raw := ScoreLine.pressure_state(pressure, band_low(), band_high())
	var st := raw
	var graced := false
	if simple:
		st = ScoreLine.ST_OK
	elif raw != ScoreLine.ST_OK and _out_t <= pressure_grace():
		st = ScoreLine.ST_OK  # still inside the reaction grace
		graced = true
	var smp := {"s": s, "dev": dev, "pressure": pressure, "st": st, "p": q}
	if graced:
		smp["grace"] = true
	if not bool(sc["relief"]):
		var sd := ScoreLine.signed_distance(q, piece)
		smp["sd"] = sd
		smp["jdev"] = ScoreLine.judged_dev(sd, allowance, float(cfg["tol"]))
	(sc["samples"] as Array).append(smp)
	if st == ScoreLine.ST_CRUSH:
		if not _crushing:
			sc["crush"] = int(sc["crush"]) + 1
			sfx.emit("crunch")
			_shake = maxf(_shake, 0.35)
			_flash("Too hard: crushed!", RED)
		if fx.randf() < 0.5:
			(sc["chips"] as Array).append(q + Vector2(fx.randf_range(-0.05, 0.05), fx.randf_range(-0.05, 0.05)))
			_spawn_chips(q, 2, 160.0, Color(1, 1, 1))
	_crushing = st == ScoreLine.ST_CRUSH
	sc["s"] = maxf(prev_s, s)
	if float(sc["s"]) >= float(sc["length"]) - 0.05:
		_finish_score(q)


func _finish_score(q: Vector2) -> void:
	var sc := current_score()
	sc["done"] = true
	sc["s"] = sc["length"]
	sc["gaps"] = ScoreLine.find_gaps(sc["samples"], band_low())
	sfx.emit("score_done")
	cur += 1
	if cur >= scores.size():
		cutter_down = false
		_begin_break()
		return
	var nx := current_score()
	if (nx["pts"] as PackedVector2Array)[0].distance_to(q) <= Tuning.get_f("cut.continue_radius", CONTINUE_RADIUS):
		nx["started"] = true
		_flash("Corner: keep rolling", GREEN)
	else:
		cutter_down = false
		_flash("Lift, then score the %s" % ("relief line" if bool(nx["relief"]) else "next line"), ACCENT)


# --- breaking ------------------------------------------------------------------------------------

func _begin_break() -> void:
	phase = Phase.BREAK_TOOL
	_reset_feel()
	break_queue.clear()
	for i in scores.size():
		if bool(scores[i]["relief"]):
			break_queue.append(i)
	for i in scores.size():
		if not bool(scores[i]["relief"]):
			break_queue.append(i)
	bi = 0
	breaks.clear()
	if simple or break_queue.is_empty():
		# trace-only cut: every score runs out clean, no pliers, no timing, no blowouts
		for i in break_queue:
			var sc: Dictionary = scores[int(i)]
			sc["broken"] = true
			breaks.append({"score": i, "q": 1.0, "prob": 0.0, "clean": true, "tool": String(sc["tool"])})
		sfx.emit("snap")
		bi = break_queue.size()
		_next_break()
		return
	_flash("Scored! Now break them out", GREEN)


func _step_tension(dt: float) -> void:
	if tension_held:
		_thold_t += dt
		_tphase += tension_rate(_thold_t) * dt
		tension = 0.5 - 0.5 * cos(_tphase)


## Tension meter phase speed (rad/s) after holding for `held` seconds.
func tension_rate(held: float) -> float:
	return (Tuning.get_f("cut.tension_base", TENSION_BASE) + held * Tuning.get_f("cut.tension_accel", TENSION_ACCEL)) * float(cfg["qte"])


func _snap() -> void:
	var sc := current_break_score()
	var q := timing_for(tension, target)
	var prob := ScoreLine.blowout_probability(break_factors(sc, q))
	prob = clampf(prob * (1.0 + float(glass.get("risk", 0.0))), 0.0, 1.0)  # CutSafety risk from the job
	var crit_hit := in_crit(tension)
	if crit_hit:  # a crit always snaps clean
		q = 1.0
		prob = 0.0
	var blew := ScoreLine.roll_blowout(prob, rng) if not crit_hit else false
	var brk := {"score": break_queue[bi], "q": q, "prob": prob, "clean": not blew, "tool": tool, "crit": crit_hit}
	breaks.append(brk)
	sc["broken"] = true
	var pts: PackedVector2Array = sc["pts"]
	for k in 6:
		_spawn_chips(ScoreLine.point_at(pts, fx.randf() * float(sc["length"])), 3, 260.0, glass["color"])
	if blew:
		var lines := _make_crack(sc, _crack_into_piece(sc))
		if crack_hits_piece(lines):
			crack_lines = lines
			_shake = 1.0
			sfx.emit("crack")
			_flash("CRACK!  The piece blew out", RED)
			phase = Phase.CRACKED
			result = _make_result(true)
			blowout.emit(result)
			return
		# the crack ran out into the stock: the piece is fine, the offcut takes the damage
		brk["stock"] = true
		for l in lines:
			stock_cracks.append({"pts": l, "score": break_queue[bi]})
		_shake = 0.7
		sfx.emit("stock_crack")
		_flash("Blowout in the stock: the piece is fine", ORANGE)
		phase = Phase.BREAK_FX
		_fx_timer = 1.0
		return
	_shake = 0.55 if q >= PEAK_ZONE else 0.3
	sfx.emit("snap")
	_play_tink()
	if crit_hit:
		_shake = 0.7
		_flash("CRIT SNAP!", ACCENT)
		for k in 3:
			_spawn_chips(ScoreLine.point_at(pts, fx.randf() * float(sc["length"])), 4, 340.0, ACCENT)
	elif q >= 0.97:
		_flash("PERFECT SNAP!", ACCENT)
	elif q >= PEAK_ZONE:
		_flash("Clean snap", GREEN)
	else:
		_flash("Rough snap, lucky it held", ORANGE)
	phase = Phase.BREAK_FX
	_fx_timer = 0.8


func _play_tink() -> void:
	sfx.emit("tink")  # Audio stub: no sound assets yet.


func _next_break() -> void:
	bi += 1
	if bi >= break_queue.size():
		result = _make_result(false)
		phase = Phase.RESULT
		_flash("Piece out! Grade %s" % String(result["grade"]), ACCENT)
		_shake = 0.3
		for k in 14:
			_spawn_chips(ScoreLine.point_at(piece, 0.0) if piece.is_empty() else piece[fx.randi() % piece.size()], 2, 300.0, ACCENT)
		finished.emit(result)
	else:
		phase = Phase.BREAK_TOOL
		tool = ""
		tension = 0.0


## Which way a blowout crack runs: into the piece (true) or out into the stock. Relief scores sit
## in the waste, so theirs mostly run into the stock; an inside curve broken with no reliefs
## nearly always runs into the piece.
func _crack_into_piece(sc: Dictionary) -> bool:
	if force_crack_side != "":
		return force_crack_side == "piece"
	var stock_chance := Tuning.get_f("cut.stock_side_outline", STOCK_SIDE_OUTLINE)
	if bool(sc["relief"]):
		stock_chance = Tuning.get_f("cut.stock_side_relief", STOCK_SIDE_RELIEF)
	elif String(sc["kind"]) == "concave" and bool(sc["needs_relief"]) and int(relief_counts.get(int(sc["edge"]), 0)) == 0:
		stock_chance = STOCK_SIDE_NO_RELIEF
	return rng.randf() >= stock_chance


## Crack polylines (sheet frame) from a blowout on `sc`: the main run plus small branches.
## into_piece: it heads into the pattern; else away from it, out across the stock.
func _make_crack(sc: Dictionary, into_piece := true) -> Array:
	var out: Array = []
	var pts: PackedVector2Array = sc["pts"]
	var relief := bool(sc["relief"])
	var s := float(sc["length"]) * (fx.randf_range(0.02, 0.08) if relief and into_piece else fx.randf_range(0.35, 0.65))
	var p := ScoreLine.point_at(pts, s)
	var n := ScoreLine.tangent_at(pts, s).orthogonal()
	var reach := allowance + 0.12
	if into_piece:
		if not Geometry2D.is_point_in_polygon(p + n * reach, piece):
			n = -n
		if not Geometry2D.is_point_in_polygon(p + n * reach, piece):
			n = (_centroid(piece) - p).normalized()
		var main := _jagged(p, n, 9)
		out.append(main)
		if main.size() > 4:
			out.append(_jagged(main[3], n.rotated(0.9), 4))
			out.append(_jagged(main[main.size() / 2 + 1], n.rotated(-0.8), 3))
		return out
	if relief:
		if fx.randf() < 0.5:
			n = -n
	elif Geometry2D.is_point_in_polygon(p + n * reach, piece):
		n = -n
	var run := _jagged_out(p, n, 7)
	out.append(run)
	if run.size() > 3:
		out.append(_jagged_out(run[2], n.rotated(0.8 if fx.randf() < 0.5 else -0.8), 3))
	return out


## Jagged crack heading out across the stock: stops at the blank's edge; if it wanders into the
## piece the point is kept and it stops there (the piece then counts as hit).
func _jagged_out(from: Vector2, dir: Vector2, segs: int) -> PackedVector2Array:
	var out := PackedVector2Array([from])
	var p := from
	for k in segs:
		var d := dir.rotated(fx.randf_range(-0.5, 0.5))
		var np := p + d * fx.randf_range(0.2, 0.45)
		if not sheet.has_point(np):
			np = p + d * minf(ScoreLine.ray_to_rect(p, d, sheet), 0.45) if sheet.has_point(p) else np
			out.append(np)
			break
		out.append(np)
		p = np
		if Geometry2D.is_point_in_polygon(np, piece):
			break
	return out


## True when any crack line reaches the pattern (the piece itself).
func crack_hits_piece(lines: Array) -> bool:
	for l in lines:
		var pl: PackedVector2Array = l
		for q in pl:
			if Geometry2D.is_point_in_polygon(q, piece):
				return true
		if pl.size() >= 2 and not Geometry2D.intersect_polyline_with_polygon(pl, piece).is_empty():
			return true
	return false


func _jagged(from: Vector2, dir: Vector2, segs: int) -> PackedVector2Array:
	var out := PackedVector2Array([from])
	var p := from
	for k in segs:
		var d := dir.rotated(fx.randf_range(-0.6, 0.6))
		var np := p + d * fx.randf_range(0.18, 0.42)
		if not Geometry2D.is_point_in_polygon(np, piece) and k > 0:
			break
		out.append(np)
		p = np
	return out


func _make_result(cracked: bool, extra := {}) -> Dictionary:
	var all_samples: Array = []
	var restarts := 0
	var backtracks := 0
	var crush := 0
	var gap_in := 0.0
	var total_len := 0.0
	for sc in scores:
		all_samples.append_array(sc["samples"])
		restarts += int(sc["restarts"])
		backtracks += int(sc["backtracks"])
		crush += int(sc["crush"])
		var gaps: Array = sc["gaps"] if bool(sc["done"]) else ScoreLine.find_gaps(sc["samples"], band_low())
		gap_in += ScoreLine.gap_length(gaps)
		total_len += float(sc["length"])
	var par := total_len / 1.6 + 2.0 * scores.size()
	var r := ScoreLine.compute_score({
		"accuracy": ScoreLine.mean_accuracy(all_samples, float(cfg["tol"])), "restarts": restarts,
		"backtracks": backtracks, "crush": crush, "breaks": breaks, "time": score_time, "par": par,
	})
	var min_q := 1.0
	for b in breaks:
		min_q = minf(min_q, float(b["q"]))
	var judge := judge_outline()
	var pen := Tuning.get_f("score.cut_proud", PROUD_PENALTY) * float(judge["proud_frac"]) \
		+ Tuning.get_f("score.cut_undercut", UNDERCUT_PENALTY) * float(judge["undercut_frac"]) \
		+ Tuning.get_f("score.cut_undercut_flaw", UNDERCUT_FLAW_PENALTY) * (judge["undercuts"] as Array).size()
	if pen > 0.0:
		r["total"] = snappedf(clampf(float(r["total"]) - pen, 0.0, 100.0), 0.1)
		r["grade"] = ScoreLine.grade_for(float(r["total"]))
	var crits := breaks.filter(func(b: Dictionary) -> bool: return bool(b.get("crit", false))).size()
	if crits > 0:
		r["total"] = snappedf(clampf(float(r["total"]) + Tuning.get_f("score.crit_bonus", CRIT_BONUS) * crits, 0.0, 100.0), 0.1)
		r["grade"] = ScoreLine.grade_for(float(r["total"]))
	r["crits"] = crits
	var stock_lines: Array = []
	for c in stock_cracks:
		stock_lines.append(c["pts"])
	r.merge({
		"cracked": cracked, "restarts": restarts, "backtracks": backtracks, "crush": crush,
		"gap_in": snappedf(gap_in, 0.01), "time": snappedf(score_time, 0.1), "par": snappedf(par, 0.1),
		"relief_needed": relief_needed, "relief_used": relief_used, "relief_ok": relief_used or not relief_needed,
		"relief_count": relief_total(),
		"min_timing": min_q if not breaks.is_empty() else 0.0, "difficulty": diff_id,
		"glass": glass.duplicate(), "piece": piece, "repaired": false, "repair_quality": "",
		"simple": simple, "allowance": allowance, "instance_id": instance_id,
		"undercut_frac": snappedf(float(judge["undercut_frac"]), 0.001), "proud_frac": snappedf(float(judge["proud_frac"]), 0.001),
		"undercut_flaws": (judge["undercuts"] as Array).size(), "allowance_penalty": snappedf(pen, 0.1),
		"stock_cracks": breaks.filter(func(b: Dictionary) -> bool: return bool(b.get("stock", false))).size(),
		"stock_crack_lines": stock_lines,
	}, true)
	if cracked:
		r["grade"] = "C"
	cut_geom = build_cut_geometry(cracked, bool(extra.get("repaired", false)), String(extra.get("repair_quality", "")), judge)
	r.merge(cut_geom, true)
	r["perfect"] = ScoreLine.is_perfect(r)
	return r


## Judges every outline sample by its signed distance from the pattern line (see
## ScoreLine.allowance_zone). {undercut_frac, proud_frac, undercuts: [{type: "undercut", pos,
## size (run length, in), depth (in)}]}.
func judge_outline() -> Dictionary:
	var n := 0
	var n_under := 0
	var n_proud := 0
	var flaws: Array = []
	var tol := float(cfg["tol"])
	for sc in scores:
		if bool(sc["relief"]):
			continue
		var run: Array = []
		var smp: Array = sc["samples"]
		for i in smp.size() + 1:
			var zone := "ok"
			if i < smp.size():
				var x: Dictionary = smp[i]
				if not x.has("sd") or float(x["dev"]) > 0.5:
					continue
				n += 1
				zone = ScoreLine.allowance_zone(float(x["sd"]), allowance, tol)
				if zone == "proud":
					n_proud += 1
				elif zone == "undercut":
					n_under += 1
					run.append(x)
			if zone != "undercut" and not run.is_empty():
				var deepest: Dictionary = run[0]
				for y in run:
					if float(y["sd"]) < float(deepest["sd"]):
						deepest = y
				var length := absf(float(run[run.size() - 1]["s"]) - float(run[0]["s"]))
				flaws.append({"type": "undercut", "pos": deepest["p"], "size": snappedf(maxf(length, SUBSTEP), 0.001),
					"depth": snappedf(-float(deepest["sd"]), 0.001), "score": scores.find(sc)})
				run.clear()
	return {"undercut_frac": float(n_under) / n if n > 0 else 0.0, "proud_frac": float(n_proud) / n if n > 0 else 0.0,
		"undercuts": flaws, "samples": n}


## The piece as it came off the sheet (sheet frame): the outline score traces joined in edge
## order (factory edges follow the sheet edge), clipped to the blank; the face overlapping the
## pattern most is the piece. Returns {cut_poly, score_poly, edge_tags, flaws, cracks}.
func build_cut_geometry(cracked := false, repaired := false, repair_q := "", judge: Dictionary = {}) -> Dictionary:
	var loop := PackedVector2Array()
	var chips: Array = []
	for i in edges.size():
		var e: Dictionary = edges[i]
		if bool(e.get("factory", false)):
			for p in e["pattern"]:
				loop.append(_snap_to_rect(p, factory_rect))
			continue
		var sc: Dictionary = {}
		for x in scores:
			if int(x["edge"]) == i and not bool(x["relief"]):
				sc = x
		var pts := PackedVector2Array()
		if not sc.is_empty():
			var last := Vector2.INF
			for smp in sc["samples"]:
				if float(smp["dev"]) <= 0.5:
					var q: Vector2 = smp["p"]
					if last == Vector2.INF or last.distance_to(q) >= SUBSTEP * 0.9:
						pts.append(q)
						last = q
			for ch in sc["chips"]:
				chips.append(ch)
		if pts.size() < 2:
			pts = e["pts"]
		loop.append_array(pts)
	loop = ScoreLine.clean_polygon(loop)
	var cut_poly := score_poly.duplicate() if score_poly.size() >= 3 else piece.duplicate()
	if loop.size() >= 3:
		var best := -1.0
		for face in Geometry2D.intersect_polygons(loop, _rect_poly(sheet)):
			if Geometry2D.is_polygon_clockwise(face) != Geometry2D.is_polygon_clockwise(loop) and false:
				continue
			var ov := 0.0
			for x in Geometry2D.intersect_polygons(face, piece):
				ov += absf(ScoreLine.signed_area(x))
			if ov > best:
				best = ov
				cut_poly = face
	var tags := PackedStringArray()
	var nv := cut_poly.size()
	for i in nv:
		var a := cut_poly[i]
		var b := cut_poly[(i + 1) % nv]
		var tag := "scored"
		if factory_rect.has_area() and _on_factory(PackedVector2Array([a, b])):
			tag = "factory"
		else:
			for ch in chips:
				if Geometry2D.get_closest_point_to_segment(ch, a, b).distance_to(ch) <= 0.08:
					tag = "chipped"
					break
		tags.append(tag)
	var flaws: Array = []
	for f in judge.get("undercuts", []):
		flaws.append(f)
	for ch in chips:
		flaws.append({"type": "chip", "pos": ch, "size": 0.03})
	var cracks: Array = []
	if cracked or repaired:
		for cl in crack_lines:
			var pl: PackedVector2Array = cl
			if pl.size() < 2:
				continue
			var f := {"type": "repair" if repaired else "crack", "pos": ScoreLine.point_at(pl, ScoreLine.polyline_length(pl) * 0.5),
				"size": snappedf(ScoreLine.polyline_length(pl), 0.001)}
			if repaired:
				f["quality"] = repair_q
				cracks.append(pl)
			flaws.append(f)
	return {"cut_poly": cut_poly, "score_poly": score_poly, "pattern_poly": piece, "edge_tags": tags, "flaws": flaws, "cracks": cracks}


static func _snap_to_rect(p: Vector2, r: Rect2) -> Vector2:
	if not r.has_area():
		return p
	var d := [absf(p.x - r.position.x), absf(p.x - r.end.x), absf(p.y - r.position.y), absf(p.y - r.end.y)]
	var k := 0
	for i in 4:
		if d[i] < d[k]:
			k = i
	match k:
		0: return Vector2(r.position.x, p.y)
		1: return Vector2(r.end.x, p.y)
		2: return Vector2(p.x, r.position.y)
		_: return Vector2(p.x, r.end.y)


# --- input -----------------------------------------------------------------------------------------

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		_mouse = (event as InputEventMouseMotion).position
		if phase == Phase.SCORE:
			cutter_move(to_in(_mouse))
		elif phase == Phase.REPAIR:
			repair_drag_move(to_in(_mouse))
		_update_mouse_mode()
		queue_redraw()
	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		_mouse = mb.position
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				for b in _buttons:
					if (b["rect"] as Rect2).has_point(mb.position):
						_on_button(String(b["id"]))
						accept_event()
						return
				if phase == Phase.SCORE and dial_mode and cutter_down:
					dial_more = true  # dial: the line is already running, left = more pressure
				elif phase == Phase.SCORE:
					cutter_move(to_in(mb.position))
					cutter_press(to_in(mb.position))
				elif phase == Phase.BREAK_TENSION:
					tension_hold(true)
				elif phase == Phase.REPAIR:
					repair_drag_start(to_in(mb.position))
			else:
				if phase == Phase.SCORE and dial_mode:
					dial_more = false  # dial: letting go never lifts the cutter
				elif phase == Phase.SCORE:
					cutter_release()
				elif phase == Phase.BREAK_TENSION:
					tension_hold(false)
				elif phase == Phase.REPAIR:
					repair_drag_end(to_in(mb.position))
		elif mb.button_index == MOUSE_BUTTON_RIGHT and phase == Phase.SCORE and dial_mode:
			dial_less = mb.pressed
		elif mb.button_index == MOUSE_BUTTON_RIGHT and phase == Phase.SCORE:
			set_pressure_held(mb.pressed)
		elif mb.button_index == MOUSE_BUTTON_RIGHT and mb.pressed and phase == Phase.REPAIR:
			repair_undo()
		accept_event()


func _unhandled_input(event: InputEvent) -> void:
	if phase == Phase.IDLE or not is_visible_in_tree() or not (event is InputEventKey):
		return
	var k := event as InputEventKey
	if k.echo:
		return
	var handled := true
	match k.keycode:
		KEY_SPACE:
			if phase == Phase.SCORE:
				set_pressure_held(k.pressed)
			elif phase == Phase.BREAK_TENSION:
				tension_hold(k.pressed)
		KEY_1:
			if k.pressed:
				choose_tool(ScoreLine.TOOL_RUNNING)
		KEY_2:
			if k.pressed:
				choose_tool(ScoreLine.TOOL_GROZING)
		KEY_R:
			if k.pressed:
				if phase == Phase.RELIEF:
					choose_relief(true)
				elif phase == Phase.RESULT or phase == Phase.CRACKED or phase == Phase.REPAIR:
					recut()
		KEY_S:
			if k.pressed and phase == Phase.RELIEF:
				choose_relief(false)
		KEY_ENTER, KEY_KP_ENTER:
			if k.pressed:
				if phase == Phase.RELIEF:
					choose_relief(true)
				elif phase == Phase.REPAIR:
					repair_finish()
				elif phase == Phase.RESULT or phase == Phase.CRACKED:
					_on_button("done")
		KEY_EQUAL, KEY_KP_ADD, KEY_UP, KEY_PLUS:
			if k.pressed:
				relief_more()
		KEY_MINUS, KEY_KP_SUBTRACT, KEY_DOWN:
			if k.pressed:
				relief_less()
		KEY_BACKSPACE:
			if k.pressed:
				repair_undo()
		KEY_G:
			if k.pressed:
				set_gauge_enabled(not gauge_enabled)
		KEY_K:
			if k.pressed and phase == Phase.CRACKED:
				_on_button("kintsugi")
		KEY_ESCAPE:
			if k.pressed:
				cancelled.emit()
		_:
			handled = false
	if handled:
		get_viewport().set_input_as_handled()


func _on_button(id: String) -> void:
	match id:
		"relief_yes":
			choose_relief(true)
		"relief_no":
			choose_relief(false)
		"relief_more":
			relief_more()
		"relief_less":
			relief_less()
		"seal":
			repair_finish()
		"undo":
			repair_undo()
		"tool_running":
			choose_tool(ScoreLine.TOOL_RUNNING)
		"tool_grozing":
			choose_tool(ScoreLine.TOOL_GROZING)
		"again", "recut":
			recut()
		"kintsugi", "repair":
			begin_repair()
		"gauge":
			set_gauge_enabled(not gauge_enabled)
		"done":
			dismissed.emit(result)
			if autostart_demo:
				recut()


func _update_mouse_mode() -> void:
	var want_hide := phase == Phase.SCORE and _board.has_point(_mouse)
	if want_hide != _hid_mouse:
		_hid_mouse = want_hide
		Input.mouse_mode = Input.MOUSE_MODE_HIDDEN if want_hide else Input.MOUSE_MODE_VISIBLE


# --- fx ----------------------------------------------------------------------------------------------

func _flash(text: String, color: Color) -> void:
	_msg = text
	_msg_color = color
	_msg_t = 1.8


func _spawn_chips(at_in: Vector2, n: int, power: float, color: Color) -> void:
	var at := to_px(at_in)
	for k in n:
		var a := fx.randf_range(-PI, 0.0)
		_particles.append({
			"p": at, "v": Vector2(cos(a), sin(a)) * fx.randf_range(0.3, 1.0) * power,
			"life": fx.randf_range(0.5, 0.9), "max": 0.9, "rot": fx.randf() * TAU, "rs": fx.randf_range(-12, 12),
			"size": fx.randf_range(3.0, 7.0), "color": color.lerp(Color.WHITE, fx.randf_range(0.2, 0.7)),
			"spark": fx.randf() < 0.35,
		})


func _step_fx(dt: float) -> void:
	_shake = maxf(0.0, _shake - dt * 2.2)
	if phase == Phase.RESULT or phase == Phase.CRACKED:
		_result_t += dt
	else:
		_result_t = 0.0
	_msg_t = maxf(0.0, _msg_t - dt)
	var keep: Array = []
	for p in _particles:
		p["life"] = float(p["life"]) - dt
		if float(p["life"]) <= 0.0:
			continue
		p["v"] = (p["v"] as Vector2) + Vector2(0, 900.0 * dt)
		p["p"] = (p["p"] as Vector2) + (p["v"] as Vector2) * dt
		p["rot"] = float(p["rot"]) + float(p["rs"]) * dt
		keep.append(p)
	_particles = keep


func _make_texture() -> void:
	_streaks.clear()
	_specks.clear()
	var tex := String(glass.get("texture", "smooth"))
	var gd := deg_to_rad(float(glass.get("grain_deg", 0.0)))
	var dir := Vector2(cos(gd), sin(gd))
	var nrm := dir.orthogonal()
	var c := sheet.get_center()
	var span := sheet.size.length()
	_tex_phase = fx.randf() * TAU
	var n_streak := 26 if tex == "streaky" else (14 if tex == "wispy" or tex == "opal" else 7)
	for i in n_streak:
		var off := fx.randf_range(-0.5, 0.5) * span
		var o := c + nrm * off
		var wav := fx.randf_range(0.05, 0.25)
		var pts := PackedVector2Array()
		for k in 25:
			var t := (float(k) / 24.0 - 0.5) * span
			pts.append(o + dir * t + nrm * sin(t * fx.randf_range(0.6, 1.0) + off) * wav)
		var light := fx.randf() < 0.55
		_streaks.append({"pts": pts, "w": fx.randf_range(0.04, 0.22),
			"c": Color(1, 1, 1, fx.randf_range(0.06, 0.16)) if light else Color(0, 0, 0.1, fx.randf_range(0.05, 0.12))})
	var n_speck := 220 if tex == "granite" or tex == "seedy" else 60
	for i in n_speck:
		_specks.append({"p": Vector2(fx.randf_range(sheet.position.x, sheet.end.x), fx.randf_range(sheet.position.y, sheet.end.y)),
			"s": fx.randf_range(1.0, 3.0), "c": Color(1, 1, 1, fx.randf_range(0.12, 0.35))})


# --- geometry helpers -------------------------------------------------------------------------------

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
	if sheet.has_area():
		_sc = minf(_board.size.x / sheet.size.x, _board.size.y / sheet.size.y) * 0.86
		_org = _board.get_center() - sheet.size * _sc * 0.5 - sheet.position * _sc


func to_px(p: Vector2) -> Vector2:
	return _org + p * _sc


func to_in(px: Vector2) -> Vector2:
	return (px - _org) / _sc


func _px_poly(poly: PackedVector2Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for p in poly:
		out.append(to_px(p))
	return out


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		_layout()


# --- drawing -------------------------------------------------------------------------------------------

func _draw() -> void:
	_layout()
	_buttons.clear()
	draw_rect(Rect2(Vector2.ZERO, size), BENCH)
	if phase == Phase.IDLE:
		return
	var off := Vector2(fx.randf_range(-1, 1), fx.randf_range(-1, 1)) * _shake * _shake * 14.0
	draw_set_transform(off)
	_draw_mat()
	_draw_sheet()
	_draw_lines_on_glass()
	_draw_scores()
	_draw_guides()
	_draw_stock_cracks()
	_draw_crack()
	if phase == Phase.REPAIR:
		_draw_repair()
	_draw_particles()
	draw_set_transform(Vector2.ZERO)
	_draw_title()
	_draw_hud()
	_draw_hint()
	match phase:
		Phase.RELIEF:
			_draw_relief_card()
		Phase.BREAK_TOOL, Phase.BREAK_TENSION, Phase.BREAK_FX:
			_draw_break_card()
		Phase.RESULT:
			_draw_grade_stamp()
	_draw_flash()
	if phase == Phase.SCORE:
		_draw_cutter()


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


func _chunky_polyline(pts: PackedVector2Array, col: Color, w: float, closed := false) -> void:
	if pts.size() < 2:
		return
	var p := pts
	if closed:
		p = pts.duplicate()
		p.append(pts[0])
	draw_polyline(p, col, w, false)
	var r := w * 0.5
	for q in p:
		draw_circle(q, r, col)


func _draw_mat() -> void:
	_box(_board, MAT, INK, 3.0, 0.0)
	var step := _sc
	if step < 8.0:
		return
	var x0 := _org.x + ceilf((_board.position.x - _org.x) / step) * step
	var i := 0
	var x := x0
	while x < _board.end.x:
		draw_line(Vector2(x, _board.position.y + 2), Vector2(x, _board.end.y - 2), Color(1, 1, 1, 0.07), 1.0)
		x += step * 0.5
		i += 1
	var y := _org.y + ceilf((_board.position.y - _org.y) / step) * step
	while y < _board.end.y:
		draw_line(Vector2(_board.position.x + 2, y), Vector2(_board.end.x - 2, y), Color(1, 1, 1, 0.07), 1.0)
		y += step * 0.5
	# ruler ticks along the top
	x = x0
	var n := int(floor((x0 - _org.x) / step + 0.5))
	while x < _board.end.x - 10:
		draw_line(Vector2(x, _board.position.y + 2), Vector2(x, _board.position.y + 12), Color(1, 1, 1, 0.35), 2.0)
		_txt(Vector2(x + 3, _board.position.y + 22), str(n), 11, Color(1, 1, 1, 0.35))
		x += step
		n += 1


func _sheet_px() -> Rect2:
	return Rect2(to_px(sheet.position), sheet.size * _sc)


func _draw_sheet() -> void:
	var sr := _sheet_px()
	var gcol: Color = glass["color"]
	# printed pattern paper, peeking out under the glass
	var paper := sr.grow(0.22 * _sc)
	paper.position += Vector2(-0.12, 0.1) * _sc
	draw_rect(Rect2(paper.position + Vector2(6, 6), paper.size), Color(0, 0, 0, 0.35))
	draw_rect(paper, PAPER)
	draw_rect(paper, Color(INK, 0.5), false, 2.0)
	var lw := maxf(5.0, 0.075 * _sc)
	var ppx := _px_poly(piece)
	# neighbouring pattern lines (other pieces of the panel)
	var c := _centroid(piece)
	for k in piece.size():
		if not _is_corner(k):
			continue
		var p := piece[k]
		var d := (p - c).normalized()
		var a := to_px(p)
		var far := a + d * minf(ScoreLine.ray_to_rect(a, d, paper), 4000.0)
		draw_line(a, far, Color(INK, 0.55), lw * 0.6)
	_chunky_polyline(ppx, INK, lw, true)
	if String(glass.get("piece_label", "")) != "":
		_txt(to_px(c) + Vector2(-40, 14), String(glass["piece_label"]), int(0.5 * _sc), Color(INK, 0.55), HORIZONTAL_ALIGNMENT_CENTER, 80)
	# glass
	draw_rect(Rect2(sr.position + Vector2(10, 10), sr.size), Color(0, 0, 0, 0.3))
	var lifted := phase == Phase.RESULT
	draw_rect(sr, Color(gcol, 0.52))
	for st in _streaks:
		for pp in Geometry2D.intersect_polyline_with_polygon(_px_poly(st["pts"]), _rect_poly(sr.grow(-3))):
			if (pp as PackedVector2Array).size() >= 2:
				draw_polyline(pp, st["c"], maxf(2.0, float(st["w"]) * _sc))
	for sp in _specks:
		var q := to_px(sp["p"])
		var s: float = sp["s"]
		draw_rect(Rect2(q, Vector2(s, s)), sp["c"])
	# cel sheen + bevel
	var sh := PackedVector2Array([sr.position + Vector2(sr.size.x * 0.18, 0), sr.position + Vector2(sr.size.x * 0.34, 0),
		sr.position + Vector2(sr.size.x * 0.12, sr.size.y), sr.position + Vector2(-sr.size.x * 0.04, sr.size.y)])
	var shc := _clip_poly_to_rect(sh, sr)
	if shc.size() >= 3:
		draw_colored_polygon(shc, Color(1, 1, 1, 0.07))
	draw_rect(Rect2(sr.position, Vector2(sr.size.x, 4)), Color(1, 1, 1, 0.35))
	draw_rect(Rect2(sr.position, Vector2(4, sr.size.y)), Color(1, 1, 1, 0.25))
	draw_rect(Rect2(Vector2(sr.position.x, sr.end.y - 5), Vector2(sr.size.x, 5)), Color(0, 0, 0, 0.25))
	draw_rect(Rect2(Vector2(sr.end.x - 5, sr.position.y), Vector2(5, sr.size.y)), Color(0, 0, 0, 0.2))
	draw_rect(sr, INK, false, 4.0)
	_draw_grain_arrow(sr)
	if lifted:
		draw_rect(sr, Color(INK, 0.5))
		_draw_lifted_piece()


func _is_corner(k: int) -> bool:
	for e in edges:
		var pts: PackedVector2Array = e["pts"]
		if pts[0].distance_to(piece[k]) < 1e-4:
			return true
	return false


func _rect_poly(r: Rect2) -> PackedVector2Array:
	return PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)])


func _clip_poly_to_rect(poly: PackedVector2Array, r: Rect2) -> PackedVector2Array:
	var rp := PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)])
	var res := Geometry2D.intersect_polygons(poly, rp)
	return res[0] if res.size() > 0 else PackedVector2Array()


func _draw_lifted_piece() -> void:
	var gcol: Color = glass["color"]
	var lift := Vector2(-6, -10)
	var shape: PackedVector2Array = cut_geom.get("cut_poly", piece)
	var ppx := _px_poly(shape if shape.size() >= 3 else piece)
	var sh := ppx.duplicate()
	for i in sh.size():
		sh[i] += Vector2(10, 12)
	draw_colored_polygon(sh, Color(0, 0, 0, 0.5))
	var up := ppx.duplicate()
	for i in up.size():
		up[i] += lift
	draw_colored_polygon(up, PAPER)
	draw_colored_polygon(up, Color(gcol, 0.78))
	for st in _streaks:
		var pl: PackedVector2Array = _px_poly(st["pts"])
		for i in pl.size():
			pl[i] += lift
		for seg in Geometry2D.intersect_polyline_with_polygon(pl, up):
			if (seg as PackedVector2Array).size() >= 2:
				draw_polyline(seg, st["c"], maxf(2.0, float(st["w"]) * _sc))
	_chunky_polyline(up, INK, 5.0, true)
	# rim highlight on the upper-left of each edge
	for i in up.size():
		var a := up[i]
		var b := up[(i + 1) % up.size()]
		var nrm := (b - a).orthogonal().normalized()
		if nrm.y > 0.3 or nrm.x > 0.3:
			continue
		draw_line(a - nrm * 4.0, b - nrm * 4.0, Color(1, 1, 1, 0.45), 2.0)


func _draw_grain_arrow(sr: Rect2) -> void:
	var gd := deg_to_rad(float(glass.get("grain_deg", 0.0)))
	var dir := Vector2(cos(gd), sin(gd))
	var c := Vector2(sr.end.x - 70, sr.end.y - 26)
	var a := c - dir * 44
	var b := c + dir * 44
	var nrm := dir.orthogonal()
	for ps in 2:
		var col := INK if ps == 0 else Color(1, 1, 1, 0.85)
		var w := 7.0 if ps == 0 else 3.0
		draw_line(a, b, col, w)
		var head := PackedVector2Array([b + dir * (6 if ps == 0 else 2), b - dir * 12 + nrm * (10 if ps == 0 else 7), b - dir * 12 - nrm * (10 if ps == 0 else 7)])
		draw_colored_polygon(head, col)
	_txt(c + Vector2(-60, -12), "GRAIN", 12, Color(1, 1, 1, 0.9), HORIZONTAL_ALIGNMENT_CENTER, 120, 4)


func _draw_scores() -> void:
	for sc in scores:
		var smp: Array = sc["samples"]
		if bool(sc["broken"]):
			var bp := _px_poly(sc["pts"])
			draw_polyline(bp, INK, 4.0)
			var hp := bp.duplicate()
			for i in hp.size():
				hp[i] += Vector2(-1.5, -1.5)
			draw_polyline(hp, Color(1, 1, 1, 0.9), 1.5)
			continue
		for i in range(1, smp.size()):
			var a := to_px(smp[i - 1]["p"])
			var b := to_px(smp[i]["p"])
			if a.distance_to(b) > 0.3 * _sc:
				continue
			match int(smp[i]["st"]):
				ScoreLine.ST_OK:
					draw_line(a + Vector2(1.5, 1.5), b + Vector2(1.5, 1.5), Color(0, 0, 0, 0.45), 4.0)
					draw_line(a, b, Color(0.96, 0.98, 1.0), 2.5)
				ScoreLine.ST_LIGHT:
					if (i / 2) % 2 == 0:
						draw_line(a, b, Color(1, 1, 1, 0.5), 1.5)
				ScoreLine.ST_CRUSH:
					draw_line(a + Vector2(1.5, 1.5), b + Vector2(1.5, 1.5), Color(0, 0, 0, 0.5), 6.0)
					draw_line(a, b, Color.WHITE, 4.0)
		for ch in sc["chips"]:
			_sparkle(to_px(ch), 4.0 + 2.0 * sin(_time * 9.0 + (ch as Vector2).x * 40.0), Color.WHITE)


func _sparkle(p: Vector2, r: float, col: Color) -> void:
	draw_colored_polygon(PackedVector2Array([p + Vector2(0, -r * 1.6), p + Vector2(r * 0.35, -r * 0.35), p + Vector2(r * 1.6, 0),
		p + Vector2(r * 0.35, r * 0.35), p + Vector2(0, r * 1.6), p + Vector2(-r * 0.35, r * 0.35), p + Vector2(-r * 1.6, 0),
		p + Vector2(-r * 0.35, -r * 0.35)]), col)


func _dashed(pts: PackedVector2Array, col: Color, w: float, dash := 12.0) -> void:
	for i in pts.size() - 1:
		draw_dashed_line(pts[i], pts[i + 1], col, w, dash)


func _draw_guides() -> void:
	var pulse := 0.5 + 0.5 * sin(_time * 5.0)
	# grease-pencil relief marks
	for sc in scores:
		if bool(sc["relief"]) and not bool(sc["broken"]):
			_dashed(_px_poly(sc["pts"]), Color(MARKER, 0.9), 4.0, 14.0)
	match phase:
		Phase.RELIEF:
			for e in edges:
				if bool(e["needs_relief"]):
					_chunky_polyline(_px_poly(e["pts"]), Color(ORANGE, 0.35 + 0.35 * pulse), 14.0)
					for r in e["reliefs"]:
						_dashed(_px_poly(r), Color(MARKER, 0.35 + 0.5 * pulse), 4.0, 10.0)
					var mid := to_px(ScoreLine.point_at(e["pts"], float(e["length"]) * 0.5))
					_warn_badge(mid + Vector2(0, -34 - 4 * pulse), 17.0)
		Phase.SCORE:
			var sc := current_score()
			if sc.is_empty():
				return
			var pts: PackedVector2Array = sc["pts"]
			var rem := ScoreLine.sub_polyline(pts, float(sc["s"]), float(sc["length"]))
			var corridor := maxf(6.0, 2.0 * float(cfg["tol"]) * _sc)
			_chunky_polyline(_px_poly(rem), Color(ACCENT, 0.22 + 0.12 * pulse), corridor + 8.0)
			_chunky_polyline(_px_poly(rem), Color(ACCENT, 0.35), corridor)
			for k in range(cur + 1, scores.size()):
				var nx: Dictionary = scores[k]
				var p0 := to_px((nx["pts"] as PackedVector2Array)[0])
				draw_circle(p0, 11, INK)
				draw_circle(p0, 8, Color(DIM, 0.8))
				_txt(p0 + Vector2(-10, 5), str(k + 1), 12, INK, HORIZONTAL_ALIGNMENT_CENTER, 20)
			if not cutter_down:
				var a := to_px(cutter_anchor())
				var tan := ScoreLine.tangent_at(pts, float(sc["s"]))
				draw_arc(a, 16 + 5 * pulse, 0, TAU, 28, INK, 7.0)
				draw_arc(a, 16 + 5 * pulse, 0, TAU, 28, ACCENT, 3.5)
				var tip := a + tan * (40 + 6 * pulse)
				var nrm := tan.orthogonal()
				draw_line(a + tan * 22, tip, INK, 7)
				draw_colored_polygon(PackedVector2Array([tip + tan * 12, tip + nrm * 10, tip - nrm * 10]), INK)
				draw_line(a + tan * 22, tip, ACCENT, 3)
				draw_colored_polygon(PackedVector2Array([tip + tan * 7, tip + nrm * 6, tip - nrm * 6]), ACCENT)
				_txt(a + Vector2(-60, -30), "START" if not bool(sc["started"]) else "RESUME", 13, ACCENT, HORIZONTAL_ALIGNMENT_CENTER, 120, 5)
		Phase.BREAK_TOOL, Phase.BREAK_TENSION:
			var bs := current_break_score()
			if not bs.is_empty():
				var bp := _px_poly(bs["pts"])
				_chunky_polyline(bp, Color(ACCENT, 0.3 + 0.3 * pulse), 16.0)
				_chunky_polyline(bp, Color(1, 1, 1, 0.95), 3.0)
				if phase == Phase.BREAK_TENSION and tension_held:
					var pts2: PackedVector2Array = bs["pts"]
					for k in 5:
						var s := float(bs["length"]) * (float(k) + 0.5) / 5.0
						var p := to_px(ScoreLine.point_at(pts2, s))
						var n2 := ScoreLine.tangent_at(pts2, s).orthogonal()
						var j := tension * 7.0
						draw_line(p - n2 * j, p + n2 * j, Color(1, 1, 1, 0.7 * tension), 2.0)


func _warn_badge(c: Vector2, r: float) -> void:
	var tri := PackedVector2Array([c + Vector2(0, -r * 1.2), c + Vector2(r * 1.2, r * 0.9), c + Vector2(-r * 1.2, r * 0.9)])
	var big := PackedVector2Array()
	for p in tri:
		big.append(c + (p - c) * 1.35)
	draw_colored_polygon(big, INK)
	draw_colored_polygon(tri, ORANGE)
	_txt(c + Vector2(-10, r * 0.75), "!", int(r * 1.3), INK, HORIZONTAL_ALIGNMENT_CENTER, 20)


func _draw_crack() -> void:
	if bool(result.get("repaired", false)):
		_draw_seam()
		return
	for cl in crack_lines:
		var pl := _px_poly(cl)
		if pl.size() < 2:
			continue
		draw_polyline(pl, INK, 7.0)
		draw_polyline(pl, Color.WHITE, 2.5)
		for p in pl:
			draw_rect(Rect2(p - Vector2(2, 2), Vector2(4, 4)), Color.WHITE)


## Finished repair seam: gold for great, brass for good, rough grey for bad.
func _draw_seam() -> void:
	var q := String(result.get("repair_quality", "good"))
	var col: Color = {"great": SEAM_GOLD, "good": Color("b8955a"), "bad": Color("8d8f96")}.get(q, SEAM_GOLD)
	var w := 4.0 if q == "great" else (3.5 if q == "good" else 5.0)
	for cl in crack_lines:
		var pl := _px_poly(cl)
		if pl.size() < 2:
			continue
		draw_polyline(pl, INK, w + 3.0)
		draw_polyline(pl, col, w)
		if q == "great":
			draw_polyline(pl, Color(1, 0.95, 0.75, 0.7), 1.2)
	if q == "great" and not crack_lines.is_empty() and (crack_lines[0] as PackedVector2Array).size() > 0:
		var cl0: PackedVector2Array = crack_lines[0]
		_sparkle(to_px(cl0[cl0.size() / 2]), 4.0 + 1.5 * sin(_time * 6.0), Color(1, 1, 0.85))


## Repair guides: crack samples light up gold where covered, laid segments as gold bars, the
## live drag as a dashed line.
func _draw_repair() -> void:
	var tol := repair_tol()
	for p in _crack_samples():
		var hit := false
		for sg in repair_segments:
			if Geometry2D.get_closest_point_to_segment(p, sg["a"], sg["b"]).distance_to(p) <= tol:
				hit = true
				break
		if hit:
			draw_circle(to_px(p), 3.0, SEAM_GOLD)
	for sg in repair_segments:
		var a := to_px(sg["a"])
		var b := to_px(sg["b"])
		var good := float(sg.get("on", 1.0)) >= 0.4
		draw_line(a, b, INK, 8.0)
		draw_line(a, b, SEAM_GOLD if good else ORANGE, 4.0)
		draw_circle(a, 4.0, INK)
		draw_circle(b, 4.0, INK)
	if repair_dragging:
		var a2 := to_px(_drag_a)
		var b2 := to_px(_drag_b)
		draw_line(a2, b2, Color(INK, 0.8), 7.0)
		draw_dashed_line(a2, b2, SEAM_GOLD, 3.0, 10.0)
		draw_arc(a2, tol * _sc, 0.0, TAU, 24, Color(SEAM_GOLD, 0.6), 2.0)
	var cov := repair_coverage()
	if not crack_lines.is_empty() and (crack_lines[0] as PackedVector2Array).size() > 0:
		var c0 := to_px((crack_lines[0] as PackedVector2Array)[0])
		_txt(c0 + Vector2(-40, -18), "%d%%" % roundi(cov * 100.0), 15, SEAM_GOLD, HORIZONTAL_ALIGNMENT_CENTER, 80, 4)


## Cracks that ran out into the stock: dull jagged lines in the waste, the piece untouched.
func _draw_stock_cracks() -> void:
	var all: Array = prior_cracks.duplicate()
	for c in stock_cracks:
		all.append(c["pts"])
	for c in all:
		var pl := _px_poly(c)
		if pl.size() < 2:
			continue
		draw_polyline(pl, Color(INK, 0.9), 6.0)
		draw_polyline(pl, Color(0.85, 0.88, 0.92, 0.9), 2.0)


## On the glass: the score line to trace (score_poly) and the pattern line as a thin dashed marker
## inside it. The gap between them is the grind allowance.
func _draw_lines_on_glass() -> void:
	if phase == Phase.RESULT:
		return
	if score_poly.size() >= 3 and allowance > 0.0:
		var sp := _px_poly(score_poly)
		sp.append(sp[0])
		draw_polyline(sp, Color(1, 1, 1, 0.35), 2.0, true)
	var pp := _px_poly(piece)
	if pp.size() >= 3:
		pp.append(pp[0])
		_dashed(pp, Color(MARKER, 0.85), 1.5, 7.0)


func _draw_particles() -> void:
	for p in _particles:
		var pos: Vector2 = p["p"]
		var s: float = p["size"]
		var a := clampf(float(p["life"]) / 0.4, 0.0, 1.0)
		var col: Color = p["color"]
		col.a = a
		if bool(p["spark"]):
			_sparkle(pos, s * 0.6, Color(1, 1, 1, a))
			continue
		var r: float = p["rot"]
		var tri := PackedVector2Array([pos + Vector2(s, 0).rotated(r), pos + Vector2(-s * 0.6, s * 0.7).rotated(r), pos + Vector2(-s * 0.5, -s * 0.8).rotated(r)])
		var big := PackedVector2Array()
		for q in tri:
			big.append(pos + (q - pos) * 1.5)
		draw_colored_polygon(big, Color(INK, a))
		draw_colored_polygon(tri, col)


## The cutter as vector parts in the cursor art's frame (assets/cursors/cutter.svg, centred on
## (16, 16), before its -45 degree turn): [{"poly", "fill", "stroke", "w"}] or a wheel circle.
static func cutter_parts() -> Array:
	var body := _round_rect_pts(Rect2(-4.5, -3, 9, 19), 2.0)
	return [
		{"poly": body, "fill": Color("1b1d22"), "stroke": Color.WHITE, "w": 1.5},
		{"poly": _round_rect_pts(Rect2(-3.5, -7, 7, 4.5), 0.0), "fill": Color("c9a14a"), "stroke": INK, "w": 1.2},
		{"poly": _round_rect_pts(Rect2(-2.2, -12.5, 4.4, 6), 0.0), "fill": Color("c3c8cf"), "stroke": INK, "w": 1.2},
		{"circle": Vector2(0, -13.4), "r": 2.0, "fill": ACCENT, "stroke": INK, "w": 1.0},
	]


static func _round_rect_pts(r: Rect2, rad: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	if rad <= 0.0:
		return PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)])
	var cs := [Vector2(r.end.x - rad, r.position.y + rad), Vector2(r.end.x - rad, r.end.y - rad),
		Vector2(r.position.x + rad, r.end.y - rad), Vector2(r.position.x + rad, r.position.y + rad)]
	for k in 4:
		for j in 5:
			var a := -PI * 0.5 + (k + j / 4.0) * PI * 0.5
			out.append(cs[k] + Vector2(cos(a), sin(a)) * rad)
	return out


## Cursor art frame -> screen: tip (the wheel, art (6.5, 6.5)) lands on `tip`, scaled by k.
const CUTTER_TIP := Vector2(0, -13.4)


func _cutter_xf(tip: Vector2, k: float) -> Transform2D:
	var xf := Transform2D(-PI / 4.0, Vector2(k, k), 0.0, Vector2.ZERO)
	return Transform2D(-PI / 4.0, Vector2(k, k), 0.0, tip - xf.basis_xform(CUTTER_TIP))


func _draw_cutter_vector(tip: Vector2, k: float, shadow: bool) -> void:
	draw_set_transform_matrix(_cutter_xf(tip, k))
	var sh := Color(0, 0, 0, 0.35)
	for part in cutter_parts():
		var fill: Color = sh if shadow else part["fill"]
		var w := float(part["w"])
		if part.has("circle"):
			var c: Vector2 = part["circle"]
			var rr := float(part["r"])
			draw_circle(c, rr + (w * 0.5 if shadow else 0.0), fill)
			if not shadow:
				draw_arc(c, rr, 0.0, TAU, 24, part["stroke"], w, true)
			continue
		var poly: PackedVector2Array = part["poly"]
		if shadow:
			var c := _centroid(poly)
			var grown := PackedVector2Array()
			for q in poly:
				grown.append(q + (q - c).normalized() * w * 0.5)
			draw_colored_polygon(grown, fill)
		else:
			draw_colored_polygon(poly, fill)
			var ring := poly.duplicate()
			ring.append(poly[0])
			draw_polyline(ring, part["stroke"], w, true)
	if not shadow:  # grip lines
		for y in [1.0, 5.0, 9.0]:
			draw_line(Vector2(-3, y), Vector2(3, y), Color("3a3f4a"), 1.2, true)
	draw_set_transform_matrix(Transform2D.IDENTITY)


func _draw_cutter() -> void:
	var p := to_px(cutter_pos)
	if not _board.has_point(p):
		return
	var k := CUTTER_SCALE
	var lift := 0.0 if cutter_down else 8.0
	_draw_cutter_vector(p + Vector2(4 + lift, 4 + lift), k, true)
	_draw_cutter_vector(p - Vector2(lift, lift) * 0.4, k, false)
	if cutter_down:
		var st := ScoreLine.pressure_state(pressure, band_low(), band_high())
		if st == ScoreLine.ST_OK:
			_sparkle(p, 3.0 + 2.0 * fx.randf(), Color(1, 1, 0.85))
		elif st == ScoreLine.ST_LIGHT:
			draw_arc(p, 7, 0, TAU, 12, Color(BLUE, 0.9), 2.0)
		if dial_mode and not simple:
			_draw_dial(p)
		elif gauge_enabled:
			_draw_gauge(p)


const GAUGE_SIZE := Vector2(104, 80)
const GAUGE_GAP := 28.0  ## px from the cutter tip to the near corner of the gauge
const GAUGE_BAR_W := 16.0
const GAUGE_BAR_H := [14.0, 24.0, 34.0]
const GAUGE_UNLIT := Color("515a70")


## Where the gauge box sits for a tip at `p` (px). Prefers up-right, then up-left, down-left,
## down-right; skips spots off the board or crowding the cut line ahead.
func gauge_rect(p: Vector2) -> Rect2:
	var sz := GAUGE_SIZE
	var cands := [
		Rect2(p + Vector2(GAUGE_GAP, -GAUGE_GAP - sz.y), sz),
		Rect2(p + Vector2(-GAUGE_GAP - sz.x, -GAUGE_GAP - sz.y), sz),
		Rect2(p + Vector2(-GAUGE_GAP - sz.x, GAUGE_GAP), sz),
		Rect2(p + Vector2(GAUGE_GAP, GAUGE_GAP), sz),
	]
	var line := PackedVector2Array()
	var sc := current_score()
	if not sc.is_empty():
		var s0 := float(sc["s"])
		line = _px_poly(ScoreLine.sub_polyline(sc["pts"], maxf(0.0, s0 - 0.6), minf(float(sc["length"]), s0 + 1.6)))
	var best: Rect2 = cands[0]
	var best_d := -INF
	for r in cands:
		var d := 1e6
		if line.size() >= 2:
			d = ScoreLine.distance_to_polyline((r as Rect2).get_center(), line) - (r as Rect2).size.length() * 0.5
		if _board.has_area() and not _board.encloses(r):
			d -= 1e5  # off the board: last resort
		if d > 6.0:
			return r
		if d > best_d:
			best = r
			best_d = d
	return best


## One word under the gauge: LIGHT (press harder), GOOD, HEAVY (ease off).
static func gauge_word(g: Dictionary) -> String:
	var dir := int(g.get("dir", 0))
	return "LIGHT" if dir > 0 else ("HEAVY" if dir < 0 else "GOOD")


static func gauge_color(bars: int) -> Color:
	return [RED.lightened(0.1), Color("f5c518"), GREEN.lightened(0.25)][clampi(bars, 1, 3) - 1]


## Signal-strength style pressure readout that rides with the cutter: a solid dark card, three
## chunky bars, a correction chevron and a one-word label.
func _draw_gauge(p: Vector2) -> void:
	var g := gauge()
	var bars := int(g["bars"])
	var dir := int(g["dir"])
	var r := gauge_rect(p)
	var col := gauge_color(bars)
	_box(r, PANEL_DARK.darkened(0.35), INK, 3.0, 4.0)
	draw_rect(r.grow(-3), Color(col, 0.9), false, 2.0)
	var base := r.position + Vector2(12, 48)
	for k in 3:
		var h := float(GAUGE_BAR_H[k])
		var br := Rect2(base + Vector2(k * (GAUGE_BAR_W + 6.0), -h), Vector2(GAUGE_BAR_W, h))
		var lit := k < bars
		draw_rect(br, col if lit else GAUGE_UNLIT)
		draw_rect(br, INK, false, 2.5)
	# correction chevron: up = press harder, down = ease off (bold when outside the band)
	if dir != 0:
		var c := Vector2(r.end.x - 18, r.position.y + 30)
		var a := 9.0 if bars == ScoreLine.GAUGE_RED else 7.0
		var tip := c + Vector2(0, -a * dir)
		var tri := PackedVector2Array([tip, c + Vector2(-a, a * dir * 0.7), c + Vector2(a, a * dir * 0.7)])
		draw_colored_polygon(tri, col)
		draw_polyline(PackedVector2Array([tri[0], tri[1], tri[2], tri[0]]), INK, 2.5)
	_txt(Vector2(r.position.x, r.end.y - 10), gauge_word(g), 17, col, HORIZONTAL_ALIGNMENT_CENTER, r.size.x, 4)
	if pressure_state != "good":  # reaction grace draining: samples still count until it empties
		var gb := Rect2(r.position.x + 8, r.position.y + 6, (r.size.x - 16) * grace_left, 5)
		draw_rect(gb, Color(1, 1, 1, 0.85) if grace_left > 0.0 else Color(RED, 0.9))


func _draw_title() -> void:
	var w := size.x if size.x > 10.0 else 1440.0
	_box(Rect2(20, 12, 92, 44), ACCENT, INK, 3.0, 4.0)
	_txt(Vector2(20, 44), "CUT", 26, INK, HORIZONTAL_ALIGNMENT_CENTER, 92)
	_txt(Vector2(128, 44), "Trace & Cut" if simple else "Score & Break", 28, TEXT, HORIZONTAL_ALIGNMENT_LEFT, -1, 6)
	var gx := 340.0
	var chip := Rect2(gx, 16, 300, 36)
	_box(chip, PANEL, INK, 3.0, 3.0)
	draw_rect(Rect2(chip.position + Vector2(8, 7), Vector2(22, 22)), glass["color"])
	draw_rect(Rect2(chip.position + Vector2(8, 7), Vector2(22, 22)), INK, false, 2.0)
	_txt(chip.position + Vector2(40, 25), String(glass["name"]), 17, TEXT, HORIZONTAL_ALIGNMENT_LEFT, 250)
	var tag := Rect2(w - HUD_W - 20, 16, 160, 36)
	_box(tag, Color("4a2f6b"), INK, 3.0, 3.0)
	_txt(tag.position + Vector2(0, 25), "SIMPLE CUT" if simple else String(cfg["label"]) + " MODE", 15, Color("e8d4ff"), HORIZONTAL_ALIGNMENT_CENTER, 160)


func _draw_hud() -> void:
	_box(_hud, PANEL, INK, 3.0, 6.0)
	var x := _hud.position.x + 16
	var y := _hud.position.y + 16
	var tabs := ["SCORE", "BREAK", "GRADE"]
	var active := 0
	if phase in [Phase.BREAK_TOOL, Phase.BREAK_TENSION, Phase.BREAK_FX]:
		active = 1
	elif phase in [Phase.RESULT, Phase.CRACKED, Phase.REPAIR]:
		active = 2
	var tw := (HUD_W - 32 - 16) / 3.0
	for i in 3:
		var r := Rect2(x + i * (tw + 8), y, tw, 34)
		var on := i == active
		var done := i < active
		_box(r, ACCENT if on else (Color("2d5a45") if done else PANEL_DARK), INK, 3.0, 3.0 if on else 0.0)
		_txt(r.position + Vector2(0, 23), "%d %s" % [i + 1, tabs[i]], 14, INK if on else (TEXT if done else DIM), HORIZONTAL_ALIGNMENT_CENTER, tw)
	y += 52
	if active == 0:
		_draw_score_hud(x, y)
	elif active == 1:
		_draw_break_hud(x, y)
	else:
		_draw_result_hud(x, y)


func _draw_score_hud(x: float, y: float) -> void:
	if simple:
		_draw_simple_score_hud(x, y)
		return
	# pressure meter (the dial at the cutter replaces it in dial mode)
	var lo := band_low()
	var hi := band_high()
	if not dial_mode:
		_txt(Vector2(x, y + 14), "PRESSURE", 14, DIM)
		var bar := Rect2(x + 4, y + 26, 62, 290)
		_box(bar, PANEL_DARK, INK, 3.0, 4.0)
		var inner := bar.grow(-5)
		var vy := func(v: float) -> float: return inner.end.y - clampf(v, 0.0, 1.0) * inner.size.y
		draw_rect(Rect2(inner.position.x, vy.call(lo), inner.size.x, inner.end.y - vy.call(lo)), Color("2a3f66"))
		draw_rect(Rect2(inner.position.x, inner.position.y, inner.size.x, vy.call(hi) - inner.position.y), Color("5b2430"))
		var band_r := Rect2(inner.position.x, vy.call(hi), inner.size.x, vy.call(lo) - vy.call(hi))
		draw_rect(band_r, GREEN)
		draw_rect(Rect2(band_r.position, Vector2(band_r.size.x, 3)), Color(1, 1, 1, 0.35))
		for k in 10:
			var ty: float = vy.call(k / 10.0)
			draw_line(Vector2(inner.position.x, ty), Vector2(inner.position.x + 8, ty), Color(0, 0, 0, 0.4), 2.0)
		var ny: float = vy.call(pressure)
		var st := ScoreLine.pressure_state(pressure, lo, hi)
		var ncol := GREEN.lightened(0.5) if st == ScoreLine.ST_OK else (RED.lightened(0.3) if st == ScoreLine.ST_CRUSH else Color("8fb8ff"))
		draw_rect(Rect2(bar.position.x - 8, ny - 6, bar.size.x + 16, 12), INK)
		draw_rect(Rect2(bar.position.x - 5, ny - 3, bar.size.x + 10, 6), ncol)
		draw_colored_polygon(PackedVector2Array([Vector2(bar.end.x + 8, ny), Vector2(bar.end.x + 22, ny - 10), Vector2(bar.end.x + 22, ny + 10)]), INK)
		draw_colored_polygon(PackedVector2Array([Vector2(bar.end.x + 11, ny), Vector2(bar.end.x + 19, ny - 6), Vector2(bar.end.x + 19, ny + 6)]), ncol)
		_txt(Vector2(bar.end.x + 26, bar.position.y + 20), "CRUSH", 12, RED.lightened(0.3))
		_txt(Vector2(bar.end.x + 26, (vy.call(lo) + vy.call(hi)) * 0.5 + 5), "SWEET", 12, GREEN.lightened(0.4))
		_txt(Vector2(bar.end.x + 26, bar.end.y - 8), "SKIP", 12, Color("8fb8ff"))
	# stats column
	var sx := x + (0.0 if dial_mode else 150.0)
	var sy := y + 30
	var sc := current_score()
	var acc_s: Array = []
	var gaps := 0.0
	var chips := 0
	var rs := 0
	for s in scores:
		acc_s.append_array(s["samples"])
		gaps += ScoreLine.gap_length(ScoreLine.find_gaps(s["samples"], lo))
		chips += int(s["crush"])
		rs += int(s["restarts"]) + int(s["backtracks"])
	var acc := ScoreLine.mean_accuracy(acc_s, float(cfg["tol"])) * 100.0 if not acc_s.is_empty() else 100.0
	var rows := [
		["LINE", "%d / %d" % [mini(cur + 1, scores.size()), scores.size()], TEXT],
		["ACCURACY", "%d%%" % roundi(acc), GREEN.lightened(0.3) if acc >= 95 else (ACCENT if acc >= 80 else RED)],
		["SKIPPED", "%.2f in" % gaps, TEXT if gaps < 0.01 else Color("8fb8ff")],
		["CHIPS", str(chips), TEXT if chips == 0 else RED],
		["RE-SCORES", str(rs), TEXT if rs == 0 else RED],
		["TIME", "%d:%02d" % [int(score_time) / 60, int(score_time) % 60], TEXT],
	]
	for r in rows:
		_txt(Vector2(sx, sy), String(r[0]), 12, DIM)
		_txt(Vector2(sx, sy + 24), String(r[1]), 22, r[2], HORIZONTAL_ALIGNMENT_LEFT, -1, 4)
		sy += 48
	y += 336
	# speed
	var vmax := float(cfg["vmax"])
	_txt(Vector2(x, y + 12), "SPEED", 14, DIM)
	var fast := speed > vmax
	if fast:
		_txt(Vector2(x + 70, y + 12), "TOO FAST!", 14, ORANGE)
	var sb := Rect2(x + 4, y + 22, HUD_W - 40, 22)
	_box(sb, PANEL_DARK, INK, 3.0, 3.0)
	var f := clampf(speed / (vmax * 1.6), 0.0, 1.0)
	draw_rect(Rect2(sb.position + Vector2(4, 4), Vector2((sb.size.x - 8) * f, sb.size.y - 8)), ORANGE if fast else BLUE)
	var tx := sb.position.x + 4 + (sb.size.x - 8) / 1.6
	draw_line(Vector2(tx, sb.position.y - 4), Vector2(tx, sb.end.y + 4), INK, 4.0)
	draw_line(Vector2(tx, sb.position.y - 2), Vector2(tx, sb.end.y + 2), TEXT, 2.0)
	y += 62
	if not dial_mode:  # the dial replaces the cursor gauge
		var gr := Rect2(x + HUD_W - 32 - 104, y - 66, 104, 22)
		var hov := gr.has_point(_mouse)
		_box(gr, BUTTON_HOVER if hov else BUTTON, INK, 2.0, 0.0 if hov else 2.0)
		_txt(gr.position + Vector2(0, 17), "G: GAUGE %s" % ("ON" if gauge_enabled else "OFF"), 12, ACCENT if gauge_enabled else DIM, HORIZONTAL_ALIGNMENT_CENTER, gr.size.x)
		_buttons.append({"id": "gauge", "rect": gr})
	_draw_score_list(x, y, false)


## Designer's trace-only Cut: no pressure meter, just the lines and how the trace sits.
func _draw_simple_score_hud(x: float, y: float) -> void:
	draw_multiline_string(FONT, Vector2(x, y + 16), "Trace the white score line. The red dashes are the pattern: cutting inside them is an undercut.", HORIZONTAL_ALIGNMENT_LEFT, HUD_W - 32, 16, -1, TEXT)
	var j := judge_outline()
	var rows := [["LINE", "%d / %d" % [mini(cur + 1, scores.size()), scores.size()]],
		["UNDERCUT", "%d%%" % roundi(float(j["undercut_frac"]) * 100.0)], ["PROUD", "%d%%" % roundi(float(j["proud_frac"]) * 100.0)]]
	var sy := y + 110
	for row in rows:
		_txt(Vector2(x, sy), String(row[0]), 12, DIM)
		_txt(Vector2(x, sy + 24), String(row[1]), 22, TEXT, HORIZONTAL_ALIGNMENT_LEFT, -1, 4)
		sy += 52
	_draw_score_list(x, sy + 10, false)


func _score_name(i: int) -> String:
	var sc: Dictionary = scores[i]
	var kind := String(sc["kind"])
	var names := {"straight": "Straight", "convex": "Outside curve", "concave": "Inside curve", "relief": "Relief score"}
	return "%d  %s" % [i + 1, names.get(kind, kind)]


func _draw_score_list(x: float, y: float, breaking: bool) -> void:
	var maxy := _hud.end.y - 16
	for i in scores.size():
		if y + 26 > maxy:
			break
		var sc: Dictionary = scores[i]
		var col := DIM
		var dot := PANEL_DARK
		var is_cur := (not breaking and i == cur and phase == Phase.SCORE) or (breaking and bi < break_queue.size() and int(break_queue[bi]) == i and phase != Phase.RESULT)
		if breaking:
			if bool(sc["broken"]):
				dot = GREEN
				col = TEXT
		elif bool(sc["done"]):
			dot = GREEN
			col = TEXT
		if is_cur:
			dot = ACCENT
			col = ACCENT
			draw_rect(Rect2(x - 4, y - 2, HUD_W - 24, 26), Color(ACCENT, 0.12))
		draw_rect(Rect2(x + 2, y + 4, 16, 16), INK)
		draw_rect(Rect2(x + 5, y + 7, 10, 10), dot)
		_txt(Vector2(x + 28, y + 18), _score_name(i), 15, col)
		var right := "%.1f in" % float(sc["length"])
		if breaking and bool(sc["broken"]):
			for b in breaks:
				if int(b["score"]) == i:
					right = "snap %d%%" % roundi(float(b["q"]) * 100.0)
		elif breaking and not bool(sc["broken"]):
			right = "risk %d%%" % roundi(ScoreLine.blowout_probability(break_factors(sc, 1.0, String(sc["tool"]))) * 100.0)
		_txt(Vector2(x + 28, y + 18), right, 14, DIM, HORIZONTAL_ALIGNMENT_RIGHT, HUD_W - 64)
		y += 28


func _draw_break_hud(x: float, y: float) -> void:
	_txt(Vector2(x, y + 14), "BREAK ORDER", 14, DIM)
	_txt(Vector2(x, y + 36), "Reliefs first, then the outline.", 14, TEXT)
	y += 52
	_draw_score_list(x, y, true)
	var ly := y + scores.size() * 28 + 20
	if ly + 120 < _hud.end.y:
		_txt(Vector2(x, ly), "TOOLS", 14, DIM)
		_txt(Vector2(x, ly + 24), "Running pliers: straight lines,", 14, TEXT)
		_txt(Vector2(x, ly + 44), "gentle curves, reliefs.", 14, TEXT)
		_txt(Vector2(x, ly + 70), "Grozing pliers: inside and", 14, TEXT)
		_txt(Vector2(x, ly + 90), "tight curves, nibble it out.", 14, TEXT)


func _draw_hint() -> void:
	var w := size.x if size.x > 10.0 else 1440.0
	var h := size.y if size.y > 10.0 else 900.0
	var r := Rect2(20, h - BOTTOM + 10, w - 40, 36)
	draw_rect(r, Color("161a22"))
	draw_rect(r, INK, false, 2.0)
	var hint := ""
	match phase:
		Phase.RELIEF:
			hint = "+ / -: more or fewer relief scores      R / Enter: add them      S: skip them      Esc: leave the bench"
		Phase.SCORE:
			hint = ("Hold LMB on the marker and trace the score line      The red dashes are the pattern: stay outside them      Lifting or going back costs you" if simple else
				"Click the marker to start, then move along the line      Hold LMB: more pressure      Hold RMB: less      The needle falls on its own: tap or hold LMB to keep it in the green" if dial_mode else
				"Hold LMB on the marker and trace the line      SPACE / RMB: press harder      Keep the needle in the green (3 bars by the cutter)      G: gauge      Lifting or going back costs you")
		Phase.BREAK_TOOL:
			hint = "1: running pliers      2: grozing pliers      pick the right tool for this score"
		Phase.BREAK_TENSION:
			hint = "Hold SPACE / LMB to squeeze, release inside the green window"
		Phase.BREAK_FX:
			hint = "tink!"
		Phase.RESULT:
			hint = "R: cut another      Enter: done"
		Phase.CRACKED:
			hint = "K: repair and use it      R: recut the piece      Enter: done"
		Phase.REPAIR:
			hint = "Drag along the crack to lay seam lines      RMB / Backspace: undo      Enter: seal it      No rush: cover the whole crack      R: recut instead"
	_txt(r.position + Vector2(14, 25), hint, 15, DIM)


func _draw_flash() -> void:
	if _msg_t <= 0.0 or _msg == "":
		return
	var a := clampf(_msg_t / 0.4, 0.0, 1.0)
	var pop := 1.0 + maxf(0.0, _msg_t - 1.6) * 1.5
	var fs := int(26 * pop)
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


func _card_rect(w: float, h: float, avoid_in: Vector2) -> Rect2:
	var cx := _board.get_center().x - w * 0.5
	var top := to_px(avoid_in).y > _board.get_center().y
	var y := _board.position.y + 90 if top else _board.end.y - h - 24
	return Rect2(cx, y, w, h)


func _draw_relief_card() -> void:
	var ei := -1
	for i in edges.size():
		if bool(edges[i]["needs_relief"]):
			ei = i
			break
	if ei < 0:
		return
	var e: Dictionary = edges[ei]
	var mid := ScoreLine.point_at(e["pts"], float(e["length"]) * 0.5)
	var r := _card_rect(660, 250, mid)
	_box(r, PANEL, INK, 4.0, 8.0)
	draw_rect(Rect2(r.position, Vector2(r.size.x, 8)), ORANGE)
	_warn_badge(r.position + Vector2(44, 58), 18.0)
	_txt(r.position + Vector2(84, 52), "Inside curve ahead!", 26, TEXT, HORIZONTAL_ALIGNMENT_LEFT, -1, 5)
	_txt(r.position + Vector2(84, 82), "Relief scores run from the curve out to the sheet edge so the waste", 16, DIM)
	_txt(r.position + Vector2(84, 104), "breaks away in pieces. Each one lowers the risk, and is one more to cut.", 16, DIM)
	var pv := relief_preview(ei)
	var none := relief_preview(ei, 0)
	var n := relief_total()
	# stepper: [-]  N relief scores  [+]
	var sy := r.position.y + 124
	var less_r := Rect2(r.position.x + 24, sy, 52, 52)
	var more_r := Rect2(r.position.x + 288, sy, 52, 52)
	_btn("relief_less", less_r, "", "", BUTTON, TEXT)
	_txt(Vector2(less_r.position.x, less_r.position.y + 40), "-", 34, TEXT, HORIZONTAL_ALIGNMENT_CENTER, less_r.size.x)
	_txt(Vector2(r.position.x + 84, sy + 34), "%d relief score%s" % [n, "" if n == 1 else "s"], 20, TEXT, HORIZONTAL_ALIGNMENT_CENTER, 196)
	var more_on := not bool(pv["minimized"])
	_btn("relief_more", more_r, "", "", ACCENT if more_on else BUTTON, INK)
	_txt(Vector2(more_r.position.x, more_r.position.y + 40), "+", 34, INK if more_on else DIM, HORIZONTAL_ALIGNMENT_CENTER, more_r.size.x)
	var rc := risk_color(clampf(float(pv["risk"]) / 0.5, 0.0, 1.0))
	_txt(Vector2(r.position.x + 360, sy + 22), "Curve blowout risk %d%%" % roundi(float(pv["risk"]) * 100.0), 16, rc)
	_txt(Vector2(r.position.x + 360, sy + 44), ("0% risk: no more needed" if roundi(float(pv["risk"]) * 100.0) <= 0 else "lowest it goes") if bool(pv["minimized"]) else "suggested %d, more still helps" % int(pv["rec"]) if n >= int(pv["rec"]) else "suggested: %d" % int(pv["rec"]), 13, DIM)
	_btn("relief_yes", Rect2(r.position + Vector2(24, 190), Vector2(300, 48)), "Mark %d relief score%s" % [n, "" if n == 1 else "s"] if n > 0 else "Start scoring", "R", ACCENT)
	_btn("relief_no", Rect2(r.position + Vector2(344, 190), Vector2(292, 48)), "Skip them (risk %d%%)" % roundi(float(none["risk"]) * 100.0), "S", BUTTON, TEXT)


func _draw_tool_icon(c: Vector2, grozing: bool, col: Color) -> void:
	# chunky pliers glyph: two handles meeting at a pivot, jaws on top
	var handles := [[Vector2(-14, 26), Vector2(-4, 2)], [Vector2(14, 26), Vector2(4, 2)]]
	for ps in 2:
		var w := 9.0 if ps == 0 else 4.5
		var cc := INK if ps == 0 else col
		for hseg in handles:
			draw_line(c + hseg[0], c + hseg[1], cc, w)
		if grozing:
			draw_line(c + Vector2(-4, 2), c + Vector2(-3, -22), cc, w)
			draw_line(c + Vector2(4, 2), c + Vector2(3, -22), cc, w)
		else:
			draw_line(c + Vector2(-4, 2), c + Vector2(-12, -14), cc, w)
			draw_line(c + Vector2(4, 2), c + Vector2(12, -14), cc, w)
			draw_line(c + Vector2(-12, -14), c + Vector2(12, -14), cc, w * 0.8)
	draw_circle(c + Vector2(0, 2), 4, INK)


func _draw_break_card() -> void:
	var bs := current_break_score()
	if bs.is_empty():
		return
	var mid := ScoreLine.point_at(bs["pts"], float(bs["length"]) * 0.5)
	var r := _card_rect(640, 270 if phase == Phase.BREAK_TOOL else 214, mid)
	_box(r, PANEL, INK, 4.0, 8.0)
	draw_rect(Rect2(r.position, Vector2(r.size.x, 8)), ACCENT)
	var i := int(break_queue[bi])
	_txt(r.position + Vector2(24, 46), "BREAK %d / %d" % [bi + 1, break_queue.size()], 15, ACCENT)
	_txt(r.position + Vector2(150, 46), _score_name(i).substr(3), 22, TEXT, HORIZONTAL_ALIGNMENT_LEFT, -1, 4)
	var shown_tool := tool if tool != "" else String(bs["tool"])
	var risk := ScoreLine.blowout_probability(break_factors(bs, 1.0, shown_tool))
	var br_risk := target_risk if phase != Phase.BREAK_TOOL else break_risk(bs)
	var rr := Rect2(r.end.x - 200, r.position.y + 22, 176, 32)
	_box(rr, RED.darkened(0.35) if risk > 0.2 else Color("2d5a45"), INK, 3.0, 0.0)
	_txt(rr.position + Vector2(0, 22), "%s  %d%%" % [risk_word(br_risk), roundi(risk * 100.0)], 15, TEXT, HORIZONTAL_ALIGNMENT_CENTER, rr.size.x)
	if phase == Phase.BREAK_TOOL:
		var best := String(bs["tool"])
		var tools := [[ScoreLine.TOOL_RUNNING, "Running pliers", "1"], [ScoreLine.TOOL_GROZING, "Grozing pliers", "2"]]
		for k in 2:
			var br := Rect2(r.position + Vector2(24 + k * 304, 78), Vector2(288, 168))
			var id := String(tools[k][0])
			_btn("tool_" + id, br, "", "", BUTTON, TEXT)
			_txt(br.position + Vector2(96, 34), String(tools[k][1]), 19, TEXT)
			var use: Array = TOOL_USES[id]
			_txt(br.position + Vector2(96, 56), String(use[0]), 13, DIM)
			_txt(br.position + Vector2(96, 74), String(use[1]), 13, DIM)
			var tp := ScoreLine.blowout_probability(break_factors(bs, 1.0, id))
			_txt(br.position + Vector2(96, 100), "Blowout risk here: %d%%" % roundi(tp * 100.0), 14, GREEN.lightened(0.3) if tp <= 0.2 else (ORANGE if tp <= 0.4 else RED))
			_txt(br.position + Vector2(14, 130), String(use[2]), 12, DIM, HORIZONTAL_ALIGNMENT_LEFT, br.size.x - 28)
			_txt(br.position + Vector2(14, 152), "press %s" % tools[k][2], 13, DIM)
			_draw_tool_icon(br.position + Vector2(50, 56), id == ScoreLine.TOOL_GROZING, ACCENT if id == best else DIM)
			if id == best:
				var tag := Rect2(br.end.x - 70, br.position.y - 12, 62, 24)
				_box(tag, GREEN, INK, 2.0, 0.0)
				_txt(tag.position + Vector2(0, 18), "BEST", 13, INK, HORIZONTAL_ALIGNMENT_CENTER, 62)
	else:
		var mr := Rect2(r.position + Vector2(24, 84), Vector2(r.size.x - 48, 56))
		_box(mr, PANEL_DARK, INK, 3.0, 4.0)
		var inner := mr.grow(-6)
		var zr := target_rect(inner)
		draw_rect(zr, GREEN)
		draw_rect(zr, GREEN.lightened(0.5), false, 2.0)
		# crit zone: the gold core of the window, bigger after a better score line
		var x0 := inner.position.x + inner.size.x * clampf(crit.x, 0.0, 1.0)
		var x1 := inner.position.x + inner.size.x * clampf(crit.y, 0.0, 1.0)
		var cr := Rect2(x0, inner.position.y, maxf(2.0, x1 - x0), inner.size.y)
		draw_rect(cr, ACCENT)
		draw_rect(cr, INK, false, 1.5)
		if cr.size.x >= 30.0:
			_txt(Vector2(cr.position.x, inner.position.y + 16), "CRIT", 11, INK, HORIZONTAL_ALIGNMENT_CENTER, cr.size.x)
		_txt(Vector2(zr.position.x - 30, mr.position.y - 8), "SNAP!", 14, GREEN.lightened(0.4), HORIZONTAL_ALIGNMENT_CENTER, zr.size.x + 60)
		# risk word beside the window: why it is small / off-centre
		var rw := risk_word(target_risk)
		var rc := risk_color(target_risk)
		var rtag := Rect2(mr.position.x, mr.end.y + 8, 132, 26)
		_box(rtag, INK, rc, 2.5, 0.0)
		_txt(rtag.position + Vector2(0, 19), rw + " BREAK", 14, rc, HORIZONTAL_ALIGNMENT_CENTER, rtag.size.x)
		var fw := inner.size.x * tension
		var fill := GREEN.lightened(0.45) if in_target(tension) else ACCENT
		draw_rect(Rect2(inner.position + Vector2(0, inner.size.y * 0.55), Vector2(fw, inner.size.y * 0.45)), fill)
		for k in 20:
			var tx := inner.position.x + inner.size.x * k / 20.0
			draw_line(Vector2(tx, inner.position.y), Vector2(tx, inner.position.y + 8), Color(0, 0, 0, 0.4), 2.0)
		var nx := inner.position.x + fw
		draw_rect(Rect2(nx - 5, mr.position.y - 8, 10, mr.size.y + 16), INK)
		draw_rect(Rect2(nx - 2, mr.position.y - 5, 4, mr.size.y + 10), Color.WHITE)
		_draw_tool_icon(r.position + Vector2(196, 178), tool == ScoreLine.TOOL_GROZING, ACCENT)
		var msg := "Hold SPACE / LMB, release in the green!" if not tension_held else ("NOW!" if in_target(tension) else "squeezing...")
		if phase == Phase.BREAK_FX:
			msg = "tink!"
		_txt(r.position + Vector2(232, 186), msg, 18, ACCENT if in_target(tension) or phase == Phase.BREAK_FX else TEXT)


## The green SNAP window drawn inside the meter rect `inner` (px).
func target_rect(inner: Rect2) -> Rect2:
	var x0 := inner.position.x + inner.size.x * clampf(target.x, 0.0, 1.0)
	var x1 := inner.position.x + inner.size.x * clampf(target.y, 0.0, 1.0)
	return Rect2(x0, inner.position.y, maxf(2.0, x1 - x0), inner.size.y)


func _grade_color(g: String) -> Color:
	return {"S": ACCENT, "A": GREEN, "B": BLUE, "C": Color("8a93a6")}.get(g, DIM) as Color


## Rubber-stamp grade that thumps down next to the finished piece.
func _draw_grade_stamp() -> void:
	var g := String(result.get("grade", "C"))
	var bb := _bounds(_px_poly(piece))
	var c := Vector2(minf(bb.end.x + 20, _board.end.x - 110), bb.position.y + 10)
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
	if bool(result.get("perfect", false)) and k >= 1.0:
		for i in 4:
			var a := _time * 1.6 + i * TAU / 4.0
			_sparkle(c + Vector2(cos(a), sin(a)) * 105.0, 5.0 + 2.0 * sin(_time * 7.0 + i), Color(1, 1, 0.85))


func _draw_result_hud(x: float, y: float) -> void:
	var w := HUD_W - 32
	if phase == Phase.CRACKED:
		_box(Rect2(x, y, w, 64), RED.darkened(0.25), INK, 3.0, 4.0)
		_txt(Vector2(x, y + 46), "BLOWOUT!", 36, TEXT, HORIZONTAL_ALIGNMENT_CENTER, w, 6)
		y += 96
		draw_multiline_string(FONT, Vector2(x, y), "The break ran into the piece. " + _blowout_reason(), HORIZONTAL_ALIGNMENT_LEFT, w, 17, -1, TEXT)
		y += 110
		_txt(Vector2(x, y), "Line accuracy so far", 15, DIM)
		_txt(Vector2(x, y), "%.1f%%" % float(result.get("accuracy", 0.0)), 17, TEXT, HORIZONTAL_ALIGNMENT_RIGHT, w)
		y += 30
		_txt(Vector2(x, y), "Breaks before the crack", 15, DIM)
		_txt(Vector2(x, y), "%d / %d" % [maxi(0, breaks.size() - 1), break_queue.size()], 17, TEXT, HORIZONTAL_ALIGNMENT_RIGHT, w)
		var by := _hud.end.y - 160
		_btn("repair", Rect2(x, by, w, 62), "Repair and use it", "K", Color("c9a14a"))
		_btn("recut", Rect2(x, by + 78, w, 62), "Recut the piece", "R", BUTTON, TEXT)
		return
	if phase == Phase.REPAIR:
		_box(Rect2(x, y, w, 64), Color("6b5520"), INK, 3.0, 4.0)
		_txt(Vector2(x, y + 46), "REPAIR", 36, SEAM_GOLD, HORIZONTAL_ALIGNMENT_CENTER, w, 6)
		y += 96
		draw_multiline_string(FONT, Vector2(x, y), "Click and drag seam lines along the crack, as many as you need. No timer. Cover the whole crack: a great seam costs nothing and earns a ribbon, a sloppy one costs %d points." % roundi(REPAIR_BAD_PENALTY), HORIZONTAL_ALIGNMENT_LEFT, w, 17, -1, TEXT)
		y += 150
		var cov := repair_coverage()
		var prec := repair_precision()
		var q := repair_quality_from(cov, prec)
		_txt(Vector2(x, y), "Crack covered", 15, DIM)
		_txt(Vector2(x, y), "%d%%" % roundi(cov * 100.0), 17, TEXT, HORIZONTAL_ALIGNMENT_RIGHT, w)
		y += 30
		_txt(Vector2(x, y), "Seam on the crack", 15, DIM)
		_txt(Vector2(x, y), "%d%%" % roundi(prec * 100.0), 17, TEXT, HORIZONTAL_ALIGNMENT_RIGHT, w)
		y += 30
		_txt(Vector2(x, y), "Seam so far", 15, DIM)
		_txt(Vector2(x, y), q.capitalize(), 17, {"great": SEAM_GOLD, "good": GREEN.lightened(0.3)}.get(q, ORANGE), HORIZONTAL_ALIGNMENT_RIGHT, w)
		var by2 := _hud.end.y - 238
		_btn("seal", Rect2(x, by2, w, 62), "Seal it", "", Color("c9a14a"))
		_btn("undo", Rect2(x, by2 + 78, w, 62), "Undo last line", "", BUTTON, TEXT)
		_btn("recut", Rect2(x, by2 + 156, w, 62), "Recut instead", "R", BUTTON, TEXT)
		return
	var g := String(result.get("grade", "C"))
	var badge := Rect2(x, y, 110, 110)
	_box(badge, _grade_color(g), INK, 4.0, 5.0)
	draw_rect(Rect2(badge.position + Vector2(5, 5), Vector2(badge.size.x - 10, 8)), Color(1, 1, 1, 0.3))
	_txt(badge.position + Vector2(0, 92), g, 88, INK, HORIZONTAL_ALIGNMENT_CENTER, badge.size.x)
	_txt(Vector2(x + 128, y + 34), "Piece cut!", 26, TEXT, HORIZONTAL_ALIGNMENT_LEFT, -1, 5)
	_txt(Vector2(x + 128, y + 64), "Score %d / 100" % roundi(float(result["total"])), 18, ACCENT)
	if bool(result.get("perfect", false)):
		var rib := Rect2(x + 128, y + 76, w - 128, 30)
		_box(rib, Color("b04ad6"), INK, 3.0, 3.0)
		_txt(rib.position + Vector2(0, 21), "PERFECT RUN", 15, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, rib.size.x)
	y += 140
	var rows := [
		["Line accuracy", "%.1f%%" % float(result["accuracy"]), "x0.75"],
		["Clean breaks", "%d / %d" % [int(result["clean_breaks"]), int(result["breaks"])], "+%d" % roundi(float(result["break_bonus"]))],
		["Scoring time", "%d:%02d" % [int(result["time"]) / 60, int(result["time"]) % 60], "+%d" % roundi(float(result["time_bonus"]))],
		["Skipped score", "%.2f in" % float(result["gap_in"]), ""],
		["Chips", str(int(result["crush"])), ""],
		["Re-scores", str(int(result["restarts"]) + int(result["backtracks"])), ""],
		["Relief cuts", str(int(result.get("relief_count", 0))) if bool(result["relief_used"]) else ("skipped" if bool(result["relief_needed"]) else "n/a"), ""],
	]
	if float(result.get("allowance_penalty", 0.0)) > 0.0:
		rows.append(["Past the line", "%d%% under, %d%% proud" % [roundi(float(result.get("undercut_frac", 0.0)) * 100.0), roundi(float(result.get("proud_frac", 0.0)) * 100.0)], "-%d" % roundi(float(result["allowance_penalty"]))])
	if int(result.get("stock_cracks", 0)) > 0:
		rows.append(["Stock cracked", "%d (piece kept)" % int(result["stock_cracks"]), ""])
	if bool(result.get("repaired", false)):
		var pen := float(result.get("repair_penalty", 0.0))
		rows.append(["Repair", String(result.get("repair_quality", "")).capitalize() + (" (saved it!)" if bool(result.get("saved_it", false)) else ""), "-%d" % roundi(pen) if pen > 0.0 else ""])
	for row in rows:
		_txt(Vector2(x, y), String(row[0]), 16, DIM)
		_txt(Vector2(x + 150, y), String(row[1]), 17, TEXT)
		_txt(Vector2(x, y), String(row[2]), 16, ACCENT, HORIZONTAL_ALIGNMENT_RIGHT, w)
		draw_line(Vector2(x, y + 10), Vector2(x + w, y + 10), Color(INK, 0.5), 2.0)
		y += 34
	var by := _hud.end.y - 160
	_btn("again", Rect2(x, by, w, 62), "Cut another", "R", ACCENT)
	_btn("done", Rect2(x, by + 78, w, 62), "Done", "", BUTTON, TEXT)


func _blowout_reason() -> String:
	if breaks.is_empty():
		return ""
	var b: Dictionary = breaks[breaks.size() - 1]
	var sc: Dictionary = scores[int(b["score"])]
	if String(sc["kind"]) == "concave" and not relief_used:
		return "Relief scores would have helped."
	if ScoreLine.gap_fraction(sc["gaps"], float(sc["length"])) > 0.05:
		return "The score skipped: keep the pressure up."
	if String(b["tool"]) != String(sc["tool"]):
		return "Wrong pliers for that line."
	if float(b["q"]) < PEAK_ZONE:
		return "Release inside the green window."
	return "Sometimes glass just breaks."
