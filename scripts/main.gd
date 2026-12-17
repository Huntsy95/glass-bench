extends Control
## Builds the app window: step bar, tool rack, design canvas and side panel.

var ACCENT := Color("f2b84b")
var INK := Color("0e1117")
var PANEL := Color("2b3242")
var PANEL_DARK := Color("1f2430")
var BUTTON := Color("3a4357")
var BUTTON_HOVER := Color("46506a")
var TEXT := Color("eef1f6")
var TEXT_DIM := Color("a9b3c4")
## The one UI font (CAD look). Other fonts were dropped.
const UI_FONT_PATH := "res://assets/fonts/SpaceGrotesk.ttf"

const STEPS := ["Design", "Glass", "Pattern", "Layout", "Cut", "Grind & foil", "Foil", "Solder", "Finish"]
const STEP_PATTERN := 2  ## no tab of its own any more: Print pattern is a pop-out window on Glass
## Steps with no tab: Pattern lives on Glass, Cut happens on the Layout bench (Layout & cut).
const STEP_LAYOUT := 3
const STEP_CUT := 4  ## Cut and every step after it are Artisan-only (bench work)...
const HIDDEN_STEPS := [2, 4, 6]  ## STEP_PATTERN, STEP_CUT, STEP_FOIL
const STEP_GRIND := 5  ## Grind & foil: grind a piece, then foil it right there
const STEP_FOIL := 6  ## no tab of its own: foiling happens on the Grind & foil tab
const STEP_FINISH := 8  ## ...except Finish, which Designer mode opens for hardware design only.
const MODES := ["designer", "artisan"]
const CUT_SCENE := "res://scenes/game/cut_minigame.tscn"
const EDGE_SCENE := "res://scenes/game/edge_run.tscn"
## Grind / Foil / Solder share the Edge Run minigame, one skin each. Grind & foil runs both skins.
const EDGE_STEPS := {5: "grind", 6: "foil", 7: "solder"}
const EDGE_MODES := {5: ["grind", "foil"], 6: ["grind", "foil"], 7: ["solder"]}
const GALLERY_SCENE := "res://scenes/gallery/gallery_view.tscn"
const BENCH3D_SCENE := "res://scenes/workspace3d/workspace_3d.tscn"
## Grind / Foil / Solder / Finish placeholders: [icon glyph, what the minigame will be].
const STEP_SOON := {
	5: ["◎", "Grind every edge smooth on the grinder, then wrap the piece in copper foil right away: keep it on the pattern line, centre the tape, burnish it flat."],
	6: ["▤", "Wrap each piece in copper foil: centre the tape on the edge, crimp and burnish it flat with no gaps."],
	7: ["♨", "Tack the panel, then run smooth, domed solder beads along every seam at the right iron heat."],
}
var SB_ON := Color("3e8ed0")
var TEXT_ON_ACCENT := Color("0e1117")
var TEXT_DISABLED := Color("6b7385")
var DISABLED_BORDER := Color("3a4357")
var SB_OFF := Color("232836")
var FRAME_COLOR := Color("23262d")
var STATUS_COLOR := Color("161a22")
const Themes := preload("res://scripts/themes.gd")
const Commands := preload("res://scripts/commands.gd")
const Coord := preload("res://scripts/coord_input.gd")
const PE := preload("res://scripts/export/pattern_export.gd")
const PiecesLib := preload("res://scripts/pieces.gd")
const CMD_INPUT_START := "0123456789.-@("
const SETTINGS_PATH := "user://settings.cfg"
## (The typed-math help moved out of the Properties dock; the F1 keyboard map covers it.)
const CONTROLS_TEXT := """[b]Selecting[/b]
Click a shape to select it. Shift or Ctrl click adds or removes.
Drag RIGHT on empty paper: window select (blue). Only shapes fully inside.
Drag LEFT on empty paper: crossing select (green dashed). Anything it touches.
Ctrl+A selects all. Esc clears the selection, or backs out of a tool.
Drag a selected shape to move it. Drag a white handle to reshape.

[b]Drawing[/b]  (tools stay on until Esc)
V pointer (select) · L line · A arc (start, end, point on arc) · C circle · B rectangle · S spline · N polygon
Line + menu: two-point (one segment), polyline (segments until Enter, Esc or right click), angle and length (type the angle, then the length).
Spline + menu: fit points (the curve passes through your clicks) or control vertices (your clicks pull the curve).
More ways to draw are in each ribbon button's + menu (or right-click the button):
Arc: 3-point, start-center-end, center-start-end · Circle: center-radius, center-diameter, 2-point, 3-point, tangent-tangent-radius
Rectangle: corner to corner, from center, rotated (base edge, then height), polygon. The button then shows the way you picked.
N polygon (POLYGON / POL): type the sides (3-64, Enter keeps the last), click the center, then I inscribed (corners on the circle) or C circumscribed (sides touch it), then click the radius: the cursor sets the size and the turn. Or type the radius (flat bottom edge). E at the center prompt: click two ends of one edge instead.

[b]Typed input[/b]  (any drawing or modify tool; type, then Enter or Space)
3,4 exact point · @2,1 relative to the last point · @12*2<45 length and angle (degrees, counter-clockwise from right)
12*2 a distance toward the cursor (circle: radius, offset: distance, polar: copies)
Math works: + - * / ( ) and fractions like 3/8 or 1+1/2 (Space commits, like Enter). Typed points skip snapping.
Backspace edits · Esc drops the text or the shape you are drawing (the tool stays), then Esc again leaves the tool

[b]Modify[/b]  (select first for Mirror, Rotate, Array, Polar)
T trim: click the part to cut away. Shift+click extends a line to the next edge (Extend is also in the Trim + menu).
M mirror: pick two points for the mirror line. Originals stay.
Q rotate: pick a pivot, then a point for the angle.
R array: pick a base point, then the spacing point. Columns and rows in the side panel.
P polar array: pick the center. Count in the side panel. Path array (Array + menu): click a line, arc or spline to copy along.
F fillet: click two lines (radius in the side panel). Chamfer (Fillet + menu): same, with a straight cut.
O offset: click a shape, then the side. Distance in the side panel.
K scale: pick the base point, then type a factor (2 or 12/8) or click: factor = distance from base in inches. RESCALE 1.5 scales the whole drawing and the panel size.

[b]Layers[/b]  (wrench next to the layer box in the ribbon, or LAYER / LA with no name)
One row per layer: drag the grip to reorder, click the dot to make it current (new shapes go there), the eye shows or hides it, the lock locks it (drawn, but not pickable), Cut toggles glass cut lines (off = reference, no pieces).
Weight draws lines at that width in inches (foil width scales with zoom). Pick a line type per layer. "Move selection here" reassigns the selected shapes.
LAYER name (LA) makes that layer current, creating it if it is missing. Reset to defaults (or RESETLAYERS) restores the stock layers and display colors and widths; Ctrl+Z undoes it.

[b]Properties[/b]  (left dock; the arrow collapses it)
Selection properties, tool options, the panel name and size, cut safety.

[b]View[/b]
Wheel zooms. Middle or right drag pans. Home or a double-click of the wheel (MMB×2) fits the panel.

[b]Ribbon[/b]  (one row above the canvas; hover a button for its name and key)
No tabs: the step bar (1 to 9) picks the tools. Design steps show drawing tools, Glass, Layout and Cut show glass tools. The ... button holds annotation and viewports (coming later).
The tiny letter in a button's top-left corner is its hotkey. Drag a button to move it within its group, or a group's grip to move the group (Reset ribbon layout in settings).
Buttons with a small + have more options: click the + or right-click the button, then pick one. The button keeps showing your pick.
Ctrl+0 or the arrow at the top right minimizes the ribbon and brings it back (same spot either way).

[b]Canvas overlay[/b]  (translucent, over the bottom edge of the canvas)
Bottom right: cursor X Y (plus L and angle while drawing), the toggles below, the current layer and the clock.
F7 or G grid (G cycles square, hex, polar; Shift+G off) · F9 grid snap
F8 ortho (lock to horizontal or vertical) · F3 object snaps (pick kinds with the arrow)
F4 or the chart button at the right end: panel stats over the canvas's top-left corner
X origin and axes · H show or hide the traced photo · F6 piece fill · F12 cursor readout (HUD) · F10 cycle theme
F1 keyboard overlay: hold F1 to peek, double-tap F1 to keep it open (Esc, F1 or a click closes it; Full list shows this text)
Gear icon (top right): settings for theme, custom color, grid, snaps, command line and clock.

[b]Command line[/b]  (bottom left, one row; Ctrl+9 or the CMD button toggles it; when on, letters type into it instead of firing hotkeys)
The row shows the tool prompt and your typed text; when idle it shows the last result (a measurement, "Saved 2 pages") or a hint.
F2 or the small arrow at its left opens the history above it (8 lines, scroll for more).
Type a command, then Enter or Space. Empty Enter repeats the last command. Esc clears the text.
LINE L · PLINE PL · ARC A · CIRCLE C · RECTANGLE REC RECTANG BOX B · SPLINE SPL · SPLINECV CV · TRIM TR T · EXTEND EX · MIRROR MI M · ROTATE RO Q
POLYGON POL · ARRAY AR R · POLAR P · OFFSET O · SCALE SC K · RESCALE factor · LAYER LA name · SELECT V · ERASE E DELETE · UNDO U · REDO · ZOOM Z (fits the panel)
GRID · SNAP · ORTHO · OSNAP · AXES · FILL (toggle, or add ON / OFF) · THEME name · HELP ?
While a tool is active, 3,4 or @12<45 typed there is a point; Enter places it.

[b]Files[/b]
Icons at the top right: Ctrl+N new · Ctrl+O open · Ctrl+S save · Ctrl+Shift+S save as · Ctrl+P export (print pattern)
Delete or Backspace (or the trash button) removes the selection"""

var canvas: DesignCanvas
var status: Label
var cmdline_on := true
var cmd_panel: Control
var cmd_buf := ""
var cmd_last := ""
var cmd_prompt := "Command:"
var cmd_history: Array[String] = []
var cmd_prompt_label: Label
var cmd_input_label: Label
## Canvas overlay (HUD): the command row and its history hug the bottom-left edge,
## the coordinate / toggle / clock cluster hugs the bottom-right edge.
var hud_layer: Control
var cmd_box: VBoxContainer
var cmd_hist_panel: PanelContainer
var cmd_hist_text: RichTextLabel
var cmd_expand_button: Button
var cmd_hint_label: Label
var cmd_expanded := false
var status_cluster: PanelContainer
var status_float: Label
var layer_label: Label
var clock_24h := false
const CMD_HIST_LINES := 8
const CMD_HINT := "Type a command: L, TR, MI…   F1 keys · F2 history"
## F1 keyboard overlay over a dimmed, blurred app.
var kb_overlay: KeyboardOverlay
var pet_town: PetTown
var pet_town_view: PetTownView
var blur_backdrop: ColorRect
var _blur_tween: Tween
var backdrop_amount := 0.0
var settings_button: Button
var settings_panel: PopupPanel
var cursor_label: Label
var info_panel: InfoPanel
var sb_buttons := {}
var grid_menu: PopupMenu
var osnap_menu: PopupMenu
var last_grid := "square"
var controls_dialog: AcceptDialog
var opt_box: VBoxContainer
var opt_rows := {}
var layer_manager: LayerManager  ## layer flyout, built on first open_layer_manager()
var stats_overlay: StatsOverlay  ## F4 panel stats over the canvas's top-left corner
var props_dock: PanelContainer  ## left Properties dock (selection, tool options, panel)
var props_scroll: ScrollContainer
var props_collapse: Button
var float_layer: Control  ## full-window layer for floating side panels (PanelMover)
var props_mover: PanelMover  ## Properties dock: move / dock / resize / hide
var guide_mover: PanelMover  ## Trace guides pop-out window
var pattern_mover: PanelMover  ## Print pattern pop-out window (Glass step)
var side_mover: PanelMover  ## step panel (Glass, Pattern, Layout...): one saved state per step
var side_scroll: ScrollContainer  ## right panel: step cards (hidden on the Design step)
var dock_content: VBoxContainer
var width_spin: SpinBox
var panel_shape_opt: OptionButton
const PANEL_SHAPE_NAMES := ["Auto", "Rectangle (border is a cut)", "Design outline"]
var height_spin: SpinBox
var name_edit: LineEdit
var tool_buttons := {}
var ribbon: Ribbon
var clock_label: Label
var now_playing: NowPlaying
var clock_timer: Timer
var current_path := ""
var library: Array[Dictionary] = []
var ui_font: Font
var theme_id := "workshop"
const font_size := 14
var bg_rect: ColorRect
var custom_color := Themes.CUSTOM_DEFAULT
var custom_dark := true
var custom_popup: PopupPanel
var custom_picker: ColorPicker
var custom_dark_check: CheckButton
var step := 0
var step_buttons: Array[Button] = []
var ribbon_restore: Button
var file_buttons := {}  # icon id -> Button (New, Open, Save, Save as, Export)
const FILE_BUTTONS := [
	["new_file", "New", "New panel (Ctrl+N)", "_on_new"],
	["open", "Open", "Open a project (Ctrl+O)", "_on_open"],
	["save", "Save", "Save the project (Ctrl+S)", "_on_save"],
	["save_as", "Save as", "Save as a new file (Ctrl+Shift+S)", "_on_save_as"],
	["export", "Export", "Print pattern: PDF or SVG (Ctrl+P)", "_on_export"],
]
var side_title: Label
var design_nodes: Array[Control] = []
var glass_card: Control
var picker: GlassPicker
var shop: ShopState  ## owned stock (user://shop.json): what the Glass list marks as owned
var pattern_card: Control
var pat := {}
var photo_card: Control
var photo_ui := {}
var _photo_syncing := false
var guide_card: Control
var guide_ui := {}
var guide_card_open := false
var _pattern_placed := false
var _guide_placed := false  ## first open put the guide window at the canvas's top-left
var _guide_syncing := false
var new_dialog: ConfirmationDialog
var mode := "designer"  ## "designer" (plan and buy) or "artisan" (bench work: cut, grind, foil, solder)
var mode_pill: Button
var canvas_frame: PanelContainer
var layout_view: LayoutView
var layout_card: Control
var layout_info: Label
var cut_card: Control
var cut_list: VBoxContainer
var cut_progress: Label
var cut_game: CutMinigame
var gallery: GalleryView  ## full-window preview render, null when closed
var bench3d: Control  ## docked 3D preview window (BenchPreview) on the canvas, null when hidden
var cut_piece := -1
var cut_done_box: VBoxContainer  ## "Job complete" card contents (Cut step)
var cut_summary := {}  ## last JobSummary + Accolades.evaluate shown on the Job complete card
## Cut results per piece index: {grade, total, cracked}. In memory only for now: ProjectData has no
## free-form field, so they are not saved with the project file.
var cut_results := {}
## The physical pieces (PieceInstance, scripts/game/piece_instance.gd): {piece index: live record}.
## Cut creates them; Grind / Fit / Foil & Solder / Finish read and write the same record. Use
## piece_instance(i) to get one (it fills a design-shaped record if the piece was never cut).
## Saved with the project (ProjectData.piece_instances); older files load with none.
var piece_instances := {}
var piece_waste: Array = []   ## replaced records (a recut makes a new instance)
## Blowouts that ran into the stock, not the piece: [{glass_id, sheet, stock_id, crack (sheet frame)}].
## GlassStock.crack_stock splits / shrinks an offcut along one.
var stock_damage: Array = []
var _cut_ctx := {}            ## the piece being cut: {target, xform, sheet_id, glass}
var edge_card: Control  ## Grind / Foil / Solder queue card
var edge_list: VBoxContainer
var edge_progress: Label
var edge_hint: Label
var edge_game: EdgeRun
var edge_piece := -1
## Edge Run results: {"grind" | "foil" | "solder": {piece index: result}}. In memory only, like cut_results.
var edge_results := {}
var soon_card: Control
var soon_icon: Label
var soon_text: Label
var finish_view: FinishView
var finish_card: Control
var finish_info: Label
var overlay_active := false  ## true while a full-window minigame owns the keyboard
var cut_hint: Label  ## Cut card hint: points at the next piece to start, or says what is missing
var tutorial: Tutorial  ## first-run tour overlay (scripts/ui/tutorial.gd)
var tour_button: Button  ## header "?" : tour and glass terms
var tour_menu: PopupMenu


func _ready() -> void:
	Sfx.install(self)  # game-feel: click / toggle / popup sounds and minigame cues (scripts/audio/sfx.gd)
	Juice.install(self)  # hover lift, press squash, step pill, popup pop (scripts/ui/juice.gd)
	Tuning.install(self)  # Ctrl+Shift+D debug tuning menu, debug builds / --dev only (scripts/debug/tuning_menu.gd)
	if not _under_test():
		Themes.unlocked = PetTown.load_saved().unlocked_themes()  # pet town themes must exist before the saved one loads
	theme_id = _load_theme_id()
	custom_color = Color.from_string(_load_setting("custom_color", Themes.CUSTOM_DEFAULT.to_html(false)), Themes.CUSTOM_DEFAULT)
	custom_dark = _load_setting("custom_dark", "true") == "true"
	ui_font = load(UI_FONT_PATH) if ResourceLoader.exists(UI_FONT_PATH) else null
	cmdline_on = _load_setting("cmdline", "true") == "true"
	clock_24h = _load_setting("clock_24h", "false") == "true"
	mode = _load_setting("mode", "designer")
	if not MODES.has(mode):
		mode = "designer"
	_read_palette(_theme_dict(theme_id))
	theme = _build_theme()
	library = GlassLibrary.load_all()
	_build_ui()
	# grid step: saved user value wins; new installs get the 1/2 in default
	_default_size(canvas.project)
	canvas.grid_step_in = clampf(float(_load_setting("grid_step", str(DesignCanvas.DEFAULT_GRID_STEP_IN))), 0.0625, 2.0)
	canvas.status_changed.connect(_on_status)
	canvas.shapes_changed.connect(_refresh_counts)
	canvas.shapes_changed.connect(_sync_fields)
	canvas.cursor_moved.connect(_on_cursor_moved)
	canvas.option_changed.connect(_on_option_changed)
	canvas.tool_changed.connect(_on_tool_changed)
	canvas.layer_list_changed.connect(_rebuild_layers_ui)
	canvas.apply_theme(_theme_dict(theme_id))
	if canvas.has_signal("measured"):
		canvas.measured.connect(func(t: String) -> void: _set_status(t); _cmd_log(t))
	canvas.set_tool("select")
	tool_buttons["select"].button_pressed = true
	_setup_cursors()
	_refresh_counts()
	_rebuild_layers_ui()
	set_mode(mode, false)
	stats_overlay.setup(canvas)
	set_stats_overlay(_load_setting("stats_overlay", "false") == "true", false)
	if DisplayServer.get_name() != "headless":
		get_window().min_size = Vector2i(1280, 720)
	await get_tree().process_frame
	canvas.reset_view()
	if _load_setting("bench_preview", "true") == "true":
		set_bench_preview(true, false)
	if TitleScreen.wants_title():
		show_title()
	elif wants_tutorial_offer():
		tutorial.offer()


const TITLE_SCENE := "res://scenes/title/title_screen.tscn"
var title_screen: TitleScreen  ## launch title overlay (scripts/title/title_screen.gd), null once closed


## Shows the title screen over the app. Closing it (any menu choice but Tutorial) offers the
## first-run tour the same way a plain launch used to.
func show_title() -> TitleScreen:
	if is_instance_valid(title_screen):
		return title_screen
	title_screen = (load(TITLE_SCENE) as PackedScene).instantiate() as TitleScreen
	title_screen.setup(self)
	title_screen.closed.connect(func(id: String) -> void:
		title_screen = null
		if id != "tutorial" and wants_tutorial_offer():
			tutorial.offer())
	add_child(title_screen)
	return title_screen


## Opens a project file directly (title screen Continue). Returns false if it can't be read.
func open_project_path(path: String) -> bool:
	var p := ProjectData.load_from(path)
	if p == null:
		_set_status("Could not open %s" % path)
		return false
	current_path = path
	canvas.load_project(p)
	_reset_session()
	var pk := PieceInstance.unpack(p.get("piece_instances") if "piece_instances" in p else [])
	piece_instances = pk.live
	piece_waste = pk.waste
	_sync_fields()
	_save_setting("last_project", path)
	var warn := ""
	if canvas.photo != null and canvas.photo.missing:
		warn = ". Warning: photo file not found (%s), its position is kept" % canvas.photo.path
	_set_status("Opened %s%s" % [path.get_file(), warn])
	return true


## First launch offers the tour (not in headless runs or test / screenshot scripts).
func wants_tutorial_offer() -> bool:
	return not Tutorial.is_done() and DisplayServer.get_name() != "headless" and not OS.get_cmdline_args().has("--script")


func start_tutorial(at := 0) -> Tutorial:
	if tutorial.active and not tutorial.offering:
		tutorial.go_to(at)
	else:
		tutorial.start(at)
	return tutorial


func open_glossary() -> PopupPanel:
	return tutorial.open_glossary()


func _open_tour_menu() -> void:
	var r := Rect2(tour_button.get_screen_position(), tour_button.size)
	tour_menu.popup(Rect2i(Vector2i(int(r.position.x), int(r.end.y) + 4), Vector2i.ZERO))


# ---------- theme ----------

func _load_setting(key: String, fallback: String) -> String:
	var cf := ConfigFile.new()
	if cf.load(SETTINGS_PATH) == OK:
		return String(cf.get_value("ui", key, fallback))
	return fallback


func _save_setting(key: String, value: String) -> void:
	var cf := ConfigFile.new()
	cf.load(SETTINGS_PATH)
	cf.set_value("ui", key, value)
	cf.save(SETTINGS_PATH)
	if key == "clock_24h":
		clock_24h = value == "true"
		if clock_label:
			_update_clock()


func _load_theme_id() -> String:
	var cf := ConfigFile.new()
	if cf.load(SETTINGS_PATH) == OK:
		return Themes.get_theme(String(cf.get_value("ui", "theme", "workshop")))["id"]
	return "workshop"


func _read_palette(t: Dictionary) -> void:
	ACCENT = t["accent"]
	INK = t["ink"]
	PANEL = t["panel"]
	PANEL_DARK = t["panel_dark"]
	BUTTON = t["button"]
	BUTTON_HOVER = t["button_hover"]
	TEXT = t["text"]
	TEXT_DIM = t["text_dim"]
	TEXT_DISABLED = t["text_disabled"]
	DISABLED_BORDER = t["disabled_border"]
	TEXT_ON_ACCENT = t["text_on_accent"]
	SB_OFF = t["sb_off"]
	SB_ON = t["sb_on"]
	FRAME_COLOR = t["canvas_frame"]
	STATUS_COLOR = t["status_bar"]


func _theme_dict(id: String) -> Dictionary:
	if id == "custom":
		return Themes.make_custom(custom_color, custom_dark)
	return Themes.get_theme(id)


func apply_theme(id: String, persist := true) -> void:
	var t := _theme_dict(id)
	theme_id = t["id"]
	_read_palette(t)
	theme = _build_theme()
	if bg_rect:
		bg_rect.color = PANEL_DARK
	_cmd_refresh()
	if canvas:
		canvas.apply_theme(t)
		_rebuild_layers_ui()
	if persist:
		_persist_theme()
	if theme_id != "custom" and custom_popup:
		custom_popup.hide()
	if settings_panel and settings_panel.visible and settings_panel.has_method("refresh"):
		settings_panel.call("refresh")
	if kb_overlay:
		kb_overlay.queue_redraw()


func _persist_theme() -> void:
	var cf := ConfigFile.new()
	cf.load(SETTINGS_PATH)
	cf.set_value("ui", "theme", theme_id)
	cf.set_value("ui", "custom_color", custom_color.to_html(false))
	cf.set_value("ui", "custom_dark", "true" if custom_dark else "false")
	cf.save(SETTINGS_PATH)


func _choose_theme(id: String) -> void:
	apply_theme(id)
	if id == "custom":
		_open_custom_popup()


func _ensure_custom_popup() -> void:
	if custom_popup:
		return
	custom_popup = PopupPanel.new()
	var v := VBoxContainer.new()
	custom_picker = ColorPicker.new()
	custom_picker.picker_shape = ColorPicker.SHAPE_HSV_WHEEL
	custom_picker.edit_alpha = false
	custom_picker.sliders_visible = false
	custom_picker.presets_visible = false
	custom_picker.color_modes_visible = false
	custom_picker.can_add_swatches = false
	custom_picker.hex_visible = false
	custom_picker.color_changed.connect(func(c: Color) -> void:
		custom_color = c
		apply_theme("custom", false))
	v.add_child(custom_picker)
	custom_dark_check = CheckButton.new()
	custom_dark_check.text = "Dark"
	custom_dark_check.focus_mode = Control.FOCUS_NONE
	custom_dark_check.toggled.connect(func(on: bool) -> void:
		custom_dark = on
		apply_theme("custom", false))
	v.add_child(custom_dark_check)
	custom_popup.add_child(v)
	custom_popup.popup_hide.connect(_persist_theme)
	add_child(custom_popup)


## Public: switch to the custom theme and open its color picker (used by the settings popover).
func open_custom_theme() -> void:
	if theme_id != "custom":
		apply_theme("custom")
	_open_custom_popup()


func _open_custom_popup() -> void:
	_ensure_custom_popup()
	custom_picker.color = custom_color
	custom_dark_check.set_pressed_no_signal(custom_dark)
	var anchor: Control = settings_button if settings_button else self
	var pos := Vector2i(anchor.get_screen_position()) + Vector2i(-260, int(anchor.size.y) + 4)
	pos.x = maxi(pos.x, 8)
	custom_popup.reset_size()
	custom_popup.popup(Rect2i(pos, Vector2i.ZERO))


func _cycle_theme() -> void:
	var ids := Themes.ids()
	apply_theme(ids[(ids.find(theme_id) + 1) % ids.size()])


func _box(bg: Color, border := INK, width := 3, shadow := 0, margin := 8) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(width)
	sb.set_content_margin_all(margin)
	if shadow > 0:
		sb.shadow_color = INK
		sb.shadow_size = 1
		sb.shadow_offset = Vector2(shadow, shadow)
	return sb


## 14 px round slider grabber: ink ring, theme fill, accent dot.
func _grabber_icon(fill: Color, dot: Color) -> ImageTexture:
	var img := Image.create(14, 14, false, Image.FORMAT_RGBA8)
	for y in 14:
		for x in 14:
			var d := Vector2(x + 0.5, y + 0.5).distance_to(Vector2(7, 7))
			var c := Color(0, 0, 0, 0)
			if d <= 7.0:
				c = INK
			if d <= 5.4:
				c = fill
			if d <= 2.4:
				c = dot
			img.set_pixel(x, y, c)
	return ImageTexture.create_from_image(img)


func _build_theme() -> Theme:
	var t := Theme.new()
	t.default_font_size = font_size
	if ui_font:
		t.default_font = ui_font
	t.set_stylebox("panel", "PanelContainer", _box(PANEL, INK, 3, 4))
	t.set_stylebox("normal", "Button", _box(BUTTON, INK, 3, 3))
	t.set_stylebox("hover", "Button", _box(BUTTON_HOVER, INK, 3, 3))
	t.set_stylebox("pressed", "Button", _box(ACCENT, INK, 3, 1))
	t.set_stylebox("hover_pressed", "Button", _box(ACCENT, INK, 3, 1))
	t.set_stylebox("disabled", "Button", _box(PANEL_DARK, DISABLED_BORDER, 2))
	t.set_stylebox("focus", "Button", _box(Color(0, 0, 0, 0), ACCENT, 2))
	t.set_color("font_color", "Button", TEXT)
	t.set_color("font_hover_color", "Button", TEXT)
	t.set_color("font_pressed_color", "Button", TEXT_ON_ACCENT)
	t.set_color("font_hover_pressed_color", "Button", TEXT_ON_ACCENT)
	t.set_color("font_disabled_color", "Button", TEXT_DISABLED)
	t.set_color("font_color", "Label", TEXT)
	for type in ["LineEdit", "SpinBox", "OptionButton"]:
		t.set_stylebox("normal", type, _box(PANEL_DARK, INK, 2))
	t.set_stylebox("normal", "OptionButton", _box(BUTTON, INK, 3, 2))
	t.set_stylebox("hover", "OptionButton", _box(BUTTON_HOVER, INK, 3, 2))
	t.set_stylebox("pressed", "OptionButton", _box(BUTTON_HOVER, INK, 3, 2))
	t.set_type_variation("StatusToggle", "Button")
	t.set_stylebox("normal", "StatusToggle", _box(SB_OFF, INK, 2, 0, 4))
	t.set_stylebox("hover", "StatusToggle", _box(BUTTON_HOVER, INK, 2, 0, 4))
	t.set_stylebox("pressed", "StatusToggle", _box(SB_ON, INK, 2, 0, 4))
	t.set_stylebox("hover_pressed", "StatusToggle", _box(SB_ON.lightened(0.15), INK, 2, 0, 4))
	t.set_stylebox("focus", "StatusToggle", StyleBoxEmpty.new())
	t.set_color("font_pressed_color", "StatusToggle", TEXT)
	t.set_color("font_hover_pressed_color", "StatusToggle", TEXT)
	t.set_font_size("font_size", "StatusToggle", 12 if font_size < 18 else 16)
	for type in ["LineEdit", "OptionButton"]:
		for c in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color"]:
			if type == "OptionButton" or c == "font_color":
				t.set_color(c, type, TEXT)
	t.set_color("caret_color", "LineEdit", TEXT)
	t.set_color("font_placeholder_color", "LineEdit", Color(TEXT_DIM, 0.8))
	# Sliders: themed track, accent fill and a ringed grabber instead of Godot's grey default.
	var track := _box(PANEL_DARK, INK, 2, 0, 0)
	track.content_margin_top = 3
	track.content_margin_bottom = 3
	track.set_corner_radius_all(3)
	for type in ["HSlider", "VSlider"]:
		t.set_stylebox("slider", type, track)
		var fill := track.duplicate() as StyleBoxFlat
		fill.bg_color = ACCENT
		t.set_stylebox("grabber_area", type, fill)
		var fill_hi := fill.duplicate() as StyleBoxFlat
		fill_hi.bg_color = ACCENT.lightened(0.15)
		t.set_stylebox("grabber_area_highlight", type, fill_hi)
		t.set_icon("grabber", type, _grabber_icon(BUTTON, ACCENT))
		t.set_icon("grabber_highlight", type, _grabber_icon(BUTTON_HOVER, ACCENT.lightened(0.15)))
	# FlatCheck: a CheckBox with no accent fill (settings lists), so pressed text keeps TEXT, not on-accent ink.
	t.set_type_variation("FlatCheck", "CheckBox")
	for st in ["normal", "pressed", "hover", "hover_pressed", "focus", "disabled"]:
		t.set_stylebox(st, "FlatCheck", StyleBoxEmpty.new())
	for c in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color"]:
		t.set_color(c, "FlatCheck", TEXT)
	t.set_color("font_disabled_color", "FlatCheck", TEXT_DISABLED)
	t.set_color("font_selected_color", "LineEdit", TEXT_ON_ACCENT)
	t.set_color("selection_color", "LineEdit", ACCENT)
	t.set_type_variation("DimLabel", "Label")
	t.set_color("font_color", "DimLabel", TEXT_DIM)
	t.set_type_variation("CanvasFrame", "PanelContainer")
	t.set_stylebox("panel", "CanvasFrame", _box(FRAME_COLOR, INK, 3, 4))
	# Canvas overlay: translucent panels and text toggles that sit on top of the drawing.
	t.set_type_variation("HudPanel", "PanelContainer")
	var hud := _box(Color(STATUS_COLOR, 0.64), Color(INK, 0.55), 1, 0, 0)
	hud.set_corner_radius_all(4)
	hud.content_margin_left = 6
	hud.content_margin_right = 6
	hud.content_margin_top = 2
	hud.content_margin_bottom = 2
	t.set_stylebox("panel", "HudPanel", hud)
	t.set_type_variation("HudToggle", "Button")
	var hn := _box(Color(0, 0, 0, 0), Color(0, 0, 0, 0), 0, 0, 0)
	hn.set_corner_radius_all(3)
	hn.content_margin_left = 4
	hn.content_margin_right = 4
	hn.content_margin_top = 1
	hn.content_margin_bottom = 1
	t.set_stylebox("normal", "HudToggle", hn)
	for pair in [["hover", Color(BUTTON_HOVER, 0.75)], ["pressed", Color(SB_ON, 0.8)], ["hover_pressed", Color(SB_ON.lightened(0.15), 0.9)]]:
		var hs: StyleBoxFlat = hn.duplicate()
		hs.bg_color = pair[1]
		t.set_stylebox(pair[0], "HudToggle", hs)
	t.set_stylebox("focus", "HudToggle", StyleBoxEmpty.new())
	t.set_color("font_color", "HudToggle", TEXT_DIM)
	t.set_color("font_hover_color", "HudToggle", TEXT)
	for c in ["font_pressed_color", "font_hover_pressed_color"]:
		t.set_color(c, "HudToggle", TEXT)
	t.set_font_size("font_size", "HudToggle", 11)
	t.set_constant("icon_max_width", "HudToggle", 14)
	t.set_type_variation("Card", "PanelContainer")
	t.set_stylebox("panel", "Card", _box(PANEL_DARK, INK, 3, 3, 6))
	t.set_type_variation("CardHeader", "Button")
	for st in ["normal", "pressed", "hover_pressed", "focus", "disabled"]:
		t.set_stylebox(st, "CardHeader", _box(Color(0, 0, 0, 0), Color(0, 0, 0, 0), 0, 0, 2))
	t.set_stylebox("hover", "CardHeader", _box(BUTTON_HOVER, INK, 2, 0, 2))
	t.set_color("font_hover_color", "CardHeader", TEXT)
	t.set_color("font_pressed_color", "CardHeader", TEXT)
	t.set_color("font_hover_pressed_color", "CardHeader", TEXT)
	t.set_color("font_color", "CardHeader", TEXT)
	t.set_type_variation("SmallButton", "Button")
	t.set_font_size("font_size", "SmallButton", maxi(12, font_size - 2))
	for st in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
		var sb: StyleBoxFlat = t.get_stylebox(st, "Button").duplicate()
		sb.content_margin_top = 3
		sb.content_margin_bottom = 3
		sb.content_margin_left = 8
		sb.content_margin_right = 8
		t.set_stylebox(st, "SmallButton", sb)
	# Compact header pieces: step buttons, icon buttons and a narrow option button.
	t.set_type_variation("StepButton", "Button")
	t.set_font_size("font_size", "StepButton", 13)
	for st in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
		var sb3: StyleBoxFlat = t.get_stylebox(st, "Button").duplicate()
		sb3.set_border_width_all(2)
		sb3.shadow_offset = Vector2(sb3.shadow_offset.x, sb3.shadow_offset.y).min(Vector2(2, 2))
		sb3.content_margin_top = 3
		sb3.content_margin_bottom = 3
		sb3.content_margin_left = 7
		sb3.content_margin_right = 7
		t.set_stylebox(st, "StepButton", sb3)
	t.set_type_variation("IconButton", "Button")
	t.set_stylebox("normal", "IconButton", _box(BUTTON, INK, 2, 2, 3))
	t.set_stylebox("hover", "IconButton", _box(BUTTON_HOVER, ACCENT, 2, 2, 3))
	t.set_stylebox("pressed", "IconButton", _box(ACCENT, INK, 2, 0, 3))
	t.set_stylebox("hover_pressed", "IconButton", _box(ACCENT.lightened(0.12), INK, 2, 0, 3))
	t.set_stylebox("focus", "IconButton", StyleBoxEmpty.new())
	t.set_constant("icon_max_width", "IconButton", 18)
	t.set_font_size("font_size", "IconButton", 12)
	t.set_type_variation("SmallOption", "OptionButton")
	t.set_font_size("font_size", "SmallOption", 13)
	t.set_constant("icon_max_width", "SmallOption", 16)
	for st in ["normal", "hover", "pressed"]:
		var sb4: StyleBoxFlat = t.get_stylebox(st, "OptionButton").duplicate()
		sb4.set_border_width_all(2)
		sb4.content_margin_top = 3
		sb4.content_margin_bottom = 3
		sb4.content_margin_left = 6
		t.set_stylebox(st, "SmallOption", sb4)
	t.set_type_variation("RibbonBar", "PanelContainer")
	t.set_stylebox("panel", "RibbonBar", _box(PANEL, INK, 2, 3, 3))
	t.set_type_variation("RibbonPanel", "PanelContainer")
	t.set_stylebox("panel", "RibbonPanel", _box(PANEL_DARK, INK, 2, 0, 3))
	t.set_type_variation("RibbonButton", "Button")
	t.set_stylebox("normal", "RibbonButton", _box(BUTTON, INK, 2, 1, 2))
	t.set_stylebox("hover", "RibbonButton", _box(BUTTON_HOVER, ACCENT, 2, 1, 2))
	t.set_stylebox("pressed", "RibbonButton", _box(ACCENT, INK, 2, 0, 2))
	t.set_stylebox("hover_pressed", "RibbonButton", _box(ACCENT.lightened(0.12), INK, 2, 0, 2))
	t.set_stylebox("disabled", "RibbonButton", _box(PANEL_DARK, DISABLED_BORDER, 2, 0, 2))
	t.set_stylebox("focus", "RibbonButton", StyleBoxEmpty.new())
	t.set_font_size("font_size", "RibbonButton", 15)
	t.set_constant("icon_max_width", "RibbonButton", 20)
	t.set_constant("h_separation", "RibbonButton", 4)
	t.set_type_variation("RibbonSoon", "RibbonButton")
	t.set_stylebox("normal", "RibbonSoon", _box(PANEL_DARK, DISABLED_BORDER, 2, 0, 2))
	t.set_stylebox("hover", "RibbonSoon", _box(PANEL_DARK, TEXT_DISABLED, 2, 0, 2))
	t.set_stylebox("pressed", "RibbonSoon", _box(PANEL_DARK, TEXT_DISABLED, 2, 0, 2))
	for c in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color"]:
		t.set_color(c, "RibbonSoon", TEXT_DIM)
	t.set_font_size("font_size", "RibbonSoon", 15)
	t.set_constant("icon_max_width", "RibbonSoon", 20)
	t.set_constant("h_separation", "RibbonSoon", 4)
	t.set_type_variation("RibbonTab", "Button")
	var tab_n := _box(SB_OFF, INK, 2, 0, 2)
	for sb in [tab_n]:
		sb.content_margin_left = 6
		sb.content_margin_right = 6
	t.set_stylebox("normal", "RibbonTab", tab_n)
	for pair in [["hover", BUTTON_HOVER], ["pressed", SB_ON], ["hover_pressed", SB_ON.lightened(0.15)]]:
		var sb2: StyleBoxFlat = tab_n.duplicate()
		sb2.bg_color = pair[1]
		t.set_stylebox(pair[0], "RibbonTab", sb2)
	t.set_stylebox("focus", "RibbonTab", StyleBoxEmpty.new())
	t.set_font_size("font_size", "RibbonTab", 12)
	t.set_constant("icon_max_width", "RibbonTab", 14)
	t.set_color("font_pressed_color", "RibbonTab", TEXT)
	t.set_color("font_hover_pressed_color", "RibbonTab", TEXT)
	t.set_color("default_color", "RichTextLabel", TEXT)
	t.set_stylebox("panel", "PopupMenu", _box(PANEL_DARK, INK, 2))
	t.set_stylebox("hover", "PopupMenu", _box(BUTTON_HOVER, BUTTON_HOVER, 0))
	for c in ["font_color", "font_hover_color", "font_accelerator_color"]:
		t.set_color(c, "PopupMenu", TEXT)
	t.set_color("font_separator_color", "PopupMenu", TEXT_DIM)
	t.set_stylebox("panel", "AcceptDialog", _box(PANEL, INK, 3))
	return t


# ---------- layout ----------

func _build_ui() -> void:
	bg_rect = ColorRect.new()
	bg_rect.color = PANEL_DARK
	bg_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg_rect)

	var root := VBoxContainer.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.offset_left = 8
	root.offset_top = 6
	root.offset_right = -8
	root.offset_bottom = -6
	root.add_theme_constant_override("separation", 6)
	add_child(root)

	root.add_child(_header())
	var top_holder := VBoxContainer.new()
	root.add_child(top_holder)

	var body := HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 10)
	root.add_child(body)
	var left_holder := VBoxContainer.new()
	body.add_child(left_holder)
	var right_holder := VBoxContainer.new()
	var bottom_holder := VBoxContainer.new()

	canvas_frame = PanelContainer.new()
	canvas_frame.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	canvas_frame.theme_type_variation = "CanvasFrame"
	canvas = DesignCanvas.new()
	canvas.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	canvas.size_flags_vertical = Control.SIZE_EXPAND_FILL
	canvas_frame.add_child(canvas)
	canvas_frame.size_flags_vertical = Control.SIZE_EXPAND_FILL
	canvas_frame.name = "CanvasFrame"
	# The command line and status toggles float over the canvas (no rows of their own).
	hud_layer = Control.new()
	hud_layer.name = "CanvasHud"
	hud_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	canvas_frame.add_child(hud_layer)
	hud_layer.add_child(_cmd_panel())
	hud_layer.add_child(_status_bar())
	stats_overlay = StatsOverlay.new()
	stats_overlay.visible = false
	hud_layer.add_child(stats_overlay)
	stats_overlay.minimum_size_changed.connect(_layout_hud)
	status_float = Label.new()
	status_float.theme_type_variation = "DimLabel"
	status_float.add_theme_font_size_override("font_size", 12)
	status_float.mouse_filter = Control.MOUSE_FILTER_IGNORE
	status_float.clip_text = true
	status_float.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	status_float.visible = false
	hud_layer.add_child(status_float)
	hud_layer.resized.connect(_layout_hud)
	status_cluster.minimum_size_changed.connect(_layout_hud)
	cmd_box.minimum_size_changed.connect(_layout_hud)
	body.add_child(canvas_frame)
	# Scrolls when the window is short, so a tall ribbon never pushes the canvas off screen.
	side_scroll = ScrollContainer.new()
	side_scroll.name = "SidePanel"
	side_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var side := _side_panel()
	side.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	side.size_flags_vertical = Control.SIZE_EXPAND_FILL
	side_scroll.add_child(side)
	side_scroll.visible = false  # the app opens on Design, whose cards live in the left dock
	body.add_child(side_scroll)
	body.add_child(_properties_dock())
	body.move_child(props_dock, left_holder.get_index() + 1)
	body.add_child(right_holder)
	root.add_child(bottom_holder)

	# Floating side panels sit on a full-window layer above the body row.
	float_layer = Control.new()
	float_layer.name = "FloatLayer"
	float_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	float_layer.top_level = true  # sized to the window, whatever size this node has
	add_child(float_layer)
	var fit_layer := func() -> void:
		float_layer.position = Vector2.ZERO
		float_layer.size = get_viewport_rect().size
	get_viewport().size_changed.connect(fit_layer)
	fit_layer.call()
	props_mover = PanelMover.new()
	props_mover.name = "PropsMover"
	add_child(props_mover)
	props_mover.setup(self, props_dock, props_dock.find_child("DockHead", true, false), float_layer, body, left_holder, right_holder)
	props_mover.slim = props_dock_collapsed
	props_mover.changed.connect(_sync_panel_button)
	guide_mover = PanelMover.new()
	guide_mover.name = "GuideMover"
	add_child(guide_mover)
	guide_mover.setup(self, guide_card, guide_card.find_child("GuideHead", true, false), float_layer, body, left_holder, right_holder)
	guide_mover.active = false
	guide_mover.use_key("panel_guides", "float", 300.0)
	pattern_mover = PanelMover.new()
	pattern_mover.name = "PatternMover"
	add_child(pattern_mover)
	pattern_mover.setup(self, pattern_card, pattern_card.find_child("PatternHead", true, false), float_layer, body, left_holder, right_holder)
	pattern_mover.active = false
	pattern_mover.use_key("panel_pattern", "float", 320.0)
	side_mover = PanelMover.new()
	side_mover.name = "SideMover"
	add_child(side_mover)
	side_mover.setup(self, side_scroll, side_title, float_layer, body, left_holder, right_holder)
	side_mover.changed.connect(_sync_panel_button)

	ribbon = Ribbon.new()
	ribbon.setup(self, {"top": top_holder, "bottom": bottom_holder, "left": left_holder, "right": right_holder})
	props_mover.use_key("panel_props", "left", 252.0)
	side_mover.set_active(false)
	side_mover.use_key("panel_step1", "right", 304.0)
	tool_buttons = ribbon.tool_buttons
	controls_dialog = AcceptDialog.new()
	controls_dialog.title = "Controls"
	controls_dialog.ok_button_text = "Got it"
	var rt := RichTextLabel.new()
	rt.bbcode_enabled = true
	rt.fit_content = true
	rt.custom_minimum_size = Vector2(640, 0)
	rt.text = CONTROLS_TEXT
	controls_dialog.add_child(rt)
	add_child(controls_dialog)
	blur_backdrop = _make_backdrop()
	add_child(blur_backdrop)
	kb_overlay = KeyboardOverlay.create()
	kb_overlay.animate = true
	kb_overlay.dim_alpha = 0.0
	kb_overlay.card_alpha = 0.72
	kb_overlay.closed.connect(_on_controls_closed)
	kb_overlay.full_list_requested.connect(func() -> void:
		kb_overlay.close()
		controls_dialog.popup_centered())
	add_child(kb_overlay)
	blur_backdrop.z_index = 30  # over the 3D preview and floating panels
	kb_overlay.z_index = 31
	tutorial = Tutorial.create(self)
	add_child(tutorial)
	_build_pet_town()


## Header, steps and file buttons share one row to leave the height to the canvas.
func _header() -> Control:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 6)
	var title := Label.new()
	title.text = "Glass Bench"
	title.tooltip_text = "Glass Bench: design core preview"
	title.mouse_filter = Control.MOUSE_FILTER_PASS
	title.add_theme_font_size_override("font_size", 19)
	h.add_child(title)
	mode_pill = Button.new()
	mode_pill.name = "ModePill"
	mode_pill.theme_type_variation = "SmallButton"
	mode_pill.focus_mode = Control.FOCUS_NONE
	mode_pill.custom_minimum_size = Vector2(74, 24)
	mode_pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	mode_pill.pressed.connect(func() -> void: set_mode("artisan" if mode == "designer" else "designer"))
	h.add_child(mode_pill)
	var gap := Control.new()
	gap.custom_minimum_size.x = 4
	h.add_child(gap)
	h.add_child(_step_bar())
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(spacer)
	var title_b := icon_button("title", "Title", "Back to the title screen (your work stays open). Command: TITLE")
	title_b.name = "HeaderTitle"
	title_b.pressed.connect(func() -> void: show_title())
	h.add_child(title_b)
	for item in FILE_BUTTONS:
		var b := icon_button(item[0], item[1], item[2])
		b.pressed.connect(Callable(self, item[3]))
		file_buttons[item[0]] = b
		h.add_child(b)
		if HEADER_HOTKEYS.has(item[0]):
			_header_caption(b, HEADER_HOTKEYS[item[0]])
	h.add_child(VSeparator.new())
	var gal_b := icon_button("gallery", "\u25a9", "Gallery: see the finished panel in light, time of day, god rays (GALLERY)")
	gal_b.name = "HeaderGallery"
	gal_b.pressed.connect(open_gallery)
	h.add_child(gal_b)
	tour_button = icon_button("help", "?", "Tour and glass terms")
	tour_button.name = "HeaderTour"
	tour_menu = PopupMenu.new()
	tour_menu.add_item("Start the tour", 0)
	tour_menu.add_item("Glass terms", 1)
	tour_menu.id_pressed.connect(func(id: int) -> void:
		if id == 0:
			start_tutorial()
		else:
			open_glossary())
	tour_button.add_child(tour_menu)
	tour_button.pressed.connect(_open_tour_menu)
	h.add_child(tour_button)
	var help_b := icon_button("keyboard", "F1", "Keyboard controls (F1)")
	help_b.name = "HeaderHelp"
	help_b.pressed.connect(open_controls)
	h.add_child(help_b)
	_header_caption(help_b, HEADER_HOTKEYS["keyboard"])
	settings_button = icon_button("settings", "\u2699", "Settings: theme, grid, snaps, command line, clock")
	settings_button.name = "Settings"
	settings_button.pressed.connect(open_settings)
	h.add_child(settings_button)
	# Last in the row: the show-ribbon arrow takes the minimize arrow's far-right spot.
	# It is also the minimize button: one spot, whatever the ribbon's dock (on_ribbon_minimized).
	ribbon_restore = icon_button("chevron_up", "▴", "Minimize the ribbon (Ctrl+0)")
	ribbon_restore.name = "RibbonRestore"
	ribbon_restore.pressed.connect(func() -> void: ribbon.toggle_minimized())
	h.add_child(ribbon_restore)
	return h


## Opens the settings popover under the gear (SettingsPanel, when its script is present).
func open_settings() -> void:
	const SP := "res://scripts/ui/settings_panel.gd"
	if settings_panel == null:
		if not ResourceLoader.exists(SP):
			_set_status("Settings are not available in this build.")
			return
		var scr := load(SP) as GDScript
		if scr == null or not scr.can_instantiate():
			_set_status("Settings could not load.")
			return
		settings_panel = scr.new() as PopupPanel
		if settings_panel == null:
			return
		settings_panel.call("setup", self)
	if settings_panel.get_parent() == null:
		add_child(settings_panel)
	if settings_panel.has_method("refresh"):
		settings_panel.call("refresh")
	var r := Rect2(settings_button.get_screen_position(), settings_button.size)
	if settings_panel.has_method("open_at"):
		settings_panel.call("open_at", r)
	else:
		settings_panel.popup(Rect2i(Vector2i(r.position) + Vector2i(-300, int(r.size.y) + 4), Vector2i.ZERO))


## Small square icon button (text fallback when the icon file is missing).
## Hotkey captions printed beside the most-used header icons (keep in step with _global_key).
const HEADER_HOTKEYS := {"open": "Ctrl+O", "save": "Ctrl+S", "keyboard": "F1"}
const HEADER_CAPTION_SIZE := 10


## Tiny white hotkey caption with a thin dark outline beside a header icon (the ribbon badge look).
## The button grows sideways only; its height, and so the header's, stays the same.
func _header_caption(b: Button, key: String) -> void:
	if b.icon == null:
		return  # text fallback already shows a label
	var l := Label.new()
	l.name = "HotkeyCaption"
	l.text = key
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", HEADER_CAPTION_SIZE)
	l.add_theme_color_override("font_color", Color.WHITE)
	l.add_theme_color_override("font_outline_color", Color("0e1117"))
	l.add_theme_constant_override("outline_size", 2)
	l.set_anchors_preset(Control.PRESET_RIGHT_WIDE)
	b.add_child(l)
	b.icon_alignment = HORIZONTAL_ALIGNMENT_LEFT
	var fit := func() -> void:
		var w := ceilf(l.get_theme_font("font").get_string_size(key, HORIZONTAL_ALIGNMENT_LEFT, -1, HEADER_CAPTION_SIZE).x)
		b.custom_minimum_size.x = 28.0 + w + 1.0
		l.offset_left = -(w + 5.0)
		l.offset_right = -5.0
		l.offset_top = 0.0
		l.offset_bottom = 0.0
		# Light themes: white on a pale button washes out, so the caption turns ink with no outline.
		var bg := b.get_theme_stylebox("normal") as StyleBoxFlat
		var pale := bg != null and bg.bg_color.get_luminance() > 0.55
		l.add_theme_color_override("font_color", Color("0e1117") if pale else Color.WHITE)
		l.add_theme_constant_override("outline_size", 0 if pale else 2)
	b.theme_changed.connect(func() -> void: fit.call_deferred())
	fit.call()


func icon_button(icon_id: String, fallback: String, tip: String) -> Button:
	var b := Button.new()
	b.theme_type_variation = "IconButton"
	var tex := Ribbon.icon(icon_id)
	b.icon = tex
	b.text = "" if tex else fallback
	b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	b.tooltip_text = tip
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(28, 28)
	return b


## The number a step shows on the step bar (Pattern has no tab, so later steps move up one).
static func step_number(i: int) -> int:
	var n := i + 1
	for h in HIDDEN_STEPS:
		if i > h:
			n -= 1
	return n


func _step_bar() -> Control:
	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 3)
	var group := ButtonGroup.new()
	for i in STEPS.size():
		var b := Button.new()
		b.text = "%d %s" % [step_number(i), STEPS[i]]
		b.visible = not HIDDEN_STEPS.has(i)
		b.toggle_mode = true
		b.button_group = group
		b.theme_type_variation = "StepButton"
		b.focus_mode = Control.FOCUS_NONE
		if i == 0:
			b.button_pressed = true
		b.tooltip_text = "Step %d: %s" % [step_number(i), STEPS[i]]
		b.pressed.connect(show_step.bind(i))
		step_buttons.append(b)
		bar.add_child(b)
	# Every step tab is as wide as the widest one, so the bar reads as one even row.
	var w := 0.0
	for sb in step_buttons:
		w = maxf(w, sb.get_minimum_size().x)
	for sb in step_buttons:
		sb.custom_minimum_size.x = ceilf(w)
	return bar


func _side_panel() -> Control:
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(290, 0)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	panel.add_child(v)

	var h := Label.new()
	h.text = "Design"
	h.add_theme_font_size_override("font_size", 22)
	v.add_child(h)
	side_title = h

	# Design content lives in the left Properties dock (Revit style): Properties, tool options,
	# photo / guide cards, Panel (name and size), Cut safety, Bench. The dock scrolls as a whole.
	dock_content = VBoxContainer.new()
	dock_content.name = "DockContent"
	dock_content.add_theme_constant_override("separation", 8)
	dock_content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info_panel = InfoPanel.new()
	info_panel.library_count = library.size()
	dock_content.add_child(info_panel)
	info_panel.build_cards()
	var dv := info_panel  # cards and option boxes stack inside the info panel's VBox

	opt_box = VBoxContainer.new()
	opt_box.add_theme_constant_override("separation", 6)
	opt_box.add_child(_small_label("Tool options"))
	opt_rows["array"] = _opt_row([["Columns", 3, 1, 50, 1, func(x: float) -> void: canvas.array_cols = int(x)], ["Rows", 1, 1, 50, 1, func(x: float) -> void: canvas.array_rows = int(x)]])
	opt_rows["polar"] = _opt_row([["Count", 6, 2, 72, 1, func(x: float) -> void: canvas.polar_count = int(x)]])
	opt_rows["offset"] = _opt_row([["Distance (in)", 0.25, 0.0625, 12, 0.0625, func(x: float) -> void: canvas.offset_dist = x]])
	opt_rows["fillet"] = _opt_row([["Radius (in)", 0.25, 0.0, 12, 0.0625, func(x: float) -> void: canvas.fillet_radius = x]])
	opt_rows["chamfer"] = _opt_row([["Distance (in)", 0.25, 0.0, 12, 0.0625, func(x: float) -> void: canvas.chamfer_dist = x]])
	opt_rows["path_array"] = _opt_row([["Copies", 5, 2, 200, 1, func(x: float) -> void: canvas.path_count = int(x)]])
	if "ttr_radius" in canvas:
		opt_rows["circle_ttr"] = _opt_row([["Radius (in)", canvas.ttr_radius, 0.0625, 48, 0.0625, func(x: float) -> void: canvas.ttr_radius = x]])
	if "polygon_sides" in canvas:
		opt_rows["polygon"] = _opt_row([["Sides", canvas.polygon_sides, 3, 64, 1, func(x: float) -> void: canvas.polygon_sides = int(x)],
			["Star depth (%)", roundi(canvas.star_inner * 100.0), 10, 95, 5, func(x: float) -> void: canvas.set_star_inner(x / 100.0)]])
	for k in opt_rows:
		opt_box.add_child(opt_rows[k])
	opt_box.visible = false
	dv.add_child(opt_box)
	dv.move_child(opt_box, 1)

	var panel_body := info_panel.add_card("Panel", 2)
	panel_body.add_child(_small_label("Project name"))
	name_edit = LineEdit.new()
	name_edit.text = "Untitled panel"
	name_edit.text_changed.connect(func(t: String) -> void: canvas.project.name = t)
	panel_body.add_child(name_edit)
	panel_body.add_child(_small_label("Panel size (in)"))
	size_preset = OptionButton.new()
	size_preset.name = "PanelSizePreset"
	size_preset.focus_mode = Control.FOCUS_NONE
	for sp in PANEL_SIZES:
		size_preset.add_item(String(sp[0]))
	size_preset.tooltip_text = "Quick panel sizes; Custom keeps whatever you type below"
	size_preset.item_selected.connect(func(i: int) -> void:
		var sp: Array = PANEL_SIZES[i]
		if float(sp[1]) > 0.0:
			width_spin.value = float(sp[1])
			height_spin.value = float(sp[2]))
	panel_body.add_child(size_preset)
	var size_row := HBoxContainer.new()
	width_spin = _spin(8.5)
	height_spin = _spin(11.0)
	width_spin.value_changed.connect(func(x: float) -> void: canvas.project.width_in = x; canvas.refresh_pieces(); canvas.queue_redraw(); _pat_refresh(); _sync_size_preset())
	height_spin.value_changed.connect(func(y: float) -> void: canvas.project.height_in = y; canvas.refresh_pieces(); canvas.queue_redraw(); _pat_refresh(); _sync_size_preset())
	size_row.add_child(width_spin)
	var times := Label.new()
	times.text = "×"
	size_row.add_child(times)
	size_row.add_child(height_spin)
	panel_body.add_child(size_row)
	panel_body.add_child(_small_label("Panel edge"))
	panel_shape_opt = OptionButton.new()
	panel_shape_opt.name = "PanelShape"
	for t in PANEL_SHAPE_NAMES:
		panel_shape_opt.add_item(t)
	panel_shape_opt.tooltip_text = "Auto: if nothing you drew reaches the panel border, your design's outline is the panel edge and the glass around it is not a piece.\nRectangle: the panel border is always a cut (background glass is a piece).\nDesign outline: regions touching the border are never pieces. (PANELSHAPE)"
	panel_shape_opt.item_selected.connect(func(i: int) -> void: canvas.set_panel_shape(PiecesLib.PANEL_SHAPES[i]); _pat_refresh())
	panel_body.add_child(panel_shape_opt)
	info_panel.setup.call_deferred(canvas)
	_no_focus.call_deferred(info_panel)

	photo_card = _photo_card()
	photo_card.visible = false
	dv.add_child(photo_card)
	dv.move_child(photo_card, opt_box.get_index() + 1)
	canvas.photo_changed.connect(_photo_card_sync)
	canvas.tool_changed.connect(func(_t: String) -> void: _photo_card_sync())
	guide_card = _guide_card()
	guide_card.visible = false  # its own pop-out window (guide_mover), not inside Properties
	canvas.trace_guide_changed.connect(_guide_card_sync)
	design_nodes = [info_panel]
	picker = GlassPicker.new()
	picker.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	picker.setup(canvas, library)
	shop = ShopState.load_saved()
	picker.owned = func(id: String) -> bool: return shop.owns_glass(id)
	picker.refresh_owned()
	glass_card = PanelContainer.new()
	glass_card.theme_type_variation = "Card"
	glass_card.add_child(picker)
	glass_card.visible = false
	v.add_child(glass_card)
	v.move_child(glass_card, 1)
	pattern_card = _pattern_card()  # its own pop-out window on the Glass step (pattern_mover)
	layout_card = _layout_card()
	cut_card = _cut_card()
	soon_card = _soon_card()
	edge_card = _edge_card()
	finish_card = _finish_card()
	for n in [layout_card, cut_card, edge_card, soon_card, finish_card]:
		n.visible = false
		v.add_child(n)
		v.move_child(n, 1)
	return panel


## Layer list changed: the status cluster's layer name follows (the layer manager rebuilds itself).
func _rebuild_layers_ui() -> void:
	_refresh_layer_label()


## Left Properties dock (Revit style): a narrow scrolling column of the Design cards. The arrow
## collapses it to a slim strip (saved as "props_dock").
func _properties_dock() -> Control:
	props_dock = PanelContainer.new()
	props_dock.name = "PropertiesDock"
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	props_dock.add_child(v)
	var head := HBoxContainer.new()
	head.name = "DockHead"
	v.add_child(head)
	var t := Label.new()
	t.name = "DockTitle"
	t.text = "Properties"
	t.add_theme_font_size_override("font_size", 16)
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(t)
	props_collapse = Button.new()
	props_collapse.name = "DockCollapse"
	props_collapse.theme_type_variation = "IconButton"
	props_collapse.focus_mode = Control.FOCUS_NONE
	props_collapse.custom_minimum_size = Vector2(24, 24)
	props_collapse.pressed.connect(func() -> void: _props_auto_opened = false; set_props_dock_collapsed(not props_dock_collapsed()))
	head.add_child(props_collapse)
	props_scroll = ScrollContainer.new()
	props_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	props_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	props_scroll.add_child(dock_content)
	v.add_child(props_scroll)
	_props_dock_auto()
	resized.connect(_props_dock_auto)
	return props_dock


## Below this window width the dock starts as a thin strip unless the user opened it.
const PROPS_DOCK_AUTO_W := 1366.0


## "props_dock" setting: "open" / "collapsed" once the user clicks the arrow; "" (auto) collapses
## the dock on small windows so the canvas stays big.
func _props_dock_auto() -> void:
	if props_scroll == null or _props_auto_opened:
		return
	var saved := _load_setting("props_dock", "")
	if saved == "open" or saved == "collapsed":
		if props_dock_collapsed() != (saved == "collapsed"):
			set_props_dock_collapsed(saved == "collapsed", false)
		return
	var w := get_viewport_rect().size.x if is_inside_tree() else 1440.0
	var want := w > 0.0 and w < PROPS_DOCK_AUTO_W
	if props_dock_collapsed() != want or props_collapse.text == "":
		set_props_dock_collapsed(want, false)


## Something just put its options in the dock (trace guides, photo trace, a tool with
## options): show the dock if it is collapsed, for now only. The saved choice is not touched,
## and the dock folds back once nothing needs it (see _props_dock_release).
var _props_auto_opened := false
var _props_auto_unhidden := false  ## reveal_props_dock showed a panel the user had hidden
var _photo_revealed: PhotoTrace = null  ## photo whose card already opened the dock once


func reveal_props_dock() -> void:
	if props_mover and props_mover.hidden:  # hidden from the ribbon Panel button: show it for now
		props_mover.set_hidden(false, false)
		_props_auto_unhidden = true
	if props_scroll == null or not props_dock_collapsed():
		return
	set_props_dock_collapsed(false, false)
	_props_auto_opened = true


## The thing that opened the dock is gone: fold it back to the user's choice.
func _props_dock_release() -> void:
	if _props_auto_unhidden and not ((opt_box and opt_box.visible) or canvas.tool in ["photo_move", "photo_cal"]):
		_props_auto_unhidden = false
		if props_mover:
			props_mover.set_hidden(true, false)
	if not _props_auto_opened:
		return
	if (opt_box and opt_box.visible) or canvas.tool in ["photo_move", "photo_cal"]:
		return
	_props_auto_opened = false
	_props_dock_auto()


func props_dock_collapsed() -> bool:
	return props_scroll != null and not props_scroll.visible


func set_props_dock_collapsed(on: bool, persist := true) -> void:
	props_scroll.visible = not on
	(props_dock.find_child("DockTitle", true, false) as Label).visible = not on
	if props_mover:
		props_mover.apply()
	else:
		props_dock.custom_minimum_size.x = 0.0 if on else 252.0
	props_collapse.text = "»" if on else "«"
	props_collapse.tooltip_text = "Show the Properties dock" if on else "Collapse the Properties dock"
	if persist:
		_save_setting("props_dock", "collapsed" if on else "open")


## Opens the layer flyout over the canvas's top-left corner (next to the Properties dock).
func open_layer_manager() -> LayerManager:
	if layer_manager == null:
		layer_manager = LayerManager.new()
		add_child(layer_manager)
		layer_manager.setup(self)
		layer_manager.visibility_changed.connect(_sync_panel_button)  # ribbon button lit while open
	layer_manager.rebuild()
	var at := Vector2i(canvas_frame.get_screen_position()) + Vector2i(10, 10) if canvas_frame else Vector2i(40, 80)
	layer_manager.popup(Rect2i(at, Vector2i.ZERO))
	layer_manager.reset_size()
	return layer_manager


func toggle_layer_manager() -> void:
	if layer_manager != null and layer_manager.visible:
		layer_manager.hide()
	else:
		open_layer_manager()


## Layers back to the default set (DesignCanvas.reset_layers, undoable) plus the canvas display:
## theme line, snap / intersection marker and fill colors, line width, piece fill on, all
## object snap kinds (intersection included) on.
func reset_layers_to_defaults() -> void:
	canvas.reset_layers()
	canvas.apply_theme(_theme_dict(theme_id))
	canvas.show_pieces = true
	for k in canvas.snaps:
		if k != "grid":
			canvas.snaps[k] = true
	_sync_status_bar()
	_refresh_layer_label()
	var msg := "Layers and display reset to defaults (Ctrl+Z undoes the layers)."
	_set_status(msg)
	_cmd_log(msg)


## Public: show or hide the F4 panel stats overlay (saved as "stats_overlay").
func set_stats_overlay(on: bool, persist := true) -> void:
	if stats_overlay == null:
		return
	stats_overlay.visible = on
	if on:
		stats_overlay.library_count = library.size()
		stats_overlay.library = library
		stats_overlay.refresh()
	if sb_buttons.has("stats"):
		sb_buttons["stats"].set_pressed_no_signal(on)
	if persist:
		_save_setting("stats_overlay", "true" if on else "false")
	_layout_hud()


func toggle_stats_overlay() -> void:
	set_stats_overlay(not stats_overlay.visible)


func _small_label(t: String) -> Label:
	var l := Label.new()
	l.text = t
	l.theme_type_variation = "DimLabel"
	l.add_theme_font_size_override("font_size", 13)
	return l


func _spin(val: float) -> SpinBox:
	var s := SpinBox.new()
	s.min_value = 1.0
	s.max_value = 96.0
	s.step = 0.125
	s.value = val
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return s


func _refresh_counts() -> void:
	# Shape and library counts live in the Panel stats card.
	if info_panel:
		info_panel.library_count = library.size()
		_no_focus(info_panel)


## Buttons never keep keyboard focus, so Enter / Space / letters still reach the canvas.
func _no_focus(n: Node) -> void:
	if n is BaseButton:
		(n as Control).focus_mode = Control.FOCUS_NONE
	for c in n.get_children():
		_no_focus(c)


## New panels start at Letter (8.5 x 11 in). Headless test runs keep ProjectData's 8 x 8 so
## the suites' geometry stays put.
func _default_size(p: ProjectData) -> void:
	if OS.get_cmdline_args().has("--script") or OS.get_cmdline_args().has("-s"):
		return
	p.width_in = 8.5
	p.height_in = 11.0


## Panel size quick picks: name, width, height (0 = Custom).
const PANEL_SIZES := [["Letter (8.5 x 11 in)", 8.5, 11.0], ["Ledger (11 x 17 in)", 11.0, 17.0], ["Custom", 0.0, 0.0]]
var size_preset: OptionButton


## Shows Letter / Ledger when the panel matches one (either way round), else Custom.
func _sync_size_preset() -> void:
	if size_preset == null:
		return
	var w := canvas.project.width_in
	var h := canvas.project.height_in
	var pick := PANEL_SIZES.size() - 1
	for i in PANEL_SIZES.size() - 1:
		var a := float(PANEL_SIZES[i][1])
		var b := float(PANEL_SIZES[i][2])
		if (is_equal_approx(w, a) and is_equal_approx(h, b)) or (is_equal_approx(w, b) and is_equal_approx(h, a)):
			pick = i
	size_preset.select(pick)


func _sync_fields() -> void:
	if name_edit.text != canvas.project.name:
		name_edit.text = canvas.project.name
	width_spin.set_value_no_signal(canvas.project.width_in)
	height_spin.set_value_no_signal(canvas.project.height_in)
	_sync_size_preset()
	if panel_shape_opt != null:
		panel_shape_opt.select(maxi(0, PiecesLib.PANEL_SHAPES.find(canvas.project.panel_shape)))


func _setup_cursors() -> void:
	# The glass cutter is the default pointer; it lights up over things you can edit.
	for pair in [["res://assets/cursors/cutter.svg", Input.CURSOR_ARROW], ["res://assets/cursors/cutter_hover.svg", Input.CURSOR_POINTING_HAND]]:
		if ResourceLoader.exists(pair[0]):
			Input.set_custom_mouse_cursor(load(pair[0]), pair[1], Vector2(6, 6))


func _opt_row(fields: Array) -> Control:
	var g := GridContainer.new()
	g.columns = 2
	for f in fields:
		g.add_child(_small_label(f[0]))
		var sp := SpinBox.new()
		sp.min_value = f[2]
		sp.max_value = f[3]
		sp.step = f[4]
		sp.value = f[1]
		sp.value_changed.connect(f[5])
		g.add_child(sp)
	return g


func _on_cursor_moved(p: Vector2, from_pt: Variant) -> void:
	var t := "X %.3f  Y %.3f" % [p.x, p.y]
	if from_pt is Vector2:
		var d: Vector2 = p - from_pt
		var ang := fposmod(rad_to_deg(d.angle()), 360.0)
		t += "  L %.3f  \u2220 %d\u00b0" % [d.length(), int(round(ang)) % 360]
	cursor_label.text = t
	# Grow-only width while the shape of the text stays the same, so the cluster does not jitter.
	var f := cursor_label.get_theme_font("font")
	if f:
		var w := f.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x + 4.0
		var same := (from_pt is Vector2) == cursor_label.has_meta("drawing")
		cursor_label.custom_minimum_size.x = maxf(w, cursor_label.custom_minimum_size.x) if same else w
		if from_pt is Vector2:
			cursor_label.set_meta("drawing", true)
		else:
			cursor_label.remove_meta("drawing")


func _on_option_changed(key: String, value: float) -> void:
	var row: String = {"offset_dist": "offset", "fillet_radius": "fillet", "chamfer_dist": "chamfer",
		"path_count": "path_array", "ttr_radius": "circle_ttr", "polar_count": "polar", "polygon_sides": "polygon"}.get(key, "")
	if opt_rows.has(row):
		((opt_rows[row] as Control).get_child(1) as SpinBox).set_value_no_signal(value)


func _on_tool_changed(t: String) -> void:
	cmd_buf = ""
	_cmd_refresh()
	if tool_buttons.has(t):
		tool_buttons[t].button_pressed = true
	if ribbon:
		ribbon.show_tool(t)
	if t == "glass" and step != 1:
		show_step(1)
	opt_box.visible = step == 0 and opt_rows.has(t)
	for k in opt_rows:
		opt_rows[k].visible = k == t
	if opt_rows.has("polygon"):  # star depth only for stars; Sides reads Points for them
		var pr: Control = opt_rows["polygon"]
		var star: bool = canvas.get("polygon_star") == true
		(pr.get_child(0) as Label).text = "Points" if star else "Sides"
		pr.get_child(2).visible = star
		pr.get_child(3).visible = star
	if step == 0 and (opt_rows.has(t) or t in ["photo_move", "photo_cal"]):
		reveal_props_dock()
	else:
		_props_dock_release()


# ---------- status cluster (bottom-right of the canvas) ----------

func _sb_toggle(row: HBoxContainer, key: String, text: String, tip: String, on: bool, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.toggle_mode = true
	b.button_pressed = on
	b.tooltip_text = tip
	b.focus_mode = Control.FOCUS_NONE
	b.theme_type_variation = "HudToggle"
	b.toggled.connect(cb)
	sb_buttons[key] = b
	row.add_child(b)
	if SB_HOTKEYS.has(key):
		_sb_hotkey(b, SB_HOTKEYS[key])
	return b


## Hotkey shown after each bottom status button's word ("GRID F7"); keep in step with _unhandled_key.
const SB_HOTKEYS := {"grid": "F7", "gsnap": "F9", "ortho": "F8", "osnap": "F3", "axes": "X",
	"hud": "F12", "fill": "F6", "cmd": "Ctrl+9", "stats": "F4"}
const SB_HOTKEY_SIZE := 9


## A smaller, dimmer hotkey tag inside a status button, after its word. The button widens to fit;
## its height (the row height) stays the same.
func _sb_hotkey(b: Button, key: String) -> void:
	var l := Label.new()
	l.name = "HotkeyTag"
	l.text = key
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", SB_HOTKEY_SIZE)
	l.add_theme_constant_override("line_spacing", 0)
	l.set_anchors_preset(Control.PRESET_RIGHT_WIDE)
	b.add_child(l)
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	var fit := func() -> void:
		var font := l.get_theme_font("font")
		var w := ceilf(font.get_string_size(key, HORIZONTAL_ALIGNMENT_LEFT, -1, SB_HOTKEY_SIZE).x)
		var sb := b.get_theme_stylebox("normal")
		var mr := sb.content_margin_right if sb and sb.content_margin_right >= 0.0 else 4.0
		b.custom_minimum_size.x = 0.0
		b.custom_minimum_size.x = b.get_minimum_size().x + w + 3.0
		l.offset_left = -(w + mr)
		l.offset_right = -mr
		l.offset_top = 0.0
		l.offset_bottom = 0.0
		_sb_hotkey_tint(b)
	b.theme_changed.connect(func() -> void: fit.call_deferred())
	b.toggled.connect(func(_on: bool) -> void: _sb_hotkey_tint(b))
	fit.call()


## The tag follows its button's word color (dim when off, bright when on), a little fainter.
func _sb_hotkey_tint(b: Button) -> void:
	var l := b.get_node_or_null("HotkeyTag") as Label
	if l:
		var c := b.get_theme_color("font_pressed_color" if b.button_pressed else "font_color")
		l.add_theme_color_override("font_color", Color(c, 0.8) if b.button_pressed else c)


func _sb_arrow(row: HBoxContainer, tip: String) -> PopupMenu:
	var m := MenuButton.new()
	m.text = "▾"
	m.tooltip_text = tip
	m.flat = false
	m.focus_mode = Control.FOCUS_NONE
	m.theme_type_variation = "HudToggle"
	m.add_theme_constant_override("h_separation", 0)
	row.add_child(m)
	var pm := m.get_popup()
	pm.hide_on_checkable_item_selection = false
	return pm


func _hud_label(tip: String, min_w := 0.0) -> Label:
	var l := Label.new()
	l.theme_type_variation = "DimLabel"
	l.add_theme_font_size_override("font_size", 12)
	l.tooltip_text = tip
	l.mouse_filter = Control.MOUSE_FILTER_PASS
	l.custom_minimum_size.x = min_w
	return l


func _hud_sep() -> Control:
	var s := VSeparator.new()
	s.add_theme_constant_override("separation", 6)
	s.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return s


## The old status bar, now a translucent pill over the canvas: coordinates, toggles, layer, clock.
func _status_bar() -> Control:
	var panel := PanelContainer.new()
	panel.name = "StatusCluster"
	panel.theme_type_variation = "HudPanel"
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	status_cluster = panel
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 1)
	panel.add_child(row)
	cursor_label = _hud_label("Cursor position in inches (L and angle from the last point while drawing)", 0.0)
	cursor_label.text = "X 0.000  Y 0.000"
	row.add_child(cursor_label)
	row.add_child(_hud_sep())

	_sb_toggle(row, "grid", "GRID", "Grid display (F7, G cycles style)", true, func(on: bool) -> void: _set_grid(last_grid if on else "off"))
	grid_menu = _sb_arrow(row, "Grid style and step")
	for i in DesignCanvas.GRID_MODES.size():
		if i > 0:
			grid_menu.add_radio_check_item(String(DesignCanvas.GRID_MODES[i]).capitalize(), i)
	grid_menu.add_separator("Step")
	var steps := [0.125, 0.25, 0.5, 1.0]
	var names := ["1/8 in", "1/4 in", "1/2 in", "1 in"]
	for i in steps.size():
		grid_menu.add_radio_check_item(names[i], 100 + i)
	grid_menu.id_pressed.connect(func(id: int) -> void:
		if id >= 100:
			canvas.grid_step_in = steps[id - 100]
			_save_setting("grid_step", str(steps[id - 100]))
			canvas.queue_redraw()
		else:
			_set_grid(DesignCanvas.GRID_MODES[id])
		_sync_status_bar())

	_sb_toggle(row, "gsnap", "SNAP", "Snap to grid (F9)", canvas.snaps["grid"], func(on: bool) -> void: canvas.snaps["grid"] = on)
	_sb_toggle(row, "ortho", "ORTHO", "Lock to horizontal or vertical (F8)", canvas.ortho, func(on: bool) -> void: canvas.ortho = on)
	_sb_toggle(row, "osnap", "OSNAP", "Object snaps (F3)", canvas.snap_enabled, func(on: bool) -> void: canvas.snap_enabled = on)
	osnap_menu = _sb_arrow(row, "Pick object snap kinds")
	var kinds: Array = DesignCanvas.SNAP_KINDS.filter(func(k: String) -> bool: return k != "grid")
	for i in kinds.size():
		osnap_menu.add_check_item(String(kinds[i]).capitalize(), i)
	osnap_menu.id_pressed.connect(func(id: int) -> void:
		var k: String = kinds[id]
		canvas.snaps[k] = not canvas.snaps[k]
		_sync_status_bar())
	_sb_toggle(row, "axes", "AXES", "Origin and XYZ axes (X)", canvas.show_axes, func(on: bool) -> void: canvas.show_axes = on; canvas.queue_redraw())
	_sb_toggle(row, "hud", "HUD", "Cursor readout that follows the pointer (F12)", canvas.show_hud, func(on: bool) -> void: canvas.set_hud(on))
	_sb_toggle(row, "fill", "FILL", "Tint detected glass pieces (F6)", canvas.show_pieces, func(on: bool) -> void: canvas.show_pieces = on; canvas.queue_redraw())
	_sb_toggle(row, "cmd", "CMD", "Command line (Ctrl+9)", cmdline_on, func(on: bool) -> void: _set_cmdline(on))
	row.add_child(_hud_sep())
	layer_label = _hud_label("Current layer (new shapes go here). LA name switches layers.")
	layer_label.clip_text = true
	layer_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	row.add_child(layer_label)
	now_playing = NowPlaying.new()
	row.add_child(now_playing)
	now_playing.minimum_size_changed.connect(_layout_hud)
	now_playing.visibility_changed.connect(_layout_hud)
	now_playing.set_enabled(_load_setting("now_playing", "false") == "true")
	clock_label = _hud_label("Local time")
	clock_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	clock_label.visible = _load_setting("show_clock", "true") == "true"
	row.add_child(clock_label)
	_update_clock()
	clock_timer = Timer.new()
	clock_timer.wait_time = 1.0
	clock_timer.autostart = true
	clock_timer.timeout.connect(_update_clock)
	add_child(clock_timer)
	row.add_child(_hud_sep())
	var st_b := _sb_toggle(row, "stats", "", "Panel stats over the canvas, top left (F4)", false, func(on: bool) -> void: set_stats_overlay(on))
	st_b.name = "StatsToggle"
	st_b.icon = Ribbon.icon("stats")
	st_b.text = "" if st_b.icon else "STATS"
	_sync_status_bar.call_deferred()
	return panel


## Places the overlay pieces along the canvas edges, never over its middle.
func _layout_hud() -> void:
	if hud_layer == null:
		return
	var area := hud_layer.size
	var m := 8.0
	var cs := status_cluster.get_combined_minimum_size()
	status_cluster.size = cs
	var row_h := cmd_panel.get_combined_minimum_size().y
	var cmd_w := area.x - cs.x - 3.0 * m
	# Narrow canvas: the cluster steps up one row and the command row takes the full width.
	var stacked := cmd_box.visible and cmd_w < 320.0
	if stacked:
		cmd_w = area.x - 2.0 * m
	cmd_w = minf(cmd_w, 900.0)
	status_cluster.position = Vector2(area.x - cs.x - m, area.y - cs.y - m - ((row_h + 4.0) if stacked else 0.0))
	var bs := cmd_box.get_combined_minimum_size()
	cmd_box.size = Vector2(maxf(cmd_w, 120.0), bs.y)
	cmd_box.position = Vector2(m, area.y - bs.y - m)
	status_float.position = Vector2(m + 2.0, m)
	if stats_overlay and stats_overlay.visible:
		stats_overlay.size = stats_overlay.get_combined_minimum_size()
		stats_overlay.position = Vector2(m, m)
		status_float.position.y = m + stats_overlay.size.y + 4.0
	status_float.size = Vector2(maxf(40.0, area.x * 0.6), 18.0)
	if cmd_prompt_label:
		_cmd_refresh()
	if cmd_expanded:
		_fit_history.call_deferred()


func _refresh_layer_label() -> void:
	if layer_label == null or canvas == null:
		return
	var pr := canvas.project
	if pr.layers.is_empty():
		layer_label.text = ""
		return
	var n := String(pr.layers[clampi(pr.current_layer, 0, pr.layers.size() - 1)].name)
	layer_label.text = n
	layer_label.custom_minimum_size.x = minf(110.0, layer_label.get_theme_font("font").get_string_size(n, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x + 6.0) if layer_label.get_theme_font("font") else 80.0
	layer_label.tooltip_text = "Current layer: %s (new shapes go here). LA name switches layers." % n


static func clock_text(t: Dictionary) -> String:
	var h := int(t["hour"])
	return "%d:%02d %s" % [12 if h % 12 == 0 else h % 12, int(t["minute"]), "AM" if h < 12 else "PM"]


func _update_clock() -> void:
	var t := Time.get_time_dict_from_system()
	clock_label.text = "%d:%02d" % [int(t["hour"]), int(t["minute"])] if clock_24h else clock_text(t)


## Public: turn the "Now playing" pill on or off (saved). No effect off Windows.
func set_now_playing(on: bool) -> void:
	_save_setting("now_playing", "true" if on else "false")
	if now_playing:
		now_playing.set_enabled(on)


## Public: show or hide the clock in the canvas status cluster (saved).
func set_clock(on: bool) -> void:
	clock_label.visible = on
	_save_setting("show_clock", "true" if on else "false")


func set_clock_visible(on: bool) -> void:
	set_clock(on)


## Called by the ribbon for tool buttons.
func ribbon_tool(id: String) -> void:
	_pick_tool(id)


func on_ribbon_minimized(on: bool) -> void:
	if ribbon_restore:
		ribbon_restore.visible = true
		var tex := Ribbon.icon("chevron_down" if on else "chevron_up")
		ribbon_restore.icon = tex
		ribbon_restore.text = "" if tex else ("▾" if on else "▴")
		ribbon_restore.tooltip_text = "Show the ribbon (Ctrl+0)" if on else "Minimize the ribbon (Ctrl+0)"


func ribbon_note(text: String) -> void:
	_set_status(text)
	_cmd_log(text)


## Called by the ribbon for non-tool buttons.
func ribbon_action(id: String) -> void:
	match id:
		"glass_library": show_step(1)
		"layout": show_step(STEP_LAYOUT)
		"cut": show_step(STEP_CUT)
		"export": show_step(2)
		"print_pattern":
			if step != 1:
				show_step(1)
				set_pattern_window(true)
			else:
				set_pattern_window(pattern_mover.hidden)
		"erase": canvas.delete_selected()
		"zoom_fit": canvas.reset_view()
		"photo_insert": _on_photo_insert()
		"trace_guides": toggle_guide_card()
		"gallery": open_gallery()
		"bench3d": toggle_bench3d()
		"panel_toggle", "panel_toggle_g": toggle_side_panel()
		"grid": _set_grid(last_grid if canvas.grid_mode == "off" else "off")
		"axes":
			canvas.show_axes = not canvas.show_axes
			canvas.queue_redraw()
		"fill":
			canvas.show_pieces = not canvas.show_pieces
			canvas.queue_redraw()
		"layer_panel", "layer_manager":
			toggle_layer_manager()
	_sync_status_bar()


func _set_grid(mode: String) -> void:
	if mode != "off":
		last_grid = mode
	canvas.grid_mode = mode
	canvas.queue_redraw()
	_sync_status_bar()


func _sync_status_bar() -> void:
	var states := {"grid": canvas.grid_mode != "off", "gsnap": canvas.snaps["grid"], "ortho": canvas.ortho,
		"osnap": canvas.snap_enabled, "axes": canvas.show_axes, "fill": canvas.show_pieces, "hud": canvas.show_hud, "cmd": cmdline_on,
		"stats": stats_overlay != null and stats_overlay.visible}
	for k in states:
		sb_buttons[k].set_pressed_no_signal(states[k])
	if ribbon:
		ribbon.sync_view()
	for i in grid_menu.item_count:
		var id := grid_menu.get_item_id(i)
		if id >= 100:
			grid_menu.set_item_checked(i, is_equal_approx([0.125, 0.25, 0.5, 1.0][id - 100], canvas.grid_step_in))
		elif not grid_menu.is_item_separator(i):
			grid_menu.set_item_checked(i, DesignCanvas.GRID_MODES[id] == last_grid)
	for i in osnap_menu.item_count:
		osnap_menu.set_item_checked(i, canvas.snaps[DesignCanvas.SNAP_KINDS.filter(func(k: String) -> bool: return k != "grid")[i]])


# ---------- F1 controls overlay ----------

## Public: F1 / help icon. Dims and blurs the app, then pops in the keyboard graphic.
## latch = false is the F1 hold: the overlay hides again when F1 is let go.
func open_controls(latch := true) -> void:
	if kb_overlay.visible and not kb_overlay.closing:
		return
	kb_overlay.open(latch)
	_fade_backdrop(1.0, 0.18)


## F1 pressed while the overlay is shut: hold to peek, double-tap to keep it open.
func _on_f1() -> void:
	open_controls(kb_overlay.f1_down() == "latch")


## Full-window blur + darken behind the overlay (screen texture, works on GL Compatibility too).
func _make_backdrop() -> ColorRect:
	var r := ColorRect.new()
	r.name = "BlurBackdrop"
	r.set_anchors_preset(Control.PRESET_FULL_RECT)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r.visible = false
	const SH := "res://scripts/ui/blur_backdrop.gdshader"
	if ResourceLoader.exists(SH):
		var mat := ShaderMaterial.new()
		mat.shader = load(SH)
		r.material = mat
		r.color = Color.WHITE
	else:
		r.color = Color(0, 0, 0, 0.0)
	return r


func set_backdrop_amount(a: float) -> void:
	backdrop_amount = a
	var mat := blur_backdrop.material as ShaderMaterial
	if mat:
		mat.set_shader_parameter("amount", a)
		mat.set_shader_parameter("tint", Color(INK, 1.0))
	else:
		blur_backdrop.color = Color(0, 0, 0, 0.55 * a)


## Pet town: walkers along the bottom edge, and the town strip they open (blur behind it).
func _build_pet_town() -> void:
	if _under_test():
		pet_town = PetTown.new()
		pet_town.save_path = "user://pet_town_test.json"
		pet_town.state = PetTown.fresh_state(Time.get_unix_time_from_system())
	else:
		pet_town = PetTown.load_saved()
	Themes.unlocked = pet_town.unlocked_themes()
	pet_town.changed.connect(func() -> void: Themes.unlocked = pet_town.unlocked_themes())
	pet_town_view = PetTownView.create(pet_town)
	pet_town_view.use_theme = func(id: String) -> void: apply_theme(id)
	# walk the whole bottom edge, standing on top of the command line / status bar row
	pet_town_view.walk_span = func() -> Vector2: return Vector2(8.0, size.x - 8.0)
	pet_town_view.walk_floor = func() -> float:
		var y := size.y
		for c in [status_cluster, cmd_panel]:
			if c != null and c.is_visible_in_tree():
				y = minf(y, c.get_global_rect().position.y)
		return y
	pet_town_view.ink = INK
	pet_town_view.panel = PANEL
	pet_town_view.accent = ACCENT
	pet_town_view.opened.connect(func() -> void: _fade_backdrop(1.0, 0.2))
	pet_town_view.closed.connect(func() -> void: _fade_backdrop(0.0, 0.15))
	add_child(pet_town_view)
	pet_town_view.z_index = 32
	pet_town_view.walkers.z_index = 25  # over the canvas and floating panels, under the blur
	add_child(pet_town_view.walkers)
	pet_town_view.sync_walkers()


func close_controls() -> void:
	kb_overlay.close()


func _on_controls_closed() -> void:
	_fade_backdrop(0.0, 0.12)


func _fade_backdrop(to: float, secs: float) -> void:
	if _blur_tween:
		_blur_tween.kill()
	blur_backdrop.visible = true
	_blur_tween = create_tween()
	_blur_tween.tween_method(set_backdrop_amount, backdrop_amount, to, secs).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	if to <= 0.0:
		_blur_tween.tween_callback(func() -> void: blur_backdrop.visible = false)


# ---------- hotkeys ----------

func _unhandled_key_input(event: InputEvent) -> void:
	var k := event as InputEventKey
	if k == null or not k.pressed or k.echo:
		return
	if overlay_active:  # the cut minigame reads Space / 1 / 2 / R / S / K / Enter / Esc itself
		return
	if get_viewport().gui_get_focus_owner() is LineEdit:
		return
	if step == 1 and k.keycode == KEY_ESCAPE and (canvas.current_glass != "" or canvas.glass_target >= 0):
		canvas.drop_glass()  # Glass step: Esc puts the glass down; plain cursor until a piece is clicked
		canvas.set_tool("glass")
		get_viewport().set_input_as_handled()
		return
	if step == 1 and canvas.tool == "glass" and k.keycode in [KEY_Q, KEY_E] and not (k.ctrl_pressed or k.alt_pressed or k.meta_pressed):
		canvas.turn_grain(-1 if k.keycode == KEY_Q else 1, k.shift_pressed)  # Glass step: Q / E turn the grain
		get_viewport().set_input_as_handled()
		return
	if step != 0:
		_global_key(k)  # drawing/editing keys would act on the hidden design
		return
	if cmdline_on and _cmdline_key(k):
		get_viewport().set_input_as_handled()
		return
	if canvas.wants_key(k):
		canvas.handle_key(k)
		get_viewport().set_input_as_handled()
		return
	var handled := true
	if k.ctrl_pressed:
		match k.keycode:
			KEY_A: canvas.select_all()
			KEY_Z:
				canvas.undo()
				_sync_fields()
			KEY_Y:
				canvas.redo()
				_sync_fields()
			KEY_0: ribbon.toggle_minimized()
			KEY_9: _set_cmdline(not cmdline_on)
			KEY_S:
				if k.shift_pressed:
					_on_save_as()
				else:
					_on_save()
			KEY_O: _on_open()
			KEY_N: _on_new()
			KEY_P: _on_export()
			_: handled = false
	else:
		match k.keycode:
			KEY_F10: _cycle_theme()
			KEY_V: _pick_tool("select")
			KEY_L: _pick_tool("line")
			KEY_A: _pick_tool("arc")
			KEY_C: _pick_tool("circle")
			KEY_B: _pick_tool("box")
			KEY_T: _pick_tool("trim")
			KEY_M: _pick_tool("mirror")
			KEY_Q: _pick_tool("rotate")
			KEY_R: _pick_tool("array")
			KEY_P: _pick_tool("polar")
			KEY_O: _pick_tool("offset")
			KEY_K: _pick_tool("scale")
			KEY_F: _pick_tool("fillet")
			KEY_S: _pick_tool("spline")
			KEY_N: _pick_tool(ribbon.face_of("polygon") if ribbon else "polygon")  # the style the button shows
			KEY_G:
				if k.shift_pressed:
					_set_grid("off")
				else:
					var i := (DesignCanvas.GRID_MODES.find(canvas.grid_mode) % 3) + 1
					_set_grid(DesignCanvas.GRID_MODES[i])
			KEY_F7: _set_grid("off" if canvas.grid_mode != "off" else last_grid)
			KEY_F9: canvas.snaps["grid"] = not canvas.snaps["grid"]; _sync_status_bar()
			KEY_F8: canvas.ortho = not canvas.ortho; _sync_status_bar()
			KEY_F3: canvas.snap_enabled = not canvas.snap_enabled; _sync_status_bar()
			KEY_F4: toggle_stats_overlay()
			KEY_F12: canvas.set_hud(not canvas.show_hud); _sync_status_bar()
			KEY_F6: canvas.show_pieces = not canvas.show_pieces; canvas.queue_redraw(); _sync_status_bar()
			KEY_F1: _on_f1()
			KEY_F2: toggle_cmd_history()
			KEY_H: _toggle_photo()
			KEY_X:
				canvas.show_axes = not canvas.show_axes
				canvas.queue_redraw()
				_sync_status_bar()
			KEY_HOME: canvas.reset_view()
			KEY_ESCAPE:
				canvas.cancel()
				tool_buttons[canvas.tool].button_pressed = true
			KEY_DELETE, KEY_BACKSPACE: canvas.delete_selected()
			_: handled = false
	if handled:
		get_viewport().set_input_as_handled()


## Keys that still work outside the Design step: F-keys, Ctrl+S/O/N/P/0/9. Esc is left to the views.
func _global_key(k: InputEventKey) -> void:
	var handled := true
	if k.ctrl_pressed:
		match k.keycode:
			KEY_0: ribbon.toggle_minimized()
			KEY_9: _set_cmdline(not cmdline_on)
			KEY_S:
				if k.shift_pressed:
					_on_save_as()
				else:
					_on_save()
			KEY_O: _on_open()
			KEY_N: _on_new()
			KEY_P: _on_export()
			_: handled = false
	else:
		match k.keycode:
			KEY_F10: _cycle_theme()
			KEY_F1: _on_f1()
			KEY_F2: toggle_cmd_history()
			_: handled = false
	if handled:
		get_viewport().set_input_as_handled()


# ---------- command line ----------

## Command line: one translucent text row over the bottom-left of the canvas. The chevron (or F2)
## opens the history above it. When idle the row shows the last result or a hint, dimmed.
func _cmd_panel() -> Control:
	cmd_box = VBoxContainer.new()
	cmd_box.name = "CommandLine"
	cmd_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cmd_box.add_theme_constant_override("separation", 3)
	cmd_hist_panel = PanelContainer.new()
	cmd_hist_panel.name = "CommandHistory"
	cmd_hist_panel.theme_type_variation = "HudPanel"
	cmd_hist_panel.visible = false
	cmd_hist_text = RichTextLabel.new()
	cmd_hist_text.bbcode_enabled = false
	cmd_hist_text.scroll_following = true
	cmd_hist_text.selection_enabled = true
	cmd_hist_text.focus_mode = Control.FOCUS_NONE
	cmd_hist_text.add_theme_font_size_override("normal_font_size", 13)
	cmd_hist_text.add_theme_constant_override("line_separation", 1)
	cmd_hist_panel.add_child(cmd_hist_text)
	cmd_box.add_child(cmd_hist_panel)
	var panel := PanelContainer.new()
	panel.name = "CommandRow"
	panel.theme_type_variation = "HudPanel"
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	cmd_panel = panel
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	panel.add_child(row)
	cmd_expand_button = Button.new()
	cmd_expand_button.name = "HistoryToggle"
	cmd_expand_button.theme_type_variation = "HudToggle"
	cmd_expand_button.toggle_mode = true
	cmd_expand_button.focus_mode = Control.FOCUS_NONE
	cmd_expand_button.text = "\u25b4"
	cmd_expand_button.tooltip_text = "Show command history (F2)"
	cmd_expand_button.toggled.connect(func(on: bool) -> void: set_cmd_history(on))
	row.add_child(cmd_expand_button)
	cmd_prompt_label = Label.new()
	cmd_prompt_label.clip_text = true
	cmd_prompt_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	cmd_prompt_label.add_theme_font_size_override("font_size", 13)
	cmd_prompt_label.mouse_filter = Control.MOUSE_FILTER_PASS
	row.add_child(cmd_prompt_label)
	cmd_input_label = Label.new()
	cmd_input_label.clip_text = true
	cmd_input_label.add_theme_font_size_override("font_size", 13)
	cmd_input_label.custom_minimum_size.x = 16
	row.add_child(cmd_input_label)
	# Last result / hint, dim, takes the rest of the row. Also the old status bar text.
	status = Label.new()
	status.name = "CommandInfo"
	status.theme_type_variation = "DimLabel"
	status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	status.clip_text = true
	status.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	status.mouse_filter = Control.MOUSE_FILTER_PASS
	status.add_theme_font_size_override("font_size", 12)
	row.add_child(status)
	cmd_hint_label = Label.new()
	cmd_hint_label.text = CMD_HINT
	cmd_hint_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cmd_hint_label.clip_text = true
	cmd_hint_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	cmd_hint_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cmd_hint_label.add_theme_font_size_override("font_size", 12)
	row.add_child(cmd_hint_label)
	# Keeps the caret row from collapsing when neither info label shows.
	var filler := Control.new()
	filler.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	filler.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(filler)
	cmd_box.add_child(panel)
	cmd_box.visible = cmdline_on
	_cmd_refresh()
	return cmd_box


## Public: show or hide the command history above the command row (F2 toggles).
func set_cmd_history(on: bool) -> void:
	cmd_expanded = on and cmdline_on
	if cmd_hist_panel:
		cmd_hist_panel.visible = cmd_expanded
		if cmd_expanded:
			_fit_history.call_deferred()
		cmd_expand_button.set_pressed_no_signal(cmd_expanded)
		cmd_expand_button.text = "\u25be" if cmd_expanded else "\u25b4"
		cmd_expand_button.tooltip_text = ("Hide" if cmd_expanded else "Show") + " command history (F2)"
	_cmd_refresh()


func toggle_cmd_history() -> void:
	if not cmdline_on:
		_set_cmdline(true)
		set_cmd_history(true)
		return
	set_cmd_history(not cmd_expanded)


## History height: its wrapped text, up to CMD_HIST_LINES rows; it scrolls past that.
func _fit_history() -> void:
	var f0 := cmd_hist_text.get_theme_font("normal_font")
	var lh := (f0.get_height(13) if f0 else 16.0) + 1.0
	var h := float(cmd_hist_text.get_content_height())
	cmd_hist_text.custom_minimum_size.y = clampf(h if h > 0.0 else lh, lh, lh * CMD_HIST_LINES) + 2.0
	cmd_hist_text.scroll_to_line(cmd_hist_text.get_line_count() - 1)


## Status text: shown dim in the command row, or top-left over the canvas when the command line is off.
func _set_status(t: String) -> void:
	status.text = t
	status.tooltip_text = t
	_cmd_refresh()


func _cmd_log(line: String) -> void:
	if line == "" or (not cmd_history.is_empty() and cmd_history[cmd_history.size() - 1] == line):
		return
	cmd_history.append(line)
	while cmd_history.size() > 50:
		cmd_history.pop_front()
	_cmd_refresh()


func _cmd_refresh() -> void:
	if cmd_input_label == null:
		return
	if cmd_hist_text and cmd_expanded:
		var lines := cmd_history if not cmd_history.is_empty() else [CMD_HINT]
		var txt := "\n".join(lines)
		if cmd_hist_text.text != txt:
			cmd_hist_text.text = txt
			_fit_history.call_deferred()
	cmd_prompt_label.text = cmd_prompt
	var accent_ok := absf(ACCENT.get_luminance() - STATUS_COLOR.get_luminance()) > 0.3
	cmd_prompt_label.add_theme_color_override("font_color", ACCENT if accent_ok else TEXT)
	cmd_hint_label.add_theme_color_override("font_color", Color(TEXT_DIM, 0.75))
	var f := cmd_prompt_label.get_theme_font("font")
	var want := f.get_string_size(cmd_prompt, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x + 4.0 if f else 120.0
	var cap := cmd_panel.size.x * 0.7 if cmd_panel.size.x > 0.0 else 520.0
	cmd_prompt_label.custom_minimum_size.x = minf(want, cap)
	cmd_prompt_label.tooltip_text = cmd_prompt
	cmd_input_label.text = cmd_buf + "\u2588"
	if f:
		cmd_input_label.custom_minimum_size.x = minf(f.get_string_size(cmd_input_label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x + 2.0, 320.0)
	# Idle info: the last result unless the prompt already says it, else a hint.
	var dup := status.text == "" or status.text == cmd_prompt or (canvas != null and canvas.tool == "select" and status.text == canvas._tool_hint())
	status.visible = not dup
	cmd_hint_label.visible = dup and cmd_buf == "" and (canvas == null or canvas.tool == "select")
	if status_float:
		status_float.text = status.text
		status_float.visible = not cmdline_on and status.text != ""


func _on_status(t: String) -> void:
	cmd_prompt = "Command:" if canvas.tool == "select" else t
	if t != "" and not (canvas.tool == "select" and t == canvas._tool_hint()):
		_cmd_log(t)
	_set_status(t)


## Public: turn the command line row on or off (Ctrl+9, CMD toggle). Saved.
func set_cmdline(on: bool) -> void:
	_set_cmdline(on)


func _set_cmdline(on: bool) -> void:
	cmdline_on = on
	if cmd_box:
		cmd_box.visible = on
	if not on:
		cmd_buf = ""
		canvas.set_input_buffer("")
		set_cmd_history(false)
	_save_setting("cmdline", "true" if on else "false")
	_sync_status_bar()
	_cmd_refresh()
	_layout_hud()


## Text that looks like a point or number (not a command) while a drawing tool runs.
func _cmd_is_coord(t: String) -> bool:
	return canvas.tool != "select" and t != "" and CMD_INPUT_START.find(t.substr(0, 1)) >= 0


func _cmd_set(t: String) -> void:
	cmd_buf = t
	canvas.set_input_buffer(t if _cmd_is_coord(t) else "")
	_cmd_refresh()


## Returns true when the command line consumed the key.
func _cmdline_key(k: InputEventKey) -> bool:
	if k.ctrl_pressed or k.alt_pressed or k.meta_pressed:
		return false
	match k.keycode:
		KEY_ENTER, KEY_KP_ENTER, KEY_SPACE:
			# THEME and FONT take a name: Space after the word starts the argument.
			if k.keycode == KEY_SPACE and cmd_buf.find(" ") < 0 and Commands.resolve(cmd_buf)["cmd"] in ["theme", "font"]:
				_cmd_set(cmd_buf + " ")
				return true
			if cmd_buf == "" and canvas.wants_key(k):
				canvas.handle_key(k)
				return true
			_cmd_submit()
			return true
		KEY_ESCAPE:
			if cmd_buf == "":
				return false
			_cmd_set("")
			return true
		KEY_BACKSPACE:
			if cmd_buf == "":
				return false
			_cmd_set(cmd_buf.substr(0, cmd_buf.length() - 1))
			return true
	if k.unicode > 32 and k.unicode != 127:
		_cmd_set(cmd_buf + char(k.unicode))
		return true
	return false


func _cmd_submit() -> void:
	var text := cmd_buf.strip_edges()
	if text == "":
		if cmd_last != "":
			_cmd_log("Command: %s" % cmd_last.to_upper())
			run_command(cmd_last)
		return
	if canvas.tool == "polygon" and canvas.polygon_option(text):
		_cmd_log("> " + text.to_upper())
		_cmd_set("")
		return
	if _cmd_is_coord(text):
		canvas.set_input_buffer(text)
		if canvas.commit_input():
			_cmd_log("> " + text)
			_cmd_set("")
		return
	_cmd_log("Command: %s" % text.to_upper())
	_cmd_set("")
	if run_command(text):
		cmd_last = text


## Run one command line command. Returns false when it was not understood.
func run_command(text: String) -> bool:
	if text.strip_edges().split(" ")[0].to_lower() in ["plot", "print", "export"]:
		show_step(2)
		_cmd_log("Print pattern: choose paper, then Pattern PDF or Pattern SVG in the side panel (saved to your Glass Bench folder).")
		return true
	var r := Commands.resolve(text)
	var args: Array = r["args"]
	match r["cmd"]:
		"":
			_cmd_log("Unknown command \"%s\". Press F1 for help." % r["word"])
			return false
		"hud":
			canvas.set_hud(not canvas.show_hud)
			_sync_status_bar()
			_cmd_log("Cursor readout %s." % ("on" if canvas.show_hud else "off"))
		"photo": _on_photo_insert()
		"guides":
			if args.is_empty():
				toggle_guide_card()
			else:
				var gid := str(args[0])
				if canvas.set_trace_guide("" if gid in ["none", "off", "clear"] else gid):
					guide_card_open = true
					_guide_card_sync()
		"gallery": open_gallery()
		"title": show_title()
		"bench3d": toggle_bench3d()
		"panelshape":
			var ps := String(args[0]) if not args.is_empty() else ""
			ps = {"rect": "rectangle", "border": "rectangle", "design": "outline"}.get(ps, ps)
			if canvas.set_panel_shape(ps):
				_sync_fields()
				_cmd_log("Panel edge: %s (%d pieces)." % [ps, canvas.pieces.size()])
			else:
				_cmd_log("PANELSHAPE AUTO, RECTANGLE or OUTLINE (now %s)." % canvas.project.panel_shape.to_upper())
				return ps == ""
		"safety":
			canvas.set_show_safety(not canvas.show_safety)
			_cmd_log("Cut safety markers %s." % ("on" if canvas.show_safety else "off"))
		"numbers":
			canvas.set_show_numbers(not canvas.show_numbers)
			_cmd_log("Piece numbers %s." % ("on" if canvas.show_numbers else "off"))
		"ribbon":
			var rp := String(args[0]) if not args.is_empty() else ""
			if Ribbon.POSITIONS.has(rp):
				ribbon.set_position_mode(rp)
				_cmd_log("Ribbon position: %s." % rp)
			else:
				_cmd_log("RIBBON TOP, BOTTOM, LEFT or RIGHT (now %s)." % ribbon.pos)
				return rp == ""
		"extend":
			_pick_tool("trim")
			canvas.extend_mode = canvas.tool == "trim"
			if canvas.extend_mode:
				_cmd_log("Extend: click a line to extend it to the next edge.")
		"erase": canvas.delete_selected()
		"undo":
			canvas.undo()
			_sync_fields()
		"redo":
			canvas.redo()
			_sync_fields()
		"zoom": canvas.reset_view()
		"rescale":
			var f: Variant = Coord.eval_number(" ".join(args)) if not args.is_empty() else null
			if f == null or float(f) <= 0.0:
				_cmd_log("RESCALE needs a factor above zero, e.g. RESCALE 1.5 or RESCALE 12/8")
				return false
			canvas.rescale_all(float(f))
			_sync_fields()
			_cmd_log("Drawing and panel scaled x%s -> %s x %s in" % [String.num(float(f), 4), String.num(canvas.project.width_in, 3), String.num(canvas.project.height_in, 3)])
		"resetlayers":
			reset_layers_to_defaults()
		"layer":
			var lname := " ".join(args)
			if lname == "":
				open_layer_manager()
				_cmd_log("Current layer: %s. Layers: %s" % [canvas.project.layers[canvas.project.current_layer].name, ", ".join(canvas.project.layers.map(func(l: Dictionary) -> String: return l.name))])
			else:
				var li := canvas.project.find_layer(lname)
				if li < 0:
					li = canvas.add_layer(lname.capitalize())
					_cmd_log("Created layer %s." % canvas.project.layers[li].name)
				else:
					canvas.set_current_layer(li)
					_cmd_log("Current layer: %s" % canvas.project.layers[li].name)
		"help": open_controls()
		"grid":
			var on := _cmd_flag(args, canvas.grid_mode != "off")
			_set_grid(last_grid if on else "off")
		"snap": canvas.snaps["grid"] = _cmd_flag(args, canvas.snaps["grid"])
		"ortho": canvas.ortho = _cmd_flag(args, canvas.ortho)
		"osnap": canvas.snap_enabled = _cmd_flag(args, canvas.snap_enabled)
		"axes":
			canvas.show_axes = _cmd_flag(args, canvas.show_axes)
			canvas.queue_redraw()
		"fill":
			canvas.show_pieces = _cmd_flag(args, canvas.show_pieces)
			canvas.queue_redraw()
		"theme":
			var arg := String(args[0]) if not args.is_empty() else ""
			if Themes.ids().has(arg):
				apply_theme(arg)
			else:
				_cmd_log("Themes: %s" % ", ".join(Themes.ids()))
				return arg == ""
		"font":
			var arg := String(args[0]) if not args.is_empty() else ""
			_cmd_log("The font is Space Grotesk (the only UI font).")
			return arg == ""
		_:
			_pick_tool(r["cmd"])
	_sync_status_bar()
	return true


func _cmd_flag(args: Array, cur: bool) -> bool:
	if not args.is_empty():
		if args[0] == "on":
			return true
		if args[0] == "off":
			return false
	return not cur


func _pick_tool(id: String) -> void:
	if step != 0 and id != "glass" and id != "select":
		show_step(0)
	canvas.set_tool(id)
	if tool_buttons.has(canvas.tool):
		tool_buttons[canvas.tool].button_pressed = true


# ---------- files ----------

func _dialog(mode: FileDialog.FileMode, filter := "") -> FileDialog:
	var d := FileDialog.new()
	d.file_mode = mode
	d.access = FileDialog.ACCESS_FILESYSTEM
	d.filters = PackedStringArray([filter if filter != "" else "*.%s ; Glass Bench project" % ProjectData.EXTENSION])
	# Godot's own dialog, not the OS one: Insert photo (and likely PDF export) did nothing on
	# Windows with the native dialog, while this one is covered by tests on every platform.
	d.use_native_dialog = false
	var start := OS.get_system_dir(OS.SYSTEM_DIR_PICTURES if "png" in filter else OS.SYSTEM_DIR_DOCUMENTS)
	if start != "" and DirAccess.dir_exists_absolute(start):
		d.current_dir = start
	d.canceled.connect(d.queue_free)
	add_child(d)
	d.popup_centered_ratio(0.6)
	return d


func _on_new() -> void:
	if new_dialog == null:
		new_dialog = ConfirmationDialog.new()
		new_dialog.title = "New panel"
		new_dialog.dialog_text = "Start a new panel? Unsaved changes will be lost."
		new_dialog.ok_button_text = "New panel"
		new_dialog.confirmed.connect(_do_new)
		add_child(new_dialog)
	new_dialog.popup_centered()


func _do_new() -> void:
	current_path = ""
	var np := ProjectData.new()
	_default_size(np)
	np.foil = _load_setting("foil_width", "7/32")
	canvas.load_project(np)
	_reset_session()
	_sync_fields()
	_set_status("New panel.")


## Photo trace: pick an image file (PNG, JPG, WEBP) as the semi-transparent underlay.
func _on_photo_insert() -> void:
	var d := _dialog(FileDialog.FILE_MODE_OPEN_FILE, "*.png, *.jpg, *.jpeg, *.webp ; Images")
	d.title = "Insert photo to trace"
	d.file_selected.connect(func(path: String) -> void:
		canvas.attach_photo(path)
		d.queue_free())


func _photo_card() -> Control:
	var card := PanelContainer.new()
	card.name = "PhotoCard"
	card.theme_type_variation = "Card"
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	card.add_child(box)
	var title := Label.new()
	title.text = "Photo trace"
	box.add_child(title)
	var fl := Label.new()
	fl.theme_type_variation = "DimLabel"
	fl.autowrap_mode = TextServer.AUTOWRAP_ARBITRARY
	box.add_child(fl)
	photo_ui["file"] = fl
	box.add_child(_small_label("Opacity"))
	var op := HSlider.new()
	op.min_value = 0
	op.max_value = 100
	op.step = 1
	op.focus_mode = Control.FOCUS_NONE
	op.value_changed.connect(func(x: float) -> void:
		if not _photo_syncing:
			canvas.set_photo_opacity(x / 100.0))
	box.add_child(op)
	photo_ui["opacity"] = op
	for k in [["gray", "Grayscale"], ["locked", "Lock position"], ["visible", "Show photo (H)"]]:
		var cb := CheckBox.new()
		cb.text = k[1]
		cb.focus_mode = Control.FOCUS_NONE
		var key: String = k[0]
		cb.toggled.connect(func(on: bool) -> void:
			if _photo_syncing:
				return
			if key == "gray":
				canvas.set_photo_gray(on)
			elif key == "locked":
				canvas.set_photo_locked(on)
			else:
				canvas.set_photo_visible(on))
		box.add_child(cb)
		photo_ui[key] = cb
	var rrow := HBoxContainer.new()
	var rl := Label.new()
	rl.text = "Rotation"
	rl.theme_type_variation = "DimLabel"
	rrow.add_child(rl)
	var rs := SpinBox.new()
	rs.min_value = 0
	rs.max_value = 360
	rs.step = 0.5
	rs.suffix = "°"
	rs.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rs.value_changed.connect(func(x: float) -> void:
		if not _photo_syncing:
			canvas.set_photo_rotation(x))
	rrow.add_child(rs)
	box.add_child(rrow)
	photo_ui["rotation"] = rs
	var size_l := Label.new()
	size_l.theme_type_variation = "DimLabel"
	box.add_child(size_l)
	photo_ui["size"] = size_l
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	var mv := Button.new()
	mv.text = "Move photo"
	mv.toggle_mode = true
	mv.tooltip_text = "Drag the photo; corners scale it, the round handle rotates it (needs the photo unlocked)"
	mv.focus_mode = Control.FOCUS_NONE
	mv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mv.pressed.connect(func() -> void: _pick_tool("select" if canvas.tool == "photo_move" else "photo_move"))
	row.add_child(mv)
	photo_ui["move"] = mv
	var cal := Button.new()
	cal.text = "Calibrate"
	cal.toggle_mode = true
	cal.tooltip_text = "Click two points on the photo, then type their real distance"
	cal.focus_mode = Control.FOCUS_NONE
	cal.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cal.pressed.connect(func() -> void: _pick_tool("select" if canvas.tool == "photo_cal" else "photo_cal"))
	row.add_child(cal)
	photo_ui["cal"] = cal
	box.add_child(row)
	var row2 := HBoxContainer.new()
	row2.add_theme_constant_override("separation", 6)
	var rep := Button.new()
	rep.text = "Change photo"
	rep.focus_mode = Control.FOCUS_NONE
	rep.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rep.pressed.connect(_on_photo_insert)
	row2.add_child(rep)
	var rm := Button.new()
	rm.text = "Remove"
	rm.focus_mode = Control.FOCUS_NONE
	rm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rm.pressed.connect(func() -> void:
		canvas.remove_photo()
		_set_status("Photo removed."))
	row2.add_child(rm)
	box.add_child(row2)
	return card


func _photo_card_sync() -> void:
	if photo_card == null:
		return
	var ph: PhotoTrace = canvas.photo
	if ph != null and ph != _photo_revealed and step == 0:
		reveal_props_dock()  # a photo just landed: show its card
	if step == 0:
		_photo_revealed = ph
	photo_card.visible = ph != null and step == 0
	if ph == null:
		return
	_photo_syncing = true
	(photo_ui["file"] as Label).text = ("Missing: " if ph.missing else "") + ph.path.get_file()
	(photo_ui["opacity"] as HSlider).value = roundf(ph.opacity * 100.0)
	(photo_ui["gray"] as CheckBox).button_pressed = ph.grayscale
	(photo_ui["locked"] as CheckBox).button_pressed = ph.locked
	(photo_ui["visible"] as CheckBox).button_pressed = ph.visible
	(photo_ui["rotation"] as SpinBox).value = ph.rotation_deg
	(photo_ui["size"] as Label).text = "%s × %s in" % [String.num(ph.width_in, 2), String.num(ph.height_in(), 2)]
	(photo_ui["move"] as Button).set_pressed_no_signal(canvas.tool == "photo_move")
	(photo_ui["cal"] as Button).set_pressed_no_signal(canvas.tool == "photo_cal")
	_photo_syncing = false


## Shows or hides the trace guide gallery card (switches to the Design step to show it).
func toggle_guide_card() -> void:
	guide_card_open = not guide_card_open or step != 0
	if step != 0:
		show_step(0)
	_guide_card_sync()


func _guide_card() -> Control:
	var card := PanelContainer.new()
	card.name = "GuideCard"
	card.theme_type_variation = "Card"
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	card.add_child(box)
	var head := HBoxContainer.new()
	head.name = "GuideHead"
	var title := Label.new()
	title.text = "Trace guides"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	var close := Button.new()
	close.text = "×"
	close.flat = true
	close.focus_mode = Control.FOCUS_NONE
	close.tooltip_text = "Close the guide gallery (the picked guide stays)"
	close.pressed.connect(func() -> void:
		guide_card_open = false
		_guide_card_sync())
	head.add_child(close)
	box.add_child(head)
	var hint := _small_label("Pick a simple design to trace over. It stays gray under your lines and is never cut or printed.")
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(hint)
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 4)
	grid.add_theme_constant_override("v_separation", 4)
	box.add_child(grid)
	var btns := {}
	var entries: Array = [{"id": "", "name": "None", "difficulty": "", "pieces_hint": 0, "blurb": "No guide"}]
	entries.append_array(TraceGuides.list())
	for e in entries:
		var gid: String = e.id
		var b := Button.new()
		b.name = "Guide_" + (gid if gid != "" else "none")
		b.toggle_mode = true
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = Vector2(64, 72)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.tooltip_text = "%s%s" % [e.name, "" if gid == "" else " (%s, about %d pieces): %s" % [e.difficulty, e.pieces_hint, e.blurb]]
		var art := Control.new()
		art.mouse_filter = Control.MOUSE_FILTER_IGNORE
		art.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		art.offset_bottom = -16
		art.draw.connect(func() -> void:
			var col := b.get_theme_color("font_color", "Button")
			var r := Rect2(Vector2(4, 4), art.size - Vector2(8, 4))
			if gid == "":
				art.draw_line(r.position + Vector2(r.size.x * 0.25, r.size.y * 0.25), r.position + r.size * 0.75, Color(col, 0.6), 2.0, true)
				art.draw_arc(r.get_center(), minf(r.size.x, r.size.y) * 0.35, 0.0, TAU, 32, Color(col, 0.6), 2.0, true)
				return
			for f in TraceGuides.thumb_fills(gid, r):
				if Geometry2D.triangulate_polygon(f).size() > 0:
					art.draw_colored_polygon(f, Color(col, 0.25))
			for pl in TraceGuides.thumb_lines(gid, r):
				art.draw_polyline(pl, Color(col, 0.85), 1.5, true))
		b.add_child(art)
		var cap := Label.new()
		cap.text = e.name
		cap.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cap.add_theme_font_size_override("font_size", 10)
		cap.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		cap.clip_text = true
		cap.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
		cap.offset_top = -16
		b.add_child(cap)
		b.pressed.connect(func() -> void:
			canvas.set_trace_guide(gid)
			_guide_card_sync())
		grid.add_child(b)
		btns[gid] = b
	guide_ui["buttons"] = btns
	var info := _small_label("")
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(info)
	guide_ui["info"] = info
	box.add_child(_small_label("Guide opacity"))
	var op := HSlider.new()
	op.name = "GuideOpacity"
	op.min_value = 5
	op.max_value = 100
	op.step = 1
	op.focus_mode = Control.FOCUS_NONE
	op.value_changed.connect(func(x: float) -> void:
		if not _guide_syncing:
			canvas.set_trace_guide_opacity(x / 100.0))
	box.add_child(op)
	guide_ui["opacity"] = op
	for k in [["visible", "Show guide"], ["snap", "Snap to guide"]]:
		var cb := CheckBox.new()
		cb.name = "Guide_" + k[0]
		cb.text = k[1]
		cb.focus_mode = Control.FOCUS_NONE
		var key: String = k[0]
		cb.toggled.connect(func(on: bool) -> void:
			if _guide_syncing:
				return
			if key == "visible":
				canvas.set_trace_guide_visible(on)
			else:
				canvas.set_trace_guide_snap(on))
		box.add_child(cb)
		guide_ui[key] = cb
	return card


func _guide_card_sync() -> void:
	if guide_card == null:
		return
	if guide_mover:
		if guide_card_open and step == 0 and guide_mover.side == "float" and not _guide_placed and _load_setting("panel_guides_rect", "") == "":
			_guide_placed = true
			# first open: a tidy spot at the top-left of the canvas
			var cr := canvas_frame.get_global_rect()
			guide_mover.float_rect = Rect2(cr.position + Vector2(16, 16), Vector2(300, minf(560.0, cr.size.y - 32.0)))
			guide_mover.apply()
		guide_mover.set_active(guide_card_open and step == 0)
	else:
		guide_card.visible = guide_card_open and step == 0
	_sync_panel_button()
	_guide_syncing = true
	var gid: String = canvas.trace_guide_id
	for k in guide_ui["buttons"]:
		(guide_ui["buttons"][k] as Button).set_pressed_no_signal(k == gid)
	var g := TraceGuides.get_guide(gid)
	(guide_ui["info"] as Label).text = "No guide on the bench." if g.is_empty() else "%s · %s · about %d pieces" % [g.get("name", gid), g.get("difficulty", ""), int(g.get("pieces_hint", 0))]
	(guide_ui["opacity"] as HSlider).value = roundf(canvas.trace_guide_opacity * 100.0)
	(guide_ui["visible"] as CheckBox).button_pressed = canvas.trace_guide_visible
	(guide_ui["snap"] as CheckBox).button_pressed = canvas.trace_guide_snap
	for k in ["opacity", "visible", "snap"]:
		(guide_ui[k] as Control).modulate.a = 1.0 if gid != "" else 0.45
	_guide_syncing = false


func _toggle_photo() -> void:
	if canvas.photo == null:
		_set_status("No photo to show or hide. Insert one with PHOTO.")
		return
	canvas.set_photo_visible(not canvas.photo.visible)
	_set_status("Photo %s." % ("shown" if canvas.photo.visible else "hidden"))


## Clears everything tied to the previous project (cut grades, layout, finish, glass pick).
func _reset_session() -> void:
	cut_results = {}
	piece_instances = {}
	piece_waste = []
	stock_damage = []
	cut_piece = -1
	cut_summary = {}
	if layout_view != null and layout_view.has_method("reset_state"):
		layout_view.reset_state()
	if finish_view != null and finish_view.has_method("reset_state"):
		finish_view.reset_state()
	if canvas != null:
		canvas.current_glass = ""
	show_step(0)


func _on_open() -> void:
	var d := _dialog(FileDialog.FILE_MODE_OPEN_FILE)
	d.file_selected.connect(func(path: String) -> void:
		open_project_path(path)
		d.queue_free())


func _on_save() -> void:
	if current_path != "":
		_write(current_path)
		return
	var d := _dialog(FileDialog.FILE_MODE_SAVE_FILE)
	d.current_file = canvas.project.name.to_snake_case() + "." + ProjectData.EXTENSION
	d.file_selected.connect(func(path: String) -> void:
		if not path.ends_with("." + ProjectData.EXTENSION):
			path += "." + ProjectData.EXTENSION
		current_path = path
		_write(path)
		d.queue_free())


func _on_save_as() -> void:
	var keep := current_path
	current_path = ""
	_on_save()
	current_path = keep


func _on_export() -> void:
	show_step(2)
	_set_status("Print pattern: choose paper, then Pattern PDF or Pattern SVG in the side panel.")


func _write(path: String) -> void:
	if "piece_instances" in canvas.project:
		canvas.project.set("piece_instances", PieceInstance.pack(piece_instances, piece_waste))
	var err := canvas.project.save_to(path)
	if err == OK:
		_save_setting("last_project", path)
	_set_status("Saved %s" % path.get_file() if err == OK else "Save failed (error %d)" % err)
	_cmd_log(status.text)


# ---------- steps: glass and pattern ----------

const STEP_TITLES := ["Design", "Glass", "Print pattern", "Layout & cut", "Cut", "Grind & foil", "Foil", "Solder", "Finish"]


## The mode button keeps one width (the wider of Designer / Artisan) so the header never shifts.
func _fix_mode_button_width() -> void:
	var keep_t := mode_pill.text
	var keep_i := mode_pill.icon
	var w := 0.0
	mode_pill.custom_minimum_size.x = 0.0
	for m_id in ["designer", "artisan"]:
		mode_pill.text = "Designer" if m_id == "designer" else "Artisan"
		mode_pill.icon = Ribbon.icon(m_id)
		w = maxf(w, mode_pill.get_minimum_size().x)
	mode_pill.text = keep_t
	mode_pill.icon = keep_i
	mode_pill.custom_minimum_size.x = maxf(74.0, ceilf(w))


## Print pattern window: open (shows on the Glass step) or closed. Saved.
func set_pattern_window(on: bool) -> void:
	if pattern_mover == null:
		return
	if on and not _pattern_placed and _load_setting("panel_pattern_rect", "") == "":
		_pattern_placed = true  # first open: the canvas's top-right, under the 3D preview spot
		var cr := canvas_frame.get_global_rect()
		pattern_mover.float_rect = Rect2(Vector2(cr.end.x - 336, cr.position.y + 270), Vector2(320, minf(460.0, cr.size.y - 290.0)))
		pattern_mover.apply()
	pattern_mover.set_hidden(not on)
	if on:
		_pat_refresh()
	_sync_panel_button()


## The next step that has a tab (Skip this step).
func next_step(i: int) -> int:
	var n := i + 1
	while HIDDEN_STEPS.has(n) and n < STEPS.size() - 1:
		n += 1
	return mini(n, STEPS.size() - 1)


func show_step(i: int) -> void:
	i = clampi(i, 0, STEPS.size() - 1)
	if i == STEP_PATTERN:  # no Pattern tab: Glass with the Print pattern window open
		i = 1
		if pattern_mover and pattern_mover.hidden:
			set_pattern_window(true)
	if i == STEP_CUT:  # no Cut tab: cutting happens on the Layout bench
		i = STEP_LAYOUT
	if i == STEP_FOIL:  # no Foil tab: foil on the Grind & foil tab
		i = STEP_GRIND
	if i > STEP_CUT and i != STEP_FINISH and mode != "artisan":
		ribbon_note("%s is a bench step: switch to Artisan mode (Settings or the mode pill)." % STEPS[i])
		i = STEP_LAYOUT
	step = i
	for j in step_buttons.size():
		step_buttons[j].set_pressed_no_signal(j == step)
	side_title.text = STEP_TITLES[step]
	for n in design_nodes:
		n.visible = step == 0
	if props_mover:
		props_mover.set_active(step == 0)
	if side_mover:
		side_mover.use_key("panel_step%d" % (step + 1), "right", 304.0)
		side_mover.set_active(step != 0)
	_sync_panel_button()
	if step == 0:
		opt_box.visible = opt_rows.has(canvas.tool)
	else:
		opt_box.visible = false
	glass_card.visible = step == 1
	if pattern_mover:
		pattern_mover.set_active(step == 1)
	_photo_card_sync()
	_guide_card_sync()
	layout_card.visible = step == STEP_LAYOUT and mode != "artisan"  # Artisan: the bench header carries cost and waste
	cut_card.visible = step == STEP_LAYOUT and mode == "artisan"
	edge_card.visible = EDGE_STEPS.has(step)
	soon_card.visible = STEP_SOON.has(step) and not EDGE_STEPS.has(step)
	finish_card.visible = step == STEP_FINISH
	if (step != 0 and not (step == 1 and canvas.tool == "glass")) or (step == 0 and canvas.tool == "glass"):
		canvas.set_tool("select")
		if tool_buttons.has("select"):
			tool_buttons["select"].set_pressed_no_signal(true)
	if step == 1 and canvas.tool != "glass":
		canvas.set_tool("glass")  # the Glass step always has the glass tool: click a piece to pick it up
	if ribbon:
		ribbon.show_for_step(step)  # no tab row: the step picks the tool set
	if step == STEP_LAYOUT:
		_ensure_layout_view()
		layout_view.bench_mode = mode == "artisan"
		layout_view.refresh(mode == "designer")  # designer: auto layout for buying; artisan: manual
		layout_view.show()
		layout_view._sync_bench_ui()
		_layout_info_refresh()
		if mode == "artisan":
			cut_refresh()
	elif layout_view != null:
		layout_view.hide()
	if step == STEP_FINISH:
		_ensure_finish_view()
		finish_view.refresh()
		finish_view.show()
		_finish_info_refresh()
	elif finish_view != null:
		finish_view.hide()
	if step == 1:
		picker.refresh_usage()
		if pattern_mover and pattern_mover.is_shown():
			_pat_refresh()
	elif EDGE_STEPS.has(step):
		edge_refresh()
	elif STEP_SOON.has(step):
		soon_icon.text = STEP_SOON[step][0]
		soon_text.text = "Coming soon: %s minigame\n\n%s" % [STEPS[step], STEP_SOON[step][1]]


# ---------- mode: Designer / Artisan ----------

## Designer plans a panel and what glass to buy; Artisan also works it at the bench (Cut and on).
func set_mode(m: String, persist := true) -> void:
	if not MODES.has(m):
		return
	mode = m
	if persist:
		_save_setting("mode", m)
	var art := mode == "artisan"
	for i in range(STEP_CUT, step_buttons.size()):
		var b := step_buttons[i]
		var open := art or i == STEP_FINISH
		b.disabled = not open
		b.modulate.a = 1.0 if open else 0.55
		b.tooltip_text = "Step %d: %s" % [step_number(i), STEPS[i]] if art else (
			"Finish: design the hanging hardware (the rest is Artisan mode)" if i == STEP_FINISH else "%s: Artisan mode" % STEPS[i])
	if mode_pill:
		mode_pill.text = "Artisan" if art else "Designer"
		mode_pill.icon = Ribbon.icon("artisan" if art else "designer")
		mode_pill.add_theme_constant_override("icon_max_width", 16)
		mode_pill.tooltip_text = ("Artisan mode: lay out, cut, grind, foil and solder at the bench. Click for Designer."
			if art else "Designer mode: design, glass, pattern and a buying layout. Click for Artisan.")
		_fix_mode_button_width()
	if ribbon and ribbon.has_method("set_mode"):
		ribbon.set_mode(mode)
	if settings_panel and settings_panel.visible and settings_panel.has_method("refresh"):
		settings_panel.refresh()
	if step >= STEP_CUT and step != STEP_FINISH and not art:
		show_step(STEP_LAYOUT)
	elif step == STEP_LAYOUT:
		show_step(STEP_LAYOUT)


func _ensure_layout_view() -> void:
	if layout_view != null:
		return
	layout_view = LayoutView.new()
	layout_view.accent_color = ACCENT
	layout_view.name = "LayoutView"
	# Plain clipping holder: the view's minimum width (glass tabs) must not widen the canvas frame
	# and push the side panel off screen.
	var holder := Control.new()
	holder.name = "LayoutHolder"
	holder.clip_contents = true
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	canvas_frame.add_child(holder)
	layout_view.visible = false
	holder.add_child(layout_view)
	layout_view.visibility_changed.connect(func() -> void: holder.visible = layout_view.visible)
	layout_view.setup(canvas, library)
	layout_view.close_requested.connect(func() -> void: show_step(0))
	layout_view.layout_changed.connect(_layout_info_refresh)
	layout_view.layout_changed.connect(func() -> void:
		if step == STEP_LAYOUT and mode == "artisan":
			cut_refresh())
	layout_view.cut_requested.connect(bench_cut)
	layout_view.sheet_completed.connect(_on_sheet_completed)


func _ensure_finish_view() -> void:
	if finish_view != null:
		return
	finish_view = FinishView.new()
	finish_view.name = "FinishView"
	var holder := Control.new()
	holder.name = "FinishHolder"
	holder.clip_contents = true
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	canvas_frame.add_child(holder)
	finish_view.visible = false
	holder.add_child(finish_view)
	finish_view.visibility_changed.connect(func() -> void: holder.visible = finish_view.visible)
	finish_view.setup(canvas)
	finish_view.changed.connect(_finish_info_refresh)


func _finish_card() -> Control:
	var card := PanelContainer.new()
	card.theme_type_variation = "Card"
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	card.add_child(box)
	finish_info = Label.new()
	finish_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(finish_info)
	return card


func _finish_info_refresh() -> void:
	if finish_info != null and finish_view != null:
		finish_info.text = ("Finish: pick a frame, hooks and chain (or a stand) for the panel. "
			+ "Drag a hook along the edge to move it.\n\n" + finish_view.summary_text())


func _layout_card() -> Control:
	var card := PanelContainer.new()
	card.theme_type_variation = "Card"
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	card.add_child(box)
	layout_info = Label.new()
	layout_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(layout_info)
	return card


func _layout_info_refresh() -> void:
	if layout_info == null or layout_view == null:
		return
	var lay := layout_view.layout()
	var n_sheets := 0
	var n_pl := 0
	for g in lay:
		n_sheets += (lay[g] as Array).size()
		for sh in lay[g]:
			n_pl += (sh.placements as Array).size()
	var t := ("Designer: an automatic layout to plan what to buy. Sheets %d, pieces placed %d."
		% [n_sheets, n_pl]) if mode == "designer" else ("Artisan: drag pieces from the tray onto the sheets (Q/E rotates). "
		+ "Sheets %d, pieces placed %d. Then rough cut a blank around each piece and shape cut it here." % [n_sheets, n_pl])
	var st: Dictionary = layout_view.stats()
	var cost := 0.0
	var used := 0.0
	var area := 0.0
	for g in st:
		cost += float(st[g].get("cost", 0.0))
		used += float(st[g].get("used_area", 0.0))
		area += float(st[g].get("sheet_area", 0.0))
	if area > 0.0:
		t += "\nGlass to buy: about $%.2f\nWaste: %d%%" % [cost, roundi(100.0 * (1.0 - used / area))]
	var og: int = layout_view.off_grain_count() if layout_view.has_method("off_grain_count") else 0
	if og > 0:  # only textured, streaky or opal glass cares (GlassLibrary.has_grain)
		t += "\nOff grain: %d piece%s turned across the grain" % [og, "" if og == 1 else "s"]
	if mode == "artisan":
		var risky: Array = []
		for i in canvas.pieces.size():
			var rk := CutSafety.risk(canvas.safety_issues, i)
			if rk > 0.0:
				var num := int(layout_view.numbers[i]) if i < layout_view.numbers.size() else i + 1
				risky.append([rk, num])
		risky.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
		if not risky.is_empty():
			t += "\nRiskiest cuts:"
			for k in mini(3, risky.size()):
				t += "\n  #%d  risk %d%%" % [risky[k][1], roundi(100.0 * risky[k][0])]
	if canvas.pieces.size() > 0 and canvas.project.glass_assignments.is_empty():
		t = "No glass assigned yet: pick glass in step 2 first."
	layout_info.text = t


# ---------- Cut step: queue + minigame ----------

func _cut_card() -> Control:
	var card := PanelContainer.new()
	card.theme_type_variation = "Card"
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	card.add_child(box)
	cut_progress = Label.new()
	cut_progress.add_theme_font_size_override("font_size", 16)
	box.add_child(cut_progress)
	var hint := Label.new()
	hint.theme_type_variation = "DimLabel"
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.text = "Click a piece to score and break it out of its sheet."
	box.add_child(hint)
	cut_hint = hint
	# Job complete card sits above the queue so it is visible without scrolling a long list.
	cut_done_box = VBoxContainer.new()
	cut_done_box.add_theme_constant_override("separation", 6)
	box.add_child(cut_done_box)
	cut_list = VBoxContainer.new()
	cut_list.add_theme_constant_override("separation", 3)
	box.add_child(cut_list)
	return card


## Placed pieces in cut order: [{index, number, glass_id, poly, sheet_rect, sheet}].
func cut_queue() -> Array:
	var out: Array = []
	_ensure_layout_view()
	layout_view.refresh(false)
	var lay := layout_view.layout_all()
	for g in lay:
		var sheets: Array = lay[g]
		for si in sheets.size():
			var sh = sheets[si]
			var sz: Vector2 = sh.size if "size" in sh else SheetLayout.DEFAULT_SIZE
			for pl in sh.placements:
				var idx := int(pl.index)
				var num := idx + 1
				if idx < layout_view.numbers.size():
					num = int(layout_view.numbers[idx])
				out.append({"index": idx, "number": num, "glass_id": g, "poly": pl.poly_world,
					"sheet_rect": Rect2(Vector2.ZERO, sz), "sheet": si, "xform": pl.get("xform", null),
					"stock_id": String(sh.get("stock_id", "")) if sh is Dictionary else ""})
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.number < b.number)
	return out


func _open_hint(number: int) -> String:
	var idx := -1
	for i in layout_view.numbers.size():
		if int(layout_view.numbers[i]) == number:
			idx = i
	if idx >= 0 and layout_view.blank_state(idx) == "ready":
		return "Piece #%d is free in its blank: double-click it or press its button to shape cut." % number
	return "Rough cut piece #%d out of the stock: press B and break straight lines (or T for a trace) across the glass until it sits in its own blank inside the dashed padding. Then shape cut it." % number


func cut_refresh() -> void:
	if cut_list == null:
		return
	for c in cut_list.get_children():
		cut_list.remove_child(c)
		c.queue_free()
	var q := cut_queue()
	var fin: Array = layout_view.finished if layout_view != null else []
	var total := 0
	for g in layout_view._by_glass:
		total += (layout_view._by_glass[g] as Array).size()
	var first_open := -1
	var waiting: Array = []
	var finished_rows: Array = []
	for it in q:
		if fin.has(int(it.index)):
			finished_rows.append(it)
		else:
			waiting.append(it)
	for it in waiting:
		var res: Dictionary = cut_results.get(it.index, {})
		var state := layout_view.cut_state(int(it.index))
		var prompt := first_open < 0 and state == ""
		if prompt:
			first_open = int(it.number)
		cut_list.add_child(_cut_row(it, res, prompt, state))
	var placed := {}
	for it in q:
		placed[int(it.index)] = true
	for idx in cut_results:
		if bool(cut_results[idx].get("cracked", false)) and not placed.has(int(idx)) and not fin.has(int(idx)):
			var cl := Label.new()
			cl.name = "Cracked%d" % int(idx)
			cl.theme_type_variation = "DimLabel"
			cl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			var num := int(layout_view.numbers[int(idx)]) if int(idx) < layout_view.numbers.size() else int(idx) + 1
			cl.text = "✗ #%d cracked: it's back in the tray. Place it on fresh glass and cut it again." % num
			cut_list.add_child(cl)
	if not finished_rows.is_empty():
		var fh := Label.new()
		fh.name = "FinishedHead"
		fh.text = "Finished"
		fh.theme_type_variation = "DimLabel"
		cut_list.add_child(fh)
		finished_rows.sort_custom(func(x: Dictionary, y: Dictionary) -> bool: return fin.find(int(x.index)) < fin.find(int(y.index)))
		for it in finished_rows:
			cut_list.add_child(_cut_row(it, cut_results.get(it.index, {}), false, "free"))
	if cut_hint:
		cut_hint.text = ("Place pieces on a sheet. Then rough cut a blank around one (B) and double-click it to shape cut." if q.is_empty() else
			_open_hint(first_open) if first_open >= 0 else
			"Every piece is out. Complete sheet to put the leftover glass back in your library." if total > 0 and fin.size() >= total and layout_view.cutting_started() else
			"Every piece is out. On to Grind." if total > 0 and fin.size() >= total else
			"Every placed piece is cut. Place more from the tray, or Complete sheet.")
	_cut_done_refresh(q, fin.size() if total > 0 and fin.size() >= total else -1)
	cut_progress.text = "%d / %d out" % [fin.size(), total]
	var unplaced := total - q.size()
	if unplaced > 0 and not q.is_empty():
		var l2 := Label.new()
		l2.theme_type_variation = "DimLabel"
		l2.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l2.text = "%d more piece(s) are still in the tray." % unplaced
		cut_list.add_child(l2)


## prompt: the first piece not cut yet gets a pulsing "Click to start" button.
func _cut_row(it: Dictionary, res: Dictionary, prompt := false, state := "") -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	var sw := ColorRect.new()
	sw.custom_minimum_size = Vector2(18, 18)
	sw.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	sw.color = layout_view.glass_color(it.glass_id)
	sw.tooltip_text = layout_view.glass_name(it.glass_id)
	sw.mouse_filter = Control.MOUSE_FILTER_PASS
	row.add_child(sw)
	var b := Button.new()
	b.theme_type_variation = "SmallButton"
	b.focus_mode = Control.FOCUS_NONE
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.clip_text = true
	var gname := layout_view.glass_name(it.glass_id)
	b.text = "#%d  %s" % [it.number, gname]
	b.tooltip_text = "Cut piece %d from %s (sheet %d)" % [it.number, gname, int(it.sheet) + 1]
	b.pressed.connect(bench_cut.bind(int(it.index)))
	b.disabled = state != ""
	row.add_child(b)
	var tag := Label.new()
	tag.custom_minimum_size.x = 34
	tag.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	row.add_child(tag)
	var bs := layout_view.blank_state(int(it.index)) if state == "" else ""
	if state == "" and bs != "ready":
		tag.text = "R"
		tag.tooltip_text = "Needs a rough cut: B, then drag straight lines round it"
		tag.theme_type_variation = "DimLabel"
		b.tooltip_text = layout_view.blank_hint(int(it.index))
	elif state == "" and bs == "ready":
		tag.text = "▶"
		tag.tooltip_text = "In its own blank: ready to shape cut"
		tag.add_theme_color_override("font_color", ACCENT)
		b.tooltip_text = "Shape cut piece %d (double-click it on the sheet, or Enter)" % it.number
	elif res.is_empty():
		tag.text = "-"
		tag.theme_type_variation = "DimLabel"
	elif bool(res.get("cracked", false)):
		tag.text = "✗"
		tag.tooltip_text = "Cracked"
		tag.add_theme_color_override("font_color", Color("e5484d"))
		b.text = "#%d  Recut" % it.number
		b.tooltip_text = "Piece %d cracked: cut it again" % it.number
		var k := Button.new()
		k.theme_type_variation = "SmallButton"
		k.focus_mode = Control.FOCUS_NONE
		k.text = "Kintsugi"
		k.tooltip_text = "Repair with gold seams (coming soon)"
		k.pressed.connect(func() -> void: ribbon_note("Kintsugi repair: coming soon"))
		row.add_child(k)
	else:
		tag.text = String(res.get("grade", "?"))
		tag.tooltip_text = "Grade %s, score %d / 100" % [tag.text, roundi(float(res.get("total", 0)))]
		tag.add_theme_color_override("font_color", ACCENT)
	if prompt:
		var st := Button.new()
		st.name = "StartPrompt"
		st.text = "Click to start" if bs == "ready" else "Start rough cut"
		st.theme_type_variation = "SmallButton"
		st.focus_mode = Control.FOCUS_NONE
		st.tooltip_text = "Start cutting piece %d" % it.number
		st.add_theme_stylebox_override("normal", _box(ACCENT, INK, 2, 2))
		st.add_theme_stylebox_override("hover", _box(ACCENT.lightened(0.15), INK, 2, 2))
		st.add_theme_color_override("font_color", TEXT_ON_ACCENT)
		st.add_theme_color_override("font_hover_color", TEXT_ON_ACCENT)
		st.pressed.connect(bench_cut.bind(int(it.index)))
		row.add_child(st)
		row.set_meta("start_prompt", true)
		if not Juice.reduce_motion:
			st.tree_entered.connect(func() -> void:
				var tw := st.create_tween().set_loops()
				tw.tween_property(st, "modulate", Color(1.25, 1.25, 1.25), 0.6).set_trans(Tween.TRANS_SINE)
				tw.tween_property(st, "modulate", Color.WHITE, 0.6).set_trans(Tween.TRANS_SINE), CONNECT_ONE_SHOT)
	row.set_meta("piece", int(it.index))
	# hovering a row lights its piece on the board (and shows its sheet)
	b.mouse_entered.connect(func() -> void:
		if layout_view != null and cut_game == null:
			layout_view.focus_piece(int(it.index)))
	return row


## Bench: zoom in on the piece, then cut it (the view zooms back out when the cut closes).
func bench_cut(index: int) -> void:
	if cut_game != null or layout_view == null:
		return
	var pl: Dictionary = layout_view._placement(index)
	if pl.is_empty() or String(pl.get("cut", "")) != "":
		return
	layout_view.focus_piece(index)  # its glass and sheet, so the zoom lands on it
	if layout_view.bench_mode and layout_view.blank_state(index) != "ready":
		layout_view.flash(layout_view.blank_hint(index))
		Sfx.play("error")
		if layout_view.blank_state(index) != "off":
			layout_view.set_tool_mode("break")
		return
	var tw: Tween = layout_view._board.zoom_to(SheetLayout.bounds_of(pl.poly_world), true)
	await tw.finished
	cut_piece_start(index)


## "Complete sheet": the leftovers go to stock (the shop save), the used stock item goes away.
func _on_sheet_completed(remaining: Array, from_stock_id: String) -> void:
	if shop == null:
		return
	if from_stock_id != "":
		shop.remove_stock(from_stock_id)
	for it in remaining:
		shop.add_stock(it)
	if not _under_test():
		shop.save()
	if picker != null:
		picker.refresh_owned()
	layout_view.set_stock(shop.stock, false)
	ribbon_note("Sheet done: %d leftover piece%s went to your stock." % [remaining.size(), "" if remaining.size() == 1 else "s"])
	cut_refresh()


static func _under_test() -> bool:
	return OS.get_cmdline_args().has("--script") or OS.get_cmdline_user_args().has("--script")


## Opens the score-and-break minigame for one placed piece.
func cut_piece_start(index: int) -> CutMinigame:
	if cut_game != null:
		return cut_game
	var it: Dictionary = {}
	for q in cut_queue():
		if int(q.index) == index:
			it = q
	if it.is_empty():
		return null
	var info := canvas.glass_info(it.glass_id) if canvas.has_method("glass_info") else {}
	var g := (load(CUT_SCENE) as PackedScene).instantiate() as CutMinigame
	g.autostart_demo = false
	add_child(g)
	cut_game = g
	cut_piece = index
	overlay_active = true
	var risk := 0.0
	if mode == "artisan":
		risk = CutSafety.risk(canvas.safety_issues, index)
	_cut_ctx = _cut_context(it)
	if layout_view != null:
		layout_view.set_process_unhandled_key_input(false)  # Esc / R belong to the minigame now
	g.simple_mode = mode != "artisan"  # Designer: trace-only Cut
	var prior: Array = []
	for d in stock_damage:
		if String(d.glass_id) == String(it.glass_id) and int(d.sheet) == int(it.sheet):
			prior.append(d.crack)
	g.start(_cut_ctx.target_sheet, {
		"prior_stock_cracks": prior,
		"risk": risk,
		"name": layout_view.glass_name(it.glass_id),
		"color": layout_view.glass_color(it.glass_id),
		"texture": String(info.get("texture", "smooth")),
		"grain_deg": 0.0,  # pieces sit on the sheet with their grain along +X already
		"piece_label": str(it.number),
		"sheet_rect": it.sheet_rect,
		"factory": String(it.get("stock_id", "")) == "",  # an offcut's rect sides are not all factory edges
		"blank_rect": SheetLayout.bounds_of(layout_view.blank_of(index)) if layout_view.bench_mode and layout_view.blank_of(index).size() >= 3 else null,
	})
	g.finished.connect(_on_cut_result)
	g.blowout.connect(_on_cut_result)
	g.dismissed.connect(func(_r: Dictionary) -> void: cut_close())
	g.cancelled.connect(cut_close)
	g.kintsugi_requested.connect(func(_r: Dictionary) -> void: ribbon_note("Repairing the break: lay the seam along the crack"))
	return g


## Frames for cutting queue item `it`: the target in its local (design) frame and on the sheet.
func _cut_context(it: Dictionary) -> Dictionary:
	var idx := int(it.index)
	var design: PackedVector2Array = canvas.pieces[idx].poly if idx < canvas.pieces.size() else PackedVector2Array()
	var grain := 0.0
	var asg: Dictionary = GlassAssign.resolve(canvas.pieces, canvas.project.glass_assignments).get(idx, {})
	grain = float(asg.get("grain_deg", 0.0))
	var ctx := {"target": PackedVector2Array(), "xform": Transform2D.IDENTITY, "target_sheet": it.poly,
		"sheet_id": "%s#%d" % [it.glass_id, int(it.sheet)] if String(it.get("stock_id", "")) == "" else String(it.stock_id),
		"glass": {"glass_id": it.glass_id, "name": layout_view.glass_name(it.glass_id), "color": layout_view.glass_color(it.glass_id), "grain_deg": grain}}
	if design.size() >= 3 and it.get("xform") is Transform2D:
		var xf := PieceInstance.sheet_xform_for(design, grain, it.xform)
		var target := PieceInstance.target_from_design(design)
		ctx.target = target
		ctx.xform = xf
		ctx.target_sheet = xf * target
	return ctx


## The live PieceInstance of piece `index`, creating a design-filled one (stages = the design
## shape) when it was never cut. Returns null for an unknown index.
func piece_instance(index: int) -> PieceInstance:
	if piece_instances.has(index):
		return piece_instances[index]
	if canvas == null or index < 0 or index >= canvas.pieces.size():
		return null
	var pi := PieceInstance.from_design(index, canvas.pieces[index].poly)
	if layout_view != null and index < layout_view.numbers.size():
		pi.number = int(layout_view.numbers[index])
	piece_instances[index] = pi
	return pi


## Stores the Cut's PieceInstance: same instance_id (a repair) replaces it, a new cut moves the
## old record to piece_waste. Stock-only blowouts go to stock_damage.
func _store_cut_instance(index: int, r: Dictionary) -> void:
	if _cut_ctx.is_empty() or (_cut_ctx.target as PackedVector2Array).size() < 3:
		return
	var pi := PieceInstance.from_cut(index, _cut_ctx.target, _cut_ctx.xform, String(_cut_ctx.sheet_id), r, _cut_ctx.glass)
	if layout_view != null and index < layout_view.numbers.size():
		pi.number = int(layout_view.numbers[index])
	var old: PieceInstance = piece_instances.get(index, null)
	if old != null and old.instance_id != pi.instance_id and old.status != "design":
		old.status = "waste"
		piece_waste.append(old)
	piece_instances[index] = pi
	var sheet_i := 0
	var parts := String(_cut_ctx.sheet_id).split("#")
	if parts.size() == 2:
		sheet_i = int(parts[1])
	for c in r.get("stock_crack_lines", []):
		var seen := false
		for d in stock_damage:
			if d.crack == c:
				seen = true
		if not seen:
			stock_damage.append({"glass_id": String(_cut_ctx.glass.glass_id), "sheet": sheet_i,
				"stock_id": String(_cut_ctx.sheet_id) if parts.size() != 2 else "", "crack": c})


var _pending_out := {}  ## {index, cracked}: the cut that just ended, applied when the minigame closes


func _on_cut_result(r: Dictionary) -> void:
	if cut_piece < 0:
		return
	_store_cut_instance(cut_piece, r)
	var prev: Dictionary = cut_results.get(cut_piece, {})
	var recuts := int(prev.get("recuts", 0)) + (1 if bool(prev.get("cracked", false)) and not bool(r.get("repaired", false)) else 0)
	cut_results[cut_piece] = {"grade": String(r.get("grade", "?")), "total": float(r.get("total", 0.0)),
		"accuracy": float(r.get("accuracy", 0.0)), "perfect": bool(r.get("perfect", false)),
		"cracked": bool(r.get("cracked", false)), "time": float(r.get("time", 0.0)),
		"relief_missed": 1 if bool(r.get("relief_needed", false)) and not bool(r.get("relief_ok", true)) else 0,
		"recuts": recuts, "repaired": bool(r.get("repaired", false)), "repair_quality": String(r.get("repair_quality", ""))}
	if layout_view != null:  # the blank comes apart once the minigame closes and the view zooms out
		_pending_out = {"index": cut_piece, "cracked": bool(r.get("cracked", false)) and not bool(r.get("repaired", false))}
	cut_refresh()


## Job complete card: shown once every placed piece has a finished (uncracked) result.
func _cut_done_refresh(q: Array, done: int) -> void:
	for c in cut_done_box.get_children():
		cut_done_box.remove_child(c)
		c.queue_free()
	cut_summary = {}
	if q.is_empty() or done < q.size():
		return
	var js := JobSummary.build(layout_view.layout_all(), layout_view.stats(), cut_results, canvas.safety_issues)
	js.merge(EdgeRun.summary(edge_results), true)  # edge_* metrics for the bench ribbons
	var ev := Accolades.evaluate(js)
	cut_summary = {"summary": js, "eval": ev}
	var t := Label.new()
	t.text = "Job complete"
	t.add_theme_font_size_override("font_size", 16)
	cut_done_box.add_child(t)
	var counts := {}
	for p in js.pieces:
		counts[p.grade] = int(counts.get(p.grade, 0)) + 1
	var parts: Array = []
	for gr in ["S", "A", "B", "C"]:
		if counts.has(gr):
			parts.append("%d x %s" % [counts[gr], gr])
	var l := Label.new()
	l.theme_type_variation = "DimLabel"
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.text = "Grades: %s\nTime %ds, recuts %d, ribbon multiplier x%.2f" % [", ".join(parts), roundi(js.total_time), js.recuts, ev.multiplier]
	cut_done_box.add_child(l)
	cut_done_box.add_child(Accolades.ribbon_card(ev.earned))
	var b := Button.new()
	b.text = "Finish"
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(show_step.bind(STEP_FINISH))
	cut_done_box.add_child(b)


func cut_close() -> void:
	if cut_game != null:
		cut_game.hide()  # freed at frame end: it may still be inside its own input handler
		cut_game.queue_free()
	cut_game = null
	cut_piece = -1
	overlay_active = false
	if layout_view != null:
		layout_view.set_process_unhandled_key_input(true)
	var out := _pending_out
	_pending_out = {}
	if layout_view != null and layout_view._board.focus_t > 0.0:
		var tw: Tween = layout_view._board.zoom_to(Rect2(), false)
		if not out.is_empty():
			tw.finished.connect(_finish_out.bind(out))
			out = {}
	if not out.is_empty():
		_finish_out(out)
	if step == STEP_LAYOUT:
		cut_refresh()


## After a shape cut: the piece pops out of its blank (or the cracked blank crumbles).
func _finish_out(out: Dictionary) -> void:
	if layout_view == null:
		return
	layout_view.break_out(int(out.index), bool(out.cracked))
	if step == STEP_LAYOUT:
		cut_refresh()


# ---------- Grind / Foil / Solder: queue + Edge Run ----------

func _edge_card() -> Control:
	var card := PanelContainer.new()
	card.theme_type_variation = "Card"
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	card.add_child(box)
	edge_progress = Label.new()
	edge_progress.add_theme_font_size_override("font_size", 16)
	box.add_child(edge_progress)
	edge_hint = Label.new()
	edge_hint.theme_type_variation = "DimLabel"
	edge_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(edge_hint)
	edge_list = VBoxContainer.new()
	edge_list.add_theme_constant_override("separation", 3)
	box.add_child(edge_list)
	var skip := Button.new()
	skip.name = "SkipStep"
	skip.theme_type_variation = "SmallButton"
	skip.focus_mode = Control.FOCUS_NONE
	skip.text = "Skip this step"
	skip.tooltip_text = "Move on without the minigame (no grades for this step)"
	skip.pressed.connect(func() -> void: show_step(next_step(step)))
	box.add_child(skip)
	return card


func edge_refresh() -> void:
	if edge_list == null or not EDGE_MODES.has(step):
		return
	var modes: Array = EDGE_MODES[step]
	for c in edge_list.get_children():
		edge_list.remove_child(c)
		c.queue_free()
	var q := cut_queue()
	var done := {}
	for m in modes:
		done[m] = 0
	for it in q:
		var res := {}
		for m in modes:
			var r: Dictionary = edge_results.get(m, {}).get(it.index, {})
			res[m] = r
			if not r.is_empty():
				done[m] += 1
		edge_list.add_child(_edge_row(it, res, modes))
	var verb := {"grind": "ground", "foil": "foiled", "solder": "soldered"}
	var parts: Array[String] = []
	for m in modes:
		parts.append(("%d / %d %s" % [done[m], q.size(), verb[m]]) if parts.is_empty() else ("%d %s" % [done[m], verb[m]]))
	edge_progress.text = ", ".join(parts)
	var how := "Click a piece: it grinds first, then goes straight to foil. The G / F buttons redo either one." if modes.size() > 1 else "Click a piece."
	edge_hint.text = "%s\n%s Hold Space / LMB to work the edge, A / D or the wheel steers, E or click on each corner. No timer." % [STEP_SOON[step][1], how]
	if q.is_empty():
		var l := Label.new()
		l.theme_type_variation = "DimLabel"
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.text = "Nothing on the bench yet: assign glass, then place pieces in Layout."
		edge_list.add_child(l)


## The mode a click on a piece's row starts: the first of this tab's modes it hasn't had yet.
func edge_next_mode(index: int) -> String:
	var modes: Array = EDGE_MODES.get(step, [])
	if modes.is_empty():
		return ""
	for m in modes:
		if not edge_results.get(m, {}).has(index):
			return String(m)
	return String(modes[0])


func _edge_row(it: Dictionary, res: Dictionary, modes: Array) -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	var sw := ColorRect.new()
	sw.custom_minimum_size = Vector2(18, 18)
	sw.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	sw.color = layout_view.glass_color(it.glass_id)
	sw.mouse_filter = Control.MOUSE_FILTER_PASS
	row.add_child(sw)
	var b := Button.new()
	b.theme_type_variation = "SmallButton"
	b.focus_mode = Control.FOCUS_NONE
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.clip_text = true
	var gname := layout_view.glass_name(it.glass_id)
	b.text = "#%d  %s" % [it.number, gname]
	var nxt := edge_next_mode(int(it.index))
	b.tooltip_text = "%s piece %d (%s)" % [nxt.capitalize(), it.number, gname]
	b.pressed.connect(func() -> void: edge_piece_start(int(it.index)))
	row.add_child(b)
	for m in modes:
		var r: Dictionary = res.get(m, {})
		var tag: Control
		if modes.size() > 1:  # a small button per stage: shows its grade, click to (re)do that stage
			var tb := Button.new()
			tb.name = "Tag_" + String(m)
			tb.theme_type_variation = "SmallButton"
			tb.focus_mode = Control.FOCUS_NONE
			tb.custom_minimum_size.x = 40
			var letter := String(m).substr(0, 1).to_upper()
			tb.text = letter + " " + (String(r.get("grade", "?")) if not r.is_empty() else "-")
			tb.tooltip_text = ("%s: grade %s, score %d / 100. Click to redo." % [String(m).capitalize(), r.get("grade", "?"), roundi(float(r.get("score", 0)))]
				if not r.is_empty() else "%s this piece" % String(m).capitalize())
			if not r.is_empty():
				tb.add_theme_color_override("font_color", ACCENT)
			tb.pressed.connect(func() -> void: edge_piece_start(int(it.index), String(m)))
			tag = tb
		else:
			var lab := Label.new()
			lab.custom_minimum_size.x = 34
			lab.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			if r.is_empty():
				lab.text = "-"
				lab.theme_type_variation = "DimLabel"
			else:
				lab.text = String(r.get("grade", "?"))
				lab.tooltip_text = "Grade %s, score %d / 100, %d slip(s)" % [lab.text, roundi(float(r.get("score", 0))), int(r.get("slips", 0))]
				lab.add_theme_color_override("font_color", ACCENT)
			tag = lab
		row.add_child(tag)
	row.set_meta("piece", int(it.index))
	# hovering a row lights its piece on the board (and shows its sheet)
	b.mouse_entered.connect(func() -> void:
		if layout_view != null and cut_game == null:
			layout_view.focus_piece(int(it.index)))
	return row


## Opens Edge Run full-window for one placed piece. mode "" = the next stage this tab still needs
## (Grind & foil: grind, then foil).
func edge_piece_start(index: int, mode := "") -> EdgeRun:
	if edge_game != null:
		return edge_game
	if not EDGE_MODES.has(step):
		return null
	var it: Dictionary = {}
	for q in cut_queue():
		if int(q.index) == index:
			it = q
	if it.is_empty():
		return null
	var g := (load(EDGE_SCENE) as PackedScene).instantiate() as EdgeRun
	g.autostart_demo = false
	add_child(g)
	edge_game = g
	edge_piece = index
	overlay_active = true
	var m := mode if mode != "" else edge_next_mode(index)
	# the piece as it came off the cutting bench (its real cut edge), not the design outline
	var shape: PackedVector2Array = it.poly
	var pi: PieceInstance = piece_instances.get(index, null)
	if pi != null and pi.status != "design" and pi.current_poly.size() >= 3:
		shape = pi.current_on_sheet()
	g.start(shape, {"name": layout_view.glass_name(it.glass_id), "color": layout_view.glass_color(it.glass_id),
		"piece_label": str(it.number)}, m)
	g.finished.connect(_on_edge_result)
	g.dismissed.connect(func(_r: Dictionary) -> void:
		edge_close()
		# Grind & foil: a freshly ground piece goes straight on to foil
		if m == "grind" and EDGE_MODES.get(step, []).has("foil") and edge_results.get("grind", {}).has(index) \
				and not edge_results.get("foil", {}).has(index):
			edge_piece_start.call_deferred(index, "foil"))
	g.cancelled.connect(edge_close)
	return g


func _on_edge_result(r: Dictionary) -> void:
	if edge_piece < 0:
		return
	var m := String(r.get("mode", ""))
	if not edge_results.has(m):
		edge_results[m] = {}
	edge_results[m][edge_piece] = r.duplicate()
	edge_refresh()


func edge_close() -> void:
	if edge_game != null:
		edge_game.hide()  # freed at frame end: it may still be inside its own input handler
		edge_game.queue_free()
	edge_game = null
	edge_piece = -1
	overlay_active = false
	edge_refresh()


func _soon_card() -> Control:
	var card := PanelContainer.new()
	card.theme_type_variation = "Card"
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	card.add_child(box)
	soon_icon = Label.new()
	soon_icon.add_theme_font_size_override("font_size", 56)
	soon_icon.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	soon_icon.add_theme_color_override("font_color", ACCENT)
	box.add_child(soon_icon)
	soon_text = Label.new()
	soon_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(soon_text)
	return card


func _pattern_card() -> Control:
	var card := PanelContainer.new()
	card.name = "PatternWindow"
	card.theme_type_variation = "Card"
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	card.add_child(box)
	var head := HBoxContainer.new()
	head.name = "PatternHead"
	var ttl := Label.new()
	ttl.text = "Print pattern"
	ttl.add_theme_font_size_override("font_size", 16)
	ttl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(ttl)
	var close := Button.new()
	close.text = "×"
	close.flat = true
	close.focus_mode = Control.FOCUS_NONE
	close.tooltip_text = "Close (the Print pattern button on the ribbon brings it back)"
	close.pressed.connect(func() -> void: set_pattern_window(false))
	head.add_child(close)
	box.add_child(head)
	var g := GridContainer.new()
	g.columns = 2
	g.add_theme_constant_override("h_separation", 8)
	g.add_theme_constant_override("v_separation", 4)
	box.add_child(g)
	pat["paper"] = _pat_option(g, "Paper", ["Letter", "Ledger"])
	(pat["paper"] as OptionButton).select(1 if _load_setting("paper", "letter") == "ledger" else 0)
	pat["orient"] = _pat_option(g, "Orientation", ["Auto", "Portrait", "Landscape"])
	pat["margin"] = _pat_spin(g, "Margin (in)", 0.25, 0.0, 2.0)
	pat["overlap"] = _pat_spin(g, "Overlap (in)", 0.5, 0.0, 3.0)
	# Ink-saving glass colour: index matches PE.FILL_MODES.
	pat["fill"] = _pat_option(g, "Color fill", ["None", "Light tint", "Hatch", "Outline"])
	(pat["fill"] as OptionButton).select(maxi(0, PE.FILL_MODES.find(_load_setting("pattern_fill", "tint"))))
	(pat["fill"] as OptionButton).tooltip_text = "How glass colour prints: none, a ~14% tint, thin hatch lines or a thick inner band"
	(pat["fill"] as OptionButton).item_selected.connect(func(i: int) -> void: _save_setting("pattern_fill", PE.FILL_MODES[i]))
	for k in [["numbers", "Numbers", true], ["names", "Glass key (codes on pieces, names in a key)", false], ["cal", "Calibration square", true]]:
		var cb := CheckBox.new()
		cb.text = k[1]
		cb.button_pressed = k[2]
		cb.focus_mode = Control.FOCUS_NONE
		cb.toggled.connect(func(_on: bool) -> void: _pat_refresh())
		box.add_child(cb)
		pat[k[0]] = cb
	var pages := Label.new()
	pages.theme_type_variation = "DimLabel"
	pages.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(pages)
	pat["pages"] = pages
	# Saves straight into the export folder (no file picker), then says where.
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	for k in [["Pattern PDF", "pdf", false, "The full-size pattern, tiled over pages, with the glass key"],
			["Pattern SVG", "svg", false, "The pattern as SVG files, one per page"],
			["Templates PDF", "pdf", true, "Each piece's target shape at 1:1 with its number, glass letter and grain arrow, packed on Letter label sheets"]]:
		var b := Button.new()
		b.text = k[0]
		b.tooltip_text = k[3]
		b.focus_mode = Control.FOCUS_NONE
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var fmt: String = k[1]
		var tpl: bool = k[2]
		b.pressed.connect(func() -> void: export_to_folder(fmt, tpl))
		row.add_child(b)
	box.add_child(row)
	var res := Label.new()
	res.name = "ExportResult"
	res.theme_type_variation = "DimLabel"
	res.autowrap_mode = TextServer.AUTOWRAP_ARBITRARY
	res.text = "Saves to %s" % export_dir()
	box.add_child(res)
	pat["result"] = res
	var row2 := HBoxContainer.new()
	row2.add_theme_constant_override("separation", 6)
	var ob := Button.new()
	ob.text = "Open folder"
	ob.focus_mode = Control.FOCUS_NONE
	ob.pressed.connect(func() -> void:
		DirAccess.make_dir_recursive_absolute(export_dir())
		OS.shell_open(export_dir()))
	row2.add_child(ob)
	var cb := Button.new()
	cb.text = "Change folder..."
	cb.focus_mode = Control.FOCUS_NONE
	cb.pressed.connect(func() -> void:
		var d := _dialog(FileDialog.FILE_MODE_OPEN_DIR)
		d.current_dir = export_dir()
		d.dir_selected.connect(func(dir: String) -> void:
			_save_setting("export_dir", dir)
			res.text = "Saves to %s" % dir
			d.queue_free()))
	row2.add_child(cb)
	box.add_child(row2)
	return card


## Where pattern exports go: the chosen folder, else Documents/Glass Bench.
func export_dir() -> String:
	var d := _load_setting("export_dir", "")
	if d != "" and DirAccess.dir_exists_absolute(d):
		return d
	var docs := OS.get_system_dir(OS.SYSTEM_DIR_DOCUMENTS)
	if docs == "":
		docs = OS.get_user_data_dir()
	return docs.path_join("Glass Bench")


## Pattern / template export without a file picker: writes into export_dir() and reports the
## full path, or the exact error, under the buttons and in the command line. Returns pages saved.
func export_to_folder(fmt: String, templates := false) -> int:
	var res: Label = pat.get("result")
	var dir := export_dir()
	var err := DirAccess.make_dir_recursive_absolute(dir)
	if err != OK and not DirAccess.dir_exists_absolute(dir):
		_export_report("Export failed: could not make the folder %s (%s)." % [dir, error_string(err)])
		return 0
	var base := canvas.project.name.strip_edges().validate_filename().replace(" ", "_")
	if base == "":
		base = "pattern"
	var path := dir.path_join(base + ("_templates" if templates else "") + "." + fmt)
	if res:
		res.text = "Exporting..."  # if this stays, the exporter itself failed
	var n := export_pattern(path, fmt, templates)
	if n > 0:
		_export_report("Saved %d page%s to %s" % [n, "" if n == 1 else "s", path if fmt == "pdf" or n == 1 else dir])
	else:
		_export_report("Export failed: could not write %s (%s)." % [path, error_string(FileAccess.get_open_error())])
	return n


func _export_report(msg: String) -> void:
	var res: Label = pat.get("result")
	if res:
		res.text = msg
	_set_status(msg)
	_cmd_log(msg)


func _pat_option(g: GridContainer, label: String, names: Array) -> OptionButton:
	g.add_child(_small_label(label))
	var o := OptionButton.new()
	o.focus_mode = Control.FOCUS_NONE
	o.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for n in names:
		o.add_item(n)
	o.item_selected.connect(func(_i: int) -> void: _pat_refresh())
	g.add_child(o)
	return o


func _pat_spin(g: GridContainer, label: String, val: float, lo: float, hi: float) -> SpinBox:
	g.add_child(_small_label(label))
	var sp := SpinBox.new()
	sp.min_value = lo
	sp.max_value = hi
	sp.step = 0.05
	sp.value = val
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sp.value_changed.connect(func(_v: float) -> void: _pat_refresh())
	g.add_child(sp)
	return sp


func _pat_paper() -> String:
	return "ledger" if (pat["paper"] as OptionButton).selected == 1 else "letter"


func _pat_layout() -> Dictionary:
	var o: int = (pat["orient"] as OptionButton).selected
	return PE.page_layout(canvas.project.width_in, canvas.project.height_in, _pat_paper(),
		(pat["margin"] as SpinBox).value, (pat["overlap"] as SpinBox).value, o - 1)


func _pat_refresh() -> void:
	if pat.is_empty() or not pat.has("pages"):
		return
	var lay := _pat_layout()
	var n: int = lay.tiles.size()
	(pat["pages"] as Label).text = "1 page" if n == 1 else "%d pages (%d x %d, tiled with overlap)" % [n, lay.cols, lay.rows]
	if (pat["names"] as CheckBox).button_pressed and n > 1:
		(pat["pages"] as Label).text += " + glass key page"


func _pat_pieces() -> Array:
	if not canvas.pieces.is_empty() or canvas.show_pieces:
		return canvas.pieces
	var pr := canvas.project
	return PiecesLib.panel_pieces(pr.cut_shapes(), Rect2(0, 0, pr.width_in, pr.height_in), pr.panel_shape)


func _pat_glass_colors(pieces: Array) -> Dictionary:
	var cols := {}
	var res := GlassAssign.resolve(pieces, canvas.project.glass_assignments)
	for i in res:
		var gi: Dictionary = canvas.glass_info(str(res[i].glass_id))
		if gi.has("color"):
			cols[i] = Color.from_string(str(gi.color), Color.GRAY)
	return cols


func _pat_glass_names(pieces: Array) -> Dictionary:
	var names := {}
	var res := GlassAssign.resolve(pieces, canvas.project.glass_assignments)
	for i in res:
		var gi: Dictionary = canvas.glass_info(str(res[i].glass_id))
		if not gi.is_empty():
			names[i] = Brands.display(str(gi.name))
	return names


func _pat_opts(pieces: Array) -> Dictionary:
	var names := _pat_glass_names(pieces)
	var date := Time.get_date_dict_from_system()
	return {"numbers": (pat["numbers"] as CheckBox).button_pressed, "labels": (pat["names"] as CheckBox).button_pressed,
		"calibration": (pat["cal"] as CheckBox).button_pressed, "glass_names": names,
		"glass_colors": _pat_glass_colors(pieces), "fill": PE.FILL_MODES[maxi(0, (pat["fill"] as OptionButton).selected)],
		"margin": (pat["margin"] as SpinBox).value, "overlap": (pat["overlap"] as SpinBox).value,
		"landscape": (pat["orient"] as OptionButton).selected - 1,
		"date": "%04d-%02d-%02d" % [date.year, date.month, date.day]}


func _pat_export_dialog(fmt: String, templates := false) -> void:
	var d := _dialog(FileDialog.FILE_MODE_SAVE_FILE, "*.%s ; %s" % [fmt, fmt.to_upper()])
	d.current_file = canvas.project.name.to_snake_case() + ("_templates." if templates else ".") + fmt
	d.file_selected.connect(func(path: String) -> void:
		export_pattern(path, fmt, templates)
		d.queue_free())


## Writes the pattern. Returns the number of pages saved (0 on failure).
## templates: piece-template label sheets instead of the pattern (PDF only).
func export_pattern(path: String, fmt: String, templates := false) -> int:
	var pieces := _pat_pieces()
	var opts := _pat_opts(pieces)
	if templates:
		opts["templates"] = true
		fmt = "pdf"
	var lay := _pat_layout()
	var pr := canvas.project
	var count := 0
	if fmt == "pdf":
		if not path.ends_with(".pdf"):
			path += ".pdf"
		var f := FileAccess.open(path, FileAccess.WRITE)
		if f:
			f.store_buffer(PE.to_pdf(pr, pieces, _pat_paper(), opts))
			f.close()
			count = PE.page_count(pr, pieces, _pat_paper(), opts)
	else:
		var base := path.get_basename()
		var svgs := PE.to_svg_pages(pr, pieces, _pat_paper(), opts)
		for i in svgs.size():
			var p := base + ".svg" if svgs.size() == 1 else "%s_%s%d.svg" % [base, char(65 + i / lay.cols), i % lay.cols + 1]
			if i >= lay.tiles.size():
				p = "%s_key%s.svg" % [base, "" if svgs.size() - lay.tiles.size() == 1 else str(i - lay.tiles.size() + 1)]
			var f := FileAccess.open(p, FileAccess.WRITE)
			if f:
				f.store_string(svgs[i])
				f.close()
				count += 1
	if count == 0:
		_set_status("Export failed: could not write %s" % path)
	else:
		_set_status("Saved %d page%s to %s" % [count, "" if count == 1 else "s", path.get_base_dir() if fmt == "svg" and count > 1 else path])
		_cmd_log(status.text)
	return count


## Full-window Gallery preview of the finished panel (time of day, god rays, patina). Esc closes.
func open_gallery() -> GalleryView:
	if gallery != null:
		return gallery
	canvas.refresh_pieces()
	gallery = (load(GALLERY_SCENE) as PackedScene).instantiate() as GalleryView
	gallery.setup(canvas)
	add_child(gallery)
	overlay_active = true
	gallery.closed.connect(func() -> void:
		gallery = null
		overlay_active = cut_game != null or edge_game != null)
	_cmd_log("Gallery: drag the time of day, toggle god rays, Snapshot saves a PNG. Esc closes.")
	return gallery


## 3D preview window (BenchPreview: a live Workspace3D docked in the canvas's top-right
## corner). BENCH3D / 3D / the ribbon button show or hide it (saved as "bench_preview").
## Global rects floating windows stick to: the 3D preview and floating side panels (not `exclude`).
func snap_targets(exclude: Node) -> Array:
	var out := []
	var cands: Array = [bench3d]
	for pm in [props_mover, side_mover, guide_mover, pattern_mover]:
		if pm != null and (pm as PanelMover).side == "float":
			cands.append((pm as PanelMover).panel)
	for c in cands:
		if c is Control and is_instance_valid(c) and c != exclude and (c as Control).is_visible_in_tree():
			out.append((c as Control).get_global_rect())
	return out


## The panel this step uses: Properties on Design, the step panel elsewhere.
func current_panel_mover() -> PanelMover:
	return props_mover if step == 0 else side_mover


## Ribbon Panel button: hide or show this step's side panel.
func toggle_side_panel() -> void:
	var pm := current_panel_mover()
	if pm:
		pm.set_hidden(not pm.hidden)


func _sync_panel_button() -> void:
	if ribbon != null and ribbon.has_method("sync_view"):
		ribbon.sync_view()


## Lights the ribbon's 3D bench button while the preview is open.
func _sync_bench_button() -> void:
	if ribbon != null and ribbon.has_method("sync_view"):
		ribbon.sync_view()


func toggle_bench3d() -> Control:
	return set_bench_preview(not is_instance_valid(bench3d))


func set_bench_preview(on: bool, persist := true) -> Control:
	if persist:
		_save_setting("bench_preview", "true" if on else "false")
	if not on:
		if is_instance_valid(bench3d):
			bench3d.close()
		bench3d = null
		_sync_bench_button()
		return null
	if is_instance_valid(bench3d):
		return bench3d
	canvas.refresh_pieces()
	var bp := BenchPreview.new()
	bp.setup(self, canvas)
	bench3d = bp
	canvas.add_child(bp)
	bp.closed.connect(func() -> void:
		if bench3d == bp:
			bench3d = null
		_sync_bench_button())
	_sync_bench_button()
	if persist:
		_cmd_log("3D preview: drag to orbit, Shift or right drag to pan, wheel zoom, double-click fits. BENCH3D hides it.")
	return bench3d
