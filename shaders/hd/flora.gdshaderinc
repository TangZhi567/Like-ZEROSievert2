// How plants move in the wind (m away from where a point is at rest). One smooth field for wood, needles and the shadow
// they throw, so what hangs together stays together. Only long, slow waves: nothing in here may jump, whatever the frame
// rate, the camera or the strength of the wind (gp_env.w) do.
#include "res://shaders/hd/common.gdshaderinc"

const float TURN = 0.0017453293;   // gp_time begins again every hour: only whole multiples of this go on without a jump

uniform float soft = 0.0;          // 1: bushes, ferns, saplings: they give way from the ground up
uniform vec4 push[8];              // somebody walks through: x, z, radius, strength (soft plants only)
uniform vec2 push_go[8];           // which way, length 0..1: standing .. walking
uniform int push_n = 0;

vec3 sway(vec3 w, vec3 root) {
	float y = max(w.y - root.y, 0.0);
	vec2 o = w.xz - root.xz;
	float arm = min(length(o), 2.5);
	vec2 wd = wind_at(root.xz);
	float g = length(wd);
	float ph = dot(root.xz, vec2(0.71, 1.13));
	// the trunk leans with the gust and swings back in its own time
	vec2 own = vec2(sin(gp_time * 728.0 * TURN + ph), cos(gp_time * 607.0 * TURN + ph * 1.3)) * (0.05 + 0.16 * g);
	vec2 lean = (wd * 0.8 + own) * mix(y * y * 0.0024 + y * 0.004, y * 0.055, soft);
	// branches nod, neighbours not together; at their tips a last bit of unrest
	float q = ph + dot(o, vec2(1.1, 0.8)) + y * 0.9;
	float nod = sin(gp_time * 1049.0 * TURN + q) * 0.014 * arm * (0.35 + 0.65 * g);
	float tip = sin(gp_time * 1776.0 * TURN + ph + dot(w, vec3(2.3, 1.9, 2.7))) * 0.0022 * min(arm, 1.0) * (0.3 + 0.7 * g);
	vec3 d = vec3(lean.x, nod + tip, lean.y) * gp_env.w / (0.8 + 0.2 * gp_env.w);      // in a storm they brace themselves
	d.y -= dot(d.xz, d.xz) / (2.0 * max(y, 0.4));
	if (soft > 0.5) {
		for (int i = 0; i < push_n; i++) {
			// aside and down, most of it half an arm's length from him, nothing right where he is, and not forth and back
			// along his way: so nothing flips over
			vec2 e = (w.xz - push[i].xy) / max(push[i].z, 0.01);
			float k = exp(-3.0 * dot(e, e)) * push[i].w * smoothstep(0.0, 0.7, y);
			d.xz += (e - push_go[i] * dot(e, push_go[i])) * k * 0.55;
			d.y -= k * 0.07 * min(y, 1.0);
		}
	}
	return d;
}
