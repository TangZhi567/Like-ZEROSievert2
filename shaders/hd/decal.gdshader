shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, shadows_disabled, diffuse_burley, specular_schlick_ggx;
// Marks on walls (those on the ground: stain.gdshader): one quad each in a MultiMesh. INSTANCE_CUSTOM: atlas cell, roughness,
// when it was made (s on the clock `now`, 0: it stays for good).
#include "res://shaders/hd/common.gdshaderinc"
uniform sampler2D decal_a : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D cut_tex : filter_nearest, repeat_disable, hint_default_black;     // walls that are down (Walls3D)
uniform float life = 60.0;
uniform float now = 0.0;
varying flat vec4 cu;
varying flat float gone;

void vertex() {
	cu = INSTANCE_CUSTOM;
	float i = floor(cu.x + 0.5);
	UV = (vec2(mod(i, 4.0), floor(i / 4.0)) + clamp(UV, 0.004, 0.996)) * 0.25;
	// holes in a wall that went down go with it
	vec3 o = MODEL_MATRIX[3].xyz;
	vec2 q = o.xz - MODEL_MATRIX[2].xz / max(length(MODEL_MATRIX[2].xyz), 1e-4) * 0.25;
	ivec2 sz = textureSize(cut_tex, 0);
	float k = texelFetch(cut_tex, clamp(ivec2(floor(q)), ivec2(0), sz - 1), 0).r;
	if (abs(MODEL_MATRIX[2].y) > 0.5 && o.y > 2.0) {
		// Horizontal top decals (roof eave lips / wall tops) sit on or outside the wall cell edge;
		// look at the surrounding cell block so the hole goes down with a lowered wall instead of floating.
		vec2 qc = floor(o.xz);
		for (int dx = -1; dx <= 1; dx++) {
			for (int dz = -1; dz <= 1; dz++) {
				float kn = texelFetch(cut_tex, clamp(ivec2(qc + vec2(float(dx), float(dz))), ivec2(0), sz - 1), 0).r;
				k = max(k, kn);
			}
		}
	}
	gone = o.y > 0.3 && k > 0.0 && o.y > mix(2.6, CUT_H, k) ? 1.0 : 0.0;
}

void fragment() {
	vec4 t = texture(decal_a, UV);
	ALBEDO = t.rgb * s2l(COLOR.rgb);
	if (gone > 0.5) discard;
	float k = cu.z > 0.0 ? clamp((life - (now - cu.z)) / 20.0, 0.0, 1.0) : 1.0;
	ALPHA = t.a * COLOR.a * k;
	ROUGHNESS = cu.y;
	SPECULAR = 0.16;             // more of the sky in them and dark stains turn grey
}
