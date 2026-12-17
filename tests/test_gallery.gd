extends SceneTree
## godot --headless --path . --script res://tests/test_gallery.gd

var failures := 0


func check(cond: bool, label: String) -> void:
	if cond:
		print("  ok  ", label)
	else:
		failures += 1
		printerr("  FAIL ", label)


func _four_piece_canvas() -> DesignCanvas:
	var c := DesignCanvas.new()
	c.glass_library = GlassLibrary.load_all()
	c.project.width_in = 8.0
	c.project.height_in = 6.0
	c.project.shapes.append({"type": "line", "a": Vector2(4, 0), "b": Vector2(4, 6)})
	c.project.shapes.append({"type": "line", "a": Vector2(0, 3), "b": Vector2(8, 3)})
	c.refresh_pieces()
	c.assign_glass(Vector2(2, 1.5), "wm-candy-apple")
	c.assign_glass(Vector2(6, 1.5), "os-dark-blue-opal")
	c.assign_glass(Vector2(2, 4.5), "wm-dandelion")
	c.assign_glass(Vector2(6, 4.5), "kk-clear-light-seedy")
	return c


func _init() -> void:
	# light math
	var blue := Color("#2f6b3a")
	var back := GalleryLight.back_light(GalleryLight.sky(12.5))
	var cath := GalleryLight.transmitted(blue, "clear", back)
	var opal := GalleryLight.transmitted(blue, "opaque", back)
	var lum := func(c: Color) -> float: return c.r + c.g + c.b
	check(lum.call(opal) < lum.call(cath), "opal passes less light than cathedral of the same color")
	check(lum.call(GalleryLight.transmitted(blue, "semi", back)) < lum.call(cath), "semi passes less than cathedral")
	var night := GalleryLight.sky(22.0)
	var lamp := GalleryLight.room_light(night, true)
	var op_n := GalleryLight.transmitted(Color("#e8792b"), "opaque", GalleryLight.back_light(night), lamp)
	var ca_n := GalleryLight.transmitted(Color("#e8792b"), "clear", GalleryLight.back_light(night), lamp)
	check(lum.call(op_n) > lum.call(ca_n), "at night under a lamp opal glows brighter than cathedral")
	check(GalleryLight.sun_elevation(12.5) > 50.0 and GalleryLight.sun_elevation(22.0) < 0.0, "sun high at noon, below at night")
	check(GalleryLight.label(18.2).begins_with("Golden hour"), "18:12 is golden hour")
	check(absf(GalleryView.bead_width("7/32") - 0.134) < 0.01, "7/32 foil -> ~0.13 in solder line")

	# view built from a 4-piece design
	var c := _four_piece_canvas()
	check(c.pieces.size() == 4, "four pieces")
	await process_frame
	root.size = Vector2i(1440, 900)
	await process_frame
	root.add_child(c)
	var g := (load("res://scenes/gallery/gallery_view.tscn") as PackedScene).instantiate() as GalleryView
	g.setup(c)
	root.add_child(g)
	await process_frame
	await process_frame
	check(g.glass_pieces.size() == 4 and g.lit_colors.size() == 4, "gallery has 4 lit pieces")
	check(g.vp.size.x > 100 and g.vp.size.y > 100, "panel texture sized")
	check(g.panel_rect.size.x > 50.0 and g.size.x > 1000.0, "panel placed on the stage")
	var reds := 0
	for gp in g.glass_pieces:
		if gp.glass.r > 0.6 and gp.glass.g < 0.3:
			reds += 1
	check(reds == 1, "assigned glass color carried in (candy apple)")
	g.set_time_of_day("noon")
	var noon_sky: Color = g.sky_colors().zenith
	var noon_col: Color = g.lit_colors[0]
	g.set_time_of_day("night")
	var night_sky: Color = g.sky_colors().zenith
	check(not noon_sky.is_equal_approx(night_sky) and lum.call(night_sky) < lum.call(noon_sky), "night sky darker than noon")
	check(not noon_col.is_equal_approx(g.lit_colors[0]), "time of day changes the lit glass")
	check(g.time_slider.value > 21.0, "slider follows the preset")
	g.set_time_of_day("golden")
	g.set_god_rays(true, 0.8)
	check(g.rays_param() > 0.1 and g.rays.visible, "god rays on sets shader strength")
	g.set_god_rays(false)
	check(g.rays_param() == 0.0 and not g.rays.visible, "god rays off zeroes the shader")
	g.set_patina("blue")
	check(g.art.patina == "blue" and g.patina_opt.get_selected_metadata() == "blue", "cold blue patina chosen")
	for b in ["wall", "lightbox", "garden", "window"]:
		g.set_backdrop(b)
		check(g.backdrop == b and g.panel_rect.size.x > 50.0, "backdrop %s lays out" % b)
	g.set_sun_turn(30.0)
	check(g.turn_deg == 30.0, "sun turned")

	var path: String = await g.snapshot()
	check(path.begins_with("user://snapshots/") and FileAccess.file_exists(path), "snapshot wrote " + path)
	var img := Image.load_from_file(ProjectSettings.globalize_path(path)) if path != "" else null
	check(img != null and img.get_width() > 32, "snapshot is a readable PNG")

	var closed := [false]
	g.closed.connect(func() -> void: closed[0] = true)
	var esc := InputEventKey.new()
	esc.keycode = KEY_ESCAPE
	esc.pressed = true
	root.push_input(esc)
	await process_frame
	check(closed[0], "Esc closes the gallery")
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
	var mg: GalleryView = m.open_gallery()
	await process_frame
	check(mg != null and mg.is_inside_tree() and mg.visible, "main.open_gallery() shows the gallery")
	check(m.overlay_active, "gallery owns the keyboard")
	check(mg.glass_pieces.size() == m.canvas.pieces.size() and mg.glass_pieces.size() >= 2, "gallery reads the main canvas pieces")
	check(m.open_gallery() == mg, "second open reuses the view")
	check(mg.size.x >= 1400.0, "gallery fills the window")
	await process_frame
	check(not (is_instance_valid(Juice.instance.pill) and Juice.instance.pill.visible), "the step tab marker hides while the gallery is open")
	var found := false
	for n in m.find_children("HeaderGallery", "Button", true, false):
		found = true
	check(found, "header gallery button exists")
	m.set_mode("designer")
	await process_frame
	var mw: float = m.mode_pill.size.x
	m.set_mode("artisan")
	await process_frame
	check(absf(m.mode_pill.size.x - mw) < 0.5, "Designer and Artisan mode buttons are the same width (%s vs %s)" % [mw, m.mode_pill.size.x])
	m.set_mode("designer")
	mg.close()
	await process_frame
	check(m.gallery == null and not m.overlay_active, "close releases the keyboard")
	check(m.run_command("GALLERY") and m.gallery != null, "GALLERY command opens it")
	m.gallery.close()
	await process_frame
	check(m.run_command("preview") and m.gallery != null, "PREVIEW alias opens it")
	m.gallery.close()
	check(load("res://scripts/commands.gd").resolve("gallery").cmd == "gallery", "command vocabulary")

	if failures == 0:
		print("All tests passed.")
	else:
		printerr("%d test(s) failed." % failures)
	quit(1 if failures > 0 else 0)
