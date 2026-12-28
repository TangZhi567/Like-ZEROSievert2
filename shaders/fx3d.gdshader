shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
// Particles / tracers / flashes built every frame in an ImmediateMesh. boost lifts colours into HDR for glow.
uniform float boost = 1.0;

vec3 s2l(vec3 c) { return mix(c / 12.92, pow((c + 0.055) / 1.055, vec3(2.4)), step(0.04045, c)); }
vec3 l2s(vec3 c) { c = max(c, vec3(0.0)); return mix(c * 12.92, 1.055 * pow(c, vec3(1.0 / 2.4)) - 0.055, step(0.0031308, c)); }

void fragment() {
	ALBEDO = s2l(COLOR.rgb) * boost;
	ALPHA = COLOR.a;
}
