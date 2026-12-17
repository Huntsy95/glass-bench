extends RefCounted
## Command line vocabulary: maps typed text (AutoCAD style aliases) to a canonical command.

const ALIASES := {
	"line": "line", "l": "line",
	"arc": "arc", "a": "arc",
	"circle": "circle", "c": "circle",
	"box": "box", "rectang": "box", "rec": "box", "b": "box",
	"rectangle": "box", "rect": "box",
	"polyline": "polyline", "pline": "polyline", "pl": "polyline", "lineangle": "line_al", "lal": "line_al",
	"polygon": "polygon", "pol": "polygon", "ngon": "polygon",
	"trim": "trim", "tr": "trim", "t": "trim",
	"extend": "extend", "ex": "extend",
	"mirror": "mirror", "mi": "mirror", "m": "mirror",
	"rotate": "rotate", "ro": "rotate", "q": "rotate",
	"array": "array", "ar": "array", "r": "array",
	"polar": "polar", "arraypolar": "polar", "p": "polar",
	"offset": "offset", "o": "offset",
	"chamfer": "chamfer", "cha": "chamfer",
	"arraypath": "path_array", "patharray": "path_array",
	"circle3p": "circle_3p", "3p": "circle_3p", "circle2p": "circle_2p", "2p": "circle_2p",
	"ttr": "circle_ttr", "reccenter": "box_center", "arcsce": "arc_sce", "arccse": "arc_cse",
	"fillet": "fillet", "f": "fillet", "spline": "spline", "spl": "spline", "splinecv": "spline_cv", "cv": "spline_cv", "s": "spline", "n": "polygon",
	"scale": "scale", "sc": "scale", "k": "scale", "rescale": "rescale",
	"layer": "layer", "la": "layer", "resetlayers": "resetlayers", "layreset": "resetlayers",
	"select": "select", "v": "select",
	"erase": "erase", "e": "erase", "delete": "erase",
	"undo": "undo", "u": "undo",
	"redo": "redo",
	"zoom": "zoom", "z": "zoom",
	"grid": "grid", "snap": "snap", "ortho": "ortho", "osnap": "osnap",
	"axes": "axes", "fill": "fill",
	"theme": "theme", "font": "font",
	"help": "help", "?": "help",
	"dist": "dist", "di": "dist", "measuregeom": "dist", "mea": "dist", "measure": "dist",
	"radius": "radius", "rad": "radius",
	"angle": "angle", "ang": "angle",
	"area": "area", "aa": "area",
	"guides": "guides", "guide": "guides", "traceguide": "guides",
	"photo": "photo", "imageattach": "photo", "trace": "photo", "photomove": "photo_move", "photocal": "photo_cal", "calibrate": "photo_cal",
	"ribbon": "ribbon", "hud": "hud", "numbers": "numbers", "num": "numbers",
	"panelshape": "panelshape", "paneledge": "panelshape",
	"safety": "safety", "cutcheck": "safety",
	"gallery": "gallery", "preview": "gallery", "render": "gallery", "title": "title", "menu": "title",
	"bench3d": "bench3d", "workspace": "bench3d", "3d": "bench3d",
}


## "Theme Dusk" -> {cmd: "theme", args: ["dusk"]}. Unknown text gives cmd "" and the upper-cased word in "word".
static func resolve(text: String) -> Dictionary:
	var parts := text.strip_edges().to_lower().split(" ", false)
	if parts.is_empty():
		return {"cmd": "", "args": [], "word": ""}
	var word := parts[0]
	var args: Array = []
	for i in range(1, parts.size()):
		args.append(parts[i])
	if ALIASES.has(word):
		return {"cmd": ALIASES[word], "args": args, "word": word.to_upper()}
	return {"cmd": "", "args": args, "word": word.to_upper()}
