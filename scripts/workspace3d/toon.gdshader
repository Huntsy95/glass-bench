shader_type spatial;
// Cel shading: two light bands (lit / shade) with a hard terminator; the key light's
// shadow falls into the shade band. Works on Forward+ and Compatibility.
uniform vec4 albedo : source_color = vec4(1.0);
uniform float shade = 0.55;   // brightness of the shade band (0..1)
uniform float spec = 0.0;     // strength of a hard toon highlight

void fragment() {
	ALBEDO = albedo.rgb;
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
}

void light() {
	float ndl = dot(NORMAL, LIGHT);
	float lit = smoothstep(0.0, 0.06, ndl) * step(0.5, ATTENUATION);
	float band = mix(shade, 1.0, lit);
	DIFFUSE_LIGHT += LIGHT_COLOR / PI * band;
	if (spec > 0.0) {
		vec3 h = normalize(LIGHT + VIEW);
		SPECULAR_LIGHT += step(0.96, dot(NORMAL, h)) * lit * spec * LIGHT_COLOR / PI;
	}
}
