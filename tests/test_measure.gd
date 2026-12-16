extends SceneTree
## Headless checks for measure tools, HUD text and placement. Run with:
##   godot --headless --path . --script res://tests/test_measure.gd

const Measure := preload("res://scripts/measure.gd")
const Commands := preload("res://scripts/commands.gd")
var failures := 0


func _init() -> void:
	_test_helpers()
	_test_dist()
	_test_radius()
	_test_angle()
	_test_area()
	_test_hud_text()
	_test_placement()
	_test_aliases()
	print("FAILED: %d" % failures if failures else "All tests passed.")
	quit(1 if failures else 0)


func check(cond: bool, label: String) -> void:
	if cond:
		print("  ok  ", label)
	else:
		failures += 1
		printerr("  FAIL ", label)


func _canvas() -> DesignCanvas:
	var c := DesignCanvas.new()
	c.grid_mode = "square"
	c.grid_step_in = 0.25
	return c


func _test_helpers() -> void:
	check(Measure.fmt_len(3.25) == "3.25", "fmt_len trims zeros")
	check(Measure.fmt_len(4.0) == "4.00", "fmt_len keeps two decimals")
	check(Measure.fmt_len(1.0 / 3.0) == "0.333", "fmt_len three decimals")
	check(Measure.fmt_angle_deg(PI / 4.0) == "45°", "fmt_angle 45")
	check(Measure.fmt_angle_deg(atan2(4, 3)) == "53.13°", "fmt_angle 53.13")
	var sq := PackedVector2Array([Vector2(0, 0), Vector2(4, 0), Vector2(4, 4), Vector2(0, 4)])
	check(is_equal_approx(Measure.polygon_area(sq), 16.0), "polygon area")
	check(is_equal_approx(Measure.polygon_perimeter(sq), 16.0), "polygon perimeter")
	check(is_equal_approx(Measure.angle_between(Vector2(1, 0), Vector2(0, -1)), PI / 2.0), "angle_between 90")
	check(Measure.angle_between(Vector2.ZERO, Vector2(1, 0)) == 0.0, "angle_between zero vector")
	check(Measure.length_angle_text(Vector2.ZERO, Vector2(3.25, 0)) == "L 3.25  ∠ 0°", "length_angle_text")


func _test_dist() -> void:
	var c := _canvas()
	var got: Array = []
	c.measured.connect(func(t: String) -> void: got.append(t))
	c.set_tool("dist")
	c.click_at(Vector2(0, 0), false, true)
	c.click_at(Vector2(3, 4), false, true)
	var r := c.measure_result()
	check(r.get("kind", "") == "dist" and is_equal_approx(Vector2(r.a).distance_to(r.b), 5.0), "dist 3,4 -> 5")
	check(got.size() == 1 and got[0].begins_with("Distance 5.00"), "dist emits measured: %s" % (got[0] if got.size() else ""))
	check(c.project.shapes.is_empty(), "dist adds no shapes")
	c.cancel()
	check(c.measure_result().is_empty(), "Esc clears overlay")
	c.set_tool("dist")
	c.set_input_buffer("1,1")
	c.commit_input()
	c.set_input_buffer("@3<0")
	c.commit_input()
	check(c.measure_result().get("kind", "") == "dist" and is_equal_approx(Vector2(c.measure_result().b).x, 4.0), "typed coordinates work")


func _test_radius() -> void:
	var c := _canvas()
	c.project.shapes.append({"type": "circle", "center": Vector2(4, 4), "radius": 1.5})
	c.project.shapes.append({"type": "line", "a": Vector2(0, 0), "b": Vector2(2, 0)})
	c.set_tool("radius")
	c.click_at(Vector2(0.5, 0), false, true)
	check(c.measure_result().is_empty(), "radius ignores lines")
	c.click_at(Vector2(5.5, 4), false, true)
	var r := c.measure_result()
	check(r.get("kind", "") == "radius" and is_equal_approx(r.radius, 1.5), "radius pick circle")


func _test_angle() -> void:
	var c := _canvas()
	c.set_tool("angle")
	c.click_at(Vector2(0, 0), false, true)
	c.click_at(Vector2(2, 0), false, true)
	c.click_at(Vector2(0, 2), false, true)
	check(is_equal_approx(c.measure_result().get("angle", 0.0), PI / 2.0), "angle from 3 points")
	var d := _canvas()
	d.project.shapes.append({"type": "line", "a": Vector2(0, 0), "b": Vector2(4, 0)})
	d.project.shapes.append({"type": "line", "a": Vector2(0, 0), "b": Vector2(3, 3)})
	d.set_tool("angle")
	d.snap_enabled = false
	d.click_at(Vector2(3, 0.02))
	d.click_at(Vector2(2, 2.02))
	check(absf(d.measure_result().get("angle", 0.0) - PI / 4.0) < 0.02, "angle between two lines")


func _test_area() -> void:
	var c := _canvas()
	c.project.shapes.append({"type": "box", "a": Vector2(1, 1), "b": Vector2(5, 5)})
	c.refresh_pieces()
	c.set_tool("area")
	c.click_at(Vector2(3, 3))
	var r := c.measure_result()
	check(r.get("kind", "") == "area" and is_equal_approx(r.area, 16.0) and is_equal_approx(r.perim, 16.0), "area of piece in 4x4 box")
	c.set_tool("area")
	c.click_at(Vector2(0, 0), false, true)
	c.click_at(Vector2(2, 0), false, true)
	c.click_at(Vector2(2, 3), false, true)
	c.finish_measure()
	check(is_equal_approx(c.measure_result().get("area", 0.0), 3.0), "polygon area 2x3 triangle")


func _test_hud_text() -> void:
	var c := _canvas()
	c.project.shapes.append({"type": "circle", "center": Vector2(4, 4), "radius": 1.5})
	c.project.shapes.append({"type": "box", "a": Vector2(8, 1), "b": Vector2(11, 3)})
	c.refresh_pieces()
	c.snap_enabled = false
	c.hover_at(Vector2(5.5, 4))
	check(c.hud_lines() == ["R 1.50  Ø 3.00"], "hover circle: %s" % str(c.hud_lines()))
	c.hover_at(Vector2(8, 2))
	check(c.hud_lines() == ["W 3.00  H 2.00"], "hover box: %s" % str(c.hud_lines()))
	c.hover_at(Vector2(4, 4))
	check(c.hud_lines().size() == 1 and c.hud_lines()[0].begins_with("Piece  A "), "hover piece: %s" % str(c.hud_lines()))
	c.set_tool("line")
	c.click_at(Vector2(0, 0), false, true)
	c.hover_at(Vector2(3.25, 0))
	check(c.hud_lines() == ["L 3.25  ∠ 0°"], "line rubber band: %s" % str(c.hud_lines()))
	c.set_hud(false)
	check(not c.show_hud, "set_hud")


func _test_placement() -> void:
	var canvas := Vector2(1000, 700)
	var box := Vector2(150, 40)
	var bad := 0
	var n := 0
	for x in [0.0, 3.0, 200.0, 500.0, 850.0, 990.0, 1000.0]:
		for y in [0.0, 3.0, 200.0, 350.0, 660.0, 690.0, 700.0]:
			var cur := Vector2(x, y)
			var r := Measure.hud_place(cur, box, canvas)
			n += 1
			if Measure.rect_distance(r, cur) < 18.0 or r.position.x < 0 or r.position.y < 0 or r.end.x > canvas.x or r.end.y > canvas.y:
				bad += 1
				printerr("   bad placement at ", cur, " -> ", r)
	check(bad == 0, "HUD never within 18 px of cursor (%d positions)" % n)
	var r0 := Measure.hud_place(Vector2(100, 100), box, canvas)
	check(r0.position == Vector2(122, 126), "default lower-right offset")
	var r1 := Measure.hud_place(Vector2(990, 690), box, canvas)
	check(r1.end.x < 990 and r1.end.y < 690, "flips left/up in the corner")


func _test_aliases() -> void:
	for pair in [["DIST", "dist"], ["di", "dist"], ["MEA", "dist"], ["measuregeom", "dist"], ["MEASURE", "dist"], ["RAD", "radius"],
			["radius", "radius"], ["ANG", "angle"], ["angle", "angle"], ["AA", "area"], ["area", "area"], ["HUD", "hud"]]:
		check(Commands.resolve(pair[0])["cmd"] == pair[1], "alias %s -> %s" % pair)
