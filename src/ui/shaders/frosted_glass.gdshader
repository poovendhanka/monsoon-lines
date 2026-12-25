shader_type canvas_item;
render_mode blend_mix;

uniform vec2 rect_size = vec2(240.0, 72.0);
uniform float corner_radius = 36.0;
uniform vec4 glass_color : source_color = vec4(1.0, 0.992, 0.976, 0.56);
uniform vec4 rim_color_top : source_color = vec4(1.0, 1.0, 1.0, 0.72);
uniform vec4 rim_color_bottom : source_color = vec4(1.0, 1.0, 1.0, 0.16);
uniform vec4 shadow_color : source_color = vec4(0.10, 0.09, 0.08, 0.18);
uniform float rim_width = 1.6;
uniform float grain_strength = 0.022;
uniform float sheen_strength = 0.16;
uniform float glow_boost = 0.0;

float sd_round_box(vec2 p, vec2 b, float r) {
	vec2 q = abs(p) - b + vec2(r);
	return length(max(q, vec2(0.0))) + min(max(q.x, q.y), 0.0) - r;
}

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

void fragment() {
	vec2 sz = max(rect_size, vec2(4.0));
	float r = min(corner_radius, min(sz.x, sz.y) * 0.5 - 2.0);
	vec2 half_sz = sz * 0.5;
	vec2 p = UV * sz - half_sz;

	float pad = 1.5;
	float d = sd_round_box(p, half_sz - vec2(pad), r);
	float aa = 1.25;
	float fill_mask = 1.0 - smoothstep(-aa, aa, d);

	// Soft crisp directional rim highlight (stronger top edge catching sunlight, zero dark box border!).
	float rim_outer = 1.0 - smoothstep(-aa, aa, d);
	float rim_inner = 1.0 - smoothstep(-aa, aa, d + rim_width);
	float rim_mask = clamp(rim_outer - rim_inner, 0.0, 1.0);
	float top_grad = clamp(1.0 - UV.y * 1.15, 0.0, 1.0);
	float left_catch = clamp(1.0 - UV.x * 0.7, 0.0, 1.0) * 0.35;
	vec4 rim_col = mix(rim_color_bottom, rim_color_top, clamp(top_grad + left_catch, 0.0, 1.0));

	// Subtle vertical glass luminance sheen + tactile micro-frost grain.
	float sheen = smoothstep(0.65, 0.0, UV.y) * sheen_strength + glow_boost * 0.14;
	float grain = (hash21(floor(UV * sz * 0.85)) - 0.5) * grain_strength;

	vec3 base_rgb = glass_color.rgb + vec3(sheen + grain);
	float base_a = clamp(glass_color.a + glow_boost * 0.10, 0.0, 0.96);

	// Compose interior + crisp specular edge.
	vec3 out_rgb = mix(base_rgb, rim_col.rgb, rim_mask * rim_col.a);
	float out_a = max(base_a * fill_mask, rim_mask * rim_col.a);
	// Soft inner edge darkening only along very bottom to ground floating pills without thick outline.
	float bottom_edge = smoothstep(0.86, 1.0, UV.y) * fill_mask * 0.07;
	out_rgb *= (1.0 - bottom_edge);

	COLOR = vec4(clamp(out_rgb, vec3(0.0), vec3(1.0)), clamp(out_a, 0.0, 1.0));
}
