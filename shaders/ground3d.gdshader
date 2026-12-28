shader_type spatial;
render_mode diffuse_toon, specular_disabled;
// 3D port of ground.gdshader. World xz (m) -> logic px (16/m), pixel-quantised at 2 screen px per texel.

uniform sampler2D terrain : filter_nearest;
uniform sampler2D noise_tex : repeat_enable, filter_linear;
uniform vec2 map_px = vec2(1920.0, 1280.0);
uniform float cell = 8.0;
uniform float texel_px = 1.3913;
uniform vec4 rad_zones[4];
uniform int rad_n = 0;
uniform float snow = 0.0;                  // town: drifts on streets and pavements, kerbs, frozen ponds
uniform sampler2D marks : filter_nearest;  // paint on the streets, one texel per logic px: 1 white, ~.6 yellow

varying vec3 wpos;

float bayer4(vec2 p) {
	ivec2 q = ivec2(mod(p, 4.0));
	int i = q.x + q.y * 4;
	float m[16] = float[](0.0, 8.0, 2.0, 10.0, 12.0, 4.0, 14.0, 6.0, 3.0, 11.0, 1.0, 9.0, 15.0, 7.0, 13.0, 5.0);
	return m[i] / 16.0;
}
float n(vec2 p, float sc) { return texture(noise_tex, p / sc).r; }
float hash(vec2 p) { return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453); }
// terrain byte: id * 32, + 8 under a roof
int tbyte(vec2 wp) {
	if (snow > 0.0) wp = clamp(wp, vec2(0.0), map_px - 1.0);
	if (wp.x < 0.0 || wp.y < 0.0 || wp.x >= map_px.x || wp.y >= map_px.y) return 0;
	vec2 uv = (floor(wp / cell) + 0.5) * cell / map_px;
	return int(texture(terrain, uv).r * 255.0 + 0.5);
}
int tid(vec2 wp) { return tbyte(wp) / 32; }

vec3 snow_col(vec2 p, float n2, float d) {
	// soft dunes: three close shades, the darker ones bluish
	float g = n(p + 211.0, 330.0) * 0.62 + n(p + 60.0, 96.0) * 0.4 + (d - 0.5) * 0.05;
	float k = floor(clamp((g - 0.33) * 5.4, 0.0, 2.99)) * 0.5;
	return mix(vec3(172.0, 184.0, 202.0), vec3(204.0, 212.0, 220.0), k) / 255.0;
}

vec3 s2l(vec3 c) { return mix(c / 12.92, pow((c + 0.055) / 1.055, vec3(2.4)), step(0.04045, c)); }
vec3 l2s(vec3 c) { c = max(c, vec3(0.0)); return mix(c * 12.92, 1.055 * pow(c, vec3(1.0 / 2.4)) - 0.055, step(0.0031308, c)); }

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 tc_ = floor(wpos.xz * 16.0 / texel_px);
	vec2 p = tc_ * texel_px;
	float d = bayer4(tc_);
	vec2 warp = vec2(n(p, 37.0) - 0.5, n(p + 91.0, 37.0) - 0.5) * 9.0;
	int t = tid(p + warp);
	int t_raw = tid(p);
	if (t_raw == 2 || t_raw == 3 || t_raw == 5 || t_raw == 7) { t = t_raw; }
	bool roof = snow > 0.0 && tbyte(p) % 32 >= 4;
	float n1 = n(p, 220.0), n2 = n(p, 70.0), n3 = n(p, 9.0);
	vec3 col;
	if (t == 0) {
		float g = clamp(n1 * 0.62 + n2 * 0.3 + n3 * 0.18 - 0.05 + (d - 0.5) * 0.12, 0.0, 1.0);
		col = mix(vec3(44.0, 62.0, 38.0), vec3(96.0, 116.0, 62.0), g) / 255.0;
		float dry = clamp((n(p + 300.0, 380.0) - 0.6) * 5.0, 0.0, 1.0);
		col = mix(col, vec3(120.0, 110.0, 70.0) / 255.0, dry * 0.4);
		if (hash(tc_) > 0.985) col += vec3(0.06, 0.07, 0.03);
	} else if (t == 1) {
		col = (vec3(84.0, 70.0, 52.0) + vec3(44.0, 36.0, 26.0) * (n3 * 0.6 + n1 * 0.4)) / 255.0;
		if (hash(tc_ + 7.0) > 0.97) col *= 0.82;
	} else if (t == 2 || t == 3) {
		vec2 tc = floor(p / 16.0);
		float tone = hash(tc);
		col = (vec3(96.0, 98.0, 96.0) + vec3(tone * 16.0 + n3 * 14.0 + n2 * 8.0)) / 255.0;
		if (t == 3) col = col * vec3(0.62, 0.63, 0.66);
		vec2 m = mod(p, 16.0);
		if (t == 2 && (m.x < texel_px || m.y < texel_px)) col *= 0.8;
		float moss = clamp((n(p + 50.0, 60.0) - 0.66) * 6.0, 0.0, 1.0);
		col = mix(col, vec3(64.0, 82.0, 50.0) / 255.0, moss * 0.55);
		if (tid(p + warp * 1.4) == 0 && n2 > 0.55) {
			col = mix(vec3(48.0, 66.0, 40.0), vec3(84.0, 100.0, 58.0), n3) / 255.0;
		}
		if (snow > 0.0 && !roof) {
			float mk = texture(marks, p / map_px).r;
			if (mk > 0.2 && n3 * 0.6 + n(p + 400.0, 21.0) * 0.5 > 0.47) col = mix(col, mk > 0.8 ? vec3(0.66, 0.67, 0.66) : vec3(0.62, 0.52, 0.3), 0.75);
			// kerb: the pavement stands a hand above the street
			int oth = t == 2 ? 3 : 2;
			float ke = texel_px * 1.5;
			if (tid(p + vec2(ke, 0.0)) == oth || tid(p - vec2(ke, 0.0)) == oth || tid(p + vec2(0.0, ke)) == oth || tid(p - vec2(0.0, ke)) == oth)
				col = t == 2 ? col * 1.22 : col * 0.62;
			// drifts: thin on the street, thicker along the edges and where snow lies next to it
			float edge = 0.0;
			if (tid(p + warp + vec2(13.0, 0.0)) == 6) edge += 0.25;
			if (tid(p + warp - vec2(13.0, 0.0)) == 6) edge += 0.25;
			if (tid(p + warp + vec2(0.0, 13.0)) == 6) edge += 0.25;
			if (tid(p + warp - vec2(0.0, 13.0)) == 6) edge += 0.25;
			float sm = n(p + 140.0, 560.0) * 0.5 + n(p + 33.0, 190.0) * 0.42 + n(p + 71.0, 70.0) * 0.1 + edge * 0.3 - (t == 3 ? 0.05 : 0.0);
			float sk = step(0.575, sm);
			col *= 0.94;
			if (sk < 0.5 && sm > 0.555) col = mix(col, vec3(0.6, 0.65, 0.72), 0.45);    // trodden, half melted rim
			col = mix(col, snow_col(p, n2, d) * 0.98, sk);
		}
	} else if (t == 6) {
		col = snow_col(p, n2, d);
		// frozen grass where the wind has swept the snow thin
		float bare = n(p + 500.0, 620.0) * 0.5 + n(p + 77.0, 210.0) * 0.4 + n(p + 19.0, 70.0) * 0.12;
		vec3 gr = mix(vec3(96.0, 98.0, 80.0), vec3(124.0, 120.0, 96.0), n3) / 255.0;
		if (bare > 0.605) col = mix(gr, col, hash(tc_ + 17.0) > 0.84 ? 0.6 : 0.0);
		else if (bare > 0.585) col = mix(gr, col, 0.62);
		if (hash(tc_ + 3.0) > 0.994) col += 0.06;
	} else if (t == 7) {
		vec2 tc = floor(p / 8.0);
		vec2 m = mod(p, 8.0);
		float chk = mod(tc.x + tc.y, 2.0);
		col = mix(vec3(112.0, 122.0, 121.0), vec3(134.0, 142.0, 138.0), chk) / 255.0 + (hash(tc) - 0.5) * 0.035 + n3 * 0.03;
		if (m.x < texel_px || m.y < texel_px) col *= 0.85;
		float dirt = clamp((n(p + 620.0, 80.0) - 0.56) * 5.0, 0.0, 1.0);
		col = mix(col, vec3(92.0, 90.0, 80.0) / 255.0, dirt * 0.4);
		if (hash(tc + 9.0) > 0.985) col *= 0.7;
	} else if (t == 4 && snow > 0.0) {
		float r = n(p + 60.0, 50.0);
		col = mix(vec3(104.0, 130.0, 150.0), vec3(158.0, 180.0, 194.0), smoothstep(0.35, 0.62, r + (d - 0.5) * 0.1)) / 255.0;
		if (abs(n(p + 20.0, 46.0) - 0.5) < 0.012) col += 0.09;    // cracks in the ice
	} else if (t == 4) {
		float r = n(p + TIME * 6.0, 40.0);
		col = mix(vec3(34.0, 48.0, 62.0), vec3(66.0, 84.0, 100.0), r) / 255.0;
		if (hash(floor(p / 2.0) + floor(TIME * 2.0)) > 0.995) col += 0.12;
		ROUGHNESS = 0.2;
	} else {
		vec2 m = mod(p, vec2(64.0, 6.0));
		col = (vec3(104.0, 80.0, 56.0) + vec3(n3 * 18.0)) / 255.0;
		if (m.y < texel_px) col *= 0.7;
		if (m.x < texel_px && m.y >= texel_px) col *= 0.82;
	}
	// radiation zones: sick yellow-olive ground with blotches, a few faintly glowing specks
	float rk = 0.0;
	for (int i = 0; i < 4; i++) {
		if (i >= rad_n) break;
		float dz = distance(p, rad_zones[i].xy);
		float rr = rad_zones[i].z;
		rk = max(rk, clamp((rr * 1.05 - dz) / (rr * 0.5), 0.0, 1.0));
	}
	if (rk > 0.0 && t != 4) {
		float blot = n(p + 777.0, 26.0);
		float k2 = clamp(rk * 1.25 + (blot - 0.55) * 0.9 + (d - 0.5) * 0.3, 0.0, 1.0);
		vec3 sick = mix(vec3(104.0, 100.0, 46.0), vec3(146.0, 140.0, 66.0), clamp(n3 * 0.7 + blot * 0.5, 0.0, 1.0)) / 255.0;
		if (t == 2 || t == 3 || t == 5 || t == 7) sick = mix(col, sick, 0.3);
		if (t == 6) sick = mix(col * vec3(0.95, 0.96, 0.66), sick, 0.35);
		col = mix(col, sick, k2 * 0.9);
		if (rk > 0.35 && hash(tc_ + 31.0) > 0.993) {
			col = vec3(0.66, 0.9, 0.36);
			EMISSION = vec3(0.25, 0.45, 0.1);
		}
	}
	if (p.x < 0.0 || p.y < 0.0 || p.x > map_px.x || p.y > map_px.y) col *= 0.55;
	float step_ = 8.0 / 255.0;
	col = floor(col / step_ + d * 0.9) * step_;
	ALBEDO = s2l(col);
	if (t != 4) ROUGHNESS = 1.0;
}
