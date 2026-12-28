#[compute]
#version 450
// What feet do to the grass (Snow3D draws the prints in the snow; this is the soft side of it): a map round the camera,
// fixed to the land and wrapped at its edges. r, g: how far and where to the tufts lean out of the way, b: how far they
// are trodden down. Both follow softly, so nothing jumps however many people are about.

layout(local_size_x = 8, local_size_y = 8, local_size_z = 1) in;
layout(set = 0, binding = 0, rgba16f) uniform restrict image2D bend;
layout(set = 0, binding = 1, std430) restrict readonly buffer Feet { vec4 foot[]; };      // x, z (turned), radius, strength

layout(push_constant, std430) uniform Params {
	vec2 from;         // corner of the window in texels, now and a moment ago
	vec2 was;
	float res;         // texels per m
	float dt;
	int n;
	int pad;
} pc;

void main() {
	ivec2 ij = ivec2(gl_GlobalInvocationID.xy);
	ivec2 size = imageSize(bend);
	if (any(greaterThanEqual(ij, size))) return;
	// the spot of the land this texel stands for
	vec2 c = pc.from + mod(vec2(ij) - pc.from, vec2(size));
	vec2 old = pc.was + mod(vec2(ij) - pc.was, vec2(size));
	vec4 b = c == old ? imageLoad(bend, ij) : vec4(0.0);
	vec2 p = (c + 0.5) / pc.res;
	vec2 to = vec2(0.0);
	float down = 0.0;
	for (int i = 0; i < pc.n; i++) {
		vec2 d = p - foot[i].xy;
		float r = foot[i].z;
		float l = length(d);
		if (l > r * 1.6) continue;
		float k = 1.0 - smoothstep(r * 0.3, r * 1.6, l);
		to += d / max(l, r * 0.4) * k * foot[i].w;
		down = max(down, (1.0 - smoothstep(r * 0.45, r * 1.1, l)) * foot[i].w);
	}
	float tl = length(to);
	if (tl > 1.0) to /= tl;
	float up = dot(to, to) > dot(b.rg, b.rg) ? 13.0 : 2.2;
	b.rg = mix(b.rg, to, 1.0 - exp(-pc.dt * up));
	b.b = mix(b.b, down, 1.0 - exp(-pc.dt * (down > b.b ? 12.0 : 0.22)));
	imageStore(bend, ij, b);
}
