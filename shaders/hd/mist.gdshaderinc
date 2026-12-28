// The mist on the ground: how much of it there is at a spot of the world (m) and a height. The fog volume is filled with
// it; the ink lines fade in it, and the lowest quality, which has no fog volumes, paints it flat over the picture.
float mist_at(sampler2D tex, vec2 p, float h, float t, float top, float patches) {
	float a = textureLod(tex, (p + vec2(t * 0.55, t * 0.2)) / 41.0, 3.0).r;
	float b = textureLod(tex, (p - vec2(t * 0.3, -t * 0.42) + h * vec2(1.3, 0.7)) / 17.0 + 0.37, 2.0).r;
	float k = smoothstep(0.3, 0.72, a * 0.62 + b * 0.38);
	return exp(-h * 2.3 / max(top, 0.1)) * mix(1.0, k * 1.9, patches);
}
