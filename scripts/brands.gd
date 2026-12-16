class_name Brands
extends RefCounted
## In-game brand parody naming. Real brand names never show in the UI.
## Rule: for a known brand word, swap its first letter for "B" (Walmart -> Balmart,
## Starbucks -> Barbucks). A word that starts with a vowel gets a "B" prefix instead
## (Oceanside -> Boceanside). If the swap would leave an unpronounceable cluster
## (B + consonant other than l/r/h/y, e.g. Spectrum -> Bpectrum) the word gets no
## automatic change from the rule beyond a B prefix; hand-tune those in data/brands.json
## "overrides" ({real: display}, phrases allowed, longest first, case-insensitive).
## A word already starting with B must be hand-tuned (the rule would not change it).
## Non-brand words are never touched. Keep internal ids, makers and url fields real.

const PATH := "res://data/brands.json"
const VOWELS := "aeiouAEIOU"

static var _loaded := false
static var _brands := {}      ## lowercase word -> true
static var _overrides: Array = []  ## [[lower real, display], ...] longest first


static func _load() -> void:
	if _loaded:
		return
	_loaded = true
	var f := FileAccess.open(PATH, FileAccess.READ)
	if f == null:
		return
	var d: Variant = JSON.parse_string(f.get_as_text())
	if not d is Dictionary:
		return
	for b in d.get("brands", []):
		_brands[String(b).to_lower()] = true
	var ov: Dictionary = d.get("overrides", {})
	for k in ov:
		_overrides.append([String(k).to_lower(), String(ov[k])])
	_overrides.sort_custom(func(a: Array, b: Array) -> bool: return (a[0] as String).length() > (b[0] as String).length())


## Applies the rule to one bare word (no override lookup).
static func rule_word(w: String) -> String:
	if w == "":
		return w
	var c := w[0]
	if VOWELS.contains(c):
		return ("B" + w.substr(0, 1).to_lower() + w.substr(1)) if c == c.to_upper() else "b" + w
	if c.to_upper() == "B":
		return w
	var second := w.substr(1, 1).to_lower()
	if second != "" and not VOWELS.contains(second) and not "lrhwy".contains(second):
		return ("B" + w.substr(0, 1).to_lower() + w.substr(1)) if c == c.to_upper() else "b" + w
	return "B" + w.substr(1) if c == c.to_upper() else "b" + w.substr(1)


static func is_brand(word: String) -> bool:
	_load()
	return _brands.has(word.to_lower())


## Display text for any user-visible string: overrides first, then the rule for brand words.
static func display(text: String) -> String:
	_load()
	if text == "":
		return text
	var out := text
	# Phrase / word overrides (case-insensitive, whole-word); placeholders protect results.
	var protected: Array = []
	for o in _overrides:
		var re := RegEx.new()
		re.compile("(?i)(?<![A-Za-z])" + String(o[0]).replace(" ", "\\s+") + "(?![A-Za-z])")
		var guard := 0
		while guard < 50:
			guard += 1
			var m := re.search(out)
			if m == null:
				break
			protected.append(o[1])
			out = out.substr(0, m.get_start()) + "\u0001%d\u0002" % (protected.size() - 1) + out.substr(m.get_end())
	var word := RegEx.new()
	word.compile("[A-Za-z]+")
	var res := ""
	var pos := 0
	for m in word.search_all(out):
		res += out.substr(pos, m.get_start() - pos)
		var w := m.get_string()
		res += rule_word(w) if _brands.has(w.to_lower()) else w
		pos = m.get_end()
	res += out.substr(pos)
	for i in protected.size():
		res = res.replace("\u0001%d\u0002" % i, String(protected[i]))
	return res
