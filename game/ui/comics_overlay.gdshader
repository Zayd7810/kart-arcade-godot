// Comic-book print screen pass for "BD / comics" style: limited ink colour
// posterisation, crisp screen-space edge ink, Ben-Day halftone dots in
// mid-shadows and diagonal hatching in deep shadows. Dropped on Low quality.
shader_type canvas_item;
render_mode unshaded;

uniform sampler2D screen_texture : hint_screen_texture, filter_linear;

float luminance(vec3 c) {
	return dot(c, vec3(0.299, 0.587, 0.114));
}

void fragment() {
	vec3 col = texture(screen_texture, SCREEN_UV).rgb;
	vec3 col_x = texture(screen_texture, SCREEN_UV + vec2(SCREEN_PIXEL_SIZE.x * 1.5, 0.0)).rgb;
	vec3 col_y = texture(screen_texture, SCREEN_UV + vec2(0.0, SCREEN_PIXEL_SIZE.y * 1.5)).rgb;

	float luma = luminance(col);
	float edge = abs(luma - luminance(col_x)) + abs(luma - luminance(col_y));
	float ink_edge = smoothstep(0.12, 0.24, edge);

	// Limited comic print flats (5-band ink posterisation keeping vivid hues).
	float bands = 5.0;
	vec3 print_col = floor(col * bands + 0.5) / bands;
	print_col = mix(col, print_col, 0.58);
	float max_c = max(print_col.r, max(print_col.g, print_col.b));
	float min_c = min(print_col.r, min(print_col.g, print_col.b));
	if (max_c - min_c > 0.08) {
		float avg = (print_col.r + print_col.g + print_col.b) / 3.0;
		print_col = clamp(mix(vec3(avg), print_col, 1.15), 0.0, 1.0);
	}
	print_col *= mix(vec3(0.97, 0.95, 0.93), vec3(1.0, 0.98, 0.92), clamp(luma, 0.0, 1.0));

	// 45-degree rotated screen grid for Ben-Day halftone dots and cross-hatching.
	vec2 p = FRAGCOORD.xy;
	vec2 rot = vec2(p.x + p.y, p.y - p.x) * 0.70710678;

	// Halftone Ben-Day dots in shadow/mid-tone zones.
	float dot_step = 7.5;
	vec2 cell = fract(rot / dot_step) - 0.5;
	float dot_dist = length(cell);
	float dot_radius = smoothstep(0.56, 0.14, luma) * 0.40;
	float dot_mask = (1.0 - smoothstep(dot_radius - 0.08, dot_radius + 0.08, dot_dist)) * step(luma, 0.60);

	// Diagonal ink hatching in deep shadows.
	float hatch_dist = abs(fract(rot.x / 5.5) - 0.5);
	float hatch_mask = (1.0 - smoothstep(0.08, 0.16, hatch_dist)) * smoothstep(0.30, 0.10, luma);

	float ink_amount = clamp(max(ink_edge * 0.85, max(dot_mask * 0.60, hatch_mask * 0.72)), 0.0, 0.90);
	vec3 ink_color = vec3(0.04, 0.04, 0.07);
	COLOR = vec4(mix(print_col, ink_color, ink_amount), 1.0);
}
