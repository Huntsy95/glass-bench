class_name Tuning
extends RefCounted
## Debug tuning registry (spec: specs/craft_flow_rework.md, "Debug tuning menu").
##
## Every number that sets difficulty or scoring lives here as a named key with a default, min, max,
## step and unit. Minigames call Tuning.get_f(key, fallback) EVERY FRAME instead of caching, so a
## slider change in the Ctrl+Shift+D menu (scripts/debug/tuning_menu.gd) applies live.
##
##   Tuning.register("grind.bit_diameter", 0.75, 0.25, 1.5, "Bit diameter", "Grind", 0.01, "in")
##   var d := Tuning.get_f("grind.bit_diameter", 0.75)   # works even if never registered
##   Tuning.changed.connect(func(key: String, value: float) -> void: ...)
##
## Only values that differ from their default (overrides) are stored, in user://tuning/overrides.json.
## Named presets are JSON files in user://tuning/presets/. Copy puts the changed values on the
## clipboard. Overrides are loaded only by Tuning.install() (the running app), never by a test
## run with --script, so a balancing session cannot leak into the test suite.
##
## Built-in keys registered below whose code has NOT been switched over yet (the owning helper may
## adopt them by replacing the constant read with Tuning.get_f(key, CONST)):
##   scripts/game/cut_minigame.gd
##     cut.<mode>.band / vmax / tol / drift / rise / decay / qte  <- DIFFICULTY[mode][...]
##        (mode = apprentice / artisan / master; decay is "pressure fall speed")
##     cut.drift_freq_slow / cut.drift_freq_fast       <- DRIFT_FREQ_SLOW / DRIFT_FREQ_FAST
##     cut.tension_base / cut.tension_accel            <- TENSION_BASE / TENSION_ACCEL (break slider speed)
##     cut.target_w_safe / cut.target_w_risky          <- TARGET_W_SAFE / TARGET_W_RISKY (break zone size max / min)
##     cut.target_offset_max                           <- TARGET_OFFSET_MAX (zone position variance by risk)
##     cut.start_radius / cut.continue_radius          <- START_RADIUS / CONTINUE_RADIUS
##     cut.repair_ring / repair_great / repair_good / repair_bad_penalty <- REPAIR_* constants
##     cut.grind_allowance                             <- spec value, 1/16 in (score_poly offset)
##   scripts/game/score_line.gd
##     cut.peak_zone                                   <- PEAK_ZONE
##     cut.blowout_relief_done / cut.blowout_no_relief / cut.blowout_missing_relief
##        <- the 0.25 / 0.6 / 0.18 concave terms in blowout_probability()
##     score.grade_s / grade_a / grade_b               <- GRADE_S / GRADE_A / GRADE_B
##   scripts/ui/layout_view.gd
##     layout.rotate_step_deg / layout.rotate_fine_deg <- ROTATE_STEP_DEG / ROTATE_FINE_DEG
##   scripts/audio/sfx.gd
##     sfx.level.<cue> (dB) / sfx.jitter.<cue>         <- LEVEL[cue] / JITTER[cue]
## Already wired: edge.* (scripts/game/edge_run.gd), debug.game_speed (Engine.time_scale),
## debug.show_hitboxes (read with Tuning.show_hitboxes()).

const DIR := "user://tuning"
const OVERRIDES_FILE := "overrides.json"
const PRESET_DIR := "presets"
const GAME_SPEED := "debug.game_speed"
const SHOW_HITBOXES := "debug.show_hitboxes"
const DEBUG_GROUP := "Debug"

## `Tuning.changed` (key: String, value: float) fires whenever a value changes: a slider, a reset,
## a preset load. GDScript has no static signals, and `Tuning.changed` already names the script
## resource's own `changed` signal, so that is the one we emit, with the two arguments.
## (Godot only emits it bare when a script resource is edited in the editor, never in play.)
static var changed: Signal  ## declared for the parser only; Tuning.changed resolves to the script's signal
static var _script: Script

## Folder for overrides and presets; tests point it elsewhere.
static var dir := DIR
## Tests (and --dev launches) can force the menu on; see enabled().
static var force_enabled := false

static var _defs := {}       ## key -> {default, min, max, step, unit, label, group, order, transient}
static var _over := {}       ## key -> float (only values that differ from the default)
static var _groups: Array[String] = []
static var _order := 0
static var _builtin_done := false
static var _menu: Node = null


static func _emit(key: String, value: float) -> void:
	if _script == null:
		_script = load("res://scripts/debug/tuning.gd")
	_script.emit_signal("changed", key, value)


# --- registry ----------------------------------------------------------------------------------

## Declares a tunable. Safe to call again (e.g. every time a minigame starts): the latest
## definition wins and any saved override is kept (clamped to the new range).
static func register(key: String, default: float, min_v: float, max_v: float, label := "", group := "Misc",
		step := 0.0, unit := "", transient := false) -> void:
	_ensure_builtin()
	_register(key, default, min_v, max_v, label, group, step, unit, transient)


static func _register(key: String, default: float, min_v: float, max_v: float, label: String, group: String,
		step: float, unit: String, transient := false) -> void:
	var lo := minf(min_v, max_v)
	var hi := maxf(min_v, max_v)
	lo = minf(lo, default)
	hi = maxf(hi, default)
	if step <= 0.0:
		step = _auto_step(hi - lo)
	var order: int = _defs[key]["order"] if _defs.has(key) else _next_order()
	_defs[key] = {"default": default, "min": lo, "max": hi, "step": step, "unit": unit,
		"label": label if label != "" else key, "group": group if group != "" else "Misc",
		"order": order, "transient": transient}
	if not _groups.has(_defs[key]["group"]):
		_groups.append(String(_defs[key]["group"]))
	if _over.has(key):
		_over[key] = clampf(float(_over[key]), lo, hi)
		if is_equal_approx(float(_over[key]), default):
			_over.erase(key)


static func _next_order() -> int:
	_order += 1
	return _order


static func _auto_step(span: float) -> float:
	if span <= 0.0:
		return 0.001
	var s := pow(10.0, floorf(log(span) / log(10.0)) - 2.0)
	return maxf(s, 0.0001)


## The live value of `key`: the override if one is set, else the registered default, else `default`.
static func get_f(key: String, default: float) -> float:
	if _over.has(key):
		return float(_over[key])
	if not _builtin_done:
		_ensure_builtin()
		if _over.has(key):
			return float(_over[key])
	if _defs.has(key):
		return float(_defs[key]["default"])
	return default


static func get_i(key: String, default: int) -> int:
	return roundi(get_f(key, float(default)))


static func get_b(key: String, default: bool) -> bool:
	return get_f(key, 1.0 if default else 0.0) >= 0.5


## Sets a value (clamped to its range). Back to the default removes the override.
static func set_f(key: String, value: float, persist := true) -> void:
	_ensure_builtin()
	var d: Dictionary = _defs.get(key, {})
	var v := value
	if not d.is_empty():
		v = clampf(v, float(d["min"]), float(d["max"]))
	var before := get_f(key, v)
	if not d.is_empty() and is_equal_approx(v, float(d["default"])):
		_over.erase(key)
	else:
		_over[key] = v
	if key == GAME_SPEED:
		Engine.time_scale = get_f(GAME_SPEED, 1.0)
	if persist and not (bool(d.get("transient", false))):
		save()
	if not is_equal_approx(before, v):
		_emit(key, get_f(key, v))


static func reset(key: String, persist := true) -> void:
	_ensure_builtin()
	if not _over.has(key):
		return
	_over.erase(key)
	if key == GAME_SPEED:
		Engine.time_scale = 1.0
	if persist:
		save()
	_emit(key, get_f(key, 0.0))


static func reset_group(group: String, persist := true) -> void:
	for k in keys(group):
		reset(k, false)
	if persist:
		save()


static func reset_all(persist := true) -> void:
	for k in _over.keys():
		reset(String(k), false)
	if persist:
		save()


static func is_registered(key: String) -> bool:
	_ensure_builtin()
	return _defs.has(key)


static func is_changed(key: String) -> bool:
	return _over.has(key)


## The definition of `key` ({} if it was never registered).
static func def(key: String) -> Dictionary:
	_ensure_builtin()
	return (_defs.get(key, {}) as Dictionary).duplicate()


static func groups() -> Array[String]:
	_ensure_builtin()
	return _groups.duplicate()


## Registered keys, in registration order; only those of `group` when given.
static func keys(group := "") -> Array[String]:
	_ensure_builtin()
	var out: Array[String] = []
	for k in _defs:
		if group == "" or String(_defs[k]["group"]) == group:
			out.append(String(k))
	out.sort_custom(func(a: String, b: String) -> bool: return int(_defs[a]["order"]) < int(_defs[b]["order"]))
	return out


## key -> value for every value that differs from its default.
static func overrides() -> Dictionary:
	return _over.duplicate()


static func show_hitboxes() -> bool:
	return get_b(SHOW_HITBOXES, false)


static func game_speed() -> float:
	return get_f(GAME_SPEED, 1.0)


# --- access ------------------------------------------------------------------------------------

## Debug builds, or a release build launched with --dev. Players never see the menu.
static func enabled() -> bool:
	if force_enabled or OS.is_debug_build():
		return true
	return OS.get_cmdline_args().has("--dev") or OS.get_cmdline_user_args().has("--dev")


static func _under_test() -> bool:
	return OS.get_cmdline_args().has("--script") or OS.get_cmdline_args().has("-s")


## Called once by main.gd: loads saved overrides (except under a --script test run) and adds the
## Ctrl+Shift+D overlay. Returns the menu node (null when the menu is disabled).
static func install(host: Node, load_saved := true) -> Node:
	_ensure_builtin()
	if load_saved and not _under_test():
		load_overrides()
	if not enabled():
		return null
	if is_instance_valid(_menu) and _menu.is_inside_tree():
		return _menu
	var m: Node = load("res://scripts/debug/tuning_menu.gd").new()
	host.add_child(m)
	_menu = m
	return m


# --- persistence -------------------------------------------------------------------------------

static func overrides_path() -> String:
	return dir.path_join(OVERRIDES_FILE)


static func presets_dir() -> String:
	return dir.path_join(PRESET_DIR)


static func _saveable() -> Dictionary:
	var out := {}
	for k in _over:
		if not bool((_defs.get(k, {}) as Dictionary).get("transient", false)):
			out[k] = float(_over[k])
	return out


static func save() -> bool:
	DirAccess.make_dir_recursive_absolute(dir)
	return _write_json(overrides_path(), _saveable())


## Replaces the current overrides with the saved ones (emitting `changed` for each value that moves).
static func load_overrides() -> void:
	_ensure_builtin()
	_apply_values(_read_json(overrides_path()), false)


static func _apply_values(values: Dictionary, persist: bool) -> void:
	var before := {}
	for k in _over:
		before[k] = true
	for k in values:
		before[k] = true
	var keep := {}  # transient values (game speed, hitboxes) survive a preset / file load
	for k in _over:
		if bool((_defs.get(k, {}) as Dictionary).get("transient", false)):
			keep[k] = _over[k]
	var old := {}
	for k in before:
		old[k] = get_f(String(k), 0.0)
	_over = keep
	for k in values:
		var key := String(k)
		var v := float(values[k])
		var d: Dictionary = _defs.get(key, {})
		if not d.is_empty():
			v = clampf(v, float(d["min"]), float(d["max"]))
			if is_equal_approx(v, float(d["default"])):
				continue
		_over[key] = v
	if persist:
		save()
	for k in before:
		var now := get_f(String(k), 0.0)
		if not is_equal_approx(now, float(old[k])):
			_emit(String(k), now)


static func _clean_name(preset: String) -> String:
	var s := preset.strip_edges().validate_filename().replace(" ", "_")
	return s.substr(0, 48)


static func save_preset(preset: String) -> bool:
	var n := _clean_name(preset)
	if n == "":
		return false
	DirAccess.make_dir_recursive_absolute(presets_dir())
	return _write_json(presets_dir().path_join(n + ".json"), _saveable())


static func load_preset(preset: String) -> bool:
	var path := presets_dir().path_join(_clean_name(preset) + ".json")
	if not FileAccess.file_exists(path):
		return false
	_apply_values(_read_json(path), true)
	return true


static func delete_preset(preset: String) -> bool:
	var path := presets_dir().path_join(_clean_name(preset) + ".json")
	return FileAccess.file_exists(path) and DirAccess.remove_absolute(path) == OK


static func list_presets() -> Array[String]:
	var out: Array[String] = []
	var d := DirAccess.open(presets_dir())
	if d == null:
		return out
	for f in d.get_files():
		if f.get_extension() == "json":
			out.append(f.get_basename())
	out.sort()
	return out


## The changed values as text, one per line, ready to paste to the builder as new defaults.
static func changed_text() -> String:
	_ensure_builtin()
	var lines: Array[String] = []
	var ks: Array = _over.keys()
	ks.sort_custom(func(a, b) -> bool:
		return int((_defs.get(a, {}) as Dictionary).get("order", 1 << 30)) < int((_defs.get(b, {}) as Dictionary).get("order", 1 << 30)))
	for k in ks:
		var d: Dictionary = _defs.get(k, {})
		if bool(d.get("transient", false)):
			continue
		var line := "%s = %s" % [k, _fmt(float(_over[k]))]
		if not d.is_empty():
			line += "  (default %s; %s / %s)" % [_fmt(float(d["default"])), d["group"], d["label"]]
		lines.append(line)
	if lines.is_empty():
		return "Glass Bench tuning: no changes from the defaults."
	return "Glass Bench tuning changes:\n" + "\n".join(lines)


static func copy_to_clipboard() -> String:
	var t := changed_text()
	DisplayServer.clipboard_set(t)
	return t


static func _fmt(v: float) -> String:
	var s := "%.4f" % v
	s = s.rstrip("0")
	return s.rstrip(".") if s.ends_with(".") else s


static func _write_json(path: String, data: Dictionary) -> bool:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(JSON.stringify(data, "\t", true))
	return true


static func _read_json(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if parsed is Dictionary:
		var out := {}
		for k in parsed:
			if parsed[k] is float or parsed[k] is int:
				out[String(k)] = float(parsed[k])
		return out
	return {}


## Test helper: forget every override and definition (built-ins come back on next use).
static func _clear_for_tests() -> void:
	_defs = {}
	_over = {}
	_groups = []
	_order = 0
	_builtin_done = false
	Engine.time_scale = 1.0


# --- built-in tunables -------------------------------------------------------------------------

static func _consts(path: String) -> Dictionary:
	if not ResourceLoader.exists(path):
		return {}
	var s := load(path) as Script
	return s.get_script_constant_map() if s != null else {}


static func _c(m: Dictionary, name: String, fallback: float) -> float:
	var v: Variant = m.get(name, fallback)
	return float(v) if (v is float or v is int) else fallback


static func _ensure_builtin() -> void:
	if _builtin_done:
		return
	_builtin_done = true
	# Debug helpers (not saved: a slowed game or hitboxes left on would confuse the next launch).
	_register(GAME_SPEED, 1.0, 0.25, 2.0, "Game speed", DEBUG_GROUP, 0.05, "x", true)
	_register(SHOW_HITBOXES, 0.0, 0.0, 1.0, "Show hitboxes", DEBUG_GROUP, 1.0, "", true)

	# Cut (cut_minigame.gd / score_line.gd constants; see the header for which are wired).
	var cm := _consts("res://scripts/game/cut_minigame.gd")
	var sl := _consts("res://scripts/game/score_line.gd")
	_register("cut.grind_allowance", 1.0 / 16.0, 0.0, 1.0 / 8.0, "Grind allowance", "Cut", 1.0 / 128.0, "in")
	var diff: Dictionary = cm.get("DIFFICULTY", {})
	var fallback_diff := {
		"apprentice": {"band": 0.15, "vmax": 4.5, "tol": 3.0 / 32.0, "drift": 0.035, "rise": 0.78, "decay": 0.192, "qte": 0.8},
		"artisan": {"band": 0.105, "vmax": 3.2, "tol": 1.0 / 16.0, "drift": 0.065, "rise": 0.9, "decay": 0.228, "qte": 1.0},
		"master": {"band": 0.08, "vmax": 2.5, "tol": 1.0 / 20.0, "drift": 0.085, "rise": 1.02, "decay": 0.264, "qte": 1.25},
	}
	var fields := [
		["decay", "Pressure fall speed", 0.0, 1.5, 0.002, "/s"],
		["rise", "Pressure rise speed", 0.1, 3.0, 0.01, "/s"],
		["band", "Pressure band width", 0.02, 0.4, 0.005, ""],
		["drift", "Band drift", 0.0, 0.3, 0.005, ""],
		["tol", "Score line tolerance", 0.01, 0.25, 1.0 / 256.0, "in"],
		["vmax", "Max score speed", 0.5, 10.0, 0.1, "in/s"],
		["qte", "Break slider speed x", 0.25, 3.0, 0.05, "x"],
	]
	for mode in ["apprentice", "artisan", "master"]:
		var cfg: Dictionary = diff.get(mode, fallback_diff[mode])
		for f in fields:
			var v: float = float(cfg.get(f[0], fallback_diff[mode][f[0]]))
			_register("cut.%s.%s" % [mode, f[0]], v, f[2], f[3], "%s (%s)" % [f[1], String(mode).capitalize()], "Cut", f[4], f[5])
	_register("cut.drift_freq_slow", _c(cm, "DRIFT_FREQ_SLOW", 1.0), 0.0, 6.0, "Band wander freq (slow)", "Cut", 0.05, "rad/s")
	_register("cut.drift_freq_fast", _c(cm, "DRIFT_FREQ_FAST", 2.6), 0.0, 8.0, "Band wander freq (fast)", "Cut", 0.05, "rad/s")
	_register("cut.tension_base", _c(cm, "TENSION_BASE", 1.3), 0.1, 6.0, "Break slider speed", "Cut", 0.05, "rad/s")
	_register("cut.tension_accel", _c(cm, "TENSION_ACCEL", 0.6), 0.0, 4.0, "Break slider speed-up", "Cut", 0.05, "rad/s2")
	_register("cut.target_w_safe", _c(cm, "TARGET_W_SAFE", 0.28), 0.02, 0.8, "Break zone size (max, safe)", "Cut", 0.005, "")
	_register("cut.target_w_risky", _c(cm, "TARGET_W_RISKY", 0.08), 0.01, 0.6, "Break zone size (min, risky)", "Cut", 0.005, "")
	_register("cut.crit_min", _c(cm, "CRIT_MIN", 0.06), 0.0, 1.0, "Crit zone share of window (bad score)", "Cut", 0.01, "")
	_register("cut.crit_max", _c(cm, "CRIT_MAX", 0.6), 0.0, 1.0, "Crit zone share of window (max score)", "Cut", 0.01, "")
	_register("cut.crit_curve", _c(cm, "CRIT_CURVE", 1.6), 0.1, 5.0, "Crit zone curve (higher = only great scores grow it)", "Cut", 0.05, "")
	_register("score.crit_bonus", _c(cm, "CRIT_BONUS", 3.0), 0.0, 20.0, "Points per crit snap", "Score", 0.5, "")
	_register("cut.target_offset_max", _c(cm, "TARGET_OFFSET_MAX", 0.32), 0.0, 0.5, "Zone position variance by risk", "Cut", 0.01, "")
	_register("cut.peak_zone", _c(sl, "PEAK_ZONE", 0.86), 0.3, 1.0, "Break peak zone", "Cut", 0.01, "")
	_register("cut.blowout_relief_done", 0.25, 0.0, 1.0, "Blowout weight, curve with relief", "Cut", 0.01, "")
	_register("cut.blowout_no_relief", 0.6, 0.0, 1.5, "Blowout weight, curve without relief", "Cut", 0.01, "")
	_register("cut.blowout_missing_relief", 0.18, 0.0, 0.6, "Blowout chance, skipped relief", "Cut", 0.01, "")
	_register("cut.start_radius", _c(cm, "START_RADIUS", 0.3), 0.05, 1.0, "Score start radius", "Cut", 0.01, "in")
	_register("cut.continue_radius", _c(cm, "CONTINUE_RADIUS", 0.2), 0.05, 1.0, "Score continue radius", "Cut", 0.01, "in")
	_register("cut.repair_ring", _c(cm, "REPAIR_RING", 0.35), 0.05, 1.0, "Repair bead hit radius", "Cut", 0.01, "in")
	_register("cut.repair_great", _c(cm, "REPAIR_GREAT", 1.0 / 16.0), 0.0, 0.5, "Repair great within", "Cut", 0.005, "in")
	_register("cut.repair_good", _c(cm, "REPAIR_GOOD", 0.14), 0.0, 0.75, "Repair good within", "Cut", 0.005, "in")
	_register("cut.repair_bad_penalty", _c(cm, "REPAIR_BAD_PENALTY", 6.0), 0.0, 30.0, "Bad repair penalty", "Cut", 0.5, "pts")

	# Edge run (Grind / Foil / Solder skins of edge_run.gd; read live there).
	var er := _consts("res://scripts/game/edge_run.gd")
	_register("edge.drift_base", _c(er, "DRIFT_BASE", 0.22), 0.0, 1.0, "Drift on straights", "Edge run", 0.01, "/in")
	_register("edge.drift_curve", _c(er, "DRIFT_CURVE", 0.4), 0.0, 2.0, "Extra drift on curves", "Edge run", 0.01, "")
	_register("edge.steer_rate", _c(er, "STEER_RATE", 1.7), 0.2, 5.0, "Steer speed (A / D)", "Edge run", 0.05, "/s")
	_register("edge.wheel_nudge", _c(er, "WHEEL_NUDGE", 0.09), 0.01, 0.4, "Wheel nudge", "Edge run", 0.005, "")
	_register("edge.slip_len", _c(er, "SLIP_LEN", 0.6), 0.1, 3.0, "Slip length", "Edge run", 0.05, "in")
	_register("edge.big_slip", _c(er, "BIG_SLIP", 0.85), 0.3, 1.0, "Big slip balance", "Edge run", 0.01, "")
	_register("edge.beat_period", _c(er, "BEAT_PERIOD", 1.5), 0.4, 4.0, "Corner ring close time", "Edge run", 0.05, "s")
	_register("edge.beat_window", _c(er, "BEAT_WINDOW", 0.25), 0.05, 0.6, "Corner beat window", "Edge run", 0.01, "")
	_register("edge.beat_perfect", _c(er, "BEAT_PERFECT", 0.03), 0.0, 0.3, "Corner beat perfect window", "Edge run", 0.005, "")
	_register("edge.speed_min", _c(er, "SPEED_MIN", 1.4), 0.3, 6.0, "Feed speed", "Edge run", 0.05, "in/s")
	_register("edge.slip_cost", _c(er, "SLIP_COST", 2.0), 0.0, 15.0, "Points per slip", "Edge run", 0.5, "pts")
	_register("edge.notch_cost", _c(er, "NOTCH_COST", 3.0), 0.0, 15.0, "Points per notch", "Edge run", 0.5, "pts")

	# Layout.
	var lv := _consts("res://scripts/ui/layout_view.gd")
	_register("layout.rotate_step_deg", _c(lv, "ROTATE_STEP_DEG", 5.0), 1.0, 90.0, "Rotate step (default)", "Layout", 1.0, "deg")
	_register("layout.rotate_fine_deg", _c(lv, "ROTATE_FINE_DEG", 1.0), 0.25, 15.0, "Rotate step with Shift", "Layout", 0.25, "deg")

	# Scoring.
	_register("score.grade_s", _c(sl, "GRADE_S", 90.0), 0.0, 100.0, "Cut grade S from", "Scoring", 1.0, "pts")
	_register("score.grade_a", _c(sl, "GRADE_A", 78.0), 0.0, 100.0, "Cut grade A from", "Scoring", 1.0, "pts")
	_register("score.grade_b", _c(sl, "GRADE_B", 62.0), 0.0, 100.0, "Cut grade B from", "Scoring", 1.0, "pts")

	# Sound levels (sfx.gd LEVEL / JITTER).
	var sx := _consts("res://scripts/audio/sfx.gd")
	var levels: Dictionary = sx.get("LEVEL", {"click": -6.0, "hover": -20.0, "toggle_on": -8.0, "toggle_off": -9.0,
		"open_popup": -10.0, "close_popup": -12.0, "error": -8.0, "success": -6.0, "tink": -6.0, "snap": -5.0,
		"crunch": -7.0, "crack": -4.0, "grind": -12.0, "sizzle": -14.0, "tape": -15.0, "score": -14.0})
	var jitter: Dictionary = sx.get("JITTER", {"hover": 0.03, "click": 0.012, "toggle_on": 0.01, "toggle_off": 0.01})
	var cues: Array = sx.get("CUES", levels.keys())
	for cue in cues:
		_register("sfx.level.%s" % cue, float(levels.get(cue, -8.0)), -40.0, 6.0, "%s loudness" % String(cue).capitalize(), "Sound", 0.5, "dB")
	for cue in cues:
		_register("sfx.jitter.%s" % cue, float(jitter.get(cue, 0.0)), 0.0, 0.15, "%s pitch variance" % String(cue).capitalize(), "Sound", 0.005, "")
