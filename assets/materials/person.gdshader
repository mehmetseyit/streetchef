shader_type spatial;
// People and what they hold. COLOR.rgb is the final colour (sRGB), COLOR.a the roughness (below 0.25 = metal).
// UV + UV2.x hold the position on the unposed body, so fabric patterns stick to the clothes;
// UV2.y packs pattern * 65536 + second colour as RGB565.

varying flat int pattern;
varying flat vec3 second;
varying vec3 body_pos;

void vertex() {
	int code = int(round(UV2.y));
	pattern = code / 65536;
	int c = code % 65536;
	second = vec3(float(c / 2048) / 31.0, float((c / 32) % 64) / 63.0, float(c % 32) / 31.0);
	body_pos = vec3(UV.x, UV2.x, UV.y);
}

float line(float x, float duty) { // anti-aliased stripes, one per unit; fades to its average far away
	float w = max(fwidth(x), 0.0001);
	float f = abs(fract(x) - 0.5) * 2.0;
	return mix(smoothstep(1.0 - duty - w, 1.0 - duty + w, f), duty, clamp(w * 1.5 - 0.5, 0.0, 1.0));
}
float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p), f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}
float amount(vec2 p) {
	switch (pattern) {
		case 1: return line(p.y * 22.0, 0.45);                                       // sailor stripes
		case 2: return line(p.x * 40.0, 0.16);                                       // pinstripes
		case 3: return line(p.x * 13.0, 0.42) * 0.5 + line(p.y * 13.0, 0.42) * 0.5;  // plaid
		case 4: case 5: {                                                            // dots, flowers
			float scale = pattern == 4 ? 24.0 : 15.0;
			vec2 q = p * scale;
			q.x += 0.5 * mod(floor(q.y), 2.0);
			vec2 cell = floor(q), d = fract(q) - 0.5;
			float r = pattern == 4 ? 0.24 : 0.24 + 0.12 * cos(5.0 * atan(d.y, d.x) + hash(cell) * 6.28);
			float w = max(fwidth(p.y) * scale, 0.02);
			return 1.0 - smoothstep(r - w, r + w, length(d));
		}
		case 6: return smoothstep(0.48, 0.54, noise(p * 26.0) * 0.65 + noise(p * 61.0 + 7.0) * 0.35); // camouflage
		case 7: return line(p.y * 8.0, 0.5);                                         // rugby stripes
		case 8: { float n = noise(p * 62.0); return smoothstep(0.10, 0.05, abs(n - 0.62)) ; }      // leopard
		case 9: { float a = line((p.x + p.y) * 9.0, 0.5), b = line((p.x - p.y) * 9.0, 0.5); return abs(a - b); } // diamonds
		case 10: return smoothstep(0.034, 0.030, abs(p.y - 1.06));                   // chest band
		case 11: return line(p.x * 7.5, 0.5);                                        // football stripes
		case 12: return step(0.0, p.x) ;                                             // two halves
	}
	return 0.0;
}

void fragment() {
	vec3 c = COLOR.rgb;
	if (pattern > 0) {
		vec2 p = vec2(atan(body_pos.x, body_pos.z) * 0.155, body_pos.y);
		c = mix(c, second * (0.35 + 0.65 * smoothstep(0.0, 0.5, max(c.r, max(c.g, c.b)))), amount(p));
	}
	ALBEDO = mix(pow((c + 0.055) / 1.055, vec3(2.4)), c / 12.92, lessThan(c, vec3(0.04045)));
	METALLIC = COLOR.a < 0.25 ? 0.75 : 0.0;
	ROUGHNESS = COLOR.a < 0.25 ? 0.32 : COLOR.a;
	SPECULAR = 0.35;
}
