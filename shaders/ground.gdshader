shader_type canvas_item;
// World-space procedural ground (style A): terrain id map + noise, posterized + Bayer dithered.
// terrain texel = 8 world px. R channel: 0 grass, 1 dirt, 2 concrete, 3 asphalt, 4 water, 5 floor(wood)  (value = id/8)

uniform sampler2D terrain : filter_nearest;
uniform sampler2D noise_tex : repeat_enable, filter_linear;
uniform vec2 map_px = vec2(1920.0, 1280.0);
uniform float cell = 8.0;

varying vec2 world;

void vertex() {
	world = VERTEX;
}

float bayer4(vec2 p) {
	ivec2 q = ivec2(mod(p, 4.0));
	int i = q.x + q.y * 4;
	float m[16] = float[](0.0, 8.0, 2.0, 10.0, 12.0, 4.0, 14.0, 6.0, 3.0, 11.0, 1.0, 9.0, 15.0, 7.0, 13.0, 5.0);
	return m[i] / 16.0;
}

float n(vec2 p, float sc) { return texture(noise_tex, p / sc).r; }

float hash(vec2 p) { return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453); }

int tid(vec2 wp) {
	vec2 uv = (floor(wp / cell) + 0.5) * cell / map_px;
	return int(texture(terrain, uv).r * 8.0 + 0.5);
}

void fragment() {
	vec2 p = floor(world);
	float d = bayer4(p);
	// domain warp for organic borders
	vec2 warp = vec2(n(p, 37.0) - 0.5, n(p + 91.0, 37.0) - 0.5) * 9.0;
	int t = tid(p + warp);
	int t_raw = tid(p);
	if (t_raw == 2 || t_raw == 3 || t_raw == 5) { t = t_raw; } // man-made: crisp edges (except reclaim below)
	float n1 = n(p, 220.0), n2 = n(p, 70.0), n3 = n(p, 9.0);
	vec3 col;
	if (t == 0) {
		float g = clamp(n1 * 0.62 + n2 * 0.3 + n3 * 0.18 - 0.05 + (d - 0.5) * 0.12, 0.0, 1.0);
		col = mix(vec3(34.0, 46.0, 33.0), vec3(78.0, 90.0, 54.0), g) / 255.0;
		float dry = clamp((n(p + 300.0, 380.0) - 0.6) * 5.0, 0.0, 1.0);
		col = mix(col, vec3(96.0, 90.0, 58.0) / 255.0, dry * 0.4);
		if (hash(p) > 0.985) col += vec3(0.06, 0.07, 0.03);
	} else if (t == 1) {
		col = (vec3(66.0, 56.0, 42.0) + vec3(38.0, 32.0, 22.0) * (n3 * 0.6 + n1 * 0.4)) / 255.0;
		if (hash(p + 7.0) > 0.97) col *= 0.82;
	} else if (t == 2 || t == 3) {
		vec2 tc = floor(p / 16.0);
		float tone = hash(tc) ;
		col = (vec3(86.0, 88.0, 86.0) + vec3(tone * 16.0 + n3 * 14.0 + n2 * 8.0)) / 255.0;
		if (t == 3) col = col * vec3(0.62, 0.63, 0.66);
		vec2 m = mod(p, 16.0);
		if (t == 2 && (m.x < 1.0 || m.y < 1.0)) col *= 0.8;
		float moss = clamp((n(p + 50.0, 60.0) - 0.66) * 6.0, 0.0, 1.0);
		col = mix(col, vec3(64.0, 82.0, 50.0) / 255.0, moss * 0.55);
		float crack = step(0.985, hash(floor(p / 2.0) + tc)) ;
		col *= 1.0 - crack * 0.25;
		// grass reclaiming the edges
		if (tid(p + warp * 1.4) == 0 && n2 > 0.55) {
			col = mix(vec3(40.0, 54.0, 36.0), vec3(70.0, 84.0, 52.0), n3) / 255.0;
		}
	} else if (t == 4) {
		float r = n(p + TIME * 6.0, 40.0);
		col = mix(vec3(34.0, 44.0, 54.0), vec3(60.0, 74.0, 88.0), r) / 255.0;
		if (hash(floor(p / 2.0) + floor(TIME * 2.0)) > 0.995) col += 0.12;
	} else if (t == 6) {
		col = mix(vec3(140.0, 154.0, 176.0), vec3(190.0, 198.0, 206.0), n2) / 255.0;
	} else if (t == 7) {
		vec2 tc = floor(p / 8.0);
		col = mix(vec3(100.0, 110.0, 110.0), vec3(122.0, 130.0, 126.0), mod(tc.x + tc.y, 2.0)) / 255.0;
	} else {
		vec2 m = mod(p, vec2(64.0, 6.0));
		col = (vec3(92.0, 70.0, 48.0) + vec3(n3 * 18.0)) / 255.0;
		if (m.y < 1.0) col *= 0.7;
		if (m.x < 1.0 && m.y >= 1.0) col *= 0.82;
	}
	// ordered-dither posterize
	float step_ = 9.0 / 255.0;
	col = floor(col / step_ + d * 0.9) * step_;
	COLOR = vec4(col, 1.0);
}
