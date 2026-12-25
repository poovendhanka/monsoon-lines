shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

uniform vec4 stone_dark : source_color = vec4(0.36, 0.34, 0.32, 1.0);
uniform vec4 stone_light : source_color = vec4(0.58, 0.55, 0.50, 1.0);
uniform vec4 moss_color : source_color = vec4(0.39, 0.56, 0.27, 1.0);
uniform float wetness : hint_range(0.0, 1.0) = 0.0;

varying vec3 v_world_pos;
varying vec3 v_local_normal;

float hash21(vec2 p) {
	p = fract(p * vec2(127.1, 311.7));
	p += dot(p, p + 34.5);
	return fract(p.x * p.y);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash21(i), hash21(i + vec2(1.0, 0.0)), u.x),
	           mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0, 1.0)), u.x), u.y);
}

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_local_normal = normalize(NORMAL);
}

void fragment() {
	float grain = vnoise(v_world_pos.xz * 6.5 + vec2(v_world_pos.y * 2.2));
	float band = sin(v_world_pos.y * 7.2 + v_world_pos.x * 2.4 + grain * 1.4) * 0.5 + 0.5;
	float top_mask = smoothstep(0.46, 0.80, v_local_normal.y);
	float base_ao = smoothstep(-0.08, 0.42, v_world_pos.y);

	vec3 stone = mix(stone_dark.rgb, stone_light.rgb, band * 0.45 + grain * 0.55);
	stone *= mix(0.72, 1.06, base_ao);
	float moss = top_mask * smoothstep(0.38, 0.78, grain + wetness * 0.25);
	vec3 col = mix(stone, moss_color.rgb, moss * 0.62);
	col = mix(col, col * vec3(0.68, 0.70, 0.74), wetness * 0.62);

	ALBEDO = clamp(col, vec3(0.0), vec3(1.0));
	ROUGHNESS = mix(0.90, 0.42, wetness * 0.8);
	METALLIC = 0.0;
}
