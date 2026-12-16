extends SceneTree
## godot --headless --path . --script res://tests/test_brands.gd

var failures := 0


func check(cond: bool, label: String) -> void:
	if cond:
		print("  ok  ", label)
	else:
		failures += 1
		printerr("  FAIL ", label)


func _walk(n: Node, out: Array) -> void:
	for p in ["text", "tooltip_text"]:
		if p in n and String(n.get(p)) != "":
			out.append(String(n.get(p)))
	for c in n.get_children():
		_walk(c, out)


func _init() -> void:
	check(Brands.display("Delphi Glass") == "Belphi Blass", "Delphi Glass")
	check(Brands.display("Walmart") == "Balmart", "Walmart")
	check(Brands.display("Starbucks") == "Barbucks", "Starbucks")
	check(Brands.display("Kokomo") == "Bokomo", "Kokomo")
	check(Brands.display("Wissmach") == "Bissmach", "Wissmach")
	check(Brands.display("Oceanside White Opal") == "Boceanside White Opal", "vowel prefix, other words kept")
	check(Brands.display("Spectrum") == "Bectrum", "override beats rule")
	check(Brands.display("Bullseye") == "Pullseye", "B-word override")
	check(Brands.display("Clear Glass wall") == "Clear Glass wall", "non-brand untouched")
	check(Brands.display("") == "", "empty")
	var main: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	for i in 5:
		await process_frame
	var strs: Array = []
	_walk(main.glass_picker if "glass_picker" in main else main, strs)
	check(strs.size() > 20, "collected picker strings (%d)" % strs.size())
	var bad := ""
	for s in strs:
		for b in ["Delphi", "Oceanside", "Kokomo", "Wissmach", "Spectrum", "Youghiogheny", "Bullseye"]:
			var re := RegEx.new()
			re.compile("(?i)(?<![A-Za-z])" + b)
			if re.search(s) != null:
				bad = s
	check(bad == "", "no real brand in picker UI: %s" % bad)
	print("FAILED: %d" % failures if failures else "All tests passed.")
	quit(1 if failures else 0)
