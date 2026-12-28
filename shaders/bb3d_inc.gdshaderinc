// Body of bb3d.gdshader (scenery billboards) and actor3d.gdshader (characters, with FLOOR_KEEP).
// Camera-facing pixel sprite (Sprite3D override or MultiMesh instances), lit with an up-ish normal,
// dithered alpha (COLOR.a) and see-through fade near the player.
//
// Depth is that of an upright cut-out standing where the sprite's lowest pixels meet the ground, not of the flat
// camera-facing card: a flat card has one depth everywhere, so under the 35-degree camera a head sinks into the
// wall right behind it, and what the 2D art draws below the origin (boots, trunk foot, crate base) sinks into the
// ground. lean = tan(camera pitch): higher pixels come toward the camera like on a vertical board; stand_bias =
// metres toward the camera so the bottom edge clears the ground. Both move vertices along the view axis only,
// which moves nothing on screen with the orthographic camera, and the light is still taken at the flat card
// (LIGHT_VERTEX), so lighting and shadows are unchanged.
// Every billboard gets this (view3d._bb_mat), so characters, trees and props keep sorting against each other.
// FLOOR_KEEP (characters): pixels drawn below the boots - a gun pointed at the camera - would go on sinking into
// the ground; they are written nearer the camera instead (DEPTH), staying just above the ground. sil3d.gdshader
// repeats this so its own depth matches.
#include "res://shaders/fade_inc.gdshaderinc"

uniform sampler2D tex : source_color, filter_nearest;
uniform float up_bias = 0.75;
uniform bool use_fade = true;
uniform float emission = 0.0;
uniform float lean = 0.0;
uniform float stand_bias = 0.0;
varying float stand_shift;
#ifdef FLOOR_KEEP
uniform float floor_y = -100.0;    // local y (m) of the boots' bottom edge
varying float local_y;
#endif

void vertex() {
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	MODELVIEW_NORMAL_MATRIX = mat3(MODELVIEW_MATRIX);
	stand_shift = 0.0;
#ifdef FLOOR_KEEP
	local_y = VERTEX.y;
#endif
	if (PROJECTION_MATRIX[3][3] > 0.5) {    // orthographic passes only (not spot / omni shadow maps)
		stand_shift = lean * VERTEX.y + stand_bias;
		MODELVIEW_MATRIX[1].z += lean;      // view z += local y * lean
		MODELVIEW_MATRIX[3].z += stand_bias;
	}
}

void fragment() {
	vec4 c = texture(tex, UV) * COLOR;
	if (c.a < 0.5 || (c.a < 0.99 && bayer4(FRAGCOORD.xy) > c.a)) discard;
	if (use_fade && faded(SCREEN_UV, VIEWPORT_SIZE, -VERTEX.z, FRAGCOORD.xy)) discard;
	ALBEDO = c.rgb;
	EMISSION = c.rgb * emission;
	vec3 up_v = (VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz;
	NORMAL = normalize(mix(vec3(0.0, 0.0, 1.0), up_v, up_bias));
	ROUGHNESS = 1.0;
	LIGHT_VERTEX.z -= stand_shift;    // lit where the flat card was: no change in light, and no self-shadow from
	                                  // an actor's own shadow card (it stands at the logic spot, behind the board)
#ifdef FLOOR_KEEP
	vec3 v = VERTEX;
	if (lean > 0.0 && PROJECTION_MATRIX[3][3] > 0.5) {
		v.z += max(0.0, floor_y - local_y) * (1.0 / lean + lean);
	}
	vec4 cp = PROJECTION_MATRIX * vec4(v, 1.0);
	DEPTH = cp.z / cp.w;
#endif
}
