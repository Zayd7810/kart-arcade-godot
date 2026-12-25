shader_type canvas_item;
render_mode unshaded;

uniform sampler2D screen_texture : hint_screen_texture, filter_linear;
uniform float intensity : hint_range(0.0, 1.0) = 0.0;
uniform float phase = 0.0;

void fragment() {
	float t = TIME * 1.4 + phase;
	vec2 centered = SCREEN_UV - vec2(0.5);
	float wave_x = sin(SCREEN_UV.y * 9.0 + t * 1.7) * 0.65 + cos(SCREEN_UV.y * 5.0 - t * 1.1) * 0.35;
	float wave_y = cos(SCREEN_UV.x * 7.0 - t * 1.3) * 0.65 + sin(SCREEN_UV.x * 4.0 + t * 0.9) * 0.35;
	vec2 warp = vec2(wave_x, wave_y) * 0.012 * intensity;
	vec2 uv = clamp(SCREEN_UV + warp, vec2(0.002), vec2(0.998));

	float edge = length(centered) * 1.4;
	vec2 bleed_dir = vec2(cos(t * 0.7), sin(t * 0.55));
	vec2 bleed = bleed_dir * (0.0045 + 0.0065 * edge) * intensity;

	vec2 uv_r = clamp(uv + bleed, vec2(0.002), vec2(0.998));
	vec2 uv_b = clamp(uv - bleed, vec2(0.002), vec2(0.998));
	vec2 uv_soft = clamp(uv + bleed * 0.45, vec2(0.002), vec2(0.998));

	vec3 base = texture(screen_texture, uv).rgb;
	vec3 soft = texture(screen_texture, uv_soft).rgb;
	float r = mix(texture(screen_texture, uv_r).r, soft.r, 0.35);
	float g = mix(base.g, soft.g, 0.25);
	float b = mix(texture(screen_texture, uv_b).b, soft.b, 0.35);
	vec3 bled = vec3(r, g, b);

	vec3 tint = vec3(1.04, 0.96, 1.05);
	vec3 final_color = mix(base, bled * tint, intensity);
	COLOR = vec4(final_color, 1.0);
}
