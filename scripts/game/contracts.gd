class_name Contracts
## Contract generation and evaluation. Pure data in, dicts out.

const PATH := "res://data/contracts.json"
const SIZE_TOLERANCE := 0.10      ## fraction each dimension may differ
const LATE_PAYOUT_MULT := 0.8     ## payout multiplier when delivered late
const GRADES := {"F": 0, "D": 1, "C": 2, "B": 3, "A": 4}

static var _cache: Array = []


static func templates() -> Array:
	if _cache.is_empty():
		var f := FileAccess.open(PATH, FileAccess.READ)
		if f != null:
			var d: Variant = JSON.parse_string(f.get_as_text())
			if d is Dictionary:
				_cache = d.get("templates", [])
	return _cache


static func eligible(reputation: int, tmpls: Array = []) -> Array:
	var out: Array = []
	for t in (tmpls if not tmpls.is_empty() else templates()):
		if int(t.get("reputation_required", 0)) <= reputation:
			out.append(t)
	return out


static func _range_int(rng: RandomNumberGenerator, r: Array) -> int:
	return rng.randi_range(int(r[0]), int(r[1]))


## Build a concrete contract from a random eligible template.
## `tmpls` may override the loaded templates (tests).
static func generate(rng: RandomNumberGenerator, reputation: int, day: int, tmpls: Array = []) -> Dictionary:
	var pool := eligible(reputation, tmpls)
	if pool.is_empty():
		return {}
	var t: Dictionary = pool[rng.randi_range(0, pool.size() - 1)]
	var budget := int(round(rng.randi_range(int(t.budget_usd[0]), int(t.budget_usd[1])) / 5.0)) * 5
	var days := _range_int(rng, t.deadline_days)
	var bonus: Dictionary = t.get("bonus", {})
	return {
		"id": "%s-d%d-%d" % [t.id, day, rng.randi() % 10000],
		"template_id": t.id,
		"title": t.title,
		"client_type": t.client_type,
		"client": t.client,
		"description": t.description,
		"width_in": _range_int(rng, t.width_in),
		"height_in": _range_int(rng, t.height_in),
		"min_pieces": int(t.pieces[0]),
		"max_pieces": int(t.pieces[1]),
		"required_glass_types": (t.get("required_glass_types", []) as Array).duplicate(),
		"required_glass_ids": (t.get("required_glass_ids", []) as Array).duplicate(),
		"must_include_circle": bool(t.get("must_include_circle", false)),
		"symmetric": bool(t.get("symmetric", false)),
		"budget": budget,
		"offered_day": day,
		"deadline_days": days,
		"deadline_day": day + days,
		"reputation_required": int(t.reputation_required),
		"bonus": bonus.duplicate(),
		"bonus_amount": int(round(budget * float(t.get("bonus_pct", 0.15)))),
		"reputation_reward": int(t.get("reputation_reward", 1)),
	}


static func grade_value(g: Variant) -> int:
	if g is String:
		return int(GRADES.get((g as String).to_upper(), 0))
	return int(g)


## Returns {meets_requirements, issues, payout, bonus, bonus_earned, late, reputation_delta}.
static func evaluate(contract: Dictionary, s: Dictionary) -> Dictionary:
	var issues: Array[String] = []
	var w := float(s.get("width_in", 0.0))
	var h := float(s.get("height_in", 0.0))
	var cw := float(contract.get("width_in", 0.0))
	var ch := float(contract.get("height_in", 0.0))
	if absf(w - cw) > cw * SIZE_TOLERANCE or absf(h - ch) > ch * SIZE_TOLERANCE:
		issues.append("size: wanted %dx%d in, got %.1fx%.1f in" % [cw, ch, w, h])
	var n := int(s.get("piece_count", 0))
	if n < int(contract.get("min_pieces", 0)):
		issues.append("too few pieces: %d (min %d)" % [n, int(contract.min_pieces)])
	if n > int(contract.get("max_pieces", 1 << 30)):
		issues.append("too many pieces: %d (max %d)" % [n, int(contract.max_pieces)])
	var types: Array = s.get("glass_types_used", [])
	for t in contract.get("required_glass_types", []):
		if not types.has(t):
			issues.append("missing glass type: %s" % t)
	var ids: Array = s.get("glass_ids_used", [])
	for g in contract.get("required_glass_ids", []):
		if not ids.has(g):
			issues.append("missing glass: %s" % g)
	if contract.get("must_include_circle", false) and not s.get("has_circle", false):
		issues.append("design must include a circle")
	if contract.get("symmetric", false) and not s.get("symmetric", false):
		issues.append("design must be symmetric")
	var meets := issues.is_empty()
	var budget := float(contract.get("budget", 0))
	var late := int(s.get("days_taken", 0)) > int(contract.get("deadline_days", 1 << 30))
	var reward := int(contract.get("reputation_reward", 1))
	var payout := 0.0
	var bonus := 0.0
	var earned := false
	var rep := 0
	if meets:
		payout = budget
		rep = reward
		if late:
			payout = round(budget * LATE_PAYOUT_MULT)
			rep = maxi(0, reward - 1)
			issues.append("delivered late (%d days, deadline %d)" % [int(s.get("days_taken", 0)), int(contract.deadline_days)])
		earned = _bonus_met(contract.get("bonus", {}), s)
		if earned:
			bonus = float(contract.get("bonus_amount", 0))
			rep += 1
	else:
		rep = -reward
	return {"meets_requirements": meets, "issues": issues, "payout": payout, "bonus": bonus,
		"bonus_earned": earned, "late": late, "reputation_delta": rep}


static func _bonus_met(b: Dictionary, s: Dictionary) -> bool:
	if b.is_empty():
		return false
	if b.has("max_waste_pct") and float(s.get("waste_pct", 100.0)) > float(b.max_waste_pct):
		return false
	if b.get("no_blowouts", false) and int(s.get("blowouts", 0)) > 0:
		return false
	if b.has("min_grade") and grade_value(s.get("grade", "F")) < grade_value(b.min_grade):
		return false
	return true
