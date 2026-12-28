shader_type spatial;
render_mode diffuse_toon, specular_disabled, cull_disabled;
// Characters: bb3d plus FLOOR_KEEP (what is drawn below the boots stays above the ground). See bb3d_inc.gdshaderinc.
#define FLOOR_KEEP
#include "res://shaders/bb3d_inc.gdshaderinc"
