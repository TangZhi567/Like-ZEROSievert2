shader_type spatial;
render_mode diffuse_toon, specular_disabled, cull_disabled;
// Flat ground decal instances (PlaneMesh in a MultiMesh). Untextured when use_tex == false (px decals).

uniform sampler2D tex : source_color, filter_nearest;
uniform bool use_tex = true;

vec3 s2l(vec3 c) { return mix(c / 12.92, pow((c + 0.055) / 1.055, vec3(2.4)), step(0.04045, c)); }
vec3 l2s(vec3 c) { c = max(c, vec3(0.0)); return mix(c * 12.92, 1.055 * pow(c, vec3(1.0 / 2.4)) - 0.055, step(0.0031308, c)); }

void fragment() {
	vec4 c = use_tex ? texture(tex, UV) * COLOR : vec4(s2l(COLOR.rgb), COLOR.a);
	if (c.a < 0.5) discard;
	ALBEDO = c.rgb;
	ROUGHNESS = 1.0;
}
