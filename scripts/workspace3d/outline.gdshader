shader_type spatial;
// Inverted hull: drawn on a slightly inflated copy of a mesh with front faces culled,
// so only the rim around the silhouette shows as a chunky ink line.
render_mode unshaded, cull_front, shadows_disabled;
uniform vec4 ink : source_color = vec4(0.055, 0.067, 0.09, 1.0);
uniform float grow = 0.0;  // extra push along the normal (inches) for smooth meshes

void vertex() {
	VERTEX += NORMAL * grow;
}

void fragment() {
	ALBEDO = ink.rgb;
}
