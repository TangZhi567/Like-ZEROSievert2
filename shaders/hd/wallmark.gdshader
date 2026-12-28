shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_back, shadows_disabled, diffuse_burley, specular_schlick_ggx;
// What years leave on walls: paint, rust, soot, cracks, and plaster that fell off so that the bricks show
// (scripts/view3d/paper3d.gd; the atlas is drawn by tools/gen_posters.py). COLOR: the paint, a: how strong;
// UV2.x: 0 paint, else 1 + the layer of the material array that lies under the plaster; UV2.y: the wall cell it goes down with
#include "res://shaders/hd/common.gdshaderinc"

uniform sampler2D marks : filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2DArray mat_a : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2DArray mat_n : filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D cut_tex : filter_nearest, repeat_disable, hint_default_black;
instance uniform vec4 body : instance_index(0) = vec4(1.0, 0.0, 0.0, 0.0);

varying flat float lay;
varying flat float lim;
varying vec3 wp;
varying vec3 wn;

void vertex() {
	lay = UV2.x;
	wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = normalize(mat3(MODEL_MATRIX) * NORMAL);
	lim = 1e6;
	int part = int(0.5 - UV2.y) - 2;
	if (part >= 0) {
		ivec2 sz = textureSize(cut_tex, 0);
		float k = texelFetch(cut_tex, clamp(ivec2(part % sz.x, part / sz.x), ivec2(0), sz - 1), 0).r;
		if (k > 0.0) lim = mix(2.6, CUT_H, k);
	}
}

void fragment() {
	if (wp.y > lim) discard;
	vec4 t = texture(marks, UV);
	float a = t.a * COLOR.a * body.x;
	a *= 1.0 - hole_at(SCREEN_UV, VIEWPORT_SIZE, -VERTEX.z, gp_env.z);
	vec3 tint = s2l(COLOR.rgb);
	vec3 c = tint;
	float rough = 0.88;
	if (lay > 0.5) {
		vec2 uv = (abs(wn.y) > 0.5 ? wp.xz : vec2(abs(wn.x) > 0.5 ? wp.z : wp.x, 2.4 - wp.y)) * 0.25;
		vec4 al = texture(mat_a, vec3(uv, lay - 1.0));
		vec4 nr = texture(mat_n, vec3(uv, lay - 1.0));
		// first only the paint is gone (r up to 0.3) and the raw plaster shows, farther in the bricks: the plaster is two
		// fingers thick, its upper left edge throws a shade on them, the lower right one catches the light
		float under = smoothstep(0.2, 0.33, t.r);
		float lit = smoothstep(0.42, 0.6, t.g);
		c = al.rgb * tint / 0.2140 * mix(mix(0.22, 0.75, lit), 1.0, smoothstep(0.36, mix(0.95, 0.6, lit), t.r));
		vec3 raw = vec3(0.235, 0.215, 0.18) * (0.55 + 0.9 * t.b);
		raw = mix(raw, vec3(0.5, 0.47, 0.41), smoothstep(0.6, 0.85, t.g) * 0.7) * (1.0 - 0.45 * smoothstep(0.4, 0.15, t.g));
		c = mix(raw, c, under);
		NORMAL = bump(normalize(NORMAL), VERTEX, uv * 4.0, (nr.rg * 2.0 - 1.0) * under, 1.0);
		rough = mix(0.95, nr.b, under);
	}
	float wet = gp_env.x * 0.8;
	ALBEDO = c * mix(1.0, 0.7, wet);
	ROUGHNESS = mix(rough, rough * 0.5, wet);
	SPECULAR = 0.2;
	ALPHA = a;
}
