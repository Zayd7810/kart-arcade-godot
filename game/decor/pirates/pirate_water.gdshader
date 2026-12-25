// Sea of the pirate island: turquoise near the beach, deep blue further out,
// a foam line on the shore and slow bands of foam rolling in. Display only.
// UV.x is the distance from the shore (m), UV.y the distance along it (m).
shader_type spatial;
render_mode unshaded, cull_disabled;

uniform vec4 shallow : source_color = vec4(0.36, 0.9, 0.86, 1.0);
uniform vec4 deep : source_color = vec4(0.07, 0.56, 0.74, 1.0);
uniform vec4 foam : source_color = vec4(0.95, 0.99, 1.0, 1.0);

void fragment() {
	float d = UV.x;
	float wobble = sin(UV.y * 0.11) * 0.6 + sin(UV.y * 0.037 + 1.3) * 0.9;
	// Two flat tones, cut sharply, like the shadows of the cartoon style.
	vec3 colour = d + wobble < 14.0 ? shallow.rgb : deep.rgb;
	float shore = 1.0 - step(1.2 + 0.4 * sin(TIME * 1.3 + UV.y * 0.2), d);
	float rolling = step(0.94, fract(d * 0.09 + wobble * 0.05 - TIME * 0.12)) * (1.0 - step(26.0, d));
	ALBEDO = mix(colour, foam.rgb, max(shore, rolling * 0.75));
}
