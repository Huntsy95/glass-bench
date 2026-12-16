class_name ProjectData
extends RefCounted
## One stained glass project: panel size, drawn shapes and the finished-panel log.
## Saved as JSON with a .glassbench extension. Units are inches, Y up, origin at the
## panel's bottom-left corner.

const FORMAT := 1
const EXTENSION := "glassbench"

var name := "Untitled panel"
var width_in := 8.0
var height_in := 8.0
var foil := "7/32"
var shapes: Array[Dictionary] = []
var log_entries: Array[Dictionary] = []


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
		"shapes": out_shapes,
		"log": log_entries,
	}


static func from_dict(d: Dictionary) -> ProjectData:
	var p := ProjectData.new()
	p.name = str(d.get("name", p.name))
	p.width_in = float(d.get("width_in", p.width_in))
	p.height_in = float(d.get("height_in", p.height_in))
	p.foil = str(d.get("foil", p.foil))
	for s in d.get("shapes", []):
		var shape := _shape_from_json(s)
		if not shape.is_empty():
			p.shapes.append(shape)
	for e in d.get("log", []):
		if e is Dictionary:
			p.log_entries.append(e)
	return p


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
	return from_dict(parsed)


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
		out[k] = [v.x, v.y] if v is Vector2 else v
	return out


static func _shape_from_json(s: Variant) -> Dictionary:
	if not s is Dictionary or not s.has("type"):
		return {}
	var out := {}
	for k in s:
		var v: Variant = s[k]
		if k in ["a", "b", "center"] and v is Array and v.size() == 2:
			out[k] = Vector2(float(v[0]), float(v[1]))
		elif v is float or v is int:
			out[k] = float(v)
		else:
			out[k] = v
	return out
