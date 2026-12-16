extends SceneTree
## Offcut saving tiers (GlassStock keep_offcut, ShopState.store_offcuts, settings UI).
##   godot --headless --path . --script res://tests/test_offcut_tiers.gd

var failures := 0


func check(cond: bool, label: String) -> void:
	if cond:
		print("  ok  ", label)
	else:
		failures += 1
		printerr("  FAIL ", label)


func _item(outline: PackedVector2Array, holes: Array = []) -> Dictionary:
	var it := GlassStock.new_sheet("g1", Vector2(1, 1))
	it.outline = outline
	it.holes = holes
	it.origin = "offcut"
	it.factory_edges = []
	return it


func _rect(w: float, h: float, at := Vector2.ZERO) -> PackedVector2Array:
	var r := GlassStock.rect_poly(Vector2(w, h))
	for i in r.size():
		r[i] += at
	return r


func _init() -> void:
	_test_tiers()
	_test_order()
	_test_cut_and_store()
	_test_saved()
	await _test_settings_ui()
	print("FAILED: %d" % failures if failures else "All tests passed.")
	quit(1 if failures else 0)


func _test_tiers() -> void:
	var sq4 := _item(_rect(4, 4))
	for t in ["little", "more", "most"]:
		check(GlassStock.keep_offcut(sq4, t), "4x4 kept by %s" % t)
	check(not GlassStock.keep_offcut(sq4, "off"), "off keeps nothing")
	var sq3 := _item(_rect(3, 3))
	check(GlassStock.keep_offcut(sq3, "little"), "exact 3x3 counts for Little")
	var sq25 := _item(_rect(2.5, 2.5))
	check(not GlassStock.keep_offcut(sq25, "little") and GlassStock.keep_offcut(sq25, "more"), "2.5x2.5: More yes, Little no")
	var strip := _item(_rect(10, 1))
	check(not GlassStock.keep_offcut(strip, "more") and GlassStock.keep_offcut(strip, "most"), "1x10 strip: Most only")
	var thin := _item(_rect(10, 0.6))
	check(not GlassStock.keep_offcut(thin, "most"), "0.6 in sliver dropped even by Most")
	# L shape, arms 1 in wide over a 5x5 box: area 9 and bbox 5 pass, but no 2x2 square fits.
	var ell := _item(PackedVector2Array([Vector2(0, 0), Vector2(5, 0), Vector2(5, 1), Vector2(1, 1), Vector2(1, 5), Vector2(0, 5)]))
	check(not GlassStock.keep_offcut(ell, "more"), "1-in L shape cannot hold 2x2")
	check(GlassStock.keep_offcut(ell, "most"), "1-in L shape holds 1x1")
	var fat_ell := _item(PackedVector2Array([Vector2(0, 0), Vector2(6, 0), Vector2(6, 2.2), Vector2(2.2, 2.2), Vector2(2.2, 6), Vector2(0, 6)]))
	check(GlassStock.keep_offcut(fat_ell, "more") and not GlassStock.keep_offcut(fat_ell, "little"), "2.2-in L: More yes, Little no")
	var ring := _item(_rect(4, 4), [_rect(2, 2, Vector2(1, 1))])
	check(not GlassStock.keep_offcut(ring, "more") and GlassStock.keep_offcut(ring, "most"), "hole respected (1-in ring)")
	check(GlassStock.keep_offcut(sq25, "little", {"little": 2.5, "more": 2.0, "most": 1.0}), "custom Little size 2.5")
	check(GlassStock.filter_offcuts([sq4, sq25, strip], "more").size() == 2, "filter_offcuts keeps the passing items")


func _test_order() -> void:
	var o := GlassStock.ordered_tier_sizes({"little": 1.0, "more": 2.0, "most": 3.0}, "more")
	check(o.little >= o.more and o.more >= o.most and is_equal_approx(o.more, 2.0), "edited More wins, others follow (%s)" % str(o))
	o = GlassStock.ordered_tier_sizes({"little": 1.0, "more": 2.0, "most": 1.0}, "little")
	check(is_equal_approx(o.little, 1.0) and o.more <= 1.0 and o.most <= o.more, "lowering Little pulls More/Most down")
	o = GlassStock.ordered_tier_sizes({"little": 3.0, "more": 2.0, "most": 4.0}, "most")
	check(is_equal_approx(o.most, 4.0) and o.more >= 4.0 and o.little >= o.more, "raising Most pushes More/Little up")
	o = GlassStock.ordered_tier_sizes({"little": 100.0, "more": -1.0, "most": 0.0})
	check(o.little <= GlassStock.TIER_SIZE_MAX and o.most >= GlassStock.TIER_SIZE_MIN, "sizes clamped")


func _test_cut_and_store() -> void:
	var sheet := GlassStock.new_sheet("g1", Vector2(12, 12))
	var r := GlassStock.cut(sheet, [_rect(10, 10)])
	check(r.remaining.size() >= 1, "cut leaves an L offcut")
	check(GlassStock.filter_offcuts(r.remaining, "more").size() == r.remaining.size(), "2-in L kept by More")
	check(GlassStock.filter_offcuts(r.remaining, "little").is_empty(), "2-in L dropped by Little")
	var keeps := GlassStock.filter_offcuts(r.remaining, "more")
	check(not keeps.is_empty() and keeps[0].outline.size() > 4, "kept offcut keeps its real shape")
	var shop := ShopState.new()
	var kept := shop.store_offcuts(r.remaining, "little")
	check(kept.is_empty() and shop.stock.is_empty(), "store_offcuts honours Little")
	kept = shop.store_offcuts(r.remaining, "most")
	check(kept.size() == r.remaining.size() and shop.stock.size() == kept.size(), "store_offcuts honours Most")


func _test_saved() -> void:
	var path := "user://test_offcut_tiers.cfg"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	var d := GlassStock.saved_offcut_tier(path)
	check(d.tier == "more" and is_equal_approx(d.sizes.little, 3.0) and is_equal_approx(d.sizes.more, 2.0) and is_equal_approx(d.sizes.most, 1.0), "defaults: More, 3/2/1")
	var cf := ConfigFile.new()
	cf.set_value("ui", "offcut_tier", "most")
	cf.set_value("ui", "offcut_little", "4")
	cf.set_value("ui", "offcut_more", "5")
	cf.save(path)
	d = GlassStock.saved_offcut_tier(path)
	check(d.tier == "most" and d.sizes.little >= d.sizes.more, "saved tier read back, order enforced")
	cf.set_value("ui", "offcut_tier", "bogus")
	cf.save(path)
	check(GlassStock.saved_offcut_tier(path).tier == "more", "unknown tier falls back to More")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func _test_settings_ui() -> void:
	var m: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(m)
	for i in 6:
		await process_frame
	var p := SettingsPanel.new()
	p.setup(m)
	await process_frame
	check(p.offcut_tier != null and p.offcut_tier.item_count == 4, "offcut tier dropdown has Off/Little/More/Most")
	check(p.offcut_spins.size() == 3, "three size spin boxes")
	p.offcut_tier.select(1)
	p.offcut_tier.item_selected.emit(1)
	check(GlassStock.saved_offcut_tier().tier == "little", "tier choice persists")
	(p.offcut_spins["more"] as SpinBox).value = 3.5
	var t := GlassStock.saved_offcut_tier()
	check(is_equal_approx(t.sizes.more, 3.5) and t.sizes.little >= 3.5, "More 3.5 pushes Little up (%s)" % str(t.sizes))
	check(is_equal_approx((p.offcut_spins["little"] as SpinBox).value, t.sizes.little), "spin boxes re-synced")
	(p.offcut_spins["little"] as SpinBox).value = 1.0
	t = GlassStock.saved_offcut_tier()
	check(t.sizes.more <= 1.0 and t.sizes.most <= t.sizes.more, "Little 1.0 pulls More/Most down")
	p.reset_settings()
	t = GlassStock.saved_offcut_tier()
	check(t.tier == "more" and is_equal_approx(t.sizes.little, 3.0) and is_equal_approx(t.sizes.more, 2.0) and is_equal_approx(t.sizes.most, 1.0), "reset restores More and 3/2/1")
	check(p.offcut_tier.selected == 2 and is_equal_approx((p.offcut_spins["little"] as SpinBox).value, 3.0), "UI shows defaults after reset")
	m.queue_free()
	await process_frame
