// Shared: while the player is inside a building, what stands between his room and the camera sinks to a low kerb
// (like the open side of a doll's house). View3D eases cut_k and moves cut_pos along with him.
uniform float cut_k = 0.0;
uniform vec2 cut_pos = vec2(0.0);      // player, world xz

const float CUT_H = 0.42;

// How high something at c (world xz) may stand.
float cut_top(vec2 c, float h) {
	vec2 d = c - cut_pos;
	float front = (d.x + d.y) * 0.7071;    // metres toward the camera
	float k = cut_k * smoothstep(0.1, 1.0, front) * (1.0 - smoothstep(11.0, 14.0, length(d)));
	return mix(h, min(h, CUT_H), k);
}
