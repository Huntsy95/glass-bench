class_name Sfx
extends Node
## Game-feel sounds. Every cue is synthesized at runtime into AudioStreamWAVs (no audio assets,
## no downloads). UI cues are short (12-60 ms), quiet, band-limited ticks and soft clicks with no
## pitch glide (modern OS / pro-app feel); bench cues are glass pings, snaps and gritty noise.
## Every cue has VARIANTS generated takes, and each play picks a different take than last time
## plus a small random pitch and gain, so nothing repeats identically.
##
## Install once from main: Sfx.install(self). That adds one Sfx node under the tree root, which
## hooks every BaseButton that enters the tree (button_down -> click, or toggle_on / toggle_off for
## toggle buttons; mouse_entered -> hover when hover sounds are on), every popup window
## (about_to_popup -> open_popup, popup_hide -> close_popup), and every node with an
## `sfx(name)` signal (CutMinigame, EdgeRun), whose names are mapped onto cues below. While an
## EdgeRun is advancing, its grind / tape / sizzle loop plays.
##
## Scoring feedback: while the cutter is down, three loops run together and are blended live
## (score_mix): "score" = steady even zip (pressure in the band), "score_heavy" = gritty crunch
## (too much pressure), "score_light" = thin skating hiss (too light, wheel sliding off). Near a
## band edge the matching warning layer fades in early, before the pressure actually leaves the band.
## Reads CutMinigame.pressure_state ("good"/"heavy"/"light") and edge_proximity (0 centre .. 1 at
## the edge) when present; otherwise derives both from pressure / band_low() / band_high().
##
## Opt-outs (node meta): "sfx_off" = true silences a node; "sfx_cue" = "<cue>" replaces its click
## ("none" for silent). Play anything from code with Sfx.play("tink").
## Settings (section "ui" of user://settings.cfg): sfx_volume (0..1, master bus), sfx_ui, sfx_hover.
## Levels can be live-tuned through Tuning.get_f("sfx_db_<cue>") when scripts/debug/tuning.gd exists.
## Test hooks: Sfx.counts (cue -> times played), Sfx.last_cue, Sfx.last_variant, Sfx.score_weights.

const SETTINGS_PATH := "user://settings.cfg"
const TUNING_PATH := "res://scripts/debug/tuning.gd"
const RATE := 22050
const POOL := 10
const VARIANTS := 3
## No "step_change" cue: playtest feedback dropped the tab swish; step tabs click like any button.
const UI_CUES := ["click", "hover", "toggle_on", "toggle_off", "open_popup", "close_popup",
	"drag_pick", "drop", "slide"]
const LOOP_CUES := ["grind", "sizzle", "tape", "score", "score_heavy", "score_light"]
const SCORE_LAYERS := ["score", "score_heavy", "score_light"]
const CUES := ["click", "hover", "toggle_on", "toggle_off", "open_popup", "close_popup",
	"drag_pick", "drop", "slide", "error", "success", "tink", "snap", "crunch", "crack",
	"grind", "sizzle", "tape", "score", "score_heavy", "score_light"]
## Per-cue base loudness (dB). UI cues sit well under the bench sounds.
const LEVEL := {"click": -17.0, "hover": -28.0, "toggle_on": -18.0, "toggle_off": -19.0,
	"open_popup": -22.0, "close_popup": -24.0, "drag_pick": -21.0, "drop": -20.0, "slide": -28.0,
	"error": -17.0, "success": -17.0, "tink": -8.0, "snap": -5.0, "crunch": -8.0, "crack": -5.0,
	"grind": -12.0, "sizzle": -14.0, "tape": -15.0,
	"score": -15.0, "score_heavy": -11.0, "score_light": -11.0}
## Per-cue pitch jitter (+/- fraction) and gain jitter (+/- dB) on every play.
const JITTER := {"hover": 0.03, "click": 0.025, "toggle_on": 0.02, "toggle_off": 0.02, "slide": 0.04,
	"drag_pick": 0.025, "drop": 0.025, "error": 0.02, "success": 0.02, "tink": 0.035, "snap": 0.05}
const GAIN_JITTER := 1.2
## Minigame `sfx` names -> [cue, pitch multiplier, extra dB].
const GAME_MAP := {
	"tink": ["tink", 1.0, 0.0], "snap": ["snap", 1.0, 0.0], "crunch": ["crunch", 1.0, 0.0],
	"crack": ["crack", 1.0, 0.0], "score_done": ["tink", 1.25, -4.0],
	"stock_crack": ["crack", 1.15, -5.0], "stock_blowout": ["crack", 1.15, -5.0],
	"beat_perfect": ["tink", 1.33, 0.0], "beat_good": ["tink", 1.0, -3.0], "beat_miss": ["error", 1.0, -2.0],
	"slip": ["crunch", 0.8, -5.0], "notch": ["crack", 0.9, 0.0], "done": ["success", 1.0, 0.0],
}
const EDGE_LOOP := {"grind": "grind", "foil": "tape", "solder": "sizzle"}
const DEFAULTS := {"sfx_volume": 0.8, "sfx_ui": true, "sfx_hover": false}
## Score-feel blend: warning layer starts fading in at this edge_proximity, reaching WARN_MAX at the edge.
const WARN_START := 0.5
const WARN_MAX := 0.7

static var instance: Sfx
static var volume := 0.8
static var ui_on := true
static var hover_on := false
static var pack := {"id": "", "pitch": 1.0, "db": 0.0}  ## pet town sound pack: a pitch/gain profile on UI cues
static var counts := {}
static var last_cue := ""
static var last_variant := 0
static var score_weights := {"score": 0.0, "score_heavy": 0.0, "score_light": 0.0}
static var _streams := {}  ## cue -> Array[AudioStreamWAV] (one per variant)
static var _loaded := false
static var _last_pick := {}
static var _tuning: Script = null
static var _tuning_checked := false

var _players: Array[AudioStreamPlayer] = []
var _next := 0
var _loops := {}  ## cue -> AudioStreamPlayer
var _games: Array = []  ## nodes with an sfx signal, polled for loops
var _rng := RandomNumberGenerator.new()
var _warm: Array = []  ## [cue, variant] still to synthesize, one per frame


# ---------- install / settings ----------

static func install(from: Node) -> Sfx:
	load_settings()
	if is_instance_valid(instance) and instance.is_inside_tree():
		return instance
	var tree := from.get_tree()
	if tree == null:
		return null
	instance = Sfx.new()
	instance.name = "Sfx"
	tree.root.add_child.call_deferred(instance)
	return instance


static func load_settings() -> void:
	var cf := ConfigFile.new()
	var ok := cf.load(SETTINGS_PATH) == OK
	volume = clampf(float(cf.get_value("ui", "sfx_volume", DEFAULTS.sfx_volume)) if ok else DEFAULTS.sfx_volume, 0.0, 1.0)
	ui_on = (str(cf.get_value("ui", "sfx_ui", "true")) == "true") if ok else true
	hover_on = (str(cf.get_value("ui", "sfx_hover", "false")) == "true") if ok else false
	set_pack(str(cf.get_value("ui", "sound_pack", "")) if ok else "", false)
	_loaded = true
	_apply_volume()


static func _save(key: String, value: Variant) -> void:
	var cf := ConfigFile.new()
	cf.load(SETTINGS_PATH)
	cf.set_value("ui", key, value)
	cf.save(SETTINGS_PATH)


## Sound packs from the pet town ("" = the default sounds). They retune the UI cues only.
static func set_pack(id: String, persist := true) -> void:
	pack = {"id": "", "pitch": 1.0, "db": 0.0}
	for d in PetTown.sound_pack_defs():
		if str(d.get("id", "")) == id and id != "":
			pack = {"id": id, "pitch": float(d.get("pitch", 1.0)), "db": float(d.get("db", 0.0))}
	if persist:
		_save("sound_pack", pack.id)


static func set_volume(v: float, persist := true) -> void:
	volume = clampf(v, 0.0, 1.0)
	_apply_volume()
	if persist:
		_save("sfx_volume", str(snappedf(volume, 0.01)))


static func set_ui_sounds(on: bool, persist := true) -> void:
	ui_on = on
	if persist:
		_save("sfx_ui", "true" if on else "false")


static func set_hover_sounds(on: bool, persist := true) -> void:
	hover_on = on
	if persist:
		_save("sfx_hover", "true" if on else "false")


static func reset_defaults(persist := false) -> void:
	set_volume(DEFAULTS.sfx_volume, persist)
	set_ui_sounds(DEFAULTS.sfx_ui, persist)
	set_hover_sounds(DEFAULTS.sfx_hover, persist)


static func _apply_volume() -> void:
	if AudioServer.bus_count == 0:
		return
	AudioServer.set_bus_mute(0, volume <= 0.001)
	AudioServer.set_bus_volume_db(0, linear_to_db(maxf(volume, 0.001)))


## Base level of a cue in dB: Tuning.get_f("sfx_db_<cue>") when the tuning script exists, else LEVEL.
static func level_db(cue: String) -> float:
	var d := float(LEVEL.get(cue, -12.0))
	if not _tuning_checked:
		_tuning_checked = true
		if ResourceLoader.exists(TUNING_PATH):
			_tuning = load(TUNING_PATH) as Script
	if _tuning != null and _tuning.has_method("get_f"):
		return float(_tuning.call("get_f", "sfx_db_" + cue, d))
	return d


# ---------- playing ----------

## Plays a cue (one-shot), picking a variant and a little random pitch / gain. Returns false when
## it was suppressed.
static func play(cue: String, pitch := 1.0, db := 0.0) -> bool:
	if not CUES.has(cue):
		return false
	if UI_CUES.has(cue) and (not ui_on or (cue == "hover" and not hover_on)):
		return false
	counts[cue] = int(counts.get(cue, 0)) + 1
	last_cue = cue
	if is_instance_valid(instance) and instance.is_inside_tree():
		instance._play(cue, pitch, db)
	return true


static func loop_start(cue: String) -> void:
	if is_instance_valid(instance) and instance.is_inside_tree() and LOOP_CUES.has(cue):
		instance._loop(cue, true)


static func loop_stop(cue := "") -> void:
	if is_instance_valid(instance):
		for k in (LOOP_CUES if cue == "" else [cue]):
			instance._loop(k, false)


## Variant `v` of a cue (0 = the reference take).
static func stream(cue: String, v := 0) -> AudioStreamWAV:
	if not _streams.has(cue):
		_streams[cue] = []
		(_streams[cue] as Array).resize(VARIANTS)
	var arr: Array = _streams[cue]
	v = clampi(v, 0, VARIANTS - 1)
	if arr[v] == null:
		arr[v] = _make(cue, v)
	return arr[v]


static func variants(cue: String) -> Array:
	var out := []
	for v in VARIANTS:
		out.append(stream(cue, v))
	return out


## Picks a variant index different from the last one played for this cue.
static func pick_variant(cue: String, r: RandomNumberGenerator) -> int:
	var prev := int(_last_pick.get(cue, -1))
	var v := r.randi_range(0, VARIANTS - 1)
	if v == prev:
		v = (v + 1 + r.randi_range(0, VARIANTS - 2)) % VARIANTS
	_last_pick[cue] = v
	return v


## Scoring blend weights (0..1) for the three score layers.
## state: "good" / "heavy" / "light"; prox: 0 (band centre) .. 1 (at the band edge);
## side: +1 when nearer the heavy edge, -1 nearer the light edge.
static func score_mix(state: String, prox: float, side: float) -> Dictionary:
	prox = clampf(prox, 0.0, 1.0)
	match state:
		"heavy":
			return {"score": 0.25, "score_heavy": 1.0, "score_light": 0.0}
		"light":
			return {"score": 0.15, "score_heavy": 0.0, "score_light": 1.0}
	var w := smoothstep(WARN_START, 1.0, prox) * WARN_MAX
	return {"score": 1.0 - 0.35 * w, "score_heavy": w if side > 0.0 else 0.0, "score_light": w if side < 0.0 else 0.0}


## Reads the scoring state from a CutMinigame-like node: {"state", "prox", "side"}.
static func cut_feel(c: Object) -> Dictionary:
	var p := float(c.get("pressure")) if "pressure" in c else 0.5
	var lo := 0.4
	var hi := 0.7
	if c.has_method("band_low") and c.has_method("band_high"):
		lo = float(c.call("band_low"))
		hi = float(c.call("band_high"))
	var mid := (lo + hi) * 0.5
	var half := maxf((hi - lo) * 0.5, 1e-4)
	# The sound follows raw pressure right away: it is the early warning. The grace time
	# (pressure_state) only delays the score penalty, not what you hear.
	var state := "light" if p < lo else ("heavy" if p > hi else "good")
	var prox := clampf(absf(p - mid) / half, 0.0, 1.0)
	return {"state": state, "prox": prox, "side": 1.0 if p >= mid else -1.0}


func _ready() -> void:
	_rng.randomize()
	process_mode = Node.PROCESS_MODE_ALWAYS
	for i in POOL:
		var p := AudioStreamPlayer.new()
		add_child(p)
		_players.append(p)
	var tree := get_tree()
	tree.node_added.connect(_on_node_added)
	_walk(tree.root)
	if DisplayServer.get_name() != "headless":
		for c in CUES:  # warm the reference takes so the first click never stalls
			stream(c, 0)
		for v in range(1, VARIANTS):  # the rest one per frame
			for c in CUES:
				_warm.append([c, v])


func _play(cue: String, pitch: float, db: float) -> void:
	var p: AudioStreamPlayer = null
	for i in POOL:
		var q := _players[(_next + i) % POOL]
		if not q.playing:
			p = q
			_next = (_next + i + 1) % POOL
			break
	if p == null:
		p = _players[_next]
		_next = (_next + 1) % POOL
	var j := float(JITTER.get(cue, 0.06))
	var v := pick_variant(cue, _rng)
	last_variant = v
	p.stream = stream(cue, v)
	var ui := UI_CUES.has(cue)
	p.pitch_scale = clampf(pitch * (float(pack.pitch) if ui else 1.0) * _rng.randf_range(1.0 - j, 1.0 + j), 0.3, 3.0)
	p.volume_db = level_db(cue) + db + (float(pack.db) if ui else 0.0) + _rng.randf_range(-GAIN_JITTER, GAIN_JITTER)
	p.play()


func _loop(cue: String, on: bool) -> void:
	var p: AudioStreamPlayer = _loops.get(cue)
	if on:
		if p == null:
			p = AudioStreamPlayer.new()
			p.volume_db = level_db(cue)
			add_child(p)
			_loops[cue] = p
		if not p.playing:
			p.stream = stream(cue, pick_variant(cue, _rng))
			p.pitch_scale = _rng.randf_range(0.96, 1.04)
			if not SCORE_LAYERS.has(cue):
				p.volume_db = level_db(cue) + _rng.randf_range(-GAIN_JITTER, GAIN_JITTER)
			p.play()
	elif p != null and p.playing:
		p.stop()


func _process(dt: float) -> void:
	if not _warm.is_empty():
		var w: Array = _warm.pop_back()
		stream(String(w[0]), int(w[1]))
	var want := {}
	var target := {"score": 0.0, "score_heavy": 0.0, "score_light": 0.0}
	for i in range(_games.size() - 1, -1, -1):
		var g = _games[i]
		if not is_instance_valid(g) or not (g as Node).is_inside_tree():
			_games.remove_at(i)
			continue
		if not (g is CanvasItem and (g as CanvasItem).is_visible_in_tree()):
			continue
		if g is EdgeRun:
			var e := g as EdgeRun
			if e.phase == EdgeRun.Phase.RUN and e.advance_held:
				want[EDGE_LOOP.get(e.mode, "grind")] = true
		elif g is CutMinigame:
			var c := g as CutMinigame
			if c.phase == CutMinigame.Phase.SCORE and c.cutter_down:
				var f := cut_feel(c)
				target = score_mix(String(f["state"]), float(f["prox"]), float(f["side"]))
				for k in SCORE_LAYERS:
					want[k] = true
	# Smooth the blend (~30 ms) so layer changes never click, but stay quick enough to react to.
	var a := clampf(dt / 0.03, 0.0, 1.0)
	for k in SCORE_LAYERS:
		score_weights[k] = lerpf(float(score_weights[k]), float(target[k]), a) if want.has(k) else 0.0
	for k in LOOP_CUES:
		_loop(k, want.has(k))
	for k in SCORE_LAYERS:
		var p: AudioStreamPlayer = _loops.get(k)
		if p != null and p.playing:
			p.volume_db = level_db(k) + linear_to_db(maxf(float(score_weights[k]), 0.0005))


# ---------- hooks ----------

func _walk(n: Node) -> void:
	_on_node_added(n)
	for c in n.get_children(true):
		_walk(c)


func _on_node_added(n: Node) -> void:
	if n == self or n.has_meta("_sfx_hooked"):
		return
	if n is BaseButton:
		n.set_meta("_sfx_hooked", true)
		var b := n as BaseButton
		b.button_down.connect(_on_button_down.bind(b))
		b.mouse_entered.connect(_on_hover.bind(b))
	elif n is Window and (n is Popup or n is AcceptDialog) and n.get_class() != "TooltipPanel":
		n.set_meta("_sfx_hooked", true)
		var w := n as Window
		w.about_to_popup.connect(func() -> void:
			if not w.has_meta("sfx_off"): play("open_popup"))
		if w.has_signal("popup_hide"):
			w.connect("popup_hide", func() -> void:
				if not w.has_meta("sfx_off"): play("close_popup"))
	elif n.has_signal("sfx"):
		n.set_meta("_sfx_hooked", true)
		n.connect("sfx", _on_game_sfx)
		_games.append(n)
		if n is CutMinigame:
			n.connect("finished", func(_r: Dictionary) -> void: play("success"))


func _on_button_down(b: BaseButton) -> void:
	if b.has_meta("sfx_off"):
		return
	var cue := String(b.get_meta("sfx_cue", ""))
	if cue == "none":
		return
	if cue == "":
		cue = "click"
		if b.toggle_mode:
			var stays_on := b.button_pressed and b.button_group != null and not b.button_group.allow_unpress
			cue = "toggle_on" if (not b.button_pressed or stays_on) else "toggle_off"
	play(cue)


func _on_hover(b: BaseButton) -> void:
	if hover_on and not b.disabled and not b.has_meta("sfx_off"):
		play("hover")


func _on_game_sfx(game_name: String) -> void:
	var m: Array = GAME_MAP.get(game_name, [])
	if not m.is_empty():
		play(String(m[0]), float(m[1]), float(m[2]))


# ---------- synthesis ----------

## Builds variant `v` of a cue. Variant 0 is the reference take; others re-seed the noise and nudge
## pitch / brightness / timing by a few percent.
static func _make(cue: String, v := 0) -> AudioStreamWAV:
	var r := RandomNumberGenerator.new()
	r.seed = hash(cue) + v * 7919
	var k: float = 1.0 + float([0.0, 0.045, -0.04, 0.025][v % 4])  # pitch / brightness nudge
	var s := PackedFloat32Array()
	var loop := LOOP_CUES.has(cue)
	match cue:
		# --- UI: crisp, quiet, filtered, no glide ---
		"click":
			s = _tick(r, 0.03, 2900.0 * k, 1.1, 0.0016, 1250.0 * k, 0.0045, 0.3)
		"hover":
			s = _tick(r, 0.016, 4600.0 * k, 2.0, 0.0012, 0.0, 0.0, 0.0)
		"toggle_on":
			s = _tick(r, 0.024, 3300.0 * k, 1.2, 0.0010, 1500.0 * k, 0.0030, 0.32)
			_mix(s, _scaled(_tick(r, 0.016, 3800.0 * k, 1.4, 0.0008, 0.0, 0.0, 0.0), 0.45), int(0.016 * RATE))
		"toggle_off":
			s = _scaled(_tick(r, 0.014, 2600.0 * k, 1.4, 0.0008, 0.0, 0.0, 0.0), 0.4)
			_mix(s, _tick(r, 0.024, 2200.0 * k, 1.1, 0.0010, 980.0 * k, 0.0030, 0.32), int(0.014 * RATE))
		"open_popup":
			s = _air(r, 0.05, 0.014, 0.012, 3000.0 * k, 0.8)
		"close_popup":
			s = _air(r, 0.04, 0.003, 0.009, 2000.0 * k, 0.8)
		"drag_pick":
			s = _tick(r, 0.026, 2200.0 * k, 1.0, 0.0013, 900.0 * k, 0.0040, 0.3)
		"drop":
			s = _tick(r, 0.038, 1500.0 * k, 0.9, 0.0016, 560.0 * k, 0.0060, 0.55)
			_lowpass(s, 4200.0)
		"slide":
			s = _tick(r, 0.014, 3400.0 * k, 1.8, 0.0010, 0.0, 0.0, 0.0)
		"error":
			s = _tick(r, 0.026, 900.0 * k, 0.9, 0.0016, 420.0 * k, 0.0050, 0.55)
			_mix(s, _scaled(_tick(r, 0.026, 900.0 * k, 0.9, 0.0016, 420.0 * k, 0.0050, 0.55), 0.85), int(0.032 * RATE))
			_lowpass(s, 3500.0)
		"success":
			s = _tick(r, 0.024, 3400.0 * k, 1.2, 0.0010, 1700.0 * k, 0.0030, 0.32)
			_mix(s, _scaled(_tick(r, 0.026, 3600.0 * k, 1.2, 0.0010, 1700.0 * k, 0.0034, 0.32), 0.8), int(0.03 * RATE))
		# --- bench ---
		"tink":
			s = _bell(0.4, 2637.0 * (1.0 + (k - 1.0) * 0.5), 0.09, 0.45)
		"snap":  # the clean break the player liked: keep it, just nudge each take
			s = _noise_burst(r, 0.03, 0.006 * k, 0.9, 0.7)
			_mix(s, _bell(0.16, 3150.0 * (1.0 + (k - 1.0) * 0.6), 0.04, 0.25), 0)
		"crunch":  # crushing the score: short gritty burst
			s = _grit(r, 0.16 * k, 260.0, 0.02, 0.6)
		"crack":  # failed break: sandy, gritty crunch (no ring), a dull fracture thud underneath
			s = _grit(r, 0.34 * k, 420.0, 0.06, 0.75)
			var thud := _noise_burst(r, 0.06, 0.012, 0.25, 0.55)
			_lowpass(thud, 700.0)
			_mix(s, thud, 0)
			_mix(s, _noise_burst(r, 0.012, 0.002, 1.0, 0.45), 0)
		"grind":
			s = _loop_noise(r, 1.2, 0.08, 0.0, 0.32, 120.0 * k, 0.25, 0.0)
		"sizzle":
			s = _loop_noise(r, 1.2, 0.9, 0.35, 0.18, 0.0, 0.0, 0.004 * k)
		"tape":
			s = _loop_noise(r, 1.2, 0.3, 0.05, 0.22, 0.0, 0.0, 0.0, 7.0 * k)
		"score":
			s = _score_zip(r, 1.2, k)
		"score_heavy":
			s = _score_crunch(r, 1.2, k)
		"score_light":
			s = _score_skate(r, 1.2, k)
	return _to_wav(s, loop)


static func _scaled(s: PackedFloat32Array, g: float) -> PackedFloat32Array:
	for i in s.size():
		s[i] *= g
	return s


## Modern UI tick: a band-passed noise transient (fc, q, decay tau) plus an optional damped sine
## "body" (body_hz, body_tau, body_amp). Fixed pitch, ~0.3 ms attack, fades to silence by `dur`.
static func _tick(r: RandomNumberGenerator, dur: float, fc: float, q: float, tau: float,
		body_hz: float, body_tau: float, body_amp: float) -> PackedFloat32Array:
	var n := int(dur * RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	for i in n:
		out[i] = r.randf_range(-1.0, 1.0) * exp(-float(i) / (tau * RATE))
	_biquad(out, "bp", fc, q)
	_normalize(out, 0.55)
	if body_hz > 0.0:
		for i in n:
			var t := float(i) / RATE
			out[i] += sin(TAU * body_hz * t) * exp(-t / body_tau) * body_amp * minf(1.0, i / (0.0003 * RATE))
	for i in n:  # gentle tail taper so nothing is cut off
		var x := float(i) / n
		out[i] *= 1.0 - x * x * x
	_biquad(out, "lp", 7000.0, 0.7)
	return out


## Soft air puff for popups: band-passed noise with a raised-cosine rise (atk) and decay tau.
static func _air(r: RandomNumberGenerator, dur: float, atk: float, tau: float, fc: float, q: float) -> PackedFloat32Array:
	var n := int(dur * RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var na := maxf(1.0, atk * RATE)
	for i in n:
		var env := 0.5 - 0.5 * cos(PI * minf(1.0, i / na))
		if i > na:
			env = exp(-(i - na) / (tau * RATE))
		out[i] = r.randf_range(-1.0, 1.0) * env
	_biquad(out, "bp", fc, q)
	_biquad(out, "lp", 6000.0, 0.7)
	for i in n:
		var x := float(i) / n
		out[i] *= 1.0 - x * x * x
	_normalize(out, 0.5)
	return out


## Sand-like grit: hundreds of tiny random grains (short band-limited clicks), dense at the start
## and trickling off; `grains_per_s` sets density, `trickle` the late-grain share.
static func _grit(r: RandomNumberGenerator, dur: float, grains_per_s: float, trickle: float, amp: float) -> PackedFloat32Array:
	var n := int(dur * RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var count := int(grains_per_s * dur * 4.0)
	for g in count:
		var at := int(pow(r.randf(), 2.2) * n) if r.randf() > trickle else r.randi_range(0, n - 1)
		var glen := r.randi_range(int(0.0004 * RATE), int(0.0025 * RATE))
		var ga := r.randf_range(0.15, 1.0) * (1.0 - float(at) / n * 0.7)
		var y := 0.0
		for i in glen:
			if at + i >= n:
				break
			y += 0.6 * (r.randf_range(-1.0, 1.0) - y)
			out[at + i] += y * ga * exp(-float(i) / (0.0005 * RATE))
	_biquad(out, "hp", 700.0, 0.7)
	_biquad(out, "lp", 6500.0, 0.7)
	_normalize(out, amp)
	return out


## Good score: a steady, even zip. Bright band-passed noise with a fast, regular grain (~68 Hz)
## and almost no level wander.
static func _score_zip(r: RandomNumberGenerator, dur: float, k: float) -> PackedFloat32Array:
	var n := int(dur * RATE)
	var xf := int(0.1 * RATE)
	var raw := PackedFloat32Array()
	raw.resize(n + xf)
	for i in n + xf:
		raw[i] = r.randf_range(-1.0, 1.0)
	_biquad(raw, "bp", 3600.0 * k, 0.9)
	var g := 68.0 * k
	for i in n + xf:
		var t := float(i) / RATE
		raw[i] *= 0.72 + 0.28 * sin(TAU * g * t)
	_normalize(raw, 0.32)
	return _seamless(raw, n, xf)


## Too heavy: crunch. Dense irregular gritty grains, lower and rougher than the zip.
static func _score_crunch(r: RandomNumberGenerator, dur: float, k: float) -> PackedFloat32Array:
	var n := int(dur * RATE)
	var xf := int(0.1 * RATE)
	var raw := PackedFloat32Array()
	raw.resize(n + xf)
	var bed := 0.0
	for i in n + xf:
		bed += 0.25 * (r.randf_range(-1.0, 1.0) - bed)
		raw[i] = bed * 0.25
	var count := int(900.0 * dur * k)
	for c in count:
		var at := r.randi_range(0, n + xf - 1)
		var glen := r.randi_range(int(0.0006 * RATE), int(0.004 * RATE))
		var ga := pow(r.randf(), 1.5) * 1.6
		var y := 0.0
		for i in glen:
			if at + i >= n + xf:
				break
			y += 0.5 * (r.randf_range(-1.0, 1.0) - y)
			raw[at + i] += y * ga * exp(-float(i) / (0.0009 * RATE))
	_biquad(raw, "hp", 250.0, 0.7)
	_biquad(raw, "lp", 3200.0 * k, 0.7)
	_normalize(raw, 0.45)
	return _seamless(raw, n, xf)


## Too light: the wheel skating. Thin, high, airy hiss that skips in and out irregularly.
static func _score_skate(r: RandomNumberGenerator, dur: float, k: float) -> PackedFloat32Array:
	var n := int(dur * RATE)
	var xf := int(0.1 * RATE)
	var raw := PackedFloat32Array()
	raw.resize(n + xf)
	for i in n + xf:
		raw[i] = r.randf_range(-1.0, 1.0)
	_biquad(raw, "hp", 4200.0 * k, 0.7)
	_biquad(raw, "bp", 6500.0 * k, 1.2)
	# irregular gate: on 30-120 ms, off 15-60 ms, smooth edges
	var gate := PackedFloat32Array()
	gate.resize(n + xf)
	var i := 0
	var on := true
	while i < n + xf:
		var seg := int(r.randf_range(0.03, 0.12) * RATE) if on else int(r.randf_range(0.015, 0.06) * RATE)
		var lvl := r.randf_range(0.6, 1.0) if on else r.randf_range(0.05, 0.2)
		for j in seg:
			if i + j < n + xf:
				gate[i + j] = lvl
		i += seg
		on = not on
	_lowpass(gate, 60.0)
	for j in n + xf:
		raw[j] *= gate[j]
	_normalize(raw, 0.22)
	return _seamless(raw, n, xf)


## Crossfades the tail (n .. n+xf) into the head so the loop has no click.
static func _seamless(raw: PackedFloat32Array, n: int, xf: int) -> PackedFloat32Array:
	var out := raw.slice(0, n)
	for i in xf:
		var t := float(i) / xf
		out[i] = raw[n + i] * (1.0 - t) + raw[i] * t
	return out


static func _normalize(s: PackedFloat32Array, peak: float) -> void:
	var m := 0.0
	for x in s:
		m = maxf(m, absf(x))
	if m > 1e-6:
		var g := peak / m
		for i in s.size():
			s[i] *= g


## In-place RBJ biquad ("lp", "hp" or "bp" constant-skirt) at fc Hz with quality q.
static func _biquad(s: PackedFloat32Array, kind: String, fc: float, q: float) -> void:
	fc = clampf(fc, 20.0, RATE * 0.45)
	var w0 := TAU * fc / RATE
	var al := sin(w0) / (2.0 * q)
	var c := cos(w0)
	var b0 := 0.0
	var b1 := 0.0
	var b2 := 0.0
	match kind:
		"lp":
			b0 = (1.0 - c) * 0.5
			b1 = 1.0 - c
			b2 = b0
		"hp":
			b0 = (1.0 + c) * 0.5
			b1 = -(1.0 + c)
			b2 = b0
		_:
			b0 = al
			b1 = 0.0
			b2 = -al
	var a0 := 1.0 + al
	var a1 := -2.0 * c
	var a2 := 1.0 - al
	b0 /= a0
	b1 /= a0
	b2 /= a0
	a1 /= a0
	a2 /= a0
	var x1 := 0.0
	var x2 := 0.0
	var y1 := 0.0
	var y2 := 0.0
	for i in s.size():
		var x := s[i]
		var y := b0 * x + b1 * x1 + b2 * x2 - a1 * y1 - a2 * y2
		x2 = x1
		x1 = x
		y2 = y1
		y1 = y
		s[i] = y


## In-place one-pole low-pass at `fc` Hz.
static func _lowpass(s: PackedFloat32Array, fc: float) -> void:
	var a := 1.0 - exp(-TAU * fc / RATE)
	var y := 0.0
	for i in s.size():
		y += a * (s[i] - y)
		s[i] = y


## Glassy bell: inharmonic partials with their own decays.
static func _bell(dur: float, f: float, tau: float, amp: float) -> PackedFloat32Array:
	var parts := [[1.0, 1.0, 1.0], [2.756, 0.45, 0.6], [5.404, 0.22, 0.4], [8.933, 0.08, 0.25]]
	var n := int(dur * RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	for p in parts:
		var fr := f * float(p[0])
		if fr >= RATE * 0.45:
			continue
		for i in n:
			var env := minf(1.0, i / (0.002 * RATE)) * exp(-float(i) / (tau * float(p[2]) * RATE))
			out[i] += sin(TAU * fr * i / RATE) * env * float(p[1]) * amp
	return out


## Noise burst; brightness 0 (dull) .. 1 (bright) sets a one-pole low-pass.
static func _noise_burst(r: RandomNumberGenerator, dur: float, tau: float, bright: float, amp: float) -> PackedFloat32Array:
	var n := int(dur * RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var a := lerpf(0.05, 0.95, bright)
	var y := 0.0
	for i in n:
		y += a * (r.randf_range(-1.0, 1.0) - y)
		out[i] = y * exp(-float(i) / (tau * RATE)) * amp
	return out


## Seamless noise bed: lp / hp one-pole, optional hum, crackle pops and amplitude flutter (Hz).
static func _loop_noise(r: RandomNumberGenerator, dur: float, lp: float, hp: float, amp: float,
		hum_hz: float, hum_amp: float, pop_rate: float, flutter := 0.0) -> PackedFloat32Array:
	var n := int(dur * RATE)
	var xf := int(0.1 * RATE)
	var raw := PackedFloat32Array()
	raw.resize(n + xf)
	var y := 0.0
	var h := 0.0
	for i in n + xf:
		y += lp * (r.randf_range(-1.0, 1.0) - y)
		var v := y
		if hp > 0.0:
			h += hp * (y - h)
			v = y - h
		if pop_rate > 0.0 and r.randf() < pop_rate:
			v += r.randf_range(-1.0, 1.0) * 1.5
		var m := 1.0
		if flutter > 0.0:
			m = 0.65 + 0.35 * sin(TAU * flutter * i / RATE + sin(TAU * 1.3 * i / RATE))
		if hum_hz > 0.0:
			v += sin(TAU * hum_hz * i / RATE) * hum_amp * (0.8 + 0.2 * sin(TAU * 3.0 * i / RATE))
		raw[i] = clampf(v * m * amp, -1.0, 1.0)
	return _seamless(raw, n, xf)


static func _mix(dst: PackedFloat32Array, src: PackedFloat32Array, at: int) -> void:
	if dst.size() < at + src.size():
		dst.resize(at + src.size())
	for i in src.size():
		dst[at + i] += src[i]


static func _to_wav(s: PackedFloat32Array, loop: bool) -> AudioStreamWAV:
	var data := PackedByteArray()
	data.resize(s.size() * 2)
	var fade := mini(64, s.size()) if not loop else 0
	for i in s.size():
		var v := s[i]
		if fade > 0 and i >= s.size() - fade:
			v *= float(s.size() - i) / fade
		data.encode_s16(i * 2, int(clampf(v, -1.0, 1.0) * 32000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.stereo = false
	w.data = data
	if loop:
		w.loop_mode = AudioStreamWAV.LOOP_FORWARD
		w.loop_begin = 0
		w.loop_end = s.size()
	return w
