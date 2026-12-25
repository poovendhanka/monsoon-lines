shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_back, diffuse_burley, specular_schlick_ggx;

uniform vec4 shallow_color : source_color = vec4(0.18, 0.58, 0.76, 0.78);
uniform vec4 deep_color : source_color = vec4(0.09, 0.28, 0.50, 0.90);
uniform vec4 foam_color : source_color = vec4(0.92, 0.96, 0.98, 0.85);
uniform float depth_factor : hint_range(0.0, 1.0) = 0.0;
uniform float storm_intensity : hint_range(0.0, 1.0) = 0.0;
uniform float flow_speed : hint_range(0.0, 4.0) = 1.0;

varying vec2 v_uv;
varying vec3 v_world_pos;

void vertex() {
	v_uv = UV;
	float wave = sin(VERTEX.x * 5.2 + TIME * (2.2 + storm_intensity * 2.0)) * cos(VERTEX.z * 4.8 - TIME * 1.9);
	VERTEX.y += wave * (0.012 + storm_intensity * 0.014);
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	// Analytical dual scrolling ripples (zero DEPTH_TEXTURE / SCREEN_TEXTURE dependency for GLES3 safety).
	vec2 p1 = v_world_pos.xz * 2.8 + vec2(TIME * 0.35 * flow_speed, TIME * 0.22 * flow_speed);
	vec2 p2 = v_world_pos.xz * 4.1 + vec2(-TIME * 0.28 * flow_speed, TIME * 0.41 * flow_speed);
	float r1 = sin(p1.x * 3.1 + sin(p1.y * 2.7));
	float r2 = cos(p2.y * 3.4 - cos(p2.x * 2.9));
	float ripple = smoothstep(0.62, 0.95, (r1 + r2) * 0.5);

	// Crisp white shoreline foam around tile perimeter edges.
	vec2 edge_d = min(v_uv, vec2(1.0) - v_uv);
	float edge = min(edge_d.x, edge_d.y);
	float foam = (1.0 - smoothstep(0.02, 0.11, edge)) * (0.65 + 0.35 * sin(TIME * 3.0 + (v_uv.x + v_uv.y) * 12.0));

	// Concentric warning ring hint on impassable deep water (depth_factor >= 0.5).
	float radial = length(v_uv - vec2(0.5));
	float swirl = step(0.45, depth_factor) * (1.0 - smoothstep(0.015, 0.045, abs(radial - fract(TIME * 0.38) * 0.42))) * (1.0 - radial * 1.9);
	swirl = clamp(swirl, 0.0, 1.0);

	vec4 water_base = mix(shallow_color, deep_color, depth_factor);
	vec3 col = mix(water_base.rgb, foam_color.rgb, clamp(foam * 0.65 + ripple * 0.30 + swirl * 0.42, 0.0, 0.92));

	ALBEDO = col;
	ALPHA = clamp(water_base.a + foam * 0.18 + ripple * 0.08, 0.0, 0.95);
	ROUGHNESS = mix(0.14, 0.26, storm_intensity);
	SPECULAR = 0.65;
	EMISSION = foam_color.rgb * (ripple * 0.06 + swirl * 0.10);
}
