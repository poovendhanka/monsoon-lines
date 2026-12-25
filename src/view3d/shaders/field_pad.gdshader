shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

uniform vec4 base_color : source_color = vec4(0.45, 0.60, 0.30, 1.0);
uniform float field_wet : hint_range(0.0, 1.0) = 0.0;
uniform float field_drought : hint_range(0.0, 1.0) = 0.0;
uniform float field_flood : hint_range(0.0, 1.0) = 0.0;
uniform float field_tilled : hint_range(0.0, 1.0) = 0.0;
uniform float tile_seed = 0.0;

varying vec2 v_uv;
varying vec3 v_world_pos;

vec2 hash22(vec2 p) {
	p = vec2(dot(p, vec2(127.1, 311.7)), dot(p, vec2(269.5, 183.3)));
	return fract(sin(p) * 43758.5453);
}

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float voronoi_edge(vec2 uv, float scale) {
	vec2 g = uv * scale;
	vec2 i = floor(g);
	vec2 f = fract(g);
	float d1 = 8.0;
	float d2 = 8.0;
	for (int y = -1; y <= 1; y++) {
		for (int x = -1; x <= 1; x++) {
			vec2 off = vec2(float(x), float(y));
			vec2 pt = hash22(i + off + vec2(tile_seed * 2.1, tile_seed * 1.3));
			vec2 r = off + pt - f;
			float d = dot(r, r);
			if (d < d1) {
				d2 = d1;
				d1 = d;
			} else if (d < d2) {
				d2 = d;
			}
		}
	}
	return sqrt(d2) - sqrt(d1);
}

void vertex() {
	v_uv = UV;
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 edge_d = min(v_uv, vec2(1.0) - v_uv);
	float rim = min(edge_d.x, edge_d.y);
	float inner_ao = smoothstep(0.0, 0.14, rim);

	// Parallel plowed paddy furrows.
	float furrow = sin(v_uv.y * 28.0) * 0.5 + 0.5;
	vec3 tilled_mud = mix(vec3(0.32, 0.25, 0.18), vec3(0.49, 0.39, 0.28), furrow);

	// Lush hydrated paddy bed with subtle duckweed dappling.
	float moss_n = hash21(floor(v_world_pos.xz * 18.0));
	float duck = smoothstep(0.68, 0.90, moss_n);
	vec3 healthy = mix(base_color.rgb * 0.92, base_color.rgb * 1.12, furrow * 0.4 + duck * 0.6);

	// Parched cracked mud during drought (water == 0, stage >= 1).
	float crack = 1.0 - smoothstep(0.02, 0.08, voronoi_edge(v_uv, 4.8));
	vec3 parched = mix(vec3(0.66, 0.58, 0.38), vec3(0.35, 0.27, 0.17), crack * 0.85);

	// Churned dark flooded silt swirls.
	float swirl = sin(length(v_uv - 0.5) * 26.0 - TIME * 2.2) * 0.5 + 0.5;
	vec3 flooded = mix(vec3(0.20, 0.22, 0.22), vec3(0.33, 0.38, 0.34), swirl * 0.55);

	vec3 col = healthy;
	col = mix(col, tilled_mud, field_tilled * 0.82);
	col = mix(col, parched, field_drought * 0.92);
	col = mix(col, col * vec3(0.76, 0.84, 0.72), field_wet * 0.45 * (1.0 - field_flood));
	col = mix(col, flooded, field_flood * 0.85);

	// Subtle perimeter shadow tucked neatly under bamboo field fences.
	col *= mix(0.72, 1.02, inner_ao);

	ALBEDO = clamp(col, vec3(0.0), vec3(1.0));
	float r_base = mix(0.84, 0.96, field_drought);
	float r_wet = mix(r_base, 0.28, clamp(field_wet * 0.75 + field_flood * 0.85, 0.0, 1.0));
	ROUGHNESS = mix(r_wet, 0.48, field_tilled * (1.0 - furrow) * 0.55);
	METALLIC = 0.0;
}
