shader_type spatial;
render_mode unshaded, fog_disabled, shadows_disabled, cull_disabled, depth_test_disabled, depth_draw_never;

uniform sampler2D scene_depth : hint_depth_texture, repeat_disable, filter_nearest;
uniform vec3 beam_origin;
uniform vec3 beam_direction;
uniform float beam_range;
uniform float beam_edge_cos;
uniform float darkness : hint_range(0.0, 1.0) = 0.0;

void vertex() {
	POSITION = vec4(VERTEX.xy, 1.0, 1.0);
}

void fragment() {
	float depth = texture(scene_depth, SCREEN_UV).r;
	float beam = 0.0;
	if (depth > 0.0) {
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
		vec3 ndc = vec3(SCREEN_UV, depth) * 2.0 - 1.0;
#else
		vec3 ndc = vec3(SCREEN_UV * 2.0 - 1.0, depth);
#endif
		vec4 view_point = INV_PROJECTION_MATRIX * vec4(ndc, 1.0);
		vec3 world_point = (INV_VIEW_MATRIX * vec4(view_point.xyz / view_point.w, 1.0)).xyz;
		vec3 from_lamp = world_point - beam_origin;
		float reach = length(from_lamp);
		float angle = dot(beam_direction, from_lamp / max(reach, 0.001));
		beam = smoothstep(beam_edge_cos, mix(beam_edge_cos, 1.0, 0.65), angle)
				* (1.0 - smoothstep(beam_range * 0.55, beam_range, reach));
	}
	float transmission = 1.0 - darkness * (1.0 - beam);
#if CURRENT_RENDERER != RENDERER_COMPATIBILITY
	// Match the perceived darkening of Compatibility, which blends in sRGB.
	transmission = pow(transmission, 2.2);
#endif
	ALBEDO = vec3(0.0);
	ALPHA = 1.0 - transmission;
}
