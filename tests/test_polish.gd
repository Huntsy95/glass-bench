extends SceneTree
## Select-objects sub-step, ortho on all point tools, piece-number overlay, variant check mark.
## Run: godot --headless --path . --script res://tests/test_polish.gd

var failures := 0


func _init() -> void:
	_test_select_objects()
	_test_ortho()
	_test_numbers()
	root.size = Vector2i(1440, 900)
	var m: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(m)
	for i in 10:
		await process_frame
	_test_ribbon(m)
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


func _key(code: int) -> InputEventKey:
	var k := InputEventKey.new()
	k.keycode = code
	k.pressed = true
	return k


func _test_select_objects() -> void:
	var c := _canvas()
	c.project.shapes.append({"type": "line", "a": Vector2(1, 1), "b": Vector2(2, 1)})
	c.set_tool("array")
	check(c.tool == "array" and c.selecting_objects, "array with no selection enters select-objects")
	check(c._tool_hint().contains("Enter or Space"), "status asks for Enter or Space")
	c.click_at(Vector2(1.5, 1.0))
	check(c.selection == [0], "click adds the shape to the selection")
	check(c.handle_key(_key(KEY_ENTER)), "Enter is taken by the canvas")
	check(not c.selecting_objects and c.tool == "array", "Enter confirms and the tool continues")
	c.click_at(Vector2(0, 0))
	c.click_at(Vector2(0, 1))
	check(c.project.shapes.size() > 1, "array made copies")
	# Empty Enter keeps waiting; Space and right-click paths confirm.
	var c2 := _canvas()
	c2.project.shapes.append({"type": "line", "a": Vector2(1, 1), "b": Vector2(2, 1)})
	c2.set_tool("rotate")
	c2.handle_key(_key(KEY_ENTER))
	check(c2.selecting_objects, "Enter with nothing selected stays in the sub-step")
	c2.click_at(Vector2(1.5, 1.0))
	c2.handle_key(_key(KEY_SPACE))
	check(not c2.selecting_objects and c2.tool == "rotate", "Space confirms")
	c2.set_tool("mirror")
	c2.cancel()
	check(c2.tool == "select" and not c2.selecting_objects, "Esc leaves the sub-step")
	c.free()
	c2.free()


func _test_ortho() -> void:
	var c := _canvas()
	c.ortho = true
	c.set_tool("arc_sce")
	c.click_at(Vector2(1, 1))
	c.click_at(Vector2(2, 1))
	c.hover_at(Vector2(4.0, 1.4))
	check(is_equal_approx(c._hover.y, 1.0), "ortho constrains the arc_sce third point (hover)")
	c.click_at(Vector2(4.0, 1.4))
	check(c.project.shapes.size() == 1 and c._clicks.is_empty(), "arc_sce finished with ortho end")
	c.set_tool("circle_2p")
	c.click_at(Vector2(1, 3))
	c.hover_at(Vector2(3.0, 3.4))
	check(is_equal_approx(c._hover.y, 3.0), "ortho on circle_2p second point")
	c.set_tool("dist")
	c.click_at(Vector2(1, 1))
	c.hover_at(Vector2(2.0, 2.6))
	check(is_equal_approx(c._hover.x, 1.0), "ortho on distance measure")
	c.project.shapes.append({"type": "line", "a": Vector2(1, 1), "b": Vector2(2, 1)})
	c.selection = [c.project.shapes.size() - 1]
	c.set_tool("mirror")
	c.click_at(Vector2(5, 5))
	c.hover_at(Vector2(6.0, 5.4))
	check(is_equal_approx(c._hover.y, 5.0), "ortho on mirror second point")
	c.free()


func _test_numbers() -> void:
	var c := _canvas()
	c.project.shapes.append({"type": "box", "a": Vector2(1, 1), "b": Vector2(5, 5)})
	c.project.shapes.append({"type": "line", "a": Vector2(3, 1), "b": Vector2(3, 5)})
	c.refresh_pieces()
	check(c.pieces.size() > 0, "pieces found")
	check(not c.show_numbers, "numbers overlay off by default")
	c.set_show_numbers(true)
	check(c._number_labels.size() == c.pieces.size(), "one number label per piece")
	var seen := {}
	for lb in c._number_labels:
		seen[lb.text] = true
	check(seen.size() == c.pieces.size() and seen.has("1"), "numbers are 1..n reading order")
	c.free()


func _test_ribbon(m: Node) -> void:
	var r: Ribbon = m.ribbon
	var pm := r.open_variants("array")
	var found := false
	for i in pm.item_count:
		if pm.get_item_text(i).begins_with("✓"):
			found = true
			check(not pm.is_item_checkable(i), "current variant uses a check mark, not a radio square")
	check(found, "variant menu shows a check mark on the current variant")
	pm.hide()
	check(r.tab_buttons.is_empty() and r.items.has("text") and r.items.has("new_viewport") and r.item_buttons.has("more"), "Annotate and Viewports collapsed into the ... flyout (no tab row)")
	m.canvas.set_tool("array")
	check((r.tool_buttons["array"] as Button).button_pressed and m.canvas.selecting_objects, "ribbon button stays on the chosen tool")
	m.canvas.set_tool("select")
	check(r.get_theme_stylebox("pressed", "RibbonButton") != (r.item_buttons["grid"] as Button).get_theme_stylebox("pressed"), "view toggles have their own on-style")
