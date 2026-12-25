shader_type sky;

uniform vec4 zenith_color : source_color = vec4(0.47, 0.69, 0.85, 1.0);
uniform vec4 mid_color : source_color = vec4(0.75, 0.85, 0.92, 1.0);
uniform vec4 horizon_color : source_color = vec4(0.95, 0.89, 0.80, 1.0);
uniform vec4 nadir_color : source_color = vec4(0.84, 0.79, 0.72, 1.0);
uniform vec4 sun_glow_color : source_color = vec4(1.0, 0.94, 0.80, 1.0);
uniform float storm_intensity : hint_range(0.0, 1.0) = 0.0;

void sky() {
	float y = EYEDIR.y;
	vec3 col;
	if (y >= 0.0) {
		float h1 = smoothstep(0.0, 0.28, y);
		float h2 = smoothstep(0.22, 0.85, y);
		col = mix(horizon_color.rgb, mid_color.rgb, h1);
		col = mix(col, zenith_color.rgb, h2);
	} else {
		col = mix(horizon_color.rgb, nadir_color.rgb, smoothstep(0.0, -0.45, y));
	}
	// Soft warm sun halo when sunlit.
	vec3 sun_dir = normalize(vec3(0.45, 0.62, 0.58));
	float halo = pow(max(dot(EYEDIR, sun_dir), 0.0), 10.0) * (1.0 - storm_intensity);
	col += sun_glow_color.rgb * halo * 0.22;
	COLOR = col;
}
