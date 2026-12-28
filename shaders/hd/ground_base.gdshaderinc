// What the ground of the forest (ground.gdshader) and the one under snow (snow.gdshader) have in common.
#include "res://shaders/hd/common.gdshaderinc"

uniform sampler2DArray gnd_a : source_color, filter_linear_mipmap_anisotropic, repeat_enable;   // tools/gen_ground.py
uniform sampler2DArray gnd_n : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2DArray mat_a : source_color, filter_linear_mipmap_anisotropic, repeat_enable;   // floors inside: planks, tiles
uniform sampler2DArray mat_n : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;
uniform sampler2D terrain : filter_nearest, repeat_disable;    // id * 32, + 8 under a roof
uniform sampler2D cover : filter_linear, repeat_disable;       // r: crowns overhead, g: walls near by, b: trodden
uniform sampler2D land : filter_linear, repeat_disable;        // Land3D: height, slopes, water
uniform sampler2D stuff : filter_linear, repeat_disable;       // Land3D.mats
uniform sampler2D veg : filter_linear, repeat_disable;         // Land3D.veg
uniform vec2 map_m = vec2(180.0, 124.0);
uniform float land_rim = 16.0;
uniform vec4 rad_zones[4];        // x, z, radius in m
uniform int rad_n = 0;
instance uniform float relief = 1.0;       // 0: the surface is drawn flat

const float TILE = 5.0;           // m: one picture of the ground
const int TURF = 0, FLOOR = 1, EARTH = 2, MUD = 3, GRAVEL = 4, MOSS = 5, SNOW = 6, CONCRETE = 7, ASPHALT = 8;

varying vec3 wpos;

float nz(vec2 p, float m) { return texture(noise_tex, p / m).r; }
vec2 land_uv(vec2 p) { return (p + land_rim) / (map_m + 2.0 * land_rim); }

int tbyte(vec2 p) {
	p = clamp(p, vec2(0.0), map_m - 0.01);       // roads and paths run on beyond the border
	return int(texelFetch(terrain, ivec2(p * 2.0), 0).r * 255.0 + 0.5);
}
int tid(vec2 p) { return tbyte(p) / 32; }
bool built(int t) { return t == 2 || t == 3 || t == 5 || t == 7; }

// one picture of the ground; dx, dy: how p changes from pixel to pixel (it may be asked for inside an if)
void lay(int l, vec2 p, vec2 dx, vec2 dy, out vec4 a, out vec4 n) {
	vec3 q = vec3(p / TILE, float(l));
	dx *= 0.8 / TILE;             // a little crisper than the graphics card would have it
	dy *= 0.8 / TILE;
	a = textureGrad(gnd_a, q, dx, dy);
	n = textureGrad(gnd_n, q, dx, dy);
	n.xy = n.xy * 2.0 - 1.0;
}

// floors made by men: slabs, tar, planks, tiles
void floor_of(int raw, vec2 p, vec2 dx, vec2 dy, float n1, out vec4 a, out vec4 n) {
	if (raw == 2 || raw == 3) {
		vec2 q = p;
		float sh = 0.5;
		if (raw == 2) {            // whole slabs get their own tone
			sh = hash12(floor(p / 2.5) + 3.0);
			q += floor(vec2(sh * 7.0, fract(sh * 13.0) * 5.0)) * 2.5;
		}
		lay(raw == 2 ? CONCRETE : ASPHALT, q, dx, dy, a, n);
		a.rgb *= 0.92 + 0.16 * sh;
	} else {
		vec3 q = vec3(p * 0.25, raw == 5 ? 5.0 : 7.0);
		a = textureGrad(mat_a, q, dx * 0.25, dy * 0.25);
		n = textureGrad(mat_n, q, dx * 0.25, dy * 0.25);
		n.xy = n.xy * 2.0 - 1.0;
	}
	a.rgb *= mix(0.86, 1.10, n1);
}

// the sick ground of a radiation zone
vec3 sicken(vec3 c, vec2 p, float much, float t, out vec3 glow) {
	glow = vec3(0.0);
	float rk = 0.0;
	for (int i = 0; i < rad_n; i++) rk = max(rk, clamp((rad_zones[i].z * 1.05 - distance(p, rad_zones[i].xy)) / (rad_zones[i].z * 0.5), 0.0, 1.0));
	if (rk <= 0.0) return c;
	float blot = nz(p + 48.0, 1.7) * 0.6 + nz(p + 8.0, 5.1) * 0.4;
	float k = clamp(rk * 1.25 + (blot - 0.55) * 0.9, 0.0, 1.0);
	float lum = dot(c, vec3(0.3, 0.5, 0.2));
	vec3 sick = mix(vec3(0.95, 0.82, 0.18), vec3(0.75, 0.8, 0.2), blot) * lum * 1.2;
	float sp = hash12(floor(p * 26.0));
	if (rk > 0.35 && sp > 0.9965) glow = vec3(0.35, 0.75, 0.12) * (0.6 + 0.4 * sin(t * 2.0 + sp * 9000.0)) * 1.6;
	return mix(c, sick, k * much);
}

// rings that drops make on standing water
vec2 rings(vec2 p, float t) {
	vec2 rp = p * 2.6;
	vec2 ci = floor(rp);
	vec2 cf = fract(rp) - 0.5;
	float h = hash12(ci);
	vec2 ho = (hash22(ci + floor(t * 1.4 + h)) - 0.5) * 0.6;
	float rt = fract(t * 1.4 + h);
	float rd = length(cf - ho);
	float rip = sin((rd - rt * 0.5) * 42.0) * smoothstep(0.12, 0.0, abs(rd - rt * 0.42)) * (1.0 - rt);
	return normalize(cf - ho + 1e-4) * rip * 0.35;
}
