extends SceneTree
## Headless checks for the CAD modify tools. Run with:
##   godot --headless --path . --script res://tests/test_modify_tools.gd

var failures := 0


func _init() -> void:
	_test_trim()
	_test_mirror()
	_test_polar()
	_test_array()
	_test_offset()
	_test_rotate()
	_test_undo()
	_test_pieces()
	_test_cancel_and_ortho()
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


func _test_trim() -> void:
	var c := _canvas()
	c.project.shapes.append({"type": "line", "a": Vector2(0, 2), "b": Vector2(4, 2)})
	c.project.shapes.append({"type": "line", "a": Vector2(2, 0), "b": Vector2(2, 4)})
	c.set_tool("trim")
	c.click_at(Vector2(3.2, 2.0))
	check(c.tool == "trim", "trim stays active")
	check(c.project.shapes.size() == 2, "trim keeps vertical, replaces horizontal with one piece")
	var kept := false
	for s in c.project.shapes:
		if s.type == "line" and s.a.y == 2.0 and s.b.y == 2.0:
			kept = true
			check(maxf(s.a.x, s.b.x) <= 2.0 + 1e-4, "trimmed piece ends at the crossing")
	check(kept, "trimmed horizontal piece exists")
	# Shift+click extends
	c.project.shapes.clear()
	c.project.shapes.append({"type": "line", "a": Vector2(0, 2), "b": Vector2(1, 2)})
	c.project.shapes.append({"type": "line", "a": Vector2(3, 0), "b": Vector2(3, 4)})
	c.click_at(Vector2(0.9, 2.0), true)
	var ext: Dictionary = c.project.shapes[c.project.shapes.size() - 1]
	var far := maxf(ext.a.x, ext.b.x)
	check(is_equal_approx(far, 3.0), "shift+click extends to the next shape")
	c.free()


func _test_mirror() -> void:
	var c := _canvas()
	c.set_tool("mirror")
	check(c.tool == "mirror" and c.selecting_objects, "mirror without selection enters the select-objects sub-step")
	c.set_tool("select")
	c.project.shapes.append({"type": "line", "a": Vector2(1, 1), "b": Vector2(2, 1)})
	c.selection = [0]
	c.set_tool("mirror")
	check(c.tool == "mirror", "mirror with selection activates")
	c.click_at(Vector2(4, 0))
	c.click_at(Vector2(4, 4))
	check(c.project.shapes.size() == 2, "mirror adds a copy")
	var m: Dictionary = c.project.shapes[1]
	check(m.a.is_equal_approx(Vector2(7, 1)) and m.b.is_equal_approx(Vector2(6, 1)), "mirrored coordinates")
	check(c.selection == [1], "selection becomes the copies")
	c.free()


func _test_polar() -> void:
	var c := _canvas()
	c.project.shapes.append({"type": "line", "a": Vector2(5, 4), "b": Vector2(6, 4)})
	c.selection = [0]
	c.set_tool("polar")
	c.click_at(Vector2(4, 4))
	check(c.project.shapes.size() == 6, "polar count 6 adds 5 shapes")
	c.free()


func _test_array() -> void:
	var c := _canvas()
	c.project.shapes.append({"type": "line", "a": Vector2(1, 1), "b": Vector2(2, 1)})
	c.selection = [0]
	c.set_tool("array")
	c.click_at(Vector2(0, 0))
	c.click_at(Vector2(2, 0))
	check(c.project.shapes.size() == 3, "array 3x1 adds 2 copies")
	check(c.project.shapes[2].a.is_equal_approx(Vector2(5, 1)), "array spacing")
	c.free()


func _test_offset() -> void:
	var c := _canvas()
	c.project.shapes.append({"type": "line", "a": Vector2(1, 1), "b": Vector2(5, 1)})
	c.set_tool("offset")
	c.click_at(Vector2(3, 1))
	c.click_at(Vector2(3, 3))
	check(c.project.shapes.size() == 2, "offset adds 1 shape")
	check(is_equal_approx(c.project.shapes[1].a.y, 1.25), "offset distance and side")
	check(c.tool == "offset", "offset stays active")
	c.free()


func _test_rotate() -> void:
	var c := _canvas()
	c.project.shapes.append({"type": "line", "a": Vector2(2, 0), "b": Vector2(3, 0)})
	c.selection = [0]
	c.set_tool("rotate")
	c.click_at(Vector2(0, 0))
	c.click_at(Vector2(0, 2))
	check(c.project.shapes.size() == 1, "rotate works in place")
	var s: Dictionary = c.project.shapes[0]
	check(s.a.is_equal_approx(Vector2(0, 2)) and s.b.is_equal_approx(Vector2(0, 3)), "rotate 90 degrees about pivot")
	c.free()


func _test_undo() -> void:
	var c := _canvas()
	c.project.shapes.append({"type": "line", "a": Vector2(5, 4), "b": Vector2(6, 4)})
	c.selection = [0]
	c.set_tool("polar")
	c.click_at(Vector2(4, 4))
	c.undo()
	check(c.project.shapes.size() == 1, "undo restores after a modify op")
	c.free()


func _test_pieces() -> void:
	var c := _canvas()
	c.project.shapes.append({"type": "box", "a": Vector2(0, 0), "b": Vector2(8, 8)})
	c.project.shapes.append({"type": "line", "a": Vector2(0, 0), "b": Vector2(8, 8)})
	c.shapes_changed.emit()
	check(c.pieces.size() == 2, "box with a diagonal gives 2 pieces (%d)" % c.pieces.size())
	c.show_pieces = false
	c.refresh_pieces()
	check(c.pieces.size() == 2, "show_pieces off keeps pieces (draw-only)")
	c.free()


func _test_cancel_and_ortho() -> void:
	var c := _canvas()
	c.project.shapes.append({"type": "line", "a": Vector2(5, 4), "b": Vector2(6, 4)})
	c.selection = [0]
	c.set_tool("array")
	c.click_at(Vector2(1, 1))
	c.cancel()
	check(c.tool == "array" and c._clicks.is_empty(), "Esc mid-pick clears modify state and keeps the tool")
	c.cancel()
	check(c.tool == "select", "a second Esc puts the tool down")
	c.selection.clear()
	c.set_tool("line")
	c.ortho = true
	c.click_at(Vector2(1, 1))
	c.click_at(Vector2(4, 1.5))
	var s: Dictionary = c.project.shapes[c.project.shapes.size() - 1]
	check(s.a.y == s.b.y, "ortho constrains the line's second point")
	c.free()
