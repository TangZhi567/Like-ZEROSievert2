shader_type spatial;
render_mode unshaded, depth_draw_never, depth_test_disabled, cull_disabled, shadows_disabled;
// Full-screen pass for the isometric pixel look: depth outlines (dark), normal-crease highlights (light),
// mild dithered colour quantisation and vignette.

uniform sampler2D screen_tex : hint_screen_texture, filter_nearest;
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest;
uniform sampler2D normal_tex : hint_normal_roughness_texture, filter_nearest;
uniform float depth_th = 0.18;
uniform float outline_k = 0.55;
uniform float crease_k = 0.22;
uniform float levels = 28.0;
uniform float vignette = 0.35;

float lin_depth(vec2 uv, mat4 inv_proj) {
	float raw = texture(depth_tex, uv).r;
	vec4 v = inv_proj * vec4(uv * 2.0 - 1.0, raw, 1.0);
	return -v.z / v.w;
}

vec3 nrm(vec2 uv) {
	return texture(normal_tex, uv).xyz * 2.0 - 1.0;
}

float bayer4(vec2 p) {
	ivec2 q = ivec2(mod(p, 4.0));
	int i = q.x + q.y * 4;
	int m[16] = int[](0, 8, 2, 10, 12, 4, 14, 6, 3, 11, 1, 9, 15, 7, 13, 5);
	return (float(m[i]) + 0.5) / 16.0;
}

void vertex() {
	POSITION = vec4(VERTEX.xy * 2.0, 0.0, 1.0);
}

void fragment() {
	vec2 px = 1.0 / VIEWPORT_SIZE;
	vec2 uv = SCREEN_UV;
	vec3 col = texture(screen_tex, uv).rgb;
	float d = lin_depth(uv, INV_PROJECTION_MATRIX);
	vec3 n = nrm(uv);
	float dd = 0.0;
	float nd = 0.0;
	vec2 offs[4] = vec2[](vec2(px.x, 0.0), vec2(-px.x, 0.0), vec2(0.0, px.y), vec2(0.0, -px.y));
	for (int i = 0; i < 4; i++) {
		float d2 = lin_depth(uv + offs[i], INV_PROJECTION_MATRIX);
		dd = max(dd, d2 - d);          // neighbour further away -> we are a silhouette edge
		vec3 n2 = nrm(uv + offs[i]);
		if (d2 - d > -0.05) nd = max(nd, 1.0 - dot(n, n2));
	}
	if (dd > depth_th) {
		col *= (1.0 - outline_k);
	} else if (nd > 0.35) {
		col += vec3(crease_k) * col * 1.2;
	}
	// dithered quantisation
	vec2 cell = floor(FRAGCOORD.xy);
	col = floor(col * levels + bayer4(cell)) / levels;
	vec2 c = uv - 0.5;
	col *= 1.0 - vignette * dot(c, c) * 1.6;
	ALBEDO = col;
}
