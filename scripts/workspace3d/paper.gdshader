shader_type spatial;
// Printed pattern paper: white sheet; the panel area shows the pattern texture
// (ink lines and piece numbers), placed by world position so any mesh works.
uniform sampler2D pattern : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform vec2 panel_origin = vec2(-4.0, -4.0);  // world XZ of the design's (0, 0)
uniform vec2 panel_size = vec2(8.0, 8.0);
uniform vec4 paper : source_color = vec4(0.93, 0.92, 0.88, 1.0);
uniform float shade = 0.48;

varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 uv = (wpos.xz - panel_origin) / panel_size;
	vec3 col = paper.rgb;
	if (uv.x >= 0.0 && uv.y >= 0.0 && uv.x <= 1.0 && uv.y <= 1.0) {
		col = texture(pattern, uv).rgb * paper.rgb;
	}
	ALBEDO = col;
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
}

void light() {
	float ndl = dot(NORMAL, LIGHT);
	float lit = smoothstep(0.0, 0.06, ndl) * smoothstep(0.15, 0.85, ATTENUATION);
	DIFFUSE_LIGHT += LIGHT_COLOR / PI * mix(shade, 1.0, lit);
}
