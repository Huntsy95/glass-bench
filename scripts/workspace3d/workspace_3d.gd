class_name Workspace3D
extends Control
## 3D bench: the design as it sits on the work table. A Homasote board (or a green
## self-healing cutting mat) with the printed pattern pinned on it and each piece's
## assigned glass lying cut on its spot. Cel shaded (toon bands + inverted-hull ink
## outlines), optional low-res "pixel" render. 1 unit = 1 inch; Y is up, the design's
## x runs along +X and its y along +Z, centered on the board.
## Open it with main.toggle_bench3d() (BENCH3D / WORKSPACE, or View > 3D bench). Esc closes.
## Mouse: RMB / MMB drag orbits, Shift+drag pans, wheel zooms; the nav ball snaps views.
## Preview mode (preview = true, set before adding): the embeddable window BenchPreview docks in
## the canvas corner. No overlay UI (set_compact), LMB drags orbit too, hotkeys only while the
## mouse is over it, Esc does not close it, and the SubViewport renders on demand: a design
## change or camera move renders a few frames, then the last frame stays (no idle cost).
## Lighting: warm key light with soft shadow edges, a shader-side cool fill and a soft rim
## (RIM_DIR) so glass edges catch light, and each glass piece throws a pale colored "caustic"
## onto the paper (caustics_root).

signal closed
signal escape_pressed  ## preview mode: Esc while hovered (BenchPreview shrinks a popped view)

const PatternExport := preload("res://scripts/export/pattern_export.gd")

const INK := Color("#0e1117")
const DIR := "res://scripts/workspace3d/"
const GLASS_T := 0.125  ## glass thickness (in)
const GLASS_Y := 0.02  ## glass bottom, just above the paper
const GAP := 0.03  ## glass inset from the pattern line on each side (in)
const RIM := 0.045  ## ink rim width on the glass top (in)
const PAPER_MARGIN := 1.0
const PIN_COLORS := [Color("#e5484d"), Color("#f2b84b"), Color("#3e63dd"), Color("#30a46c")]
const AXIS_COLORS := [Color("#e5484d"), Color("#30a46c"), Color("#3e63dd")]
const SURFACES := ["homasote", "mat"]
const RIM_DIR := Vector3(-0.45, 0.35, -0.82)  ## toward the soft rim light (shader-side)
const CAUSTIC_LIFT := 0.6  ## fake light path height (in) for the caustic offset; real glass is 0.15
const RENDER_FRAMES := 3  ## preview: frames rendered after each change

var preview := false
var compact := false  ## overlay UI hidden (small preview)
var render_requests := 0  ## preview: how many on-demand renders were asked for (tests)
var _render_left := 0
var canvas: Node
var panel_w := 8.0
var panel_h := 8.0
var project_name := ""
var pieces_data: Array = []  ## {poly: PackedVector2Array, number: String, at: Vector2, glass: Dictionary (info, {} = none), grain}
var surface := "homasote"
var pixel := false
var axes_on := false
var board_size := Vector2(36, 24)

# camera orbit state
var yaw := deg_to_rad(-18.0)
var pitch := deg_to_rad(-52.0)
var dist := 30.0
var target := Vector3.ZERO

var view_box: SubViewportContainer
var vp: SubViewport
var world: Node3D
var camera: Camera3D
var key_light: DirectionalLight3D
var board: MeshInstance3D
var paper: MeshInstance3D
var pins_root: Node3D
var glass_root: Node3D
var caustics_root: Node3D
var axes_root: Node3D
var pattern_vp: SubViewport
var pattern_art: BenchPatternArt
var nav_ball: BenchNavBall
var homasote_material: ShaderMaterial
var mat_material: ShaderMaterial
var pill: PanelContainer
var surface_button: Button
var pixel_button: Button
var axes_button: Button
var title_label: Label
var title_panel: PanelContainer
var hint_label: Label
var _drag := 0  ## 0 none, 1 orbit, 2 pan
var _built := false


## Reads the design (pieces, numbers, glass) from a DesignCanvas. Call before or after adding.
func setup(c: Node) -> void:
	if canvas and canvas != c:
		for sig in ["shapes_changed", "glass_changed", "project_resized", "layers_changed"]:
			if canvas.has_signal(sig) and canvas.is_connected(sig, _queue_refresh):
				canvas.disconnect(sig, _queue_refresh)
	canvas = c
	if canvas:
		for sig in ["shapes_changed", "glass_changed", "project_resized", "layers_changed"]:
			if canvas.has_signal(sig) and not canvas.is_connected(sig, _queue_refresh):
				canvas.connect(sig, _queue_refresh)
	_collect()
	if _built:
		_rebuild_design()


var _refresh_queued := false

## Design edits while the bench is open (command line, undo) rebuild the scene once per frame.
func _queue_refresh() -> void:
	if _refresh_queued or not _built:
		return
	_refresh_queued = true
	_do_refresh.call_deferred()


func _do_refresh() -> void:
	_refresh_queued = false
	if not is_inside_tree():
		return
	_collect()
	_rebuild_design()


func _ready() -> void:
	if not preview:
		set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	focus_mode = Control.FOCUS_CLICK if preview else Control.FOCUS_ALL
	clip_contents = true
	if canvas and "show_axes" in canvas and not preview:
		axes_on = bool(canvas.show_axes)
	_build_view()
	_build_world()
	_build_ui()
	_built = true
	_rebuild_design()
	fit_view()
	if preview:
		set_compact(true)
		vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
		request_render()
		resized.connect(request_render)
	else:
		grab_focus()


## Preview: render the next few frames, then hold the last one.
func request_render() -> void:
	if not preview or vp == null:
		return
	render_requests += 1
	_render_left = RENDER_FRAMES
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS


func is_rendering() -> bool:
	return vp != null and vp.render_target_update_mode == SubViewport.UPDATE_ALWAYS


func _process(_dt: float) -> void:
	if not preview or _render_left <= 0:
		return
	if _drag != 0:
		return  # keep rendering while the camera is being dragged
	_render_left -= 1
	if _render_left <= 0:
		vp.render_target_update_mode = SubViewport.UPDATE_DISABLED


## Hide (or show) the overlay chrome: title, button row, hint, nav ball.
func set_compact(on: bool) -> void:
	compact = on
	for n in [title_panel, pill, hint_label]:
		if n:
			(n as Control).visible = not on
	if nav_ball:
		nav_ball.visible = not on
	request_render()


func _collect() -> void:
	pieces_data = []
	if canvas == null:
		return
	var proj = canvas.project
	panel_w = float(proj.width_in)
	panel_h = float(proj.height_in)
	project_name = str(proj.name)
	var pieces: Array = canvas.pieces
	var res := GlassAssign.resolve(pieces, proj.glass_assignments)
	var info: Dictionary = PatternExport.piece_info(pieces) if not pieces.is_empty() else {"number": [], "points": []}
	for i in pieces.size():
		var a: Dictionary = res.get(i, {})
		var g: Dictionary = canvas.glass_info(str(a.get("glass_id", ""))) if not a.is_empty() else {}
		pieces_data.append({"poly": pieces[i].poly, "number": str(info.number[i]), "at": info.points[i],
			"glass": g, "grain": float(a.get("grain_deg", 0.0))})


## Design inches -> world position on the paper (y = height above the board top).
func to_world(p: Vector2, y := 0.0) -> Vector3:
	return Vector3(p.x - panel_w * 0.5, y, p.y - panel_h * 0.5)


# ---------- build ----------

func _build_view() -> void:
	view_box = SubViewportContainer.new()
	view_box.name = "View3D"
	view_box.stretch = true
	view_box.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	view_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(view_box)
	view_box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	vp = SubViewport.new()
	vp.own_world_3d = true
	vp.msaa_3d = Viewport.MSAA_2X if preview else Viewport.MSAA_4X
	vp.handle_input_locally = false
	view_box.add_child(vp)
	pattern_vp = SubViewport.new()
	pattern_vp.name = "PatternViewport"
	pattern_vp.disable_3d = true
	pattern_vp.transparent_bg = false
	pattern_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(pattern_vp)
	pattern_art = BenchPatternArt.new()
	pattern_vp.add_child(pattern_art)


func _shader(file: String) -> Shader:
	return load(DIR + file) as Shader


func _mat(file: String, params: Dictionary = {}) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = _shader(file)
	for k in params:
		m.set_shader_parameter(k, params[k])
	return m


func toon(col: Color, shade := 0.55, spec := 0.0) -> ShaderMaterial:
	return _mat("toon.gdshader", {"albedo": col, "shade": shade, "spec": spec})


func outline(grow := 0.0) -> ShaderMaterial:
	return _mat("outline.gdshader", {"ink": INK, "grow": grow})


func _mesh(m: Mesh, mat: Material, pos: Vector3, parent: Node3D) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = m
	mi.material_override = mat
	mi.position = pos
	parent.add_child(mi)
	return mi


func _box(sz: Vector3) -> BoxMesh:
	var b := BoxMesh.new()
	b.size = sz
	return b


## A box and its ink hull (a slightly larger box drawn inside out).
func _inked_box(sz: Vector3, mat: Material, pos: Vector3, parent: Node3D, w := 0.06) -> MeshInstance3D:
	var mi := _mesh(_box(sz), mat, pos, parent)
	var hull := _mesh(_box(sz + Vector3.ONE * w * 2.0), outline(), pos, parent)
	hull.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


func _build_world() -> void:
	world = Node3D.new()
	world.name = "Bench"
	vp.add_child(world)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("#2b3140")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("#c9d3e6")
	env.ambient_light_energy = 0.34
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	var we := WorldEnvironment.new()
	we.environment = env
	world.add_child(we)
	key_light = DirectionalLight3D.new()
	key_light.name = "KeyLight"
	key_light.light_color = Color("#ffe6c2")  # warm late-afternoon key
	key_light.light_energy = 0.8
	key_light.shadow_enabled = true
	key_light.shadow_blur = 2.2  # softer shadow edges
	key_light.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	key_light.directional_shadow_max_distance = 140.0
	key_light.shadow_bias = 0.04
	key_light.shadow_normal_bias = 1.0
	key_light.rotation = Vector3(deg_to_rad(-55.0), deg_to_rad(-150.0), 0.0)
	world.add_child(key_light)
	# Soft fill = cool ambient plus a shader-side fill term (toon/surface shaders).
	# one) drops the key light's shadow on the Compatibility renderer with custom light().
	camera = Camera3D.new()
	camera.fov = 38.0
	camera.near = 0.05
	camera.far = 600.0
	camera.current = true
	world.add_child(camera)
	homasote_material = _mat("surface.gdshader", {"mode": 0, "base_color": Color("#9a9384"),
		"fiber_color": Color("#857e6f"), "fleck_color": Color("#aaa393")})
	mat_material = _mat("surface.gdshader", {"mode": 1, "base_color": Color("#2f7a5a"),
		"line_color": Color("#cfe9cf")})
	pins_root = Node3D.new()
	pins_root.name = "Pins"
	world.add_child(pins_root)
	glass_root = Node3D.new()
	glass_root.name = "Glass"
	world.add_child(glass_root)
	caustics_root = Node3D.new()
	caustics_root.name = "Caustics"
	world.add_child(caustics_root)
	axes_root = Node3D.new()
	axes_root.name = "Axes"
	world.add_child(axes_root)


var _static: Array[Node] = []  ## board, table, paper nodes (rebuilt with the design size)


func _rebuild_design() -> void:
	for n in _static:
		n.queue_free()
	_static.clear()
	for root in [pins_root, glass_root, caustics_root, axes_root]:
		for ch in root.get_children():
			root.remove_child(ch)
			ch.queue_free()
	board_size = Vector2(maxf(36.0, ceilf(panel_w + 12.0)), maxf(24.0, ceilf(panel_h + 10.0)))
	var before := world.get_child_count()
	# table and board (board top at y = 0)
	_inked_box(Vector3(board_size.x * 2.6, 1.5, board_size.y * 2.2), toon(Color("#6e4a32"), 0.6), Vector3(0, -1.25, 0), world, 0.08)
	board = _inked_box(Vector3(board_size.x, 0.5, board_size.y), homasote_material, Vector3(0, -0.25, 0), world, 0.07)
	board.name = "Board"
	homasote_material.set_shader_parameter("board_size", board_size)
	mat_material.set_shader_parameter("board_size", board_size)
	# paper with the printed pattern, and an ink edge just under it
	var psz := Vector2(panel_w, panel_h) + Vector2.ONE * PAPER_MARGIN * 2.0
	var edge := PlaneMesh.new()
	edge.size = psz + Vector2.ONE * 0.1
	var e := _mesh(edge, _mat("ink.gdshader", {"ink": INK}), Vector3(0, 0.003, 0), world)
	e.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var pm := PlaneMesh.new()
	pm.size = psz
	_update_pattern_texture()
	paper = _mesh(pm, _mat("paper.gdshader", {"pattern": pattern_vp.get_texture(),
		"panel_origin": Vector2(-panel_w * 0.5, -panel_h * 0.5), "panel_size": Vector2(panel_w, panel_h)}), Vector3(0, 0.006, 0), world)
	paper.name = "Paper"
	for i in range(before, world.get_child_count()):
		_static.append(world.get_child(i))
	# pins at the paper corners
	var hx := psz.x * 0.5 - 0.45
	var hz := psz.y * 0.5 - 0.45
	var corners := [Vector3(-hx, 0, -hz), Vector3(hx, 0, -hz), Vector3(hx, 0, hz), Vector3(-hx, 0, hz)]
	for i in corners.size():
		_add_pin(corners[i], PIN_COLORS[i % PIN_COLORS.size()])
	# glass
	for pd in pieces_data:
		if not (pd.glass as Dictionary).is_empty():
			glass_root.add_child(_glass_piece(pd))
			var cm := _caustic(pd)
			if cm:
				caustics_root.add_child(cm)
	_build_axes()
	set_surface(surface)
	set_axes(axes_on)
	if title_label:
		var n := glass_root.get_child_count()
		title_label.text = "3D bench   %s   %s x %s in   %d pieces, %d with glass" % [
			project_name if project_name != "" else "Untitled", String.num(panel_w, 2), String.num(panel_h, 2), pieces_data.size(), n]
	request_render()


func _update_pattern_texture() -> void:
	var long_side := maxf(panel_w, panel_h)
	var ppi := clampf(2048.0 / maxf(1.0, long_side), 24.0, 160.0)
	pattern_vp.size = Vector2i(maxi(8, ceili(panel_w * ppi)), maxi(8, ceili(panel_h * ppi)))
	pattern_art.ppi = ppi
	pattern_art.panel_size = Vector2(panel_w, panel_h)
	pattern_art.polys = pieces_data.map(func(pd: Dictionary) -> PackedVector2Array: return pd.poly)
	pattern_art.numbers = pieces_data.map(func(pd: Dictionary) -> Dictionary: return {"text": pd.number, "at": pd.at})
	pattern_art.queue_redraw()
	pattern_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	_bake_pattern_mips.call_deferred()


## Copies the rendered pattern into a mipmapped texture so lines don't shimmer zoomed out.
func _bake_pattern_mips() -> void:
	await RenderingServer.frame_post_draw
	if not is_inside_tree() or paper == null:
		return
	var img: Image = pattern_vp.get_texture().get_image()
	if img == null or img.is_empty():
		return
	img.generate_mipmaps()
	var mat := paper.material_override as ShaderMaterial
	if mat:
		mat.set_shader_parameter("pattern", ImageTexture.create_from_image(img))
	request_render()


func _add_pin(at: Vector3, col: Color) -> void:
	var pin := Node3D.new()
	pin.position = at
	pins_root.add_child(pin)
	var stem := CylinderMesh.new()
	stem.top_radius = 0.025
	stem.bottom_radius = 0.025
	stem.height = 0.5
	_mesh(stem, toon(Color("#b8c0c8"), 0.6, 0.8), Vector3(0, 0.05, 0), pin)
	var body := CylinderMesh.new()
	body.top_radius = 0.2
	body.bottom_radius = 0.14
	body.height = 0.3
	var head := SphereMesh.new()
	head.radius = 0.27
	head.height = 0.54
	var mat := toon(col, 0.55, 0.9)
	_mesh(body, mat, Vector3(0, 0.35, 0), pin)
	_mesh(head, mat, Vector3(0, 0.6, 0), pin)
	var bh := CylinderMesh.new()
	bh.top_radius = body.top_radius + 0.035
	bh.bottom_radius = body.bottom_radius + 0.035
	bh.height = body.height + 0.04
	var sh := SphereMesh.new()
	sh.radius = head.radius + 0.035
	sh.height = sh.radius * 2.0
	for m in [_mesh(bh, outline(), Vector3(0, 0.35, 0), pin), _mesh(sh, outline(), Vector3(0, 0.6, 0), pin)]:
		(m as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


## Glass opacity by type: cathedral (clear) lets the pattern show through, opal hides it.
static func glass_alpha(opacity: String) -> float:
	match opacity:
		"clear": return 0.42
		"semi": return 0.68
		_: return 0.9


func _glass_piece(pd: Dictionary) -> MeshInstance3D:
	var g: Dictionary = pd.glass
	var poly: PackedVector2Array = pd.poly
	var inset := Geometry2D.offset_polygon(poly, -GAP)
	if not inset.is_empty():
		var best: PackedVector2Array = inset[0]
		for q in inset:
			if absf(_area(q)) > absf(_area(best)):
				best = q
		poly = best
	var col := Color.from_string(str(g.get("color", "#888888")), Color.GRAY)
	var typ := str(g.get("type", ""))
	var tex := str(g.get("texture", "smooth"))
	var streak := 1.0 if typ in ["streaky", "wispy"] or tex in ["ripple", "flemish", "krinkle", "muffle", "granite", "glue chip", "mottle"] else 0.0
	var op := str(g.get("opacity", "opaque"))
	var grain := deg_to_rad(float(pd.grain))
	var gmat := _mat("glass.gdshader", {"tint": col, "alpha": glass_alpha(op), "streak": streak, "grain": grain, "relief": 1.0 if RELIEF_AMP.has(tex) else 0.0})
	if op == "clear":  # see-through: multiply the paper by the color, then a faint highlight pass
		gmat.set_shader_parameter("alpha", 0.2 if RELIEF_AMP.has(tex) else 0.08)  # textured: let the facets read
		var tint := _mat("glass_tint.gdshader", {"tint": col, "strength": 0.9, "streak": streak, "grain": grain})
		tint.next_pass = gmat
		gmat = tint
	var mi := MeshInstance3D.new()
	mi.name = "Glass_%s" % pd.number
	mi.mesh = extrude_mesh(poly, GLASS_Y, GLASS_Y + GLASS_T, gmat,
		_mat("glass_edge.gdshader", {"ink": INK, "tint": col, "rim_dir": RIM_DIR}), tex, grain)
	# only the opaque ink edges cast: a thin shadow sliver along each piece lifts it off the paper
	mi.set_meta("glass_id", str(g.get("id", "")))
	return mi


## Where the key light's travel direction lands on the paper, per inch of height (design xy).
func light_shift() -> Vector2:
	if key_light == null:
		return Vector2.ZERO
	var d := -key_light.transform.basis.z
	if d.y > -0.05:
		return Vector2.ZERO
	return Vector2(d.x, d.z) / -d.y


## The pale colored light a piece throws onto the paper: its outline shifted along the key
## light and grown a little, with a soft edge (UV.x 0 at the rim). Opal throws less color.
func _caustic(pd: Dictionary) -> MeshInstance3D:
	var g: Dictionary = pd.glass
	var poly: PackedVector2Array = pd.poly
	var off := light_shift() * CAUSTIC_LIFT
	var col := Color.from_string(str(g.get("color", "#888888")), Color.GRAY)
	var strength := {"clear": 0.42, "semi": 0.3}.get(str(g.get("opacity", "opaque")), 0.16) as float
	var outer := Geometry2D.offset_polygon(poly, 0.08)
	if outer.is_empty():
		return null
	var o: PackedVector2Array = outer[0]
	var y := 0.009
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# soft ring: outer outline (UV 0) to the piece outline (UV 1)
	var c := Vector2.ZERO
	for q in poly:
		c += q
	c /= maxf(1.0, poly.size())
	var tris := Geometry2D.triangulate_polygon(poly)
	for k in range(0, tris.size(), 3):
		for j in 3:
			st.set_uv(Vector2(1, 0))
			st.add_vertex(to_world(poly[tris[k + j]] + off, y))
	var n := o.size()
	for i in n:
		var a := o[i]
		var b := o[(i + 1) % n]
		# nearest inner points: project each outer point back toward the piece
		var ai := _closest_on(poly, a)
		var bi := _closest_on(poly, b)
		for pair in [[a, 0.0], [b, 0.0], [bi, 1.0], [a, 0.0], [bi, 1.0], [ai, 1.0]]:
			st.set_uv(Vector2(pair[1], 0))
			st.add_vertex(to_world((pair[0] as Vector2) + off, y))
	var mi := MeshInstance3D.new()
	mi.name = "Caustic_%s" % pd.number
	mi.mesh = st.commit()
	mi.material_override = _mat("caustic.gdshader", {"tint": col, "strength": strength})
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


static func _closest_on(poly: PackedVector2Array, p: Vector2) -> Vector2:
	var best := poly[0]
	var bd := INF
	for i in poly.size():
		var q := Geometry2D.get_closest_point_to_segment(p, poly[i], poly[(i + 1) % poly.size()])
		var d := q.distance_squared_to(p)
		if d < bd:
			bd = d
			best = q
	return best


static func _area(p: PackedVector2Array) -> float:
	var a := 0.0
	for i in p.size():
		a += p[i].cross(p[(i + 1) % p.size()])
	return a * 0.5


## Godot front faces wind clockwise as seen from the side the normal points to.
static func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, n: Vector3) -> void:
	if (b - a).cross(c - a).dot(n) > 0.0:
		var t := b
		b = c
		c = t
	st.set_normal(n)
	st.add_vertex(a)
	st.set_normal(n)
	st.add_vertex(b)
	st.set_normal(n)
	st.add_vertex(c)


## Extrudes a design polygon (inches) between heights y0..y1: surface 0 = top and bottom
## faces (glass), surface 1 = side walls plus an ink rim along the top edge.
func extrude_mesh(poly: PackedVector2Array, y0: float, y1: float, face_mat: Material, ink_mat: Material, relief := "", grain := 0.0) -> ArrayMesh:
	var am := ArrayMesh.new()
	var tris := Geometry2D.triangulate_polygon(poly)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var bumpy := RELIEF_AMP.has(relief)
	for k in range(0, tris.size(), 3):
		var a := poly[tris[k]]
		var b := poly[tris[k + 1]]
		var c := poly[tris[k + 2]]
		if not bumpy:
			_tri(st, to_world(a, y1), to_world(b, y1), to_world(c, y1), Vector3.UP)
		_tri(st, to_world(a, y0), to_world(b, y0), to_world(c, y0), Vector3.DOWN)
	if bumpy:
		_relief_top(st, poly, y1, relief, grain)
	st.set_material(face_mat)
	st.commit(am)
	var sk := SurfaceTool.new()
	sk.begin(Mesh.PRIMITIVE_TRIANGLES)
	var sgn := 1.0 if _area(poly) > 0.0 else -1.0
	var ry := y1 + 0.004
	for i in poly.size():
		var p := poly[i]
		var q := poly[(i + 1) % poly.size()]
		if p.distance_to(q) < 1e-5:
			continue
		var d := (q - p).normalized()
		var out2 := Vector2(d.y, -d.x) * sgn  # outward in design space (y down)
		var n := Vector3(out2.x, 0, out2.y).normalized()
		var p0 := to_world(p, y0)
		var p1 := to_world(q, y0)
		var p2 := to_world(q, y1)
		var p3 := to_world(p, y1)
		_tri(sk, p0, p1, p2, n)
		_tri(sk, p0, p2, p3, n)
		# rim strip on top, centered on the edge, overrunning the corners a little
		var ext := d * RIM * 0.5
		var side := Vector2(-d.y, d.x) * RIM * 0.5
		var r0 := to_world(p - ext + side, ry)
		var r1 := to_world(q + ext + side, ry)
		var r2 := to_world(q + ext - side, ry)
		var r3 := to_world(p - ext - side, ry)
		_tri(sk, r0, r1, r2, Vector3.UP)
		_tri(sk, r0, r2, r3, Vector3.UP)
	sk.set_material(ink_mat)
	sk.commit(am)
	return am


## Textured glass: how tall its low-poly surface relief is (in). Textures not listed stay flat
## (smooth, satin, seedy bubbles and mottle color are drawn by the shader instead).
const RELIEF_AMP := {"ripple": 0.03, "flemish": 0.035, "krinkle": 0.022, "muffle": 0.026, "granite": 0.012, "glue chip": 0.016}
const RELIEF_STEP := 0.2  ## grid spacing of the relief mesh (in): low poly, faceted


## Surface height of textured glass at design point `p` (in, 0 at the rim). `grain` in radians:
## ripples run along the grain.
static func relief_height(tex: String, p: Vector2, grain: float) -> float:
	var amp: float = RELIEF_AMP.get(tex, 0.0)
	if amp == 0.0:
		return 0.0
	var u := p.rotated(-grain)  # x along the grain, y across it
	var h := 0.0
	match tex:
		"ripple":
			h = sin(u.y * TAU / 0.38 + 0.6 * sin(u.x * 1.3))
		"flemish":
			h = sin(u.x * TAU / 1.3) * sin(u.y * TAU / 1.1)
		"krinkle":
			var t := fposmod(u.y / 0.3 + 0.5 * absf(fposmod(u.x / 0.5, 2.0) - 1.0), 1.0)
			h = absf(t * 2.0 - 1.0) * 2.0 - 1.0
		"muffle":
			h = 0.6 * sin(u.x * 3.1 + 1.7 * sin(u.y * 2.3)) + 0.4 * sin(u.y * 4.7 + u.x * 1.9)
		_:  # granite, glue chip: fine pebbles, a stable hash per spot
			h = fposmod(sin(p.dot(Vector2(12.9898, 78.233))) * 43758.5453, 1.0) * 2.0 - 1.0
	return h * amp * 0.5 + amp * 0.5


## Points for the relief top face: the outline (densified) plus a grid inside it.
static func relief_points(poly: PackedVector2Array, step := RELIEF_STEP) -> Array:
	var rim := PackedVector2Array()
	for i in poly.size():
		var a := poly[i]
		var b := poly[(i + 1) % poly.size()]
		var n := maxi(1, ceili(a.distance_to(b) / step))
		for k in n:
			rim.append(a.lerp(b, float(k) / n))
	var inner := PackedVector2Array()
	var lo := Vector2(INF, INF)
	var hi := -lo
	for q in poly:
		lo = lo.min(q)
		hi = hi.max(q)
	var y := lo.y + step * 0.5
	var row := 0
	while y < hi.y:
		var x := lo.x + step * (0.5 if row % 2 == 0 else 1.0)  # staggered rows: even triangles
		while x < hi.x:
			var q := Vector2(x, y)
			if Geometry2D.is_point_in_polygon(q, poly) and _closest_on(poly, q).distance_to(q) > step * 0.45:
				inner.append(q)
			x += step
		y += step * 0.87
		row += 1
	return [rim, inner]


## Faceted top face for textured glass: Delaunay over the rim + grid points, each triangle
## flat shaded so the low-poly dips catch the light. The rim stays at y1 to meet the walls.
func _relief_top(st: SurfaceTool, poly: PackedVector2Array, y1: float, tex: String, grain: float) -> void:
	var parts := relief_points(poly)
	var rim: PackedVector2Array = parts[0]
	var pts := rim.duplicate()
	pts.append_array(parts[1])
	var hs := PackedFloat32Array()
	hs.resize(pts.size())
	for i in pts.size():
		hs[i] = 0.0 if i < rim.size() else relief_height(tex, pts[i], grain)
	var tris := Geometry2D.triangulate_delaunay(pts)
	for k in range(0, tris.size(), 3):
		var ia := tris[k]
		var ib := tris[k + 1]
		var ic := tris[k + 2]
		if not Geometry2D.is_point_in_polygon((pts[ia] + pts[ib] + pts[ic]) / 3.0, poly):
			continue
		var a := to_world(pts[ia], y1 + hs[ia])
		var b := to_world(pts[ib], y1 + hs[ib])
		var c := to_world(pts[ic], y1 + hs[ic])
		var n := (b - a).cross(c - a).normalized()
		if n.y < 0.0:
			n = -n
		_tri(st, a, b, c, n)


func _build_axes() -> void:
	var o := to_world(Vector2.ZERO, 0.2)
	var length := clampf(minf(panel_w, panel_h) * 0.45, 2.0, 6.0)
	var t := 0.09
	var sizes := [Vector3(length, t, t), Vector3(t, length, t), Vector3(t, t, length)]
	var dirs := [Vector3.RIGHT, Vector3.UP, Vector3.BACK]
	for i in 3:
		var m := toon(AXIS_COLORS[i], 0.75)
		var rod := _inked_box(sizes[i], m, o + dirs[i] * length * 0.5, axes_root, 0.03)
		rod.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var tip := SphereMesh.new()
		tip.radius = 0.16
		tip.height = 0.32
		_mesh(tip, m, o + dirs[i] * length, axes_root)
		var th := SphereMesh.new()
		th.radius = 0.2
		th.height = 0.4
		_mesh(th, outline(), o + dirs[i] * length, axes_root)
	var org := SphereMesh.new()
	org.radius = 0.14
	org.height = 0.28
	_mesh(org, toon(Color.WHITE, 0.75), o, axes_root)


# ---------- state ----------

## "homasote" or "mat". Pins only go into the Homasote board.
func set_surface(s: String) -> void:
	surface = s if s in SURFACES else "homasote"
	if board:
		board.material_override = homasote_material if surface == "homasote" else mat_material
	if pins_root:
		pins_root.visible = surface == "homasote"
	if surface_button:
		surface_button.text = "Homasote" if surface == "homasote" else "Cutting mat"
	request_render()


func toggle_surface() -> void:
	set_surface("mat" if surface == "homasote" else "homasote")


## Low-res render (1/3 size) upscaled with nearest filtering.
func set_pixel(on: bool) -> void:
	pixel = on
	if view_box:
		view_box.stretch_shrink = 3 if on else 1
	if pixel_button:
		pixel_button.set_pressed_no_signal(on)
	request_render()


func set_axes(on: bool) -> void:
	axes_on = on
	if axes_root:
		axes_root.visible = on
	if axes_button:
		axes_button.set_pressed_no_signal(on)
	request_render()


func fit_view() -> void:
	target = Vector3.ZERO
	yaw = deg_to_rad(-18.0)
	pitch = deg_to_rad(-52.0)
	dist = _fit_dist()
	_apply_camera()


func _fit_dist() -> float:
	var r := maxf(panel_w, panel_h) + PAPER_MARGIN * 2.0 + 4.0
	var k := 0.86 if preview else 1.05  # the preview window is small: frame the paper tighter
	return clampf(r / (2.0 * tan(deg_to_rad(camera.fov * 0.5))) * k, 6.0, 300.0)


## Snaps the camera to look along -axis at the board center: UP = top, BACK (+Z) = front,
## RIGHT (+X) = right side; the negatives look from the other side.
func snap_view(axis: Vector3) -> void:
	var a := axis.normalized()
	if a.y > 0.5:
		pitch = -PI * 0.5
		yaw = 0.0
	elif a.y < -0.5:
		pitch = PI * 0.5
		yaw = 0.0
	else:
		pitch = 0.0
		yaw = atan2(a.x, a.z)
	target = Vector3.ZERO
	dist = _fit_dist()
	_apply_camera()


func orbit(delta: Vector2) -> void:
	yaw -= delta.x * 0.008
	pitch = clampf(pitch - delta.y * 0.008, -PI * 0.5, PI * 0.5)
	_apply_camera()


func pan(delta: Vector2) -> void:
	var b := camera.global_transform.basis
	var k := dist * 0.0016
	target += (-b.x * delta.x + b.y * delta.y) * k
	target.x = clampf(target.x, -board_size.x, board_size.x)
	target.z = clampf(target.z, -board_size.y, board_size.y)
	target.y = clampf(target.y, -2.0, 20.0)
	_apply_camera()


func zoom(factor: float) -> void:
	dist = clampf(dist * factor, 2.0, 300.0)
	_apply_camera()


func _apply_camera() -> void:
	if camera == null:
		return
	var b := Basis.from_euler(Vector3(pitch, yaw, 0.0))
	camera.transform = Transform3D(b, target + b.z * dist)
	if nav_ball:
		nav_ball.set_camera_basis(b)
	request_render()


func close() -> void:
	if preview:  # the docked preview is hidden by its BenchPreview, never freed from here
		escape_pressed.emit()
		return
	closed.emit()
	queue_free()


# ---------- input ----------

func _gui_input(event: InputEvent) -> void:
	var mb := event as InputEventMouseButton
	if mb:
		if mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_UP:
			zoom(0.9)
		elif mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			zoom(1.0 / 0.9)
		elif mb.pressed and mb.double_click and mb.button_index == MOUSE_BUTTON_MIDDLE:
			fit_view()  # double-click the wheel: fit
			_drag = 0
		elif preview and mb.pressed and mb.double_click and mb.button_index == MOUSE_BUTTON_LEFT:
			fit_view()  # preview: double-click fits
			_drag = 0
		elif mb.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT, MOUSE_BUTTON_MIDDLE]:
			if mb.pressed:
				# preview: LMB orbits, RMB pans (Shift+drag pans either way)
				_drag = 2 if (mb.shift_pressed or (preview and mb.button_index == MOUSE_BUTTON_RIGHT)) else 1
				if not preview:
					grab_focus()
				request_render()
			else:
				_drag = 0
		accept_event()
	var mm := event as InputEventMouseMotion
	if mm and _drag != 0 and mm.button_mask != 0:
		if _drag == 2 or mm.shift_pressed:
			pan(mm.relative)
		else:
			orbit(mm.relative)
		accept_event()


func _input(event: InputEvent) -> void:
	var k := event as InputEventKey
	if k == null or not k.pressed or k.echo or not is_visible_in_tree():
		return
	if preview:
		# The canvas keeps its hotkeys; the preview only listens while the mouse is over it.
		# A popped (not compact) preview also docks on Esc from anywhere.
		var over := get_global_rect().has_point(get_global_mouse_position())
		if k.keycode == KEY_ESCAPE and (over or not compact):
			escape_pressed.emit()
			get_viewport().set_input_as_handled()
			return
		if not over:
			return
	if k.keycode == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		close()
		return
	if get_viewport().gui_get_focus_owner() is LineEdit:
		return
	match k.keycode:
		KEY_X:
			set_axes(not axes_on)
		KEY_HOME:
			fit_view()
		KEY_T:
			snap_view(Vector3.UP)
		KEY_P:
			set_pixel(not pixel)
		KEY_M:
			toggle_surface()
		_:
			return
	get_viewport().set_input_as_handled()


# ---------- overlay UI ----------

func _pill_style() -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.055, 0.067, 0.09, 0.62)
	sb.border_color = Color(1, 1, 1, 0.16)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(18)
	sb.content_margin_left = 12
	sb.content_margin_right = 12
	sb.content_margin_top = 5
	sb.content_margin_bottom = 5
	return sb


func _pill_button(text: String, tip: String, toggle: bool, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.tooltip_text = tip
	b.flat = true
	b.toggle_mode = toggle
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_color_override("font_color", Color("#e8ecf2"))
	b.add_theme_color_override("font_pressed_color", Color("#8fb8ff"))
	b.add_theme_color_override("font_hover_color", Color.WHITE)
	b.add_theme_font_size_override("font_size", 13)
	if toggle:
		b.toggled.connect(func(_on: bool) -> void: cb.call())
	else:
		b.pressed.connect(cb)
	return b


func _build_ui() -> void:
	nav_ball = BenchNavBall.new()
	nav_ball.name = "NavBall"
	add_child(nav_ball)
	nav_ball.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	nav_ball.position = Vector2(size.x - 128.0, 16.0)
	nav_ball.snap_requested.connect(snap_view)
	nav_ball.orbit_requested.connect(orbit)
	resized.connect(func() -> void: nav_ball.position = Vector2(size.x - nav_ball.size.x - 16.0, 16.0))

	var tp := PanelContainer.new()
	title_panel = tp
	tp.add_theme_stylebox_override("panel", _pill_style())
	tp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tp.position = Vector2(16, 16)
	title_label = Label.new()
	title_label.add_theme_color_override("font_color", Color("#e8ecf2"))
	title_label.add_theme_font_size_override("font_size", 13)
	tp.add_child(title_label)
	add_child(tp)

	pill = PanelContainer.new()
	pill.name = "BenchPill"
	pill.add_theme_stylebox_override("panel", _pill_style())
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	pill.add_child(row)
	surface_button = _pill_button("Homasote", "Work surface: Homasote board or green cutting mat (M)", false, toggle_surface)
	pixel_button = _pill_button("Pixel", "Low-res pixel render (P)", true, func() -> void: set_pixel(pixel_button.button_pressed))
	axes_button = _pill_button("Axes", "Origin and XYZ axes (X)", true, func() -> void: set_axes(axes_button.button_pressed))
	for b in [surface_button, pixel_button, axes_button,
			_pill_button("Top", "Look straight down (T)", false, func() -> void: snap_view(Vector3.UP)),
			_pill_button("Fit", "Reset the view (Home)", false, fit_view),
			_pill_button("Dock" if preview else "2D canvas", "Dock the preview again (Esc)" if preview else "Back to the 2D canvas (Esc)", false, close)]:
		row.add_child(b)
	add_child(pill)
	pill.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM, Control.PRESET_MODE_MINSIZE, 16)

	var hint := Label.new()
	hint_label = hint
	hint.text = ("Drag orbit    Right or Shift+drag pan    Wheel zoom    X axes    Esc docks" if preview
		else "RMB / MMB drag orbit    Shift+drag pan    Wheel zoom    X axes    Esc back to 2D")
	hint.add_theme_color_override("font_color", Color(1, 1, 1, 0.72))
	hint.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.6))
	hint.add_theme_constant_override("outline_size", 4)
	hint.add_theme_font_size_override("font_size", 12)
	hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(hint)
	hint.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT, Control.PRESET_MODE_MINSIZE, 16)
	hint.position.y -= 46.0
	set_surface(surface)
	set_pixel(pixel)
