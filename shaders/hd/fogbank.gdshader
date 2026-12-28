shader_type fog;
// Mist that lies on the ground and drifts: fills one large FogVolume that goes along with the camera. Fixed to the world.
// Round the player it is thinner: he has to see whom he fights.
#include "res://shaders/hd/mist.gdshaderinc"
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;
uniform float density = 0.06;
uniform float top = 4.0;            // m: above this hardly any
uniform float patches = 0.75;       // 0 even, 1 in banks with clear air between them
uniform vec3 tone : source_color = vec3(0.8, 0.85, 0.9);
uniform vec2 eye = vec2(0.0);       // m
uniform float clear_r = 9.0;        // m
uniform float clear_k = 0.65;
uniform sampler2D cover_tex : filter_linear, repeat_disable, hint_default_black;      // Scenery3D.cover_tex: a = under a roof
uniform vec2 map_size = vec2(0.0);  // m

void fog() {
	vec2 p = WORLD_POSITION.xz;
	float h = max(WORLD_POSITION.y, 0.0);
	float near = 1.0 - clear_k * smoothstep(clear_r, clear_r * 0.25, distance(p, eye));
	float room = map_size.x > 0.0 ? textureLod(cover_tex, p / map_size, 0.0).a : 0.0;      // indoors only dust in the air
	DENSITY = density * mist_at(noise_tex, p, h, TIME, top, patches) * near * (1.0 - 0.72 * room);
	ALBEDO = tone;
}
