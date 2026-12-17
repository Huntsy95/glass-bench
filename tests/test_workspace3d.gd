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


func _test_lighting() -> void:
	var c := _canvas()
	root.add_child(c)
	var w := (load("res://scenes/workspace3d/workspace_3d.tscn") as PackedScene).instantiate() as Workspace3D
	w.setup(c)
	root.add_child(w)
	await process_frame
	var kc := w.key_light.light_color
	check(kc.r > kc.b + 0.15, "key light is warm (%s)" % kc)
	check(w.key_light.shadow_blur > 1.0, "shadow edges are softened")
	check(w.caustics_root.get_child_count() == w.glass_root.get_child_count(), "each glass piece throws colored light on the paper")
	var cm := w.caustics_root.get_child(0) as MeshInstance3D
	var gm := w.glass_root.get_child(0) as MeshInstance3D
	check(cm.mesh.get_aabb().position.y < gm.mesh.get_aabb().position.y, "the caustic lies on the paper, under the glass")
	var mat := cm.material_override as ShaderMaterial
	check(mat != null and (mat.get_shader_parameter("tint") as Color).r > 0.5, "tinted by the glass color (red)")
	check(w.light_shift().length() > 0.1, "caustic is shifted along the light")
	var edge := gm.mesh.surface_get_material(1) as ShaderMaterial
	check(edge != null and edge.shader.resource_path.ends_with("glass_edge.gdshader"), "glass edges catch the rim light")
	w.queue_free()
	c.queue_free()
	await process_frame


func _test_preview_widget() -> void:
	var holder := Control.new()
	holder.size = Vector2(1000, 700)
	root.add_child(holder)
	var c := _canvas()
	holder.add_child(c)
	var bp := BenchPreview.new()
	bp.setup(null, c)
	holder.add_child(bp)
	await process_frame
	await process_frame
	var w := bp.bench
	check(w != null and w.preview and w.compact, "preview widget holds a compact preview bench")
	check(bp.is_docked_top_right(), "widget docks top-right")
	check(not w.nav_ball.visible and not w.pill.visible, "no bench chrome in the small preview")
	# on-demand rendering: idle frames hold, changes render
	for i in 8:
		await process_frame
	check(not w.is_rendering(), "idle: the preview stops rendering")
	var r0 := w.render_requests
	c.assign_glass(Vector2(9, 2), "wm-candy-apple")
	await process_frame
	await process_frame
	check(w.glass_root.get_child_count() == 3 and w.render_requests > r0, "a design change rebuilds and re-renders the preview")
	var r1 := w.render_requests
	w.orbit(Vector2(30, 0))
	check(w.render_requests > r1 and w.is_rendering(), "orbiting renders")
	# LMB drag orbits in the preview
	var y0 := w.yaw
	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = true
	w._gui_input(press)
	var mm := InputEventMouseMotion.new()
	mm.relative = Vector2(40, 0)
	mm.button_mask = MOUSE_BUTTON_MASK_LEFT
	w._gui_input(mm)
	check(not is_equal_approx(w.yaw, y0), "left drag orbits inside the preview")
	var rel := press.duplicate() as InputEventMouseButton
	rel.pressed = false
	w._gui_input(rel)
	# RMB pans
	var t0 := w.target
	var rp := InputEventMouseButton.new()
	rp.button_index = MOUSE_BUTTON_RIGHT
	rp.pressed = true
	w._gui_input(rp)
	var mm2 := InputEventMouseMotion.new()
	mm2.relative = Vector2(30, 10)
	mm2.button_mask = MOUSE_BUTTON_MASK_RIGHT
	w._gui_input(mm2)
	check(w.target != t0, "right drag pans inside the preview")
	rp.pressed = false
	w._gui_input(rp)
	# keys over the canvas are not stolen
	var ax := w.axes_on
	var xk := InputEventKey.new()
	xk.keycode = KEY_X
	xk.pressed = true
	w._input(xk)
	check(w.axes_on == ax, "hotkeys are left to the canvas when the mouse is elsewhere")
	# pop larger and back
	var small := bp.size
	bp.set_popped(true)
	await process_frame
	check(bp.size.x > small.x * 1.5 and not w.compact and w.nav_ball.visible, "Larger pops it up with the full bench controls")
	w.escape_pressed.emit()
	await process_frame
	check(not bp.popped and w.compact and bp.size.x < small.x + 2.0, "Esc docks it again")
	bp.set_collapsed(true, false)
	await process_frame
	check(not w.visible and bp.size.y < 60.0, "collapsible to its header")
	bp.set_collapsed(false, false)
	bp.set_size_mode("medium", false)
	await process_frame
	check(bp.size.x > small.x + 100.0, "medium is bigger")
	holder.queue_free()
	await process_frame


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

	# lighting polish + caustics (standalone bench)
	await _test_lighting()
	# docked preview widget
	await _test_preview_widget()

	# from the main scene: the 3D bench is a docked preview window now
	var m: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(m)
	for i in 6:
		await process_frame
	root.size = Vector2i(1440, 900)
	await process_frame
	if m.bench3d != null:  # a saved "shown" preview from settings: start from hidden
		m.set_bench_preview(false)
	m.canvas.project.shapes.append({"type": "line", "a": Vector2(4, 0), "b": Vector2(4, 8)})
	m.canvas.refresh_pieces()
	m.canvas.assign_glass(Vector2(2, 2), "wm-candy-apple")
	check(m.run_command("BENCH3D") and m.bench3d is BenchPreview, "BENCH3D shows the 3D preview window")
	await process_frame
	await process_frame
	var bp: BenchPreview = m.bench3d
	var b3: Workspace3D = bp.bench
	check(bp.is_inside_tree() and bp.get_parent() == m.canvas, "it docks in the canvas")
	check(bp.is_docked_top_right(), "in the canvas's top-right corner")
	check(bp.size.x < m.canvas.size.x * 0.5 and bp.size.y < m.canvas.size.y * 0.5, "and is small (%s)" % bp.size)
	check(not m.overlay_active, "the canvas keeps the keyboard")
	check(b3.preview and b3.compact, "preview mode, no overlay chrome")
	check(b3.glass_root.get_child_count() == 1, "main canvas glass shows in 3D")
	check(TitleScreen.read_setting("bench_preview", "") == "true", "shown state is saved")
	# live update from the main canvas
	m.canvas.assign_glass(Vector2(6, 6), "wm-candy-apple")
	await process_frame
	await process_frame
	check(b3.glass_root.get_child_count() == 2, "live: glass assigned on the canvas appears in the preview")
	# Esc over the canvas does not close it
	var esc := InputEventKey.new()
	esc.keycode = KEY_ESCAPE
	esc.pressed = true
	root.push_input(esc)
	await process_frame
	check(is_instance_valid(bp) and m.bench3d == bp, "Esc on the canvas leaves the preview open")
	check(m.canvas.is_visible_in_tree(), "2D canvas is showing")
	# collapse / size persist
	bp.set_collapsed(true)
	await process_frame
	check(not b3.visible and bp.size.y < 60.0, "collapse shrinks it to its header")
	check(TitleScreen.read_setting("bench_preview_collapsed", "") == "true", "collapsed state is saved")
	bp.set_collapsed(false)
	bp.set_size_mode("medium")
	await process_frame
	check(TitleScreen.read_setting("bench_preview_size", "") == "medium" and b3.custom_minimum_size == BenchPreview.SIZES["medium"], "medium size is saved")
	m.toggle_bench3d()
	await process_frame
	check(m.bench3d == null and TitleScreen.read_setting("bench_preview", "") == "false", "toggle hides it and saves that")
	check(m.run_command("workspace") and m.bench3d is BenchPreview, "WORKSPACE alias shows it")
	await process_frame
	check((m.bench3d as BenchPreview).size_mode == "medium", "it comes back at the remembered size")
	(m.bench3d as BenchPreview).set_size_mode("small")
	# ribbon button is lit while the preview is open
	var rb: Button = m.ribbon.item_buttons.get("bench3d")
	check(rb != null and rb.toggle_mode and rb.button_pressed, "ribbon 3D bench button is highlighted while open")
	# drag the header to move, drag a border to resize; both are saved
	var bq: BenchPreview = m.bench3d
	await process_frame
	var p0 := bq.position
	await _ldrag(bq, bq.title_label.get_global_rect().get_center(), Vector2(-200, 120))
	check(bq.position.distance_to(p0 + Vector2(-200, 120)) < 2.0, "header drag moves the window (%s -> %s)" % [p0, bq.position])
	check(TitleScreen.read_setting("bench_preview_pos", "") != "", "position is saved")
	var s0 := bq.size
	var r0 := bq.get_global_rect()
	await _ldrag(bq, Vector2(r0.end.x - 2, r0.end.y - 2), Vector2(80, 60))
	check(bq.size.distance_to(s0 + Vector2(80, 60)) < 2.0, "corner drag resizes freely (%s -> %s)" % [s0, bq.size])
	check(absf(bq.bench.custom_minimum_size.x - (BenchPreview.SIZES["small"].x + 80)) < 2.0, "the 3D view grows with it")
	check(TitleScreen.read_setting("bench_preview_wh", "") == "%d,%d" % [roundi(bq.view_wh.x), roundi(bq.view_wh.y)], "size is saved")
	var l0 := bq.get_global_rect()
	await _ldrag(bq, Vector2(l0.position.x + 2, l0.get_center().y), Vector2(-50, 0))
	check(absf(bq.get_global_rect().end.x - l0.end.x) < 2.0 and bq.size.x > l0.size.x + 45.0, "left border grows it leftward, right edge stays")
	await _ldrag(bq, bq.title_label.get_global_rect().get_center(), Vector2(5000, -5000))
	check(bq.get_global_rect().end.x <= m.canvas.get_global_rect().end.x + 1.0 and bq.position.y >= 0.0, "it stays on the canvas")
	var keep := bq.size
	m.toggle_bench3d()
	await process_frame
	check(not rb.button_pressed, "ribbon button unlit when closed")
	m.toggle_bench3d()
	await process_frame
	check((m.bench3d as BenchPreview).size.distance_to(keep) < 2.0, "comes back at the dragged size")
	(m.bench3d as BenchPreview).set_size_mode("small")
	m.toggle_bench3d()
	m.ribbon_action("bench3d")
	check(m.bench3d != null, "ribbon View action shows it")
	await process_frame
	# Settings reset restores the defaults (shown, small, expanded)
	(m.bench3d as BenchPreview).set_collapsed(true)
	m.set_bench_preview(false)
	m.open_settings()
	m.settings_panel.hide()
	m.settings_panel.reset_settings()
	await process_frame
	check(m.bench3d is BenchPreview and not (m.bench3d as BenchPreview).collapsed and (m.bench3d as BenchPreview).size_mode == "small", "Reset settings shows the preview again, small and open")
	check(ResourceLoader.exists("res://assets/icons/bench3d.svg"), "bench3d icon exists")
	check(load("res://scripts/commands.gd").resolve("bench3d").cmd == "bench3d", "command vocabulary")
	# Textured glass: a faceted low-poly top that dips and rises; smooth glass stays flat.
	var sq := PackedVector2Array([Vector2(0, 0), Vector2(3, 0), Vector2(3, 2), Vector2(0, 2)])
	var parts: Array = Workspace3D.relief_points(sq)
	check((parts[1] as PackedVector2Array).size() > 60, "relief grid fills the piece (%d)" % (parts[1] as PackedVector2Array).size())
	var hmin := INF
	var hmax := -INF
	for q in parts[1]:
		var hh := Workspace3D.relief_height("ripple", q, 0.0)
		hmin = minf(hmin, hh)
		hmax = maxf(hmax, hh)
	check(hmin >= -1e-4 and hmax <= Workspace3D.RELIEF_AMP["ripple"] + 1e-4 and hmax - hmin > 0.02, "ripple heights rise and dip (%.3f..%.3f)" % [hmin, hmax])
	check(Workspace3D.relief_height("smooth", Vector2(1, 1), 0.0) == 0.0 and Workspace3D.relief_height("seedy", Vector2(1, 1), 0.0) == 0.0, "smooth and seedy stay flat")
	var ws := Workspace3D.new()
	var flat := ws.extrude_mesh(sq, 0.0, 0.1, StandardMaterial3D.new(), StandardMaterial3D.new())
	var bump := ws.extrude_mesh(sq, 0.0, 0.1, StandardMaterial3D.new(), StandardMaterial3D.new(), "ripple", 0.3)
	var nflat: int = (flat.surface_get_arrays(0)[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
	var nbump: int = (bump.surface_get_arrays(0)[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
	check(nbump > nflat * 20, "ripple top is a real mesh (%d vs %d verts)" % [nbump, nflat])
	var up_n := 0
	var tilted := 0
	for n in (bump.surface_get_arrays(0)[Mesh.ARRAY_NORMAL] as PackedVector3Array):
		if n.y > 0.0:
			up_n += 1
			if n.y < 0.999:
				tilted += 1
	check(tilted > up_n / 3, "ripple facets tilt to catch the light (%d of %d)" % [tilted, up_n])
	ws.free()
	m.queue_free()
	await process_frame

	if failures == 0:
		print("All tests passed.")
	else:
		printerr("%d test(s) failed." % failures)
	quit(1 if failures > 0 else 0)


func _ldrag(target: Control, from: Vector2, d: Vector2) -> void:
	var steps := 4
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = true
	e.position = from
	e.global_position = from
	e.button_mask = MOUSE_BUTTON_MASK_LEFT
	root.push_input(e)
	await process_frame
	for i in range(1, steps + 1):
		var mm := InputEventMouseMotion.new()
		mm.position = from + d * (float(i) / steps)
		mm.global_position = mm.position
		mm.button_mask = MOUSE_BUTTON_MASK_LEFT
		root.push_input(mm)
		await process_frame
	var u := InputEventMouseButton.new()
	u.button_index = MOUSE_BUTTON_LEFT
	u.pressed = false
	u.position = from + d
	u.global_position = u.position
	root.push_input(u)
	await process_frame
