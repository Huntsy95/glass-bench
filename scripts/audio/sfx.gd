class_name Sfx
extends Node
## Game-feel sounds. Every cue is synthesized at runtime into an AudioStreamWAV (no audio assets,
## no downloads): soft sine / triangle blips for the UI, filtered noise for the bench.
##
## Install once from main: Sfx.install(self). That adds one Sfx node under the tree root, which
## hooks every BaseButton that enters the tree (button_down -> click, or toggle_on / toggle_off for
## toggle buttons; mouse_entered -> hover when hover sounds are on), every popup window
## (about_to_popup -> open_popup, popup_hide -> close_popup), and every node with an
## `sfx(name)` signal (CutMinigame, EdgeRun), whose names are mapped onto cues below. While an
## EdgeRun is advancing, its grind / tape / sizzle loop plays; while the cutter scores, "score".
##
## Opt-outs (node meta): "sfx_off" = true silences a node; "sfx_cue" = "<cue>" replaces its click
## ("none" for silent). Play anything from code with Sfx.play("tink").
## Settings (section "ui" of user://settings.cfg): sfx_volume (0..1, master bus), sfx_ui, sfx_hover.
## Test hooks: Sfx.counts (cue -> times played), Sfx.last_cue.

const SETTINGS_PATH := "user://settings.cfg"
const RATE := 22050
const POOL := 8
## No "step_change" cue: playtest feedback dropped the tab swish; step tabs click like any button.
const UI_CUES := ["click", "hover", "toggle_on", "toggle_off", "open_popup", "close_popup"]
const LOOP_CUES := ["grind", "sizzle", "tape", "score"]
const CUES := ["click", "hover", "toggle_on", "toggle_off", "open_popup", "close_popup",
	"error", "success", "tink", "snap", "crunch", "crack", "grind", "sizzle", "tape", "score"]
## Per-cue base loudness (dB) and pitch jitter (+/- fraction).
const LEVEL := {"click": -6.0, "hover": -20.0, "toggle_on": -8.0, "toggle_off": -9.0,
	"open_popup": -10.0, "close_popup": -12.0, "error": -8.0, "success": -6.0, "tink": -6.0, "snap": -5.0,
	"crunch": -7.0, "crack": -4.0, "grind": -12.0, "sizzle": -14.0, "tape": -15.0, "score": -14.0}
const JITTER := {"hover": 0.03, "click": 0.012, "toggle_on": 0.01, "toggle_off": 0.01}
## Minigame `sfx` names -> [cue, pitch multiplier, extra dB].
const GAME_MAP := {
	"tink": ["tink", 1.0, 0.0], "snap": ["snap", 1.0, 0.0], "crunch": ["crunch", 1.0, 0.0],
	"crack": ["crack", 1.0, 0.0], "score_done": ["tink", 1.25, -4.0],
	"beat_perfect": ["tink", 1.33, 0.0], "beat_good": ["tink", 1.0, -3.0], "beat_miss": ["error", 1.0, -4.0],
	"slip": ["crunch", 0.8, -5.0], "notch": ["crack", 0.9, 0.0], "done": ["success", 1.0, 0.0],
}
const EDGE_LOOP := {"grind": "grind", "foil": "tape", "solder": "sizzle"}
const DEFAULTS := {"sfx_volume": 0.8, "sfx_ui": true, "sfx_hover": false}

static var instance: Sfx
static var volume := 0.8
static var ui_on := true
static var hover_on := false
static var counts := {}
static var last_cue := ""
static var _streams := {}
static var _loaded := false

var _players: Array[AudioStreamPlayer] = []
var _next := 0
var _loops := {}  ## cue -> AudioStreamPlayer
var _games: Array = []  ## nodes with an sfx signal, polled for loops
var _rng := RandomNumberGenerator.new()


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
	_loaded = true
	_apply_volume()


static func _save(key: String, value: Variant) -> void:
	var cf := ConfigFile.new()
	cf.load(SETTINGS_PATH)
	cf.set_value("ui", key, value)
	cf.save(SETTINGS_PATH)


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


# ---------- playing ----------

## Plays a cue (one-shot) with a little random pitch. Returns false when it was suppressed.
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


static func stream(cue: String) -> AudioStreamWAV:
	if not _streams.has(cue):
		_streams[cue] = _make(cue)
	return _streams[cue]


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
		for c in CUES:  # warm the cache so the first click never stalls
			stream(c)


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
	p.stream = stream(cue)
	p.pitch_scale = clampf(pitch * _rng.randf_range(1.0 - j, 1.0 + j), 0.3, 3.0)
	p.volume_db = float(LEVEL.get(cue, -8.0)) + db
	p.play()


func _loop(cue: String, on: bool) -> void:
	var p: AudioStreamPlayer = _loops.get(cue)
	if on:
		if p == null:
			p = AudioStreamPlayer.new()
			p.stream = stream(cue)
			p.volume_db = float(LEVEL.get(cue, -12.0))
			add_child(p)
			_loops[cue] = p
		if not p.playing:
			p.pitch_scale = _rng.randf_range(0.96, 1.04)
			p.play()
	elif p != null and p.playing:
		p.stop()


func _process(_dt: float) -> void:
	var want := {}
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
				want["score"] = true
	for k in LOOP_CUES:
		_loop(k, want.has(k))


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

static func _make(cue: String) -> AudioStreamWAV:
	var r := RandomNumberGenerator.new()
	r.seed = hash(cue)
	var s := PackedFloat32Array()
	var loop := LOOP_CUES.has(cue)
	match cue:
		"click":
			s = _thump(r, 200.0, 135.0, 0.8)
		"toggle_on":
			s = _thump(r, 165.0, 120.0, 0.62)
			_mix(s, _thump(r, 230.0, 175.0, 0.62), int(0.045 * RATE))
		"toggle_off":
			s = _thump(r, 225.0, 170.0, 0.6)
			_mix(s, _thump(r, 160.0, 115.0, 0.6), int(0.045 * RATE))
		"hover":
			s = _tone(0.03, 2300.0, 2300.0, 0.008, 0.25, "sine")
		"open_popup":
			s = _tone(0.08, 480.0, 920.0, 0.035, 0.4, "sine")
		"close_popup":
			s = _tone(0.07, 820.0, 430.0, 0.03, 0.35, "sine")
		"error":
			s = _tone(0.09, 330.0, 320.0, 0.05, 0.45, "tri")
			_mix(s, _tone(0.14, 262.0, 250.0, 0.07, 0.45, "tri"), int(0.085 * RATE))
		"success":
			s = _bell(0.25, 523.25, 0.12, 0.3)
			_mix(s, _bell(0.28, 659.25, 0.13, 0.3), int(0.08 * RATE))
			_mix(s, _bell(0.5, 783.99, 0.2, 0.32), int(0.16 * RATE))
		"tink":
			s = _bell(0.4, 2637.0, 0.09, 0.45)
		"snap":
			s = _noise_burst(r, 0.03, 0.006, 0.9, 0.7)
			_mix(s, _bell(0.16, 3150.0, 0.04, 0.25), 0)
		"crunch":
			s = PackedFloat32Array()
			s.resize(int(0.2 * RATE))
			for k in 9:
				_mix(s, _noise_burst(r, 0.02, 0.004, r.randf_range(0.3, 0.7), r.randf_range(0.25, 0.55)), int(r.randf_range(0.0, 0.17) * RATE))
		"crack":
			s = _noise_burst(r, 0.05, 0.01, 1.0, 0.8)
			for k in 5:
				_mix(s, _noise_burst(r, 0.015, 0.004, 0.8, r.randf_range(0.2, 0.4)), int(r.randf_range(0.02, 0.22) * RATE))
			_mix(s, _bell(0.3, 2200.0, 0.07, 0.25), 0)
		"grind":
			s = _loop_noise(r, 1.2, 0.08, 0.0, 0.32, 120.0, 0.25, 0.0)
		"sizzle":
			s = _loop_noise(r, 1.2, 0.9, 0.35, 0.18, 0.0, 0.0, 0.004)
		"tape":
			s = _loop_noise(r, 1.2, 0.3, 0.05, 0.22, 0.0, 0.0, 0.0, 7.0)
		"score":
			s = _loop_noise(r, 1.2, 0.85, 0.45, 0.2, 0.0, 0.0, 0.0, 23.0)
	return _to_wav(s, loop)


## A blip: pitch glides f0 -> f1, short attack, exponential decay with time constant tau.
static func _tone(dur: float, f0: float, f1: float, tau: float, amp: float, wave: String) -> PackedFloat32Array:
	var n := int(dur * RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var ph := 0.0
	var atk := 0.003 * RATE
	for i in n:
		var t := float(i) / n
		ph += lerpf(f0, f1, t) / RATE
		var w := sin(TAU * ph) if wave == "sine" else (2.0 * absf(2.0 * fposmod(ph, 1.0) - 1.0) - 1.0) * 0.8
		var env := minf(1.0, i / atk) * exp(-float(i) / (tau * RATE)) * (1.0 - t * t)
		out[i] = w * env * amp
	return out


## Dull hollow thump (UI click): a low sine body gliding f0 -> f1 (~120-220 Hz) with a soft 4 ms
## attack and a quick decay, a tiny woody knock (short dull noise + a damped ~520 Hz partial), all
## through a two-pole low-pass so nothing clicks bright.
static func _thump(r: RandomNumberGenerator, f0: float, f1: float, amp: float) -> PackedFloat32Array:
	var dur := 0.07
	var n := int(dur * RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var ph := 0.0
	var atk := 0.004 * RATE
	for i in n:
		var t := float(i) / n
		ph += lerpf(f0, f1, sqrt(t)) / RATE
		var env := minf(1.0, i / atk) * exp(-float(i) / (0.016 * RATE)) * (1.0 - t)
		out[i] = (sin(TAU * ph) + 0.18 * sin(TAU * ph * 2.0)) * env * amp
	var knock := _noise_burst(r, 0.012, 0.0025, 0.12, 0.22)
	for i in knock.size():
		var kt := float(i) / RATE
		knock[i] += sin(TAU * 520.0 * kt) * exp(-kt / 0.004) * 0.08 * minf(1.0, i / (0.001 * RATE))
	_mix(out, knock, int(0.001 * RATE))
	_lowpass(out, 900.0)
	_lowpass(out, 900.0)
	out.resize(n)
	return out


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
	var out := raw.slice(0, n)
	for i in xf:  # crossfade the tail into the head so the loop has no click
		var t := float(i) / xf
		out[i] = raw[n + i] * (1.0 - t) + raw[i] * t
	return out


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
