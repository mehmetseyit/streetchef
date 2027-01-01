shader_type spatial;
// Falling rain: every instance is one streak that keeps to a box around the camera, entirely on the GPU.
render_mode unshaded, cull_disabled, shadows_disabled, depth_draw_never;

uniform vec3 area = vec3(18.0, 9.0, 18.0);
uniform vec4 roof;              // x0, z0, x1, z1: it stays dry under the cart's awning
uniform float roof_height = 2.4;
uniform vec3 tint : source_color = vec3(0.80, 0.87, 0.95);
uniform float strength = 0.40;
varying float fade;

void vertex() {
	vec3 seed = INSTANCE_CUSTOM.xyz;
	vec3 eye = CAMERA_POSITION_WORLD;
	vec3 wind = vec3(0.10, -1.0, 0.04);
	vec3 at = seed * area + wind * TIME * (7.5 + 2.0 * INSTANCE_CUSTOM.w);
	at = mod(at - eye, area) - area * 0.5 + eye;
	vec3 side = normalize(cross(wind, at - eye));
	float away = length(at - eye);
	fade = smoothstep(0.5, 1.6, away) * (1.0 - smoothstep(6.5, 9.0, away));
	if (at.y < roof_height && at.x > roof.x && at.z > roof.y && at.x < roof.z && at.z < roof.w) fade = 0.0;
	vec3 world = at + side * VERTEX.x * (1.0 + away * 0.22) + wind * VERTEX.y;
	VERTEX = fade > 0.0 ? world : vec3(0.0, -50.0, 0.0);
	MODELVIEW_MATRIX = VIEW_MATRIX;
}

void fragment() {
	ALBEDO = tint;
	ALPHA = strength * fade * smoothstep(0.0, 0.5, UV.y) * (1.0 - smoothstep(0.8, 1.0, UV.y));
}
