shader_type spatial;
render_mode diffuse_toon, specular_disabled, cull_disabled;
// Boot prints in the rain (ImmediateMesh, flat on the ground): water standing in the print, a touch paler than
// the mud. Opaque on purpose: the fx pass is drawn over the post pass and rain fog swallows dark fx, while
// opaque prints get the same light, line-of-sight fog and quantisation as the ground (dark at night for free).
// COLOR.a fades them out as a dithered dissolve (no blending).

vec3 s2l(vec3 c) { return mix(c / 12.92, pow((c + 0.055) / 1.055, vec3(2.4)), step(0.04045, c)); }

float bayer4(vec2 p) {
	int x = int(mod(p.x, 4.0));
	int y = int(mod(p.y, 4.0));
	int m[16] = int[](0, 8, 2, 10, 12, 4, 14, 6, 3, 11, 1, 9, 15, 7, 13, 5);
	return (float(m[y * 4 + x]) + 0.5) / 16.0;
}

void fragment() {
	if (COLOR.a < bayer4(FRAGCOORD.xy)) {
		discard;
	}
	ALBEDO = s2l(COLOR.rgb);
	ROUGHNESS = 1.0;
}
