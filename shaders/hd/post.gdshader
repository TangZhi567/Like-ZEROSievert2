shader_type spatial;
render_mode unshaded, blend_mul, depth_draw_never, depth_test_disabled, cull_disabled, shadows_disabled, fog_disabled;
// Full-screen quad multiplied onto the picture: ink along the outlines of things, and the dark outside the player's
// field of view (same rays as the game logic uses). Multiplying leaves decals, smoke and water underneath alone.
// Effects that have to show through the dark (tracers, glints) are drawn after it.
#include "res://shaders/hd/common.gdshaderinc"
#include "res://shaders/hd/mist.gdshaderinc"

uniform sampler2D depth_tex : hint_depth_texture, filter_nearest, repeat_disable;
uniform sampler2D normal_tex : hint_normal_roughness_texture, filter_nearest, repeat_disable;
uniform sampler2D rays : filter_linear, repeat_enable;
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;
uniform vec2 eye = vec2(0.0);       // logic px
uniform float aim = 0.0;
uniform float cone_half = 0.85;
uniform float cone_range = 330.0;
uniform float near_r = 56.0;
uniform float max_dist = 430.0;
uniform float fog_enabled = 1.0;
uniform vec3 dark = vec3(0.24, 0.29, 0.4);
uniform float outline_k = 0.55;
uniform float crease_k = 0.16;
uniform float vig = 0.5;
uniform sampler2D roof_tex : filter_linear, repeat_disable, hint_default_black;     // cells under a roof (Houses3D)
uniform vec2 map_m = vec2(1.0);
uniform float cloud_k = 0.0;        // what the shade of passing clouds takes away
uniform float mist = 0.0;           // density of the mist: lines fade in it
uniform float mist_top = 4.0;

vec3 view_pos(vec2 uv, mat4 ip) {
	vec4 v = ip * vec4(uv * 2.0 - 1.0, texture(depth_tex, uv).r, 1.0);
	return v.xyz / v.w;
}

void vertex() { POSITION = vec4(VERTEX.xy * 2.0, 0.0, 1.0); }

void fragment() {
	vec2 uv = SCREEN_UV;
	vec2 px = 1.0 / VIEWPORT_SIZE;
	float sc = max(1.0, VIEWPORT_SIZE.y / 1080.0);
	vec3 vp = view_pos(uv, INV_PROJECTION_MATRIX);
	vec3 col = vec3(1.0);
	// ink lines: this pixel lies behind a neighbour's edge, or the surface bends sharply
	vec3 n = texture(normal_tex, uv).xyz * 2.0 - 1.0;
	float dd = 0.0;
	float nd = 0.0;
	vec2 o = px * sc;
	for (int i = 0; i < 4; i++) {
		vec2 d = vec2(i < 2 ? o.x : 0.0, i < 2 ? 0.0 : o.y) * (i % 2 == 0 ? 1.0 : -1.0);
		vec3 q = view_pos(uv + d, INV_PROJECTION_MATRIX);
		// distance of the neighbour from this pixel's plane keeps slanted floors clean
		float pl = dot(q - vp, n);
		dd = max(dd, smoothstep(0.1, 0.45, pl) * step(0.05, q.z - vp.z));
		vec3 m = texture(normal_tex, uv + d).xyz * 2.0 - 1.0;
		nd = max(nd, (1.0 - dot(n, m)) * step(abs(q.z - vp.z), 0.2));
	}
	vec3 wp = (INV_VIEW_MATRIX * vec4(vp, 1.0)).xyz;
	float ink = 1.0;
	if (mist > 0.0) {
		float hm = max(wp.y, 0.0);
		ink = exp(-mist * 5.5 * mist_at(noise_tex, wp.xz + vec2(hm * 0.4 + 0.5), hm + 0.6, TIME, mist_top, 0.75));
	}
	col *= 1.0 - outline_k * dd * ink;
	col *= 1.0 - crease_k * smoothstep(0.35, 0.9, nd) * (1.0 - dd) * ink;
	if (fog_enabled > 0.0) {
		vec3 w = wp;
		vec2 dv = w.xz * 16.0 - eye;
		float dist = length(dv);
		float ang = atan(dv.y, dv.x);
		// past a corner the sight fades over a few degrees, like the half shade of a lamp: no ruler line over the land
		float occl = 0.0;
		float jit = (texture(noise_tex, w.xz * 0.21).r - 0.5) * 0.004;
		for (int i = -5; i <= 5; i++) {
			float rd = texture(rays, vec2(fract(ang / 6.2831853 + float(i) * 0.0014 + jit), 0.5)).r * max_dist;
			occl += smoothstep(-6.0, 10.0, rd + 8.0 - dist);
		}
		occl = smoothstep(0.0, 1.0, occl / 11.0);
		occl = max(occl, smoothstep(2.42, 2.6, w.y) * texture(roof_tex, w.xz / map_m).r);      // a roof is seen over any wall
		float da = abs(mod(ang - aim + 3.14159265, 6.2831853) - 3.14159265);
		float cone = smoothstep(0.02, 0.2, cone_half - da) * smoothstep(0.0, 70.0, cone_range - dist);
		float near = smoothstep(0.0, 26.0, near_r - dist);
		float vis = max(cone, near) * occl;
		// the edge of sight is not a ruler line
		vis = clamp(vis + (texture(noise_tex, w.xz * 0.35 + w.y * vec2(0.23, -0.19)).r - 0.5) * 0.35 * vis * (1.0 - vis) * 4.0, 0.0, 1.0);
		col *= mix(dark, vec3(1.0), mix(1.0, vis, fog_enabled));
	}
	if (cloud_k > 0.0) {       // pools of sunlight on the land, slowly wandering
		vec2 cp = wp.xz + wp.y * vec2(0.9, 0.55) - TIME * vec2(0.6, 0.24);
		float cl = textureLod(noise_tex, cp / 57.0, 3.0).r * 0.62 + textureLod(noise_tex, cp / 23.0 + 0.31, 2.0).r * 0.38;
		col *= mix(vec3(1.0) - cloud_k * vec3(1.0, 0.94, 0.86), vec3(1.0), smoothstep(0.4, 0.58, cl));
	}
	vec2 c = (uv - 0.5) * vec2(1.0, 0.92);
	col *= 1.0 - vig * smoothstep(0.28, 0.86, length(c));
	ALBEDO = col;
}
