extends RefCounted
## Typed coordinate parsing for dynamic input: "3,4", "@12*2<45", "3/8", "1 1/2".

const ALLOWED := "0123456789 \t.+-*/()"


## Evaluate a math expression made only of numbers and + - * / ( ). Returns float or null.
static func eval_number(text: String) -> Variant:
	var t := text.strip_edges()
	if t.ends_with("\""):
		t = t.trim_suffix("\"").strip_edges()
	elif t.to_lower().ends_with("in"):
		t = t.substr(0, t.length() - 2).strip_edges()
	if t == "":
		return null
	for ch in t:
		if ALLOWED.find(ch) < 0:
			return null
	# Mixed number: "1 1/2" or "-1 1/2".
	var mixed := RegEx.create_from_string("^(-?)(\\d+)\\s+(\\d+)\\s*/\\s*(\\d+)$").search(t)
	if mixed:
		var den := mixed.get_string(4).to_float()
		if den == 0.0:
			return null
		var v := mixed.get_string(2).to_float() + mixed.get_string(3).to_float() / den
		return -v if mixed.get_string(1) == "-" else v
	# Make every literal a float so 3/8 is 0.375, not integer division.
	var num := RegEx.create_from_string("\\d+\\.?\\d*|\\.\\d+")
	var out := ""
	var last := 0
	for m in num.search_all(t):
		out += t.substr(last, m.get_start() - last)
		var s := m.get_string()
		out += s + ("0" if s.ends_with(".") else (".0" if s.find(".") < 0 else ""))
		last = m.get_end()
	out += t.substr(last)
	var e := Expression.new()
	if e.parse(out) != OK:
		return null
	var r: Variant = e.execute([], null, false)
	if e.has_execute_failed() or not (r is float or r is int):
		return null
	var f := float(r)
	return f if is_finite(f) else null


## Parse a typed point. `last` is the previous picked point (Vector2) or null.
static func parse_point(text: String, last: Variant, cursor: Vector2) -> Variant:
	var t := text.strip_edges()
	if t == "":
		return null
	var rel := t.begins_with("@")
	if rel:
		t = t.substr(1).strip_edges()
	var base := Vector2.ZERO
	if last is Vector2:
		base = last
	if t.find("<") >= 0:
		var parts := t.split("<")
		if parts.size() != 2:
			return null
		var l: Variant = eval_number(parts[0])
		var a: Variant = eval_number(parts[1])
		if l == null or a == null:
			return null
		var origin := base if (rel or last is Vector2) else Vector2.ZERO
		return origin + Vector2.from_angle(deg_to_rad(a)) * float(l)
	if t.find(",") >= 0:
		var parts := t.split(",")
		if parts.size() != 2:
			return null
		var x: Variant = eval_number(parts[0])
		var y: Variant = eval_number(parts[1])
		if x == null or y == null:
			return null
		var d := Vector2(x, y)
		return base + d if rel else d
	var dist: Variant = eval_number(t)
	if dist == null or not (last is Vector2):
		return null
	var dir: Vector2 = cursor - base
	dir = Vector2.RIGHT if dir.length() < 0.000001 else dir.normalized()
	return base + dir * float(dist)
