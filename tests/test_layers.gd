extends SceneTree
## Headless checks for scale, rescale and layers. Run with:
##   godot --headless --path . --script res://tests/test_layers.gd

const Transform := preload("res://scripts/modify/transform.gd")
var failures := 0


func _init() -> void:
	_test_scale_fn()
	_test_scale_tool()
	await _test_rescale()
	_test_files()
	_test_layers_behavior()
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
	c.grid_mode = "off"
	c.snap_enabled = false
	return c


func _test_scale_fn() -> void:
	var b := Vector2(1, 1)
	var l := Transform.scale({"type": "line", "a": Vector2(1, 1), "b": Vector2(3, 1)}, b, 2.0)[0]
	check(l.a == Vector2(1, 1) and l.b == Vector2(5, 1), "line scales about base")
	var bx := Transform.scale({"type": "box", "a": Vector2(0, 0), "b": Vector2(2, 1)}, b, 3.0)
	check(bx.size() == 1 and bx[0].type == "box" and bx[0].a == Vector2(-2, -2) and bx[0].b == Vector2(4, 1), "box stays a box")
	var ci := Transform.scale({"type": "circle", "center": Vector2(2, 1), "radius": 0.5}, b, 2.0)[0]
	check(ci.center == Vector2(3, 1) and is_equal_approx(ci.radius, 1.0), "circle center and radius")
	var ar := Transform.scale({"type": "arc", "center": Vector2(2, 1), "radius": 1.0, "start": 0.3, "sweep": 1.2}, b, 0.5)[0]
	check(ar.center == Vector2(1.5, 1) and is_equal_approx(ar.radius, 0.5) and ar.start == 0.3 and ar.sweep == 1.2, "arc radius, angles kept")
	var z := {"type": "line", "a": Vector2(0, 0), "b": Vector2(1, 0)}
	check(Transform.scale(z, b, 0.0)[0] == z and Transform.scale(z, b, -2.0)[0] == z, "factor <= 0 returns the shape")


func _test_scale_tool() -> void:
	var c := _canvas()
	c.add_shape({"type": "line", "a": Vector2(1, 1), "b": Vector2(2, 1)})
	c.select_all()
	c.set_tool("scale")
	check(c.tool == "scale", "scale tool needs selection and gets it")
	c.click_at(Vector2(1, 1), false, true)
	c.set_input_buffer("12/8")
	check(c.commit_input(), "typed factor commits")
	check(c.project.shapes.size() == 1 and c.project.shapes[0].b.is_equal_approx(Vector2(2.5, 1)), "typed 12/8 scales x1.5")
	c.undo()
	check(c.project.shapes[0].b == Vector2(2, 1), "scale undoes")
	c.select_all()
	c.set_tool("scale")
	c.click_at(Vector2(1, 1), false, true)
	c.click_at(Vector2(3, 1), false, true)
	check(c.project.shapes[0].b.is_equal_approx(Vector2(3, 1)), "click distance 2 in gives x2")
	var c2 := _canvas()
	c2.set_tool("scale")
	check(c2.tool == "scale" and c2.selecting_objects, "scale with empty selection asks to select objects")


func _test_rescale() -> void:
	var m: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(m)
	for i in 5:
		await process_frame
	m.canvas.project.width_in = 8.0
	m.canvas.project.height_in = 6.0
	m.canvas.add_shape({"type": "line", "a": Vector2(1, 1), "b": Vector2(2, 2)})
	m.run_command("rescale 1.5")
	var p: ProjectData = m.canvas.project
	check(is_equal_approx(p.width_in, 12.0) and is_equal_approx(p.height_in, 9.0), "RESCALE scales the panel")
	check(p.shapes[0].b.is_equal_approx(Vector2(3, 3)), "RESCALE scales shapes about origin")
	check(is_equal_approx(m.width_spin.value, 12.0), "size spinbox updated")
	m.run_command("layer Glow")
	check(p.layers.size() == 5 and p.current_layer == 4, "LAYER creates and selects")
	m.run_command("la cut lines")
	check(p.current_layer == 0, "LA picks an existing layer case-insensitively")
	m.queue_free()
	await process_frame


func _test_files() -> void:
	var old := {"format": 1, "name": "Old", "width_in": 5, "height_in": 5,
		"shapes": [{"type": "line", "a": [0, 0], "b": [1, 1]}]}
	var p := ProjectData.from_dict(old)
	check(p.shapes.size() == 1 and p.shapes[0].layer == 0 and p.layers.size() == 4, "format 1 loads on layer 0 with default layers")
	var q := ProjectData.new()
	q.layers[1].color = Color("ff8800")
	q.layers[1].linetype = "center"
	q.layers[2].visible = false
	q.layers[3].locked = true
	q.current_layer = 3
	q.shapes.append({"type": "line", "a": Vector2(0, 0), "b": Vector2(1, 1), "layer": 2})
	var json := JSON.stringify(q.to_dict())
	var r := ProjectData.from_dict(JSON.parse_string(json))
	check(r.layers.size() == 4 and r.layers[0].color == null and r.layers[1].color == Color("ff8800"), "colors round trip (theme stays null)")
	check(r.layers[1].linetype == "center" and r.layers[2].visible == false and r.layers[3].locked and r.layers[1].weight == 0.21875, "layer props round trip")
	check(r.current_layer == 3 and r.shapes[0].layer == 2 and r.shapes[0].a is Vector2, "current layer and shape layer round trip")
	check(q.to_dict().format == ProjectData.FORMAT, "current format")


func _test_layers_behavior() -> void:
	var c := _canvas()
	c.project.width_in = 8
	c.project.height_in = 8
	var box := {"type": "box", "a": Vector2(1, 1), "b": Vector2(5, 5)}
	c.add_shape(box)
	check(c.project.shapes[0].layer == 0, "new shape gets current layer 0")
	c.set_current_layer(1)
	c.add_shape({"type": "line", "a": Vector2(3, 1), "b": Vector2(3, 5)})
	check(c.project.shapes[1].layer == 1, "new shape gets current layer 1")
	check(c.pieces.size() >= 2, "pieces found (%d)" % c.pieces.size())
	var n := c.pieces.size()
	c.set_layer_prop(1, "visible", false)
	check(c.pieces.size() < n, "hidden layer excluded from pieces")
	check(c.pick(Vector2(3, 3)) == -1, "hidden shape not pickable")
	c.set_layer_prop(1, "visible", true)
	check(c.pick(Vector2(3, 3)) == 1, "visible shape pickable")
	c.set_layer_prop(1, "cuts", false)
	check(c.pieces.size() < n, "non-cut layer excluded from pieces")
	check(c.pick(Vector2(3, 3)) == 1, "non-cut layer still pickable")
	c.set_layer_prop(1, "locked", true)
	check(c.pick(Vector2(3, 3)) == -1, "locked shape not pickable")
	c.set_layer_prop(1, "locked", false)
	c.selection = [1]
	c.set_layer_prop(1, "visible", false)
	check(c.selection.is_empty(), "hiding a layer drops its shapes from the selection")
	c.set_layer_prop(1, "visible", true)
	c.selection = [1]
	c.move_selection_to_layer(2)
	check(c.project.shapes[1].layer == 2, "move selection to layer")
	c.undo()
	check(c.project.shapes[1].layer == 1, "layer assignment undoes")
