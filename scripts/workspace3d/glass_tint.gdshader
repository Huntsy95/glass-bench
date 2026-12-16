shader_type spatial;
// Cathedral (see-through) glass: multiplies what is under it by its color, so the
// pattern lines stay crisp and the color deepens like real glass on paper.
// A glass.gdshader next pass adds the toon highlight and fresnel rim.
render_mode blend_mul, unshaded, depth_draw_never, cull_back, shadows_disabled;
uniform vec4 tint : source_color = vec4(0.6, 0.8, 0.9, 1.0);
uniform float strength = 0.85;
uniform float streak = 0.0;
uniform float grain = 0.0;

varying vec3 wpos;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), u.x),
		mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x), u.y);
}

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 d = vec2(cos(grain), sin(grain));
	float s = vnoise(vec2(dot(wpos.xz, vec2(-d.y, d.x)) * 2.2, dot(wpos.xz, d) * 0.25));
	s = floor(s * 3.0) / 3.0;
	float k = clamp(strength + streak * (s - 0.5) * 0.25, 0.0, 1.0);
	ALBEDO = mix(vec3(1.0), tint.rgb, k);
}
