shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
// Rain streaks or snow flakes: quads that fall through a box around the middle of the picture. Where each one is comes
// out of its number and the time, so nothing is simulated. Nothing falls under a roof.
#include "res://shaders/hd/common.gdshaderinc"
uniform float snow = 0.0;
uniform float amount = 1.0;
uniform vec3 centre = vec3(0.0);
uniform vec3 box = vec3(40.0, 13.0, 40.0);
uniform vec3 light = vec3(1.0);
uniform sampler2D cover : filter_nearest, repeat_disable;      // a: under a roof
uniform vec2 map_m = vec2(180.0, 124.0);
varying float al;

void vertex() {
	float id = float(INSTANCE_ID);
	vec2 r = hash22(vec2(id, id * 0.37 + 5.0));
	float r3 = hash12(vec2(id * 1.7, 3.0));
	float r4 = hash12(vec2(id * 0.9, 41.0));
	vec3 v = snow > 0.5 ? vec3(0.9 + 0.5 * r4, -1.3 - 0.8 * r3, 0.35) : vec3(2.6, -17.0 - 4.0 * r4, -0.9);
	vec3 p = vec3(r.x, r3, r.y) * box + v * TIME;
	if (snow > 0.5) p.xz += 0.35 * vec2(sin(TIME * 1.1 + id), cos(TIME * 0.9 + id * 1.3));
	vec3 o = vec3(centre.x - box.x * 0.5, 0.0, centre.z - box.z * 0.5);
	p = o + mod(p - o, box);
	vec3 rt = INV_VIEW_MATRIX[0].xyz;
	vec3 up = INV_VIEW_MATRIX[1].xyz;
	vec3 w;
	if (snow > 0.5) {
		float s = 0.022 + 0.03 * r4;
		w = p + (rt * VERTEX.x + up * VERTEX.y) * s;
	} else {
		vec3 d = normalize(v);
		vec3 sd = normalize(cross(d, INV_VIEW_MATRIX[2].xyz));
		w = p + sd * VERTEX.x * 0.014 + d * VERTEX.y * (0.5 + 0.35 * r4);
	}
	float in_ = textureLod(cover, p.xz / map_m, 0.0).a;
	al = in_ > 0.5 && p.x > 0.0 && p.z > 0.0 && p.x < map_m.x && p.z < map_m.y ? 0.0 : 1.0;
	al *= step(r4, amount) * smoothstep(0.0, 0.3, amount);
	if (al <= 0.0) w = vec3(0.0, -50.0, 0.0);
	VERTEX = w;
	NORMAL = INV_VIEW_MATRIX[2].xyz;
}

void fragment() {
	vec2 c = UV * 2.0 - 1.0;
	if (snow > 0.5) {
		ALBEDO = vec3(0.9, 0.94, 1.0) * max(light, vec3(0.16));
		ALPHA = al * 0.9 * (1.0 - smoothstep(0.35, 1.0, length(c)));
	} else {
		ALBEDO = vec3(0.72, 0.8, 0.9) * max(light, vec3(0.14)) * 1.15;
		// thin quads: the uv runs past the edge at partly covered pixels
		ALPHA = al * 0.34 * clamp(1.0 - abs(c.x), 0.0, 1.0) * (1.0 - smoothstep(0.5, 1.0, abs(c.y)));
	}
}
