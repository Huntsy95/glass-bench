extends SceneTree
## Glass step selection: Esc puts the glass down, clicking a piece picks it (and its glass) up,
## hovering a list tile previews on the picked piece, clicking the tile assigns it.

var fails := 0


func check(cond: bool, msg: String) -> void:
	if not cond:
		fails += 1
		print("FAIL: ", msg)


func _init() -> void:
	var m = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(m)
	for i in 5:
		await process_frame
	root.size = Vector2i(1440, 900)
	for i in 3:
		await process_frame
	if is_instance_valid(m.title_screen):
		m.title_screen.queue_free()
	var c = m.canvas
	c.project.width_in = 8.0
	c.project.height_in = 8.0
	c.project.shapes.append({"type": "line", "a": Vector2(4, 0), "b": Vector2(4, 8)})
	c.refresh_pieces()
	m.show_step(1)
	await process_frame
	check(c.tool == "glass", "Glass step opens with the glass tool")
	var left := Vector2(2, 4)
	var right := Vector2(6, 4)
	var ids: Array = c.glass_library.map(func(g): return str(g.id))
	m.picker.select_glass(ids[0])
	c.click_at(left)
	check(str(c.glass_at(left).get("glass_id", "")) == ids[0], "click assigns the glass")
	var esc := InputEventKey.new()
	esc.keycode = KEY_ESCAPE
	esc.pressed = true
	m._unhandled_key_input(esc)
	check(c.current_glass == "" and c.glass_target == -1, "Esc puts the glass down")
	c.click_at(right)
	check(c.glass_target >= 0 and c.current_glass == "", "clicking a bare piece picks the piece only")
	check(str(c.glass_at(right).get("glass_id", "")) == "", "picking does not assign")
	m._unhandled_key_input(esc)
	c.click_at(left)
	check(c.current_glass == ids[0], "clicking a glazed piece picks its glass back up")
	var tgt: int = c.glass_target
	m.picker.set_list_hover(ids[1])
	check(c.glass_preview_piece() == tgt and c.preview_glass_id() == ids[1], "hovering a tile previews on the picked piece")
	check(m.picker.current_label.text.begins_with("Preview"), "label shows the preview")
	m.picker.set_list_hover("")
	m.picker.select_glass(ids[1])
	check(str(c.glass_at(left).get("glass_id", "")) == ids[1], "clicking a tile puts it on the picked piece")
	if fails == 0:
		print("All tests passed.")
	quit()
