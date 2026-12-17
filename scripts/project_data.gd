class_name ProjectData
extends RefCounted
## One stained glass project: panel size, drawn shapes and the finished-panel log.
## Saved as JSON with a .glassbench extension. Units are inches, Y up, origin at the
## panel's bottom-left corner.

const FORMAT := 5  ## 5 adds finish hardware; 4 added the photo underlay; 1-4 still load
const LINETYPES := ["solid", "dashed", "dotted", "center"]
const WEIGHTS := [0.0, 0.125, 0.1875, 0.21875, 0.25, 0.375]  ## inches; 0 = hairline
const EXTENSION := "glassbench"

var name := "Untitled panel"
var width_in := 8.0
var height_in := 8.0
var foil := "7/32"
var shapes: Array[Dictionary] = []
## Layer: {name, color (Color, or null = theme line color), weight (in), linetype, visible, locked, cuts}.
## cuts = true: glass cut lines that form pieces. false: reference / construction.
var layers: Array[Dictionary] = default_layers()
var current_layer := 0
var log_entries: Array[Dictionary] = []
## Glass per piece: {point: Vector2 (interior point), glass_id: String, grain_deg: float}. See GlassAssign.
var glass_assignments: Array = []
## Photo underlay (PhotoTrace.to_dict()); empty = none. Kept in step by DesignCanvas.
var photo: Dictionary = {}
## Finish hardware (Hardware.to_json()); empty = not designed yet.
var hardware: Dictionary = {}
## Preset trace guide {id, opacity, visible, snap}; empty = none. Optional key: older format-5
## files simply have none. Kept in step by DesignCanvas.
var trace_guide: Dictionary = {}
## Is the panel border a cut line? "auto" | "rectangle" | "outline" (see Pieces.PANEL_SHAPES).
## Optional key: older files have none and get "auto".
var panel_shape := "auto"
## Physical pieces from the bench steps (PieceInstance.pack(): Array of to_dict() records).
## Optional key: older files have none and load with an empty list.
var piece_instances: Array = []
## Folder the project was loaded from (not saved); used to find a moved photo.
var source_path := ""


static func make_layer(lname: String, color: Variant = null, weight := 0.0, linetype := "solid", cuts := true) -> Dictionary:
	return {"name": lname, "color": color, "weight": weight, "linetype": linetype, "visible": true, "locked": false, "cuts": cuts}


static func default_layers() -> Array[Dictionary]:
	return [
		make_layer("Cut lines"),
		make_layer("Foil 7/32", null, 0.21875),
		make_layer("Reference", Color("3e63dd"), 0.0, "dashed", false),
		make_layer("Border", null, 0.25),
	]


func layer_of(s: Dictionary) -> int:
	return clampi(int(s.get("layer", 0)), 0, layers.size() - 1)


func shape_visible(s: Dictionary) -> bool:
	return layers[layer_of(s)].visible


func shape_locked(s: Dictionary) -> bool:
	return layers[layer_of(s)].locked


## Visible shapes on cut layers: what piece detection sees.
func cut_shapes() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for s in shapes:
		var l: Dictionary = layers[layer_of(s)]
		if l.visible and l.cuts:
			out.append(s)
	return out


func visible_shapes() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for s in shapes:
		if shape_visible(s):
			out.append(s)
	return out


func find_layer(lname: String) -> int:
	for i in layers.size():
		if String(layers[i].name).to_lower() == lname.strip_edges().to_lower():
			return i
	return -1


func to_dict() -> Dictionary:
	var out_shapes: Array = []
	for s in shapes:
		out_shapes.append(_shape_to_json(s))
	return {
		"format": FORMAT,
		"name": name,
		"width_in": width_in,
		"height_in": height_in,
		"foil": foil,
		"layers": _layers_to_json(),
		"current_layer": current_layer,
		"shapes": out_shapes,
		"log": log_entries,
		"glass": _glass_to_json(),
		"photo": photo,
		"hardware": hardware,
		"trace_guide": trace_guide,
		"panel_shape": panel_shape,
		"piece_instances": piece_instances,
	}


static func from_dict(d: Dictionary) -> ProjectData:
	var p := ProjectData.new()
	p.name = str(d.get("name", p.name))
	p.width_in = _dim(d.get("width_in", null), p.width_in)
	p.height_in = _dim(d.get("height_in", null), p.height_in)
	p.foil = str(d.get("foil", p.foil))
	var loaded: Array[Dictionary] = []
	for l in d.get("layers", []):
		if l is Dictionary:
			var col: Variant = null
			var cs := str(l.get("color", "theme"))
			if cs != "theme" and cs != "":
				col = Color.from_string(cs, Color.BLACK)
			var lt := str(l.get("linetype", "solid"))
			loaded.append({"name": str(l.get("name", "Layer")), "color": col, "weight": float(l.get("weight", 0.0)),
				"linetype": lt if lt in LINETYPES else "solid", "visible": bool(l.get("visible", true)),
				"locked": bool(l.get("locked", false)), "cuts": bool(l.get("cuts", true))})
	if not loaded.is_empty():
		p.layers = loaded
	p.current_layer = clampi(int(d.get("current_layer", 0)), 0, p.layers.size() - 1)
	for s in d.get("shapes", []):
		var shape := _shape_from_json(s)
		if not shape.is_empty() and not _shape_valid(shape):
			push_warning("Skipping invalid shape in project: %s" % str(s).left(80))
			shape = {}
		if not shape.is_empty():
			shape["layer"] = clampi(int(shape.get("layer", 0)), 0, p.layers.size() - 1)
			p.shapes.append(shape)
	for g in d.get("glass", []):
		if g is Dictionary and g.get("point") is Array and g.point.size() == 2:
			p.glass_assignments.append({"point": Vector2(float(g.point[0]), float(g.point[1])),
				"glass_id": str(g.get("glass_id", "")), "grain_deg": float(g.get("grain_deg", 0.0))})
	if d.get("photo") is Dictionary:
		p.photo = d["photo"]
	if d.get("hardware") is Dictionary:
		p.hardware = d["hardware"]
	p.trace_guide = _trace_guide_valid(d.get("trace_guide"))
	var ps := str(d.get("panel_shape", "auto"))
	p.panel_shape = ps if ps in ["auto", "rectangle", "outline"] else "auto"
	if d.get("piece_instances") is Array:
		p.piece_instances = (d["piece_instances"] as Array).filter(func(x: Variant) -> bool: return x is Dictionary)
	for e in d.get("log", []):
		if e is Dictionary:
			p.log_entries.append(e)
	return p


## A saved trace guide, checked: unknown ids or a non-dictionary give {} (no guide).
static func _trace_guide_valid(v: Variant) -> Dictionary:
	if not v is Dictionary or not TraceGuides.has_guide(str(v.get("id", ""))):
		return {}
	var op: Variant = v.get("opacity", 0.3)
	var opf := float(op) if (op is float or op is int) and is_finite(float(op)) else 0.3
	return {"id": str(v.id), "opacity": clampf(opf, 0.05, 1.0), "visible": bool(v.get("visible", true)),
		"snap": bool(v.get("snap", true))}


## Panel dimension: non-numeric falls back to the default, numbers clamp to at least 0.5 in.
static func _dim(v: Variant, default: float) -> float:
	if v is float or v is int:
		var f := float(v)
		return clampf(f, 0.5, 1.0e6) if is_finite(f) else default
	return default


static func _shape_valid(s: Dictionary) -> bool:
	var need: Array = []
	match str(s.get("type", "")):
		"line", "box":
			need = [["a", TYPE_VECTOR2], ["b", TYPE_VECTOR2]]
		"circle":
			need = [["center", TYPE_VECTOR2], ["radius", TYPE_FLOAT]]
		"arc":
			need = [["center", TYPE_VECTOR2], ["radius", TYPE_FLOAT], ["start", TYPE_FLOAT], ["sweep", TYPE_FLOAT]]
		"spline":
			return s.get("pts") is Array and s.pts.size() >= 2
		_:
			return true  # unknown types are kept as they were
	for n in need:
		if typeof(s.get(n[0])) != n[1]:
			return false
	return true


func _glass_to_json() -> Array:
	var out: Array = []
	for g in glass_assignments:
		out.append({"point": [g.point.x, g.point.y], "glass_id": g.glass_id, "grain_deg": g.grain_deg})
	return out


func duplicate_glass() -> Array:
	var out: Array = []
	for g in glass_assignments:
		out.append(g.duplicate())
	return out


func _layers_to_json() -> Array:
	var out: Array = []
	for l in layers:
		var o: Dictionary = l.duplicate()
		o["color"] = (l.color as Color).to_html(false) if l.color is Color else "theme"
		out.append(o)
	return out


func save_to(path: String) -> Error:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return FileAccess.get_open_error()
	f.store_string(JSON.stringify(to_dict(), "\t"))
	return OK


static func load_from(path: String) -> ProjectData:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return null
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	if not parsed is Dictionary:
		return null
	var p := from_dict(parsed)
	p.source_path = path
	return p


func duplicate_shapes() -> Array[Dictionary]:
	var copy: Array[Dictionary] = []
	for s in shapes:
		copy.append(s.duplicate(true))
	return copy


# Vector2 does not survive JSON, so points are stored as [x, y].
static func _shape_to_json(s: Dictionary) -> Dictionary:
	var out := {}
	for k in s:
		var v: Variant = s[k]
		if v is Vector2:
			out[k] = [v.x, v.y]
		elif k == "pts" and v is Array:
			var arr: Array = []
			for q in v:
				arr.append([q.x, q.y] if q is Vector2 else q)
			out[k] = arr
		else:
			out[k] = v
	return out


static func _shape_from_json(s: Variant) -> Dictionary:
	if not s is Dictionary or not s.has("type"):
		return {}
	var out := {}
	for k in s:
		var v: Variant = s[k]
		if k in ["a", "b", "center"] and v is Array and v.size() == 2:
			out[k] = Vector2(float(v[0]), float(v[1]))
		elif k == "pts" and v is Array:
			var arr: Array = []
			for q in v:
				if q is Array and q.size() == 2:
					arr.append(Vector2(float(q[0]), float(q[1])))
			out[k] = arr
		elif v is float or v is int:
			out[k] = float(v)
		else:
			out[k] = v
	return out
