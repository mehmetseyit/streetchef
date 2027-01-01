shader_type spatial;
// Paving in the rain: darker and shiny, with puddles where the noise runs low.
uniform vec3 base : source_color = vec3(1.0);
varying vec3 place;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}

void vertex() { place = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }

void fragment() {
	float depth = noise(place.xz * 0.55 + 3.0) * 0.7 + noise(place.xz * 1.7) * 0.3;
	float puddle = smoothstep(0.60, 0.68, depth);
	vec3 flat_up = (VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz;
	float t = TIME * 3.0;
	vec3 ripple = vec3(sin(place.x * 31.0 + t) + sin(place.z * 23.0 - t * 1.3), 0.0, sin(place.z * 29.0 + t * 1.1) + sin(place.x * 19.0 - t)) * 0.012;
	NORMAL = normalize(mix(NORMAL, flat_up + (VIEW_MATRIX * vec4(ripple, 0.0)).xyz, puddle * 0.9));
	ALBEDO = COLOR.rgb * base * mix(0.62, 0.40, puddle);
	ROUGHNESS = mix(0.42, 0.06, puddle);
	SPECULAR = mix(0.5, 0.8, puddle);
}
