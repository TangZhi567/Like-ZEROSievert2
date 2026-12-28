shader_type spatial;
render_mode diffuse_toon, specular_disabled;
#include "res://shaders/fade_inc.gdshaderinc"
#include "res://shaders/cut_inc.gdshaderinc"
// Wall cells (MultiMesh boxes). Sides use the atlas "front" tiles, tops the "top" tiles.

uniform sampler2D atlas : source_color, filter_nearest;
uniform sampler2D noise_tex : repeat_enable, filter_linear;
uniform float row = 0.0;
uniform float wall_h = 2.4;
uniform float low_h = 0.0;             // two-tone paint: up to here the wall has the colour low_tint
uniform vec3 low_tint : source_color = vec3(1.0);
uniform float snow = 0.0;              // snow on the top edge (town)
uniform sampler2D terrain : filter_nearest;
uniform vec2 map_m = vec2(0.0);        // map size in m (0: off): sides that face a room get the indoor paint (row 7)

varying vec3 wpos;
varying vec3 wn;

void vertex() {
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float lim = cut_top(MODEL_MATRIX[3].xz, wall_h);
	if (w.y > lim) {
		VERTEX.y += (lim - w.y) / MODEL_MATRIX[1].y;
		w.y = lim;
	}
	wpos = w;
	wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	if (faded(SCREEN_UV, VIEWPORT_SIZE, -VERTEX.z, FRAGCOORD.xy)) discard;
	vec2 tx;
	float rw = row;
	float lh = low_h;
	vec3 lt = low_tint;
	if (map_m.x > 0.0 && wn.y < 0.5) {
		int b = int(texture(terrain, (wpos.xz + wn.xz * 0.3) / map_m).r * 255.0 + 0.5);
		if (b % 32 >= 4) {
			rw = 7.0;
			lh = 1.15;
			lt = vec3(0.233, 0.42, 0.274);
		}
	}
	if (wn.y > 0.5) {
		tx = vec2(mod(floor(wpos.x * 16.0), 64.0), row * 16.0 + mod(floor(wpos.z * 16.0), 16.0));
	} else {
		float along = abs(wn.x) > 0.5 ? wpos.z : wpos.x;
		tx = vec2(64.0 + mod(floor(along * 16.0), 64.0), rw * 16.0 + mod(floor((wall_h - wpos.y) * 16.0), 12.0));
	}
	vec3 c = texelFetch(atlas, ivec2(tx), 0).rgb;
	if (wn.y < 0.5) {
		if (wpos.y < lh) {
			c *= lt;
			if (wpos.y > lh - 0.07) c *= 0.6;    // painted line where the two colours meet
		}
		c *= mix(0.72, 1.0, clamp(wpos.y / 1.2, 0.0, 1.0));
	} else if (snow > 0.0 && wpos.y > wall_h - 0.05) {
		vec2 q = floor(wpos.xz * 16.0);
		float k = texture(noise_tex, q / 260.0).r * 0.62 + texture(noise_tex, q / 74.0).r * 0.42;
		if (k > 0.43) c = mix(vec3(0.42, 0.49, 0.6), vec3(0.6, 0.65, 0.71), step(0.455, k));
	}
	ALBEDO = c;
	ROUGHNESS = 1.0;
}
