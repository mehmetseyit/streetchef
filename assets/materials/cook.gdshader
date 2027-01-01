shader_type spatial;
// Food that browns. The mesh is painted as it looks when done; heat 0 = raw, 1 = done, 2 = burnt.
instance uniform vec4 raw_color : source_color = vec4(1.0, 0.9, 0.85, 1.0);
instance uniform vec4 done_color : source_color = vec4(1.0);
instance uniform float heat = 1.0;
instance uniform float marks = 0.0; // stripes of the grill bars
varying vec3 v_local;

void vertex() {
	v_local = VERTEX; // length runs along X, up is Y
}

void fragment() {
	vec3 col = COLOR.rgb * mix(raw_color.rgb, done_color.rgb, smoothstep(0.0, 1.0, heat));
	float stripe = smoothstep(0.55, 0.88, cos(v_local.x * 95.0 + v_local.z * 26.0)) * smoothstep(0.004, 0.018, abs(v_local.y));
	float sear = stripe * (1.0 - smoothstep(0.125, 0.165, abs(v_local.x))) * marks * clamp((heat - 0.3) / 0.6, 0.0, 0.85);
	col = mix(col, col * vec3(0.16, 0.10, 0.08), smoothstep(1.15, 1.95, heat) * 0.9);
	ALBEDO = mix(col, vec3(0.05, 0.016, 0.008), sear);
	ROUGHNESS = mix(0.32, 0.70, max(sear, smoothstep(1.2, 1.9, heat)));
	SPECULAR = 0.5;
}
