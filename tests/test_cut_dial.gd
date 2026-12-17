extends SceneTree
## Pressure dial prototype: holding left pushes the needle toward "more", right toward "less", the
## needle's offset from the sweet spot drives pressure, and a line can be scored with it.

var fails := 0


func check(cond: bool, msg: String) -> void:
	if not cond:
		fails += 1
		print("FAIL: ", msg)


func _init() -> void:
	var g := CutMinigame.new()
	g.size = Vector2(1280, 720)
	root.add_child(g)
	g.rng_seed = 7
	g.start(CutMinigame.demo_piece(), CutMinigame.demo_glass())
	g.dial_mode = true
	if g.phase == CutMinigame.Phase.RELIEF:
		g.choose_relief(false)
	var sc: Dictionary = g.current_score()
	var a: Vector2 = (sc["pts"] as PackedVector2Array)[0]
	check(g.cutter_press(a), "click starts the line")
	g.dial_needle = 0.0
	var start := g.dial_needle
	g.dial_more = true
	for i in 30:
		g._step_dial(1.0 / 60.0)
	var after_more := g.dial_needle
	check(after_more > start + 0.1, "left pushes the needle toward more (%.2f)" % after_more)
	g.dial_more = false
	g.dial_less = true
	for i in 60:
		g._step_dial(1.0 / 60.0)
	check(g.dial_needle < after_more, "right eases off")
	g.dial_less = false
	g.dial_needle = 0.6
	g.dial_vel = 0.0
	for i in 40:
		g._step_dial(1.0 / 60.0)
	check(g.dial_needle < 0.3, "let go and gravity drops the needle (%.2f)" % g.dial_needle)
	g.dial_needle = -0.8
	g.dial_vel = 0.0
	g.dial_more = true
	for i in 20:
		g._step_dial(1.0 / 60.0)
	g.dial_more = false
	check(g.dial_needle > -0.45, "a third of a second of left lifts it fast (%.2f)" % g.dial_needle)
	g.queue_redraw()
	g.dial_less = false
	g.dial_needle = g.dial_zone + 0.5
	g._step_dial(1.0 / 60.0)
	check(g.pressure > g.band_high(), "needle well right of the sweet spot = too heavy")
	g.dial_less = false
	g.dial_needle = g.dial_zone
	g.dial_vel = 0.0
	g._step_dial(1.0 / 60.0)
	check(absf(g.pressure - g.band_center) < float(g.cfg["band"]), "needle on the sweet spot = in the band")
	if fails == 0:
		print("All tests passed.")
	quit()
