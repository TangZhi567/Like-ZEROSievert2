shader_type spatial;
render_mode cull_disabled, unshaded;
// What throws the shadow of a tree (Flora3D.mesh(..., SHADE)): far fewer cards than the tree that is seen, the same wind.
#include "res://shaders/hd/flora.gdshaderinc"
uniform sampler2D leaf_a : source_color, filter_linear_mipmap, repeat_disable;
uniform float back = 0.12;         // m away from the lamp: or a twig would throw stripes of shadow on itself

void vertex() {
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	w += sway(w, MODEL_MATRIX[3].xyz);
	w -= INV_VIEW_MATRIX[2].xyz * back;
	VERTEX = (inverse(MODEL_MATRIX) * vec4(w, 1.0)).xyz;
}

void fragment() {
	ALBEDO = vec3(0.0);
	ALPHA = texture(leaf_a, UV).a;
	ALPHA_SCISSOR_THRESHOLD = 0.45;
}
