shader_type spatial;
render_mode unshaded, fog_disabled, shadows_disabled, depth_draw_never;

uniform vec4 lamp_color : source_color;

void vertex() {
	// Keep the lens readable at a distance without enlarging its depth.
	float view_depth = -(MODELVIEW_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).z;
	float min_height = 5.0 * view_depth / (VIEWPORT_SIZE.y * PROJECTION_MATRIX[1][1]);
	VERTEX.xy *= max(1.0, min_height / 0.12);
}

void fragment() {
	ALBEDO = lamp_color.rgb;
	// Draw after the night filter, with normal depth testing against the scene.
	ALPHA = 1.0;
}
