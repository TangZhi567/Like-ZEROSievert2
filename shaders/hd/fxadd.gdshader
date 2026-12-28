shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
// The glowing half of the effects (see fx.gdshader): added to the picture. INSTANCE_CUSTOM: cell, energy.
#include "res://shaders/hd/common.gdshaderinc"
uniform sampler2D fx_a : source_color, filter_linear_mipmap, repeat_disable;
varying flat float e;

void vertex() {
	float i = floor(INSTANCE_CUSTOM.x + 0.5);
	e = INSTANCE_CUSTOM.y;
	UV = (vec2(mod(i, 4.0), floor(i / 4.0)) + clamp(UV, 0.01, 0.99)) * 0.25;
}

void fragment() {
	vec4 t = texture(fx_a, UV);
	ALBEDO = t.rgb * s2l(COLOR.rgb) * e;
	ALPHA = t.a * COLOR.a;
}
