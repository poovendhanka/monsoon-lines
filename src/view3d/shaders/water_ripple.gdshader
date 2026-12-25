shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_back, diffuse_burley, specular_schlick_ggx;

uniform vec4 shallow_color : source_color = vec4(0.19, 0.62, 0.77, 0.76);
uniform vec4 deep_color : source_color = vec4(0.07, 0.25, 0.46, 0.90);
uniform vec4 foam_color : source_color = vec4(0.93, 0.97, 0.99, 0.88);
uniform float depth_factor : hint_range(0.0, 1.0) = 0.0;
uniform float storm_intensity : hint_range(0.0, 1.0) = 0.0;
uniform float flow_speed : hint_range(0.0, 4.0) = 1.0;

varying vec2 v_uv;
varying vec3 v_world_pos;
varying vec3 v_local_normal;

void vertex() {
	v_uv = UV;
	v_local_normal = normalize(NORMAL);
	float wave = sin(VERTEX.x * 5.2 + TIME * (2.2 + storm_intensity * 2.2)) * cos(VERTEX.z * 4.8 - TIME * 1.9);
	VERTEX.y += wave * (0.011 + storm_intensity * 0.015) * step(0.4, NORMAL.y);
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float up_mask = smoothstep(0.5, 0.85, v_local_normal.y);
	// Dual scrolling caustic web & ripples (zero DEPTH_TEXTURE / SCREEN_TEXTURE).
	vec2 p1 = v_world_pos.xz * 2.8 + vec2(TIME * 0.34 * flow_speed, TIME * 0.21 * flow_speed);
	vec2 p2 = v_world_pos.xz * 4.3 + vec2(-TIME * 0.26 * flow_speed, TIME * 0.39 * flow_speed);
	float r1 = sin(p1.x * 3.1 + sin(p1.y * 2.7));
	float r2 = cos(p2.y * 3.4 - cos(p2.x * 2.9));
	float caustic = smoothstep(0.52, 0.94, (r1 + r2) * 0.5) * up_mask;
	float sparkle = smoothstep(0.88, 0.99, (r1 * r2)) * (1.0 - storm_intensity * 0.85) * up_mask;

	// Crisp animated shoreline foam ring around water edges.
	vec2 edge_d = min(v_uv, vec2(1.0) - v_uv);
	float edge = min(edge_d.x, edge_d.y);
	float foam_wave = 0.65 + 0.35 * sin(TIME * 2.8 + (v_world_pos.x + v_world_pos.z) * 5.5);
	float foam = (1.0 - smoothstep(0.015, 0.095, edge)) * foam_wave * up_mask;
	float corner_round = smoothstep(0.0, 0.05, length(max(abs(v_uv - 0.5) - vec2(0.44), vec2(0.0))));

	// Subtle side water depth gradient (lighter surface edge, darker deep bottom).
	float side_grad = smoothstep(0.0, 1.0, v_uv.y);
	vec4 water_base = mix(shallow_color, deep_color, depth_factor);
	vec3 body = mix(water_base.rgb * 0.78, water_base.rgb * 1.12, mix(side_grad, 0.75, up_mask));
	vec3 col = mix(body, foam_color.rgb, clamp(foam * 0.72 + caustic * 0.26, 0.0, 0.92));

	// Concentric pulsing warning ring for impassable deep water (water >= 2).
	float radial = length(v_uv - vec2(0.5));
	float swirl = step(0.45, depth_factor) * up_mask *
		(1.0 - smoothstep(0.014, 0.042, abs(radial - fract(TIME * 0.36) * 0.42))) *
		clamp(1.0 - radial * 1.9, 0.0, 1.0);
	col = mix(col, foam_color.rgb, swirl * 0.48);

	ALBEDO = col;
	ALPHA = clamp((water_base.a + foam * 0.20 + caustic * 0.08) * (1.0 - corner_round * 0.32 * up_mask), 0.0, 0.96);
	ROUGHNESS = mix(0.11, 0.24, storm_intensity);
	SPECULAR = 0.78;
	EMISSION = foam_color.rgb * (sparkle * 0.38 + swirl * 0.12 + caustic * 0.05);
}
