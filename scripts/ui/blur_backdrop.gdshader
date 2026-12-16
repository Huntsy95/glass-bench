shader_type canvas_item;
// Full-window frosted backdrop for the F1 controls overlay: blurs and darkens what is
// already drawn. hint_screen_texture works on Forward+ and GL Compatibility. Mipmap LOD gives
// a wide cheap blur where the renderer builds screen mipmaps; the spiral taps keep it smooth
// (and still blurred) where it does not.
uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap, repeat_disable;
uniform float amount : hint_range(0.0, 1.0) = 0.0;  // animated 0 -> 1
uniform vec4 tint : source_color = vec4(0.0, 0.0, 0.0, 1.0);
uniform float darken : hint_range(0.0, 1.0) = 0.22;
uniform float max_lod = 3.0;
uniform float radius_px = 14.0;

void fragment() {
	float lod = amount * max_lod;
	vec2 px = SCREEN_PIXEL_SIZE * radius_px * amount;
	vec3 acc = textureLod(screen_tex, SCREEN_UV, lod).rgb * 0.6;
	float w = 0.6;
	for (int i = 0; i < 16; i++) {
		float fi = float(i);
		float r = sqrt((fi + 0.5) / 16.0);
		float a = fi * 2.39996;
		float wt = 1.0 - 0.5 * r;
		acc += textureLod(screen_tex, SCREEN_UV + vec2(cos(a), sin(a)) * r * px, lod).rgb * wt;
		w += wt;
	}
	vec3 c = acc / w;
	float l = dot(c, vec3(0.299, 0.587, 0.114));
	c = mix(c, vec3(l), 0.25 * amount);
	c = mix(c, tint.rgb, darken * amount);
	COLOR = vec4(c, 1.0);
}
