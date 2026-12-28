shader_type spatial;
render_mode unshaded, shadows_disabled, depth_draw_never, depth_test_disabled, blend_mix, cull_back;
// Silhouette of somebody behind a wall or a tree: drawn where something stands at least a little in front of him.
#include "res://shaders/hd/common.gdshaderinc"
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest;
uniform vec4 tint : source_color = vec4(0.5, 0.75, 1.0, 0.45);
uniform float gain = 1.0;       // takes the exposure of the picture out again
instance uniform vec4 body : instance_index(0) = vec4(1.0, 0.0, 0.0, 0.0);

void fragment() {
	float raw = texture(depth_tex, SCREEN_UV).r;
	vec4 v = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, raw, 1.0);
	float d = v.z / v.w;            // view z, negative
	float gap = d - VERTEX.z;       // how far in front of him the visible surface is
	float k = smoothstep(1.0, 1.25, gap);
	if (k <= 0.0) discard;
	float rim = 1.0 - clamp(dot(normalize(NORMAL), VIEW), 0.0, 1.0);
	// a thin body and a bright edge
	ALBEDO = tint.rgb * (0.65 + 0.7 * rim) * gain;
	ALPHA = clamp(tint.a * k * body.x * mix(0.3, 1.5, smoothstep(0.3, 0.8, rim)) * (1.0 - body.z), 0.0, 1.0);
}
