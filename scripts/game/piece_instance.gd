class_name PieceInstance
extends Resource
## One physical piece of glass, from the Cut step to the final render (spec:
## specs/craft_flow_rework.md, "Piece record carried between steps"). Every step reads and writes
## the same record; no step rebuilds a piece from the design.
##
## Units are inches. Polygons are in the piece's LOCAL frame = the design frame of its target
## (Y up, the drawing's own coordinates), so target and actual shapes compare with no transform.
## sheet_xform maps local -> sheet frame (Y down, grain along +X; it includes the Y flip, the
## grain turn and the Layout placement).
##
## Live records sit in main.piece_instances {piece index: PieceInstance}; replaced records (a recut)
## go to main.piece_waste. main.piece_instance(i) returns the live one, or a design-filled one
## (from_design) when the piece was never cut, e.g. in Designer. They are saved with the project
## (ProjectData.piece_instances, as to_dict() dictionaries); files without the key load with none.

const FORMAT := 1
## Space left between neighbouring pieces for the copper foil; target_poly is the design outline
## shrunk by half of it. TUNING: piece.foil_gap
const FOIL_GAP := 1.0 / 32.0
## Grind allowance: how far outside the pattern line the score line runs. TUNING: cut.grind_allowance
const GRIND_ALLOWANCE := 1.0 / 16.0
const FLAW_TYPES := ["chip", "notch", "concave", "crack", "repair", "undercut"]
const EDGE_TAGS := ["factory", "scored", "chipped", "seamed"]

@export var piece_id := -1          ## design piece index (canvas.pieces); written by Design
@export var number := 0             ## piece number shown to the player
@export var instance_id := ""       ## new per cut; a recut makes a new instance
@export var status := "design"      ## "design" (stages = design shape), "cut", "cracked", "waste"
@export var target_poly := PackedVector2Array()   ## design outline shrunk by half the foil gap
@export var score_poly := PackedVector2Array()    ## target pushed out by the grind allowance
@export var allowance := GRIND_ALLOWANCE
@export var sheet_id := ""          ## "<glass_id>#<sheet index>" or a stock item id
@export var sheet_xform := Transform2D.IDENTITY   ## local -> sheet frame
@export var cut_poly := PackedVector2Array()      ## built from the player's score traces
@export var edge_tags := PackedStringArray()      ## per cut_poly vertex (edge i = vertex i -> i+1)
@export var current_poly := PackedVector2Array()  ## the live shape; Grind edits it
@export var flaws: Array = []       ## [{type, pos: Vector2, size: float, ...}] local frame
@export var cracks: Array = []      ## [PackedVector2Array] repair cracks, local frame
@export var panel_xform := Transform2D.IDENTITY   ## seated position in the panel (Fit)
@export var flipped := false
@export var foil: Array = []        ## per edge sample (Foil & Solder)
@export var glass: Dictionary = {}  ## {glass_id, name, color, texture, grain_deg, thickness, price_sq_in}
@export var cut: Dictionary = {}    ## Cut summary: {grade, total, accuracy, undercut_frac, proud_frac, ...}


static func new_id() -> String:
	return "pi_%08x%04x" % [randi() & 0x7fffffff, randi() & 0xffff]


# --- shapes -----------------------------------------------------------------------------------

static func _largest(polys: Array) -> PackedVector2Array:
	var best := PackedVector2Array()
	var best_a := -1.0
	for q in polys:
		var a := absf(ScoreLine.signed_area(q))
		if a > best_a:
			best = q
			best_a = a
	return best


## Design outline shrunk by half the foil gap (miter joins keep the corners).
static func target_from_design(design_poly: PackedVector2Array, foil_gap := -1.0) -> PackedVector2Array:
	if foil_gap < 0.0:
		foil_gap = Tuning.get_f("piece.foil_gap", FOIL_GAP)
	if foil_gap <= 0.0 or design_poly.size() < 3:
		return design_poly.duplicate()
	var t := _largest(Geometry2D.offset_polygon(design_poly, -foil_gap * 0.5, Geometry2D.JOIN_MITER))
	return t if t.size() >= 3 else design_poly.duplicate()


## Target pushed outward by the allowance with round joins. `clip` (same frame), when given,
## trims it: an edge on a factory edge gets no allowance because the glass ends there.
static func score_from_target(target: PackedVector2Array, allowance_in: float, clip := PackedVector2Array()) -> PackedVector2Array:
	var s := target.duplicate()
	if allowance_in > 0.0 and target.size() >= 3:
		var o := _largest(Geometry2D.offset_polygon(target, allowance_in, Geometry2D.JOIN_ROUND))
		if o.size() >= 3:
			s = o
	if clip.size() >= 3:
		var c := _largest(Geometry2D.intersect_polygons(s, clip))
		if c.size() >= 3:
			s = c
	return s


## local (design, Y up) -> sheet frame, matching SheetLayout.piece_shape + the placement xform:
## flip Y, turn by the grain, shift so the kerf-grown shape's bbox min is (0,0), then place.
static func sheet_xform_for(design_poly: PackedVector2Array, grain_deg: float, placement_xform: Transform2D, kerf := SheetLayout.KERF) -> Transform2D:
	var pre := Transform2D(deg_to_rad(grain_deg), Vector2.ZERO) * Transform2D(Vector2(1, 0), Vector2(0, -1), Vector2.ZERO)
	var pts := pre * design_poly
	if kerf > 0.0:
		var best := PackedVector2Array()
		var best_a := -1.0
		for q in Geometry2D.offset_polygon(pts, kerf * 0.5, Geometry2D.JOIN_MITER):
			var a := absf(SheetLayout.area_of(q))
			if a > best_a:
				best = q
				best_a = a
		if best.size() >= 3:
			pts = best
	var lo := Vector2(INF, INF)
	for p in pts:
		lo = Vector2(minf(lo.x, p.x), minf(lo.y, p.y))
	return placement_xform * Transform2D(0.0, -lo) * pre


# --- construction -------------------------------------------------------------------------------

## A record whose stages are all the design shape: used when a step needs a piece that was never
## cut (Designer, or a later step opened first). status "design".
static func from_design(piece_id_in: int, design_poly: PackedVector2Array, glass_in: Dictionary = {}, foil_gap := -1.0) -> PieceInstance:
	var pi := PieceInstance.new()
	pi.piece_id = piece_id_in
	pi.number = piece_id_in + 1
	pi.instance_id = new_id()
	pi.status = "design"
	pi.target_poly = target_from_design(design_poly, foil_gap)
	pi.allowance = Tuning.get_f("cut.grind_allowance", GRIND_ALLOWANCE)
	pi.score_poly = score_from_target(pi.target_poly, pi.allowance)
	pi.cut_poly = pi.target_poly.duplicate()
	pi.current_poly = pi.target_poly.duplicate()
	pi.edge_tags = _tags(pi.cut_poly.size(), "scored")
	pi.glass = glass_in.duplicate()
	return pi


static func _tags(n: int, tag: String) -> PackedStringArray:
	var t := PackedStringArray()
	t.resize(n)
	t.fill(tag)
	return t


## Record for a finished (or cracked) Cut. `target_local` is the target in the local frame,
## `result` the CutMinigame result whose geometry (cut_poly, score_poly, flaws, cracks) is in the
## sheet frame; it is brought into the local frame with the inverse of sheet_xform.
static func from_cut(piece_id_in: int, target_local: PackedVector2Array, xform: Transform2D, sheet: String, result: Dictionary, glass_in: Dictionary = {}) -> PieceInstance:
	var pi := PieceInstance.new()
	pi.piece_id = piece_id_in
	pi.number = piece_id_in + 1
	pi.instance_id = String(result.get("instance_id", "")) if String(result.get("instance_id", "")) != "" else new_id()
	var cracked := bool(result.get("cracked", false))
	pi.status = "cracked" if cracked else "cut"
	pi.target_poly = target_local.duplicate()
	pi.sheet_id = sheet
	pi.sheet_xform = xform
	pi.allowance = float(result.get("allowance", GRIND_ALLOWANCE))
	var inv := xform.affine_inverse()
	var sp: PackedVector2Array = result.get("score_poly", PackedVector2Array())
	pi.score_poly = inv * sp if sp.size() >= 3 else score_from_target(target_local, pi.allowance)
	var cp: PackedVector2Array = result.get("cut_poly", PackedVector2Array())
	pi.cut_poly = inv * cp if cp.size() >= 3 else target_local.duplicate()
	var tags: PackedStringArray = PackedStringArray(result.get("edge_tags", PackedStringArray()))
	pi.edge_tags = tags if tags.size() == pi.cut_poly.size() else _tags(pi.cut_poly.size(), "scored")
	pi.current_poly = pi.cut_poly.duplicate()
	for f in result.get("flaws", []):
		var d: Dictionary = (f as Dictionary).duplicate()
		if d.get("pos") is Vector2:
			d["pos"] = inv * (d["pos"] as Vector2)
		pi.flaws.append(d)
	for c in result.get("cracks", []):
		pi.cracks.append(inv * (c as PackedVector2Array))
	pi.glass = glass_in.duplicate()
	for k in ["grade", "total", "accuracy", "undercut_frac", "proud_frac", "undercut_flaws", "repaired",
			"repair_quality", "stock_cracks", "simple", "relief_count", "perfect"]:
		if result.has(k):
			pi.cut[k] = result[k]
	return pi


# --- queries ---------------------------------------------------------------------------------------

func flaws_of(type: String) -> Array:
	return flaws.filter(func(f: Dictionary) -> bool: return String(f.get("type", "")) == type)


## Total length of cut_poly edges tagged `tag` (inches).
func tagged_length(tag: String) -> float:
	var l := 0.0
	var n := cut_poly.size()
	for i in mini(n, edge_tags.size()):
		if edge_tags[i] == tag:
			l += cut_poly[i].distance_to(cut_poly[(i + 1) % n])
	return l


func area() -> float:
	return absf(ScoreLine.signed_area(current_poly))


## Current shape in the sheet frame (for drawing on the sheet).
func current_on_sheet() -> PackedVector2Array:
	return sheet_xform * current_poly


# --- save / load ---------------------------------------------------------------------------------

static func _pts(poly: PackedVector2Array) -> Array:
	var out: Array = []
	for p in poly:
		out.append([snappedf(p.x, 0.0001), snappedf(p.y, 0.0001)])
	return out


static func _poly(v: Variant) -> PackedVector2Array:
	var out := PackedVector2Array()
	if v is Array:
		for p in v:
			if p is Array and p.size() >= 2:
				out.append(Vector2(float(p[0]), float(p[1])))
	return out


static func _xf_arr(x: Transform2D) -> Array:
	return [x.x.x, x.x.y, x.y.x, x.y.y, x.origin.x, x.origin.y]


static func _xf(v: Variant) -> Transform2D:
	if v is Array and v.size() == 6:
		return Transform2D(Vector2(float(v[0]), float(v[1])), Vector2(float(v[2]), float(v[3])), Vector2(float(v[4]), float(v[5])))
	return Transform2D.IDENTITY


## JSON-safe value: Vector2 -> [x, y], Color -> "#rrggbbaa", polygons -> point lists.
static func _plain(v: Variant) -> Variant:
	if v is Vector2:
		return [v.x, v.y]
	if v is Color:
		return "#" + (v as Color).to_html(true)
	if v is PackedVector2Array:
		return _pts(v)
	if v is Dictionary:
		var d := {}
		for k in v:
			d[k] = _plain(v[k])
		return d
	if v is Array:
		return (v as Array).map(func(x: Variant) -> Variant: return _plain(x))
	return v


func to_dict() -> Dictionary:
	var fl: Array = []
	for f in flaws:
		fl.append(_plain(f))
	var cr: Array = []
	for c in cracks:
		cr.append(_pts(c))
	return {
		"format": FORMAT, "piece_id": piece_id, "number": number, "instance_id": instance_id, "status": status,
		"target_poly": _pts(target_poly), "score_poly": _pts(score_poly), "allowance": allowance,
		"sheet_id": sheet_id, "sheet_xform": _xf_arr(sheet_xform), "cut_poly": _pts(cut_poly),
		"edge_tags": Array(edge_tags), "current_poly": _pts(current_poly), "flaws": fl, "cracks": cr,
		"panel_xform": _xf_arr(panel_xform), "flipped": flipped, "foil": _plain(foil), "glass": _plain(glass),
		"cut": _plain(cut),
	}


static func from_dict(d: Dictionary) -> PieceInstance:
	var pi := PieceInstance.new()
	pi.piece_id = int(d.get("piece_id", -1))
	pi.number = int(d.get("number", pi.piece_id + 1))
	pi.instance_id = str(d.get("instance_id", new_id()))
	pi.status = str(d.get("status", "cut"))
	pi.target_poly = _poly(d.get("target_poly"))
	pi.score_poly = _poly(d.get("score_poly"))
	pi.allowance = float(d.get("allowance", GRIND_ALLOWANCE))
	pi.sheet_id = str(d.get("sheet_id", ""))
	pi.sheet_xform = _xf(d.get("sheet_xform"))
	pi.cut_poly = _poly(d.get("cut_poly"))
	pi.current_poly = _poly(d.get("current_poly"))
	if pi.cut_poly.size() < 3:
		pi.cut_poly = pi.target_poly.duplicate()
	if pi.current_poly.size() < 3:
		pi.current_poly = pi.cut_poly.duplicate()
	var tags := PackedStringArray()
	for t in d.get("edge_tags", []):
		tags.append(str(t))
	pi.edge_tags = tags if tags.size() == pi.cut_poly.size() else _tags(pi.cut_poly.size(), "scored")
	for f in d.get("flaws", []):
		if f is Dictionary:
			var x: Dictionary = (f as Dictionary).duplicate()
			if x.get("pos") is Array and (x["pos"] as Array).size() == 2:
				x["pos"] = Vector2(float(x["pos"][0]), float(x["pos"][1]))
			pi.flaws.append(x)
	for c in d.get("cracks", []):
		var cp := _poly(c)
		if cp.size() >= 2:
			pi.cracks.append(cp)
	pi.panel_xform = _xf(d.get("panel_xform"))
	pi.flipped = bool(d.get("flipped", false))
	pi.foil = d.get("foil", []) if d.get("foil") is Array else []
	if d.get("glass") is Dictionary:
		pi.glass = (d["glass"] as Dictionary).duplicate()
		if pi.glass.get("color") is String:
			pi.glass["color"] = Color.from_string(String(pi.glass["color"]), Color("a9cbe0"))
	if d.get("cut") is Dictionary:
		pi.cut = (d["cut"] as Dictionary).duplicate()
	return pi


## {piece index: PieceInstance} (+ optional waste list) -> JSON-safe Array for ProjectData.
static func pack(live: Dictionary, waste: Array = []) -> Array:
	var out: Array = []
	var keys := live.keys()
	keys.sort()
	for k in keys:
		out.append((live[k] as PieceInstance).to_dict())
	for w in waste:
		var d := (w as PieceInstance).to_dict()
		d["status"] = "waste"
		out.append(d)
	return out


## Inverse of pack: {"live": {piece index: PieceInstance}, "waste": [PieceInstance]}.
## Anything that is not a valid record is skipped, so old or odd files load with none.
static func unpack(data: Variant) -> Dictionary:
	var live := {}
	var waste: Array = []
	if data is Array:
		for d in data:
			if not d is Dictionary or int((d as Dictionary).get("piece_id", -1)) < 0:
				continue
			var pi := from_dict(d)
			if pi.status == "waste":
				waste.append(pi)
			else:
				live[pi.piece_id] = pi
	return {"live": live, "waste": waste}
