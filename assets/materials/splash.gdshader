shader_type spatial;
// Drops hitting the ground: rings that grow and fade, each time in another place.
render_mode unshaded, cull_disabled, shadows_disabled, depth_draw_never;

uniform vec4 area = vec4(-7.3, -2.2, 8.4, 17.3); // x0, z0, x1, z1
uniform vec4 cobbles = vec4(-4.8, 3.4, 6.0, 12.4);
uniform vec4 roof;
uniform vec3 tint : source_color = vec3(0.86, 0.92, 0.98);
varying float age;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
bool inside(vec2 p, vec4 r) { return p.x > r.x && p.y > r.y && p.x < r.z && p.y < r.w; }

void vertex() {
	float clock = TIME * (1.8 + INSTANCE_CUSTOM.y) + INSTANCE_CUSTOM.x * 10.0;
	float turn = mod(floor(clock), 997.0);
	age = fract(clock);
	vec2 place = mix(area.xy, area.zw, vec2(hash(vec2(INSTANCE_CUSTOM.z * 91.0, turn)), hash(vec2(turn, INSTANCE_CUSTOM.w * 57.0))));
	float ground = inside(place, cobbles) ? -0.062 : 0.008;
	if (inside(place, roof)) ground = -50.0;
	VERTEX = vec3(place.x, ground, place.y) + VERTEX * mix(0.02, 0.13, age);
	MODELVIEW_MATRIX = VIEW_MATRIX;
}

void fragment() {
	float r = length(UV - 0.5) * 2.0;
	ALBEDO = tint;
	ALPHA = 0.55 * (1.0 - age) * smoothstep(0.55, 0.80, r) * (1.0 - smoothstep(0.85, 1.0, r));
}
