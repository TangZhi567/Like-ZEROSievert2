class_name TrainingDummy3D
extends RefCounted
## Breakable straw training dummy split into separate meshes so arms, the top
## stick/head and the lower post can be shot off one at a time.
## Every part mesh is built around its own pivot (PIVOT) so a detached piece
## tumbles around its middle and the intact parts meet at clean cut joints.

const P := preload("res://scripts/view3d/props3d.gd")
const PARTS := ["stump", "post_low", "core", "arm_l", "arm_r", "post_top"]
const PIVOT := {
	"stump": Vector3(0.0, 0.15, 0.0),
	"post_low": Vector3(0.0, 0.75, 0.0),
	"core": Vector3(0.0, 1.15, 0.0),
	"arm_l": Vector3(-0.26, 1.27, 0.0),
	"arm_r": Vector3(0.24, 1.27, 0.0),
	"post_top": Vector3(0.0, 1.50, 0.0),
}
static var _cache := {}


static func meshes() -> Dictionary:
	if _cache.is_empty():
		for key in PARTS:
			_cache[key] = _build(key)
	return _cache


static func pivot(key: String) -> Vector3:
	return PIVOT.get(key, Vector3.ZERO)


static func _builder(key: String) -> MB:
	var b := MB.new()
	b.old(1.0, 1700 + PARTS.find(key) * 37)
	var pv: Vector3 = PIVOT[key]
	b.at(-pv.x, -pv.y, -pv.z)
	return b


static func _build(key: String) -> ArrayMesh:
	var b := _builder(key)
	match key:
		"stump":
			b.m(MB.WOOD)
			b.tube(Vector3(0, 0.0, 0), Vector3(0, 0.30, 0), 0.052, 0.050, P.WOOD_D, 8, P.WOOD_L)
		"post_low":
			b.m(MB.WOOD)
			b.tube(Vector3(0, 0.30, 0), Vector3(0, 1.20, 0), 0.050, 0.047, P.WOOD_D, 8, P.WOOD_L)
		"core":
			# short middle stub of the crossbar stays with the sack body
			b.m(MB.WOOD)
			b.tube(Vector3(-0.06, 1.27, 0), Vector3(0.06, 1.27, 0), 0.034, 0.033, P.WOOD_D, 7, P.WOOD_L)
			b.m(MB.FABRIC, 0.4)
			b.ellipsoid(Vector3(0, 1.04, 0.02), Vector3(0.24, 0.36, 0.15), Color(0.6, 0.53, 0.38))
			b.m(MB.CARD)
			for q in [[0.15, P.WHITE], [0.10, P.RED], [0.05, P.WHITE]]:
				b.tube(Vector3(0, 1.08, 0.165 + 0.004 * (0.16 - float(q[0])) * 10.0),
					Vector3(0, 1.08, 0.18 + 0.004 * (0.16 - float(q[0])) * 10.0), q[0], q[0], q[1], 16)
			b.m(MB.RUBBER)
			for k in 7:
				b.splat(Vector3(b.rnd(-0.13, 0.14), b.rnd(0.86, 1.2), 0.197), Vector3(0, 0, 1), Vector2(0.016, 0.016), P.BLACK, 6)
			b.m(MB.WOOD, 0.35)
			b.blades(Vector3(0.12, 0.86, 0.14), Vector3(0.2, -0.4, 1), Vector3(0.05, 0.05, 0.01), 14, 0.16, 0.02, Color(0.72, 0.6, 0.34))
			b.blades(Vector3(-0.2, 1.2, 0.04), Vector3(-1, 0.2, 0.4), Vector3(0.02, 0.05, 0.04), 8, 0.13, 0.02, Color(0.72, 0.6, 0.34))
		"arm_l":
			b.m(MB.WOOD)
			b.tube(Vector3(-0.46, 1.27, 0), Vector3(-0.06, 1.27, 0), 0.034, 0.032, P.WOOD_D, 7, P.WOOD_L)
		"arm_r":
			b.m(MB.WOOD)
			b.tube(Vector3(0.06, 1.27, 0), Vector3(0.42, 1.27, 0), 0.032, 0.028, P.WOOD_D, 7, P.WOOD_L)
		"post_top":
			b.m(MB.WOOD)
			b.tube(Vector3(0, 1.20, 0), Vector3(0, 1.50, 0), 0.047, 0.045, P.WOOD_D, 8, P.WOOD_L)
			b.m(MB.FABRIC, 0.4)
			b.ellipsoid(Vector3(0.02, 1.54, 0.02), Vector3(0.12, 0.15, 0.12), Color(0.6, 0.53, 0.38))
			b.tube(Vector3(0, 1.40, 0), Vector3(0, 1.45, 0), 0.07, 0.07, P.ROPE, 9)
	b.m(-1)
	return b.commit()