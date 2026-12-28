shader_type spatial;
render_mode blend_mix, depth_draw_never, depth_test_disabled, cull_disabled, diffuse_burley, specular_schlick_ggx;
// Flat marks on the ground (blood, soot, oil, needles, prints in mud): one quad each in a MultiMesh. They are laid over
// whatever shape the ground has there: for each pixel the spot of the ground that is seen is looked up in the picture of
// the mark. INSTANCE_CUSTOM: atlas cell, roughness, when it was made (s on the clock `now`, 0: it stays for good).
#include "res://shaders/hd/common.gdshaderinc"
uniform sampler2D decal_a : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest, repeat_disable;
uniform sampler2D land : filter_linear, repeat_disable, hint_default_black;        // Land3D: height, slopes
uniform vec2 map_m = vec2(180.0, 124.0);
uniform float land_rim = 16.0;
uniform float relief = 1.0;
uniform float sink = 0.04;           // how far below the land as it was it may lie (pressed snow)
uniform float life = 60.0;
uniform float now = 0.0;
varying flat vec4 cu;
varying flat vec2 mid;
varying flat vec4 ax;                // m -> share of the quad, to its right and up
varying flat float lod;

void vertex() {
	cu = INSTANCE_CUSTOM;
	vec2 x = MODEL_MATRIX[0].xz;
	vec2 y = MODEL_MATRIX[1].xz;
	float lx = max(length(x), 0.01), ly = max(length(y), 0.01);
	mid = MODEL_MATRIX[3].xz;
	ax = vec4(x / (lx * lx), y / (ly * ly));
	lod = log2(max(float(textureSize(decal_a, 0).y) * 0.25 / ly / (VIEWPORT_SIZE.y * 0.063), 1.0));
	// a little larger than the mark: the ground round its middle may lie higher or lower
	VERTEX.xy *= 1.0 + 0.36 / vec2(lx, ly);
	VERTEX.z += textureLod(land, (mid + land_rim) / (map_m + 2.0 * land_rim), 0.0).r * relief;
}

void fragment() {
	float raw = textureLod(depth_tex, SCREEN_UV, 0.0).r;
	vec4 v = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, raw, 1.0);
	vec3 w = (INV_VIEW_MATRIX * vec4(v.xyz / v.w, 1.0)).xyz;
	vec2 q = vec2(dot(w.xz - mid, ax.xy), dot(w.xz - mid, ax.zw));
	if (max(abs(q.x), abs(q.y)) > 0.496) discard;
	vec3 l = textureLod(land, (w.xz + land_rim) / (map_m + 2.0 * land_rim), 0.0).rgb * relief;
	if (w.y > l.r + 0.05 || w.y < l.r - sink - l.r * 0.6 * step(0.05, sink)) discard;         // somebody's boots, a crate
	float i = floor(cu.x + 0.5);
	vec4 t = textureLod(decal_a, (vec2(mod(i, 4.0), floor(i / 4.0)) + vec2(q.x + 0.5, 0.5 - q.y)) * 0.25, lod);
	ALBEDO = t.rgb * s2l(COLOR.rgb);
	float k = cu.z > 0.0 ? clamp((life - (now - cu.z)) / 20.0, 0.0, 1.0) : 1.0;
	ALPHA = t.a * COLOR.a * k;
	ROUGHNESS = cu.y;
	SPECULAR = 0.16;             // more of the sky in them and dark stains turn grey
	NORMAL = normalize((VIEW_MATRIX * vec4(normalize(vec3(-l.y, 1.0, -l.z)), 0.0)).xyz);
}
