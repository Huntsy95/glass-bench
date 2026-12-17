shader_type spatial;
// Glass piece edges: ink, except where a wall faces the soft rim light, where the edge
// catches light in the glass's own color (thick glass glows at its cut edge).
// The top rim strip stays ink so the cel outline reads.
render_mode unshaded, shadows_disabled, cull_disabled;
uniform vec4 ink : source_color = vec4(0.055, 0.067, 0.09, 1.0);
uniform vec4 tint : source_color = vec4(0.6, 0.8, 0.9, 1.0);
uniform vec3 rim_dir = vec3(-0.45, 0.35, -0.82);  // world-space, toward the rim light
uniform float rim_energy = 0.85;

varying vec3 wnrm;

void vertex() {
	wnrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	float wall = 1.0 - step(0.5, abs(wnrm.y));
	float facing = smoothstep(0.05, 0.7, dot(normalize(wnrm.xz), normalize(rim_dir.xz)));
	float k = wall * facing * rim_energy;
	vec3 lit = mix(tint.rgb, vec3(1.0, 0.96, 0.88), 0.35);
	ALBEDO = mix(ink.rgb, lit, k);
}
