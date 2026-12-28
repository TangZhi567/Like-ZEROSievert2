class_name People3D
extends RefCounted
## Bodies of everything on two legs: one skinned mesh per kind, built from lofted cloth, boxes and straps (MB), for the
## skeleton that Rig3D moves. Rest pose: standing straight, arms hanging, front +Z, left side +X, metres.
## Bones have no parents: each one's rest is the place of its joint, Rig3D gives them their pose in the body's space.

enum { HIPS, SPINE, CHEST, HEAD, ARM_L, FORE_L, HAND_L, ARM_R, FORE_R, HAND_R, THIGH_L, SHIN_L, FOOT_L, THIGH_R, SHIN_R, FOOT_R, JAW, BONES }

const MAN := {"hip_h": 0.93, "hip_w": 0.1, "pelvis": 0.97, "spine": 1.08, "chest": 1.25, "head": 1.54, "sh_w": 0.205, "sh_h": 1.425,
	"ua": 0.285, "fa": 0.255, "th": 0.43, "shin": 0.42}
const THIN := {"hip_h": 0.95, "hip_w": 0.085, "pelvis": 0.99, "spine": 1.1, "chest": 1.27, "head": 1.55, "sh_w": 0.19, "sh_h": 1.44,
	"ua": 0.36, "fa": 0.36, "th": 0.44, "shin": 0.43}
const TALL := {"hip_h": 1.12, "hip_w": 0.085, "pelvis": 1.16, "spine": 1.3, "chest": 1.52, "head": 1.88, "sh_w": 0.2, "sh_h": 1.74,
	"ua": 0.43, "fa": 0.44, "th": 0.53, "shin": 0.51}
const HUGE := {"hip_h": 1.02, "hip_w": 0.19, "pelvis": 1.1, "spine": 1.3, "chest": 1.62, "head": 1.98, "sh_w": 0.46, "sh_h": 1.88,
	"ua": 0.52, "fa": 0.52, "th": 0.47, "shin": 0.46}

## What everyone wears. camo: strength of the pattern on coat and trousers.
const LOOKS := {
	"player": {"coat": Color(0.4, 0.46, 0.31), "pants": Color(0.34, 0.34, 0.31), "rig": Color(0.3, 0.33, 0.23), "boots": Color(0.22, 0.17, 0.14), "glove": Color(0.2, 0.18, 0.16),
		"skin": Color(0.68, 0.5, 0.4), "hat": "hunter", "hatc": Color(0.36, 0.42, 0.29), "pack": "big", "packc": Color(0.46, 0.36, 0.24), "vest": "rig", "camo": 0.0, "band": Color(0.85, 0.48, 0.16)},
	"raider_a": {"coat": Color(0.52, 0.25, 0.19), "pants": Color(0.26, 0.3, 0.37), "rig": Color(0.23, 0.22, 0.2), "boots": Color(0.15, 0.13, 0.12), "glove": Color(0.14, 0.13, 0.13),
		"skin": Color(0.66, 0.48, 0.39), "hat": "balaclava", "hatc": Color(0.15, 0.14, 0.15), "pack": "", "vest": "rig"},
	"raider_b": {"coat": Color(0.4, 0.41, 0.42), "pants": Color(0.23, 0.24, 0.26), "rig": Color(0.27, 0.26, 0.23), "boots": Color(0.14, 0.13, 0.12), "glove": Color(0.17, 0.16, 0.15),
		"skin": Color(0.62, 0.46, 0.37), "hat": "graymask", "hatc": Color(0.36, 0.37, 0.38), "pack": "small", "packc": Color(0.31, 0.29, 0.25), "vest": "belt"},
	"raider_c": {"coat": Color(0.44, 0.4, 0.26), "pants": Color(0.35, 0.32, 0.25), "rig": Color(0.32, 0.27, 0.19), "boots": Color(0.2, 0.16, 0.14), "glove": Color(0.23, 0.2, 0.17),
		"skin": Color(0.7, 0.52, 0.41), "hat": "cap", "hatc": Color(0.26, 0.28, 0.22), "pack": "", "vest": "rig", "camo": 0.5},
	"raider_elite": {"coat": Color(0.2, 0.2, 0.22), "pants": Color(0.19, 0.19, 0.2), "rig": Color(0.15, 0.16, 0.17), "boots": Color(0.12, 0.11, 0.11), "glove": Color(0.12, 0.12, 0.13),
		"skin": Color(0.64, 0.47, 0.37), "hat": "helmet", "hatc": Color(0.17, 0.18, 0.19), "pack": "small", "packc": Color(0.26, 0.24, 0.21), "vest": "plate", "band": Color(0.7, 0.16, 0.12)},
	"raider_sniper": {"coat": Color(0.37, 0.39, 0.27), "pants": Color(0.29, 0.3, 0.22), "rig": Color(0.25, 0.27, 0.19), "boots": Color(0.15, 0.13, 0.11), "glove": Color(0.17, 0.17, 0.14),
		"skin": Color(0.6, 0.45, 0.36), "hat": "ghillie", "hatc": Color(0.33, 0.36, 0.23), "pack": "", "vest": "belt", "camo": 0.7, "long": 0.3},
	"deserter": {"coat": Color(0.58, 0.6, 0.58), "pants": Color(0.31, 0.33, 0.36), "rig": Color(0.25, 0.28, 0.3), "boots": Color(0.13, 0.13, 0.13), "glove": Color(0.16, 0.17, 0.18),
		"skin": Color(0.6, 0.45, 0.36), "hat": "gasmask", "hatc": Color(0.36, 0.39, 0.37), "pack": "small", "packc": Color(0.34, 0.36, 0.34), "vest": "plate", "camo": 0.6},
	"guard": {"coat": Color(0.3, 0.35, 0.27), "pants": Color(0.26, 0.28, 0.24), "rig": Color(0.21, 0.23, 0.19), "boots": Color(0.15, 0.13, 0.12), "glove": Color(0.18, 0.17, 0.15),
		"skin": Color(0.66, 0.5, 0.4), "hat": "helmet", "hatc": Color(0.28, 0.32, 0.24), "pack": "small", "packc": Color(0.33, 0.31, 0.24), "vest": "plate", "band": Color(0.2, 0.5, 0.4)},
	"trader": {"coat": Color(0.31, 0.33, 0.37), "pants": Color(0.25, 0.24, 0.22), "rig": Color(0.38, 0.29, 0.2), "boots": Color(0.19, 0.15, 0.13), "glove": Color(0.3, 0.24, 0.19),
		"skin": Color(0.68, 0.51, 0.4), "hat": "oldhood", "hatc": Color(0.3, 0.32, 0.35), "pack": "", "vest": "apron", "long": 0.25},
	"scientist": {"coat": Color(0.74, 0.75, 0.72), "pants": Color(0.25, 0.26, 0.29), "rig": Color(0.45, 0.49, 0.52), "boots": Color(0.15, 0.14, 0.13), "glove": Color(0.4, 0.55, 0.56),
		"skin": Color(0.72, 0.55, 0.45), "hat": "glasses", "hatc": Color(0.42, 0.38, 0.35), "pack": "", "vest": "", "long": 0.42},
	"tower_guard": {"coat": Color(0.4, 0.46, 0.54), "pants": Color(0.31, 0.35, 0.41), "rig": Color(0.2, 0.22, 0.26), "boots": Color(0.12, 0.13, 0.15), "glove": Color(0.15, 0.17, 0.19),
		"skin": Color(0.62, 0.47, 0.39), "hat": "winter", "hatc": Color(0.35, 0.38, 0.4), "pack": "small", "packc": Color(0.28, 0.31, 0.35), "vest": "plate", "camo": 0.45},
	"tower_officer": {"coat": Color(0.2, 0.24, 0.33), "pants": Color(0.18, 0.2, 0.26), "rig": Color(0.43, 0.33, 0.19), "boots": Color(0.11, 0.11, 0.13), "glove": Color(0.12, 0.13, 0.16),
		"skin": Color(0.68, 0.52, 0.43), "hat": "officer", "hatc": Color(0.19, 0.22, 0.31), "pack": "", "vest": "belt", "long": 0.48},
	"tower_sniper": {"coat": Color(0.74, 0.77, 0.8), "pants": Color(0.67, 0.7, 0.73), "rig": Color(0.48, 0.51, 0.53), "boots": Color(0.28, 0.3, 0.32), "glove": Color(0.39, 0.41, 0.43),
		"skin": Color(0.62, 0.47, 0.39), "hat": "snowhood", "hatc": Color(0.76, 0.79, 0.82), "pack": "", "vest": "belt", "camo": 0.25, "long": 0.26},
	"boss_badger": {"coat": Color(0.36, 0.37, 0.39), "pants": Color(0.23, 0.24, 0.26), "rig": Color(0.28, 0.2, 0.16), "boots": Color(0.13, 0.12, 0.12), "glove": Color(0.14, 0.13, 0.13),
		"skin": Color(0.66, 0.5, 0.41), "hat": "badger", "hatc": Color(0.2, 0.2, 0.21), "pack": "big", "packc": Color(0.32, 0.29, 0.25), "vest": "plate", "long": 0.5, "wide": 1.12},
	"boss_crow": {"coat": Color(0.78, 0.78, 0.75), "pants": Color(0.22, 0.22, 0.25), "rig": Color(0.23, 0.23, 0.27), "boots": Color(0.11, 0.11, 0.12), "glove": Color(0.13, 0.13, 0.15),
		"skin": Color(0.66, 0.5, 0.41), "hat": "crow", "hatc": Color(0.8, 0.8, 0.77), "pack": "small", "packc": Color(0.36, 0.38, 0.39), "vest": "plate", "long": 0.56},
}

static var _c := {}


static func dims(kind: String) -> Dictionary:
	match kind:
		"mutant_0", "mutant_1", "mutant_2":
			return THIN
		"screamer":
			return TALL
		"brute":
			return HUGE
	return MAN


static func rest(d: Dictionary) -> PackedVector3Array:
	var out := PackedVector3Array()
	out.resize(BONES)
	out[HIPS] = Vector3(0, d.pelvis, 0)
	out[SPINE] = Vector3(0, d.spine, 0)
	out[CHEST] = Vector3(0, d.chest, 0)
	out[HEAD] = Vector3(0, d.head, 0)
	out[JAW] = Vector3(0, d.head + 0.06, 0.02)
	for s in 2:
		var x: float = d.sh_w * (1.0 if s == 0 else -1.0)
		var a := ARM_L if s == 0 else ARM_R
		out[a] = Vector3(x, d.sh_h, 0)
		out[a + 1] = Vector3(x, d.sh_h - d.ua, 0)
		out[a + 2] = Vector3(x, d.sh_h - d.ua - d.fa, 0)
		var h: float = d.hip_w * (1.0 if s == 0 else -1.0)
		var t := THIGH_L if s == 0 else THIGH_R
		out[t] = Vector3(h, d.hip_h, 0)
		out[t + 1] = Vector3(h, d.hip_h - d.th, 0)
		out[t + 2] = Vector3(h, d.hip_h - d.th - d.shin, 0)
	return out


## MB that also notes which bones move each vertex.
class Body:
	extends MB
	var bn := PackedInt32Array()
	var bw := PackedFloat32Array()

	func _add(b0: int, b1: int, w1: float) -> void:
		bn.append_array([b0, b1, 0, 0])
		bw.append_array([1.0 - w1, w1, 0.0, 0.0])

	## What was built since the last call hangs on one bone.
	func rigid(bone: int) -> void:
		for i in range(bn.size() / 4, v.size()):
			_add(bone, bone, 0.0)

	## A limb that bends at height y: above it belongs to a, below to b.
	func bend(a: int, b: int, y: float, soft: float) -> void:
		for i in range(bn.size() / 4, v.size()):
			_add(a, b, smoothstep(y + soft, y - soft, v[i].y))

	## Trunk: bones in a row from the bottom up, [[bone, height of full weight], ...].
	func chain(row: Array) -> void:
		for i in range(bn.size() / 4, v.size()):
			var y := v[i].y
			var k := 0
			while k < row.size() - 1 and y > row[k + 1][1]:
				k += 1
			if k == row.size() - 1 or y <= row[k][1]:
				_add(row[k][0], row[k][0], 0.0)
			else:
				_add(row[k][0], row[k + 1][0], clampf((y - row[k][1]) / (row[k + 1][1] - row[k][1]), 0.0, 1.0))

	## Skirt of a coat: hangs on the hips, the lower it gets the more it follows the legs.
	func skirt(y0: float, y1: float, half: float) -> void:
		for i in range(bn.size() / 4, v.size()):
			var t := smoothstep(y0, y1, v[i].y) * 0.8
			var l := clampf(0.5 + v[i].x / half * 0.5, 0.0, 1.0)
			bn.append_array([HIPS, THIGH_L, THIGH_R, 0])
			bw.append_array([1.0 - t, t * l, t * (1.0 - l), 0.0])

	func arrays() -> Array:
		var arr := super.arrays()
		arr[Mesh.ARRAY_BONES] = bn
		arr[Mesh.ARRAY_WEIGHTS] = bw
		return arr

	## Closed ring at height y: half width w, half depth d, e: 1 round .. .5 boxy.
	func ring(y: float, w: float, d: float, xo := 0.0, zo := 0.0, e := 0.82, seg := 14, rough := 0.0) -> Array:
		var out: Array = []
		for k in seg:
			var a := TAU * k / seg
			var cs := cos(a)
			var sn := sin(a)
			var r := 1.0 + rough * sin(k * 2.4 + y * 31.0)
			out.append(Vector3(xo + signf(cs) * pow(absf(cs), e) * w * r, y, zo - signf(sn) * pow(absf(sn), e) * d * r))
		return out


static func mesh(kind: String, opt := {}) -> ArrayMesh:
	var key := kind + str(opt)
	if _c.has(key):
		return _c[key]
	var b := Body.new()
	b.bevel = 0.01
	match kind:
		"mutant_0", "mutant_1", "mutant_2":
			_mutant(b, int(kind.right(1)))
		"screamer":
			_screamer(b)
		"brute":
			_brute(b)
		_:
			var l: Dictionary = LOOKS.get("guard" if kind == "warden" else kind, LOOKS.raider_a).duplicate()
			l.merge(opt, true)
			_human(b, l)
	_c[key] = b.commit()
	return _c[key]


# ------------------------------------------------------------------ people
static func _human(b: Body, l: Dictionary) -> void:
	var d := MAN
	var wd: float = l.get("wide", 1.0)
	var coat: Color = l.coat
	var pants: Color = l.pants
	var camo: float = l.get("camo", 0.0)
	var rough := 0.022
	# trousers
	b.m(MB.FABRIC, 0.45, camo)
	b.loft([b.ring(0.79, 0.13, 0.105), b.ring(0.86, 0.168, 0.125), b.ring(0.95, 0.172, 0.126), b.ring(1.03, 0.16, 0.12)], pants)
	b.rigid(HIPS)
	for s in [1.0, -1.0]:
		var x: float = d.hip_w * s
		var t := THIGH_L if s > 0.0 else THIGH_R
		var ky: float = d.hip_h - d.th
		b.m(MB.FABRIC, 0.45, camo)
		var rows: Array = []
		for q in [[0.13, 0.062, 0.066], [0.2, 0.076, 0.08], [0.3, 0.078, 0.086], [0.4, 0.072, 0.08], [0.47, 0.076, 0.08], [0.52, 0.074, 0.084], [0.6, 0.082, 0.09], [0.74, 0.094, 0.102], [0.87, 0.1, 0.112], [0.95, 0.07, 0.08]]:
			rows.append(b.ring(q[0], q[1], q[2], x, 0.0, 0.92, 12, rough))
		b.loft(rows, pants)
		b.bend(t, t + 1, ky, 0.055)
		if l.get("vest", "") in ["plate", "rig"]:       # knee pads, holster
			b.m(MB.RUBBER)
			b.tbox(x, ky - 0.055, 0.074, 0.1, 0.12, 0.04, 0.084, 0.03, Color(0.15, 0.15, 0.15))
			b.rigid(t + 1)
		# boots
		b.m(MB.RUBBER, 0.6)
		var bc: Color = l.boots
		b.loft([b.ring(0.05, 0.056, 0.074, x, -0.012, 0.85, 12), b.ring(0.1, 0.058, 0.07, x, -0.012, 0.85, 12), b.ring(0.17, 0.064, 0.072, x, -0.006, 0.9, 12), b.ring(0.265, 0.073, 0.08, x, 0.0, 0.95, 12), b.ring(0.285, 0.066, 0.074, x, 0.0, 0.95, 12)], bc)
		for k in 3:
			b.box(x, 0.12 + k * 0.045, 0.062 - k * -0.002, 0.07, 0.012, 0.02, Color(0.3, 0.27, 0.22), 0.0)
		b.rigid(t + 1)
		b.m(MB.RUBBER, 0.6)
		b.tbox(x, 0.0, 0.035, 0.118, 0.032, 0.31, 0.112, 0.3, Color(0.1, 0.095, 0.09))
		b.tbox(x, 0.03, 0.03, 0.108, 0.065, 0.28, 0.086, 0.17, bc, 0.0, -0.04, 0.018)
		b.ellipsoid(Vector3(x, 0.046, 0.125), Vector3(0.052, 0.045, 0.066), bc)
		b.rigid(t + 2)
	# coat
	b.m(MB.FABRIC, 0.45, camo)
	var long: float = l.get("long", 0.0)
	var hem := 0.86
	var rows2: Array = []
	for q in [[hem, 0.19, 0.147], [0.93, 0.186, 0.142], [1.0, 0.172, 0.132], [1.06, 0.17, 0.13], [1.14, 0.184, 0.137], [1.24, 0.202, 0.148], [1.33, 0.21, 0.15], [1.4, 0.196, 0.138], [1.455, 0.145, 0.112], [1.495, 0.085, 0.085]]:
		rows2.append(b.ring(q[0], q[1] * wd, q[2] * lerpf(1.0, wd, 0.6), 0.0, 0.0, 0.8, 16, rough))
	b.loft(rows2, coat)
	b.chain([[HIPS, 0.93], [SPINE, 1.08], [CHEST, 1.24]])
	if long > 0.0:
		var y1 := 0.98 - 0.1 - long
		b.m(MB.FABRIC, 0.45, camo)
		var sk: Array = []
		for k in 6:
			var t := k / 5.0
			sk.append(b.ring(lerpf(y1, 0.99, t), lerpf(0.27, 0.182, pow(t, 0.8)) * wd, lerpf(0.235, 0.14, pow(t, 0.8)), 0.0, lerpf(-0.015, 0.0, t), 0.86, 18, 0.045 * (1.0 - t)))
		b.loft(sk, coat.darkened(0.05), false)
		b.loft(sk, coat.darkened(0.35), false, true)
		b.skirt(0.97, y1 + 0.05, 0.2)
		b.m(MB.FABRIC)
		b.box(0.0, 0.99 - 0.1, 0.143, 0.012, 0.12, 0.012, coat.darkened(0.45), 0.0)
		b.rigid(HIPS)
	b.m(MB.FABRIC, 0.45)         # front flap and collar
	b.tbox(0.012, 1.02, 0.135, 0.05, 0.4, 0.028, 0.045, 0.022, coat.darkened(0.12), 0.0, -0.004)
	b.chain([[SPINE, 1.08], [CHEST, 1.24]])
	var col2 := coat.darkened(0.08)
	b.loft([b.ring(1.455, 0.112, 0.1, 0, 0.0, 0.95, 14), b.ring(1.5, 0.1, 0.096, 0, 0.004, 0.95, 14), b.ring(1.55, 0.092, 0.092, 0, 0.004, 0.95, 14)], col2, true)
	b.rigid(CHEST)
	# arms
	for s in [1.0, -1.0]:
		var x: float = d.sh_w * s
		var a := ARM_L if s > 0.0 else ARM_R
		var ey: float = d.sh_h - d.ua
		var wy: float = ey - d.fa
		b.m(MB.FABRIC, 0.45, camo)
		b.ellipsoid(Vector3(x - 0.008 * s, d.sh_h - 0.012, 0), Vector3(0.082 * wd, 0.085, 0.086), coat)
		b.rigid(a)
		var rows: Array = []
		for q in [[wy + 0.004, 0.044], [wy + 0.05, 0.053], [wy + 0.13, 0.058], [ey - 0.04, 0.06], [ey, 0.057], [ey + 0.04, 0.062], [ey + 0.12, 0.066], [d.sh_h - 0.07, 0.073], [d.sh_h, 0.074]]:
			rows.append(b.ring(q[0], float(q[1]) * lerpf(1.0, wd, 0.7), float(q[1]) * 1.04, x, 0.0, 0.95, 11, 0.03))
		b.loft(rows, coat)
		b.bend(a, a + 1, ey, 0.05)
		if l.has("band") and s > 0.0:
			b.m(MB.FABRIC, 0.6)
			b.loft([b.ring(d.sh_h - 0.16, 0.073, 0.076, x, 0.0, 0.95, 12), b.ring(d.sh_h - 0.095, 0.077, 0.08, x, 0.0, 0.95, 12)], l.band, true)
			b.rigid(a)
		_fist(b, Vector3(x, wy, 0), a, l.glove, s)
	_gear(b, l, wd)
	_head(b, l)


static func _fist(b: Body, w: Vector3, a: int, col: Color, s: float, k := 1.0) -> void:
	b.m(MB.RUBBER, 0.5)
	b.loft([b.ring(w.y - 0.02 * k, 0.04 * k, 0.04 * k, w.x, 0, 0.95, 10), b.ring(w.y + 0.03 * k, 0.051 * k, 0.051 * k, w.x, 0, 0.95, 10), b.ring(w.y + 0.06 * k, 0.056 * k, 0.056 * k, w.x, 0, 0.95, 10)], col.darkened(0.12))
	b.rigid(a + 1)
	b.tbox(w.x, w.y - 0.105 * k, 0.008 * k, 0.082 * k, 0.1 * k, 0.1 * k, 0.07 * k, 0.076 * k, col, 0.0, -0.006 * k, 0.02 * k)
	for i in 3:        # knuckles
		b.box(w.x, w.y - 0.112 * k, (-0.026 + i * 0.033) * k, 0.084 * k, 0.05 * k, 0.026 * k, col.lightened(0.05), 0.009 * k)
	b.obox(Vector3(w.x - 0.03 * k * s, w.y - 0.05 * k, 0.05 * k), Vector3(0.032, 0.066, 0.034) * k, Vector3(0.5, 0, 0.2 * s), col, 0.011 * k)
	b.rigid(a + 2)


static func _gear(b: Body, l: Dictionary, wd: float) -> void:
	var rig: Color = l.rig
	var vest: String = l.get("vest", "")
	var z := 0.15 * lerpf(1.0, wd, 0.6)
	if vest != "":          # belt with a buckle and pouches
		b.m(MB.RUBBER, 0.55)
		b.loft([b.ring(0.945, 0.188 * wd, 0.146 * wd, 0, 0, 0.8, 16), b.ring(0.955, 0.193 * wd, 0.15 * wd, 0, 0, 0.8, 16), b.ring(0.99, 0.19 * wd, 0.148 * wd, 0, 0, 0.8, 16), b.ring(1.0, 0.184 * wd, 0.143 * wd, 0, 0, 0.8, 16)], rig.darkened(0.3))
		b.m(MB.PAINT, 0.7, 0.4)
		b.box(0, 0.95, 0.152 * wd, 0.05, 0.045, 0.014, Color(0.5, 0.48, 0.42))
		b.m(MB.FABRIC, 0.5)
		b.tbox(0.17 * wd, 0.885, 0.06, 0.06, 0.11, 0.1, 0.055, 0.09, rig)
		b.tbox(-0.13 * wd, 0.885, -0.12 * wd, 0.11, 0.11, 0.06, 0.1, 0.05, rig)
		b.tbox(0.07, 0.885, -0.14 * wd, 0.1, 0.1, 0.06, 0.09, 0.05, rig.lightened(0.04))
		b.rigid(HIPS)
		b.m(MB.RUBBER, 0.55)           # holster
		b.tbox(-0.195 * wd, 0.72, 0.02, 0.05, 0.16, 0.085, 0.05, 0.1, rig.darkened(0.2))
		b.box(-0.2 * wd, 0.86, 0.02, 0.034, 0.05, 0.05, Color(0.1, 0.1, 0.1))
		b.rigid(THIGH_R)
	match vest:
		"rig":
			b.m(MB.FABRIC, 0.5)
			b.tbox(0, 1.05, z - 0.004, 0.32, 0.19, 0.035, 0.3, 0.03, rig)
			for k in 4:
				b.tbox(-0.117 + k * 0.078, 1.045, z + 0.03, 0.07, 0.15, 0.048, 0.066, 0.042, rig.lightened(0.03 * (k % 2)))
				b.box(-0.117 + k * 0.078, 1.17, z + 0.033, 0.072, 0.032, 0.054, rig.darkened(0.16))
			for s in [-1, 1]:
				b.rod(Vector3(s * 0.1, 1.22, z + 0.004), Vector3(s * 0.108, 1.425, 0.098), 0.05, rig.darkened(0.1), 0.018)
				b.rod(Vector3(s * 0.108, 1.42, 0.1), Vector3(s * 0.11, 1.475, -0.02), 0.05, rig.darkened(0.1), 0.018)
				b.rod(Vector3(s * 0.11, 1.475, -0.015), Vector3(s * 0.06, 1.2, -z - 0.004), 0.05, rig.darkened(0.1), 0.018)
			b.m(MB.PAINT, 0.6)
			b.box(0.1, 1.27, z + 0.018, 0.036, 0.08, 0.03, Color(0.14, 0.15, 0.15))         # radio
			b.rod(Vector3(0.112, 1.34, z + 0.018), Vector3(0.118, 1.47, z + 0.004), 0.009, Color(0.1, 0.1, 0.1))
			b.rigid(CHEST)
		"plate":
			b.m(MB.FABRIC, 0.5)
			var pc := rig
			b.tbox(0, 1.08, z + 0.004, 0.31 * wd, 0.33, 0.062, 0.24 * wd, 0.05, pc, 0.0, -0.018, 0.018)
			b.tbox(0, 1.08, -z - 0.004, 0.31 * wd, 0.36, 0.062, 0.25 * wd, 0.05, pc, 0.0, 0.016, 0.018)
			b.loft([b.ring(1.06, 0.196 * wd, 0.15 * wd, 0, 0, 0.8, 16), b.ring(1.075, 0.212 * wd, 0.163 * wd, 0, 0, 0.8, 16), b.ring(1.19, 0.222 * wd, 0.168 * wd, 0, 0, 0.8, 16), b.ring(1.205, 0.208 * wd, 0.156 * wd, 0, 0, 0.8, 16)], pc.darkened(0.1))
			for s in [-1, 1]:
				b.rod(Vector3(s * 0.1, 1.39, z - 0.012), Vector3(s * 0.112, 1.48, -0.01), 0.07, pc.darkened(0.06), 0.026)
				b.rod(Vector3(s * 0.112, 1.48, 0.0), Vector3(s * 0.1, 1.4, -z + 0.01), 0.07, pc.darkened(0.06), 0.026)
			for k in 3:
				b.tbox(-0.09 + k * 0.09, 1.055, z + 0.05, 0.078, 0.14, 0.05, 0.074, 0.042, pc.lightened(0.05))
				b.box(-0.09 + k * 0.09, 1.17, z + 0.052, 0.08, 0.03, 0.056, pc.darkened(0.15))
			b.m(MB.PAINT, 0.6)
			b.box(0.11 * wd, 1.28, z + 0.034, 0.04, 0.085, 0.034, Color(0.13, 0.14, 0.14))
			b.rod(Vector3(0.122 * wd, 1.36, z + 0.034), Vector3(0.13 * wd, 1.52, z + 0.015), 0.01, Color(0.1, 0.1, 0.1))
			b.rigid(CHEST)
		"apron":
			b.m(MB.RUBBER, 0.5)
			b.tbox(0, 1.02, z - 0.002, 0.3, 0.27, 0.022, 0.2, 0.02, rig, 0.0, 0.004)
			b.rigid(SPINE)
			b.tbox(0, 0.6, 0.2, 0.34, 0.42, 0.02, 0.3, 0.02, rig, 0.0, -0.045)
			b.box(-0.06, 0.82, 0.19, 0.12, 0.12, 0.02, rig.darkened(0.15))
			b.skirt(1.0, 0.6, 0.2)
			for s in [-1, 1]:
				b.rod(Vector3(s * 0.09, 1.28, z), Vector3(s * 0.07, 1.5, 0.06), 0.024, rig.darkened(0.2), 0.012)
			b.rigid(CHEST)
		"belt":
			b.m(MB.RUBBER, 0.55)          # strap across the chest
			b.rod(Vector3(0.15, 1.02, z - 0.005), Vector3(-0.1, 1.42, z - 0.045), 0.042, rig.darkened(0.15), 0.014)
			b.rod(Vector3(-0.1, 1.415, z - 0.04), Vector3(-0.09, 1.47, -0.03), 0.042, rig.darkened(0.15), 0.014)
			b.rod(Vector3(-0.09, 1.465, -0.02), Vector3(0.14, 1.03, -z + 0.008), 0.042, rig.darkened(0.15), 0.014)
			b.m(MB.FABRIC, 0.5)
			for k in 3:
				b.tbox(0.07 - k * 0.062, 1.13 + k * 0.095, z + 0.016 - k * 0.004, 0.06, 0.075, 0.04, 0.056, 0.034, rig)
			b.rigid(CHEST)
	var pc2: Color = l.get("packc", Color(0.4, 0.34, 0.26))
	match l.get("pack", ""):
		"big":
			b.m(MB.FABRIC, 0.42)
			b.tbox(0, 1.0, -z - 0.115, 0.36, 0.42, 0.21, 0.32, 0.18, pc2, 0.0, 0.012, 0.035)
			b.tbox(0, 1.37, -z - 0.11, 0.35, 0.09, 0.23, 0.29, 0.17, pc2.lightened(0.06), 0.0, 0.0, 0.03)
			b.tbox(0, 1.03, -z - 0.235, 0.24, 0.2, 0.06, 0.22, 0.045, pc2.darkened(0.08), 0.0, 0.01, 0.02)
			for s in [-1, 1]:
				b.tbox(s * 0.205, 1.02, -z - 0.11, 0.07, 0.22, 0.14, 0.06, 0.12, pc2.darkened(0.05), 0.0, 0.0, 0.02)
				b.box(s * 0.085, 1.0, -z - 0.225, 0.028, 0.44, 0.012, pc2.darkened(0.35), 0.0)
				b.rod(Vector3(s * 0.115, 1.43, -z + 0.02), Vector3(s * 0.112, 1.485, 0.0), 0.05, pc2.darkened(0.3), 0.02)
				b.rod(Vector3(s * 0.112, 1.48, -0.01), Vector3(s * 0.115, 1.2, z - 0.004), 0.045, pc2.darkened(0.3), 0.018)
			b.m(MB.FABRIC, 0.45)               # bed roll with straps, a tin mug
			b.tube(Vector3(-0.235, 1.515, -z - 0.1), Vector3(0.235, 1.515, -z - 0.1), 0.074, 0.074, Color(0.42, 0.46, 0.5), 14, Color(0.34, 0.37, 0.4))
			for s in [-1, 1]:
				b.tube(Vector3(s * 0.12 - 0.014, 1.515, -z - 0.1), Vector3(s * 0.12 + 0.014, 1.515, -z - 0.1), 0.079, 0.079, pc2.darkened(0.45), 14)
			b.m(MB.PAINT, 0.7, 0.4)
			b.tube(Vector3(0.262, 1.2, -z - 0.14), Vector3(0.262, 1.28, -z - 0.14), 0.036, 0.04, Color(0.55, 0.55, 0.54), 12, Color(0.2, 0.2, 0.2))
			b.rigid(CHEST)
		"small":
			b.m(MB.FABRIC, 0.42)
			b.tbox(0, 1.06, -z - 0.075, 0.29, 0.34, 0.14, 0.25, 0.11, pc2, 0.0, 0.01, 0.028)
			b.tbox(0, 1.36, -z - 0.072, 0.27, 0.06, 0.15, 0.22, 0.1, pc2.lightened(0.05), 0.0, 0.0, 0.02)
			b.tbox(0, 1.09, -z - 0.158, 0.19, 0.16, 0.045, 0.17, 0.035, pc2.darkened(0.1), 0.0, 0.0, 0.015)
			for s in [-1, 1]:
				b.rod(Vector3(s * 0.105, 1.4, -z + 0.02), Vector3(s * 0.108, 1.48, 0.0), 0.042, pc2.darkened(0.3), 0.018)
				b.rod(Vector3(s * 0.108, 1.478, -0.005), Vector3(s * 0.12, 1.2, z - 0.006), 0.038, pc2.darkened(0.3), 0.016)
			b.rigid(CHEST)


# ------------------------------------------------------------------ heads
const HY := 1.665        # centre of the skull


static func _face(b: Body, l: Dictionary, eyes := true) -> void:
	var sk: Color = l.skin
	b.m(MB.CARD, 0.6)
	b.tube(Vector3(0, 1.47, -0.005), Vector3(0, 1.6, 0.005), 0.058, 0.056, sk.darkened(0.15), 12)
	b.ellipsoid(Vector3(0, HY, 0.0), Vector3(0.097, 0.122, 0.112), sk)
	b.tbox(0, HY - 0.122, 0.03, 0.1, 0.1, 0.11, 0.15, 0.14, sk, 0.0, 0.0, 0.03)
	b.tbox(0, HY - 0.028, 0.112, 0.034, 0.05, 0.034, 0.02, 0.014, sk.lightened(0.05), 0.0, -0.006, 0.008)
	for s in [-1, 1]:
		b.ellipsoid(Vector3(s * 0.097, HY - 0.005, -0.005), Vector3(0.014, 0.03, 0.02), sk.darkened(0.06))
	if eyes:
		_eyes(b)


static func _eyes(b: Body) -> void:
	b.m(MB.RUBBER, 0.8)
	for s in [-1, 1]:
		b.box(s * 0.038, HY + 0.006, 0.1, 0.034, 0.016, 0.014, Color(0.07, 0.06, 0.06), 0.004)


static func _mask(b: Body, col: Color, slit := true) -> void:
	b.m(MB.FABRIC, 0.45)
	b.ellipsoid(Vector3(0, HY - 0.004, 0.0), Vector3(0.106, 0.133, 0.122), col)
	b.tbox(0, HY - 0.13, 0.03, 0.12, 0.11, 0.13, 0.17, 0.165, col, 0.0, 0.0, 0.035)
	b.tube(Vector3(0, 1.46, -0.005), Vector3(0, 1.6, 0.005), 0.075, 0.072, col.darkened(0.06), 12)
	if slit:
		b.m(MB.CARD, 0.6)
		b.box(0, HY - 0.008, 0.106, 0.13, 0.04, 0.024, Color(0.62, 0.46, 0.37), 0.008)
		_eyes(b)
		b.m(MB.RUBBER, 0.8)
		for s in [-1, 1]:
			b.box(s * 0.036, HY + 0.004, 0.112, 0.034, 0.016, 0.014, Color(0.06, 0.055, 0.055), 0.004)


## Hood with an open front; k: how deep the face sits in it.
static func _hood(b: Body, col: Color, up := 0.0) -> void:
	b.m(MB.FABRIC, 0.45)
	b.ellipsoid(Vector3(0, HY + 0.006 + up, -0.038), Vector3(0.134, 0.158, 0.142), col)
	b.ellipsoid(Vector3(0, HY + 0.07 + up, -0.085), Vector3(0.1, 0.1, 0.11), col)
	var pts: Array = []
	for k in 13:
		var a := TAU * k / 12.0 + PI * 0.5
		pts.append(Vector3(cos(a) * 0.117, HY - 0.006 + up + sin(a) * 0.143, 0.058 + sin(a) * 0.02))
	b.pipe(pts, 0.022, col.lightened(0.04), 7)
	b.loft([b.ring(1.44, 0.16, 0.13, 0, -0.015, 0.9, 14), b.ring(1.5, 0.135, 0.125, 0, -0.02, 0.9, 14), b.ring(1.56, 0.12, 0.12, 0, -0.025, 0.9, 14)], col.darkened(0.06))


static func _goggles(b: Body, y: float, z: float, frame: Color, glass: Color, r := 0.036) -> void:
	b.m(MB.RUBBER, 0.6)
	b.loft([b.ring(y - 0.016, 0.121, 0.135, 0, -0.005, 0.95, 16), b.ring(y + 0.016, 0.121, 0.135, 0, -0.005, 0.95, 16)], frame.darkened(0.2))
	for s in [-1, 1]:
		b.tube(Vector3(s * 0.043, y, z - 0.02), Vector3(s * 0.046, y, z + 0.016), r * 1.12, r, frame, 12, glass)


static func _helmet(b: Body, col: Color, low := 0.0) -> void:
	b.m(MB.PAINT, 0.35)
	b.ellipsoid(Vector3(0, HY + 0.022, -0.008), Vector3(0.142, 0.137, 0.158), col, 0.46 - low, 1.0)
	b.loft([b.ring(HY + 0.0, 0.146, 0.163, 0, -0.008, 0.95, 18), b.ring(HY + 0.012, 0.15, 0.167, 0, -0.008, 0.95, 18), b.ring(HY + 0.03, 0.144, 0.16, 0, -0.008, 0.95, 18)], col.darkened(0.12))
	for s in [-1, 1]:
		b.box(s * 0.146, HY - 0.07, -0.01, 0.03, 0.1, 0.09, Color(0.15, 0.15, 0.15), 0.012)          # ear cups
	b.m(MB.RUBBER)
	b.box(0, HY + 0.07, 0.142, 0.05, 0.04, 0.03, Color(0.12, 0.12, 0.13))
	b.m(MB.FABRIC)
	for s in [-1, 1]:
		b.rod(Vector3(s * 0.12, HY + 0.0, 0.03), Vector3(s * 0.05, HY - 0.135, 0.06), 0.018, Color(0.16, 0.15, 0.13), 0.01)


static func _head(b: Body, l: Dictionary) -> void:
	var hc: Color = l.hatc
	match l.hat:
		"hunter":          # hood, goggles, respirator
			_hood(b, hc)
			b.m(MB.FABRIC, 0.45)
			b.ellipsoid(Vector3(0, HY, 0.012), Vector3(0.1, 0.12, 0.108), Color(0.22, 0.21, 0.19))
			_goggles(b, HY + 0.018, 0.118, Color(0.2, 0.2, 0.2), Color(0.5, 0.62, 0.6))
			b.m(MB.RUBBER, 0.55)
			b.ellipsoid(Vector3(0, HY - 0.068, 0.09), Vector3(0.058, 0.052, 0.056), Color(0.17, 0.17, 0.18))
			for s in [-1, 1]:
				b.tube(Vector3(s * 0.04, HY - 0.078, 0.1), Vector3(s * 0.09, HY - 0.092, 0.135), 0.034, 0.036, Color(0.24, 0.25, 0.24), 12, Color(0.44, 0.42, 0.36))
			b.tube(Vector3(0, HY - 0.07, 0.13), Vector3(0, HY - 0.074, 0.155), 0.022, 0.018, Color(0.26, 0.26, 0.26), 10)
			b.m(MB.FABRIC, 0.5)          # scarf: the one bright thing on him
			b.loft([b.ring(1.475, 0.128, 0.122, 0, 0.006, 0.95, 14, 0.06), b.ring(1.515, 0.135, 0.132, 0, 0.01, 0.95, 14, 0.06), b.ring(1.56, 0.118, 0.12, 0, 0.012, 0.95, 14, 0.06)], l.get("band", Color(0.8, 0.45, 0.16)))
			b.tbox(0.06, 1.36, 0.145, 0.08, 0.14, 0.03, 0.07, 0.04, (l.get("band", Color(0.8, 0.45, 0.16)) as Color).darkened(0.1), -0.015, -0.02, 0.01)
		"balaclava":
			_mask(b, hc)
			b.m(MB.FABRIC, 0.45)
			b.loft([b.ring(HY + 0.045, 0.111, 0.127, 0, 0, 0.95, 14), b.ring(HY + 0.075, 0.113, 0.128, 0, 0, 0.95, 14), b.ring(HY + 0.09, 0.104, 0.118, 0, 0, 0.95, 14)], hc.lightened(0.06))
		"graymask":
			_mask(b, hc)
			_goggles(b, HY + 0.085, 0.1, Color(0.16, 0.16, 0.16), Color(0.55, 0.4, 0.2), 0.034)
		"cap":
			_face(b, l)
			b.m(MB.FABRIC, 0.45)
			b.ellipsoid(Vector3(0, HY - 0.02, -0.02), Vector3(0.103, 0.12, 0.112), Color(0.2, 0.15, 0.11), 0.42, 0.86)       # hair
			b.ellipsoid(Vector3(0, HY + 0.035, -0.004), Vector3(0.11, 0.1, 0.124), hc, 0.5, 1.0)
			b.loft([b.ring(HY + 0.02, 0.111, 0.125, 0, -0.004, 0.95, 14), b.ring(HY + 0.05, 0.111, 0.125, 0, -0.004, 0.95, 14)], hc.darkened(0.1))
			b.tbox(0, HY + 0.026, 0.155, 0.17, 0.016, 0.12, 0.13, 0.1, hc.darkened(0.1), 0.0, 0.0, 0.006)
			b.m(MB.FABRIC, 0.4)          # stubble and a neckerchief
			b.tbox(0, HY - 0.126, 0.035, 0.105, 0.06, 0.115, 0.14, 0.135, Color(0.36, 0.27, 0.21), 0.0, 0.0, 0.025)
			b.loft([b.ring(1.485, 0.1, 0.1, 0, 0.004, 0.95, 12, 0.05), b.ring(1.53, 0.094, 0.1, 0, 0.008, 0.95, 12, 0.05)], Color(0.5, 0.2, 0.16))
		"helmet":
			_mask(b, hc.darkened(0.15))
			_helmet(b, hc)
			_goggles(b, HY + 0.075, 0.128, Color(0.12, 0.12, 0.12), Color(0.2, 0.28, 0.3), 0.034)
		"gasmask":
			_hood(b, hc)
			b.m(MB.RUBBER, 0.6)
			b.ellipsoid(Vector3(0, HY - 0.012, 0.014), Vector3(0.102, 0.122, 0.112), Color(0.21, 0.22, 0.21))
			for s in [-1, 1]:
				b.tube(Vector3(s * 0.044, HY + 0.012, 0.09), Vector3(s * 0.05, HY + 0.012, 0.128), 0.04, 0.037, Color(0.28, 0.29, 0.28), 14, Color(0.42, 0.55, 0.5))
			b.tube(Vector3(0, HY - 0.07, 0.09), Vector3(0, HY - 0.1, 0.16), 0.034, 0.03, Color(0.25, 0.26, 0.25), 12)
			b.tube(Vector3(0.03, HY - 0.09, 0.12), Vector3(0.075, HY - 0.13, 0.17), 0.04, 0.042, Color(0.36, 0.38, 0.33), 14, Color(0.2, 0.2, 0.19))
			_helmet(b, hc.darkened(0.12), -0.06)
		"hood", "oldhood":
			_face(b, l)
			_hood(b, hc)
			b.m(MB.FABRIC, 0.35)      # grey beard
			b.tbox(0, HY - 0.17, 0.06, 0.08, 0.12, 0.06, 0.15, 0.12, Color(0.6, 0.58, 0.54), 0.0, 0.0, 0.025)
			b.tbox(0, HY - 0.058, 0.112, 0.08, 0.018, 0.026, 0.06, 0.02, Color(0.62, 0.6, 0.56))
			for s in [-1, 1]:
				b.box(s * 0.04, HY + 0.03, 0.1, 0.042, 0.012, 0.018, Color(0.6, 0.58, 0.54), 0.004)
		"ghillie":
			_face(b, l)
			_hood(b, hc, 0.01)
			b.m(MB.FABRIC, 0.4)
			b.tbox(0, HY - 0.125, 0.04, 0.12, 0.1, 0.14, 0.17, 0.16, hc.darkened(0.25), 0.0, 0.0, 0.03)
			var rng := RandomNumberGenerator.new()
			rng.seed = 4
			b.m(MB.NEEDLES, 0.35)
			for k in 34:           # strips of cloth and grass sewn on
				var a := rng.randf() * TAU
				var up := rng.randf_range(-0.2, 1.0)
				var n := Vector3(cos(a) * 0.95, up, sin(a) - 0.25).normalized()
				var o := Vector3(0, HY + 0.01, -0.038) + n * Vector3(0.138, 0.162, 0.146)
				b.obox(o, Vector3(0.03, 0.012, 0.1), Vector3(rng.randf_range(0.3, 1.1), a, 0), Color(0.42, 0.46, 0.26).lerp(Color(0.5, 0.42, 0.24), rng.randf()), 0.0)
			b.rigid(HEAD)
			for k in 60:
				var a := rng.randf() * TAU
				var y := rng.randf_range(1.12, 1.46)
				var r := lerpf(0.235, 0.16, (y - 1.12) / 0.34)
				b.obox(Vector3(cos(a) * r, y, sin(a) * r * 0.8), Vector3(0.034, 0.012, 0.12), Vector3(rng.randf_range(0.9, 1.4), PI * 0.5 - a, 0), Color(0.4, 0.44, 0.25).lerp(Color(0.48, 0.4, 0.24), rng.randf()), 0.0)
			b.rigid(CHEST)
		"glasses":
			_face(b, l)
			b.m(MB.FABRIC, 0.5)
			b.ellipsoid(Vector3(0, HY + 0.014, -0.022), Vector3(0.107, 0.125, 0.112), hc, 0.36, 1.0)
			b.tbox(0, HY + 0.08, 0.05, 0.17, 0.05, 0.12, 0.13, 0.1, hc.lightened(0.06), 0.02, -0.02, 0.02)
			b.m(MB.PAINT, 0.9)
			for s in [-1, 1]:
				b.tube(Vector3(s * 0.04, HY + 0.008, 0.112), Vector3(s * 0.04, HY + 0.008, 0.12), 0.032, 0.032, Color(0.14, 0.13, 0.13), 12, Color(0.62, 0.75, 0.78))
				b.rod(Vector3(s * 0.07, HY + 0.012, 0.112), Vector3(s * 0.1, HY + 0.016, 0.0), 0.008, Color(0.14, 0.13, 0.13))
			b.rod(Vector3(-0.012, HY + 0.012, 0.118), Vector3(0.012, HY + 0.012, 0.118), 0.008, Color(0.14, 0.13, 0.13))
		"winter":         # fur cap with the flaps tied up, scarf over the mouth
			_mask(b, Color(0.2, 0.22, 0.25))
			b.m(MB.FABRIC, 0.35)
			var fur := Color(0.33, 0.33, 0.34)
			b.loft([b.ring(HY + 0.02, 0.122, 0.138, 0, -0.004, 0.85, 16, 0.03), b.ring(HY + 0.05, 0.138, 0.152, 0, -0.004, 0.85, 16, 0.03), b.ring(HY + 0.115, 0.136, 0.148, 0, -0.004, 0.85, 16, 0.03), b.ring(HY + 0.14, 0.12, 0.132, 0, -0.004, 0.85, 16)], fur)
			b.ellipsoid(Vector3(0, HY + 0.12, -0.004), Vector3(0.118, 0.07, 0.13), hc, 0.5, 1.0)
			b.tbox(0, HY + 0.045, 0.14, 0.17, 0.09, 0.034, 0.15, 0.03, fur.lightened(0.04), 0.0, 0.0, 0.014)
			b.m(MB.PAINT, 0.8, 0.5)
			b.tube(Vector3(0, HY + 0.09, 0.15), Vector3(0, HY + 0.09, 0.162), 0.018, 0.016, Color(0.75, 0.6, 0.28), 8)
			for s in [-1, 1]:
				b.m(MB.FABRIC, 0.35)
				b.tbox(s * 0.136, HY + 0.02, -0.01, 0.036, 0.13, 0.12, 0.03, 0.1, fur, 0.0, 0.0, 0.014)
		"officer":
			_face(b, l)
			b.m(MB.FABRIC, 0.5)
			b.ellipsoid(Vector3(0, HY - 0.015, -0.02), Vector3(0.102, 0.12, 0.112), Color(0.22, 0.2, 0.19), 0.42, 0.86)
			b.lathe(Vector3(0, HY + 0.04, -0.01), [Vector2(0.112, 0.0), Vector2(0.115, 0.05), Vector2(0.165, 0.085), Vector2(0.168, 0.1), Vector2(0.14, 0.118), Vector2(0.0, 0.124)], hc, 20, Basis(Vector3.RIGHT, -0.12))
			b.m(MB.FABRIC, 0.6)
			b.lathe(Vector3(0, HY + 0.042, -0.01), [Vector2(0.116, 0.0), Vector2(0.119, 0.032)], Color(0.52, 0.17, 0.14), 20, Basis(Vector3.RIGHT, -0.12))
			b.m(MB.RUBBER, 0.85)
			b.tbox(0, HY + 0.03, 0.14, 0.18, 0.014, 0.1, 0.13, 0.09, Color(0.09, 0.09, 0.1), 0.0, 0.0, 0.005)
			b.m(MB.PAINT, 0.85, 0.5)
			b.box(0, HY + 0.09, 0.126, 0.04, 0.036, 0.014, Color(0.82, 0.66, 0.3))
			b.rigid(HEAD)
			for s in [-1, 1]:          # shoulder boards
				b.m(MB.FABRIC, 0.6)
				b.obox(Vector3(s * 0.185, 1.505, 0), Vector3(0.1, 0.02, 0.07), Vector3(0, 0, -0.3 * s), Color(0.6, 0.47, 0.22))
			b.rigid(CHEST)
		"snowhood":
			_mask(b, Color(0.55, 0.57, 0.6), false)
			_hood(b, hc)
			_goggles(b, HY + 0.012, 0.126, Color(0.26, 0.28, 0.3), Color(0.75, 0.45, 0.2), 0.038)
		"badger":
			_face(b, l)
			b.m(MB.FABRIC, 0.3)         # fur cap with the stripes, grey beard
			var bk := Color(0.14, 0.14, 0.15)
			var wh := Color(0.75, 0.74, 0.71)
			b.ellipsoid(Vector3(0, HY + 0.03, -0.02), Vector3(0.136, 0.14, 0.16), bk, 0.42, 1.0)
			for s in [-1, 0, 1]:
				var pts: Array = []
				for k in 9:
					var a := lerpf(0.12, 2.9, k / 8.0)
					pts.append(Vector3(s * 0.08 * (0.6 + 0.4 * sin(a)), HY + 0.032 + sin(a) * 0.134 * (1.0 if s == 0 else 0.86), -0.02 + cos(a) * 0.158))
				b.pipe(pts, 0.021, wh, 7)
			for s in [-1, 1]:
				b.ellipsoid(Vector3(s * 0.1, HY + 0.125, -0.02), Vector3(0.026, 0.036, 0.024), bk)
				b.tbox(s * 0.118, HY - 0.1, -0.02, 0.05, 0.16, 0.13, 0.04, 0.13, bk, 0.0, 0.0, 0.02)
			b.tbox(0, HY - 0.2, 0.06, 0.07, 0.15, 0.06, 0.16, 0.13, Color(0.46, 0.45, 0.44), 0.0, 0.0, 0.028)
			b.tbox(0, HY - 0.058, 0.112, 0.085, 0.02, 0.028, 0.06, 0.02, Color(0.52, 0.51, 0.5))
			b.rigid(HEAD)
			b.m(MB.FABRIC, 0.3)
			b.loft([b.ring(1.43, 0.2, 0.17, 0, -0.01, 0.9, 16, 0.05), b.ring(1.48, 0.19, 0.165, 0, -0.01, 0.9, 16, 0.05), b.ring(1.54, 0.13, 0.125, 0, -0.005, 0.9, 16, 0.05)], Color(0.4, 0.39, 0.38))
			b.rigid(CHEST)
		"crow":
			_hood(b, hc, 0.004)
			b.m(MB.CARD, 0.7)
			b.ellipsoid(Vector3(0, HY - 0.008, 0.014), Vector3(0.1, 0.12, 0.11), Color(0.84, 0.83, 0.78))
			b.loft([b.ring(0, 0.06, 0.06, 0, 0, 0.95, 10), b.ring(0.08, 0.044, 0.05, 0, 0.0, 0.95, 10), b.ring(0.17, 0.024, 0.03, 0, -0.016, 0.95, 10), b.ring(0.23, 0.006, 0.008, 0, -0.04, 0.95, 10)].map(
				func(r: Array) -> Array: return r.map(func(p: Vector3) -> Vector3: return Vector3(p.x, HY - 0.035 + p.z * 1.0, 0.085 + p.y) * Vector3(1, 1, 1))), Color(0.84, 0.83, 0.78), true, true)
			b.m(MB.RUBBER, 0.85)
			for s in [-1, 1]:
				b.tube(Vector3(s * 0.048, HY + 0.022, 0.092), Vector3(s * 0.054, HY + 0.022, 0.126), 0.034, 0.032, Color(0.2, 0.19, 0.18), 14, Color(0.55, 0.12, 0.08))
			b.rigid(HEAD)
			b.m(MB.FABRIC, 0.35)          # black feathers round the collar
			var rng := RandomNumberGenerator.new()
			rng.seed = 9
			for k in 46:
				var a := TAU * k / 46.0 + rng.randf_range(-0.05, 0.05)
				var lean := rng.randf_range(0.3, 0.8)
				b.obox(Vector3(cos(a) * 0.185, 1.485 - 0.03 * lean, sin(a) * 0.15 - 0.01), Vector3(0.036, 0.01, 0.14), Vector3(lean, PI * 0.5 - a, 0), Color(0.13, 0.13, 0.16).lightened(rng.randf() * 0.08), 0.0)
			b.rigid(CHEST)
		_:
			_face(b, l)
	b.rigid(HEAD)


# ------------------------------------------------------------------ what used to be people
static func _limbs(b: Body, d: Dictionary, skin: Color, arm: Array, leg: Array, rough := 0.05) -> void:
	for s in [1.0, -1.0]:
		var x: float = d.sh_w * s
		var a := ARM_L if s > 0.0 else ARM_R
		var ey: float = d.sh_h - d.ua
		var wy: float = ey - d.fa
		b.m(MB.PLASTER, 0.6)
		var rows: Array = []
		for q in arm:            # [0 wrist .. 1 elbow .. 2 shoulder, radius]
			var y: float = lerpf(wy, ey, q[0]) if q[0] <= 1.0 else lerpf(ey, d.sh_h, float(q[0]) - 1.0)
			rows.append(b.ring(y, q[1], q[1], x, 0.0, 0.95, 10, rough))
		b.loft(rows, skin)
		b.bend(a, a + 1, ey, 0.05)
		x = d.hip_w * s
		var t := THIGH_L if s > 0.0 else THIGH_R
		var ky: float = d.hip_h - d.th
		var fy: float = ky - d.shin
		rows = []
		for q in leg:
			var y: float = lerpf(fy, ky, q[0]) if q[0] <= 1.0 else lerpf(ky, d.hip_h, float(q[0]) - 1.0)
			rows.append(b.ring(y, q[1], float(q[1]) * 1.1, x, 0.0, 0.95, 10, rough))
		b.loft(rows, skin)
		b.bend(t, t + 1, ky, 0.05)


static func _claw(b: Body, w: Vector3, a: int, skin: Color, s: float, k: float, ln: float) -> void:
	b.m(MB.PLASTER, 0.6)
	b.tbox(w.x, w.y - 0.09 * k, 0.0, 0.05 * k, 0.1 * k, 0.1 * k, 0.045 * k, 0.07 * k, skin, 0.0, 0.0, 0.015 * k)
	for i in 4:
		var z := (-0.036 + i * 0.024) * k
		var p := Vector3(w.x, w.y - 0.085 * k, z)
		var q := p + Vector3(-0.012 * s * k, -ln * 0.5, z * 0.5 + 0.006)
		var r := q + Vector3(-0.02 * s * k, -ln * 0.5, z * 0.3 + 0.03)
		b.tube(p, q, 0.0115 * k, 0.01 * k, skin.darkened(0.08), 6)
		b.tube(q, r, 0.01 * k, 0.002, Color(0.16, 0.13, 0.11), 6)
	b.tube(w + Vector3(-0.02 * s * k, -0.04 * k, 0.04 * k), w + Vector3(-0.035 * s * k, -0.05 * k - ln * 0.4, 0.085 * k), 0.012 * k, 0.003, skin.darkened(0.1), 6)
	b.rigid(a + 2)


static func _bare_foot(b: Body, x: float, t: int, skin: Color, k := 1.0) -> void:
	b.m(MB.PLASTER, 0.6)
	b.tbox(x, 0.0, 0.045 * k, 0.095 * k, 0.055 * k, 0.25 * k, 0.07 * k, 0.12 * k, skin.darkened(0.12), 0.0, -0.05 * k, 0.018 * k)
	b.rigid(t + 2)


static func _mutant(b: Body, v: int) -> void:
	var d := THIN
	var skin: Color = [Color(0.56, 0.55, 0.47), Color(0.5, 0.54, 0.5), Color(0.6, 0.52, 0.46)][v]
	var rag: Color = [Color(0.34, 0.37, 0.44), Color(0.56, 0.55, 0.5), Color(0.42, 0.3, 0.25)][v]
	var pants: Color = [Color(0.25, 0.24, 0.23), Color(0.3, 0.33, 0.37), Color(0.28, 0.26, 0.2)][v]
	# body: ribs, sunken belly
	b.m(MB.PLASTER, 0.6)
	b.loft([b.ring(0.84, 0.11, 0.09), b.ring(0.93, 0.142, 0.105), b.ring(1.03, 0.118, 0.085), b.ring(1.12, 0.112, 0.08, 0, 0.005), b.ring(1.22, 0.15, 0.112), b.ring(1.33, 0.172, 0.122, 0, -0.008), b.ring(1.42, 0.165, 0.105, 0, -0.015), b.ring(1.49, 0.075, 0.07, 0, -0.005)], skin)
	b.chain([[HIPS, 0.93], [SPINE, 1.1], [CHEST, 1.26]])
	for k in 4:
		for s in [-1, 1]:
			b.pipe([Vector3(s * 0.02, 1.21 + k * 0.045, 0.118), Vector3(s * 0.1, 1.2 + k * 0.047, 0.1), Vector3(s * 0.158, 1.22 + k * 0.045, 0.02)], 0.011, skin.lightened(0.04), 5)
	b.rigid(CHEST)
	_limbs(b, d, skin, [[0.0, 0.03], [0.5, 0.043], [0.9, 0.04], [1.1, 0.04], [1.5, 0.048], [1.85, 0.058], [2.02, 0.05]], [[0.06, 0.04], [0.5, 0.052], [0.92, 0.05], [1.1, 0.055], [1.6, 0.075], [1.95, 0.08]])
	for s in [1.0, -1.0]:
		var a := ARM_L if s > 0.0 else ARM_R
		b.m(MB.PLASTER, 0.6)
		b.ellipsoid(Vector3(d.sh_w * s, d.sh_h - 0.01, -0.005), Vector3(0.06, 0.062, 0.062), skin)
		b.rigid(a)
		_claw(b, Vector3(d.sh_w * s, d.sh_h - d.ua - d.fa, 0), a, skin, s, 1.15, 0.13)
		var t := THIGH_L if s > 0.0 else THIGH_R
		# torn trousers, one leg longer than the other
		b.m(MB.FABRIC, 0.4)
		var y0 := 0.36 if (s > 0.0) == (v != 1) else 0.6
		b.loft([b.ring(y0, 0.08, 0.085, d.hip_w * s, 0, 0.9, 12, 0.12), b.ring(y0 + 0.1, 0.077, 0.082, d.hip_w * s, 0, 0.9, 12, 0.04), b.ring(0.75, 0.085, 0.095, d.hip_w * s, 0, 0.9, 12), b.ring(0.92, 0.085, 0.1, d.hip_w * s * 0.9, 0, 0.9, 12)], pants)
		b.bend(t, t + 1, d.hip_h - d.th, 0.05)
		if v == 2:
			_bare_foot(b, d.hip_w * s, t, skin)
		else:
			b.m(MB.RUBBER)
			b.tbox(d.hip_w * s, 0.0, 0.035, 0.105, 0.09, 0.27, 0.085, 0.16, Color(0.15, 0.13, 0.12), 0.0, -0.04, 0.02)
			b.rigid(t + 2)
	b.m(MB.FABRIC, 0.4)
	b.loft([b.ring(0.82, 0.125, 0.11, 0, 0, 0.85, 14, 0.03), b.ring(0.94, 0.15, 0.114, 0, 0, 0.85, 14), b.ring(1.0, 0.138, 0.102, 0, 0, 0.85, 14)], pants)
	b.rigid(HIPS)
	# what is left of a jacket, a coat, a shirt
	b.m(MB.FABRIC, 0.4)
	if v == 1:         # doctor's coat, open, to the knees
		var rows: Array = []
		for q in [[0.55, 0.2, 0.17], [0.8, 0.18, 0.15], [1.0, 0.155, 0.12], [1.2, 0.175, 0.132], [1.36, 0.192, 0.136], [1.45, 0.14, 0.1]]:
			rows.append(b.ring(q[0], q[1], q[2], 0, -0.012, 0.85, 16, 0.05))
		b.loft(rows.slice(2), rag, false)
		b.chain([[HIPS, 0.95], [SPINE, 1.1], [CHEST, 1.26]])
		b.loft(rows.slice(0, 3), rag, false)
		b.loft(rows.slice(0, 3), rag.darkened(0.3), false, true)
		b.skirt(0.97, 0.6, 0.18)
	else:
		b.loft([b.ring(1.0 if v == 0 else 1.12, 0.15, 0.115, 0, 0, 0.85, 16, 0.1), b.ring(1.14, 0.15, 0.115, 0, 0, 0.85, 16, 0.04), b.ring(1.26, 0.172, 0.135, 0, 0, 0.85, 16, 0.03), b.ring(1.38, 0.185, 0.133, 0, -0.006, 0.85, 16, 0.03), b.ring(1.46, 0.12, 0.095, 0, -0.01, 0.85, 16)], rag)
		b.chain([[HIPS, 0.95], [SPINE, 1.1], [CHEST, 1.26]])
	for s in [1.0, -1.0]:
		var a := ARM_L if s > 0.0 else ARM_R
		var y0: float = d.sh_h - (0.3 if s > 0.0 else 0.14) - 0.05 * v
		b.loft([b.ring(y0, 0.062, 0.066, d.sh_w * s, 0, 0.95, 11, 0.14), b.ring(y0 + 0.06, 0.062, 0.064, d.sh_w * s, 0, 0.95, 11, 0.04), b.ring(d.sh_h - 0.04, 0.068, 0.072, d.sh_w * s, 0, 0.95, 11), b.ring(d.sh_h + 0.045, 0.045, 0.05, d.sh_w * s * 0.96, 0, 0.95, 11)], rag)
		b.rigid(a)
	_skull(b, d.head, skin, v)


static func _skull(b: Body, y: float, skin: Color, v: int) -> void:
	var c := Vector3(0, y + 0.125, 0.01)
	b.m(MB.PLASTER, 0.65)
	b.tube(Vector3(0, y - 0.1, -0.02), c - Vector3(0, 0.05, 0.01), 0.048, 0.045, skin.darkened(0.1), 10)
	b.ellipsoid(c, Vector3(0.092, 0.118, 0.11), skin)
	b.tbox(0, c.y - 0.1, c.z + 0.045, 0.09, 0.07, 0.1, 0.125, 0.12, skin, 0.0, 0.0, 0.025)
	b.m(MB.RUBBER, 0.6)
	for s in [-1, 1]:
		b.ellipsoid(Vector3(s * 0.038, c.y + 0.004, c.z + 0.088), Vector3(0.026, 0.022, 0.022), Color(0.07, 0.05, 0.05))
		b.ball(s * 0.038, c.y + 0.003, c.z + 0.106, 0.0085, Color(1.0, 0.78, 0.3, 0.72))
	b.box(0, c.y - 0.034, c.z + 0.106, 0.022, 0.03, 0.012, Color(0.12, 0.07, 0.07))
	if v != 1:
		b.m(MB.FABRIC, 0.5)
		var rng := RandomNumberGenerator.new()
		rng.seed = v
		for k in 12:          # strands of hair
			var a := rng.randf_range(0.6, 5.7)
			b.obox(c + Vector3(sin(a) * 0.09, 0.06, cos(a) * 0.1 - 0.01), Vector3(0.02, 0.12, 0.012), Vector3(0.5, a, 0), Color(0.17, 0.14, 0.12), 0.0)
	b.rigid(HEAD)
	b.m(MB.RUBBER, 0.6)          # the open mouth, jaw
	b.box(0, c.y - 0.085, c.z + 0.085, 0.07, 0.04, 0.04, Color(0.16, 0.04, 0.04), 0.006)
	b.m(MB.PLASTER, 0.65)
	b.tbox(0, c.y - 0.125, c.z + 0.05, 0.07, 0.045, 0.09, 0.095, 0.11, skin.darkened(0.05), 0.0, 0.0, 0.016)
	for k in 4:
		b.box(-0.03 + k * 0.02, c.y - 0.082, c.z + 0.098, 0.012, 0.02, 0.01, Color(0.72, 0.66, 0.5), 0.0)
	b.rigid(JAW)


static func _screamer(b: Body) -> void:
	var d := TALL
	var skin := Color(0.66, 0.63, 0.6)
	b.m(MB.PLASTER, 0.62)
	b.loft([b.ring(1.02, 0.09, 0.08), b.ring(1.12, 0.125, 0.092), b.ring(1.24, 0.095, 0.07), b.ring(1.36, 0.09, 0.066, 0, 0.006), b.ring(1.5, 0.14, 0.12), b.ring(1.62, 0.17, 0.142, 0, -0.005), b.ring(1.72, 0.158, 0.11, 0, -0.015), b.ring(1.8, 0.06, 0.06, 0, -0.005)], skin)
	b.chain([[HIPS, 1.12], [SPINE, 1.31], [CHEST, 1.52]])
	for k in 6:
		for s in [-1, 1]:
			b.pipe([Vector3(s * 0.012, 1.46 + k * 0.043, 0.128), Vector3(s * 0.09, 1.445 + k * 0.046, 0.118), Vector3(s * 0.155, 1.47 + k * 0.044, 0.02)], 0.012, skin.lightened(0.05), 5)
	for k in 7:         # spine
		b.ball(0, 1.42 + k * 0.05, -0.13 + absf(k - 3) * 0.008, 0.02, skin.lightened(0.04))
	b.rigid(CHEST)
	_limbs(b, d, skin, [[0.0, 0.026], [0.4, 0.037], [0.9, 0.036], [1.1, 0.037], [1.5, 0.042], [1.85, 0.052], [2.02, 0.045]], [[0.05, 0.034], [0.5, 0.046], [0.92, 0.046], [1.1, 0.05], [1.6, 0.064], [1.95, 0.07]], 0.06)
	for s in [1.0, -1.0]:
		var a := ARM_L if s > 0.0 else ARM_R
		b.m(MB.PLASTER, 0.62)
		b.ellipsoid(Vector3(d.sh_w * s, d.sh_h - 0.01, -0.005), Vector3(0.052, 0.056, 0.056), skin)
		b.rigid(a)
		_claw(b, Vector3(d.sh_w * s, d.sh_h - d.ua - d.fa, 0), a, skin, s, 1.15, 0.2)
		_bare_foot(b, d.hip_w * s, THIGH_L if s > 0.0 else THIGH_R, skin)
	# hospital gown in shreds
	b.m(MB.FABRIC, 0.4)
	var gown := Color(0.5, 0.58, 0.58)
	var rows := [b.ring(0.7, 0.16, 0.15, 0, 0, 0.9, 16, 0.12), b.ring(0.9, 0.15, 0.135, 0, 0, 0.9, 16, 0.05), b.ring(1.12, 0.142, 0.11, 0, 0, 0.9, 16, 0.02)]
	b.loft(rows, gown, false)
	b.loft(rows, gown.darkened(0.35), false, true)
	b.skirt(1.1, 0.75, 0.16)
	b.loft([b.ring(1.12, 0.142, 0.11, 0, 0, 0.9, 16, 0.02), b.ring(1.26, 0.118, 0.092, 0, 0, 0.9, 16, 0.03), b.ring(1.4, 0.125, 0.1, 0, 0, 0.9, 16, 0.1)], gown, false)
	b.chain([[HIPS, 1.12], [SPINE, 1.31], [CHEST, 1.52]])
	# no eyes; a mouth that reaches to the chest
	var y: float = d.head
	b.m(MB.PLASTER, 0.65)
	b.tube(Vector3(0, y - 0.12, -0.02), Vector3(0, y + 0.06, 0), 0.045, 0.045, skin.darkened(0.1), 10)
	b.ellipsoid(Vector3(0, y + 0.15, 0.0), Vector3(0.094, 0.135, 0.115), skin)
	for s in [-1, 1]:
		b.ellipsoid(Vector3(s * 0.04, y + 0.16, 0.088), Vector3(0.026, 0.02, 0.018), skin.darkened(0.3))
	b.m(MB.RUBBER, 0.7)
	b.ellipsoid(Vector3(0, y + 0.05, 0.075), Vector3(0.056, 0.085, 0.045), Color(0.2, 0.03, 0.03))
	b.m(MB.PLASTER, 0.7)
	for k in 6:
		b.tube(Vector3(-0.04 + k * 0.016, y + 0.105, 0.1), Vector3(-0.04 + k * 0.016, y + 0.07, 0.104), 0.006, 0.001, Color(0.78, 0.72, 0.56), 5)
	b.rigid(HEAD)
	b.m(MB.PLASTER, 0.65)
	b.tbox(0, y - 0.05, 0.06, 0.07, 0.06, 0.1, 0.11, 0.13, skin.darkened(0.06), 0.0, 0.0, 0.02)
	for k in 6:
		b.tube(Vector3(-0.04 + k * 0.016, y + 0.0, 0.11), Vector3(-0.04 + k * 0.016, y + 0.035, 0.112), 0.006, 0.001, Color(0.78, 0.72, 0.56), 5)
	b.rigid(JAW)


static func _brute(b: Body) -> void:
	var d := HUGE
	var skin := Color(0.5, 0.42, 0.38)
	b.m(MB.PLASTER, 0.55)
	b.loft([b.ring(0.88, 0.24, 0.19), b.ring(1.02, 0.31, 0.25, 0, 0.02), b.ring(1.18, 0.33, 0.28, 0, 0.04), b.ring(1.34, 0.35, 0.28, 0, 0.03), b.ring(1.54, 0.44, 0.31, 0, 0.0), b.ring(1.74, 0.5, 0.32, 0, -0.04), b.ring(1.92, 0.43, 0.27, 0, -0.06), b.ring(2.04, 0.22, 0.18, 0, -0.03)], skin)
	b.chain([[HIPS, 1.02], [SPINE, 1.3], [CHEST, 1.6]])
	b.ellipsoid(Vector3(0, 1.93, -0.16), Vector3(0.36, 0.2, 0.22), skin.darkened(0.05))        # hump
	for s in [-1, 1]:
		b.ellipsoid(Vector3(s * 0.19, 1.68, 0.24), Vector3(0.2, 0.14, 0.1), skin.lightened(0.03))
	b.m(MB.RUBBER, 0.6)
	for k in 6:            # sores that glow faintly
		var a := k * 1.7
		b.ball(sin(a) * 0.26, 1.86 + cos(a) * 0.1, -0.3 + absf(sin(a)) * 0.07, 0.045, Color(0.95, 0.5, 0.18, 0.72), 0.7)
	b.rigid(CHEST)
	_limbs(b, d, skin, [[-0.02, 0.12], [0.3, 0.155], [0.75, 0.14], [1.0, 0.125], [1.25, 0.14], [1.6, 0.17], [1.9, 0.185], [2.06, 0.13]], [[0.05, 0.1], [0.4, 0.125], [0.9, 0.12], [1.1, 0.13], [1.5, 0.17], [1.95, 0.19]], 0.04)
	for s in [1.0, -1.0]:
		var a := ARM_L if s > 0.0 else ARM_R
		var t := THIGH_L if s > 0.0 else THIGH_R
		b.m(MB.PLASTER, 0.55)
		b.ellipsoid(Vector3(d.sh_w * s, d.sh_h - 0.02, -0.01), Vector3(0.21, 0.2, 0.21), skin)
		b.rigid(a)
		_fist(b, Vector3(d.sh_w * s, d.sh_h - d.ua - d.fa, 0), a, skin.darkened(0.1), s, 2.7)
		_bare_foot(b, d.hip_w * s, t, skin, 1.7)
		b.m(MB.FABRIC, 0.4)
		b.loft([b.ring(0.42, 0.16, 0.175, d.hip_w * s, 0, 0.9, 12, 0.1), b.ring(0.55, 0.155, 0.17, d.hip_w * s, 0, 0.9, 12), b.ring(0.8, 0.19, 0.205, d.hip_w * s, 0, 0.9, 12), b.ring(1.0, 0.18, 0.21, d.hip_w * s * 0.85, 0, 0.9, 12)], Color(0.28, 0.3, 0.32))
		b.bend(t, t + 1, d.hip_h - d.th, 0.07)
	b.m(MB.FABRIC, 0.4)
	b.loft([b.ring(0.86, 0.27, 0.22, 0, 0, 0.85, 16, 0.03), b.ring(1.02, 0.325, 0.265, 0, 0.02, 0.85, 16), b.ring(1.12, 0.335, 0.28, 0, 0.03, 0.85, 16)], Color(0.28, 0.3, 0.32))
	b.m(MB.RUBBER)
	b.loft([b.ring(1.08, 0.342, 0.288, 0, 0.03, 0.85, 16), b.ring(1.15, 0.345, 0.292, 0, 0.032, 0.85, 16)], Color(0.24, 0.17, 0.12))
	b.rigid(HIPS)
	# a torn work vest, a chain
	b.m(MB.FABRIC, 0.5)
	for s in [-1, 1]:
		b.tbox(s * 0.33, 1.42, 0.02, 0.22, 0.4, 0.6, 0.2, 0.54, Color(0.62, 0.35, 0.13), s * 0.06, -0.03, 0.03)
	b.m(MB.PAINT, 0.6, 0.5)
	for k in 12:
		var t := k / 11.0
		b.obox(Vector3(lerpf(-0.4, 0.36, t), lerpf(1.95, 1.4, t), 0.27 + sin(t * PI) * 0.09), Vector3(0.05, 0.03, 0.075), Vector3(0, PI * 0.5 + 0.4, 0.62 + (k % 2) * 1.4), Color(0.4, 0.38, 0.36), 0.006)
	b.rigid(CHEST)
	# small head, sunk between the shoulders
	var y: float = d.head
	var c := Vector3(0, y + 0.1, 0.12)
	b.m(MB.PLASTER, 0.6)
	b.ellipsoid(c, Vector3(0.12, 0.14, 0.14), skin.lightened(0.04))
	b.tbox(0, c.y + 0.02, c.z + 0.1, 0.2, 0.05, 0.08, 0.17, 0.07, skin.darkened(0.12), 0.0, 0.0, 0.02)
	b.m(MB.RUBBER, 0.6)
	for s in [-1, 1]:
		b.ball(s * 0.05, c.y + 0.004, c.z + 0.12, 0.018, Color(1.0, 0.45, 0.12, 0.72))
	b.rigid(HEAD)
	b.m(MB.PLASTER, 0.6)
	b.tbox(0, c.y - 0.16, c.z + 0.05, 0.16, 0.1, 0.15, 0.2, 0.18, skin.darkened(0.04), 0.0, 0.0, 0.03)
	for s in [-1, 1]:
		b.tube(Vector3(s * 0.06, c.y - 0.08, c.z + 0.14), Vector3(s * 0.066, c.y - 0.01, c.z + 0.16), 0.014, 0.003, Color(0.75, 0.68, 0.5), 6)
	b.rigid(JAW)
