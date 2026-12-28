shader_type spatial;
render_mode cull_disabled, diffuse_lambert_wrap, specular_schlick_ggx, alpha_to_coverage;
// Grass that goes with the camera: one MultiMesh of tufts on a lattice fixed to the land. Whether something grows at a
// knot, how tall and what it is comes out of Land3D's maps and the number of the knot, so nothing is stored and it
// never ends. It takes its tone from the turf it stands in; only the tips are lighter.
#include "res://shaders/hd/common.gdshaderinc"

uniform sampler2D tufts : source_color, filter_linear_mipmap_anisotropic, repeat_disable;    // tools/gen_ground.py: 4 x 4 cells
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;
uniform sampler2D land : filter_linear, repeat_disable;        // Land3D: height, slopes, water
uniform sampler2D stuff : filter_linear, repeat_disable;       // Land3D.mats
uniform sampler2D veg : filter_linear, repeat_disable;         // Land3D.veg: moss, density, length, tone
uniform sampler2D bend : filter_linear, repeat_enable, hint_default_black;     // who walks through it (bend.glsl)
uniform vec2 map_m = vec2(180.0, 124.0);
uniform float land_rim = 16.0;
uniform vec2 bend_m = vec2(40.0);      // size of that map on the land
uniform vec2 centre = vec2(0.0);       // lattice coordinates of the middle (u to the right on screen, v into the picture)
uniform vec2 grid = vec2(170.0, 130.0);
uniform float step_m = 0.2;
uniform float wide = 1.0;              // broader tufts where there are fewer of them
uniform float snow = 0.0;
uniform float relief = 1.0;
uniform vec3 turf_dark = vec3(0.80, 0.88, 0.86);     // as in ground.gdshader
uniform vec3 turf_light = vec3(1.16, 1.08, 0.90);
uniform vec4 rad_zones[4];
uniform int rad_n = 0;

varying vec3 tone;
varying float hgt;
varying float sheen;           // bent by a gust it shows its paler side: that makes the gusts run through it visibly

float nz(vec2 p, float m) { return textureLod(noise_tex, p / m, 1.0).r; }

void vertex() {
	ivec2 g = ivec2(INSTANCE_ID % int(grid.x), INSTANCE_ID / int(grid.x));
	vec2 cell = floor(centre) + vec2(g) - floor(grid * 0.5);
	vec2 r1 = hash22(cell + 11.0);
	vec2 r2 = hash22(cell + 71.0);
	vec2 uv = (cell + r1) * step_m;
	vec2 p = vec2(uv.x + uv.y, -uv.x + uv.y) * 0.70711;      // the lattice is turned 45 degrees, like the camera
	vec2 rim = (grid * 0.5 - abs(vec2(g) - grid * 0.5)) * step_m;
	vec2 luv = (p + land_rim) / (map_m + 2.0 * land_rim);
	vec4 V = textureLod(veg, luv, 0.0);
	float s = step(r2.y, V.g) * smoothstep(0.0, 1.6, min(rim.x, rim.y));
	tone = vec3(1.0);
	float kind = 0.0;
	vec2 box = vec2(0.0);                  // width and height of the card, m
	float stiff = 1.0;
	if (s > 0.0) {
		vec4 M = textureLod(stuff, luv, 0.0);
		float q = fract(r2.x * 7.31);
		float pick = floor(r2.x * 3.999);
		float len = V.b * (0.80 + 0.4 * r1.x) * (0.55 + 0.45 * smoothstep(0.1, 0.8, V.g));      // a clump is tallest in its middle
		tone = mix(turf_dark, turf_light, V.a) * (0.94 + 0.12 * r1.y);
		if (snow > 0.0) {
			kind = q < 0.62 ? 15.0 : 14.0;
			box = q < 0.62 ? vec2(0.55, 0.34 + 0.42 * len) : vec2(0.46, 0.18 + 0.30 * len);
			tone = vec3(1.95, 1.82, 1.62);
		} else {
			float wood = M.a;
			float herbs = nz(p + 60.0, 9.7);
			if (len < 0.34) {
				kind = pick;
				box = vec2(0.42, 0.13 + 0.40 * len);
				if (q < 0.05) { kind = 10.0; box = vec2(0.30, 0.15); }
			} else {
				kind = 4.0 + pick;
				box = vec2(0.46 + 0.22 * len, 0.14 + 0.72 * len);
				if (len > 0.62 && q < 0.06) { kind = 8.0; box *= vec2(0.9, 1.12); }
			}
			if (wood > 0.5) {
				if (q < 0.34) { kind = 9.0; box = vec2(0.80, 0.50) * (0.75 + 0.5 * r1.x); stiff = 0.6; tone *= 0.9; }
				else if (q < 0.5) { kind = 10.0; box = vec2(0.34, 0.18); }
				else box *= 0.8;
			} else if (herbs > 0.66 && q > 0.80 && M.r < 0.3) {       // drifts of flowers, few
				kind = nz(p + 13.0, 31.0) > 0.5 ? 11.0 : 12.0;
				box = vec2(0.40, 0.36 + 0.12 * r1.x);
				tone = vec3(1.0);
			}
			if (textureLod(land, luv, 0.0).a > 0.02) { kind = q < 0.6 ? 13.0 : 4.0 + pick; box = vec2(0.5, 0.85 * (0.7 + 0.5 * r1.x)); }
		}
		for (int i = 0; i < rad_n; i++) {
			float k = smoothstep(1.05, 0.55, distance(p, rad_zones[i].xy) / rad_zones[i].z);
			tone = mix(tone, vec3(1.9, 1.5, 0.35), k * 0.7);
			box *= 1.0 - 0.3 * k;
		}
	}
	// the camera always looks from the same side: the cards stand across its view, more or less, and lean back a little
	float a = -0.7854 + (r1.y - 0.5) * 0.9;
	vec3 v = VERTEX * vec3(box.x * wide, box.y, box.x * wide) * s;
	v.z -= VERTEX.y * box.y * 0.30 * s;
	if (r2.y * 64.0 < floor(r2.y * 64.0) + 0.5) v.x = -v.x;
	v.xz = mat2(vec2(cos(a), sin(a)), vec2(-sin(a), cos(a))) * v.xz;
	hgt = UV.y;
	float up = 1.0 - UV.y;
	sheen = 0.0;
	if (s > 0.0 && up > 0.0) {
		// gusts run through it, and between them it sways a little; the tall gives way more than the short
		vec2 wd = wind_at(p);
		float ph = p.x * 0.8 + p.y * 0.6 + r1.x * 1.4;
		vec2 sway = vec2(sin(gp_time * 1.4294247 + ph), cos(gp_time * 1.1903145 + ph * 1.2)) * 0.05 * (0.25 + 0.75 * length(wd));
		vec2 off = (wd * 0.46 + sway) * gp_env.w * box.y * stiff;
		sheen = smoothstep(0.30, 0.95, length(wd)) * min(gp_env.w, 1.3) * stiff * smoothstep(0.12, 0.35, box.y) * (1.0 - snow);
		// people and dogs push it aside and tread it down; it gets up again
		vec4 b = textureLod(bend, uv / bend_m, 0.0);
		off = off * (1.0 - 0.7 * b.b) + vec2(b.x + b.y, -b.x + b.y) * 0.70711 * min(0.55 * box.y + 0.04, 0.3);
		float l = length(off) / max(box.y, 0.05);
		v.xz += off;
		v.y *= (1.0 - 0.72 * b.b) * (1.0 - 0.35 * min(l * l, 1.0));
	}
	float y0 = textureLod(land, luv, 0.0).r * relief;
	VERTEX = vec3(p.x + v.x, v.y + y0 - 0.012, p.y + v.z);
	NORMAL = vec3(0.0, 1.0, 0.0);
	float cx = mod(kind, 4.0);
	float cy = floor(kind / 4.0);
	UV = (vec2(cx, cy) + vec2(clamp(UV.x, 0.012, 0.988), clamp(UV.y, 0.012, 0.996))) * 0.25;
}

void fragment() {
	vec4 t = texture(tufts, UV, -0.5);
	vec3 c = t.rgb * tone * mix(1.20, 0.66, smoothstep(0.30, 1.0, hgt));
	c *= mix(1.0, 0.76, gp_env.x * (1.0 - snow));
	c = mix(c, c * 1.55 + 0.012, sheen * smoothstep(0.75, 0.1, hgt));
	ALBEDO = c;
	ALPHA = t.a;
	ALPHA_SCISSOR_THRESHOLD = 0.38;
	ALPHA_ANTIALIASING_EDGE = 0.3;
	ALPHA_TEXTURE_COORDINATE = UV * 1024.0;
	NORMAL = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
	BACKLIGHT = c * 0.35;
	ROUGHNESS = mix(0.95, 0.55, gp_env.x);
	SPECULAR = 0.15;
}
