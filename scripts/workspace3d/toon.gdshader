shader_type spatial;
// Cel shading: two light bands (lit / shade) with a hard terminator; the key light's
// shadow falls into the shade band. Works on Forward+ and Compatibility.
uniform vec4 albedo : source_color = vec4(1.0);
uniform float shade = 0.55;   // brightness of the shade band (0..1)
uniform float spec = 0.0;     // strength of a hard toon highlight

uniform vec3 fill_dir = vec3(0.55, 0.45, 0.7);   // world-space, opposite side of the key
uniform vec4 fill_color : source_color = vec4(0.62, 0.7, 0.86, 1.0);
uniform float fill_energy = 0.16;  // shader-side fill: a 2nd light kills the key shadow on Compatibility
uniform vec3 rim_dir = vec3(-0.45, 0.35, -0.82);  // world-space soft rim light (shader-side too)
uniform vec4 rim_color : source_color = vec4(1.0, 0.93, 0.82, 1.0);
uniform float rim_energy = 0.22;

void fragment() {
	ALBEDO = albedo.rgb;
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
	vec3 wn = normalize((INV_VIEW_MATRIX * vec4(NORMAL, 0.0)).xyz);
	float fl = step(0.15, dot(wn, normalize(fill_dir)));
	EMISSION = ALBEDO * fill_color.rgb * fill_energy * fl;
	float fres = 1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	float rim = smoothstep(0.55, 0.75, fres) * step(0.0, dot(wn, normalize(rim_dir)));
	EMISSION += rim_color.rgb * rim * rim_energy;
}

void light() {
	float ndl = dot(NORMAL, LIGHT);
	float lit = smoothstep(0.0, 0.06, ndl) * smoothstep(0.15, 0.85, ATTENUATION);
	float band = mix(shade, 1.0, lit);
	DIFFUSE_LIGHT += LIGHT_COLOR / PI * band;
	if (spec > 0.0) {
		vec3 h = normalize(LIGHT + VIEW);
		SPECULAR_LIGHT += step(0.96, dot(NORMAL, h)) * lit * spec * LIGHT_COLOR / PI;
	}
}
