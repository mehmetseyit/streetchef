shader_type spatial;
render_mode cull_disabled;
// People and what they hold. COLOR.rgb is the final colour (sRGB), COLOR.a the roughness (below 0.25 = metal).
// UV2.y packs kind * 65536 + a second colour as RGB565. Kinds 1-12 are fabric patterns, for which UV + UV2.x
// hold the position on the unposed body; 20 is skin (UV = place on the face paint), 21 eyes, 22 hair.

uniform sampler2D face_a : filter_linear_mipmap_anisotropic, repeat_disable; // lips, brows, eyeliner, creases
uniform sampler2D face_b : filter_linear_mipmap_anisotropic, repeat_disable; // blush, eye shadow, beard, age lines
instance uniform vec3 hair_color : source_color = vec3(0.1, 0.05, 0.03);
instance uniform vec3 shadow_color : source_color = vec3(0.35, 0.2, 0.2);
instance uniform vec4 makeup = vec4(0.3, 0.2, 0.0, 0.2); // lips, eyeliner, eye shadow, blush
instance uniform vec4 features = vec4(0.0, 0.0, 0.8, 0.0); // stubble, age lines, brow strength, freckles

varying flat int kind;
varying flat vec3 second;
varying vec3 body_pos;

void vertex() {
	int code = int(round(UV2.y));
	kind = code / 65536;
	int c = code % 65536;
	second = vec3(float(c / 2048) / 31.0, float((c / 32) % 64) / 63.0, float(c % 32) / 31.0);
	body_pos = vec3(UV.x, UV2.x, UV.y);
}

vec3 to_linear(vec3 c) { return mix(pow((c + 0.055) / 1.055, vec3(2.4)), c / 12.92, lessThan(c, vec3(0.04045))); }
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
	switch (kind) {
		case 1: return line(p.y * 26.0, 0.45);                                       // sailor stripes
		case 2: return line(p.x * 60.0, 0.14);                                       // pinstripes
		case 3: return line(p.x * 17.0, 0.42) * 0.5 + line(p.y * 17.0, 0.42) * 0.5;  // plaid
		case 4: case 5: {                                                            // dots, flowers
			float scale = kind == 4 ? 34.0 : 20.0;
			vec2 q = p * scale;
			q.x += 0.5 * mod(floor(q.y), 2.0);
			vec2 cell = floor(q), d = fract(q) - 0.5;
			float r = kind == 4 ? 0.22 : 0.24 + 0.12 * cos(5.0 * atan(d.y, d.x) + hash(cell) * 6.28);
			float w = max(fwidth(p.y) * scale, 0.02);
			return 1.0 - smoothstep(r - w, r + w, length(d));
		}
		case 6: return smoothstep(0.48, 0.54, noise(p * 30.0) * 0.65 + noise(p * 71.0 + 7.0) * 0.35); // camouflage
		case 7: return line(p.y * 9.0, 0.5);                                         // rugby stripes
		case 8: { float n = noise(p * 80.0); return smoothstep(0.10, 0.05, abs(n - 0.62)) ; }      // leopard
		case 9: { float a = line((p.x + p.y) * 11.0, 0.5), b = line((p.x - p.y) * 11.0, 0.5); return abs(a - b); } // diamonds
		case 10: return smoothstep(0.040, 0.036, abs(p.y - 1.24));                   // chest band
		case 11: return line(p.x * 9.0, 0.5);                                        // football stripes
		case 12: return step(0.0, p.x) ;                                             // two halves
	}
	return 0.0;
}

void fragment() {
	vec3 c = COLOR.rgb;
	float rough = COLOR.a;
	SPECULAR = 0.35;
	if (kind > 0 && kind < 20) {
		vec2 p = vec2(atan(body_pos.x, body_pos.z) * 0.155, body_pos.y);
		c = mix(c, second * (0.35 + 0.65 * smoothstep(0.0, 0.5, max(c.r, max(c.g, c.b)))), amount(p));
	}
	vec3 albedo = to_linear(c);
	if (kind == 20) {
		if (UV.x >= 0.0) {
			vec4 a = texture(face_a, UV), b = texture(face_b, UV);
			vec3 warm = albedo * vec3(1.10, 0.72, 0.66); // where blood shows through
			albedo = mix(albedo, warm, b.r * (0.35 + makeup.w * 0.65));
			albedo = mix(albedo, shadow_color * (0.4 + albedo), b.g * makeup.z);
			albedo = mix(albedo, mix(albedo * vec3(0.92, 0.55, 0.52), to_linear(second), makeup.x), a.r);
			rough = mix(rough, 0.33, a.r * (0.35 + 0.65 * makeup.x));
			albedo *= 1.0 - 0.38 * b.a * features.y;
			albedo = mix(albedo, hair_color * 0.55 + albedo * 0.25, b.b * features.x);
			if (features.w > 0.0) {
				float spot = noise(UV * 260.0) * noise(UV * 140.0 + 3.0);
				albedo *= 1.0 - 0.45 * features.w * smoothstep(0.42, 0.62, spot) * smoothstep(0.75, 0.35, abs(UV.y - 0.5) * 4.0);
			}
			albedo = mix(albedo, hair_color * 0.75, smoothstep(0.12, 0.62, a.g) * features.z);
			albedo = mix(albedo, vec3(0.012, 0.008, 0.008), a.b * makeup.y);
			albedo *= mix(vec3(1.0), vec3(0.62, 0.42, 0.38), 1.0 - a.a); // creases glow reddish rather than grey
		}
		// Skin lets a little light through: soft red at grazing angles
		float edge = pow(1.0 - clamp(dot(normalize(NORMAL), VIEW), 0.0, 1.0), 3.0);
		albedo = mix(albedo, albedo * vec3(1.18, 0.86, 0.80), edge * 0.6);
		SPECULAR = 0.42;
	} else if (kind == 21) {
		float r = length(UV);
		float w = fwidth(r) + 0.02;
		vec3 iris = to_linear(second);
		float rays = 0.75 + 0.5 * noise(vec2(atan(UV.y, UV.x) * 9.0, r * 6.0));
		vec3 eye = iris * rays * mix(1.5, 0.45, smoothstep(0.24, 0.50, r));
		eye = mix(vec3(0.004), eye, smoothstep(0.20 - w, 0.20 + w, r));
		albedo = mix(eye, albedo * mix(vec3(1.0), vec3(0.85, 0.62, 0.60), smoothstep(0.6, 1.0, r)), smoothstep(0.50 - w, 0.50 + w, r));
		albedo *= mix(0.55, 1.0, smoothstep(0.42, 0.05, UV.y)); // the shade of the upper lid
		rough = 0.08;
		SPECULAR = 0.6;
		EMISSION = vec3(0.5) * smoothstep(0.13, 0.08, length(UV - vec2(0.17, 0.20))) * (1.0 - smoothstep(1.0, 3.0, r));
	} else if (kind == 22) {
		// Fine strands: brightness varies across the lock, and the shine runs in a soft band
		float streak = noise(vec2(atan(body_pos.x, body_pos.z + 0.02) * 60.0, body_pos.y * 9.0)) * 0.6 + noise(vec2(atan(body_pos.x, body_pos.z + 0.02) * 150.0, body_pos.y * 14.0)) * 0.4;
		albedo *= 0.72 + 0.62 * streak;
		rough = 0.58 + 0.2 * streak;
		SPECULAR = 0.22;
	}
	ALBEDO = albedo;
	METALLIC = rough < 0.25 && kind == 0 ? 0.45 : 0.0;
	ROUGHNESS = rough < 0.25 && kind == 0 ? 0.32 : rough;
}
