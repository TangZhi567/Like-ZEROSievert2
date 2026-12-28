shader_type spatial;
render_mode cull_back, diffuse_burley, specular_schlick_ggx;
// Paper pasted on walls, fences and poles (scripts/view3d/paper3d.gd). The atlas holds whole posters; every copy is torn,
// bleached and wetted here in its own way. COLOR: tint, a: how old (0 fresh, 1 bleached);
// UV2.x: number of the copy + how torn (the fraction), UV2.y: the wall cell it goes down with; CUSTOM0.x: flaps in the wind
#include "res://shaders/hd/common.gdshaderinc"

uniform sampler2D posters : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;
uniform sampler2D cut_tex : filter_nearest, repeat_disable, hint_default_black;
instance uniform vec4 body : instance_index(0) = vec4(1.0, 0.0, 0.0, 0.0);

varying flat vec2 nr;
varying flat float lim;
varying float y_;

void vertex() {
	nr = UV2;
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	if (CUSTOM0.x > 0.0) VERTEX += NORMAL * CUSTOM0.x * 0.1 * (0.5 + 0.5 * sin(gp_time * 8.3 + w.x * 3.1 + w.z * 2.3)) * length(wind_at(w.xz)) * gp_env.w;
	lim = 1e6;
	int part = int(0.5 - UV2.y) - 2;
	if (part >= 0) {
		ivec2 sz = textureSize(cut_tex, 0);
		float k = texelFetch(cut_tex, clamp(ivec2(part % sz.x, part / sz.x), ivec2(0), sz - 1), 0).r;
		if (k > 0.0) lim = mix(2.6, CUT_H, k);
	}
	y_ = w.y;
}

void fragment() {
	if (y_ > lim) discard;
	if (hole_at(SCREEN_UV, VIEWPORT_SIZE, -VERTEX.z, gp_env.z) > ign(FRAGCOORD.xy)) discard;
	if (body.x < 0.99 && body.x <= ign(FRAGCOORD.xy + 7.0)) discard;
	bool small = UV.y > 0.9375;
	vec2 l = fract(UV * (small ? vec2(16.0) : vec2(8.0, 5.3333333)));
	vec2 sz = small ? vec2(0.34) : vec2(0.72, 1.08);
	float id = floor(nr.x);
	float tear = nr.x - id;
	float n = texture(noise_tex, l * sz * 0.55 + id * 0.371).r - 0.5;
	float n2 = texture(noise_tex, l * sz * 2.6 + id * 0.173).r - 0.5;
	vec2 m = min(l, 1.0 - l) * sz;
	float e = min(m.x, m.y) + n * 0.5 * tear + n2 * 0.07 - 0.012 - 0.05 * tear;
	float an = hash12(vec2(id, 3.0)) * 6.2831853;
	e = min(e, (0.66 - tear * 0.62 - dot(l - 0.5, vec2(cos(an), sin(an)))) * 0.6 + n * 0.5 + n2 * 0.1);      // a piece is gone
	vec4 t = texture(posters, UV);
	if (t.a < 0.5) discard;
	float rest = 0.0;
	if (e < 0.0) {            // under it the paste holds on to the lowest layer of the paper
		if (tear < 0.12 || e < -0.16 || n2 + n * 0.5 < 0.03) discard;
		rest = 1.0;
	}
	vec3 c = t.rgb;
	float lum = dot(c, vec3(0.3, 0.6, 0.1));
	float age = COLOR.a;
	c = mix(c, mix(vec3(lum), vec3(0.46, 0.45, 0.40), 0.45), age * 0.72);
	vec3 paper = vec3(0.50, 0.47, 0.40);
	c = mix(c, paper, smoothstep(0.02, 0.008, e) * 0.85);
	c = mix(c, paper * (0.62 + n2), rest);
	c *= s2l(COLOR.rgb) / 0.2140;
	float damp = smoothstep(0.02, 0.1, n + 0.1 * n2) * 0.25;
	c *= 1.0 - damp;
	float wet = gp_env.x * 0.8;
	ALBEDO = c * mix(0.92, 0.6, wet);
	ROUGHNESS = mix(0.82, 0.4, wet);
	SPECULAR = 0.3;
}
