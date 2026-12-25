shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

uniform vec4 top_color : source_color = vec4(0.79, 0.56, 0.38, 1.0);
uniform vec4 side_color : source_color = vec4(0.56, 0.35, 0.23, 1.0);
uniform vec4 band_color : source_color = vec4(0.42, 0.26, 0.17, 1.0);
uniform float wetness : hint_range(0.0, 1.0) = 0.0;
uniform float grain_strength : hint_range(0.0, 0.25) = 0.07;

varying vec3 v_world_pos;
varying vec3 v_local_normal;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_local_normal = normalize(NORMAL);
}

void fragment() {
	float up_mask = smoothstep(0.55, 0.85, v_local_normal.y);
	// Crisp low-poly soil stratification bands on stepped cliff skirts.
	float strata = smoothstep(0.18, 0.24, fract(v_world_pos.y * 2.38));
	vec3 cliff = mix(band_color.rgb, side_color.rgb, strata);

	// Soft procedural micro-grain for warm clay/terracotta feel (no texture lookup needed).
	float g1 = hash21(floor(v_world_pos.xz * 18.0));
	float g2 = hash21(floor(v_world_pos.xz * 7.0));
	float grain = ((g1 * 0.5 + g2 * 0.5) - 0.5) * grain_strength;

	vec3 base = mix(cliff, top_color.rgb, up_mask) + grain;
	// Subtle wet darkening when holding water or beside a monsoon pond.
	base = mix(base, base * vec3(0.68, 0.66, 0.72), wetness * 0.78);

	ALBEDO = clamp(base, vec3(0.0), vec3(1.0));
	ROUGHNESS = mix(0.88, 0.42, wetness * up_mask);
	METALLIC = 0.0;
}
