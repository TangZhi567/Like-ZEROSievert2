shader_type spatial;
render_mode cull_front, unshaded, shadows_disabled, depth_draw_opaque;
// Ink line round the player: the back faces, pushed outwards. TANGENT holds one normal per place (however many sheets
// meet there), COLOR.r how thick the line is on this piece. Closer up it gets thinner on him and thicker on the screen.
#include "res://shaders/hd/common.gdshaderinc"
uniform float width = 0.026;       // m, seen from as far as in the game (68 pixels a metre)
uniform vec4 ink : source_color = vec4(0.032, 0.028, 0.036, 1.0);
instance uniform vec4 body : instance_index(0) = vec4(1.0, 0.0, 0.0, 0.0);

void vertex() {
	float z = -(MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).z;
	float m = 2.0 * z / (abs(PROJECTION_MATRIX[1][1]) * 1080.0);      // a pixel there, in metres
	VERTEX += TANGENT * width * sqrt(min(m * 68.0, 1.0)) * COLOR.r;
}

void fragment() {
	if (body.x < 0.99 && body.x <= ign(FRAGCOORD.xy + 7.0)) discard;
	ALBEDO = ink.rgb;
}
