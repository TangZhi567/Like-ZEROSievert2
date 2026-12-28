shader_type canvas_item;
// Full-screen post: vision fog (ray table), dithered posterize, vignette.

uniform sampler2D screen_tex : hint_screen_texture, filter_nearest;
uniform sampler2D rays : filter_linear, repeat_enable; // R = visible distance / max_dist, indexed by angle/TAU
uniform vec2 eye = vec2(320.0, 180.0);  // player eye in screen px
uniform float aim = 0.0;
uniform float cone_half = 0.75;
uniform float cone_range = 300.0;
uniform float near_r = 46.0;
uniform float max_dist = 420.0;
uniform vec2 world_off = vec2(0.0); // camera top-left in world px (for stable dither)
uniform float fog_amount = 0.62;
uniform float enabled = 1.0;
uniform vec4 flash = vec4(0.0); // full-screen tint (damage)

float bayer4(vec2 p) {
	ivec2 q = ivec2(mod(p, 4.0));
	int i = q.x + q.y * 4;
	float m[16] = float[](0.0, 8.0, 2.0, 10.0, 12.0, 4.0, 14.0, 6.0, 3.0, 11.0, 1.0, 9.0, 15.0, 7.0, 13.0, 5.0);
	return m[i] / 16.0;
}

void fragment() {
	vec2 px = floor(FRAGCOORD.xy);
	vec3 c = texture(screen_tex, SCREEN_UV).rgb;
	vec2 wp = px + world_off;
	float d = bayer4(wp);
	float vis = 1.0;
	if (enabled > 0.5) {
		vec2 dv = px + 0.5 - eye;
		float dist = length(dv);
		float ang = atan(dv.y, dv.x);
		float rd = texture(rays, vec2(fract(ang / 6.2831853), 0.5)).r * max_dist;
		float occl = clamp((rd + 6.0 - dist) / 6.0, 0.0, 1.0);
		float da = abs(mod(ang - aim + 3.14159265, 6.2831853) - 3.14159265);
		float cone = clamp((cone_half - da) / 0.14, 0.0, 1.0) * clamp((cone_range - dist) / 40.0, 0.0, 1.0);
		float near = clamp((near_r - dist) / 14.0, 0.0, 1.0);
		vis = max(cone, near) * occl;
		vis = clamp(floor(vis * 2.0 + (d - 0.5) * 0.9 + 0.5) / 2.0, 0.0, 1.0);
	}
	float lum = dot(c, vec3(0.333));
	vec3 fogged = lum * 0.42 * vec3(0.78, 0.9, 1.25) + vec3(8.0, 11.0, 18.0) / 255.0;
	c = mix(c, fogged, (1.0 - vis) * fog_amount);
	// vignette
	vec2 uv = SCREEN_UV - 0.5;
	c *= clamp(1.12 - length(uv * vec2(1.0, 0.9)) * 0.75, 0.6, 1.0);
	c = mix(c, flash.rgb, flash.a);
	float st = 6.0 / 255.0;
	c = floor(c / st + d * 0.9) * st;
	COLOR = vec4(c, 1.0);
}
