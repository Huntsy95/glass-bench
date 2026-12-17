extends SceneTree
## godot --headless --path . --script res://tests/test_glass_filters.gd

var failures := 0


func check(cond: bool, label: String) -> void:
	if cond:
		print("  ok  ", label)
	else:
		failures += 1
		printerr("  FAIL ", label)


func ids(a: Array) -> Array:
	return a.map(func(g: Dictionary) -> String: return str(g.id))


func _init() -> void:
	# Counts below are pinned to the original 32-sheet seed (later sheets are appended).
	var lib := GlassLibrary.load_all().slice(0, 32)
	var F := GlassLibrary
	# --- pure filter logic ---
	check(F.filtered(lib, F.empty_filter()).size() == lib.size(), "empty filter keeps all")
	var rip := F.filtered(lib, {"textures": ["ripple"]})
	check(ids(rip) == ["kk-clear-ripple"] or (rip.size() == 1 and rip[0].texture == "ripple"), "ripple narrows to the ripple sheet")
	var str_ := F.filtered(lib, {"textures": ["streaky"]})
	check(str_.size() == 4 and str_.all(func(g): return g.type == "streaky"), "streaky (from type) = 4")
	var or_ := F.filtered(lib, {"textures": ["ripple", "seedy"]})
	check(or_.size() == 2, "OR within textures: ripple + seedy = 2")
	var clear := F.filtered(lib, {"opacity": ["clear"]})
	check(clear.size() == 15 and clear.all(func(g): return g.opacity == "clear"), "opacity clear = 15")
	check(F.filtered(lib, {"opacity": ["clear", "semi"]}).size() == 20, "OR within opacity: clear + semi = 20")
	var and_ := F.filtered(lib, {"textures": ["streaky"], "opacity": ["semi"]})
	check(and_.size() == 3 and and_.all(func(g): return g.type == "streaky" and g.opacity == "semi"), "AND across groups: streaky AND semi = 3")
	check(F.filtered(lib, {"textures": ["seedy"], "opacity": ["opaque"]}).is_empty(), "seedy AND opaque = none")
	var reds := F.filtered(lib, {"colors": ["red"]})
	check(reds.size() >= 4 and reds.all(func(g): return F.hue_family(Color(g.color)) == "red"), "red family (%d)" % reds.size())
	check(F.hue_family(Color("#15161a")) == "neutral" and F.hue_family(Color("#ecebe4")) == "neutral", "black and white are neutral")
	check(F.hue_family(Color("#1f3c8a")) == "blue" and F.hue_family(Color("#1f7a47")) == "green", "blue / green")
	check(F.hue_family(Color("#4a2c1f")) == "brown" and F.hue_family(Color("#9a5a1c")) == "brown", "chocolate and dark amber are brown")
	check(F.hue_family(Color("#e8792b")) == "orange" and F.hue_family(Color("#f2c414")) == "yellow", "orange / yellow")
	check(F.filtered(lib, {"colors": ["multi"]}).size() == 4, "multi = the streaky sheets")
	check(F.filtered(lib, {"colors": ["red", "blue"]}).size() == reds.size() + F.filtered(lib, {"colors": ["blue"]}).size(), "OR within colors")
	var every := 0
	for fam in F.COLOR_FAMILIES:
		if fam != "multi":
			every += F.filtered(lib, {"colors": [fam]}).size()
	check(every == lib.size(), "every sheet has exactly one hue family")
	# --- sorts ---
	var by_price := F.sorted(lib, "price")
	var ok := true
	for i in by_price.size() - 1:
		ok = ok and float(by_price[i].price_from_usd) <= float(by_price[i + 1].price_from_usd)
	check(ok and by_price.size() == lib.size(), "price sort ascending")
	var by_name := F.sorted(lib, "name")
	ok = true
	for i in by_name.size() - 1:
		ok = ok and Brands.display(by_name[i].name).to_lower() <= Brands.display(by_name[i + 1].name).to_lower()
	check(ok, "name sort uses shown names")
	var by_op := F.sorted(lib, "opacity")
	ok = true
	for i in by_op.size() - 1:
		ok = ok and F.OPACITIES.find(by_op[i].opacity) <= F.OPACITIES.find(by_op[i + 1].opacity)
	check(ok and by_op[0].opacity == "clear" and by_op[-1].opacity == "opaque", "opacity sort clear -> opaque")
	var by_brand := F.sorted(lib, "brand")
	ok = true
	for i in by_brand.size() - 1:
		ok = ok and Brands.display(by_brand[i].maker) <= Brands.display(by_brand[i + 1].maker)
	check(ok, "brand sort")
	var by_col := F.sorted(lib, "color")
	ok = true
	for i in by_col.size() - 1:
		ok = ok and F.COLOR_FAMILIES.find(F.hue_family(Color(by_col[i].color))) <= F.COLOR_FAMILIES.find(F.hue_family(Color(by_col[i + 1].color)))
	check(ok and F.hue_family(Color(by_col[0].color)) == "red", "color sort by hue family, red first")
	# --- icons ---
	for t in F.TEXTURES:
		check(ResourceLoader.exists(F.icon_path("tex", t)), "texture icon " + t)
	for o in F.OPACITIES:
		check(ResourceLoader.exists(F.icon_path("opa", o)), "opacity icon " + o)
	check(ResourceLoader.exists("res://assets/icons/col_palette.svg") and ResourceLoader.exists("res://assets/icons/filter_clear.svg"), "palette + clear icons")
	var unknown := []
	for g in GlassLibrary.load_all():
		for t in F.textures_of(g):
			if not F.TEXTURES.has(t):
				unknown.append(t)
	check(unknown.is_empty(), "every library texture has a filter icon %s" % [unknown])
	# --- persistence (own file, so the shared settings.cfg is not touched) ---
	var path := "user://test_glass_filters.cfg"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	var cf := ConfigFile.new()
	cf.set_value("ui", "keep_me", 7)
	cf.save(path)
	F.save_filter({"textures": ["ripple"], "opacity": ["semi", "clear"], "colors": ["blue"], "sort": "price"}, path)
	var back := F.load_filter(path)
	check(back.textures == ["ripple"] and back.opacity == ["semi", "clear"] and back.colors == ["blue"] and back.sort == "price", "save/load round trip")
	cf = ConfigFile.new()
	cf.load(path)
	check(cf.get_value("ui", "keep_me", 0) == 7, "saving keeps other sections")
	cf.set_value(F.FILTER_SECTION, "textures", ["bogus", "seedy"])
	cf.set_value(F.FILTER_SECTION, "sort", "nope")
	cf.save(path)
	back = F.load_filter(path)
	check(back.textures == ["seedy"] and back.sort == "name", "unknown keys dropped on load")
	# --- picker UI ---
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	var canvas: Node = load("res://scripts/design_canvas.gd").new()
	root.add_child(canvas)
	var p := GlassPicker.new()
	p.settings_path = path
	root.add_child(p)
	p.setup(canvas, lib)
	await process_frame
	check(p.count_label.text == "%d of %d" % [lib.size(), lib.size()], "count shows all: " + p.count_label.text)
	check(p._tex_btns.size() == F.TEXTURES.filter(func(t): return lib.any(func(g): return F.textures_of(g).has(t))).size() and p._opa_btns.size() == 3, "one icon toggle per texture and opacity")
	check(p._tex_btns.values().all(func(b: Button) -> bool: return b.icon != null and b.tooltip_text != ""), "texture toggles have icons and tooltips")
	check(p.clear_btn.disabled, "clear disabled with no filters")
	(p._tex_btns["streaky"] as Button).button_pressed = true
	check(p.visible_ids().size() == 4 and p.count_label.text == "4 of %d" % lib.size(), "streaky toggle narrows tiles: " + p.count_label.text)
	(p._opa_btns["semi"] as Button).button_pressed = true
	check(p.visible_ids().size() == 3, "plus semi -> 3")
	check(not p.clear_btn.disabled, "clear enabled")
	p.set_filter("colors", "blue", true)
	check(p.visible_ids().size() == 1 and p.color_btn.button_pressed, "plus blue -> 1 (Cloudy Sky), palette lit")
	check((p._col_btns["blue"] as Button).button_pressed, "blue family toggle shows pressed")
	p.set_filter("colors", "neutral", true)
	check(p.visible_ids().size() == 2, "blue OR neutral -> 2")
	p.set_sort("price")
	var vis := p.visible_ids()
	check(float(canvas.glass_info(vis[0]).price_from_usd) <= float(canvas.glass_info(vis[1]).price_from_usd), "visible tiles in price order")
	check(p.grid.get_child(0) == p._tiles[p._order[0]], "grid children reordered")
	var saved := F.load_filter(path)
	check(saved.textures == ["streaky"] and saved.opacity == ["semi"] and saved.colors == ["blue", "neutral"] and saved.sort == "price", "picker persists state")
	p.search.text = "cloudy"
	p.search.text_changed.emit("cloudy")
	check(p.visible_ids().size() == 1, "search ANDs with filters")
	p.search.text = ""
	p.search.text_changed.emit("")
	p.clear_filters()
	check(p.visible_ids().size() == lib.size() and not p._tex_btns["streaky"].button_pressed and not p.color_btn.button_pressed, "clear filters resets toggles")
	check(p.fstate.sort == "price", "clear keeps the sort")
	p.set_filter("textures", "ripple", true)
	var p2 := GlassPicker.new()
	p2.settings_path = path
	root.add_child(p2)
	p2.setup(canvas, lib)
	check(p2.visible_ids().size() == 1 and p2._tex_btns["ripple"].button_pressed and p2.sort_opt.selected == F.SORTS.find("price"), "new picker restores saved filters")
	# brand selector still works with filters
	p2.clear_filters()
	var mi := -1
	for i in p2._filters.size():
		if p2._filters[i] == "maker:Kokomo":
			mi = i
	p2.filter.select(mi)
	p2._apply_filter()
	check(p2.visible_ids().size() == 2, "brand selector still filters")
	p2.set_filter("textures", "ripple", true)
	check(p2.visible_ids().size() == 1, "brand AND texture")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	print("FAILED: %d" % failures if failures else "All tests passed.")
	quit(1 if failures else 0)
