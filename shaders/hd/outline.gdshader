shader_type spatial;
render_mode cull_front, unshaded, shadows_disabled, depth_draw_opaque;
// Ink line around people, beasts and what they hold: the back faces, pushed outwards (next_pass of the prop shader).
#include "res://shaders/hd/common.gdshaderinc"
uniform float width = 0.014;
uniform vec4 ink : source_color = vec4(0.03, 0.028, 0.032, 1.0);
instance uniform vec4 body : instance_index(0) = vec4(1.0, 0.0, 0.0, 0.0);

void vertex() {
	VERTEX += NORMAL * width;
}

void fragment() {
	if (body.x < 0.99 && body.x <= ign(FRAGCOORD.xy + 7.0)) discard;
	ALBEDO = ink.rgb;
}
