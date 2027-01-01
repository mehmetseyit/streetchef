shader_type spatial;
render_mode unshaded, depth_test_disabled, shadows_disabled, cull_disabled;
// A little clock over food on the heat: it fills, turns green when done and red when it starts to burn.
instance uniform float amount = 0.0;
instance uniform vec4 tint : source_color = vec4(1.0, 0.7, 0.2, 1.0);

void vertex() {
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
}

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float edge = fwidth(r);
	float band = smoothstep(0.60 - edge, 0.60, r) * (1.0 - smoothstep(0.90, 0.90 + edge, r));
	float disc = 1.0 - smoothstep(0.98 - edge, 0.98, r);
	float turn = fract(atan(p.x, -p.y) / TAU);
	float filled = step(turn, amount);
	ALBEDO = mix(vec3(0.02, 0.03, 0.04), mix(vec3(0.16, 0.19, 0.21), tint.rgb, filled), band);
	ALPHA = disc * mix(0.62, 1.0, band);
}
