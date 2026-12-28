shader_type spatial;
render_mode diffuse_toon, specular_disabled;
#include "res://shaders/fade_inc.gdshaderinc"
#include "res://shaders/cut_inc.gdshaderinc"
// Town models (Models3D): flat vertex colours. The alpha says what a surface is:
// 1 paint, ~.88 wire mesh, ~.72 glowing, ~.47 glowing while the town has power, ~.22 blinking.

uniform sampler2D noise_tex : repeat_enable, filter_linear;
uniform float snow = 0.0;       // outdoors: snow on everything that looks up
uniform float power = 1.0;
uniform float cut_on = 0.0;     // sinks together with the walls (window frames, doors)

varying vec3 wpos;
varying vec3 wn;

vec3 s2l(vec3 c) { return mix(c / 12.92, pow((c + 0.055) / 1.055, vec3(2.4)), step(0.04045, c)); }
float hash(vec2 p) { return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453); }

void vertex() {
	vec3 w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	if (cut_on > 0.5) {
		float lim = cut_top(MODEL_MATRIX[3].xz, 2.4);
		if (w.y > lim) {
			VERTEX.y += lim - w.y;
			w.y = lim;
		}
	}
	wpos = w;
	wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	if (faded(SCREEN_UV, VIEWPORT_SIZE, -VERTEX.z, FRAGCOORD.xy)) discard;
	float a = COLOR.a;
	vec3 c = s2l(COLOR.rgb);
	float em = 0.0;
	if (a < 0.33) {
		float ph = hash(floor(wpos.xz * 9.0) + floor(wpos.y * 9.0));
		em = step(0.45, fract(TIME * (0.45 + ph * 0.8) + ph));
		c *= mix(0.22, 1.0, em);
	} else if (a < 0.6) {
		em = power;
		c *= mix(0.3, 1.0, power);
	} else if (a < 0.8) {
		em = 1.0;
	} else if (a < 0.95) {
		vec2 q = floor(vec2(wpos.x + wpos.z, wpos.y) * 23.0);
		if (mod(q.x + q.y, 4.0) > 0.5 && mod(q.x - q.y, 4.0) > 0.5) discard;
	}
	if (em < 0.5 && snow > 0.0 && wn.y > 0.5 && wpos.y > 0.1) {
		vec2 q = floor(wpos.xz * 16.0);
		float k = texture(noise_tex, q / 210.0 + 0.37).r * 0.62 + texture(noise_tex, q / 74.0).r * 0.42;
		if (k > 0.47) c = mix(vec3(0.42, 0.49, 0.6), vec3(0.6, 0.65, 0.71), step(0.5, k));
	}
	ALBEDO = em > 0.5 ? c * 0.25 : c;
	EMISSION = em > 0.5 ? c * 1.7 : vec3(0.0);
	ROUGHNESS = 1.0;
}
