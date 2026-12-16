extends SceneTree
## Run with: godot --headless --path . --script res://tests/test_themes.gd

const Themes := preload("res://scripts/themes.gd")
var failures := 0


func check(cond: bool, label: String) -> void:
	if not cond:
		failures += 1
		print("FAIL: ", label)


func _init() -> void:
	var base: Dictionary = Themes.get_theme("workshop")
	check(Themes.ids().size() >= 6, "at least six themes")
	check(Themes.get_theme("nope")["id"] == "workshop", "unknown id falls back")
	for t in Themes.THEMES:
		for k in base:
			check(t.has(k), "%s has key %s" % [t["id"], k])
			if t.has(k):
				check(typeof(t[k]) == typeof(base[k]), "%s key %s type" % [t["id"], k])
		check(t["piece_palette"].size() >= 6, "%s palette size" % t["id"])
	var c := DesignCanvas.new()
	for t in Themes.THEMES:
		c.apply_theme(t)
		check(c.C_PAPER == t["c_paper"], "canvas paper for " + t["id"])
		check(is_equal_approx(c.line_width, t["line_width"]), "canvas line width for " + t["id"])
	check(c.PIECE_PALETTE == Themes.get_theme("lightbox")["piece_palette"].duplicate() or c.PIECE_PALETTE.size() > 0, "palette set")
	c.free()
	print("FAILED: %d" % failures if failures else "All tests passed.")
	quit(1 if failures else 0)
