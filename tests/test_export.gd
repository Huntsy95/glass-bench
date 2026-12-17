extends SceneTree
## Headless export checks. Run with:
##   godot --headless --path . --script res://tests/test_export.gd

const PE := preload("res://scripts/export/pattern_export.gd")
const Pieces := preload("res://scripts/pieces.gd")
var failures := 0


func _init() -> void:
	var p := _project(8.0, 8.0)
	var pieces := Pieces.find_pieces(p.cut_shapes(), Rect2(0, 0, p.width_in, p.height_in))
	check(pieces.size() >= 4, "sample has pieces (%d)" % pieces.size())

	var svg := PE.to_svg(p, pieces, {"calibration": false, "title": false, "date": "2026-01-01"})
	check(svg.contains('width="8in"') and svg.contains('height="8in"'), "svg is 8in x 8in")
	check(svg.count('class="num"') == pieces.size(), "one number <text> per piece")
	check(svg.count("<text") == pieces.size(), "no other text when extras off")
	check(svg.contains("stroke-dasharray"), "dashed layer emits dasharray")
	var full := PE.to_svg(p, pieces, {"date": "2026-01-01", "labels": true, "glass_names": {0: "Blue & <opal>"}})
	check(full.contains("1 in") and full.contains("2026-01-01") and full.contains("Blue &amp; &lt;opal&gt;"), "calibration, title block, escaped glass label")
	var f := FileAccess.open("/tmp/sample.svg", FileAccess.WRITE)
	f.store_string(full)
	f.close()

	var order: Array = PE.piece_info(pieces).number
	var seen := {}
	for n in order:
		seen[n] = true
	check(seen.size() == pieces.size() and seen.has(1) and seen.has(pieces.size()), "numbers are 1..N unique")

	check(PE.tiles(8, 8, "letter").size() == 1, "8x8 letter = 1 page")
	var tl := PE.tiles(16, 20, "letter")
	var tg := PE.tiles(16, 20, "ledger")
	check(tl.size() > 1, "16x20 letter needs several pages (%d)" % tl.size())
	check(tg.size() < tl.size(), "ledger fewer pages than letter (%d < %d)" % [tg.size(), tl.size()])
	var overlap_ok := true
	var covered := Rect2(tl[0])
	for i in range(1, tl.size()):
		covered = covered.merge(tl[i])
		for j in i:
			if tl[i].intersects(tl[j]) and tl[i].intersection(tl[j]).size.x < 0.5 - 1e-6 and tl[i].intersection(tl[j]).size.y < 0.5 - 1e-6:
				overlap_ok = false
	check(overlap_ok and covered.is_equal_approx(Rect2(0, 0, 16, 20)), "tiles overlap and cover panel")
	check(PE.tiles(20, 8, "letter")[0].size.x > 9.9, "wide panel picks landscape")

	var big := _project(16.0, 20.0)
	var bp := Pieces.find_pieces(big.cut_shapes(), Rect2(0, 0, 16, 20))
	var pages := PE.to_svg_pages(big, bp, "letter", {"date": "d"})
	check(pages.size() == tl.size(), "svg page count matches tiles")
	check(pages[0].contains("A1") and pages[1].contains("A2"), "page labels")
	# Calibration square: on exactly one page, on the first page with room, never over the design.
	var cal_pages := 0
	for pg in pages:
		cal_pages += 1 if pg.contains('class="cal"') else 0
	check(cal_pages == 1, "calibration square printed once (%d)" % cal_pages)
	check(pages[0].contains('width="8.5in"') or pages[0].contains('width="11in"'), "page sized to paper")

	for case in [[p, pieces, "letter"], [big, bp, "letter"], [big, bp, "ledger"]]:
		_check_pdf(case[0], case[1], case[2])
	var pdf := PE.to_pdf(big, bp, "letter", {"date": "2026-01-01"})
	var pf := FileAccess.open("/tmp/sample.pdf", FileAccess.WRITE)
	pf.store_buffer(pdf)
	pf.close()
	var ld := PE.to_pdf(p, pieces, "ledger", {})
	check(ld.get_string_from_ascii().contains("/MediaBox [0 0 792 1224]") or ld.get_string_from_ascii().contains("/MediaBox [0 0 1224 792]"), "ledger media box")

	print("FAILED: %d" % failures if failures else "All tests passed.")
	quit(1 if failures else 0)


func _check_pdf(proj, pcs: Array, paper: String) -> void:
	var tag := "pdf %s %sx%s: " % [paper, proj.width_in, proj.height_in]
	var buf := PE.to_pdf(proj, pcs, paper, {})
	var s := buf.get_string_from_ascii()
	check(s.begins_with("%PDF-1.4"), tag + "header")
	check(s.rstrip("\n").ends_with("%%EOF"), tag + "ends with %%EOF")
	# Tiles, plus a "Print check" page only when no page has room for the calibration square.
	var n_tiles := PE.page_count(proj, pcs, paper, {})
	var t_only := PE.tiles(proj.width_in, proj.height_in, paper).size()
	check(n_tiles == t_only or n_tiles == t_only + 1, tag + "pages = tiles (+ print check page) (%d, %d tiles)" % [n_tiles, t_only])
	check(s.count("/Type /Page ") == n_tiles, tag + "page count == page_count (%d)" % n_tiles)
	check(s.contains("/Count %d" % n_tiles), tag + "/Count")
	var sx := s.rfind("startxref\n")
	var xpos := int(s.substr(sx + 10).split("\n")[0])
	check(s.substr(xpos, 4) == "xref", tag + "startxref points at xref")
	var lines := s.substr(xpos).split("\n")
	var count := int(lines[1].split(" ")[1])
	var ok := true
	for i in range(1, count):
		var e: String = lines[2 + i]
		var off := int(e.substr(0, 10))
		ok = ok and e.ends_with("n ") and s.substr(off, ("%d 0 obj" % i).length()) == "%d 0 obj" % i
	check(ok and count - 1 == 3 + n_tiles * 2, tag + "xref offsets hit 'N 0 obj' (%d objects)" % (count - 1))
	check(s.count("endstream") == n_tiles and s.count(" Tj") >= pcs.size(), tag + "streams and text")


func _project(w: float, h: float) -> ProjectData:
	var p := ProjectData.new()
	p.width_in = w
	p.height_in = h
	p.name = "Test panel"
	p.shapes.append({"type": "line", "a": Vector2(w / 2, 0), "b": Vector2(w / 2, h)})
	p.shapes.append({"type": "line", "a": Vector2(0, h / 2), "b": Vector2(w, h / 2)})
	p.shapes.append({"type": "circle", "center": Vector2(w / 4, h / 4), "radius": minf(w, h) / 8})
	p.shapes.append({"type": "box", "a": Vector2(0, 0), "b": Vector2(w, h)})
	var ref := {"type": "line", "a": Vector2(0, 0), "b": Vector2(w, h), "layer": 2}
	p.shapes.append(ref)
	var arc := Geo.arc_from_three_points(Vector2(w * 0.55, h * 0.6), Vector2(w * 0.95, h * 0.6), Vector2(w * 0.75, h * 0.9))
	if not arc.is_empty():
		p.shapes.append(arc)
	return p


func check(cond: bool, label: String) -> void:
	if cond:
		print("  ok  ", label)
	else:
		failures += 1
		printerr("  FAIL ", label)
