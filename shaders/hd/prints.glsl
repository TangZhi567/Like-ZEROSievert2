#[compute]
#version 450
// Presses boots, paws, bodies and blasts into the snow (Snow3D): a map of the land round the camera, fixed to the land
// and wrapped at its edges. r: how deep the snow is pressed down there (1: as deep as it goes), g: what was pushed up
// round it. The deepest wins, so the order does not matter and a trail trodden by many becomes one trench.
// stage 0: stamps into a rectangle; stage 1: the mean of it for the net of the ground.

layout(local_size_x = 8, local_size_y = 8, local_size_z = 1) in;
layout(set = 0, binding = 0, rg8) uniform restrict image2D trace;
layout(set = 0, binding = 1, r8) uniform restrict image2D soft;
layout(set = 0, binding = 2, std430) restrict readonly buffer Marks { vec4 mark[]; };     // a, b | kind, size, strength, 0

layout(push_constant, std430) uniform Params {
	ivec2 from;        // the rectangle in texels of the land
	ivec2 size;
	int first;         // its marks
	int n;
	int stage;         // + 2: wipe it first
	float res;         // texels per m
} pc;

const int LEFT = 0, RIGHT = 1, PAW = 2, BODY = 3, BLAST = 4;

vec2 hash(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * vec3(0.1031, 0.1030, 0.0973));
	q += dot(q, q.yzx + 33.33);
	return fract((q.xx + q.yz) * q.zy);
}

float vn(vec2 p) {
	vec2 i = floor(p);
	vec2 f = p - i;
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i).x, hash(i + vec2(1, 0)).x, f.x), mix(hash(i + vec2(0, 1)).x, hash(i + vec2(1, 1)).x, f.x), f.y);
}

float ell(vec2 p, vec2 r) { return (length(p / r) - 1.0) * min(r.x, r.y); }
float smin(float a, float b, float k) { float h = clamp(0.5 + 0.5 * (b - a) / k, 0.0, 1.0); return mix(b, a, h) - k * h * (1.0 - h); }
float gauss(float x) { return exp(-x * x); }

void stamp(vec2 p, vec4 a, vec4 b, inout vec2 t) {
	int kind = int(b.x + 0.5);
	float crumb = vn(p * 23.0) * 0.6 + vn(p * 51.0) * 0.4 - 0.5;
	if (kind <= PAW) {
		vec2 d = p - a.xy;
		if (dot(d, d) > b.y * b.y * 0.20) return;
		vec2 f = vec2(cos(a.z), sin(a.z));                 // where the toes point
		vec2 q = vec2(dot(d, vec2(-f.y, f.x)), dot(d, f)) / b.y;
		float e, deep, drag = 0.0;
		if (kind == PAW) {
			e = ell(q + vec2(0.0, 0.02), vec2(0.042, 0.040));
			for (int i = -1; i <= 1; i++) e = smin(e, ell(q - vec2(float(i) * 0.030, 0.052 - 0.010 * float(i * i)), vec2(0.017, 0.022)), 0.012);
			deep = 0.85;
		} else {
			q.x *= kind == LEFT ? 1.0 : -1.0;
			// a sole, a little narrower towards the heel; its arch presses less than the heel and the toes
			float l = clamp((q.y + 0.098) / 0.178, 0.0, 1.0);
			e = length(q - vec2(0.004 * l, mix(-0.098, 0.080, l))) - mix(0.054, 0.070, smoothstep(0.1, 0.8, l));
			deep = mix(0.90, 1.0, smoothstep(0.012, 0.075, abs(q.y + 0.036)));
			// the boot scrapes the snow on its way in and out
			drag = max(0.34 * (1.0 - smoothstep(-0.02, 0.03, ell(q - vec2(0.004, 0.150), vec2(0.044, 0.055)))),
					0.28 * (1.0 - smoothstep(-0.02, 0.03, ell(q + vec2(0.0, 0.155), vec2(0.036, 0.045)))));
		}
		e = e * b.y + crumb * 0.016;
		float in_ = 1.0 - smoothstep(-0.030, 0.014, e);
		t.r = max(t.r, max(in_ * deep, drag) * b.z);
		t.g = max(t.g, gauss((e - 0.034) / 0.028) * (0.85 + crumb * 0.9) * b.z * (kind == PAW ? 0.6 : 1.0));
	} else if (kind == BODY) {
		vec2 ba = a.zw - a.xy;
		float l = clamp(dot(p - a.xy, ba) / max(dot(ba, ba), 1e-4), 0.0, 1.0);
		float e = length(p - a.xy - ba * l) - b.y + crumb * 0.05;
		t.r = max(t.r, (1.0 - smoothstep(-0.07, 0.05, e)) * b.z);
		t.g = max(t.g, gauss((e - 0.075) / 0.05) * (0.8 + crumb) * b.z);
	} else {
		vec2 d = p - a.xy;
		float an = atan(d.y, d.x);
		float ray = vn(vec2(an * 2.2 + a.x, b.y * 7.0)) * 0.5 + vn(vec2(an * 5.1, a.y)) * 0.3;
		float e = length(d) - b.y * (0.62 + 0.5 * ray) + crumb * 0.14;
		t.r = max(t.r, (1.0 - smoothstep(-b.y * 0.45, 0.10, e)) * b.z);
		t.g = max(t.g, gauss((e - 0.16) / 0.12) * (0.7 + crumb * 1.4) * b.z);
	}
}

void main() {
	ivec2 g = ivec2(gl_GlobalInvocationID.xy);
	if (pc.stage == 1) {
		int k = int(pc.res / 8.0 + 0.5);
		ivec2 n = imageSize(soft);
		ivec2 c = pc.from + g;
		if (any(greaterThanEqual(g, pc.size))) return;
		ivec2 q = ivec2(mod(vec2(c), vec2(n)));
		float sum = 0.0;
		for (int y = 0; y < k; y++) for (int x = 0; x < k; x++) sum += imageLoad(trace, q * k + ivec2(x, y)).r;
		imageStore(soft, q, vec4(sum / float(k * k)));
		return;
	}
	if (any(greaterThanEqual(g, pc.size))) return;
	ivec2 c = pc.from + g;
	ivec2 n = imageSize(trace);
	ivec2 q = ivec2(mod(vec2(c), vec2(n)));
	vec2 t = pc.stage >= 2 ? vec2(0.0) : imageLoad(trace, q).rg;
	vec2 p = (vec2(c) + 0.5) / pc.res;
	for (int i = 0; i < pc.n; i++) stamp(p, mark[(pc.first + i) * 2], mark[(pc.first + i) * 2 + 1], t);
	imageStore(trace, q, vec4(clamp(t, 0.0, 1.0), 0.0, 0.0));
}
