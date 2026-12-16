shader_type canvas_item;
render_mode blend_add, unshaded;
// Screen-space light scattering ("god rays") for the Gallery preview.
// For each pixel, march toward the light point and gather the lit panel texture
// (lead lines and opal block light; cathedral glass lets it through in color).
// Works on the Compatibility (OpenGL 3) renderer: one texture, fixed loop, no screen reads.

uniform sampler2D panel_tex : filter_linear, repeat_disable;
uniform vec4 panel_rect = vec4(0.4, 0.2, 0.2, 0.3); // x, y, w, h in this rect's UV
uniform vec2 light_pos = vec2(0.5, -0.4);           // light point in this rect's UV
uniform float strength = 0.6;
uniform float reach = 0.85;     // how far (fraction of the way to the light) a ray gathers
uniform float decay = 0.955;
uniform vec4 tint : source_color = vec4(1.0, 0.92, 0.8, 1.0);
uniform float aspect = 1.6;     // rect width / height, keeps the falloff round
uniform float floor_y = 0.8;    // rays fade below this (they hit the floor)
uniform float time_s = 0.0;

const int SAMPLES = 32;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453);
}

vec4 panel_at(vec2 uv) {
	vec2 q = (uv - panel_rect.xy) / panel_rect.zw;
	if (q.x < 0.0 || q.y < 0.0 || q.x > 1.0 || q.y > 1.0) {
		return vec4(0.0);
	}
	vec4 c = texture(panel_tex, q);
	// only bright, colored light scatters: lead and dark opal stay dark
	float lum = dot(c.rgb, vec3(0.3, 0.55, 0.15));
	return vec4(c.rgb * smoothstep(0.12, 0.6, lum) * c.a, c.a);
}

void fragment() {
	vec2 uv = UV;
	vec2 delta = (light_pos - uv) * (reach / float(SAMPLES));
	float jitter = hash(uv * 977.0 + fract(time_s * 0.05));
	vec2 p = uv + delta * jitter;
	vec3 acc = vec3(0.0);
	float w = 1.0;
	for (int i = 0; i < SAMPLES; i++) {
		acc += panel_at(p).rgb * w;
		w *= decay;
		p += delta;
	}
	acc /= float(SAMPLES);
	// keep the panel itself crisp: rays start where the glass ends
	vec2 q = (uv - panel_rect.xy) / panel_rect.zw;
	float inside = step(0.0, q.x) * step(0.0, q.y) * step(q.x, 1.0) * step(q.y, 1.0);
	acc *= 1.0 - inside * 0.85;
	// soften with distance from the panel and fade where the floor takes the light
	vec2 pc = panel_rect.xy + panel_rect.zw * 0.5;
	vec2 d = (uv - pc) * vec2(aspect, 1.0);
	float fall = 1.0 / (1.0 + dot(d, d) * 2.2);
	float floor_fade = 1.0 - smoothstep(floor_y, floor_y + 0.12, uv.y) * 0.6;
	// chunky, slightly posterized look to match the pixel art
	vec3 col = acc * tint.rgb * strength * 2.6 * fall * floor_fade;
	col = floor(col * 24.0 + jitter) / 24.0;
	COLOR = vec4(col, 1.0);
}
