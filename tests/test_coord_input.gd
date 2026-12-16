extends SceneTree
## Run: godot --headless --path . --script res://tests/test_coord_input.gd

const Coord := preload("res://scripts/coord_input.gd")
var failures := 0


func _init() -> void:
	check(Coord.eval_number("12*2") == 24.0, "12*2 = 24")
	check(is_equal_approx(Coord.eval_number("3/8"), 0.375), "3/8")
	check(is_equal_approx(Coord.eval_number("1 1/2"), 1.5), "1 1/2")
	check(is_equal_approx(Coord.eval_number("(2+3)*2"), 10.0), "(2+3)*2")
	check(is_equal_approx(Coord.eval_number("3/8\""), 0.375), "trailing inch mark")
	check(is_equal_approx(Coord.eval_number("2 in"), 2.0), "trailing in")
	check(Coord.eval_number("OS.exit()") == null, "rejects OS.exit()")
	check(Coord.eval_number("abs(2)") == null, "rejects abs(2)")
	check(Coord.eval_number("a") == null, "rejects a")
	check(Coord.eval_number("2^3") == null, "rejects ^")
	check(Coord.eval_number("1/0") == null, "rejects non-finite")
	check(Coord.eval_number("2+") == null, "rejects parse error")
	var p: Variant = Coord.parse_point("3,4", null, Vector2.ZERO)
	check(p == Vector2(3, 4), "absolute")
	p = Coord.parse_point("12*2,3/4", null, Vector2.ZERO)
	check(p == Vector2(24, 0.75), "absolute with math")
	p = Coord.parse_point("@2,3", Vector2(1, 1), Vector2.ZERO)
	check(p == Vector2(3, 4), "relative")
	p = Coord.parse_point("@5<90", Vector2(1, 1), Vector2.ZERO)
	check(p is Vector2 and p.is_equal_approx(Vector2(1, 6)), "polar @5<90")
	p = Coord.parse_point("5<90", Vector2(1, 1), Vector2.ZERO)
	check(p is Vector2 and p.is_equal_approx(Vector2(1, 6)), "polar without @")
	p = Coord.parse_point("@6<360/8", Vector2.ZERO, Vector2.ZERO)
	check(p is Vector2 and p.is_equal_approx(Vector2.from_angle(deg_to_rad(45)) * 6.0), "polar with math angle")
	p = Coord.parse_point("@1,2", null, Vector2.ZERO)
	check(p == Vector2(1, 2), "@ without last is from origin")
	p = Coord.parse_point("3", Vector2(1, 1), Vector2(1, 10))
	check(p is Vector2 and p.is_equal_approx(Vector2(1, 4)), "direct distance toward cursor")
	check(Coord.parse_point("3", null, Vector2(1, 10)) == null, "distance without last is null")
	check(Coord.parse_point("x,2", null, Vector2.ZERO) == null, "garbage is null")

	var c := DesignCanvas.new()
	c.grid_step_in = 0.25
	c.set_tool("polyline")  # chains: the relative point below starts at the last end
	c.click_at(Vector2(0, 0))
	type_text(c, "0,7")
	check(c.input_buffer() == "0,7", "buffer holds typed text")
	press(c, KEY_ENTER)
	check(c.project.shapes.size() == 1 and c.project.shapes[0].a == Vector2(0, 0) and c.project.shapes[0].b == Vector2(0, 7), "typed line 0,0 -> 0,7")
	check(c.input_buffer() == "", "buffer cleared after commit")
	type_text(c, "@3.1234<0")
	press(c, KEY_SPACE)
	check(c.project.shapes.size() == 2 and c.project.shapes[1].b.is_equal_approx(Vector2(3.1234, 7)), "chained, unsnapped relative point")
	type_text(c, "9z")
	check(c.input_buffer() == "9", "letters ignored while typing")
	press(c, KEY_BACKSPACE)
	check(c.input_buffer() == "", "backspace")
	type_text(c, "5")
	press(c, KEY_ESCAPE)
	check(c.input_buffer() == "" and c.tool == "polyline", "first Esc only clears buffer")
	var status := []
	c.status_changed.connect(func(t: String) -> void: status.append(t))
	type_text(c, "1,")
	press(c, KEY_ENTER)
	check(c.input_buffer() == "1," and status.size() > 0 and status[-1].begins_with("Could not read"), "invalid keeps buffer and reports")
	c.set_input_buffer("")

	var k := InputEventKey.new()
	k.pressed = true
	k.keycode = KEY_L
	k.unicode = "l".unicode_at(0)
	check(not c.wants_key(k), "letters not wanted with empty buffer")
	c.set_tool("select")
	k.keycode = KEY_5
	k.unicode = "5".unicode_at(0)
	check(not c.wants_key(k), "select tool never takes typing")

	c = DesignCanvas.new()
	c.grid_step_in = 0.25
	c.set_tool("circle")
	c.click_at(Vector2(4, 4))
	type_text(c, "2*1.5")
	press(c, KEY_ENTER)
	check(c.project.shapes.size() == 1 and c.project.shapes[0].type == "circle" and is_equal_approx(c.project.shapes[0].radius, 3.0), "circle radius typed 2*1.5")

	c = DesignCanvas.new()
	c.set_tool("line")
	type_text(c, "2.5,3.5")
	press(c, KEY_ENTER)
	check(c._clicks.size() == 1 and c._clicks[0] == Vector2(2.5, 3.5), "first point typed absolute, unsnapped")

	c = DesignCanvas.new()
	c.project.shapes.append({"type": "line", "a": Vector2(0, 0), "b": Vector2(1, 0)})
	c.selection = [0]
	var got := []
	c.option_changed.connect(func(key: String, v: float) -> void: got.append([key, v]))
	c.set_tool("polar")
	type_text(c, "8")
	press(c, KEY_ENTER)
	check(c.polar_count == 8 and got.size() == 1 and got[0][0] == "polar_count", "polar count typed")
	c.selection = [0]
	c.set_tool("offset")
	type_text(c, "3/8")
	press(c, KEY_ENTER)
	check(is_equal_approx(c.offset_dist, 0.375), "offset distance typed")

	print("FAILED: %d" % failures if failures else "All tests passed.")
	quit(1 if failures else 0)


func type_text(c: DesignCanvas, text: String) -> void:
	for ch in text:
		var k := InputEventKey.new()
		k.pressed = true
		k.unicode = ch.unicode_at(0)
		k.keycode = ch.unicode_at(0)
		c.handle_key(k)


func press(c: DesignCanvas, keycode: Key) -> void:
	var k := InputEventKey.new()
	k.pressed = true
	k.keycode = keycode
	c.handle_key(k)


func check(cond: bool, label: String) -> void:
	if cond:
		print("  ok  ", label)
	else:
		failures += 1
		printerr("  FAIL ", label)
