shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, depth_test_disabled, cull_disabled, shadows_disabled, fog_disabled;
// Full-screen quad blended over the picture: fog weather, blood at the rims when hurt, radiation grain, flashes.
#include "res://shaders/hd/common.gdshaderinc"
#include "res://shaders/hd/mist.gdshaderinc"
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest, repeat_disable;
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;
uniform vec2 eye = vec2(0.0);       // m
uniform float mist = 0.0;           // fog weather
uniform float mist_r = 14.0;
uniform float mist_lean = 0.5;      // 0: as thick as it is where a thing stands, 1: as on the ground behind it. Tree tops
                                    // close to the camera would be whiter than the ground they hide with 0
uniform vec3 mist_col = vec3(0.36, 0.39, 0.42);
uniform float lie = 0.0;            // mist on the ground where there are no fog volumes (lowest quality): density
uniform vec3 lie_col = vec3(0.3);
uniform vec4 flash = vec4(0.0);
uniform float flash_rim = 0.0;      // 1: only toward the rims (being hit), 0: the whole picture (lightning)
uniform float hurt = 0.0;
uniform float rad_fx = 0.0;

void vertex() { POSITION = vec4(VERTEX.xy * 2.0, 0.0, 1.0); }

// Where the look from the camera to w passes the height h. Wisps of fog hang there in front of whatever is behind them;
// taken at w itself they would be drawn out into long streaks on every wall.
vec2 over(vec3 eye3, vec3 w, float h) {
	return eye3.xz + (w.xz - eye3.xz) * ((eye3.y - h) / max(eye3.y - w.y, 0.1));
}

void fragment() {
	vec2 uv = SCREEN_UV;
	vec4 o = vec4(0.0);          // premultiplied
	if (mist > 0.0) {
		vec4 v = INV_PROJECTION_MATRIX * vec4(uv * 2.0 - 1.0, texture(depth_tex, uv).r, 1.0);
		vec3 w = (INV_VIEW_MATRIX * vec4(v.xyz / v.w, 1.0)).xyz;
		vec3 e3 = INV_VIEW_MATRIX[3].xyz;
		float d = mix(distance(w.xz, eye), distance(over(e3, w, 0.0), eye), mist_lean);
		float n = textureLod(noise_tex, (over(e3, w, 0.4) - TIME * vec2(0.5, 0.2)) / 23.0, 2.5).r * 0.55
				+ textureLod(noise_tex, (over(e3, w, 2.2) - TIME * vec2(0.8, 0.15)) / 43.0 + 0.37, 1.5).r * 0.45;
		float k = mist * clamp(smoothstep(mist_r * 0.18, mist_r * 1.15, d) * 0.9 + (n - 0.5) * 0.5, 0.0, 0.94);
		o = vec4(mist_col * k, k);
	}
	if (lie > 0.0) {
		vec4 v = INV_PROJECTION_MATRIX * vec4(uv * 2.0 - 1.0, texture(depth_tex, uv).r, 1.0);
		vec3 w = (INV_VIEW_MATRIX * vec4(v.xyz / v.w, 1.0)).xyz;
		float h = max(w.y, 0.0);
		float near = 1.0 - 0.65 * smoothstep(9.0, 2.0, distance(w.xz, eye));
		float k = 1.0 - exp(-lie * 1.9 * mist_at(noise_tex, over(INV_VIEW_MATRIX[3].xyz, w, h + 0.5), h + 0.5, TIME, 4.0, 0.8) * near);
		o = mix(o, vec4(lie_col, 1.0), k);
	}
	vec2 c = (uv - 0.5) * vec2(1.0, 0.92);
	float l = length(c);
	if (rad_fx > 0.0) {
		float e = clamp(l * 1.7 - 0.3, 0.0, 1.0);
		float h = hash12(floor(FRAGCOORD.xy / 2.0) + floor(TIME * 15.0) * 17.0);
		float k = rad_fx * e * 0.22;
		if (h > 1.0 - rad_fx * (0.004 + e * 0.05)) k = 0.7;
		o = mix(o, vec4(vec3(0.5, 0.75, 0.15), 1.0), k);
	}
	if (hurt > 0.0) {
		float he = smoothstep(0.22, 0.7, l + (texture(noise_tex, uv * vec2(1.6, 0.9)).r - 0.5) * 0.16);
		o = mix(o, vec4(0.09, 0.002, 0.002, 1.0), he * hurt * 0.85);
	}
	o = mix(o, vec4(flash.rgb, 1.0), flash.a * mix(1.0, smoothstep(0.16, 0.66, l), flash_rim));
	ALBEDO = o.rgb / max(o.a, 0.001);
	ALPHA = o.a;
}
