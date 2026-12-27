shader_type spatial;
// Colour and grill marks follow the cooking progress; the marks are painted, not modelled.
uniform vec4 body_color : source_color = vec4(0.88, 0.42, 0.38, 1.0);
uniform float sear_amount : hint_range(0.0, 1.0) = 0.0;
varying vec3 v_local;

void vertex() {
	v_local = VERTEX; // length runs along X, up is Y
}

void fragment() {
	float stripe = smoothstep(0.55, 0.88, cos(v_local.x * 95.0 + v_local.z * 26.0));
	float len_mask = 1.0 - smoothstep(0.105, 0.145, abs(v_local.x));
	float side_mask = smoothstep(0.004, 0.018, abs(v_local.y));
	float sear = stripe * len_mask * side_mask * sear_amount;
	float tip = smoothstep(0.145, 0.172, abs(v_local.x)) * 0.30;
	ALBEDO = mix(body_color.rgb * (1.0 - tip), vec3(0.05, 0.016, 0.008), sear * 0.85);
	ROUGHNESS = mix(0.30, 0.65, sear);
	SPECULAR = 0.5;
}
