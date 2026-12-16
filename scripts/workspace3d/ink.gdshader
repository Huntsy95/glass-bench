shader_type spatial;
// Flat ink (glass rims and edges, axis rods): no lighting, no shadow casting.
render_mode unshaded, shadows_disabled, cull_disabled;
uniform vec4 ink : source_color = vec4(0.055, 0.067, 0.09, 1.0);

void fragment() {
	ALBEDO = ink.rgb;
}
