shader_type spatial;
render_mode diffuse_toon, specular_disabled, cull_disabled;
// Billboard pixel sprite lit as if its normal pointed mostly up (so sun/fire light it like the ground
// it stands on, instead of the camera-facing quad being back-lit).

uniform sampler2D tex : source_color, filter_nearest;
uniform bool billboard = true;
uniform float up_bias = 0.75;

void vertex() {
	if (billboard) {
		MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
		MODELVIEW_NORMAL_MATRIX = mat3(MODELVIEW_MATRIX);
	}
}

void fragment() {
	vec4 c = texture(tex, UV) * COLOR;
	if (c.a < 0.5) {
		discard;
	}
	ALBEDO = c.rgb;
	vec3 up_v = (VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz;
	NORMAL = normalize(mix(vec3(0.0, 0.0, 1.0), up_v, up_bias));
	ROUGHNESS = 1.0;
}
