shader_type spatial;
// Two-sided foliage. Normals come from the canopy (not the card), so hundreds of leaves
// shade as one soft volume. Wind runs on the GPU instead of rotating nodes every frame.
render_mode cull_disabled, specular_disabled;

uniform float sway = 0.035;
varying vec3 soft_normal;

void vertex() {
	vec3 world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float bend = smoothstep(0.4, 3.5, world.y);
	float t = TIME * 1.3 + world.x * 0.8 + world.z * 0.6;
	VERTEX.x += (sin(t) + 0.35 * sin(t * 2.7 + VERTEX.y * 4.0)) * sway * bend;
	VERTEX.z += cos(t * 0.8) * sway * 0.6 * bend;
	soft_normal = (MODELVIEW_NORMAL_MATRIX * NORMAL);
}

void fragment() {
	NORMAL = normalize(soft_normal);
	ALBEDO = COLOR.rgb;
	ROUGHNESS = 0.9;
	BACKLIGHT = COLOR.rgb * 0.35;
}
