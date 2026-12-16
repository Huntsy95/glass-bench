shader_type canvas_item;
// Tutorial backdrop: the F1 overlay's frosted blur + darken (blur_backdrop.gdshader), with
// rounded-rect holes that leave controls sharp and clickable-looking. `hole` is the spotlight;
// `extra` holds up to 3 more cut-outs that stay clear (the canvas, the active tool's button).
// Rects are in screen UV (x, y, w, h); hole edges are feathered by `feather` pixels.
uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap, repeat_disable;
uniform float amount : hint_range(0.0, 1.0) = 0.0;
uniform vec4 tint : source_color = vec4(0.0, 0.0, 0.0, 1.0);
uniform float darken : hint_range(0.0, 1.0) = 0.38;
uniform float max_lod = 2.5;
uniform float radius_px = 10.0;
uniform vec4 hole = vec4(0.0);
uniform vec4 extra[3];
uniform int extra_count = 0;
uniform float corner_px = 8.0;
uniform float feather = 2.0;

float rbox(vec2 p, vec2 c, vec2 h, float r) {
	vec2 q = abs(p - c) - h + vec2(r);
	return length(max(q, vec2(0.0))) + min(max(q.x, q.y), 0.0) - r;
}

// 0 inside the rect (clear), 1 outside (blurred), feathered at the edge.
float cut(vec2 p, vec4 r, vec2 px) {
	if (r.z <= 0.0 || r.w <= 0.0) {
		return 1.0;
	}
	vec2 h0 = r.xy / px;
	vec2 hs = r.zw / px;
	float d = rbox(p, h0 + hs * 0.5, hs * 0.5, min(corner_px, min(hs.x, hs.y) * 0.5));
	return smoothstep(-feather, feather, d);
}

void fragment() {
	float lod = amount * max_lod;
	vec2 px = SCREEN_PIXEL_SIZE * radius_px * amount;
	vec3 acc = textureLod(screen_tex, SCREEN_UV, lod).rgb * 0.6;
	float w = 0.6;
	for (int i = 0; i < 12; i++) {
		float fi = float(i);
		float r = sqrt((fi + 0.5) / 12.0);
		float a = fi * 2.39996;
		float wt = 1.0 - 0.5 * r;
		acc += textureLod(screen_tex, SCREEN_UV + vec2(cos(a), sin(a)) * r * px, lod).rgb * wt;
		w += wt;
	}
	vec3 c = acc / w;
	float l = dot(c, vec3(0.299, 0.587, 0.114));
	c = mix(c, vec3(l), 0.3 * amount);
	c = mix(c, tint.rgb, darken * amount);
	vec2 p = SCREEN_UV / SCREEN_PIXEL_SIZE;
	float a = cut(p, hole, SCREEN_PIXEL_SIZE);
	for (int i = 0; i < 3; i++) {
		if (i < extra_count) {
			a = min(a, cut(p, extra[i], SCREEN_PIXEL_SIZE));
		}
	}
	COLOR = vec4(c, a * step(0.001, amount));
}
