shader_type spatial;
render_mode cull_back;
// The player (scripts/view3d/hero3d.gd): one painted picture over the whole figure (tools/gen_hero.py), lit the way the
// game is drawn - a clear edge between light and shade, small sharp highlights. The ink line is the next pass.
#include "res://shaders/hd/common.gdshaderinc"

uniform sampler2D hero_a : source_color, filter_linear_mipmap_anisotropic, repeat_disable;      // colour, glow
uniform sampler2D hero_n : filter_linear_mipmap_anisotropic, repeat_disable;                    // slopes, roughness, occlusion
uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;
uniform float fill = 0.3;          // light of its own: readable in rain and shade
uniform float outdoors = 1.0;      // rain makes him wet
uniform vec3 rim = vec3(0.0);      // the light behind people (Daylight3D, by way of Mats.rim)
instance uniform vec4 glow_add : instance_index(1) = vec4(0.0);
instance uniform vec4 body : instance_index(0) = vec4(1.0, 0.0, 0.0, 0.0);     // how visible, white flash when hit, dead, wet with blood

const float SLOPE = 1.5;           // as in tools/hero_paint.py

void fragment() {
	if (body.x < 0.99 && body.x <= ign(FRAGCOORD.xy + 7.0)) discard;
	vec4 al = texture(hero_a, UV);
	vec4 nr = texture(hero_n, UV);
	vec3 c = al.rgb;
	float rough = nr.b;
	vec3 nv = bump(normalize(NORMAL), VERTEX, UV * vec2(textureSize(hero_a, 0)), nr.rg * 2.0 - 1.0, SLOPE);
	float wet = gp_env.x * outdoors;
	if (wet > 0.0) {
		c *= mix(1.0, 0.72, wet);
		rough = mix(rough, rough * 0.5, wet);
	}
	if (body.w > 0.0) {                  // blood soaks into the clothes
		float th = 0.8 - body.w * 0.13;
		float bk = smoothstep(th, th + 0.04, texture(noise_tex, UV * vec2(4.4, 5.8)).r);
		c = mix(c, vec3(0.085, 0.004, 0.004), bk * 0.85);
		rough = mix(rough, 0.35, bk);
	}
	c = mix(c, c * 0.62, body.z);
	ALBEDO = c;
	NORMAL = nv;
	ROUGHNESS = rough;
	SPECULAR = 0.4;
	float edge = 1.0 - clamp(dot(nv, VIEW), 0.0, 1.0);
	EMISSION = al.rgb * al.a * 2.2 * (1.0 - body.z)
			+ (c * 0.8 + vec3(0.012, 0.014, 0.018)) * fill * (0.5 + 1.1 * edge * edge) * (1.0 - body.z)
			+ glow_add.rgb * (0.35 + 0.65 * edge * edge) * glow_add.a + vec3(1.0, 0.62, 0.42) * body.y;
	float behind = clamp(dot(normalize(NORMAL), vec3(-0.28, 0.9, -0.33)) * 1.25, 0.0, 1.0);
	EMISSION += rim * (0.25 + c) * smoothstep(0.35, 0.95, edge) * behind * (1.0 - body.z);
	AO = nr.a;
	AO_LIGHT_AFFECT = 0.45;
}

void light() {
	float nl = dot(NORMAL, LIGHT);
	float lit = smoothstep(-0.03, 0.17, nl) * (0.58 + 0.42 * clamp(nl, 0.0, 1.0));
	DIFFUSE_LIGHT += lit * ATTENUATION * LIGHT_COLOR / PI;
	float g = 1.0 - ROUGHNESS;
	float nh = clamp(dot(NORMAL, normalize(LIGHT + VIEW)), 0.0, 1.0);
	float sp = pow(nh, exp2(3.0 + g * 6.0));
	SPECULAR_LIGHT += smoothstep(0.25, 0.55, sp) * g * g * 0.55 * step(0.0, nl) * ATTENUATION * LIGHT_COLOR / PI;
}
