shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled, diffuse_burley;

uniform vec4 albedo_color : source_color = vec4(0.32, 0.58, 0.24, 1.0);
uniform float storm_intensity : hint_range(0.0, 1.0) = 0.0;
uniform float sway_height_start : hint_range(0.0, 2.0) = 0.05;
uniform float sway_amount : hint_range(0.0, 0.5) = 0.12;

void vertex() {
	float flex = max(0.0, VERTEX.y - sway_height_start);
	float phase = (MODEL_MATRIX[3].x * 1.7 + MODEL_MATRIX[3].z * 1.3);
	float gust = 0.35 + storm_intensity * 1.35;
	float speed = 1.9 + storm_intensity * 2.4;
	VERTEX.x += sin(TIME * speed + phase) * flex * sway_amount * gust;
	VERTEX.z += cos(TIME * (speed * 0.82) + phase * 1.2) * flex * sway_amount * 0.65 * gust;
}

void fragment() {
	ALBEDO = albedo_color.rgb;
	ROUGHNESS = 0.78;
}
