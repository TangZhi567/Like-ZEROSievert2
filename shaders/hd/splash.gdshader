shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
// Where rain drops hit the ground: small crowns that open and are gone, each time somewhere else.
#include "res://shaders/hd/common.gdshaderinc"
uniform float amount = 1.0;
uniform vec3 centre = vec3(0.0);
uniform vec2 box = vec2(32.0, 32.0);
uniform vec3 light = vec3(1.0);
uniform sampler2D cover : filter_nearest, repeat_disable;
uniform sampler2D terrain : filter_nearest, repeat_disable;    // id * 32 (ground.gdshader)
uniform vec2 map_m = vec2(180.0, 124.0);
varying float al;
varying float ag;

void vertex() {
	float id = float(INSTANCE_ID);
	float ph = hash12(vec2(id, 7.0));
	float tt = TIME * 3.4 + ph * 13.0;
	float cyc = floor(tt);
	ag = fract(tt);
	vec2 r = hash22(vec2(id * 0.77 + cyc * 3.1, id + cyc));
	vec2 o = centre.xz - box * 0.5;
	// the place stays where it is in the world while the picture moves
	vec2 p = o + mod(r * box - o, box);
	float s = 0.05 + 0.16 * ag;
	vec3 w;
	// rings need something hard or wet under them: on grass only the thrown up drops show
	bool soft = texelFetch(terrain, ivec2(clamp(p, vec2(0.0), map_m - 0.01) * 2.0), 0).r * 255.0 < 31.5;
	if (soft || INSTANCE_ID % 3 == 0) {
		vec3 rt = INV_VIEW_MATRIX[0].xyz;
		vec3 up = INV_VIEW_MATRIX[1].xyz;
		w = vec3(p.x, 0.03 + 0.16 * ag * (1.0 - ag) * 4.0 * 0.5, p.y) + (rt * VERTEX.x + up * VERTEX.y) * 0.035;
	} else {
		w = vec3(p.x + VERTEX.x * s * 2.0, 0.03, p.y + VERTEX.y * s * 2.0);
	}
	float in_ = textureLod(cover, p / map_m, 0.0).a;
	al = in_ > 0.5 ? 0.0 : amount * (1.0 - ag) * (soft ? 0.7 : 0.85);
	if (al <= 0.0) w = vec3(0.0, -50.0, 0.0);
	VERTEX = w;
	NORMAL = vec3(0.0, 1.0, 0.0);
}

void fragment() {
	float l = length(UV * 2.0 - 1.0);
	float ring = 1.0 - smoothstep(0.0, 0.18, abs(l - 0.75));
	ALBEDO = vec3(0.75, 0.82, 0.9) * max(light, vec3(0.14));
	ALPHA = al * 0.4 * ring;
}
