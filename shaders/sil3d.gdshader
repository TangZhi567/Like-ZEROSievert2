shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, depth_test_disabled, cull_disabled, shadows_disabled, fog_disabled;
// Silhouette of a character where a wall, a building or a big prop hides it: a tinted fill plus a 1 px outline,
// drawn after the post pass (render_priority above it), on top of everything, but only on the parts of the
// figure that something solid stands in front of.
// Same billboard and upright depth as bb3d.gdshader (lean / stand_bias), so where the figure itself is visible
// its depth equals the depth buffer and nothing is drawn. Sprites in front (trees, bushes, other people) do not
// count: every billboard writes the same normal (bb3d: view z mixed up_bias toward up), and that is skipped.
// The see-through hole (fade_inc) removes walls around the player first, so his silhouette only fills what is
// left of them (the dithered rim, the moment the hole opens).

uniform sampler2D tex : source_color, filter_nearest;
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest;
uniform sampler2D normal_tex : hint_normal_roughness_texture, filter_nearest;
uniform vec4 col : source_color = vec4(0.55, 0.85, 1.0, 1.0);
uniform float fill = 0.35;        // opacity inside the figure
uniform float edge = 0.85;        // opacity of the outline just outside it
uniform float lean = 0.0;         // as bb3d.gdshader
uniform float stand_bias = 0.0;   // as bb3d.gdshader
uniform float up_bias = 0.75;     // as bb3d.gdshader: its billboard normal marks sprites in the normal buffer
uniform float floor_y = -100.0;   // as actor3d.gdshader (FLOOR_KEEP): below the boots, depth stays above the ground
varying float local_y;

void vertex() {
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	MODELVIEW_NORMAL_MATRIX = mat3(MODELVIEW_MATRIX);
	local_y = VERTEX.y;
	if (PROJECTION_MATRIX[3][3] > 0.5) {
		MODELVIEW_MATRIX[1].z += lean;
		MODELVIEW_MATRIX[3].z += stand_bias;
	}
}

vec3 view_pos(vec2 uv, mat4 inv_proj) {
	float raw = texture(depth_tex, uv).r;
	vec4 v = inv_proj * vec4(uv * 2.0 - 1.0, raw, 1.0);
	return v.xyz / v.w;
}

void fragment() {
	vec2 ts = 1.0 / vec2(textureSize(tex, 0));
	bool inside = texture(tex, UV).a >= 0.5;
	if (!inside) {
		float an = max(max(texture(tex, UV + vec2(ts.x, 0.0)).a, texture(tex, UV - vec2(ts.x, 0.0)).a),
				max(texture(tex, UV + vec2(0.0, ts.y)).a, texture(tex, UV - vec2(0.0, ts.y)).a));
		if (an < 0.5) {
			discard;
		}
	}
	// is what the screen shows here in front of the figure?
	float scene_z = -view_pos(SCREEN_UV, INV_PROJECTION_MATRIX).z;
	float own_z = -VERTEX.z - (lean > 0.0 ? max(0.0, floor_y - local_y) * (1.0 / lean + lean) : 0.0);
	if (scene_z > own_z - 0.12) {
		discard;
	}
	vec3 n = texture(normal_tex, SCREEN_UV).xyz * 2.0 - 1.0;
	vec3 up_v = (VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz;
	vec3 bb_n = normalize(mix(vec3(0.0, 0.0, 1.0), up_v, up_bias));
	if (dot(normalize(n), bb_n) > 0.995) {
		discard;    // a sprite in front: tree, bush, someone else
	}
	ALBEDO = col.rgb;
	ALPHA = (inside ? fill : edge) * COLOR.a;
}
