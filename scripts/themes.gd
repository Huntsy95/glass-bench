extends RefCounted
## Color themes for the UI (main.gd) and the design canvas (design_canvas.gd).
## Every theme must define every key that "workshop" defines (see tests/test_themes.gd).

const _PAL_WORKSHOP := [
	Color(0.97, 0.60, 0.65), Color(0.60, 0.80, 0.97), Color(0.70, 0.93, 0.65),
	Color(0.99, 0.86, 0.55), Color(0.80, 0.70, 0.96), Color(0.62, 0.92, 0.88),
]
const _PAL_EARTH := [
	Color("b5655a"), Color("6f8f9a"), Color("8a9a5b"),
	Color("c9a14a"), Color("8b6f8f"), Color("5f8f7f"),
]
const _PAL_JEWEL := [
	Color("e0115f"), Color("0f6fde"), Color("0fa958"),
	Color("f2a900"), Color("8a2be2"), Color("00b3a4"),
]
const _PAL_NEON := [
	Color("ff2bd6"), Color("19e6ff"), Color("7dff3a"),
	Color("ffe629"), Color("a45bff"), Color("ff7a29"),
]
const _PAL_BLUEPRINT := [
	Color("8fd3ff"), Color("ffffff"), Color("62e0e8"),
	Color("b6c8ff"), Color("9fe6c8"), Color("ffe58a"),
]

const THEMES := [
	{
		"id": "workshop", "name": "Workshop",
		"accent": Color("f2b84b"), "ink": Color("0e1117"),
		"panel": Color("2b3242"), "panel_dark": Color("1f2430"),
		"button": Color("3a4357"), "button_hover": Color("46506a"),
		"text": Color("eef1f6"), "text_dim": Color("a9b3c4"),
		"text_disabled": Color("6b7385"), "disabled_border": Color("3a4357"),
		"text_on_accent": Color("0e1117"),
		"sb_off": Color("232836"), "sb_on": Color("3e8ed0"),
		"canvas_frame": Color("23262d"), "status_bar": Color("161a22"),
		"c_bench": Color("23262d"), "c_paper": Color("fbfaf6"), "c_paper_edge": Color("0e1117"),
		"c_paper_shadow": Color(0, 0, 0, 0.35), "c_paper_inner": Color(0, 0, 0, 0.25),
		"c_grid": Color(0.23, 0.63, 1.0, 0.35), "c_grid_major": Color(0.23, 0.63, 1.0, 0.6),
		"c_line": Color("2a2d33"), "c_hover": Color(0.95, 0.72, 0.29, 0.55),
		"c_select": Color("f2b84b"), "c_preview": Color("e9576b"), "c_snap": Color("e9576b"),
		"c_box": Color(0.23, 0.63, 1.0, 0.15), "c_cross": Color(0.19, 0.64, 0.42, 0.15),
		"c_cross_edge": Color("30a46c"), "c_x": Color("e5484d"), "c_y": Color("30a46c"),
		"c_z": Color("3e63dd"), "c_ink": Color("0e1117"), "c_handle": Color.WHITE,
		"piece_palette": _PAL_WORKSHOP, "piece_alpha": 0.25, "line_width": 1.0,
	},
	{
		"id": "daylight", "name": "Daylight",
		"accent": Color("e8a317"), "ink": Color("1c2230"),
		"panel": Color("e9ecf1"), "panel_dark": Color("d3d8e1"),
		"button": Color("f6f7fa"), "button_hover": Color("ffffff"),
		"text": Color("1c2230"), "text_dim": Color("535c6e"),
		"text_disabled": Color("97a0b0"), "disabled_border": Color("aab1bf"),
		"text_on_accent": Color("1c2230"),
		"sb_off": Color("dfe3ea"), "sb_on": Color("2f74c0"),
		"canvas_frame": Color("c4cad6"), "status_bar": Color("dde1e8"),
		"c_bench": Color("c4cad6"), "c_paper": Color("ffffff"), "c_paper_edge": Color("1c2230"),
		"c_paper_shadow": Color(0, 0, 0, 0.2), "c_paper_inner": Color(0, 0, 0, 0.2),
		"c_grid": Color(0.2, 0.5, 0.9, 0.28), "c_grid_major": Color(0.2, 0.5, 0.9, 0.5),
		"c_line": Color("20242c"), "c_hover": Color(0.91, 0.64, 0.09, 0.55),
		"c_select": Color("e8a317"), "c_preview": Color("d6334a"), "c_snap": Color("d6334a"),
		"c_box": Color(0.2, 0.5, 0.9, 0.15), "c_cross": Color(0.15, 0.6, 0.38, 0.15),
		"c_cross_edge": Color("1f8f58"), "c_x": Color("d93a3f"), "c_y": Color("1f8f58"),
		"c_z": Color("2f55c8"), "c_ink": Color("1c2230"), "c_handle": Color.WHITE,
		"piece_palette": _PAL_WORKSHOP, "piece_alpha": 0.3, "line_width": 1.0,
	},
	{
		"id": "parchment", "name": "Parchment",
		"accent": Color("c98a2b"), "ink": Color("3b2a1a"),
		"panel": Color("d8c19a"), "panel_dark": Color("c2a87c"),
		"button": Color("e6d3ad"), "button_hover": Color("f1e2c3"),
		"text": Color("33220f"), "text_dim": Color("69502f"),
		"text_disabled": Color("9c8660"), "disabled_border": Color("a58d63"),
		"text_on_accent": Color("33220f"),
		"sb_off": Color("cdb68c"), "sb_on": Color("8a5a2b"),
		"canvas_frame": Color("a58a5f"), "status_bar": Color("c9b185"),
		"c_bench": Color("a58a5f"), "c_paper": Color("f1e4c6"), "c_paper_edge": Color("3b2a1a"),
		"c_paper_shadow": Color(0.2, 0.1, 0.0, 0.35), "c_paper_inner": Color(0.25, 0.15, 0.05, 0.3),
		"c_grid": Color(0.45, 0.32, 0.15, 0.2), "c_grid_major": Color(0.45, 0.32, 0.15, 0.4),
		"c_line": Color("3b2514"), "c_hover": Color(0.79, 0.54, 0.17, 0.55),
		"c_select": Color("c2761a"), "c_preview": Color("a63a2a"), "c_snap": Color("a63a2a"),
		"c_box": Color(0.45, 0.32, 0.15, 0.15), "c_cross": Color(0.3, 0.45, 0.2, 0.18),
		"c_cross_edge": Color("5a7a30"), "c_x": Color("a63a2a"), "c_y": Color("5a7a30"),
		"c_z": Color("3f5f8f"), "c_ink": Color("3b2a1a"), "c_handle": Color("f1e4c6"),
		"piece_palette": _PAL_EARTH, "piece_alpha": 0.3, "line_width": 1.0,
	},
	{
		"id": "blueprint", "name": "Blueprint",
		"accent": Color("ffe14d"), "ink": Color("050f24"),
		"panel": Color("173a73"), "panel_dark": Color("0f2a57"),
		"button": Color("20498c"), "button_hover": Color("2b5ba6"),
		"text": Color("e6f3ff"), "text_dim": Color("9cc4ef"),
		"text_disabled": Color("5f80ad"), "disabled_border": Color("2a4f8a"),
		"text_on_accent": Color("050f24"),
		"sb_off": Color("0c2249"), "sb_on": Color("1fb5d6"),
		"canvas_frame": Color("0a1f45"), "status_bar": Color("091a3a"),
		"c_bench": Color("0a1f45"), "c_paper": Color("1a4a9e"), "c_paper_edge": Color("e6f3ff"),
		"c_paper_shadow": Color(0, 0, 0, 0.4), "c_paper_inner": Color(1, 1, 1, 0.35),
		"c_grid": Color(0.6, 0.85, 1.0, 0.2), "c_grid_major": Color(0.6, 0.9, 1.0, 0.42),
		"c_line": Color("f2faff"), "c_hover": Color(1.0, 0.88, 0.3, 0.45),
		"c_select": Color("ffe14d"), "c_preview": Color("ff8fb0"), "c_snap": Color("ff8fb0"),
		"c_box": Color(0.6, 0.9, 1.0, 0.15), "c_cross": Color(0.5, 1.0, 0.8, 0.15),
		"c_cross_edge": Color("62f0c0"), "c_x": Color("ff7a8a"), "c_y": Color("62f0c0"),
		"c_z": Color("7fb0ff"), "c_ink": Color("050f24"), "c_handle": Color.WHITE,
		"piece_palette": _PAL_BLUEPRINT, "piece_alpha": 0.22, "line_width": 1.0,
	},
	{
		"id": "lightbox", "name": "Lightbox",
		"accent": Color("ffb938"), "ink": Color("050505"),
		"panel": Color("2a2a2e"), "panel_dark": Color("1b1b1e"),
		"button": Color("3a3a40"), "button_hover": Color("4a4a52"),
		"text": Color("f4f1ea"), "text_dim": Color("b0aca2"),
		"text_disabled": Color("707070"), "disabled_border": Color("3a3a40"),
		"text_on_accent": Color("050505"),
		"sb_off": Color("232326"), "sb_on": Color("d9892b"),
		"canvas_frame": Color("0c0c0e"), "status_bar": Color("141416"),
		"c_bench": Color("0c0c0e"), "c_paper": Color("fff6e0"), "c_paper_edge": Color("050505"),
		"c_paper_shadow": Color(1.0, 0.85, 0.5, 0.12), "c_paper_inner": Color(0, 0, 0, 0.3),
		"c_grid": Color(0.45, 0.35, 0.2, 0.2), "c_grid_major": Color(0.45, 0.35, 0.2, 0.4),
		"c_line": Color("2b2b2e"), "c_hover": Color(1.0, 0.7, 0.2, 0.55),
		"c_select": Color("ff9d00"), "c_preview": Color("e0115f"), "c_snap": Color("e0115f"),
		"c_box": Color(0.2, 0.5, 0.9, 0.15), "c_cross": Color(0.15, 0.65, 0.4, 0.18),
		"c_cross_edge": Color("1f9f60"), "c_x": Color("e0115f"), "c_y": Color("0fa958"),
		"c_z": Color("0f6fde"), "c_ink": Color("050505"), "c_handle": Color.WHITE,
		"piece_palette": _PAL_JEWEL, "piece_alpha": 0.45, "line_width": 1.6,
	},
	{
		"id": "night_shift", "name": "Night Shift",
		"accent": Color("ff2bd6"), "ink": Color("000000"),
		"panel": Color("15151f"), "panel_dark": Color("0a0a10"),
		"button": Color("23233a"), "button_hover": Color("30305a"),
		"text": Color("ffffff"), "text_dim": Color("8ff3ff"),
		"text_disabled": Color("5a5a75"), "disabled_border": Color("2a2a45"),
		"text_on_accent": Color("000000"),
		"sb_off": Color("0f0f18"), "sb_on": Color("00c8e6"),
		"canvas_frame": Color("07070c"), "status_bar": Color("050509"),
		"c_bench": Color("07070c"), "c_paper": Color("1a1a22"), "c_paper_edge": Color("19e6ff"),
		"c_paper_shadow": Color(0, 0, 0, 0.5), "c_paper_inner": Color(1, 0.17, 0.84, 0.4),
		"c_grid": Color(0.1, 0.9, 1.0, 0.18), "c_grid_major": Color(0.1, 0.9, 1.0, 0.4),
		"c_line": Color("f5f5ff"), "c_hover": Color(1.0, 0.17, 0.84, 0.5),
		"c_select": Color("ff2bd6"), "c_preview": Color("7dff3a"), "c_snap": Color("7dff3a"),
		"c_box": Color(0.1, 0.9, 1.0, 0.15), "c_cross": Color(1.0, 0.17, 0.84, 0.15),
		"c_cross_edge": Color("ff2bd6"), "c_x": Color("ff4060"), "c_y": Color("7dff3a"),
		"c_z": Color("19e6ff"), "c_ink": Color("000000"), "c_handle": Color("ffffff"),
		"piece_palette": _PAL_NEON, "piece_alpha": 0.3, "line_width": 1.0,
	},
]


static func ids() -> Array:
	return THEMES.map(func(t: Dictionary) -> String: return t["id"])


static func get_theme(id: String) -> Dictionary:
	for t in THEMES:
		if t["id"] == id:
			return t
	return THEMES[0]
