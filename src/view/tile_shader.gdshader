shader_type canvas_item;
// GLES3 / Compatibility-safe aged vellum survey paper background shader.

uniform vec4 paper_color : source_color = vec4(0.937, 0.902, 0.824, 1.0); // #EFE6D2
uniform vec4 stain_color : source_color = vec4(0.863, 0.808, 0.698, 1.0);
uniform vec4 grid_color : source_color = vec4(0.353, 0.294, 0.235, 0.08);
uniform float grid_spacing : hint_range(24.0, 128.0) = 64.0;
uniform float grain_strength : hint_range(0.0, 0.1) = 0.028;
uniform float time_drift : hint_range(0.0, 1.0) = 0.0;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float value_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

void fragment() {
	// Use normalized UVs scaled to portrait-ish proportions for consistent appearance across resolutions.
	vec2 paper_uv = UV * vec2(9.0, 16.0);

	float n_broad = value_noise(paper_uv * 1.4 + vec2(0.0, TIME * 0.015 * time_drift));
	float n_mid = value_noise(paper_uv * 6.5);
	float n_fine = hash21(floor(UV * vec2(540.0, 960.0)));

	vec3 col = mix(paper_color.rgb, stain_color.rgb, smoothstep(0.35, 0.85, n_broad) * 0.36);
	col += (n_mid - 0.5) * grain_strength * 0.7;
	col += (n_fine - 0.5) * grain_strength * 0.9;

	// Subtle survey ruled grid lines
	vec2 grid_pos = fract(paper_uv * 2.0);
	float gx = step(grid_pos.x, 0.018) + step(0.982, grid_pos.x);
	float gy = step(grid_pos.y, 0.018) + step(0.982, grid_pos.y);
	float grid_mask = clamp(gx + gy, 0.0, 1.0);
	col = mix(col, grid_color.rgb, grid_mask * grid_color.a);

	// Soft aged edge vignette
	vec2 edge = abs(UV - vec2(0.5)) * 2.0;
	float vig = smoothstep(0.65, 1.38, length(edge * vec2(0.92, 0.78)));
	col = mix(col, stain_color.rgb * 0.86, vig * 0.34);

	COLOR = vec4(col, 1.0);
}
