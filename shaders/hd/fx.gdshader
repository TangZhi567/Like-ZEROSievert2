shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;
// Smoke, dust, chips, leaves: quads of a MultiMesh that Fx3D turns to the camera. INSTANCE_CUSTOM: cell of the effect
// atlas, strength. COLOR: tint.
#include "res://shaders/hd/common.gdshaderinc"
uniform sampler2D fx_a : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest, repeat_disable;
uniform float soft = 0.0;       // m: fades where it cuts into things
uniform vec3 light = vec3(1.0); // smoke takes the light of the day
varying flat float puff;

void vertex() {
	float i = floor(INSTANCE_CUSTOM.x + 0.5);
	puff = i < 3.5 ? 1.0 : 0.0;
	UV = (vec2(mod(i, 4.0), floor(i / 4.0)) + clamp(UV, 0.01, 0.99)) * 0.25;
}

void fragment() {
	vec4 t = texture(fx_a, UV);
	float k = 1.0;
	if (soft > 0.0 && puff > 0.5) {
		vec4 v = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, texture(depth_tex, SCREEN_UV).r, 1.0);
		k = clamp((VERTEX.z - v.z / v.w) / soft, 0.0, 1.0);
	}
	ALBEDO = t.rgb * s2l(COLOR.rgb) * light;
	ALPHA = t.a * COLOR.a * k;
}
