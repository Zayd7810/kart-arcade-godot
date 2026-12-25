shader_type canvas_item;
render_mode unshaded;

float blot(vec2 uv, vec2 center, vec2 radius, float phase) {
	vec2 p = (uv - center) / radius;
	float angle = atan(p.y, p.x + 0.00001);
	float edge = 1.0 + 0.13 * sin(5.0 * angle + phase) + 0.09 * sin(9.0 * angle);
	return 1.0 - smoothstep(edge - 0.13, edge + 0.07, length(p));
}

void fragment() {
	vec2 uv = UV;
	float ink = blot(uv, vec2(0.21, 0.44), vec2(0.36, 0.32), 0.75);
	ink = max(ink, blot(uv, vec2(0.40, 0.50), vec2(0.16, 0.14), 2.1));
	ink = max(ink, blot(uv, vec2(0.66, 0.34), vec2(0.065, 0.061), 1.4));
	ink = max(ink, blot(uv, vec2(0.60, 0.64), vec2(0.043, 0.060), 0.2));
	ink = max(ink, blot(uv, vec2(0.72, 0.52), vec2(0.022, 0.032), 2.8));
	float shade = 0.5 + 0.5 * sin(13.0 * uv.x + sin(8.0 * uv.y)) * sin(10.0 * uv.y);
	vec3 color = mix(vec3(0.045, 0.018, 0.082), vec3(0.19, 0.068, 0.25), shade);
	COLOR = vec4(color, COLOR.a * ink);
}
