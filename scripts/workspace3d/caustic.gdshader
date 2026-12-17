shader_type spatial;
// Fake caustic: the color a glass piece throws onto the paper. Multiplies the paper by a
// pale version of the glass color, fading toward its soft edge (UV.x = 0 rim .. 1 inside).
render_mode blend_mul, unshaded, depth_draw_never, cull_disabled, shadows_disabled;
uniform vec4 tint : source_color = vec4(0.6, 0.8, 0.9, 1.0);
uniform float strength = 0.35;

void fragment() {
	float k = strength * smoothstep(0.0, 1.0, UV.x);
	ALBEDO = mix(vec3(1.0), tint.rgb, k);
}
