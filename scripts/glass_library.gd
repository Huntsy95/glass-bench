class_name GlassLibrary
extends RefCounted
## Reads the sheet glass catalog from data/glass_library.json.

const PATH := "res://data/glass_library.json"


static func load_all(path: String = PATH) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		push_warning("Glass library not found at %s" % path)
		return out
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	if parsed is Dictionary:
		for g in parsed.get("glass", []):
			if g is Dictionary:
				out.append(g)
	return out
