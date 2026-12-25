// Outline pass used by cartoon, comics and neon render styles, drawn as a
// second pass (inverted hull) on simple convex meshes (boxes, spheres,
// cylinders). Each vertex is pushed away from the mesh centre on screen by a
// fixed share of the view height, so the line keeps the same width near and
// far and does not split at the hard corners of a box. Display only.
shader_type spatial;
render_mode unshaded, cull_front, shadows_disabled, fog_disabled;

uniform vec4 line_color : source_color = vec4(0.04, 0.03, 0.07, 1.0);
// Line width as a share of the 3D view height (0.0046 = ~3.3 px at 720p).
uniform float width = 0.0046;
// Distance (m) beyond which the line starts to thin, so far karts stay readable.
uniform float fade_start = 30.0;
// Multiplier above 1.0 drives HDR glow in neon style.
uniform float glow_multiplier = 1.0;

void vertex() {
	// Directional shadow passes use an orthographic projection (the race
	// cameras are perspective): the hull casts no shadow of its own.
	vec4 clip = PROJECTION_MATRIX * (MODELVIEW_MATRIX * vec4(VERTEX, 1.0));
	vec4 centre = PROJECTION_MATRIX * (MODELVIEW_MATRIX * vec4(0.0, 0.0, 0.0, 1.0));
	vec2 dir = clip.xy / clip.w - centre.xy / centre.w;
	dir.x *= VIEWPORT_SIZE.x / VIEWPORT_SIZE.y;
	float len = length(dir);
	if (len > 0.00001) {
		dir /= len;
		dir.x *= VIEWPORT_SIZE.y / VIEWPORT_SIZE.x;
	}
	float far_scale = clamp(fade_start / max(clip.w, 0.001), 0.4, 1.0);
	clip.xy += dir * width * 2.0 * far_scale * clip.w;
	POSITION = PROJECTION_MATRIX[3][3] > 0.5 ? vec4(2.0, 2.0, 2.0, 1.0) : clip;
}

void fragment() {
	ALBEDO = line_color.rgb * glow_multiplier;
}
