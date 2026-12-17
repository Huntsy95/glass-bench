shader_type spatial;
// Cut glass on the pattern: tinted, see-through by opacity type, toon highlight
// and a soft fresnel rim. No shadows (transparent).
render_mode blend_mix, depth_draw_opaque, cull_back, shadows_disabled;
uniform vec4 tint : source_color = vec4(0.6, 0.8, 0.9, 1.0);
uniform float alpha = 0.5;
uniform float streak = 0.0;  // 0 smooth, >0 adds a soft streak / ripple variation
uniform float grain = 0.0;   // streak direction (radians)
uniform float relief = 0.0;  // 1 on textured glass with a faceted top: more glints, facet shading

uniform vec3 rim_dir = vec3(-0.45, 0.35, -0.82);  // world-space soft rim light
uniform vec4 rim_color : source_color = vec4(1.0, 0.94, 0.84, 1.0);
uniform float rim_energy = 0.35;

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
	float along = dot(wpos.xz, vec2(-d.y, d.x));
	float s = vnoise(vec2(along * 2.2, dot(wpos.xz, d) * 0.25));
	s = floor(s * 3.0) / 3.0;
	vec3 col = tint.rgb * (1.0 + streak * (s - 0.5) * 0.16);
	ALBEDO = col;
	float fres = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	EMISSION = col * 0.06;
	// cartoon sheen: two thin diagonal glints in world space
	float g = fract((wpos.x + wpos.z) * 0.09);
	float glint = step(abs(g - 0.5), 0.012) + step(abs(g - 0.535), 0.004);
	EMISSION += vec3(glint * 0.5);
	// Soft rim: grazing views toward the rim light catch a warm sheen across the glass.
	vec3 rv = normalize((VIEW_MATRIX * vec4(rim_dir, 0.0)).xyz);
	float rim = fres * smoothstep(-0.3, 0.8, dot(-VIEW, rv) * 0.5 + 0.5);
	EMISSION += rim_color.rgb * rim * rim_energy;
	ALPHA = clamp(alpha + fres * 0.25 + glint * 0.3 + rim * 0.15, 0.0, 1.0);
	ROUGHNESS = 0.2;
}

void light() {
	float ndl = dot(NORMAL, LIGHT);
	float lit = smoothstep(0.0, 0.06, ndl);
	float facet = mix(1.0, 0.65 + 0.35 * clamp(ndl, 0.0, 1.0), relief);
	DIFFUSE_LIGHT += LIGHT_COLOR / PI * mix(0.6, 1.0, lit) * facet;
	vec3 h = normalize(LIGHT + VIEW);
	SPECULAR_LIGHT += step(mix(0.985, 0.965, relief), dot(NORMAL, h)) * LIGHT_COLOR / PI * mix(0.9, 1.3, relief);
}
