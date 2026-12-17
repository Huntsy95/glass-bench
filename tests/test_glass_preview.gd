extends SceneTree
## Glass step: hover preview, Q / E grain turns, owned filter and unowned costs.
##   godot --headless --path . --script res://tests/test_glass_preview.gd

const Pieces := preload("res://scripts/pieces.gd")

var failures := 0


func check(cond: bool, label: String) -> void:
	if cond:
		print("  ok  ", label)
	else:
		failures += 1
		printerr("  FAIL ", label)


func _init() -> void:
	var lib := GlassLibrary.load_all()
	var c := DesignCanvas.new()
	c.glass_library = lib
	c.project.width_in = 12.0
	c.project.height_in = 8.0
	c.project.shapes.append({"type": "line", "a": Vector2(6, 0), "b": Vector2(6, 8)})
	c.refresh_pieces()
	root.add_child(c)
	await process_frame
	var id := "os-dark-purple-waterglass"
	c.current_glass = id
	c.set_tool("glass")
	c._mouse_in = true
	c._hover_piece = Pieces.piece_at(c.pieces, Vector2(3, 4))
	check(c.glass_preview_piece() >= 0, "glass tool previews the hovered piece")
	c.set_tool("select")
	check(c.glass_preview_piece() == -1, "no preview outside the glass tool")
	c.set_tool("glass")
	c._hover_piece = Pieces.piece_at(c.pieces, Vector2(3, 4))
	c.current_grain = 0.0
	c.turn_grain(1)
	check(is_equal_approx(c.current_grain, DesignCanvas.GRAIN_STEP), "E turns the grain one step")
	c.turn_grain(-1, true)
	check(is_equal_approx(c.current_grain, DesignCanvas.GRAIN_STEP - DesignCanvas.GRAIN_FINE), "Shift turns finer")
	c.assign_glass(Vector2(3, 4), id, c.current_grain)
	c.turn_grain(1)
	var a: Dictionary = c.glass_at(Vector2(3, 4))
	check(is_equal_approx(float(a.grain_deg), c.current_grain), "turning over a piece with this glass turns its grain too")
	var z: float = c.zoom if "zoom" in c else 0.0
	var wheel := InputEventMouseButton.new()
	wheel.button_index = MOUSE_BUTTON_WHEEL_UP
	wheel.pressed = true
	wheel.ctrl_pressed = true
	var g0 := c.current_grain
	c._gui_input(wheel)
	check(not is_equal_approx(c.current_grain, g0), "Ctrl+wheel turns the grain in the glass tool")
	if "zoom" in c:
		check(is_equal_approx(c.zoom, z), "and does not zoom the view")

	# Owned filter and costs
	var p := GlassPicker.new()
	p.settings_path = "user://_test_glass_preview.cfg"
	root.add_child(p)
	p.setup(c, lib)
	var shop := ShopState.new()
	shop.add_stock(GlassStock.new_sheet("wm-candy-apple", Vector2(12, 12)))
	p.owned = func(gid: String) -> bool: return shop.owns_glass(gid)
	p.refresh_owned()
	await process_frame
	check(shop.owns_glass("wm-candy-apple") and not shop.owns_glass(id), "shop owns what is in stock")
	p.own_opt.select(1)
	p._apply_filter()
	check(p.visible_ids() == ["wm-candy-apple"], "Owned filter shows only owned glass")
	p.own_opt.select(2)
	p._apply_filter()
	check(p.visible_ids().size() == lib.size() - 1, "Not owned shows the rest")
	var use := p.used_box.find_child("Use_" + id, true, false) as Label
	check(use != null and use.text.contains("NOT OWNED") and use.text.contains("Stock sheet") and use.text.contains("Just this area"), "unowned glass shows sheet price and area cost")
	var g := c.glass_info(id)
	check(is_equal_approx(GlassPicker.area_price(g, 72.0), float(g.price_from_usd) * 0.5), "half a sheet costs half")
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://_test_glass_preview.cfg"))
	if failures == 0:
		print("All tests passed.")
	else:
		print("FAILED: %d" % failures)
	quit(failures)
