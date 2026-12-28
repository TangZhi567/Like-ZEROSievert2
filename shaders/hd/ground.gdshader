shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
// The ground of the forest and the camp. Where roads, earth, needles, moss and turf lie has been worked out by Land3D;
// here the pictures of them run into each other by height (stones and tufts stick out of what covers them). Floors made
// by men end where the map says so.
#include "res://shaders/hd/ground_base.gdshaderinc"

uniform vec3 turf_dark = vec3(0.80, 0.88, 0.86);     // meadows: cool and dark in the hollows,
uniform vec3 turf_light = vec3(1.16, 1.08, 0.90);    // paler on the rises
uniform vec3 litter = vec3(1.0, 1.0, 1.0);

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	VERTEX.y += textureLod(land, land_uv(wpos.xz), 0.0).r * relief;
}

void fragment() {
	vec2 p = wpos.xz;
	vec2 dx = dFdx(p), dy = dFdy(p);
	vec2 luv = land_uv(p);
	vec4 L = textureLod(land, luv, 0.0);
	vec4 M = textureLod(stuff, luv, 0.0);
	vec4 V = textureLod(veg, luv, 0.0);
	int tb = tbyte(p);
	int raw = tb / 32;
	bool indoors = tb % 32 >= 4;
	float n1 = nz(p, 13.7), n2 = nz(p + 5.0, 4.4);
	vec4 a = vec4(0.0);
	vec4 n = vec4(0.0);
	bool hard = built(raw);
	float over = 1.0;              // how much of what grows here lies over the floor
	if (hard) {
		vec2 wp = (vec2(n2, nz(p + 17.0, 4.4)) - 0.5) * 1.0 + (vec2(nz(p + 2.0, 0.9), nz(p + 7.0, 0.9)) - 0.5) * 0.35;
		int near_ = tid(p + wp);
		// slabs and tar run into each other without a straight line
		int kind = !indoors && raw <= 3 && (near_ == 2 || near_ == 3) ? near_ : raw;
		floor_of(kind, p, dx, dy, n1, a, n);
		over = 0.0;
		if (!indoors && raw <= 3) {
			// both are grey with the same dust, more of it in some places than in others
			float lum = dot(a.rgb, vec3(0.3, 0.5, 0.2));
			float dust = 0.30 + 0.50 * smoothstep(0.35, 0.70, n2 * 0.6 + n1 * 0.4);
			a.rgb = mix(a.rgb, vec3(0.262, 0.232, 0.196) * (0.62 + 1.5 * lum), dust);
			over = smoothstep(0.34, 0.66, V.r + (nz(p + 3.0, 0.9) - 0.5) * 0.9 * min(V.r * 6.0, 1.0) * (1.0 - V.r) + (0.5 - a.a) * 0.5 * min(V.r * 6.0, 1.0));
			V.r = 0.0;
		}
	}
	if (over > 0.0) {
		// the maps are coarse: what meets on them frays here
		float fray = (nz(p + 3.0, 1.9) - 0.5) * 1.9;
		M.r = clamp(M.r + fray * 4.0 * M.r * (1.0 - M.r), 0.0, 1.0);
		M.g = min(clamp(M.g + fray * 3.2 * M.g * (1.0 - M.g), 0.0, 1.0), M.r);
		M.a = clamp(M.a - fray * 4.0 * M.a * (1.0 - M.a), 0.0, 1.0);
		float w[6];
		w[MUD] = M.g;
		w[GRAVEL] = M.b * (1.0 - M.g);
		w[EARTH] = max(M.r - w[MUD] - w[GRAVEL], 0.0);
		float rest = 1.0 - max(M.r, M.g);
		w[FLOOR] = min(M.a, rest);
		w[MOSS] = V.r * rest;
		w[FLOOR] *= 1.0 - V.r * 0.9;
		w[TURF] = max(rest - w[FLOOR] - w[MOSS], 0.0);
		vec4 la[6];
		vec4 ln[6];
		float s[6];
		float m = 0.0;
		for (int i = 0; i < 6; i++) {
			// The blend cutoff can reach -0.24. Keep unsampled layers below it
			// so the second pass never reads undefined colour or normal data.
			s[i] = -1.0;
			if (w[i] < 0.015) continue;
			lay(i, p, dx, dy, la[i], ln[i]);
			s[i] = w[i] + (la[i].a - 0.5) * 0.7 * min(w[i] * 3.0, 1.0);
			m = max(m, s[i]);
		}
		m -= 0.24;
		float sum = 0.0;
		vec4 na = vec4(0.0);
		vec4 nn = vec4(0.0);
		for (int i = 0; i < 6; i++) {
			float b = max(s[i] - m, 0.0);
			if (b <= 0.0) continue;
			vec4 c = la[i];
			if (i == TURF || i == MOSS) c.rgb *= mix(turf_dark, turf_light, V.a) * (1.0 - 0.34 * V.g * (0.4 + V.b)) * (0.76 + 0.46 * c.a);
			else if (i == FLOOR) c.rgb *= litter * mix(0.86, 1.12, n2);
			else c.rgb *= mix(0.90, 1.08, n1) * (0.84 + 0.34 * c.a);
			na += c * b;
			nn += ln[i] * b;
			sum += b;
		}
		na /= max(sum, 1e-4);
		nn /= max(sum, 1e-4);
		a = mix(a, na, over);
		n = mix(n, nn, over);
	}
	vec4 cov = texture(cover, p / map_m);
	if (hard) a.rgb *= 1.0 - 0.34 * smoothstep(0.1, 0.9, cov.g) * (indoors ? 0.6 : 1.0);      // darker along walls
	vec3 glow;
	a.rgb = sicken(a.rgb, p, hard ? 0.25 : 0.7, TIME, glow);
	float rough = n.b;
	vec2 nxy = n.xy;
	float spec = 0.3;
	vec2 slope = L.yz;
	// wet earth, puddles: some stand in the ruts in any weather, rain fills the hollows of roads and yards
	float lake = max(L.a, 0.0);
	float wet = max(gp_env.x * (indoors ? 0.0 : 1.0), smoothstep(0.02, 0.4, lake));
	float pool = max(-L.a, 0.0);
	wet = max(wet, smoothstep(0.02, 0.45, pool) * 0.85);
	float pud = smoothstep(0.40, 0.62, pool + (0.5 - a.a) * 0.3);
	if (gp_env.x > 0.0 && !indoors && raw != 0) {
		float low = clamp(0.5 - L.r * 9.0, 0.0, 1.0);
		pud = max(pud, gp_env.x * smoothstep(0.60, 0.68, nz(p + 77.0, 5.3) * 0.6 + nz(p + 3.0, 1.9) * 0.25 + low * 0.16 + (0.5 - a.a) * 0.08));
	}
	if (wet > 0.0) {
		a.rgb *= mix(1.0, 0.66, wet);
		rough = mix(rough, rough * 0.55, wet);
	}
	if (pud > 0.0) {
		a.rgb = mix(a.rgb, a.rgb * 0.5, pud);
		rough = mix(rough, 0.07, pud);
		nxy = mix(nxy, gp_env.x > 0.05 ? rings(p, TIME) * gp_env.x : vec2(0.0), pud);
		slope *= 1.0 - pud;
		spec = mix(spec, 0.5, pud);
	}
	lake = smoothstep(0.50, 0.64, lake + (nz(p + 2.0, 0.9) - 0.5) * 0.1);
	if (lake > 0.0) {
		float dp = smoothstep(0.55, 1.0, L.a);
		vec2 w1 = vec2(nz(p + TIME * 0.11, 1.9), nz(p.yx - TIME * 0.09, 1.7)) - 0.5;
		vec2 w2 = vec2(nz(p * 1.7 - TIME * 0.16, 0.9), nz(p.yx * 1.6 + TIME * 0.13, 0.8)) - 0.5;
		vec3 wc = mix(vec3(0.045, 0.046, 0.028), vec3(0.008, 0.014, 0.014), dp);
		float scum = smoothstep(0.6, 0.7, nz(p + 21.0, 2.3)) * (1.0 - dp * 0.6);
		wc = mix(wc, vec3(0.05, 0.068, 0.022), scum * 0.7);
		a.rgb = mix(a.rgb, wc, lake);
		rough = mix(rough, mix(0.05, 0.5, scum * 0.7), lake);
		nxy = mix(nxy, (w1 + w2) * 0.16, lake);
		slope *= 1.0 - lake;
		spec = 0.5;
	}
	float bd = max(max(-p.x, p.x - map_m.x), max(-p.y, p.y - map_m.y));
	a.rgb *= mix(1.0, 0.6, smoothstep(0.5, 9.0, bd));
	ALBEDO = a.rgb;
	EMISSION = glow;
	ROUGHNESS = clamp(rough, 0.04, 1.0);
	SPECULAR = spec;
	AO = mix(1.0, n.a, 0.8);
	AO_LIGHT_AFFECT = 0.3;
	NORMAL = normalize((VIEW_MATRIX * vec4(normalize(vec3(nxy.x - slope.x, 1.0, -nxy.y - slope.y)), 0.0)).xyz);
}
