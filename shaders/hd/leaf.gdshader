shader_type spatial;
render_mode cull_disabled, diffuse_lambert_wrap, specular_schlick_ggx, alpha_to_coverage;
// Twigs with needles, leaves, ferns: cards cut out of the foliage atlas (tools/gen_foliage.py, Flora3D.Cards).
// COLOR.rgb tint with the shade inside the crown (.5 = as painted), COLOR.a how open to the sky it is.
#include "res://shaders/hd/flora.gdshaderinc"

uniform sampler2D leaf_a : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D leaf_n : filter_linear_mipmap_anisotropic, repeat_disable;      // normal xy, snow on it, depth in the twig
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;
uniform float snow = 0.0;
uniform float hole_on = 1.0;
uniform float wide = 2.9;          // around the hole for the player the crowns get sparse: how many times its radius
uniform float front = 0.70;        // how many of the twigs of tall trees go between the camera and the ground before the player
uniform float sharp = -0.25;       // mipmap: a little finer than it should be, or the needles run together
uniform float edge = 0.5;          // where the outline is cut: coverage is the same in all mipmaps there (see gen_foliage.py)
uniform float glow = 0.5;          // sunlight that comes through from behind
uniform vec4 sick[4];              // radiation zones: x, z, radius
uniform int sick_n = 0;

varying vec3 wpos;
varying vec3 root;
varying vec3 wn;
varying flat float num;            // of the twig, 0..1
varying flat float shell;          // > 0: a layer of the snow on it, which shows where that is thicker than this

void vertex() {
	num = CUSTOM0.x;
	shell = CUSTOM0.y;
	root = MODEL_MATRIX[3].xyz;
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	w += sway(w, root);
	wpos = w;
	wn = normalize(mat3(MODEL_MATRIX) * NORMAL);
	VERTEX = (inverse(MODEL_MATRIX) * vec4(w, 1.0)).xyz;
}

void fragment() {
	float cut = edge;
	if (hole_on > 0.5) {
		// nothing is cut off there: twig after twig grows thin and is gone
		// (from the tips of the limbs inward: what is left still hangs on something)
		float keep = mix(num, smoothstep(2.4, 0.3, length(wpos.xz - root.xz)), wpos.y - root.y > 1.4 ? 0.5 : 0.0);
		float hk = hole_at(SCREEN_UV, VIEWPORT_SIZE, -VERTEX.z, gp_hole.w);
		float sk = hole_at(SCREEN_UV, VIEWPORT_SIZE, -VERTEX.z, gp_hole.w * wide);
		cut += smoothstep(keep * 0.75, keep * 0.75 + 0.25, sk) * 0.6 + hk * 0.9;
		if (gp_hole.w > 0.0) {
			// crowns in the lower part of the picture stand in front of the ground there and of whoever is on it
			vec2 d = (SCREEN_UV - gp_hole.xy) * vec2(VIEWPORT_SIZE.x / VIEWPORT_SIZE.y, 1.0);
			float lk = smoothstep(-0.25, 0.25, d.y) * smoothstep(1.3, 0.6, abs(d.x)) * smoothstep(1.4, 2.6, wpos.y - root.y) * front;
			float m = keep * 0.75;
			cut += smoothstep(m, m + 0.25, lk) * 0.6;
		}
		if (cut > 1.1) discard;
	}
	vec3 tint = s2l(COLOR.rgb) / 0.2140;
	vec3 nv = normalize(FRONT_FACING ? NORMAL : -NORMAL);      // the bent normal of the crown, whichever side is seen
	if (shell > 0.0) {
		vec2 px = 3.0 / vec2(textureSize(leaf_n, 0));
		float h = texture(leaf_n, UV).b;
		vec2 gr = h - vec2(texture(leaf_n, UV + vec2(px.x, 0.0)).b, texture(leaf_n, UV - vec2(0.0, px.y)).b);
		float more = texture(noise_tex, wpos.xz * 0.21 + wpos.y * 0.13).r - 0.5;      // here more, there less
		ALBEDO = vec3(0.50, 0.555, 0.63) * tint * (0.62 + 0.38 * h);
		ALPHA = h;
		ALPHA_SCISSOR_THRESHOLD = max(shell - more * 0.5, 0.1) + (cut - edge) * 1.8 - 0.06;      // falls off before the twig goes
		ALPHA_ANTIALIASING_EDGE = 0.06;
		ALPHA_TEXTURE_COORDINATE = vec2(0.0);
		NORMAL = bump(nv, VERTEX, UV, gr * 3.2, 1.0);
		ROUGHNESS = 0.78;
		SPECULAR = 0.3;
		BACKLIGHT = vec3(0.05, 0.06, 0.07);
	} else {
		vec4 t = texture(leaf_a, UV, sharp);
		vec4 nr = texture(leaf_n, UV, sharp);
		vec3 c = t.rgb * tint;
		float tv = hash12(floor(root.xz * 3.0));
		c *= mix(vec3(0.86, 0.94, 0.95), vec3(1.12, 1.05, 0.92), tv);
		for (int i = 0; i < sick_n; i++) {
			float k = smoothstep(1.05, 0.6, distance(root.xz, sick[i].xy) / max(sick[i].z, 0.01));
			c = mix(c, vec3(0.62, 0.5, 0.12) * (dot(c, vec3(0.6, 0.9, 0.5)) + 0.01), k * 0.8);
		}
		float rough = 0.85;
		if (snow > 0.0) {
			// the clumps are layers of their own; beside them the needles stay dark, with a little rime where the sky gets to
			float n1 = texture(noise_tex, wpos.xz * 1.7 + wpos.y * 0.8).r;
			float k = smoothstep(0.45, 0.8, n1 * 0.5 + nr.a * 0.3 + COLOR.a * 0.2 + clamp(wn.y, 0.0, 1.0) * 0.12 - 0.08) * 0.22;
			k = max(k, smoothstep(0.3, 0.6, nr.b) * 0.8) * snow;
			float lum = clamp(dot(tint, vec3(0.3, 0.56, 0.14)), 0.0, 1.2);
			c = mix(c * 0.72, vec3(0.5, 0.555, 0.63) * (0.35 + 0.65 * lum) * (0.65 + 0.35 * nr.a), k);
		}
		c *= mix(1.0, 0.8, gp_env.x);
		rough = mix(rough, 0.45, gp_env.x);
		ALBEDO = c;
		ALPHA = t.a;
		ALPHA_SCISSOR_THRESHOLD = cut - 0.3;
		ALPHA_ANTIALIASING_EDGE = 0.3;
		ALPHA_TEXTURE_COORDINATE = vec2(0.0);      // (no widening by mipmap: the twigs keep their coverage by themselves)
		NORMAL = bump(nv, VERTEX, UV, nr.rg * 2.0 - 1.0, 0.8);
		BACKLIGHT = c * glow * COLOR.a;
		ROUGHNESS = rough;
		SPECULAR = 0.2;
	}
}
