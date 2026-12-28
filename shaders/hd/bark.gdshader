shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;
// Trunks, branches, stumps, stones, snow on branches: the solid parts of plants (Flora3D.Wood). They move with the same
// wind as the needles on them. COLOR tint (.5 = as painted), alpha: light that gets there; UV: one slice of the array is 1 m
// around and 2 m along; CUSTOM0: layer, second layer, how much of it, where in the picture it begins.
#include "res://shaders/hd/flora.gdshaderinc"

uniform sampler2DArray bark_a : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2DArray bark_n : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;
uniform float moss = 0.0;
uniform float climb = 1.0;         // how far up from the ground it grows (0: only on top of things)
uniform float snow = 0.0;
uniform float hole_on = 0.0;

varying flat vec2 lay;
varying float second;
varying vec3 wpos;
varying vec3 rest;
varying vec3 root;
varying vec3 wn;

const float MOSS = 5.0;
const float ROCK = 6.0;
const float SNOW = 8.0;

void vertex() {
	lay = floor(CUSTOM0.xy * 255.0 + 0.5);
	second = CUSTOM0.z;
	root = MODEL_MATRIX[3].xyz;
	rest = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wpos = rest + sway(rest, root);
	wn = normalize(mat3(MODEL_MATRIX) * NORMAL);
	UV += vec2(CUSTOM0.w * 3.7, CUSTOM0.w * 1.9);
	VERTEX = (inverse(MODEL_MATRIX) * vec4(wpos, 1.0)).xyz;
}

void fragment() {
	if (hole_on > 0.5) {
		float hk = hole_at(SCREEN_UV, VIEWPORT_SIZE, -VERTEX.z, gp_hole.w);
		if (hk > ign(FRAGCOORD.xy)) discard;
	}
	vec4 a;
	vec4 n;
	vec3 gn = normalize(wn);
	vec3 tip = vec3(0.0);
	if (abs(lay.x - ROCK) < 0.5) {
		// stones: painted on from three sides, or it runs down them in streaks
		vec3 k = pow(abs(gn), vec3(5.0));
		k /= k.x + k.y + k.z;
		vec3 ux = vec3(rest.z, rest.y * 0.5, lay.x);
		vec3 uy = vec3(rest.x, rest.z * 0.5, lay.x);
		vec3 uz = vec3(rest.x, rest.y * 0.5, lay.x);
		a = texture(bark_a, ux) * k.x + texture(bark_a, uy) * k.y + texture(bark_a, uz) * k.z;
		vec4 nx = texture(bark_n, ux);
		vec4 ny = texture(bark_n, uy);
		vec4 nz = texture(bark_n, uz);
		n = vec4(0.5, 0.5, nx.ba * k.x + ny.ba * k.y + nz.ba * k.z);
		nx.rg = nx.rg * 2.0 - 1.0;
		ny.rg = ny.rg * 2.0 - 1.0;
		nz.rg = nz.rg * 2.0 - 1.0;
		tip = vec3(0.0, -nx.g, nx.r) * k.x + vec3(ny.r, 0.0, -ny.g) * k.y + vec3(nz.r, -nz.g, 0.0) * k.z;
	} else {
		a = texture(bark_a, vec3(UV, lay.x));
		n = texture(bark_n, vec3(UV, lay.x));
	}
	if (second > 0.004) {
		vec4 b = texture(bark_a, vec3(UV, lay.y));
		float k = smoothstep(0.35, 0.65, second + (b.a - a.a) * 0.45);      // one bark breaks up into the other
		a = mix(a, b, k);
		n = mix(n, texture(bark_n, vec3(UV, lay.y)), k);
	}
	vec3 c = a.rgb * s2l(COLOR.rgb) / 0.2140;
	vec2 q = vec2(rest.x + rest.y * 0.7, rest.z - rest.y * 0.6);
	float n1 = texture(noise_tex, q * 0.23).r;
	float n2 = texture(noise_tex, q * 0.97 + 0.37).r;
	float y = wpos.y - root.y;
	float tv = hash12(floor(root.xz * 3.0) + 5.0);
	c *= 0.86 + 0.28 * tv;
	float rough = n.b;
	float nk = 1.0;
	vec2 nxy = n.rg * 2.0 - 1.0;
	float own = step(abs(lay.x - SNOW), 0.5);
	if (moss > 0.0 && own < 0.5 && abs(lay.x - MOSS) > 0.5) {
		// creeps up from the ground and sits on the side away from the sun
		float m = n1 * 0.55 + n2 * 0.35 + smoothstep(1.1, 0.0, y) * 0.3 * climb + max(gn.y, 0.0) * 0.22 + dot(gn.xz, vec2(-0.5, -0.5)) * 0.14 + (tv - 0.5) * 0.28;
		float k = smoothstep(0.66, 0.78, m + (a.a - 0.5) * 0.12) * moss;
		vec4 ms = texture(bark_a, vec3(UV * vec2(1.0, 1.3) + 0.3, MOSS));
		vec4 mn = texture(bark_n, vec3(UV * vec2(1.0, 1.3) + 0.3, MOSS));
		c = mix(c, ms.rgb, k * 0.88);
		nxy = mix(nxy, mn.rg * 2.0 - 1.0, k);
		rough = mix(rough, 0.97, k);
	}
	if (snow > 0.0 && own < 0.5) {
		// on top of things, and blown against one side of the trunk
		float k = smoothstep(0.3, 0.75, gn.y) * 0.75 + smoothstep(0.2, 0.9, dot(gn.xz, vec2(-0.8, 0.6))) * 0.42 * step(0.02, 1.0 - gn.y);
		k = smoothstep(0.62, 0.74, k + (n1 - 0.5) * 0.7 + (n2 - 0.5) * 0.45 + (a.a - 0.5) * 0.15 + 0.12) * snow;
		vec4 sn = texture(bark_a, vec3(rest.xz * vec2(1.0, 0.5) + rest.y * 0.4, SNOW));
		c = mix(c, sn.rgb * 0.95, k);
		rough = mix(rough, 0.78, k);
		nk = 1.0 - 0.75 * k;
	}
	c *= mix(0.6, 1.0, smoothstep(0.0, 0.3, y + 0.04)) * mix(0.35, 1.0, COLOR.a);      // little light at the foot and inside the crown
	float wet = gp_env.x * (1.0 - own);
	c *= mix(1.0, 0.68, wet);
	rough = mix(rough, rough * 0.5, wet * 0.8);
	ALBEDO = c;
	NORMAL = bump(normalize(NORMAL + (VIEW_MATRIX * vec4(tip, 0.0)).xyz * nk), VERTEX, UV, nxy, nk);
	ROUGHNESS = rough;
	SPECULAR = 0.35;
	AO = n.a;
	AO_LIGHT_AFFECT = 0.3;
}
