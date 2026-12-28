// Shared: dithered "see-through" hole for walls / trees standing between the camera and the player.
uniform vec2 player_uv = vec2(0.5);   // middle of the player's sprite on screen
uniform float player_vz = 0.0;        // view depth there, on his upright board (bb3d.gdshader lean / stand_bias)
uniform float fade_r = 0.0;           // hole size as a fraction of the screen height (0 = off)
uniform float fade_lean = 0.0;        // tan(camera pitch) * view height in m: his board gets deeper lower on screen
uniform float view_h = 15.65;         // view height in m

float bayer4(vec2 p) {
	ivec2 q = ivec2(mod(p, 4.0));
	int i = q.x + q.y * 4;
	int m[16] = int[](0, 8, 2, 10, 12, 4, 14, 6, 3, 11, 1, 9, 15, 7, 13, 5);
	return (float(m[i]) + 0.5) / 16.0;
}

bool faded(vec2 screen_uv, vec2 vp_size, float vz, vec2 fragcoord) {
	if (fade_r <= 0.0) return false;
	// only what stands in front of him: compared with his upright board at this height on screen,
	// so a wall behind him never opens up (it used to, beside and above his head). Beside the figure
	// (> 0.8 m off his middle) nothing can hide him, so the margin grows: a wall running past him at an
	// angle comes nearer the camera than his board there, and must not get dotted with holes.
	float side_m = abs(screen_uv.x - player_uv.x) * view_h * vp_size.x / vp_size.y;
	float margin = 0.15 + max(0.0, side_m - 0.8) * 1.5;
	if (vz > player_vz + (screen_uv.y - player_uv.y) * fade_lean - margin) return false;
	vec2 d = (screen_uv - player_uv) * vec2(vp_size.x / vp_size.y, 0.75);   // taller than wide, like a person
	float k = 1.0 - smoothstep(fade_r * 0.55, fade_r, length(d));
	return bayer4(fragcoord) < k;    // clear in the middle, dithered only at the rim (no leftover dot screen)
}
