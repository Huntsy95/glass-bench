shader_type spatial;
// Work surface on the bench, in world inches. mode 0 = Homasote (fibrous gray-beige
// board with old pin holes), mode 1 = green self-healing cutting mat with its grid.
uniform int mode = 0;
uniform vec4 base_color : source_color = vec4(0.62, 0.58, 0.5, 1.0);
uniform vec4 fiber_color : source_color = vec4(0.5, 0.46, 0.39, 1.0);
uniform vec4 fleck_color : source_color = vec4(0.74, 0.7, 0.61, 1.0);
uniform vec4 line_color : source_color = vec4(0.8, 0.9, 0.78, 1.0);
uniform vec2 board_size = vec2(36.0, 24.0);
uniform float shade = 0.45;

varying vec3 wpos;
varying vec3 wnrm;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), u.x),
		mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), u.x), u.y);
}
float grid_line(float v, float step_in, float w) {
	float d = abs(fract(v / step_in + 0.5) - 0.5) * step_in;
	float aa = fwidth(v) * 0.75 + 1e-4;
	return 1.0 - smoothstep(w - aa, w + aa, d);
}

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

uniform vec3 fill_dir = vec3(0.55, 0.45, 0.7);   // world-space, opposite side of the key
uniform vec4 fill_color : source_color = vec4(0.62, 0.7, 0.86, 1.0);
uniform float fill_energy = 0.16;  // shader-side fill: a 2nd light kills the key shadow on Compatibility

void fragment() {
	vec2 p = abs(wnrm.y) > 0.5 ? wpos.xz : (abs(wnrm.x) > 0.5 ? wpos.zy : wpos.xy);
	vec3 col = base_color.rgb;
	if (mode == 0) {
		float fib = 0.0;
		for (int k = 0; k < 4; k++) {
			float a = float(k) * 1.31 + 0.4;
			mat2 r = mat2(vec2(cos(a), sin(a)), vec2(-sin(a), cos(a)));
			vec2 q = r * p;
			fib += smoothstep(0.66, 0.8, vnoise(q * vec2(16.0, 2.6) + float(k) * 13.7));
		}
		float fleck = step(0.86, vnoise(p * 7.0 + 31.0));
		float blot = vnoise(p * 0.35);
		col = mix(col, col * 0.93, step(0.55, blot));
		col = mix(col, fiber_color.rgb, clamp(fib, 0.0, 1.0) * 0.4);
		col = mix(col, fleck_color.rgb, fleck * 0.5);
		// old pin holes
		vec2 cell = floor(p * 0.9);
		vec2 c = (cell + vec2(hash(cell), hash(cell + 3.1))) / 0.9;
		float hole = step(hash(cell + 7.7), 0.12) * (1.0 - step(0.03, length(p - c)));
		col = mix(col, vec3(0.2, 0.18, 0.15), hole);
	} else {
		vec2 g = wpos.xz + board_size * 0.5;  // grid from the mat's corner
		float minor = max(grid_line(g.x, 0.5, 0.012), grid_line(g.y, 0.5, 0.012));
		float major = max(grid_line(g.x, 1.0, 0.022), grid_line(g.y, 1.0, 0.022));
		float big = max(grid_line(g.x, 6.0, 0.04), grid_line(g.y, 6.0, 0.04));
		float diag = grid_line(g.x - g.y, 6.0 * 1.41421, 0.02) * 0.6;
		col = mix(col, line_color.rgb, minor * 0.35);
		col = mix(col, line_color.rgb, max(max(major, big), diag) * 0.9);
		col *= 0.96 + 0.04 * vnoise(p * 3.0);
		if (abs(wnrm.y) < 0.5) col = base_color.rgb * 0.8;
	}
	ALBEDO = col;
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
	vec3 wn = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	float fl = step(0.15, dot(wn, normalize(fill_dir)));
	EMISSION = ALBEDO * fill_color.rgb * fill_energy * fl;
}

void light() {
	float ndl = dot(NORMAL, LIGHT);
	float lit = smoothstep(0.0, 0.06, ndl) * smoothstep(0.15, 0.85, ATTENUATION);
	DIFFUSE_LIGHT += LIGHT_COLOR / PI * mix(shade, 1.0, lit);
}
