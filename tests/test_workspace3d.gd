extends SceneTree
## 3D bench workspace. Run with:
##   godot --headless --path . --script res://tests/test_workspace3d.gd

var failures := 0


func check(cond: bool, label: String) -> void:
	if cond:
		print("  ok  ", label)
	else:
		failures += 1
		printerr("  FAIL ", label)


func _canvas() -> DesignCanvas:
	var c := DesignCanvas.new()
	c.glass_library = GlassLibrary.load_all()
	c.project.width_in = 12.0
	c.project.height_in = 8.0
	c.project.shapes.append({"type": "line", "a": Vector2(6, 0), "b": Vector2(6, 8)})
	c.project.shapes.append({"type": "line", "a": Vector2(0, 4), "b": Vector2(12, 4)})
	c.refresh_pieces()
	c.assign_glass(Vector2(3, 2), "wm-candy-apple")
	c.assign_glass(Vector2(9, 6), "kk-clear-light-seedy")
	return c


func _init() -> void:
	await process_frame
	root.size = Vector2i(1440, 900)
	await process_frame
	var c := _canvas()
	check(c.pieces.size() == 4, "four pieces")
	root.add_child(c)
	var w := (load("res://scenes/workspace3d/workspace_3d.tscn") as PackedScene).instantiate() as Workspace3D
	w.setup(c)
	root.add_child(w)
	await process_frame
	await process_frame
	check(w.pieces_data.size() == 4, "workspace reads 4 pieces")
	check(w.glass_root.get_child_count() == 2, "2 assigned glasses -> 2 glass meshes (got %d)" % w.glass_root.get_child_count())
	var gm := w.glass_root.get_child(0) as MeshInstance3D
	check(gm != null and gm.mesh is ArrayMesh and gm.mesh.get_surface_count() == 2, "glass mesh has faces + ink edges")
	if gm:
		var aabb := gm.mesh.get_aabb()
		check(absf(aabb.size.y - Workspace3D.GLASS_T) < 0.01 and aabb.position.y > 0.0, "glass is 1/8 in thick, raised over the paper")
		check(aabb.size.x > 5.0 and aabb.size.x < 6.0, "glass piece spans its 6 in cell, inset from the lines")
	check(Workspace3D.glass_alpha("clear") < Workspace3D.glass_alpha("opaque"), "cathedral is more see-through than opal")
	var ts := w.pattern_vp.size
	check(absf(float(ts.x) / float(ts.y) - 12.0 / 8.0) < 0.01, "pattern texture matches the panel aspect (%s)" % ts)
	check(w.pattern_art.numbers.size() == 4, "pattern prints 4 piece numbers")
	check(w.pins_root.get_child_count() == 4, "4 push pins at the pattern corners")
	check(w.board != null and w.board.material_override == w.homasote_material, "default surface is Homasote")

	# live refresh: a design edit while the bench is open rebuilds it
	c.project.shapes.append({"type": "line", "a": Vector2(3, 0), "b": Vector2(3, 8)})
	c.refresh_pieces()
	c.shapes_changed.emit()
	await process_frame
	await process_frame
	check(w.pieces_data.size() == 6, "bench refreshes after a design edit (got %d)" % w.pieces_data.size())
	c.assign_glass(Vector2(1, 1), "wm-candy-apple")
	await process_frame
	await process_frame
	check(w.glass_root.get_child_count() >= 3, "bench refreshes after a glass assignment")

	w.snap_view(Vector3.UP)
	var fwd := -w.camera.global_transform.basis.z
	check(fwd.dot(Vector3.DOWN) > 0.999, "nav ball snap to top looks straight down")
	check(w.camera.global_transform.origin.y > 5.0, "top camera sits above the board")
	w.snap_view(Vector3.BACK)
	check((-w.camera.global_transform.basis.z).dot(Vector3.FORWARD) > 0.999, "front snap looks along -Z")
	var nb := w.nav_ball
	var balls := nb.balls()
	check(balls.size() == 6, "nav ball shows 6 axis ends")
	var top_ball := -1
	for k in balls.size():
		if balls[k].axis == Vector3.UP:
			top_ball = k
	var got: Array = []
	nb.snap_requested.connect(func(a: Vector3) -> void: got.append(a))
	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = true
	press.position = balls[top_ball].pos
	nb._gui_input(press)
	var rel := press.duplicate() as InputEventMouseButton
	rel.pressed = false
	nb._gui_input(rel)
	check(got.size() == 1 and got[0] == Vector3.UP, "clicking the Y ball asks for the top view")
	check((-w.camera.global_transform.basis.z).dot(Vector3.DOWN) > 0.999, "and the camera now looks down")
	var y0 := w.yaw
	w.orbit(Vector2(50, 0))
	check(not is_equal_approx(w.yaw, y0), "drag orbits")
	var d0 := w.dist
	w.zoom(0.5)
	check(w.dist < d0, "wheel zooms in")

	var before := w.board.material_override
	w.toggle_surface()
	check(w.surface == "mat" and w.board.material_override == w.mat_material and before != w.mat_material, "surface toggle swaps the board material")
	check(not w.pins_root.visible, "no pins on the cutting mat")
	w.toggle_surface()
	check(w.board.material_override == w.homasote_material, "and back to Homasote")
	w.set_pixel(true)
	check(w.view_box.stretch_shrink == 3, "pixel mode renders at 1/3 size")
	w.set_pixel(false)
	var ax := w.axes_on
	var xk := InputEventKey.new()
	xk.keycode = KEY_X
	xk.pressed = true
	root.push_input(xk)
	await process_frame
	check(w.axes_on != ax and w.axes_root.visible == w.axes_on, "X toggles the origin axes")
	w.queue_free()
	c.queue_free()
	await process_frame

	# from the main scene
	var m: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(m)
	for i in 6:
		await process_frame
	root.size = Vector2i(1440, 900)
	await process_frame
	m.canvas.project.shapes.append({"type": "line", "a": Vector2(4, 0), "b": Vector2(4, 8)})
	m.canvas.refresh_pieces()
	m.canvas.assign_glass(Vector2(2, 2), "wm-candy-apple")
	check(m.run_command("BENCH3D") and m.bench3d != null, "BENCH3D opens the 3D bench")
	await process_frame
	var b3: Workspace3D = m.bench3d
	check(b3.is_inside_tree() and b3.get_parent() == m.canvas, "it overlays the canvas")
	check(b3.size.x >= m.canvas.size.x - 1.0 and b3.size.y >= m.canvas.size.y - 1.0, "and fills it")
	check(m.overlay_active, "3D bench owns the keyboard")
	check(b3.glass_root.get_child_count() == 1, "main canvas glass shows in 3D")
	var esc := InputEventKey.new()
	esc.keycode = KEY_ESCAPE
	esc.pressed = true
	root.push_input(esc)
	await process_frame
	await process_frame
	check(m.bench3d == null and not m.overlay_active, "Esc closes and returns to 2D")
	check(m.canvas.is_visible_in_tree(), "2D canvas is showing")
	check(m.run_command("workspace") and m.bench3d != null, "WORKSPACE alias opens it")
	m.toggle_bench3d()
	await process_frame
	check(m.bench3d == null, "toggle closes it again")
	m.ribbon_action("bench3d")
	check(m.bench3d != null, "ribbon View action opens it")
	m.ribbon_action("bench3d")
	check(ResourceLoader.exists("res://assets/icons/bench3d.svg"), "bench3d icon exists")
	check(load("res://scripts/commands.gd").resolve("bench3d").cmd == "bench3d", "command vocabulary")

	if failures == 0:
		print("All tests passed.")
	else:
		printerr("%d test(s) failed." % failures)
	quit(1 if failures > 0 else 0)
