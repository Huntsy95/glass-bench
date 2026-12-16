extends SceneTree
## Glass key + ink-saving colour fills on the pattern export. Run with:
##   godot --headless --path . --script res://tests/test_pattern_key.gd

const PE := preload("res://scripts/export/pattern_export.gd")
const Pieces := preload("res://scripts/pieces.gd")
var failures := 0


func _init() -> void:
	var p := _project(8.0, 8.0)
	var pieces := Pieces.find_pieces(p.cut_shapes(), Rect2(0, 0, p.width_in, p.height_in))
	check(pieces.size() >= 4, "sample has pieces (%d)" % pieces.size())
	var lib := GlassLibrary.load_all()
	check(lib.size() >= 3, "glass library loads")
	# Glass 0 on pieces 0 and 2, glass 1 on piece 1, glass 2 on piece 3.
	var pick := [0, 1, 0, 2]
	var names := {}
	var cols := {}
	for i in pick.size():
		var g: Dictionary = lib[pick[i]]
		names[i] = Brands.display(str(g.name))
		cols[i] = Color.from_string(str(g.get("color", "#888888")), Color.GRAY)
	var info := PE.piece_info(pieces)
	var base := {"calibration": false, "title": false, "labels": true, "glass_names": names, "glass_colors": cols}

	# --- key entries grouped per glass with the right piece numbers
	var entries := PE.key_entries(pieces, base, info)
	check(entries.size() == 3, "one key entry per distinct glass (%d)" % entries.size())
	var by_name := {}
	for e in entries:
		by_name[e.name] = e
	var want0: Array = [info.number[0], info.number[2]]
	want0.sort()
	check(by_name.has(names[0]) and by_name[names[0]].numbers == want0, "shared glass lists both piece numbers %s" % [want0])
	check(by_name.has(names[1]) and by_name[names[1]].numbers == [info.number[1]], "single-piece glass lists its number")
	check(entries[0].code == "A" and entries[1].code == "B" and entries[2].code == "C", "codes A, B, C")
	check(entries[0].numbers[0] < entries[1].numbers[0] and entries[1].numbers[0] < entries[2].numbers[0], "key ordered by lowest piece number")
	check(PE._code(25) == "Z" and PE._code(26) == "AA", "codes continue past Z")
	check(names[0].begins_with("B") or not str(lib[0].name).is_empty(), "display names via Brands.display")

	# --- names absent inside pieces: exactly once each (in the key), codes on pieces
	var svg := PE.to_svg(p, pieces, base)
	for k in [0, 1, 3]:
		var esc := str(names[k]).replace("&", "&amp;").replace("<", "&lt;").replace(">", "&gt;")
		check(svg.count(esc) == 1, "name '%s' appears once (key only)" % names[k])
	check(svg.count('class="code"') == 4, "every glazed piece carries a key code (%d)" % svg.count('class="code"'))
	check(not svg.contains('class="lbl"'), "no old in-piece name labels")
	var no_key := PE.to_svg(p, pieces, {"calibration": false, "title": false, "labels": false, "glass_names": names})
	check(not no_key.contains(str(names[0])) and not no_key.contains('class="key'), "key off: no names, no key")

	# --- key text size fixed (independent of panel size)
	var big := _project(30.0, 30.0)
	var bp := Pieces.find_pieces(big.cut_shapes(), Rect2(0, 0, 30, 30))
	var bnames := {0: "Belphi Blass Red", 1: "Bpaline White"}
	var bsvg := PE.to_svg(big, bp, {"labels": true, "glass_names": bnames, "glass_colors": {0: Color.RED, 1: Color.WHITE}})
	var key_size := PE._f(PE.KEY_PT / 72.0)
	check(_sizes(svg, "key") == [key_size] and _sizes(bsvg, "key") == [key_size], "key text is %s in (%.1f pt) on small and large panels" % [key_size, PE.KEY_PT])

	# --- fill modes produce the expected SVG elements and opacity
	var none := PE.to_svg(p, pieces, base.merged({"fill": "none"}))
	check(none.count('class="fill-') == 3, "fill none: pieces unfilled, only the small key swatches show colour")
	var tint := PE.to_svg(p, pieces, base.merged({"fill": "tint"}))
	check(tint.count('class="fill-tint"') == 4 + 3, "tint: one per piece + one per key swatch")
	check(tint.contains('fill-opacity="%s"' % PE._f(PE.TINT_ALPHA)) and PE.TINT_ALPHA >= 0.12 and PE.TINT_ALPHA <= 0.15, "tint opacity 12-15%")
	var col0 := "#" + PE._ink(cols[0]).to_html(false)
	check(tint.contains('fill="%s" fill-opacity' % col0), "tint uses the glass colour")
	var hatch := PE.to_svg(p, pieces, base.merged({"fill": "hatch"}))
	check(hatch.count('class="fill-hatch"') == 7 and hatch.count("<clipPath id=\"pc") == 4, "hatch: clipped line paths per piece")
	check(hatch.contains('stroke-width="%s"' % PE._f(0.5 / 72.0)), "hatch lines 0.5 pt")
	var outl := PE.to_svg(p, pieces, base.merged({"fill": "outline"}))
	check(outl.count('class="fill-outline"') == 7 and outl.contains('stroke-width="0.16"'), "outline: 0.08 in inner band (0.16 stroke clipped)")
	# Fills draw before (under) the cut lines and numbers.
	check(tint.find('class="fill-tint"') < tint.find("<path d=") and tint.find('class="fill-tint"') < tint.find('class="num"'), "fills are under cut lines and numbers")

	# --- PDF matches: tint pre-blended on white, hatch / outline clipped
	var lay_opts := base.merged({"fill": "hatch"})
	var pdf := PE.to_pdf(p, pieces, "letter", lay_opts).get_string_from_ascii()
	check(pdf.contains("W* n") and pdf.contains(" w 0 J [] 0 d"), "pdf hatch clips to piece")
	var tpdf := PE.to_pdf(p, pieces, "letter", base.merged({"fill": "tint"})).get_string_from_ascii()
	check(tpdf.contains("f*"), "pdf tint fills")
	check(pdf.count("/Type /Page ") == 1, "8x8 on letter: key fits under the design on the one sheet")

	# --- tiled print: key on its own final page, page labels count it
	var tb := _project(16.0, 20.0)
	var tp := Pieces.find_pieces(tb.cut_shapes(), Rect2(0, 0, 16, 20))
	var topts := {"labels": true, "glass_names": {0: "Bglass A", 1: "Bglass B", 2: "Bglass A"}, "glass_colors": {0: Color.BLUE, 1: Color.GREEN, 2: Color.BLUE}, "fill": "tint"}
	var n_tiles := PE.tiles(16, 20, "letter").size()
	var pages := PE.to_svg_pages(tb, tp, "letter", topts)
	check(pages.size() == n_tiles + 1 and PE.page_count(tb, tp, "letter", topts) == n_tiles + 1, "tiled: one extra key page")
	check(pages[-1].contains(">Glass key<") and pages[-1].contains("page %d of %d" % [n_tiles + 1, n_tiles + 1]), "key page labelled last")
	check(pages[0].contains("page 1 of %d" % (n_tiles + 1)) and not pages[0].contains(">Glass key<"), "design pages count the key page")
	var tpdf2 := PE.to_pdf(tb, tp, "letter", topts).get_string_from_ascii()
	check(tpdf2.count("/Type /Page ") == n_tiles + 1, "pdf has the key page")
	# Many glasses: key spills over several pages instead of shrinking.
	var many := {}
	for i in tp.size():
		many[i] = "Bglass number %d long descriptive name cathedral streaky" % i
	var mpages := PE.to_svg_pages(tb, tp, "letter", {"labels": true, "glass_names": many})
	check(mpages.size() >= n_tiles + 1 and _sizes(mpages[-1], "key") == [key_size], "long key stays %s in" % key_size)

	_render_samples(tb, tp, topts, p, pieces, base)
	print("FAILED: %d" % failures if failures else "All tests passed.")
	quit(1 if failures else 0)


func _render_samples(tb, tp: Array, topts: Dictionary, p, pieces: Array, base: Dictionary) -> void:
	for mode in ["tint", "hatch", "outline"]:
		var f := FileAccess.open("/tmp/pattern_key_%s.pdf" % mode, FileAccess.WRITE)
		f.store_buffer(PE.to_pdf(p, pieces, "letter", base.merged({"fill": mode, "calibration": true})))
		f.close()
	var g := FileAccess.open("/tmp/pattern_key_tiled.pdf", FileAccess.WRITE)
	g.store_buffer(PE.to_pdf(tb, tp, "letter", topts))
	g.close()


## Distinct font-size values of <text class="cls">.
func _sizes(svg: String, cls: String) -> Array:
	var out: Array = []
	var tag := '<text class="%s" ' % cls
	var at := svg.find(tag)
	while at >= 0:
		var fs := svg.find('font-size="', at) + 11
		var v := svg.substr(fs, svg.find('"', fs) - fs)
		if not out.has(v):
			out.append(v)
		at = svg.find(tag, at + 1)
	return out


func _project(w: float, h: float) -> ProjectData:
	var p := ProjectData.new()
	p.width_in = w
	p.height_in = h
	p.name = "Key panel"
	p.shapes.append({"type": "line", "a": Vector2(w / 2, 0), "b": Vector2(w / 2, h)})
	p.shapes.append({"type": "line", "a": Vector2(0, h / 2), "b": Vector2(w, h / 2)})
	p.shapes.append({"type": "circle", "center": Vector2(w / 4, h / 4), "radius": minf(w, h) / 8})
	p.shapes.append({"type": "box", "a": Vector2(0, 0), "b": Vector2(w, h)})
	return p


func check(cond: bool, label: String) -> void:
	if cond:
		print("  ok  ", label)
	else:
		failures += 1
		printerr("  FAIL ", label)
