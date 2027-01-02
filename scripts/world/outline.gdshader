shader_type spatial;
render_mode cull_front, unshaded, shadows_disabled, fog_disabled;
// The inside of a slightly bigger body: only its edge shows around the real one.

uniform vec3 color : source_color = vec3(1.0);
uniform float width = 0.011; // metres

void vertex() {
	VERTEX += NORMAL * width * (1.0 + 0.25 * sin(TIME * 4.0));
	// Further back along the line of sight, so that eyes and folds do not get lines of their own
	vec3 seen = (MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	POSITION = PROJECTION_MATRIX * vec4(seen + normalize(seen) * 0.14, 1.0);
}

void fragment() {
	ALBEDO = color;
}
