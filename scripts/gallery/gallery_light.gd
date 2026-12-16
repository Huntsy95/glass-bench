class_name GalleryLight
extends RefCounted
## Light math for the Gallery preview: sky by time of day, sun position, and how much
## light each kind of glass lets through. Pure functions, no nodes (easy to test).
## The numbers are artistic estimates, tuned to read well, not measured optics.

## Named times (hours, 24 h clock) for presets, tests and the command line.
const PRESETS := {"dawn": 6.3, "morning": 9.0, "noon": 12.5, "afternoon": 15.5,
	"golden": 18.2, "dusk": 19.7, "night": 22.0}
const SUNRISE := 5.8
const SUNSET := 20.0

## Sky keyframes: hour -> horizon, zenith, sun light color, light intensity, room ambient.
const KEYS := [
	[0.0, "#0b1030", "#03050f", "#7d8fc4", 0.06, "#1a2035"],
	[5.0, "#1b2148", "#060a1e", "#8090c8", 0.08, "#1e2438"],
	[6.3, "#f6a88a", "#4b5a9c", "#ffc0a0", 0.55, "#8a7a86"],
	[8.0, "#f7d7b0", "#6f9ad8", "#fff0d8", 0.85, "#c2bdb4"],
	[12.5, "#cfe9ff", "#3d86de", "#fffaf0", 1.0, "#d8d6d0"],
	[16.0, "#e8e4cc", "#4f8ad0", "#fff0cf", 0.95, "#d3cbbd"],
	[18.2, "#ffb15a", "#6c7cc0", "#ffb055", 0.9, "#c79e78"],
	[19.7, "#ef6f72", "#2c2d6e", "#ff7a58", 0.45, "#7a5868"],
	[21.0, "#1b2148", "#060a1e", "#8090c8", 0.08, "#1e2438"],
	[24.0, "#0b1030", "#03050f", "#7d8fc4", 0.06, "#1a2035"],
]

## Fraction of light the glass passes, by catalog opacity ("clear" cathedral, "semi", "opaque" opal).
const TRANSMIT := {"clear": 0.92, "semi": 0.62, "opaque": 0.34}
## Fraction of room light the glass bounces back toward you (opal glows under a lamp).
const REFLECT := {"clear": 0.10, "semi": 0.28, "opaque": 0.62}
## Milky scatter: opal pushes transmitted light toward a soft, even white.
const MILK := {"clear": 0.0, "semi": 0.12, "opaque": 0.22}

## Solder line finishes: base, highlight. "patina" is a cold blue-gray sheen.
const PATINAS := {
	"silver": {"name": "Bright solder", "base": "#9aa2ad", "hi": "#eef2f6"},
	"black": {"name": "Black patina", "base": "#1d1f24", "hi": "#5a6070"},
	"copper": {"name": "Copper patina", "base": "#7a3f22", "hi": "#d58a52"},
	"blue": {"name": "Cold blue patina", "base": "#34425a", "hi": "#8fa6c8"},
}
const BACKDROPS := {"window": "Window", "wall": "Wall", "lightbox": "Light box", "garden": "Garden"}
const LAMP := Color("#ffc87a")


static func hour_of(name_or_hour: Variant) -> float:
	if name_or_hour is String:
		return float(PRESETS.get(String(name_or_hour).to_lower(), 12.5))
	return fposmod(float(name_or_hour), 24.0)


## Sky at an hour: {horizon, zenith, sun (Color), intensity, ambient, elevation_deg, night, lamp}.
static func sky(hour: float) -> Dictionary:
	var h := fposmod(hour, 24.0)
	var i := 0
	while i < KEYS.size() - 2 and h >= float(KEYS[i + 1][0]):
		i += 1
	var a: Array = KEYS[i]
	var b: Array = KEYS[i + 1]
	var t := clampf((h - float(a[0])) / maxf(0.001, float(b[0]) - float(a[0])), 0.0, 1.0)
	t = t * t * (3.0 - 2.0 * t)
	var elev := sun_elevation(h)
	var night := elev < -4.0
	return {
		"horizon": Color(a[1]).lerp(Color(b[1]), t),
		"zenith": Color(a[2]).lerp(Color(b[2]), t),
		"sun": Color(a[3]).lerp(Color(b[3]), t),
		"intensity": lerpf(float(a[4]), float(b[4]), t),
		"ambient": Color(a[5]).lerp(Color(b[5]), t),
		"elevation_deg": elev,
		"night": night,
		"lamp": elev < 2.0,
	}


## Sun height above the horizon in degrees (negative after sunset).
static func sun_elevation(hour: float) -> float:
	var day := (fposmod(hour, 24.0) - SUNRISE) / (SUNSET - SUNRISE)
	return sin(day * PI) * 62.0 if day >= 0.0 and day <= 1.0 else -20.0


## Sun bearing in degrees: -60 (morning, left) to +60 (evening, right), plus the user's turn.
static func sun_azimuth(hour: float, turn_deg := 0.0) -> float:
	var day := clampf((fposmod(hour, 24.0) - SUNRISE) / (SUNSET - SUNRISE), 0.0, 1.0)
	return lerpf(-60.0, 60.0, day) + turn_deg


## The light arriving behind the panel: sun color mixed with sky, scaled by intensity.
static func back_light(s: Dictionary) -> Color:
	var c: Color = Color(s.sun).lerp(Color(s.horizon), 0.35)
	var k := float(s.intensity)
	return Color(c.r * k, c.g * k, c.b * k)


## Light in the room on the viewer's side (ambient, plus the lamp at night).
static func room_light(s: Dictionary, lamp_on := true) -> Color:
	var c: Color = s.ambient
	if lamp_on and bool(s.lamp):
		c = Color(c.r + LAMP.r * 0.8, c.g + LAMP.g * 0.8, c.b + LAMP.b * 0.8)
	return c


static func _op(opacity: String) -> String:
	return opacity if TRANSMIT.has(opacity) else "opaque"


## What you see through one piece: glass color x back light x transmission, milky for opal,
## plus room light bounced off the surface. Alpha is always 1 (the result is a flat swatch).
static func transmitted(glass: Color, opacity: String, back: Color, room := Color.BLACK) -> Color:
	var op := _op(opacity)
	var tr := float(TRANSMIT[op])
	var c := Color(glass.r * back.r * tr, glass.g * back.g * tr, glass.b * back.b * tr)
	var milk := float(MILK[op])
	if milk > 0.0:
		var lum := (back.r + back.g + back.b) / 3.0 * tr
		c = c.lerp(Color(lum, lum, lum).lerp(glass * lum, 0.5), milk)
	var rf := float(REFLECT[op])
	c = Color(c.r + glass.r * room.r * rf, c.g + glass.g * room.g * rf, c.b + glass.b * room.b * rf)
	return Color(clampf(c.r, 0.0, 1.0), clampf(c.g, 0.0, 1.0), clampf(c.b, 0.0, 1.0), 1.0)


## How strongly a piece throws colored light onto the room (0 for opal at night).
static func throw_strength(opacity: String, s: Dictionary) -> float:
	return float(TRANSMIT[_op(opacity)]) * float(s.intensity) * (1.0 if float(s.elevation_deg) > 0.0 else 0.0)


## Hour as "6:18 pm" and a friendly name for the time slider.
static func label(hour: float) -> String:
	var h := fposmod(hour, 24.0)
	var hh := int(h)
	var mm := int(round((h - hh) * 60.0))
	if mm == 60:
		hh += 1
		mm = 0
	var ap := "am" if hh % 24 < 12 else "pm"
	var h12 := hh % 12
	if h12 == 0:
		h12 = 12
	return "%s  %d:%02d %s" % [phase_name(h), h12, mm, ap]


static func phase_name(hour: float) -> String:
	var h := fposmod(hour, 24.0)
	if h < 5.5 or h >= 20.6:
		return "Night"
	if h < 7.5:
		return "Dawn"
	if h < 11.0:
		return "Morning"
	if h < 14.5:
		return "Noon"
	if h < 17.3:
		return "Afternoon"
	if h < 19.2:
		return "Golden hour"
	return "Dusk"
