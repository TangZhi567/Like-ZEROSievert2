#[compute]
#version 450
// Works out once per map what the land looks like (Land3D): where wheels have pressed ruts into the roads and grass
// creeps in from their edges, where the ground under the trees is brown, where snow lies thick and where it has been
// trodden, blown or driven away. Eight points per metre; the shaders of ground and grass only look it up.
// stage 0: heights and stuffs, stage 1: slopes.

layout(local_size_x = 8, local_size_y = 8, local_size_z = 1) in;

layout(set = 0, binding = 0, rgba16f) uniform restrict image2D o_land;            // height m, slope to x, slope to z, water (below 0: puddles)
layout(set = 0, binding = 1, rgba8) uniform restrict writeonly image2D o_mats;    // earth, mud, gravel, forest floor | town: grey trodden snow, packed, wet, frozen earth
layout(set = 0, binding = 2, rgba8) uniform restrict writeonly image2D o_veg;     // moss, density of grass, its length, tone
layout(set = 0, binding = 3, r16f) uniform restrict writeonly image2D o_hgt;      // the height once more, for the processor
layout(set = 0, binding = 4) uniform sampler2D terr;       // Scenery3D.terrain_tex
layout(set = 0, binding = 5) uniform sampler2D cover;      // Scenery3D.cover_tex
layout(set = 0, binding = 6) uniform sampler2D walls;      // per cell: 0 nothing, ~.4 fence, 1 wall
layout(set = 0, binding = 7, std430) restrict readonly buffer Segs { vec4 seg[]; };       // a, b | half width, metres before it, road, gauge
layout(set = 0, binding = 8, std430) restrict readonly buffer Things { vec4 thing[]; };   // x, z, half sizes | angle, kind, strength, reach
layout(set = 0, binding = 9, std430) restrict readonly buffer Bins { int bin[]; };        // per square of 8 m: where its list starts, pieces of road, things

layout(push_constant, std430) uniform Params {
	vec2 map_m;
	float res;
	float rim;
	ivec2 squares;
	int stage;
	int kind;          // 0 forest, 1 town, 2 camp
} pc;

const vec2 WIND = vec2(0.94, 0.34);
const int BOX = 1, DOOR = 2, FIRE = 3, HULK = 4, STAND = 5, TREE = 6, SMALL = 7;

float sat(float x) { return clamp(x, 0.0, 1.0); }
float gauss(float x) { return exp(-x * x); }

vec2 hash(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973));
	q += dot(q, q.yzx + 33.33);
	return fract((q.xx + q.yz) * q.zy);
}

float grad(vec2 i, vec2 f) {
	float a = hash(i).x * 6.2831853;
	return dot(vec2(cos(a), sin(a)), f);
}

float gn(vec2 p) {
	vec2 i = floor(p);
	vec2 f = p - i;
	vec2 u = f * f * f * (f * (f * 6.0 - 15.0) + 10.0);
	return mix(mix(grad(i, f), grad(i + vec2(1, 0), f - vec2(1, 0)), u.x), mix(grad(i + vec2(0, 1), f - vec2(0, 1)), grad(i + vec2(1, 1), f - vec2(1, 1)), u.x), u.y);
}

// 0..1, round .5; over .6: 27 % of the land, over .65: 17, over .7: 10, over .75: 5
float fb(vec2 p) { return 0.5 + 0.62 * (gn(p) + 0.5 * gn(p * 2.03 + 17.0) + 0.25 * gn(p * 4.11 + 5.0)); }

int tbyte(vec2 p) { return int(texelFetch(terr, ivec2(clamp(p, vec2(0.0), pc.map_m - 0.01) * 2.0), 0).r * 255.0 + 0.5); }

float soft[8];       // how much of each kind of ground lies round here
void look_round(vec2 p, float step_) {
	for (int i = 0; i < 8; i++) soft[i] = 0.0;
	float sum = 0.0;
	for (int y = -3; y <= 3; y++) for (int x = -3; x <= 3; x++) {
		float w = exp(-float(x * x + y * y) * 0.22);
		soft[tbyte(p + vec2(x, y) * step_) / 32] += w;
		sum += w;
	}
	for (int i = 0; i < 8; i++) soft[i] /= sum;
}

// the nearest wall and the nearest fence: distance, and how far it lies down-wind of it (-1..1)
vec2 wall_near, fence_near;
void look_walls(vec2 p) {
	wall_near = vec2(9.0, 0.0);
	fence_near = vec2(9.0, 0.0);
	ivec2 c = ivec2(floor(p));
	ivec2 n = textureSize(walls, 0);
	for (int y = -3; y <= 3; y++) for (int x = -3; x <= 3; x++) {
		ivec2 q = c + ivec2(x, y);
		if (any(lessThan(q, ivec2(0))) || any(greaterThanEqual(q, n))) continue;
		float k = texelFetch(walls, q, 0).r;
		if (k < 0.1) continue;
		vec2 d = p - (vec2(q) + 0.5);
		// walls are thinner than their cells, and they go on into the next one
		float b = k > 0.7 ? 0.36 : 0.1;
		ivec2 s2 = ivec2(d.x < 0.0 ? -1 : 1, d.y < 0.0 ? -1 : 1);
		vec2 hs = vec2(b);
		if (texelFetch(walls, clamp(q + ivec2(s2.x, 0), ivec2(0), n - 1), 0).r > 0.1) hs.x = 0.5;
		if (texelFetch(walls, clamp(q + ivec2(0, s2.y), ivec2(0), n - 1), 0).r > 0.1) hs.y = 0.5;
		vec2 o = sign(d) * max(abs(d) - hs, 0.0);
		float l = length(o);
		float s = l > 0.001 ? dot(o / l, WIND) : 0.0;
		if (k > 0.7) { if (l < wall_near.x) wall_near = vec2(l, s); }
		else if (l < fence_near.x) fence_near = vec2(l, s);
	}
}

struct Road { float d; float s; float w; float g; float id; };     // distance (signed), metres along it, half width, half gauge

// everything that roads do to a point, gathered
float r_in, r_rut, r_strip, r_side, r_pool, r_bank, r_walk, r_near, r_core, r_foot, r_off;      // r_off: m from the middle of the nearest road

void forest_road(vec2 p, Road r, float n3, float n4) {
	if (r.d > 500.0) return;
	float a = abs(r.d);
	float big = smoothstep(0.72, 1.1, r.w);             // 0 a track in the woods, 1 the main road
	float wob = (fb(vec2(r.s / 9.0, r.id * 7.3)) - 0.5) * 0.55 + (n3 - 0.5) * 0.10;
	float he = r.w + 0.12 + (fb(p / 1.9 + 3.0) - 0.5) * 0.75 + (n4 - 0.5) * 0.3;
	float in_ = 1.0 - smoothstep(he - 0.22, he + 0.16, a);
	float l = r.d + wob;
	float lr = l < 0.0 ? 0.0 : 5.0;
	float worn = smoothstep(0.30, 0.52, fb(vec2(r.s / 3.4 + 40.0 + lr, r.id * 3.1)));     // some stretches are washed flat
	float rw = 0.13 + 0.17 * fb(vec2(r.s / 1.6, r.id + lr));
	float side = abs(abs(l) - r.g - 0.22 * (fb(vec2(r.s / 2.7 + 9.0, r.id * 2.0 + lr)) - 0.5)) + (n4 - 0.5) * 0.10;
	float rut = (1.0 - smoothstep(rw * 0.35, rw * 1.6, side)) * mix(0.35, 1.0, worn) * in_;
	float strip = (1.0 - smoothstep(r.g * 0.34, r.g * 0.62, abs(l) + (n4 - 0.5) * 0.22)) * in_;
	float berm = gauss((abs(l) - r.g - 0.40) / 0.2) * in_;
	// water stands in the ruts here and there, sometimes across both
	float pk = fb(vec2(r.s / 3.1 + 11.0, r.id * 5.7 + sign(l) * 2.0));
	float pool = smoothstep(0.66, 0.74, pk) * (1.0 - smoothstep(0.14, 0.40, side + (n4 - 0.5) * 0.2)) * in_;
	r_in = max(r_in, in_);
	r_rut = max(r_rut, rut);
	r_strip = max(r_strip, strip * mix(1.0, 0.75, big));
	r_side = max(r_side, berm * smoothstep(0.35, 0.6, n3 * 0.5 + fb(vec2(r.s / 4.0, 3.0 + sign(l))) * 0.5) * mix(0.6, 1.0, big));
	r_pool = max(r_pool, pool);
	r_near = max(r_near, 1.0 - smoothstep(r.w + 0.2, r.w + 1.6, a));
}

void street(vec2 p, Road r, float n2, float n3) {
	if (r.d > 500.0) return;
	float a = abs(r.d);
	if (r.g < 0.0) {                        // a footway from a door to the street
		float l = r.d + (fb(vec2(r.s / 3.5, r.id * 3.3)) - 0.5) * 1.1;
		r_foot = max(r_foot, (1.0 - smoothstep(0.16, 0.52, abs(l) + (n3 - 0.5) * 0.25)) * -r.g);
		return;
	}
	float wob = (fb(vec2(r.s / 15.0, r.id * 7.3)) - 0.5) * 1.6;
	float ins = 1.0 - smoothstep(r.w - 0.3, r.w + 0.06, a);
	float rut = 0.0;
	for (int k = 0; k < 2; k++) {           // the way everybody took, and one half snowed under
		float l = r.d - wob * (k == 0 ? 1.0 : 0.5) - (k == 0 ? 0.0 : 1.15 * sign(fb(vec2(r.id * 3.0, 0.5)) - 0.5));
		float side = abs(abs(l) - r.g);
		float w = 0.17 + 0.10 * fb(vec2(r.s / 2.0, r.id + float(k) + (l < 0.0 ? 0.0 : 5.0)));
		float worn = k == 0 ? 0.8 + 0.2 * smoothstep(0.3, 0.6, fb(vec2(r.s / 6.0, 9.0 + r.id))) : 0.5 * smoothstep(0.42, 0.62, fb(vec2(r.s / 8.0, 29.0 + r.id)));
		rut = max(rut, (1.0 - smoothstep(w * 0.55, w * 1.9, side + (n3 - 0.5) * 0.08)) * worn);
	}
	r_in = max(r_in, ins);
	r_rut = max(r_rut, rut * ins);
	r_off = min(r_off, a);
	// what the plough has pushed to the kerb lies there in lumps
	r_core = max(r_core, 1.0 - smoothstep(r.w - 1.0, r.w - 0.7, a));
	r_bank = max(r_bank, gauss((a - r.w + 0.34) / mix(0.20, 0.34, n2)) * (0.5 + 0.9 * n3) * smoothstep(0.34, 0.46, fb(vec2(r.s / 7.0, 13.0 + sign(r.d) + r.id * 2.0))));
	// people keep to the middle of the pavement
	r_walk = max(r_walk, 1.0 - smoothstep(0.18, 0.5, abs(a - r.w - 1.2 + (fb(vec2(r.s / 6.0, 77.0 + r.id)) - 0.5) * 0.8)));
	r_near = max(r_near, 1.0 - smoothstep(r.w + 1.9, r.w + 2.3, a));
}

void roads(vec2 p, int first, int n, float n2, float n3, float n4) {
	r_in = r_rut = r_strip = r_side = r_pool = r_bank = r_walk = r_near = r_core = r_foot = 0.0;
	r_off = 99.0;
	Road best = Road(999.0, 0.0, 0.0, 0.0, -1.0);
	for (int i = 0; i < n; i++) {
		int k = bin[first + i] * 2;
		vec4 a = seg[k];
		vec4 b = seg[k + 1];
		if (b.z != best.id) {
			if (pc.kind == 1) street(p, best, n2, n3); else forest_road(p, best, n3, n4);
			best = Road(999.0, 0.0, 0.0, 0.0, b.z);
		}
		vec2 ba = a.zw - a.xy;
		float t = sat(dot(p - a.xy, ba) / dot(ba, ba));
		vec2 q = p - a.xy - ba * t;
		float d = length(q);
		if (d < abs(best.d)) best = Road(d * (ba.x * q.y - ba.y * q.x < 0.0 ? -1.0 : 1.0), b.y + t * length(ba), b.x, b.w, b.z);
	}
	if (pc.kind == 1) street(p, best, n2, n3); else forest_road(p, best, n3, n4);
}

// distance to a thing with corners (below 0: inside), and how far down-wind of it
vec2 off_thing(vec2 p, vec4 a, float ang) {
	vec2 d = p - a.xy;
	float c = cos(ang), s = sin(ang);
	vec2 q = vec2(c * d.x + s * d.y, -s * d.x + c * d.y);
	vec2 o = sign(q) * max(abs(q) - a.zw, 0.0);
	float l = length(o);
	vec2 wd = vec2(c * WIND.x + s * WIND.y, -s * WIND.x + c * WIND.y);
	vec2 in_ = abs(q) - a.zw;
	return vec2(l + min(max(in_.x, in_.y), 0.0), l > 0.001 ? dot(o / l, wd) : 0.0);
}

// distance to lines that wander over the land: where a wide smooth noise stays the same
float lines(vec2 p, float m, float seed) {
	vec2 q = p / m + seed;
	float t = gn(q);
	vec2 g = vec2(gn(q + vec2(0.03, 0.0)) - t, gn(q + vec2(0.0, 0.03)) - t) / 0.03;
	return abs(t) / max(length(g), 0.25) * m;
}

// ------------------------------------------------------------------ the forest and the camp
void forest(vec2 p, ivec2 ij, int first, int n_seg, int n_thing) {
	float n1 = fb(p / 13.0), n2 = fb(p / 4.3 + 7.0), n3 = fb(p / 1.45 + 19.0), n4 = fb(p / 0.5 + 31.0);
	bool hub = pc.kind == 2;
	int raw = tbyte(p);
	int id = raw / 32;
	float bd = max(max(-p.x, p.x - pc.map_m.x), max(-p.y, p.y - pc.map_m.y));      // closed forest beyond the border
	vec4 cov = texture(cover, clamp(p, vec2(0.0), pc.map_m) / pc.map_m);
	cov = mix(cov, vec4(0.85, 0.0, 0.0, 0.0), smoothstep(-3.5, 1.5, bd + (n2 - 0.5) * 6.0));
	look_round(p + vec2(fb(p / 1.6) - 0.5, fb(p / 1.6 + 50.0) - 0.5) * 0.8, 0.22);
	look_walls(p);
	roads(p, first, n_seg, n2, n3, n4);
	float dirt = soft[1];
	float hard = soft[2] + soft[3] + soft[5] + soft[7];
	float lake = soft[4];
	// old slabs and tar crumble from their edges: earth and grass have eaten into them, and come up through holes
	float eaten = 0.0;
	if ((id == 2 || id == 3) && raw % 32 < 4) {
		float in_ = 0.0, sum = 0.0;
		for (int y = -4; y <= 4; y++) for (int x = -4; x <= 4; x++) {
			float k = exp(-float(x * x + y * y) * 0.12);
			int t = tbyte(p + vec2(x, y) * 0.5) / 32;
			in_ += (t == 2 || t == 3 || t == 5 || t == 7) ? k : 0.0;
			sum += k;
		}
		in_ /= sum;
		float bite = (n2 - 0.5) * 1.5 + (n3 - 0.5) * 0.55 + (n4 - 0.5) * 0.22;
		eaten = 1.0 - smoothstep(0.60, 0.72, in_ + bite * 0.8 * smoothstep(0.50, 0.66, in_) + 0.04);
		eaten = max(eaten, smoothstep(0.63, 0.70, fb(p / 2.6 + 411.0) + (n4 - 0.5) * 0.16));
	}
	float crown = cov.r;
	// things people use: bare round them
	float trod = sat(cov.b * 1.1);
	float burnt = 0.0;
	float path = 0.0;
	float level_ = 0.0;
	for (int i = 0; i < n_thing; i++) {
		int k = bin[first + n_seg + i] * 2;
		vec4 a = thing[k];
		vec4 b = thing[k + 1];
		int kd = int(b.y + 0.5);
		float o = off_thing(p, a, b.x).x;
		float d = o + (n3 - 0.5) * 0.5 + (n4 - 0.5) * 0.2;
		level_ = max(level_, 1.0 - smoothstep(0.1, 0.8, o));
		float q = (1.0 - smoothstep(b.w * 0.35, b.w, d)) * b.z;
		if (kd == DOOR || kd == STAND || kd == BOX) path = max(path, q);
		else if (kd == FIRE) { path = max(path, q); burnt = max(burnt, 1.0 - smoothstep(0.35, 0.8, d)); }
		else if (kd == HULK) trod = max(trod, q * 0.7);
	}
	// what grows or lies here by itself
	float wood = smoothstep(0.26, 0.66, crown * 1.05 + (n2 - 0.5) * 0.5 + (n3 - 0.5) * 0.30);
	float hem = smoothstep(0.04, 0.22, crown + (n3 - 0.5) * 0.14) * (1.0 - smoothstep(0.42, 0.74, crown + (n3 - 0.5) * 0.2));     // where wood and meadow meet
	float damp = smoothstep(0.62, 0.76, fb(p / 11.0 + 90.0));
	float moss = smoothstep(0.60, 0.72, fb(p / 2.2 + 40.0) * 0.8 + wood * 0.1 + damp * 0.14 + crown * 0.08) * wood;
	float bare = smoothstep(0.70, 0.92, fb(p / 3.3 + 61.0) + (n4 - 0.5) * 0.14) * (1.0 - wood) * 0.7;
	// the ways of game and people through meadow and wood: lines along which a wide smooth noise stays the same
	vec2 tp = p / 15.0 + 300.0 + vec2(n3, n4) * 0.02;
	float t0 = gn(tp);
	vec2 tg = vec2(gn(tp + vec2(0.03, 0.0)) - t0, gn(tp + vec2(0.0, 0.03)) - t0) / 0.03;
	float off = abs(t0) / max(length(tg), 0.25) * 15.0;
	float trail = (1.0 - smoothstep(0.10, 0.42, off + (n3 - 0.5) * 0.22)) * smoothstep(0.42, 0.56, fb(p / 21.0 + 317.0)) * smoothstep(-3.0, 1.0, -bd);
	// yards and paths: earth where many walk, turf that held out where nobody does
	float yard = smoothstep(0.22, 0.66, dirt + (n3 - 0.5) * 0.42 + (n4 - 0.5) * 0.16);
	float quiet = smoothstep(0.50, 0.74, fb(p / 4.6 + 23.0) + (n3 - 0.5) * 0.22) * (1.0 - sat(trod * 1.4 + path * 1.6)) * (1.0 - r_near);
	float isle = quiet * (hub ? 0.75 : 0.95);
	yard *= 1.0 - isle;
	// the foot of walls: bare where rain drips off the roof, high weeds just outside of it
	float foot = (1.0 - smoothstep(0.25, 0.75, wall_near.x + (n3 - 0.5) * 0.5)) * (1.0 - hard);
	yard = max(max(yard, foot * 0.9), max(path, trail * mix(0.85, 0.6, wood)));
	float earth = max(yard, r_in);
	// heavier, darker stuff where it is pressed or stays wet
	float soak = smoothstep(0.52, 0.80, fb(p / 3.7 + 71.0) + (n3 - 0.5) * 0.2 + damp * 0.05) * yard * (1.0 - r_near);
	float mud = sat(max(max(r_rut * 0.95, r_pool), max(soak * 0.85, foot * 0.5)));
	mud = max(mud, burnt);
	float gravel = max(r_side, smoothstep(0.70, 0.80, fb(p / 2.1 + 83.0)) * yard * 0.7) * (1.0 - mud);
	float bank = smoothstep(0.02, 0.35, lake);
	mud = max(mud, bank);
	// grass in the middle of the road and creeping in from its sides
	float creep = r_strip * smoothstep(0.44, 0.60, fb(p / 1.1 + 12.0) * 0.6 + fb(p / 5.0 + 8.0) * 0.4);
	earth = max(earth * (1.0 - creep * 0.85), mud);
	mud = min(mud, earth);
	float floor_ = wood * (1.0 - earth);

	// ---- height
	float h = mix(0.030 + 0.055 * (n2 - 0.5) + 0.03 * (n3 - 0.5), 0.012 + 0.05 * (n2 - 0.5) + 0.05 * (n3 - 0.5) + moss * 0.02, wood);
	h = mix(h, 0.0 + 0.022 * (n3 - 0.5) + 0.012 * (n4 - 0.5) - 0.018 * soak, yard);
	float rh = -0.012 + 0.014 * (n4 - 0.5) + 0.03 * (n2 - 0.5) + r_strip * 0.022 + r_side * 0.03;
	rh = mix(rh, -0.075 + 0.02 * (n3 - 0.5), r_rut);
	rh = mix(rh, -0.085, r_pool);
	h = mix(h, rh, r_in);
	h -= damp * 0.03 * (1.0 - earth);
	h = mix(h, -0.11, smoothstep(0.20, 0.5, lake));
	h *= 1.0 - smoothstep(0.04, 0.30, hard);                         // level with floors and slabs
	h = mix(h, 0.0, 1.0 - smoothstep(0.0, 0.5, wall_near.x));
	h *= 1.0 - level_;                                               // nothing hangs over a rut

	// ---- what grows on it
	float tall_fence = (1.0 - smoothstep(0.3, 1.1, fence_near.x + (n3 - 0.5) * 0.6));
	float tall_wall = smoothstep(0.22, 0.4, wall_near.x) * (1.0 - smoothstep(0.7, 1.35, wall_near.x + (n3 - 0.5) * 0.7));
	float clump = fb(p / 1.5 + 101.0) * 0.5 + fb(p / 4.6 + 133.0) * 0.5;
	float lush = fb(p / 9.0 + 151.0) + (n3 - 0.5) * 0.14;                 // which stretch this is
	float dens = mix(0.34 * smoothstep(0.40, 0.58, clump), smoothstep(0.40, 0.56, clump), smoothstep(0.44, 0.54, lush));
	float len = 0.16 + 0.10 * n2 + smoothstep(0.44, 0.56, lush) * 0.22 * smoothstep(0.42, 0.6, clump) + smoothstep(0.58, 0.68, lush) * 0.42 * smoothstep(0.46, 0.62, clump);
	dens = max(dens, hem * smoothstep(0.34, 0.52, clump) * 0.95);
	len = max(len, hem * (0.36 + 0.50 * smoothstep(0.45, 0.65, clump)));
	len += damp * 0.18;
	dens *= mix(1.0, 0.10 + 0.22 * smoothstep(0.58, 0.7, fb(p / 2.7 + 171.0)), wood);
	len = mix(len, 0.45, wood);
	float wild = max(tall_fence, tall_wall * (hub ? 0.55 : 1.0)) * smoothstep(0.40, 0.56, fb(p / 2.0 + 191.0)) * (1.0 - path) * (1.0 - sat(trod * 1.2));
	dens = max(dens, wild * 0.95);
	len = max(len, wild * (0.75 + 0.35 * (n3 - 0.5)));
	dens *= 1.0 - smoothstep(0.25, 0.75, earth - wild * 0.45);
	dens = max(dens, creep * 0.75 * (1.0 - r_rut));
	len = mix(len, 0.16, sat(r_in * 1.3));
	float shoulder = r_near * (1.0 - r_in);
	dens = max(dens, shoulder * smoothstep(0.42, 0.56, fb(p / 1.3 + 211.0)) * 0.9 * (1.0 - wood * 0.6));
	len = mix(len, max(len, 0.42), shoulder * smoothstep(0.48, 0.62, fb(p / 2.2 + 231.0)));
	dens *= 1.0 - 0.75 * sat(trod);
	len *= 1.0 - 0.6 * sat(trod);
	dens *= 1.0 - bare;
	dens *= 1.0 - trail * 0.9;
	// where turf and earth meet, it breaks up into single tufts
	float brim = 4.0 * earth * (1.0 - earth) * (1.0 - wood);
	dens = max(dens, brim * 0.55 * smoothstep(0.35, 0.55, fb(p / 0.9 + 271.0)));
	len = mix(len, max(len, 0.24), brim);
	// reeds round the water
	float reed = smoothstep(0.03, 0.12, lake) * (1.0 - smoothstep(0.35, 0.5, lake)) * smoothstep(0.42, 0.56, fb(p / 2.4 + 251.0));
	dens = max(dens, reed);
	len = max(len, reed);
	dens *= 1.0 - smoothstep(0.02, 0.2, hard);
	if (id == 2 || id == 3 || id == 5 || id == 7) dens = 0.0;
	// one tone for wide stretches: cool and dark in the hollows, paler and dry on the rises
	float tone = sat(0.5 + (n1 - 0.5) * 1.25 + (fb(p / 27.0 + 5.0) - 0.5) * 0.7 - damp * 0.35);

	earth = max(earth, bare);
	// rubble where the slabs break off, then earth, then turf
	float edge = smoothstep(0.02, 0.35, hard) * (1.0 - smoothstep(0.80, 1.0, hard) * (1.0 - eaten));
	earth = max(earth, edge * smoothstep(0.36, 0.56, n2 * 0.4 + n3 * 0.6));
	gravel = max(gravel, edge * smoothstep(0.50, 0.62, n3 * 0.5 + fb(p / 2.3 + 431.0) * 0.5));
	if (eaten > 0.0) {
		dens = eaten * smoothstep(0.44, 0.56, fb(p / 1.2 + 451.0)) * 0.8 * (1.0 - sat(path * 1.4));
		len = 0.14 + 0.22 * n3;
		moss = 0.0;
	}
	gravel = min(gravel, earth);
	imageStore(o_land, ij, vec4(h, 0.0, 0.0, lake > 0.004 ? lake : -r_pool));
	imageStore(o_mats, ij, vec4(earth, mud, gravel, floor_));
	imageStore(o_veg, ij, vec4((id == 2 || id == 3) ? eaten : moss * (1.0 - earth), sat(dens), sat(len), tone));
}

// ------------------------------------------------------------------ the town under snow
void town(vec2 p, ivec2 ij, int first, int n_seg, int n_thing) {
	int raw = tbyte(p);
	int id = raw / 32;
	float bd = max(max(-p.x, p.x - pc.map_m.x), max(-p.y, p.y - pc.map_m.y));
	if (raw % 32 >= 4 && bd < 0.0) {       // under a roof
		imageStore(o_land, ij, vec4(0.0));
		imageStore(o_mats, ij, vec4(0.0));
		imageStore(o_veg, ij, vec4(0.0, 0.0, 0.0, 0.5));
		return;
	}
	float n1 = fb(p / 12.0), n2 = fb(p / 4.0 + 7.0), n3 = fb(p / 1.1 + 19.0), n4 = fb(p / 0.42 + 31.0);
	look_round(p + vec2(fb(p / 1.5) - 0.5, fb(p / 1.5 + 50.0) - 0.5) * 0.35, 0.14);
	look_walls(p);
	roads(p, first, n_seg, n2, n3, n4);
	float open = soft[6] + soft[0] + soft[1];
	float walk = soft[2] + soft[7];
	float road = soft[3];
	float ice = soft[4];
	// ripples and long low waves the wind has made
	float u = dot(p, WIND), v = dot(p, vec2(-WIND.y, WIND.x));
	float wave = fb(vec2(u / 2.3, v / 7.0) + (n2 - 0.5) * 0.9);
	float h = 0.205 + 0.13 * (n1 - 0.5) + 0.06 * (wave - 0.5) + 0.02 * (n3 - 0.5);
	// a few places are blown nearly bare
	float thin = smoothstep(0.66, 0.92, fb(p / 8.0 + 43.0) + (n3 - 0.5) * 0.1) * open;
	h = mix(h, 0.012 + 0.06 * (n3 - 0.5), smoothstep(0.0, 0.75, thin) * 0.95);
	h = mix(h, 0.075 + 0.04 * (n2 - 0.5) + 0.03 * (n3 - 0.5), sat(walk * 1.1));
	h = mix(h, 0.045 + 0.03 * (n2 - 0.5) + 0.022 * (n3 - 0.5), sat(road * 1.1));
	h = mix(h, 0.03 * smoothstep(0.5, 0.7, n2), smoothstep(0.4, 0.8, ice));
	float grey = 0.14 * walk * (0.4 + 1.2 * n2), pack = 0.0, wet = 0.0;
	// yards and squares: cars have turned there, people crossed them
	float lot = smoothstep(0.35, 0.9, road + walk) * (1.0 - r_near);
	float rut2 = 0.0, lane = 0.0;
	for (int k = 0; k < 2; k++) {
		float l = lines(p, k == 0 ? 15.0 : 21.0, k == 0 ? 500.0 : 700.0);
		float on = smoothstep(0.26, 0.36, fb(p / 14.0 + 520.0 + float(k) * 40.0)) * (k == 0 ? 1.0 : 0.75);
		rut2 = max(rut2, (1.0 - smoothstep(0.13, 0.27, abs(l - 0.76) + (n3 - 0.5) * 0.10)) * on);
		lane = max(lane, (1.0 - smoothstep(1.0, 1.9, l + (n3 - 0.5) * 0.8)) * on);
	}
	float tram = (1.0 - smoothstep(0.18, 0.55, lines(p, 10.0, 800.0) + (n3 - 0.5) * 0.25)) * smoothstep(0.38, 0.50, fb(p / 12.0 + 840.0));
	h = mix(h, 0.075 + 0.05 * (n2 - 0.5) + 0.025 * (n3 - 0.5), lot);
	h = mix(h, 0.032 + 0.02 * (n3 - 0.5), lane * lot * 0.85);
	h = mix(h, mix(0.012, 0.0015, smoothstep(0.35, 0.60, fb(p / 2.4 + 3.0))), rut2 * lot * 0.96);
	grey = max(grey, lot * max(0.10 + 0.22 * smoothstep(0.45, 0.75, n2), max(lane * (0.50 + 0.4 * n3), rut2 * 1.2)));
	pack = max(pack, lot * max(lane * 0.75, rut2));
	wet = max(wet, lot * rut2 * 0.85);
	// cleared snow lies round its rim
	float heap = gauss((road - 0.72) / 0.22) * (1.0 - r_near) * smoothstep(0.46, 0.56, fb(p / 5.0 + 860.0)) * (0.6 + 0.8 * n3);
	h = max(h, 0.24 * heap);
	// the pavement: one trodden line along it
	float wk = r_walk * (1.0 - r_in) * smoothstep(0.35, 0.6, walk);
	h = mix(h, 0.030 + 0.012 * (n4 - 0.5), wk * 0.85);
	grey = max(grey, wk * 0.7);
	pack = max(pack, wk * 0.8);
	// what the plough left along the kerb
	float bank = r_bank * (1.0 - r_core) * (1.0 - smoothstep(0.2, 0.6, open));
	h = max(h, 0.04 + 0.25 * bank);
	grey = max(grey, bank * 0.5 * smoothstep(0.35, 0.6, n3));
	// drifts: deep in the lee of walls, a little before them, along fences on both sides
	float lee = wall_near.y * 0.5 + 0.5;
	float dw = (0.9 + 0.5 * (n2 - 0.5)) * exp(-wall_near.x / mix(0.35, 0.75, lee)) * mix(0.07, 0.25, lee) * (0.55 + 0.9 * n2);
	float df = exp(-fence_near.x / 0.5) * mix(0.10, 0.20, fence_near.y * 0.5 + 0.5) * (0.5 + n2);
	h += max(dw, df) * (1.0 - 0.55 * sat(road)) * (1.0 - thin * 0.5);
	float path = max(r_foot * (1.0 - r_core), tram * lot * 0.8), melt = 0.0, under = 0.0, drift = 0.0;
	for (int i = 0; i < n_thing; i++) {
		int k = bin[first + n_seg + i] * 2;
		vec4 a = thing[k];
		vec4 b = thing[k + 1];
		int kd = int(b.y + 0.5);
		vec2 o = off_thing(p, a, b.x);
		float d = o.x + (n3 - 0.5) * 0.28;
		if (kd == DOOR) {          // widest at the door, then it loses itself
			vec2 q = p - a.xy;
			float l = cos(b.x) * q.x + sin(b.x) * q.y;
			float across = abs(-sin(b.x) * q.x + cos(b.x) * q.y + (fb(vec2(l / 1.9, a.x + a.y)) - 0.5) * 1.1 * smoothstep(-0.8, 0.6, l));
			float way = (1.0 - smoothstep(0.28, 0.75 - 0.10 * l, across + (n3 - 0.5) * 0.3)) * (1.0 - smoothstep(0.6, 2.3, l)) * smoothstep(-1.9, -1.5, l);
			path = max(path, way);
		} else if (kd == BOX) {
			path = max(path, (1.0 - smoothstep(b.w * 0.25, b.w, d + (n2 - 0.5) * 0.4)) * b.z);
			drift = max(drift, exp(-max(o.x, 0.0) / 0.13) * mix(0.05, 0.13, o.y * 0.5 + 0.5));
		}
		else if (kd == STAND) path = max(path, (1.0 - smoothstep(b.w * 0.3, b.w, d + (n3 - 0.5) * 0.5)) * b.z * 0.8);
		else if (kd == FIRE) melt = max(melt, 1.0 - smoothstep(0.45, b.w, d + (n3 - 0.5) * 0.4));
		else if (kd == HULK) {
			// the wind has filled it up to the axles, higher in the lee
			float w = o.y * 0.5 + 0.5;
			drift = max(drift, exp(-max(o.x + (n3 - 0.5) * 0.2, 0.0) / mix(0.24, 0.62, w)) * mix(0.17, 0.27, w) * (0.75 + 0.5 * n2) * smoothstep(-0.55, -0.20, o.x) * b.z);
			under = max(under, 1.0 - smoothstep(-0.55, -0.25, o.x));
		} else if (kd == TREE || kd == SMALL) {
			float w = o.y * 0.5 + 0.5;
			drift = max(drift, exp(-max(o.x, 0.0) / mix(0.20, 0.42, w)) * mix(0.11, 0.18, w) * (0.7 + 0.6 * n2) * b.z);
		}
	}
	h = mix(h, 0.02, under * 0.85);
	h = mix(h, 0.028 + 0.014 * (n4 - 0.5), path * 0.88);
	grey = max(grey, path * 0.75);
	pack = max(pack, path * 0.7);
	// wheels
	h = mix(h, mix(0.016, 0.0015, smoothstep(0.35, 0.60, fb(p / 3.0 + 3.0))), r_rut * 0.96);
	float used = r_in * (0.66 + 0.6 * (fb(vec2(p.x + p.y, p.x - p.y) * 0.21) - 0.5)) * (0.72 + 0.28 * smoothstep(2.6, 0.9, r_off));      // most of the traffic keeps to the middle
	grey = max(grey, used + r_rut * 0.35);
	pack = max(pack, max(r_rut, r_in * 0.75));
	// what was pushed aside or blown there is cleaner
	float clean = sat(max(bank, heap) * 1.1);
	grey *= 1.0 - 0.60 * clean;
	pack *= 1.0 - 0.5 * clean;
	wet = max(wet, r_rut * 0.8);
	h = mix(h, max(h, drift), step(0.01, drift));
	grey *= 1.0 - 0.75 * smoothstep(0.05, 0.16, drift);
	wet *= 1.0 - smoothstep(0.02, 0.10, drift);
	// melted and frozen again
	float pud = smoothstep(0.755, 0.80, fb(p / 2.6 + 881.0) + (n3 - 0.5) * 0.05 + 0.06 * max(r_rut, rut2 * lot)) * smoothstep(0.5, 0.9, road) * (1.0 - clean) * (1.0 - smoothstep(0.01, 0.06, drift));
	h = mix(h, 0.0, pud);
	h = mix(h, 0.0, melt);
	wet = max(wet, melt);
	grey = max(grey, melt * 0.6);
	// steps of doors are level with the floor inside
	h = max(h, 0.0);

	// frozen stalks stand out of it in the open, in clumps
	float clump = fb(p / 1.9 + 101.0) * 0.5 + fb(p / 6.0 + 133.0) * 0.5;
	float dens = smoothstep(0.60, 0.76, clump) * 0.30 * open;
	dens = max(dens, exp(-fence_near.x / 0.6) * smoothstep(0.45, 0.6, n2) * 0.34 * open);
	dens = max(dens, thin * 0.34);
	dens *= (1.0 - path) * (1.0 - r_near) * (1.0 - melt) * smoothstep(0.25, 0.6, wall_near.x);
	if (id != 6) dens = 0.0;
	float len = 0.35 + 0.5 * smoothstep(0.55, 0.75, fb(p / 4.0 + 151.0));
	imageStore(o_land, ij, vec4(h, 0.0, 0.0, ice > 0.004 ? ice : -pud));
	imageStore(o_mats, ij, vec4(sat(grey), sat(pack), sat(wet), sat(thin)));
	imageStore(o_veg, ij, vec4(0.0, sat(dens), sat(len), sat(0.5 + (n1 - 0.5) * 1.2)));
}

void main() {
	ivec2 ij = ivec2(gl_GlobalInvocationID.xy);
	ivec2 size = imageSize(o_hgt);
	if (any(greaterThanEqual(ij, size))) return;
	if (pc.stage == 1) {
		vec4 c = imageLoad(o_land, ij);
		ivec2 a = max(ij - 1, ivec2(0));
		ivec2 b = min(ij + 1, size - 1);
		float sx = imageLoad(o_land, ivec2(b.x, ij.y)).x - imageLoad(o_land, ivec2(a.x, ij.y)).x;
		float sy = imageLoad(o_land, ivec2(ij.x, b.y)).x - imageLoad(o_land, ivec2(ij.x, a.y)).x;
		imageStore(o_land, ij, vec4(c.x, vec2(sx, sy) * 0.5 * pc.res, c.w));
		imageStore(o_hgt, ij, vec4(c.x));
		return;
	}
	vec2 p = (vec2(ij) + 0.5) / pc.res - pc.rim;
	ivec2 q = clamp(ij / 64, ivec2(0), pc.squares - 1);
	int k = (q.y * pc.squares.x + q.x) * 3;
	if (pc.kind == 1) town(p, ij, bin[k], bin[k + 1], bin[k + 2]);
	else forest(p, ij, bin[k], bin[k + 1], bin[k + 2]);
}
