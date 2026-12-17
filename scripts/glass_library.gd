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


# --- Picker filters -----------------------------------------------------------------------
## Texture "looks" a sheet can have. Most come from the `texture` field; streaky and wispy are
## glass types whose look is the color run, so they count as textures for filtering too.
const TEXTURES := ["smooth", "ripple", "flemish", "muffle", "granite", "krinkle", "glue chip", "seedy", "satin", "mottle", "streaky", "wispy"]
const TYPE_TEXTURES := ["streaky", "wispy"]
const TEXTURE_TIPS := {
	"smooth": "Smooth: flat, even surface",
	"ripple": "Ripple: rolling parallel waves",
	"flemish": "Flemish: big soft scallops",
	"muffle": "Muffle: blurry pebbled blotches",
	"granite": "Granite: fine pebbly speckle",
	"krinkle": "Krinkle: crinkled zigzag ridges",
	"glue chip": "Glue chip: frosty fern pattern",
	"seedy": "Seedy: trapped air bubbles",
	"satin": "Satin: frosted, soft and diffused",
	"mottle": "Mottle: marbled clouds of color",
	"streaky": "Streaky: bold streaks of color",
	"wispy": "Wispy: soft wisps of white",
}
const OPACITIES := ["clear", "semi", "opaque"]
const OPACITY_TIPS := {
	"clear": "Clear / cathedral: see right through",
	"semi": "Semi: wispy, lets some light through",
	"opaque": "Opal / opaque: glows, no see-through",
}
const COLOR_FAMILIES := ["red", "orange", "yellow", "green", "blue", "purple", "pink", "brown", "neutral", "multi"]
const COLOR_FAMILY_NAMES := {
	"red": "Red", "orange": "Orange", "yellow": "Yellow", "green": "Green", "blue": "Blue",
	"purple": "Purple", "pink": "Pink", "brown": "Brown / amber", "neutral": "Black / white / clear",
	"multi": "Multi-color",
}
const COLOR_FAMILY_SWATCH := {
	"red": "#d8343f", "orange": "#e8792b", "yellow": "#f2c414", "green": "#3c9a4a", "blue": "#2f6fd0",
	"purple": "#8e4cc0", "pink": "#e477b0", "brown": "#8a5a2b", "neutral": "#c8ccd0", "multi": "#ffffff",
}
const SORTS := ["name", "brand", "color", "opacity", "price"]
const SORT_NAMES := {"name": "Name", "brand": "Brand", "color": "Color", "opacity": "Opacity", "price": "Price"}


static func empty_filter() -> Dictionary:
	return {"textures": [], "opacity": [], "colors": [], "sort": "name"}


## Texture keys of a sheet (its texture plus streaky/wispy from its type).
static func textures_of(g: Dictionary) -> Array:
	var out := [str(g.get("texture", "smooth"))]
	var t := str(g.get("type", ""))
	if t in TYPE_TEXTURES and not out.has(t):
		out.append(t)
	return out


## Hue family of a hex color: low saturation reads as neutral, dark warm hues as brown/amber.
static func hue_family(c: Color) -> String:
	if c.s < 0.15 or c.v < 0.15:
		return "neutral"
	var h := c.h * 360.0
	if h >= 335.0 or h < 12.0:
		return "red"
	if h < 50.0:
		if c.v < 0.65 or (h >= 28.0 and c.v < 0.88):
			return "brown"
		return "orange" if h < 40.0 else "yellow"
	if h < 70.0:
		return "yellow"
	if h < 165.0:
		return "green"
	if h < 255.0:
		return "blue"
	if h < 290.0:
		return "purple"
	return "pink"


## Color families of a sheet: its hue family, plus "multi" for streaky (multi-color) sheets.
static func color_families(g: Dictionary) -> Array:
	var out := [hue_family(Color.from_string(str(g.get("color", "#888888")), Color.GRAY))]
	if str(g.get("type", "")) == "streaky":
		out.append("multi")
	return out


## True when the sheet passes the filter: OR within a group, AND across groups; an empty
## group lets everything through.
static func matches(g: Dictionary, f: Dictionary) -> bool:
	var tx: Array = f.get("textures", [])
	if not tx.is_empty() and not textures_of(g).any(func(t: String) -> bool: return tx.has(t)):
		return false
	var op: Array = f.get("opacity", [])
	if not op.is_empty() and not op.has(str(g.get("opacity", ""))):
		return false
	var co: Array = f.get("colors", [])
	if not co.is_empty() and not color_families(g).any(func(c: String) -> bool: return co.has(c)):
		return false
	return true


static func filtered(lib: Array, f: Dictionary) -> Array:
	return lib.filter(func(g: Dictionary) -> bool: return matches(g, f))


## Sort key arrays compared element by element; names compare by their shown (B rule) form.
static func _sort_key(g: Dictionary, by: String) -> Array:
	var nm := Brands.display(str(g.get("name", ""))).to_lower()
	match by:
		"brand":
			return [Brands.display(str(g.get("maker", ""))).to_lower(), nm]
		"color":
			var c := Color.from_string(str(g.get("color", "#888888")), Color.GRAY)
			var fam := COLOR_FAMILIES.find(hue_family(c))
			return [fam, c.h if fam != COLOR_FAMILIES.find("neutral") else 1.0 - c.v, nm]
		"opacity":
			return [OPACITIES.find(str(g.get("opacity", ""))), nm]
		"price":
			return [float(g.get("price_from_usd", 0.0)), nm]
	return [nm]


static func _less(a: Array, b: Array) -> bool:
	for i in mini(a.size(), b.size()):
		if a[i] != b[i]:
			return a[i] < b[i]
	return a.size() < b.size()


static func sorted(lib: Array, by: String) -> Array:
	var keyed := lib.map(func(g: Dictionary) -> Array: return [_sort_key(g, by), g])
	keyed.sort_custom(func(x: Array, y: Array) -> bool: return _less(x[0], y[0]))
	return keyed.map(func(p: Array) -> Dictionary: return p[1])


static func icon_path(kind: String, key: String) -> String:
	return "res://assets/icons/%s_%s.svg" % [kind, key.replace(" ", "_")]


const FILTER_SECTION := "glass_filter"


static func load_filter(path := "user://settings.cfg") -> Dictionary:
	var f := empty_filter()
	var cf := ConfigFile.new()
	if cf.load(path) != OK:
		return f
	for k in ["textures", "opacity", "colors"]:
		var v: Variant = cf.get_value(FILTER_SECTION, k, [])
		var allowed: Array = TEXTURES if k == "textures" else (OPACITIES if k == "opacity" else COLOR_FAMILIES)
		if v is Array:
			f[k] = (v as Array).filter(func(x: Variant) -> bool: return allowed.has(str(x))).map(func(x: Variant) -> String: return str(x))
	var s := str(cf.get_value(FILTER_SECTION, "sort", "name"))
	f.sort = s if SORTS.has(s) else "name"
	return f


static func save_filter(f: Dictionary, path := "user://settings.cfg") -> void:
	var cf := ConfigFile.new()
	cf.load(path)  # keep every other section
	for k in ["textures", "opacity", "colors", "sort"]:
		cf.set_value(FILTER_SECTION, k, f.get(k, empty_filter()[k]))
	cf.save(path)


# --- Grain ----------------------------------------------------------------------------------
## Whether grain direction matters when laying out and cutting this sheet. Smooth, clear
## (cathedral) glass looks the same any way you turn it, so it is grain-free. Textured,
## streaky, wispy and opal (semi or opaque) sheets have a direction. An entry may set
## "grain": true / false to override. One rule for Layout, its warnings and the Fit step.
static func has_grain(g: Dictionary) -> bool:
	if g.has("grain"):
		return bool(g["grain"])
	if g.is_empty():
		return true  # unknown glass: assume it has a direction
	if str(g.get("opacity", "clear")) != "clear":
		return true
	for t in textures_of(g):
		if t != "smooth":
			return true
	return false
