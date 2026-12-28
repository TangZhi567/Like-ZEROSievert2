shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;
// Everything built with MB (scripts/view3d/mb.gd): walls, furniture, vehicles, guns. See there for what the vertices carry.
#include "res://shaders/hd/common.gdshaderinc"

uniform sampler2DArray mat_a : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2DArray mat_n : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;
uniform float outdoors = 1.0;      // splashes of mud at the foot, moss, rain
uniform float moss = 0.0;
uniform float snow = 0.0;
uniform float thaw = 0.0;          // how much of it has slid off again, from piece to piece differently (roofs)
uniform float cut_on = 0.0;        // goes down with the walls in front of the room the player is in
uniform sampler2D cut_tex : filter_nearest, repeat_disable, hint_default_black;     // how far each cell is down (Walls3D)
uniform float hole_on = 0.0;       // 1 opens in front of the player, 2 only while a wall hides him
uniform float wear = 1.0;
uniform float grime = 1.0;
uniform float own = 0.0;           // 1: dirt and wear stay on the thing while it moves (people, guns)
uniform float fill = 0.0;          // light of its own: people stay readable in rain and shade
uniform vec3 rim = vec3(0.0);      // and the light behind them that every film set has (Daylight3D)
uniform float old = 0.0;           // years in the rain (scenery): flaking paint, rust that runs, grey wood, dirt that climbs
instance uniform vec4 glow_add : instance_index(1) = vec4(0.0);      // highlight (loot that can be opened)
instance uniform vec4 body : instance_index(0) = vec4(1.0, 0.0, 0.0, 0.0);     // people: how visible, white flash when hit, dead, wet with blood

varying flat vec4 mt;
varying flat vec4 cp;              // this copy among others of its kind: brightness, warmth, how worn, how bleached
varying vec3 wpos;
varying vec3 wn;
varying float over;                // what hangs on a wall ends where the wall ends

void vertex() {
	mt = CUSTOM0;
	over = -1.0;
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	if (cut_on > 0.5) {
		ivec2 sz = textureSize(cut_tex, 0);
		int part = int(0.5 - UV2.y) - 2;     // walls say which cell they belong to; doors and window frames stand in it
		ivec2 cell = part >= 0 ? ivec2(part % sz.x, part / sz.x) : ivec2(floor(MODEL_MATRIX[3].xz));
		float k = texelFetch(cut_tex, clamp(cell, ivec2(0), sz - 1), 0).r;
		float lim = mix(2.6, CUT_H, k);
		if (cut_on > 1.5) {                  // signs, pipes, shutters: cut off there
			if (k > 0.0) over = w.y - lim;
			k = 0.0;
		}
		if (part < 0 || w.y > 2.405 || (NORMAL.y > 0.5 && w.y < 2.3)) lim -= 0.03;     // frames, sills and what lies on the wall vanish in the kerb
		if (k > 0.0 && w.y > lim) {
			VERTEX = (inverse(MODEL_MATRIX) * vec4(w.x, lim, w.z, 1.0)).xyz;
			if (abs(NORMAL.y) < 0.5) UV.y += w.y - lim;      // the picture on the wall stays where it is
			w.y = lim;
		}
	}
	wpos = w;
	wn = normalize(mat3(MODEL_MATRIX) * NORMAL);
	cp = vec4(1.0, 0.0, 0.5, 0.5);
	vec2 at = MODEL_MATRIX[3].xz;
	if (old > 0.0 && abs(at.x) + abs(at.y) > 0.02) {     // walls and fences in one piece stand at the origin: no tone
		vec2 h = hash22(floor(at * 8.0) + 0.5);
		vec2 k = hash22(floor(at.yx * 8.0) + 37.5);
		cp = mix(cp, vec4(0.80 + 0.36 * h.x, h.y - 0.5, k.x, k.y), old);
	}
}

float lum(vec3 c) { return dot(c, vec3(0.2126, 0.7152, 0.0722)); }

void fragment() {
	if (over > 0.0) discard;
	if (hole_on > 0.5) {
		float hk = hole_at(SCREEN_UV, VIEWPORT_SIZE, -VERTEX.z, hole_on > 1.5 ? gp_env.z : gp_hole.w);
		if (hk > ign(FRAGCOORD.xy)) discard;
	}
	if (body.x < 0.99 && body.x <= ign(FRAGCOORD.xy + 7.0)) discard;
	float a = COLOR.a;
	if (a > 0.8 && a < 0.95) {         // wire mesh
		vec2 q = vec2(UV.x + UV.y, UV.x - UV.y) * 15.0;
		vec2 g = abs(fract(q) - 0.5);
		float w = clamp(fwidth(q.x), 0.05, 0.5);
		if (min(g.x, g.y) > 0.08 + w * 0.22) discard;
	} else if (a > 0.95 && a < 0.998) {      // stains, moss, holes, old paint (MB.splat, MB.daub): the edge is eaten away
		vec2 q = vec2(wpos.x + wpos.y * 0.7, wpos.z - wpos.y * 0.6);
		float k = (a - 0.957) * 23.3 + (texture(noise_tex, q * 0.9 + 0.13).r - 0.5) * 1.5 + (texture(noise_tex, q * 3.1 + 0.57).r - 0.5) * 0.8;
		if (k < 0.34) discard;
	}
	int lay = int(mt.x * 255.0 + 0.5);
	float sd = mt.y * 255.0;
	vec2 tuv = UV * 0.25 + fract(vec2(sd * 0.137, sd * 0.2911));
	vec4 al = texture(mat_a, vec3(tuv, float(lay)));
	vec4 nr = texture(mat_n, vec3(tuv, float(lay)));
	float slick = lay == 22 ? smoothstep(0.86, 0.94, mt.z) : 0.0;      // glass: no grain
	al.rgb = mix(al.rgb, vec3(0.2), slick * 0.8);
	vec3 tint = s2l(COLOR.rgb);
	vec3 c = min(al.rgb * tint / 0.2140, vec3(0.92));
	float rough = clamp(nr.b + (0.5 - mt.z) * 1.5, 0.05, 1.0);
	float met = mt.w;
	if (lay == 19 && met > 0.02) {       // cloth: the metal channel is the strength of a camouflage pattern
		vec2 q = UV * 2.1 + sd * 0.17;
		float p1 = texture(noise_tex, q * 0.5).r;
		float p2 = texture(noise_tex, q * 0.83 + 0.41).r;
		c = mix(c, c * vec3(0.42, 0.46, 0.42), smoothstep(0.53, 0.56, p1) * met);
		c = mix(c, c * vec3(1.75, 1.55, 1.25), smoothstep(0.6, 0.63, p2) * met);
		met = 0.0;
	}
	vec2 nw = own > 0.5 ? UV * 2.0 + sd * 0.71 : vec2(wpos.x + wpos.y * 0.7, wpos.z - wpos.y * 0.6);
	float n1 = texture(noise_tex, nw * 0.11).r;
	float n2 = texture(noise_tex, nw * 0.63 + 0.37).r;

	// rims: paint is knocked off, wood and stone get lighter
	float e = 1.0;
	if (UV2.x > 0.0) e = min(e, min(UV.x, UV2.x - UV.x));
	if (UV2.y > 0.0) e = min(e, min(UV.y, UV2.y - UV.y));
	float em = 0.0;
	if (a < 0.26) {
		float ph = hash12(floor(wpos.xz * 9.0) + floor(wpos.y * 9.0));
		em = step(0.45, fract(gp_time * (0.45 + ph * 0.8) + ph));
		c *= mix(0.22, 1.0, em);
	} else if (a < 0.33) {             // a tube near its end, as long as the mains are on (Facade3D.flick)
		vec2 nb = floor(wpos.xz / 16.0);
		float ph = hash12(nb);
		float q = gp_time * (0.45 + 0.4 * ph) + ph * 40.0;
		float f = fract(q);
		em = gp_env.y * (f < 0.6 ? 1.0 : step(0.5, hash12(vec2(floor(f * 26.0), floor(q) + nb.x))));
		c *= mix(0.3, 1.0, em);
	} else if (a < 0.6) {
		em = gp_env.y;
		c *= mix(0.3, 1.0, em);
	} else if (a < 0.8) {
		em = 1.0;
	}
	if (em < 0.5 && e < 0.2) {
		float wd = (0.004 + 0.022 * smoothstep(0.42, 0.8, n2)) * wear;
		float w = smoothstep(wd, wd * 0.35, e);
		float in_ = smoothstep(0.075, 0.01, e) * (1.0 - w);
		if (old > 0.5 && (lay == 15 || lay == 14)) {
			c *= 1.0 - 0.20 * in_ * grime;       // the flakes below take care of the rim
		} else if (lay == 15 || lay == 14) {          // paint, corrugated
			vec3 bare = mix(vec3(0.10, 0.055, 0.03), vec3(0.22, 0.21, 0.2), smoothstep(0.35, 0.6, n1));
			c = mix(c, bare, w * 0.8);
			rough = mix(rough, 0.5, w);
			met = mix(met, 0.35, w);
			c *= 1.0 - 0.24 * in_ * grime;
		} else if (lay == 17 || lay == 5 || lay == 12 || lay == 13) {
			c = mix(c, c * 1.5 + 0.012, w * 0.75);
			c *= 1.0 - 0.28 * in_ * grime;
		} else if (lay == 23 || lay == 19 || lay == 22) {
			c = mix(c, c * 1.5 + 0.008, w * 0.6);
			c *= 1.0 - 0.16 * in_ * grime;
		} else {
			c = mix(c, c * 1.28 + 0.015, w * 0.6);
			c *= 1.0 - 0.18 * in_ * grime;
		}
	}
	vec3 gn = normalize(wn);
	vec2 nxy = nr.rg * 2.0 - 1.0;
	bool wood = lay == 17 || lay == 5 || lay == 12 || lay == 13;
	if (old > 0.0 && em < 0.5 && slick < 0.5) {
		float n3 = texture(noise_tex, nw * 2.3 + 0.71).r;
		float up = smoothstep(0.55, 0.9, gn.y);
		float steep = 1.0 - smoothstep(0.35, 0.8, abs(gn.y));
		// how far below the upper brink of its face a point lies: the way up on the face from the screen derivatives
		vec2 ux = dFdx(UV), uy = dFdy(UV);
		float yx = dFdx(wpos.y), yy = dFdy(wpos.y);
		float det = ux.x * uy.y - ux.y * uy.x;
		vec2 gy = abs(det) > 1e-12 ? vec2(yx * uy.y - yy * ux.y, ux.x * yy - uy.x * yx) / det : vec2(0.0);
		float td = 1.2;
		if (UV2.y > 0.0 && abs(gy.y) > 0.6) td = gy.y < 0.0 ? UV.y : UV2.y - UV.y;
		else if (UV2.x > 0.0 && abs(gy.x) > 0.6) td = gy.x < 0.0 ? UV.x : UV2.x - UV.x;
		// water that ran down: narrow across, long along the fall, strongest below the brink
		float hz = dot(wpos.xz, vec2(gn.z, -gn.x));
		float st = texture(noise_tex, vec2(hz * 2.4 + cp.x * 5.0, wpos.y * 0.14 + 0.3)).r;
		float run = smoothstep(0.50, 0.70, st) * steep * (0.30 + 0.70 * exp(-max(td, 0.0) * 2.2));
		float brink = smoothstep(0.11, 0.0, e);
		float foot = smoothstep(0.45, 0.0, wpos.y) * outdoors;
		float hp = fract(sd * 0.6180 + 0.1);              // each part its own
		float f = n1 * 0.20 + n2 * 0.56 + n3 * 0.24 + brink * 0.12 + foot * 0.06;
		float lim = 0.83 - 0.13 * cp.z - 0.03 * wear;
		c *= cp.x * (1.0 + cp.y * vec3(0.10, 0.0, -0.12));
		if (lay == 15 || lay == 14) {                     // painted metal: flakes off in patches with a crisp edge, rust runs out
			f += lay == 15 ? (al.a - 0.61) * 0.9 : (0.5 - al.a) * 0.10;     // along the scratches; in the valleys of the sheet
			if (lay == 15) lim -= 0.025;
			float bare = smoothstep(lim, lim + 0.018, f);
			float lip = smoothstep(lim - 0.035, lim, f) * (1.0 - bare);
			vec3 sun = vec3(lum(c)) * vec3(1.10, 1.06, 0.98);
			c = mix(c, sun * 1.12, (0.10 + 0.30 * cp.w) * (0.35 + 0.65 * smoothstep(0.1, 1.7, wpos.y + up * 0.8)));
			c = mix(c, c * vec3(0.92, 0.66, 0.48) + vec3(0.010, 0.004, 0.001), smoothstep(lim - 0.11, lim - 0.01, f) * 0.65);     // stained around it
			c *= 1.0 + 0.22 * lip;
			float deep = smoothstep(lim + 0.02, lim + 0.14, f);
			vec3 ru = texture(mat_a, vec3(tuv * 1.6 + 0.37, 16.0)).rgb;
			vec3 rust = mix(ru * vec3(2.3, 2.1, 1.9), ru * 0.95, clamp(deep * 0.75 + (0.5 - n3) * 0.8, 0.0, 1.0));
			c = mix(c, c * vec3(0.78, 0.50, 0.34) + vec3(0.016, 0.006, 0.002), run * (0.35 + 0.65 * cp.z) * 0.85);
			c = mix(c, max(rust, vec3(0.006)), bare * 0.96);
			rough = mix(rough, 0.9, max(bare, run * 0.5));
			met *= 1.0 - bare;
		} else if (lay == 16) {                           // rust: a few brighter runs
			c = mix(c, c * vec3(1.5, 1.25, 1.0), run * 0.5);
		} else if (wood) {
			float q = tint.g / max(tint.r, 0.0001);
			float brown = smoothstep(0.30, 0.42, q) * (1.0 - smoothstep(0.80, 0.94, q)) * step(tint.b, tint.g * 0.9);
			float own_tone = lay == 17 ? 0.86 + 0.28 * hp : 1.0;
			c *= own_tone;
			float lg = lum(c);
			float gk = clamp(0.10 + 0.40 * cp.w + (hp - 0.5) * 0.5 + (n1 - 0.5) * 1.1 + up * 0.30 + smoothstep(0.3, 2.2, wpos.y) * 0.15, 0.0, 1.0);
			c = mix(c, lg * vec3(1.12, 1.02, 0.88) * (1.0 + 0.16 * up), gk * 0.72 * brown);
			if (brown < 0.5) {                            // painted once: gone along the grain
				float pf = texture(noise_tex, UV * vec2(0.45, 2.1) + sd * 0.37).r * 0.55 + n2 * 0.30 + n3 * 0.15 + brink * 0.10 + foot * 0.08;
				float pl = 0.66 - 0.12 * cp.z;
				float bare = smoothstep(pl, pl + 0.02, pf);
				c *= 1.0 + 0.16 * smoothstep(pl - 0.04, pl, pf) * (1.0 - bare);
				c = mix(c, al.rgb / 0.2140 * vec3(0.120, 0.094, 0.068), bare * 0.95);
			}
			float ed = UV2.x > 0.35 ? min(UV.x, UV2.x - UV.x) : 1.0;       // ends drink water: dark, and grey beyond it
			c *= 1.0 - 0.42 * smoothstep(0.10, 0.0, ed + (n3 - 0.5) * 0.16);
			c *= 1.0 - 0.45 * run * (0.4 + 0.6 * cp.z);
		} else if (lay == 3 || lay == 10 || lay == 11 || lay == 20 || lay == 4) {       // stone, plaster
			c *= 1.0 - 0.38 * run;
			c = mix(c, c * vec3(0.72, 0.70, 0.66), smoothstep(0.60, 0.80, n1 * 0.6 + n2 * 0.4) * 0.6);
		} else if (lay == 19 || lay == 22) {              // cloth, paper
			c = mix(c, vec3(lum(c)) * vec3(1.08, 1.03, 0.94) * 1.06, 0.12 + 0.30 * cp.w * smoothstep(0.1, 1.6, wpos.y));
			c *= 1.0 - 0.34 * run;
		}
		// edges are round and nicked
		float wb = 0.011 + 0.022 * smoothstep(0.45, 0.75, n3);
		vec2 tilt = vec2(0.0);
		if (UV2.x > 0.0) tilt.x = max(0.0, 1.0 - (UV2.x - UV.x) / wb) - max(0.0, 1.0 - UV.x / wb);
		if (UV2.y > 0.0) tilt.y = max(0.0, 1.0 - UV.y / wb) - max(0.0, 1.0 - (UV2.y - UV.y) / wb);
		nxy += tilt * 0.8;
	}
	vec3 nv = bump(normalize(NORMAL), VERTEX, UV, nxy, 1.0);
	nv = normalize(mix(nv, normalize(NORMAL), slick * 0.92));
	float ao = nr.a;
	if (outdoors > 0.0 && em < 0.5) {
		// mud splashed up from the ground, dust on what looks up
		float g = smoothstep(0.55, 0.0, wpos.y + (n2 - 0.5) * 0.35) * outdoors;
		if (old > 0.0) {                 // climbs in tongues, wet and dark right at the ground
			float hi = 0.10 + 0.62 * smoothstep(0.36, 0.72, n2 * 0.5 + texture(noise_tex, vec2(dot(wpos.xz, vec2(0.9, -0.9)), 0.37)).r * 0.5);
			g = mix(g, smoothstep(hi, hi * 0.45, wpos.y) * (1.0 - abs(gn.y) * 0.5) * outdoors, old);
			c *= 1.0 - 0.45 * smoothstep(0.14, 0.0, wpos.y) * outdoors * old;
		}
		c = mix(c, vec3(0.075, 0.055, 0.037) * (0.6 + 0.8 * n1), g * 0.5 * grime);
		rough = mix(rough, 0.95, g * 0.6);
		float up = smoothstep(0.55, 0.9, gn.y);
		c = mix(c, vec3(0.105, 0.085, 0.06), up * smoothstep(0.45, 0.8, n1) * 0.22 * outdoors * grime);
		if (moss > 0.0) {
			float mk = smoothstep(0.5, 0.66, n1 * 0.6 + n2 * 0.3 + up * 0.22 + smoothstep(0.5, 0.0, wpos.y) * 0.1 - 0.06) * moss;
			vec4 ms = texture(mat_a, vec3(wpos.xz * 0.25 + wpos.y * 0.2, 9.0));
			c = mix(c, ms.rgb * 0.9, mk * 0.8);
			rough = mix(rough, 0.95, mk);
		}
	}
	if (snow > 0.0 && em < 0.5 && gn.y > 0.35 && wpos.y > 0.05) {
		float k = n1 * 0.6 + n2 * 0.35 + smoothstep(0.35, 0.95, gn.y) * 0.5 - thaw * (0.25 * fract(mt.y * 47.3) + 0.75 * smoothstep(0.35, 0.65, texture(noise_tex, wpos.xz * 0.037 + 0.21).r));
		float sk = smoothstep(0.72, 0.82, k) * snow;
		vec4 sn = texture(mat_a, vec3(wpos.xz * 0.25, 6.0));
		c = mix(c, sn.rgb * 0.95, sk);
		rough = mix(rough, 0.8, sk);
		nv = normalize(mix(nv, normalize(NORMAL), sk));
		met *= 1.0 - sk;
	}
	float wet = gp_env.x * outdoors;
	if (wet > 0.0) {
		c *= mix(1.0, 0.7, wet * (1.0 - met));
		rough = mix(rough, rough * 0.42, wet * (0.55 + 0.45 * gn.y));
	}
	if (body.w > 0.0) {                  // blood soaks into the clothes
		float th = 0.8 - body.w * 0.13;
		float bk = smoothstep(th, th + 0.04, texture(noise_tex, UV * 1.3 + sd * 0.31).r);
		c = mix(c, vec3(0.075, 0.004, 0.004), bk * 0.85);
		rough = mix(rough, 0.4, bk);
	}
	c = mix(c, c * 0.62, body.z);
	ALBEDO = em > 0.5 ? c * 0.25 : c;
	EMISSION = (em > 0.5 ? c * 3.2 * em : vec3(0.0)) + glow_add.rgb * (0.35 + 0.65 * pow(1.0 - clamp(dot(nv, VIEW), 0.0, 1.0), 2.0)) * glow_add.a + vec3(1.0, 0.62, 0.42) * body.y;
	NORMAL = nv;
	ROUGHNESS = rough;
	METALLIC = met;
	SPECULAR = 0.45;
	if (fill > 0.0) {
		float edge = 1.0 - clamp(dot(normalize(NORMAL), VIEW), 0.0, 1.0);
		EMISSION += (c * 0.8 + vec3(0.012, 0.014, 0.018)) * fill * (0.5 + 1.1 * edge * edge) * (1.0 - body.z);
		float behind = clamp(dot(normalize(NORMAL), vec3(-0.28, 0.9, -0.33)) * 1.25, 0.0, 1.0);
		EMISSION += rim * (0.25 + c) * smoothstep(0.35, 0.95, edge) * behind * (1.0 - body.z);
	}
	AO = ao;
	AO_LIGHT_AFFECT = 0.35;
}
