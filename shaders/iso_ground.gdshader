shader_type spatial;
render_mode diffuse_toon, specular_disabled;
// Pixel-snapped procedural ground for the isometric 3D view: grass / dirt path / gravel, dithered bands.

uniform sampler2D noise_tex : repeat_enable, filter_linear;
uniform float texel = 16.0;          // ground texels per meter (2 screen px each at 32px/m)
uniform vec3 grass_a : source_color = vec3(0.24, 0.36, 0.20);
uniform vec3 grass_b : source_color = vec3(0.33, 0.46, 0.24);
uniform vec3 grass_c : source_color = vec3(0.42, 0.52, 0.28);
uniform vec3 dirt_a : source_color = vec3(0.36, 0.29, 0.21);
uniform vec3 dirt_b : source_color = vec3(0.47, 0.38, 0.27);
uniform vec3 stone : source_color = vec3(0.42, 0.41, 0.40);

varying vec3 wpos;

float bayer4(vec2 p) {
	ivec2 q = ivec2(mod(p, 4.0));
	int i = q.x + q.y * 4;
	int m[16] = int[](0, 8, 2, 10, 12, 4, 14, 6, 3, 11, 1, 9, 15, 7, 13, 5);
	return (float(m[i]) + 0.5) / 16.0;
}

float path_dist(vec2 p) {
	// meandering dirt road + a side trail
	float road = abs(p.y - (sin(p.x * 0.18) * 2.6 + p.x * 0.25 + 3.0));
	float trail = length(vec2(p.x - 1.5, (p.y - 3.5) * 0.8)) - 3.4;
	return min(road - 1.3, trail);
}

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 cell = floor(wpos.xz * texel);
	vec2 p = (cell + 0.5) / texel;
	float n = texture(noise_tex, p * 0.045).r;
	float n2 = texture(noise_tex, p * 0.37 + 7.3).r;
	float th = bayer4(cell);
	float g = clamp(n * 1.25 + (n2 - 0.5) * 0.35, 0.0, 1.0);
	vec3 col = g + (th - 0.5) * 0.18 < 0.45 ? grass_a : (g + (th - 0.5) * 0.18 < 0.62 ? grass_b : grass_c);
	float d = path_dist(p) + (n2 - 0.5) * 0.9;
	if (d < 0.0) {
		col = (n2 + (th - 0.5) * 0.3) < 0.5 ? dirt_a : dirt_b;
		if (n2 > 0.78) col = stone;
	} else if (d < 0.35 && th > d / 0.35) {
		col = mix(col, dirt_a, 0.7);
	}
	// tiny flowers / pebbles
	float sp = fract(sin(dot(cell, vec2(12.9898, 78.233))) * 43758.5453);
	if (d > 0.4 && sp > 0.996) col = vec3(0.82, 0.78, 0.55);
	ALBEDO = col;
	ROUGHNESS = 1.0;
}
