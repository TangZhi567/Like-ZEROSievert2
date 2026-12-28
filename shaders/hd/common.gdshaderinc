// Shared by every shader of the HD 3D view. The gp_* values are global shader parameters (project.godot,
// [shader_globals]); View3D sets them once a frame.
global uniform vec4 gp_hole;    // player on screen (uv), his view depth in m, radius of the see-through hole (part of the screen height)
global uniform vec4 gp_env;     // wetness, power in the town, radius of the hole in walls, wind strength
global uniform vec4 gp_aim;     // second hole: point aimed at (uv, depth, radius)
// Seconds. Whatever casts a shadow must take the time from here and not from TIME: Godot draws the shadow map of every
// lamp anew in every frame when something in its reach has a shader with TIME (in vertex(), or in a fragment() that
// discards). With this one only those lamps are redrawn that somebody moves about in.
global uniform float gp_time;

const float CUT_H = 0.42;       // what is left of a wall that went down (Walls3D.KERB)

vec3 s2l(vec3 c) { return mix(c / 12.92, pow((c + 0.055) / 1.055, vec3(2.4)), step(0.04045, c)); }
vec3 l2s(vec3 c) { c = max(c, vec3(0.0)); return mix(c * 12.92, 1.055 * pow(c, vec3(1.0 / 2.4)) - 0.055, step(0.0031308, c)); }
float hash12(vec2 p) { vec3 q = fract(vec3(p.xyx) * 0.1031); q += dot(q, q.yzx + 33.33); return fract((q.x + q.y) * q.z); }
vec2 hash22(vec2 p) { vec3 q = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973)); q += dot(q, q.yzx + 33.33); return fract((q.xx + q.yz) * q.zy); }
// even, grainy dither
float ign(vec2 p) { return fract(52.9829189 * fract(dot(p, vec2(0.06711056, 0.00583715)))); }

// The wind at a spot (m): x, z = how far it bends things there, 0..1 in strength. Gusts are long waves that wander over
// the land; grass, bushes and trees all take it from here, so a gust is seen running through them. Only smooth functions
// with wave lengths of many metres: a noise picture read at full sharpness makes every blade jerk.
vec2 wind_at(vec2 p) {
	const vec2 DIR = vec2(0.94, 0.34);
	float s = dot(p, DIR);
	float c = dot(p, vec2(-DIR.y, DIR.x));
	float t = gp_time;
	float g = 0.5 + 0.21 * sin(s * 0.19 - t * 0.7993608 + 1.5 * sin(c * 0.11 + t * 0.1291544))
			+ 0.15 * sin(s * 0.33 - t * 1.2304571 + 1.2 * sin(c * 0.21 - t * 0.1902409) + 2.1)
			+ 0.10 * sin(c * 0.27 + s * 0.08 - t * 0.4694936);
	g = clamp(g, 0.0, 1.0);
	float side = 0.30 * sin(c * 0.17 - t * 0.3700098 + 0.9 * sin(s * 0.10 - t * 0.2303835));
	return (DIR + vec2(-DIR.y, DIR.x) * side) * g * g * (3.0 - 2.0 * g);
}

// See-through hole around the player for what stands between him and the camera. Returns how much is gone (0..1).
float hole_at(vec2 uv, vec2 vp, float depth, float radius) {
	if (radius <= 0.0) return 0.0;
	vec2 d = (uv - gp_hole.xy) * vec2(vp.x / vp.y, 0.8);
	float k = 1.0 - smoothstep(radius * 0.5, radius, length(d));
	// he stands upright while the camera looks down at him: his feet are further away than his head (lens: 27 degrees)
	float z = gp_hole.z + clamp((uv.y - gp_hole.y) * 0.515 * gp_hole.z, -0.65, 0.75);
	return k * smoothstep(0.24, 0.6, z - depth);
}

// Normal from a tangent-space normal without tangents: the frame comes from the screen derivatives of position and uv.
vec3 bump(vec3 n, vec3 p, vec2 uv, vec2 nxy, float k) {
	vec3 dp1 = dFdx(p);
	vec3 dp2 = dFdy(p);
	vec2 du1 = dFdx(uv);
	vec2 du2 = dFdy(uv);
	vec3 c1 = cross(dp2, n);
	vec3 c2 = cross(n, dp1);
	vec3 t = c1 * du1.x + c2 * du2.x;
	vec3 b = c1 * du1.y + c2 * du2.y;
	float m = max(dot(t, t), dot(b, b));
	if (m < 1e-20) return n;
	float inv = inversesqrt(m) * (dot(cross(dp1, dp2), n) < 0.0 ? -1.0 : 1.0);
	return normalize(n + (t * inv * nxy.x - b * inv * nxy.y) * k);
}
