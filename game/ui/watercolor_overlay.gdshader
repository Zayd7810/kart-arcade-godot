// Watercolor paint screen pass for "Aquarelle / peint" style: organic edge
// bleed, pigment pooling on boundaries, cold-press paper grain and soft violet
// shadow washes. Dropped on Low quality.
shader_type canvas_item;
render_mode unshaded;

uniform sampler2D screen_texture : hint_screen_texture, filter_linear;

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
	// Soft painterly distortion so straight geometry edges gently wobble and bleed.
	float n1 = value_noise(SCREEN_UV * 120.0);
	float n2 = value_noise(SCREEN_UV * 120.0 + vec2(17.3, 9.1));
	vec2 wobble = (vec2(n1, n2) - 0.5) * 0.0042;
	vec2 uv = clamp(SCREEN_UV + wobble, vec2(0.002), vec2(0.998));

	vec2 bleed_step = SCREEN_PIXEL_SIZE * 2.4;
	vec3 center = texture(screen_texture, uv).rgb;
	vec3 s1 = texture(screen_texture, clamp(uv + vec2(bleed_step.x, bleed_step.y * 0.5), vec2(0.002), vec2(0.998))).rgb;
	vec3 s2 = texture(screen_texture, clamp(uv - vec2(bleed_step.x, bleed_step.y * 0.5), vec2(0.002), vec2(0.998))).rgb;
	vec3 s3 = texture(screen_texture, clamp(uv + vec2(-bleed_step.x * 0.5, bleed_step.y), vec2(0.002), vec2(0.998))).rgb;
	vec3 s4 = texture(screen_texture, clamp(uv - vec2(-bleed_step.x * 0.5, bleed_step.y), vec2(0.002), vec2(0.998))).rgb;
	vec3 bleed_avg = (s1 + s2 + s3 + s4) * 0.25;

	// Softly bleed colours across neighbours and pool pigment along painted edges.
	vec3 painted = mix(center, bleed_avg, 0.40);
	float edge = length(bleed_avg - center);
	vec3 pooled = painted * mix(vec3(1.0), vec3(0.76, 0.72, 0.80), clamp(edge * 2.4, 0.0, 0.55));

	// Cold-press paper tooth (stronger in bright washed highlights).
	float grain_coarse = value_noise(FRAGCOORD.xy * 0.18);
	float grain_fine = value_noise(FRAGCOORD.xy * 0.55 + vec2(7.1, 3.4));
	float paper = (grain_coarse * 0.65 + grain_fine * 0.35 - 0.5) * 0.085;

	float luma = dot(pooled, vec3(0.299, 0.587, 0.114));
	// Cool violet-blue wash in soft shadow regions, warm ivory paper tint overall.
	vec3 shadow_wash = mix(vec3(0.32, 0.28, 0.56), pooled, 0.78);
	vec3 col = mix(shadow_wash, pooled, smoothstep(0.18, 0.55, luma));
	col = col * vec3(1.01, 0.99, 0.94) + vec3(paper * (0.5 + 0.5 * luma));

	COLOR = vec4(clamp(col, 0.0, 1.0), 1.0);
}
