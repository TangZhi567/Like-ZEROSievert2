shader_type spatial;
render_mode specular_schlick_ggx;
// The ground of the town. How thick the snow lies, where it has been trodden, driven or blown away has been worked out
// by Land3D; what feet, bodies and blasts have pressed into it comes from Snow3D. The net of the ground carries the
// large forms; into the prints every pixel follows its own line of sight, so they have walls and a floor, and light
// falls into them only from where it can (light()).
#include "res://shaders/hd/ground_base.gdshaderinc"

uniform sampler2D marks : filter_linear_mipmap, repeat_disable, hint_default_black;       // paint on the streets: 1 white, ~.6 yellow
uniform sampler2D trace : filter_linear, repeat_enable, hint_default_black;        // Snow3D: r pressed, g pushed up round it
uniform sampler2D trace_soft : filter_linear, repeat_enable, hint_default_black;   // r, eight times a metre
uniform vec2 trace_m = vec2(40.0, 28.0);
uniform float trace_res = 64.0;
uniform float press = 0.74;
uniform int steps = 11;                    // along the line of sight; 0: prints are only shaded (low quality)
uniform vec3 fresh = vec3(0.80, 0.84, 0.885);
uniform vec3 trodden = vec3(0.50, 0.52, 0.56);       // by feet
uniform vec3 driven = vec3(0.42, 0.365, 0.305);      // by wheels: grit and earth in it
uniform float sparkle = 1.0;

varying float up;              // how high the net lies here
varying vec3 at;               // this pixel in the trace: place (turned), height
varying vec3 spread;           // height of the snow, of the rims, 1: there are prints here
varying vec3 glint;            // a grain of ice: its normal (world), w: none if 0
varying float grain;

vec2 turned(vec2 p) { return vec2(p.x - p.y, p.x + p.y) * 0.70711; }

// the surface at a place of the trace: H thickness of the snow, rim height of what was pushed up
float surf(vec2 t, float H, float rim) {
	vec2 s = textureLod(trace, t / trace_m, 0.0).rg;
	return H - press * H * s.r + rim * s.g * (1.0 - s.r);
}

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float H = textureLod(land, land_uv(wpos.xz), 0.0).r;
	up = H * (1.0 - press * textureLod(trace_soft, turned(wpos.xz) / trace_m, 0.0).r) * relief;
	VERTEX.y += up;
}

void fragment() {
	vec2 p = wpos.xz;
	vec2 dx = dFdx(p), dy = dFdy(p);
	vec2 luv = land_uv(p);
	vec4 L = textureLod(land, luv, 0.0);
	vec4 M = textureLod(stuff, luv, 0.0);       // grey trodden snow, packed, wet, blown bare
	int tb = tbyte(p);
	int raw = tb / 32;
	bool indoors = tb % 32 >= 4;
	float n1 = nz(p, 13.7), n2 = nz(p + 5.0, 4.4);
	float H = indoors ? 0.0 : L.r;
	float rim = min(H * 0.34, 0.052);

	// ---- into the prints
	vec2 tp = turned(p);
	float h = H;
	float pressed = 0.0;
	vec2 bent = vec2(0.0);
	spread = vec3(H, rim, 0.0);
	if (H > 0.006 && textureLod(trace_soft, tp / trace_m, 0.0).r > 0.0015) {
		spread.z = 1.0;
		float y0 = mix(H, up, step(0.5, relief));
		vec3 d = -(INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz;
		vec2 k = turned(d.xz) / min(d.y, -0.2);               // m to the side per m of height
		if (steps > 0) {
			float dh = (H * press + rim) / float(steps);
			float was = 0.0;
			h = H + rim;
			for (int i = 0; i <= steps; i++) {
				float y = surf(tp + k * (h - y0), H, rim);
				if (h <= y) {
					if (i > 0) h += dh * (y - h) / max(y - h + was, 1e-5);
					break;
				}
				was = h - y;
				h -= dh;
			}
			tp += k * (h - y0);
			p += d.xz / min(d.y, -0.2) * (h - y0);
		}
		vec2 s = textureLod(trace, tp / trace_m, 0.0).rg;
		pressed = s.r;
		float e = 1.0 / trace_res;
		bent = vec2(surf(tp + vec2(e, 0.0), H, rim) - surf(tp - vec2(e, 0.0), H, rim), surf(tp + vec2(0.0, e), H, rim) - surf(tp - vec2(0.0, e), H, rim)) / (2.0 * e);
		h = H - press * H * s.r + rim * s.g * (1.0 - s.r);
		bent *= 1.35 / max(length(bent), 1.35);              // (steeper walls would be drawn as ink lines)
	}
	at = vec3(tp, h);

	// ---- what lies under it
	vec4 a;
	vec4 n;
	float rough, spec = 0.3;
	if (built(raw)) {
		floor_of(raw, p, dx, dy, n1, a, n);
		rough = n.b;
		if (!indoors && raw == 3) {
			float mk = textureLod(marks, p / map_m, 0.7).r;
			a.rgb = mix(a.rgb, mk > 0.8 ? vec3(0.46, 0.46, 0.44) : vec3(0.44, 0.34, 0.12), smoothstep(0.25, 0.5, mk) * smoothstep(0.30, 0.62, a.a * 0.7 + n2 * 0.4) * 0.8);
		}
	} else if (raw == 4) {
		// ice: dark and clear, white where it has cracked
		float c1 = abs(nz(p + 3.0, 5.3) - 0.5), c2 = abs(nz(p * 1.3 + 31.0, 2.7) - 0.5);
		float crack = max(smoothstep(0.012, 0.0, c1), smoothstep(0.008, 0.0, c2) * 0.6);
		a = vec4(mix(vec3(0.035, 0.062, 0.078), vec3(0.11, 0.155, 0.18), n2), 0.5);
		a.rgb = mix(a.rgb, vec3(0.5, 0.58, 0.64), crack * 0.55);
		n = vec4(0.0, 0.0, 0.13, 1.0);
		rough = 0.13;
		spec = 0.5;
	} else {
		// frozen earth with last year's grass in it
		vec4 a2, n_2;
		lay(MUD, p, dx, dy, a, n);
		lay(TURF, p, dx, dy, a2, n_2);
		float k = smoothstep(0.35, 0.65, n2 + (a2.a - 0.5) * 0.5);
		a = mix(a, a2, k);
		n = mix(n, n_2, k);
		a.rgb = mix(vec3(dot(a.rgb, vec3(0.3, 0.5, 0.2))), a.rgb, 0.55) * vec3(1.02, 1.0, 1.04) * 1.1;
		rough = n.b;
	}
	// the kerb: a row of stones on the side of the pavement, its edge dark towards the street
	float kerb = 0.0;
	if (!indoors && raw != 4) {
		bool x1 = tid(p + vec2(0.17, 0.0)) == 3, x2 = tid(p - vec2(0.17, 0.0)) == 3, y1 = tid(p + vec2(0.0, 0.17)) == 3, y2 = tid(p - vec2(0.0, 0.17)) == 3;
		if (raw != 3 && (x1 || x2 || y1 || y2)) {
			kerb = 1.0;
			float s = (x1 || x2) ? p.y : p.x;
			float joint = smoothstep(0.03, 0.012, abs(fract(s) - 0.5));
			a.rgb = vec3(0.40, 0.385, 0.36) * (0.78 + 0.4 * a.a) * (0.85 + 0.25 * hash12(vec2(floor(s + 0.5), 3.0))) * (1.0 - 0.55 * joint);
		} else if (raw == 3 && !(x1 && x2 && y1 && y2)) {
			if (tid(p + vec2(0.06, 0.0)) != 3 || tid(p - vec2(0.06, 0.0)) != 3 || tid(p + vec2(0.0, 0.06)) != 3 || tid(p - vec2(0.0, 0.06)) != 3) { a.rgb *= 0.45; kerb = 0.8; }
		}
		kerb *= smoothstep(0.36, 0.52, nz(p + 13.0, 3.1));
	}
	// puddles that have frozen
	float pud = indoors || raw == 4 ? 0.0 : smoothstep(0.35, 0.65, -L.a);
	if (pud > 0.0) {
		float crack = smoothstep(0.016, 0.0, abs(nz(p * 1.3 + 31.0, 1.9) - 0.5));
		a.rgb = mix(a.rgb, mix(a.rgb * vec3(0.40, 0.46, 0.56) + vec3(0.016, 0.024, 0.036), vec3(0.42, 0.48, 0.53), max(crack * 0.5, smoothstep(0.55, 0.75, n2) * 0.25)), pud);
		rough = mix(rough, 0.14, pud);
		n.xy *= 1.0 - pud;
	}
	vec4 cov = texture(cover, p / map_m);
	if (built(raw)) a.rgb *= 1.0 - 0.34 * smoothstep(0.1, 0.9, cov.g) * (indoors ? 0.6 : 1.0);
	float wet = indoors ? 0.0 : M.b;
	a.rgb *= mix(1.0, 0.62, wet);
	rough = mix(rough, 0.34, wet * 0.8);
	vec2 nxy = n.xy;
	float ao = mix(1.0, n.a, 0.8);
	grain = 0.0;

	// ---- the snow itself
	float cover_k = indoors ? 0.0 : smoothstep(0.003, 0.016, h - (a.a - 0.5) * 0.016 - 0.002 - kerb * 0.075);
	if (cover_k > 0.0) {
		vec4 sa, sn;
		lay(SNOW, p, dx, dy, sa, sn);
		float thick = smoothstep(0.02, 0.10, h);
		float grey = clamp(M.r * (0.62 + 0.7 * (nz(p + 9.0, 1.3) - 0.2)), 0.0, 1.0);
		vec3 c = sa.rgb * fresh * mix(0.95, 1.04, n1);
		c = mix(c, c * mix(trodden, driven, M.g) * mix(0.92, 1.14, n2), smoothstep(0.02, 0.72, grey) * 0.94);
		// ash and crumbs of whatever lies about where people are
		float ash = smoothstep(0.60, 0.74, nz(p + 41.0, 3.7)) * smoothstep(0.12, 0.45, M.r);
		c *= 1.0 - 0.30 * ash;
		vec2 bq = p * 5.0 + 0.4 * vec2(nz(p, 1.1), nz(p + 9.0, 1.1)) * 5.0;
		float bit = hash12(floor(bq) + 5.0);
		if (bit > 0.988 - 0.05 * ash * ash && M.r > 0.2) c = mix(c, vec3(0.11, 0.095, 0.08) * (0.6 + bit), smoothstep(0.24, 0.12, length((fract(bq) - 0.5) * vec2(1.0, 0.6 + 40.0 * (1.0 - bit)))) * 0.85);
		c *= mix(vec3(0.74, 0.76, 0.80), vec3(1.0), thick);                  // the ground shimmers through where it is thin
		c *= mix(1.0, 0.66, wet);
		c *= mix(vec3(1.0), vec3(0.56, 0.64, 0.78), smoothstep(0.25, 0.95, pressed) * spread.z);     // pressed snow is denser and bluer
		a.rgb = mix(a.rgb, c, cover_k);
		rough = mix(rough, mix(mix(0.82, 0.60, max(M.g, pressed * 0.6)), 0.30, wet * 0.8), cover_k);
		vec2 sxy = sn.xy * mix(1.0, 0.45, max(M.g, pressed)) * mix(0.5, 1.0, thick);
		nxy = mix(nxy, sxy, cover_k);
		ao = mix(ao, mix(1.0, sn.a, 0.6), cover_k);
		spec = mix(spec, 0.24, cover_k);
		// grains of ice that shine when they happen to lie right
		vec2 g = p * 46.0;
		float r = hash12(floor(g));
		if (r > 0.86 && pressed < 0.5 && grey < 0.5) {
			vec2 t = hash22(floor(g) + 7.0) * 2.0 - 1.0;
			glint = normalize(vec3(t.x * 0.75, 1.0, t.y * 0.75));
			grain = cover_k * thick * sparkle * smoothstep(0.42, 0.15, length(fract(g) - 0.5)) * (r - 0.86) / 0.14;
		}
	}
	// hollows are dark: less sky reaches their floor
	float depth = max(H - h, 0.0);
	ao *= 1.0 - 0.78 * smoothstep(0.0, 0.10, depth);

	vec2 slope = L.yz * (indoors ? 0.0 : 1.0) + vec2(bent.x + bent.y, bent.y - bent.x) * 0.70711;
	if (raw == 4) slope *= cover_k;
	vec3 glow;
	a.rgb = sicken(a.rgb, p, 0.35, TIME, glow);
	float bd = max(max(-p.x, p.x - map_m.x), max(-p.y, p.y - map_m.y));
	a.rgb *= mix(1.0, 0.75, smoothstep(0.5, 9.0, bd));
	ALBEDO = a.rgb;
	EMISSION = glow;
	ROUGHNESS = clamp(rough, 0.04, 1.0);
	SPECULAR = spec;
	AO = ao;
	AO_LIGHT_AFFECT = 0.25;
	NORMAL = normalize((VIEW_MATRIX * vec4(normalize(vec3(nxy.x - slope.x, 1.0, -nxy.y - slope.y)), 0.0)).xyz);
}

void light() {
	float nl = dot(NORMAL, LIGHT);
	float a = ATTENUATION;
	// in a print: does anything of the snow stand between here and the light?
	if (spread.z > 0.5 && a > 0.001) {
		vec3 l = (INV_VIEW_MATRIX * vec4(LIGHT, 0.0)).xyz;
		vec2 k = turned(l.xz) / max(l.y, 0.12);
		float top = spread.x + spread.y - at.z;
		if (top > 0.002) {
			int m = LIGHT_IS_DIRECTIONAL ? 14 : 8;
			float over = 0.0;
			for (int i = 1; i <= m; i++) {
				float t = float(i) / (float(m) + 0.5);
				float h = top * t * mix(t, 1.0, 0.5);            // closer together near by, where the walls are steep
				over = max(over, surf(at.xy + k * h, spread.x, spread.y) - at.z - h);
			}
			a *= 1.0 - smoothstep(0.0, 0.014, over);
		}
	}
	vec3 c = LIGHT_COLOR * a;
	// snow lets a little light through: its dark side is never quite dark
	DIFFUSE_LIGHT += c * (0.318310 * clamp(mix(nl, (nl + 0.25) / 1.25, 0.5), 0.0, 1.0));
	if (nl > 0.0) {
		vec3 hv = normalize(LIGHT + VIEW);
		float nh = clamp(dot(NORMAL, hv), 0.0, 1.0);
		float nv = max(dot(NORMAL, VIEW), 0.05);
		float lh = clamp(dot(LIGHT, hv), 0.0, 1.0);
		float al = ROUGHNESS * ROUGHNESS;
		float q = nh * nh * (al * al - 1.0) + 1.0;
		float dist = al * al / (3.14159 * q * q);
		float vis = 0.5 / mix(2.0 * nl * nv, nl + nv, al);
		float f0 = 0.04;
		float f = f0 + (1.0 - f0) * pow(1.0 - lh, 5.0);
		SPECULAR_LIGHT += c * (dist * vis * f * nl * SPECULAR_AMOUNT * 0.6);
		if (grain > 0.0) {
			vec3 g = normalize((VIEW_MATRIX * vec4(glint, 0.0)).xyz);
			SPECULAR_LIGHT += c * (grain * smoothstep(0.9975, 0.9995, dot(g, hv)) * 5.0);
		}
	}
}
