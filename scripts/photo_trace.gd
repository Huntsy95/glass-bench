class_name PhotoTrace
extends RefCounted
## A photo underlay to trace designs over. Lives in panel inches (Y up). The photo is a rectangle
## centred on `center`, `width_in` wide, turned `rotation_deg` counter-clockwise. Purely visual:
## snapping, picking, pieces and exports never see it.

const EXTENSIONS := ["png", "jpg", "jpeg", "webp"]
const DEFAULT_OPACITY := 0.45

var path := ""
var px_size := Vector2i(1, 1)  ## source image size in pixels (kept even when the file is missing)
var texture: ImageTexture
var gray_texture: ImageTexture
var center := Vector2.ZERO
var width_in := 1.0
var rotation_deg := 0.0
var opacity := DEFAULT_OPACITY
var grayscale := false
var locked := false
var visible := true
var missing := false


## Loads path into a new PhotoTrace fitted inside a panel of the given size. Null if unreadable.
static func from_file(file: String, panel_w: float, panel_h: float) -> PhotoTrace:
	var img := Image.load_from_file(file) if FileAccess.file_exists(file) else null
	if img == null or img.is_empty():
		return null
	var p := PhotoTrace.new()
	p.path = file
	p._set_image(img)
	p.fit(panel_w, panel_h)
	return p


func _set_image(img: Image) -> void:
	px_size = img.get_size()
	missing = false
	texture = ImageTexture.create_from_image(img)
	var g := img.duplicate() as Image
	g.convert(Image.FORMAT_LA8)
	gray_texture = ImageTexture.create_from_image(g)


## Tries to load the file; false (and missing = true) if it cannot be read.
func reload(file: String) -> bool:
	var img := Image.load_from_file(file) if FileAccess.file_exists(file) else null
	if img == null or img.is_empty():
		missing = true
		texture = null
		gray_texture = null
		return false
	path = file
	_set_image(img)
	return true


func aspect() -> float:
	return float(px_size.x) / maxf(1.0, float(px_size.y))


func height_in() -> float:
	return width_in / aspect()


## Largest size that fits the panel with the photo's aspect, centred on the panel.
func fit(panel_w: float, panel_h: float) -> void:
	width_in = minf(panel_w, panel_h * aspect())
	center = Vector2(panel_w, panel_h) * 0.5
	rotation_deg = 0.0


## Corners in panel inches: top-left, top-right, bottom-right, bottom-left of the unrotated photo.
func corners() -> PackedVector2Array:
	var hw := width_in * 0.5
	var hh := height_in() * 0.5
	var out := PackedVector2Array()
	for q in [Vector2(-hw, hh), Vector2(hw, hh), Vector2(hw, -hh), Vector2(-hw, -hh)]:
		out.append(center + q.rotated(deg_to_rad(rotation_deg)))
	return out


func contains(p: Vector2) -> bool:
	var q := (p - center).rotated(-deg_to_rad(rotation_deg))
	return absf(q.x) <= width_in * 0.5 and absf(q.y) <= height_in() * 0.5


## Position of the rotate handle: above the top edge, along the photo's own up direction.
func rotate_handle(offset_in: float) -> Vector2:
	return center + Vector2(0.0, height_in() * 0.5 + offset_in).rotated(deg_to_rad(rotation_deg))


## Pixel coordinate (0..px_size, Y down) of a panel point.
func to_pixel(p: Vector2) -> Vector2:
	var q := (p - center).rotated(-deg_to_rad(rotation_deg))
	return Vector2(q.x / width_in + 0.5, 0.5 - q.y / height_in()) * Vector2(px_size)


func move_to(c: Vector2) -> bool:
	if locked:
		return false
	center = c
	return true


func move_by(d: Vector2) -> bool:
	return move_to(center + d)


## Scales about a fixed panel point so that point does not move.
func scale_about(anchor: Vector2, factor: float) -> bool:
	if locked or factor <= 0.0 or not is_finite(factor):
		return false
	width_in *= factor
	center = anchor + (center - anchor) * factor
	return true


func set_rotation(deg: float) -> bool:
	if locked:
		return false
	rotation_deg = fposmod(deg, 360.0)
	return true


## Real scale from two picked panel points and the real distance between them (inches).
## The photo is scaled about the first point.
func calibrate(p1: Vector2, p2: Vector2, real_in: float) -> bool:
	var d := p1.distance_to(p2)
	if d < 0.000001 or real_in <= 0.0:
		return false
	return scale_about(p1, real_in / d)


func to_dict() -> Dictionary:
	return {"path": path, "px_w": px_size.x, "px_h": px_size.y, "cx": center.x, "cy": center.y,
		"width_in": width_in, "rotation": rotation_deg, "opacity": opacity, "gray": grayscale,
		"locked": locked, "visible": visible}


## Rebuilds from a saved dict. Looks for the file at its saved path, then next to the project file
## (project_dir). If neither exists, the transform is kept and `missing` is set.
static func from_dict(d: Dictionary, project_dir := "") -> PhotoTrace:
	if d.is_empty() or str(d.get("path", "")) == "":
		return null
	var p := PhotoTrace.new()
	p.path = str(d.path)
	p.px_size = Vector2i(maxi(1, int(d.get("px_w", 1))), maxi(1, int(d.get("px_h", 1))))
	p.center = Vector2(float(d.get("cx", 0.0)), float(d.get("cy", 0.0)))
	p.width_in = maxf(0.001, float(d.get("width_in", 1.0)))
	p.rotation_deg = float(d.get("rotation", 0.0))
	p.opacity = clampf(float(d.get("opacity", DEFAULT_OPACITY)), 0.0, 1.0)
	p.grayscale = bool(d.get("gray", false))
	p.locked = bool(d.get("locked", false))
	p.visible = bool(d.get("visible", true))
	p.missing = true
	var tries: Array = [p.path]
	if project_dir != "":
		tries.append(project_dir.path_join(p.path.get_file()))
	for t in tries:
		if p.reload(t):
			break
	return p
