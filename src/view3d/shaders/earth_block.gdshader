shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

uniform vec4 top_color : source_color = vec4(0.79, 0.56, 0.38, 1.0);
uniform vec4 side_color : source_color = vec4(0.56, 0.35, 0.23, 1.0);
uniform vec4 band_color : source_color = vec4(0.41, 0.25, 0.16, 1.0);
uniform float wetness : hint_range(0.0, 1.0) = 0.0;
uniform float seepage : hint_range(0.0, 1.0) = 0.0;
uniform float erosion_depth : hint_range(0.0, 1.0) = 0.0;
uniform float bund_amount : hint_range(0.0, 1.0) = 0.0;
uniform float crack_amount : hint_range(0.0, 1.0) = 0.0;
uniform float grass_lip : hint_range(0.0, 1.0) = 0.0;
uniform float grain_strength : hint_range(0.0, 0.25) = 0.055;
uniform float tile_seed = 0.0;

varying vec3 v_world_pos;
varying vec3 v_local_normal;
varying vec2 v_uv;

vec2 hash22(vec2 p) {
	p = vec2(dot(p, vec2(127.1, 311.7)), dot(p, vec2(269.5, 183.3)));
	return fract(sin(p) * 43758.5453);
}

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

// Smooth bilinear value noise (eliminates blocky pixel checker artifacts!).
float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, u.x), mix(c, d, u.x), u.y);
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
			vec2 pt = hash22(i + off + vec2(tile_seed * 1.7, tile_seed * 3.1));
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
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_local_normal = normalize(NORMAL);
	v_uv = UV;
}

void fragment() {
	float up_mask = smoothstep(0.55, 0.85, v_local_normal.y);
	vec2 edge_d = min(v_uv, vec2(1.0) - v_uv);
	float rim_dist = min(edge_d.x, edge_d.y);
	float bevel_ao = smoothstep(0.0, 0.14, rim_dist);

	// Smooth organic cliff strata (darker compacted courses for bunds).
	float strata_freq = mix(2.38, 4.4, bund_amount);
	float wobble = sin(v_world_pos.x * 4.5 + v_world_pos.z * 3.9) * 0.035;
	float strata = smoothstep(0.18, 0.27, fract(v_world_pos.y * strata_freq + wobble));
	vec3 cliff_natural = mix(band_color.rgb, side_color.rgb, strata);
	vec3 cliff_eroded = mix(vec3(0.28, 0.25, 0.24), vec3(0.47, 0.36, 0.29), strata);
	vec3 cliff = mix(cliff_natural, cliff_eroded, erosion_depth * 0.72);
	cliff = mix(cliff, cliff * vec3(0.84, 0.78, 0.72), bund_amount * 0.45);
	cliff *= mix(0.82, 1.02, bevel_ao);

	// Smooth painterly mineral texture (no blocky pixels!).
	float n_fine = vnoise(v_world_pos.xz * 7.5 + vec2(tile_seed * 0.3));
	float n_med = vnoise(v_world_pos.xz * 2.8 - vec2(tile_seed * 0.2));
	float grain = ((n_fine * 0.55 + n_med * 0.45) - 0.5) * grain_strength;
	float speckle = smoothstep(0.80, 0.96, vnoise(v_world_pos.xz * 15.0 + vec2(3.1, 7.4)));

	vec3 top_col = top_color.rgb + grain;
	// 1. Soft dry clay micro-plates.
	float dry_factor = (1.0 - wetness) * (1.0 - erosion_depth) * (1.0 - grass_lip);
	float plate_edge = 1.0 - smoothstep(0.025, 0.095, voronoi_edge(v_uv, 3.6));
	top_col = mix(top_col, top_col * 0.82, plate_edge * dry_factor * 0.42);
	top_col = mix(top_col, vec3(0.87, 0.78, 0.66), speckle * 0.22 * (1.0 - wetness));

	// 2. Smooth velvety meadow grass apron on low dry terraces!
	if (grass_lip > 0.01) {
		float g_soft = vnoise(v_world_pos.xz * 3.8 + vec2(tile_seed * 0.4));
		float g_detail = vnoise(v_world_pos.xz * 9.5);
		vec3 meadow = mix(vec3(0.45, 0.62, 0.30), vec3(0.56, 0.71, 0.36), g_soft * 0.65 + g_detail * 0.35);
		float patch_mask = smoothstep(0.24, 0.72, g_soft + (1.0 - bevel_ao) * 0.28);
		top_col = mix(top_col, meadow, grass_lip * clamp(patch_mask * 0.88, 0.0, 0.92));
	}

	// 3. Eroded scoured riverbed striations.
	if (erosion_depth > 0.01) {
		float sc = sin((v_uv.x * 22.0 + v_uv.y * 5.0) + n_med * 3.2) * 0.5 + 0.5;
		vec3 bed = mix(vec3(0.39, 0.33, 0.28), vec3(0.58, 0.50, 0.41), sc * 0.65 + speckle * 0.35);
		top_col = mix(top_col, bed, erosion_depth * 0.84);
	}

	// 4. Healthy rammed-earth bund concentric tamp rings.
	if (bund_amount > 0.01) {
		float ring_p = smoothstep(0.05, 0.14, abs(fract(rim_dist * 4.2) - 0.5));
		vec3 rammed = mix(vec3(0.60, 0.30, 0.19), vec3(0.75, 0.41, 0.25), ring_p);
		top_col = mix(top_col, rammed, bund_amount * 0.76);
	}

	// 5. Capillary seepage darkening creeping inward from wet edges.
	float seep_edge = (1.0 - smoothstep(0.0, 0.34, rim_dist)) * seepage;
	top_col = mix(top_col, top_col * vec3(0.66, 0.62, 0.64), seep_edge * 0.68);

	vec3 base = mix(cliff, top_col, up_mask);
	base *= mix(0.87, 1.03, smoothstep(0.0, 0.09, rim_dist));
	base = mix(base, base * vec3(0.56, 0.54, 0.58), wetness * 0.78);

	// 6. Bold unmistakable stressed bund cracks etched on BOTH top and side faces!
	float crack_mask = 0.0;
	if (crack_amount > 0.01) {
		float ce = voronoi_edge(v_uv + vec2(0.14, -0.09), 2.7);
		float top_crack = 1.0 - smoothstep(0.016, 0.068 + crack_amount * 0.032, ce);
		float side_crack = 1.0 - smoothstep(0.025, 0.085, abs(fract(v_world_pos.x * 2.2 + v_world_pos.z * 2.2 + sin(v_world_pos.y * 8.0) * 0.14) - 0.5));
		crack_mask = mix(side_crack * (1.0 - up_mask), top_crack, up_mask) * crack_amount;
		float pulse = 0.55 + 0.45 * sin(TIME * 4.2 + tile_seed);
		vec3 crack_col = mix(vec3(0.15, 0.08, 0.04), vec3(0.98, 0.70, 0.16), pulse * 0.85);
		base = mix(base, crack_col, clamp(crack_mask * 0.96, 0.0, 1.0));
		EMISSION = vec3(0.98, 0.66, 0.16) * crack_mask * (0.34 + 0.28 * pulse);
	} else {
		EMISSION = vec3(0.0);
	}

	ALBEDO = clamp(base, vec3(0.0), vec3(1.0));
	float rough_dry = mix(0.92, 0.84, grass_lip);
	float rough_val = mix(rough_dry, 0.34, clamp(wetness * 0.85 + erosion_depth * 0.30, 0.0, 1.0));
	ROUGHNESS = mix(rough_val, 0.52, crack_mask * 0.5);
	METALLIC = 0.0;
}
