shader_type spatial;
render_mode unshaded, depth_draw_never, depth_test_disabled, cull_disabled, shadows_disabled;
// Full-screen pass: depth outlines, crease highlights, line-of-sight fog (same rays as the 2D version,
// evaluated on the reconstructed world position), vignette, damage flash, dithered quantisation.

uniform sampler2D screen_tex : hint_screen_texture, filter_nearest;
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest;
uniform sampler2D normal_tex : hint_normal_roughness_texture, filter_nearest;
uniform sampler2D rays : filter_linear, repeat_enable;
uniform vec2 eye = vec2(0.0);       // logic px
uniform float aim = 0.0;
uniform float cone_half = 0.85;
uniform float cone_range = 330.0;
uniform float near_r = 56.0;
uniform float max_dist = 430.0;
uniform float fog_enabled = 1.0;
uniform float fog_amount = 0.62;
uniform vec4 flash = vec4(0.0);
uniform float fog_white = 0.0;       // fog weather: unseen areas fade to pale grey, distance haze
uniform float hurt = 0.0;            // low health: washed-out colour, dark red pulse at the edges
uniform float rad_fx = 0.0;          // 0..1 radiation dose: green grain at the screen edges
uniform float depth_th = 0.25;
uniform float outline_k = 0.5;
uniform float crease_k = 0.2;

float bayer4(vec2 p) {
	ivec2 q = ivec2(mod(p, 4.0));
	int i = q.x + q.y * 4;
	int m[16] = int[](0, 8, 2, 10, 12, 4, 14, 6, 3, 11, 1, 9, 15, 7, 13, 5);
	return (float(m[i]) + 0.5) / 16.0;
}

vec3 view_pos(vec2 uv, mat4 inv_proj) {
	float raw = texture(depth_tex, uv).r;
	vec4 v = inv_proj * vec4(uv * 2.0 - 1.0, raw, 1.0);
	return v.xyz / v.w;
}

vec3 s2l(vec3 c) { return mix(c / 12.92, pow((c + 0.055) / 1.055, vec3(2.4)), step(0.04045, c)); }
vec3 l2s(vec3 c) { c = max(c, vec3(0.0)); return mix(c * 12.92, 1.055 * pow(c, vec3(1.0 / 2.4)) - 0.055, step(0.0031308, c)); }

void vertex() {
	POSITION = vec4(VERTEX.xy * 2.0, 0.0, 1.0);
}

void fragment() {
	vec2 px = 1.0 / VIEWPORT_SIZE;
	vec2 uv = SCREEN_UV;
	vec3 col = l2s(texture(screen_tex, uv).rgb);
	vec3 vp = view_pos(uv, INV_PROJECTION_MATRIX);
	float d = -vp.z;
	vec3 n = texture(normal_tex, uv).xyz * 2.0 - 1.0;
	float dd = 0.0;
	float nd = 0.0;
	vec2 offs[4] = vec2[](vec2(px.x, 0.0), vec2(-px.x, 0.0), vec2(0.0, px.y), vec2(0.0, -px.y));
	for (int i = 0; i < 4; i++) {
		float d2 = -view_pos(uv + offs[i], INV_PROJECTION_MATRIX).z;
		dd = max(dd, d2 - d);
		vec3 n2 = texture(normal_tex, uv + offs[i]).xyz * 2.0 - 1.0;
		if (d2 - d > -0.05) nd = max(nd, 1.0 - dot(n, n2));
	}
	if (dd > depth_th) {
		col *= (1.0 - outline_k);
	} else if (nd > 0.35) {
		col += vec3(crease_k) * col * 1.2;
	}
	vec2 cell = floor(FRAGCOORD.xy);
	float bd = bayer4(cell);
	// line-of-sight fog
	float vis = 1.0;
	if (fog_enabled > 0.5) {
		vec3 w = (INV_VIEW_MATRIX * vec4(vp, 1.0)).xyz;
		vec2 lp = w.xz * 16.0;
		vec2 dv = lp - eye;
		float dist = length(dv);
		float ang = atan(dv.y, dv.x);
		float rd = texture(rays, vec2(fract(ang / 6.2831853), 0.5)).r * max_dist;
		float occl = clamp((rd + 10.0 - dist) / 6.0, 0.0, 1.0);
		float da = abs(mod(ang - aim + 3.14159265, 6.2831853) - 3.14159265);
		float cone = clamp((cone_half - da) / 0.14, 0.0, 1.0) * clamp((cone_range - dist) / 40.0, 0.0, 1.0);
		float near = clamp((near_r - dist) / 14.0, 0.0, 1.0);
		vis = max(cone, near) * occl;
		if (d > 500.0) vis = 0.0;
		vis = clamp(floor(vis * 2.0 + (bd - 0.5) * 0.9 + 0.5) / 2.0, 0.0, 1.0);
		float lum = dot(col, vec3(0.333));
		vec3 fogged = lum * 0.42 * vec3(0.78, 0.9, 1.25) + vec3(8.0, 11.0, 18.0) / 255.0;
		vec3 pale = lum * 0.25 * vec3(0.95, 1.0, 1.05) + vec3(0.4, 0.43, 0.46);
		fogged = mix(fogged, pale, fog_white);
		col = mix(col, fogged, (1.0 - vis) * fog_amount);
		col = mix(col, pale, fog_white * 0.4 * clamp(dist / max(cone_range, 1.0), 0.0, 1.0) * vis);
	}
	vec2 c = uv - 0.5;
	col *= clamp(1.12 - length(c * vec2(1.0, 0.9)) * 0.75, 0.6, 1.0);
	if (rad_fx > 0.0) {
		float edge = clamp(length(c * vec2(1.0, 0.9)) * 1.7 - 0.3, 0.0, 1.0);
		vec2 px = floor(FRAGCOORD.xy);
		float h = fract(sin(dot(px + floor(TIME * 15.0) * 17.0, vec2(12.9898, 78.233))) * 43758.5453);
		col = mix(col, col * vec3(0.92, 1.06, 0.7), rad_fx * edge * 0.7);
		if (h > 1.0 - rad_fx * (0.006 + edge * 0.07)) col = mix(col, vec3(0.78, 0.96, 0.42), 0.75);
	}
	if (hurt > 0.0) {
		float g = dot(col, vec3(0.3, 0.55, 0.15));
		col = mix(col, vec3(g), hurt * 0.5);
		float he = clamp(length(c * vec2(1.0, 0.9)) * 1.9 - 0.38, 0.0, 1.0);
		col = mix(col, vec3(0.32, 0.02, 0.02), he * hurt * 0.65);
	}
	col = mix(col, flash.rgb, flash.a);
	float st = 6.0 / 255.0;
	col = floor(col / st + bd * 0.9) * st;
	ALBEDO = s2l(col);
}
