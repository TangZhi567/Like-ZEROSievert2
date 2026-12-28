class_name Beast3D
extends Node3D
## The hound: a skinned body on four legs, moved by code like Rig3D. Walks, trots and gallops at the speed it really has
## (paws stay where they are set down), crouches before it jumps, snaps, sniffs about, and falls over when it dies.

enum { PELV, MID, CHEST, NECK, HEAD, JAW, TAIL1, TAIL2, FL, FL2, FL3, FR, FR2, FR3, HL, HL2, HL3, HR, HR2, HR3, BONES }

const ZF := 0.27          # front legs, hind legs (z), half widths
const ZH := -0.34
const WF := 0.1
const WH := 0.095
const HF := 0.56          # shoulder and hip joints (y)
const HH := 0.59
const LF := [0.24, 0.26, 0.13]       # upper, lower, foot
const LH := [0.26, 0.27, 0.18]

# ---- what it is told
var vel := Vector2.ZERO
var face := 0.0
var act := ""
var act_t := 0.0
var seen := 1.0

# ---- parts
var sk := Skeleton3D.new()
var mi := MeshInstance3D.new()
var rest := PackedVector3Array()
var kind := "hound"

# ---- memory
var yaw := 0.0
var spd := 0.0
var ph := 0.0
var t := 0.0
var fresh := true
var low := 0.0
var stepped := false
var foot_w := Vector3.ZERO
var head_w := Vector3.ZERO
var chest_w := Vector3.ZERO
var muzzle := Vector3.ZERO
var turn := 0.0
var dead := false
var still := false
var hurry := 0           # steps of an unseen fall still to be worked out
var fall_t := 0.0
var solid := Callable()
var rp := PackedVector3Array()
var ro := PackedVector3Array()
var links: Array = []

static var _mesh: ArrayMesh


static func rests() -> PackedVector3Array:
	var r := PackedVector3Array()
	r.resize(BONES)
	r[PELV] = Vector3(0, 0.6, ZH)
	r[MID] = Vector3(0, 0.62, -0.05)
	r[CHEST] = Vector3(0, 0.6, ZF)
	r[NECK] = Vector3(0, 0.68, 0.4)
	r[HEAD] = Vector3(0, 0.82, 0.57)
	r[JAW] = Vector3(0, 0.785, 0.6)
	r[TAIL1] = Vector3(0, 0.66, -0.47)
	r[TAIL2] = Vector3(0, 0.6, -0.68)
	for i in 4:
		var front := i < 2
		var b: int = [FL, FR, HL, HR][i]
		var x := (WF if front else WH) * (1.0 if i % 2 == 0 else -1.0)
		var l: Array = LF if front else LH
		var y := HF if front else HH
		for k in 3:
			r[b + k] = Vector3(x, y, ZF if front else ZH)
			y -= l[k]
	return r


class Hide:
	extends People3D.Body

	## Ring around the trunk at depth z: centre height y, half width w, half height h.
	func hoop(z: float, y: float, w: float, h: float, rough := 0.04, seg := 14) -> Array:
		var out: Array = []
		for k in seg:
			var a := TAU * k / seg
			var r := 1.0 + rough * sin(k * 2.4 + z * 37.0)
			out.append(Vector3(cos(a) * w * r, y + sin(a) * h * r, z))
		return out

	## Trunk: bones in a row from back to front.
	func chain_z(row: Array) -> void:
		for i in range(bn.size() / 4, v.size()):
			var z := v[i].z
			var k := 0
			while k < row.size() - 1 and z > row[k + 1][1]:
				k += 1
			if k == row.size() - 1 or z <= row[k][1]:
				_add(row[k][0], row[k][0], 0.0)
			else:
				_add(row[k][0], row[k + 1][0], smoothstep(row[k][1], row[k + 1][1], z))


static func body_mesh() -> ArrayMesh:
	if _mesh:
		return _mesh
	var b := Hide.new()
	var skin := Color(0.5, 0.36, 0.31)
	var dark := Color(0.3, 0.21, 0.19)
	var bone := Color(0.78, 0.73, 0.62)
	var sore := Color(0.45, 0.13, 0.11)
	b.bevel = 0.008
	b.m(MB.PLASTER, 0.6)
	b.loft([b.hoop(-0.5, 0.63, 0.05, 0.06), b.hoop(-0.45, 0.62, 0.1, 0.115), b.hoop(-0.34, 0.61, 0.128, 0.14), b.hoop(-0.2, 0.62, 0.112, 0.118), b.hoop(-0.06, 0.61, 0.11, 0.122),
		b.hoop(0.08, 0.585, 0.134, 0.165), b.hoop(0.2, 0.575, 0.148, 0.19), b.hoop(0.32, 0.585, 0.138, 0.175), b.hoop(0.42, 0.63, 0.095, 0.12)], skin)
	b.chain_z([[PELV, -0.34], [MID, -0.05], [CHEST, 0.24]])
	for k in 5:          # ribs under the skin
		for s in [-1, 1]:
			var z := -0.02 + k * 0.062
			var w := 0.112 + 0.008 * k
			b.pipe([Vector3(s * 0.05, 0.725, z - 0.02), Vector3(s * (w + 0.016), 0.63, z), Vector3(s * (w + 0.01), 0.52, z + 0.02), Vector3(s * 0.05, 0.44, z + 0.03)], 0.012, skin.lightened(0.07), 5)
	b.rigid(CHEST)
	b.ellipsoid(Vector3(0.1, 0.66, -0.3), Vector3(0.045, 0.06, 0.08), sore)      # open sore on the flank
	b.rigid(PELV)
	# neck with a mane
	b.loft([b.hoop(0.33, 0.62, 0.1, 0.13), b.hoop(0.42, 0.7, 0.084, 0.105), b.hoop(0.52, 0.785, 0.074, 0.086), b.hoop(0.6, 0.83, 0.066, 0.074)], skin.darkened(0.06))
	b.chain_z([[CHEST, 0.34], [NECK, 0.44], [HEAD, 0.6]])
	# spine: bone spikes breaking through the hide
	b.m(MB.PLASTER, 0.7)
	for q in [[-0.4, 0.735, 0.08, PELV], [-0.28, 0.74, 0.1, PELV], [-0.14, 0.73, 0.11, MID], [0.0, 0.725, 0.13, MID], [0.13, 0.745, 0.15, CHEST], [0.25, 0.76, 0.14, CHEST]]:
		b.tube(Vector3(0, q[1] - 0.03, q[0]), Vector3(0, float(q[1]) + float(q[2]) * 0.8, float(q[0]) - float(q[2]) * 0.55), 0.024, 0.002, bone, 7)
		b.rigid(q[3])
	b.m(MB.NEEDLES, 0.35)
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	for k in 30:
		var u := rng.randf()
		var a := rng.randf_range(-1.1, 1.1)
		var at := Vector3(sin(a) * lerpf(0.11, 0.075, u), lerpf(0.7, 0.86, u) + cos(a) * 0.035, lerpf(0.3, 0.52, u))
		b.obox(at, Vector3(0.02, 0.012, 0.11), Vector3(-0.5 + rng.randf_range(-0.2, 0.3), sin(a) * -0.6, a * 0.6), dark.lightened(rng.randf() * 0.08), 0.0)
		b.rigid(NECK if u > 0.3 else CHEST)
	# head: long muzzle, exposed teeth, torn ears
	b.m(MB.PLASTER, 0.6)
	b.ellipsoid(Vector3(0, 0.835, 0.63), Vector3(0.078, 0.076, 0.095), skin)
	b.loft([b.hoop(0.64, 0.815, 0.066, 0.05, 0.0, 10), b.hoop(0.74, 0.805, 0.046, 0.036, 0.0, 10), b.hoop(0.83, 0.795, 0.036, 0.027, 0.0, 10), b.hoop(0.855, 0.792, 0.022, 0.018, 0.0, 10)], skin.darkened(0.1))
	b.m(MB.RUBBER, 0.8)
	b.ellipsoid(Vector3(0, 0.806, 0.858), Vector3(0.02, 0.016, 0.014), Color(0.08, 0.06, 0.06))
	b.m(MB.PLASTER, 0.7)
	for s in [-1, 1]:
		for k in 5:
			b.tube(Vector3(s * (0.043 - k * 0.003), 0.782, 0.71 + k * 0.03), Vector3(s * (0.042 - k * 0.003), 0.752 if k != 3 else 0.738, 0.714 + k * 0.03), 0.0065, 0.001, bone.lightened(0.15), 5)
		b.tbox(s * 0.056, 0.885, 0.585, 0.05, 0.1 if s > 0 else 0.055, 0.022, 0.008, 0.008, dark, s * 0.02, -0.035, 0.004)
		b.box(s * 0.045, 0.856, 0.676, 0.04, 0.014, 0.05, skin.darkened(0.35), 0.005)
	b.m(MB.RUBBER, 0.8)
	for s in [-1, 1]:
		b.ball(s * 0.05, 0.846, 0.69, 0.0135, Color(1.0, 0.2, 0.1, 0.72))
	b.rigid(HEAD)
	b.m(MB.PLASTER, 0.6)
	b.loft([b.hoop(0.62, 0.775, 0.054, 0.026, 0.0, 10), b.hoop(0.74, 0.762, 0.038, 0.018, 0.0, 10), b.hoop(0.825, 0.758, 0.028, 0.014, 0.0, 10)], dark)
	b.m(MB.PLASTER, 0.7)
	for s in [-1, 1]:
		for k in 4:
			b.tube(Vector3(s * (0.036 - k * 0.003), 0.766, 0.725 + k * 0.03), Vector3(s * (0.037 - k * 0.003), 0.796, 0.728 + k * 0.03), 0.006, 0.001, bone.lightened(0.15), 5)
	b.rigid(JAW)
	# tail
	b.m(MB.PLASTER, 0.6)
	b.loft([b.hoop(-0.9, 0.56, 0.008, 0.008, 0.0, 8), b.hoop(-0.78, 0.585, 0.014, 0.014, 0.0, 8), b.hoop(-0.62, 0.62, 0.02, 0.02, 0.0, 8), b.hoop(-0.46, 0.66, 0.03, 0.032, 0.0, 8)], dark)
	b.chain_z([[TAIL2, -0.72], [TAIL1, -0.6], [PELV, -0.46]])
	# legs, hanging straight down
	var r := rests()
	for i in 4:
		var front := i < 2
		var b0: int = [FL, FR, HL, HR][i]
		var o := r[b0]
		var y1 := r[b0 + 1].y
		var y2 := r[b0 + 2].y
		var y3: float = y2 - (LF[2] if front else LH[2])
		var s := 1.0 if i % 2 == 0 else -1.0
		b.m(MB.PLASTER, 0.6)
		b.ellipsoid(o + Vector3(-0.005 * s, -0.02, 0), Vector3(0.056, 0.11, 0.08) if front else Vector3(0.058, 0.12, 0.1), skin)
		b.rigid(b0)
		var up := [[y1 - 0.0, 0.035, 0.038], [y1 + 0.07, 0.044, 0.056], [o.y - 0.08, 0.052, 0.07], [o.y + 0.02, 0.046, 0.06]] if front else [[y1, 0.036, 0.04], [y1 + 0.08, 0.048, 0.066], [o.y - 0.09, 0.058, 0.088], [o.y + 0.02, 0.05, 0.07]]
		var dn := [[y2 - 0.005, 0.021, 0.024], [y2 + 0.05, 0.02, 0.023], [y1 - 0.07, 0.029, 0.034], [y1 + 0.002, 0.035, 0.038]] if front else [[y2 - 0.005, 0.02, 0.026], [y2 + 0.05, 0.02, 0.025], [y1 - 0.08, 0.034, 0.042], [y1 + 0.002, 0.036, 0.04]]
		var rows: Array = []
		for q in dn + up.slice(1):
			rows.append(b.ring(q[0], q[1], q[2], o.x, o.z, 0.95, 9, 0.05))
		b.loft(rows, skin.darkened(0.03))
		b.bend(b0, b0 + 1, y1, 0.04)
		b.loft([b.ring(y3 + 0.03, 0.02, 0.022, o.x, o.z, 0.95, 9), b.ring(y2 - 0.02, 0.021, 0.025, o.x, o.z, 0.95, 9), b.ring(y2 + 0.012, 0.022, 0.027, o.x, o.z, 0.95, 9)], dark.lightened(0.06))
		b.rigid(b0 + 2)
		b.tbox(o.x, y3 - 0.005, o.z + 0.025, 0.066, 0.042, 0.105, 0.05, 0.06, dark, 0.0, -0.012, 0.012)
		b.m(MB.PLASTER, 0.7)
		for k in 3:
			b.tube(Vector3(o.x + (k - 1) * 0.02, y3 + 0.014, o.z + 0.07), Vector3(o.x + (k - 1) * 0.023, y3 + 0.002, o.z + 0.105), 0.0075, 0.001, Color(0.14, 0.12, 0.1), 5)
		b.rigid(b0 + 2)
	_mesh = b.commit()
	return _mesh


func setup(_kind := "hound") -> void:
	rest = rests()
	for i in BONES:
		sk.add_bone("b%d" % i)
		sk.set_bone_rest(i, Transform3D(Basis.IDENTITY, rest[i]))
		sk.set_bone_pose(i, Transform3D(Basis.IDENTITY, rest[i]))
	add_child(sk)
	sk.add_child(mi)
	mi.mesh = body_mesh()
	mi.skin = sk.create_skin_from_rest_transforms()
	mi.skeleton = NodePath("..")
	mi.material_override = Mats.prop({"own": 1.0, "out": 0.0, "wear": 0.4, "line": 0.013, "fill": Rig3D.FILL})
	mi.custom_aabb = AABB(Vector3(-1.3, -0.3, -1.4), Vector3(2.6, 1.9, 2.8))


func feed(a: Hound) -> void:
	vel = a.velocity / 16.0
	face = atan2(a.aim_dir.x, a.aim_dir.y)
	act_t = a.state_t
	match a.state:
		Hound.S.CHASE:
			act = "chase"
		Hound.S.WINDUP:
			act = "windup"
		Hound.S.LUNGE:
			act = "lunge"
		Hound.S.RECOVER:
			act = "recover"
		_:
			act = ""


func _bone(b: int, bs: Basis, at: Vector3) -> void:
	sk.set_bone_pose(b, Transform3D(bs, at))


static func _look(dir: Vector3, up := Vector3.UP) -> Basis:      # z along dir
	var z := dir.normalized()
	var x := up.cross(z).normalized()
	return Basis(x, z.cross(x), z)


func update(dt: float) -> void:
	if dead:
		if not still:
			_fall(dt)
		return
	if fresh:
		fresh = false
		yaw = face
		ph = randf()
		t = randf() * 20.0
	t += dt
	stepped = false
	spd = lerpf(spd, vel.length(), Rig3D._k(12.0, dt))
	var dy := wrapf(face - yaw, -PI, PI)
	yaw += dy * Rig3D._k(9.0, dt)
	turn = lerpf(turn, clampf(dy, -1.0, 1.0), Rig3D._k(8.0, dt))
	rotation.y = yaw
	var v := spd
	var w := smoothstep(0.1, 0.6, v)
	var g := smoothstep(3.8, 5.6, v)
	var cad := lerpf(1.0, 1.9, smoothstep(0.3, 3.4, v)) if v < 4.0 else lerpf(2.1, 3.1, smoothstep(4.0, 14.0, v))
	var duty := lerpf(clampf(0.62 - 0.06 * v, 0.4, 0.62), 0.28, g)
	var ln := minf(v * duty / cad, 0.95)
	var last := ph
	ph = fposmod(ph + cad * dt, 1.0)
	var m := Rig3D._rot2(vel.normalized() if vel.length() > 0.1 else Vector2(sin(yaw), cos(yaw)), yaw)
	var sniff := smoothstep(0.55, 0.8, sin(t * 0.37)) * (1.0 - w) if act == "" else 0.0
	var want := 0.0
	var ext := 0.0
	var jaw := 0.08 + 0.06 * sin(t * 4.0)
	var head := Vector2(0.1, 0.0)           # forward, up
	match act:
		"chase":
			jaw = 0.3 + 0.12 * sin(t * 11.0)
			head = Vector2(0.16, -0.12)
		"windup":
			want = 0.15
			jaw = 0.5
			head = Vector2(0.02, -0.22)
		"lunge":
			ext = sin(clampf(act_t / 0.22, 0.0, 1.0) * PI * 0.5)
			jaw = 0.75 * (1.0 - smoothstep(0.1, 0.2, act_t))
			head = Vector2(0.24, 0.02)
		"recover":
			head = Vector2(0.08, 0.06)
	low = lerpf(low, want, Rig3D._k(16.0, dt))
	var gal := sin(ph * TAU + 0.6)
	var bob := (0.012 * cos(ph * TAU * 2.0) * (1.0 - g) + 0.05 * gal * g) * w + 0.004 * sin(t * 2.2)
	var pitch := 0.11 * cos(ph * TAU + 0.9) * g - 0.22 * ext + low * 0.9
	var flex := 0.3 * sin(ph * TAU - 0.4) * g * (1.0 - ext)
	var y0 := -0.045 * (1.0 - g) - low + bob + ext * 0.16
	var bb := Basis.from_euler(Vector3(pitch, 0, -turn * 0.12 * w))
	var mid := Vector3(0, rest[MID].y + y0, rest[MID].z)
	var pb := bb * Basis.from_euler(Vector3(flex - 0.02, -turn * 0.28, 0))
	var cb := bb * Basis.from_euler(Vector3(-flex * 0.7, turn * 0.3, 0))
	var pel := mid + bb * Vector3(0, 0.02 * flex, 0) + pb * (rest[PELV] - rest[MID])
	var che := mid + cb * (rest[CHEST] - rest[MID])
	_bone(PELV, pb, pel)
	_bone(MID, bb, mid)
	_bone(CHEST, cb, che)
	# neck and head: balanced against the trunk, looking ahead
	var np := che + cb * (rest[NECK] - rest[CHEST])
	var hdir := Vector3(sin(turn * 0.5 + 0.35 * sin(t * 0.5) * (1.0 - w)), 0.55 + head.y * 2.6 - sniff * 1.75 - 0.5 * g, 1.0 + head.x)
	var nd := hdir.normalized()
	var nl := (rest[HEAD] - rest[NECK]).length()
	var hp := np + nd * nl
	if act == "":
		hp.y = maxf(hp.y, 0.2)
	# the neck mesh runs up and forward in the rest pose
	var rd := (rest[HEAD] - rest[NECK]).normalized()
	_bone(NECK, _look(nd) * _look(rd).inverse(), np)
	var hb := Basis.from_euler(Vector3(0.12 + sniff * 0.75 + low * 0.5 + ext * -0.2, turn * 0.6 + 0.3 * sin(t * 0.5) * (1.0 - w), 0.1 * sin(t * 0.9)))
	_bone(HEAD, hb, hp)
	_bone(JAW, hb * Basis(Vector3.RIGHT, jaw), hp + hb * (rest[JAW] - rest[HEAD]))
	# tail
	var tp := pel + pb * (rest[TAIL1] - rest[PELV])
	var wag := sin(t * (7.0 if act == "chase" else 1.6)) * 0.25
	var tb := pb * Basis.from_euler(Vector3(-0.2 + 0.5 * g + low * 2.0, wag - turn * 0.5, 0))
	_bone(TAIL1, tb, tp)
	_bone(TAIL2, tb * Basis.from_euler(Vector3(-0.25 + 0.2 * g, wag * 1.4, 0)), tp + tb * (rest[TAIL2] - rest[TAIL1]))
	# legs
	var walk := [0.0, 0.5, 0.75, 0.25]
	var trot := [0.5, 1.0, 1.0, 0.5]
	var gall := [0.46, 0.58, 0.96, 1.08]
	var tk := smoothstep(0.9, 1.8, v)
	for i in 4:
		var front := i < 2
		var b0: int = [FL, FR, HL, HR][i]
		var s := 1.0 if i % 2 == 0 else -1.0
		var off := lerpf(lerpf(walk[i], trot[i], tk), gall[i], g)
		var p := fposmod(ph + off, 1.0)
		var q := fposmod(last + off, 1.0)
		var landed := q > p and w > 0.3
		var along := 0.0
		var up := 0.0
		var bendf := 0.0
		if p < duty:
			along = lerpf(0.5, -0.5, p / duty) * ln
			bendf = smoothstep(0.7, 1.0, p / duty) * 0.5
		else:
			var u := (p - duty) / (1.0 - duty)
			along = lerpf(-0.5, 0.5, u * u * (3.0 - 2.0 * u)) * ln
			up = sin(PI * pow(u, 0.8)) * (0.06 + 0.016 * v)
			bendf = 0.5 * (1.0 - u) + sin(PI * u) * 0.75
		var zz := ZF if front else ZH
		var x := (WF if front else WH) * s * lerpf(1.0, 0.75, g)
		var foot := Vector3(x + m.x * along * w, 0.02 + up * w, zz + (0.02 if front else -0.03) + m.y * along * w)
		if act == "windup":
			foot.z += 0.07 if front else 0.05
		if ext > 0.0:            # in the air: front paws reach, hind legs trail
			foot = foot.lerp(Vector3(x * 1.1, 0.34 if front else 0.2, zz + (0.42 if front else -0.36)), ext)
			bendf = lerpf(bendf, 0.2, ext)
		var j := (che + cb * (rest[b0] - rest[CHEST])) if front else (pel + pb * (rest[b0] - rest[PELV]))
		_leg(b0, j, foot, front, bendf * w)
		if landed:
			stepped = true
			foot_w = global_transform * Vector3(foot.x, 0, foot.z)
	head_w = global_transform * (hp + hb * Vector3(0, 0.02, 0.1))
	chest_w = global_transform * che
	muzzle = head_w


func _leg(b0: int, j: Vector3, foot: Vector3, front: bool, bendf: float) -> void:
	var l: Array = LF if front else LH
	# the foot stands almost upright in front, slanted behind; it folds back when lifted
	var lean := (0.12 + bendf * 1.2) if front else (-0.42 - bendf * 0.15 + bendf * 0.9)
	var fd := Vector3(0, -cos(lean), sin(lean) * (-1.0 if front else -1.0))
	if not front:
		fd = Vector3(0, -cos(0.42 + bendf * 0.55), sin(0.42 - bendf * 0.9))
	else:
		fd = Vector3(0, -cos(bendf * 1.1), -sin(bendf * 1.1))
	var hock: Vector3 = foot - fd * float(l[2])
	var la: float = l[0]
	var lb: float = l[1]
	var v := hock - j
	var d := clampf(v.length(), absf(la - lb) + 0.02, (la + lb) * 0.998)
	var dir := v.normalized()
	var pole := Vector3(0, 0, -1.0 if front else 1.0)
	var perp := (pole - dir * pole.dot(dir)).normalized()
	var ca := clampf((la * la + d * d - lb * lb) / (2.0 * la * d), -1.0, 1.0)
	var e := j + dir * la * ca + perp * la * sqrt(1.0 - ca * ca)
	var h := j + dir * d
	_bone(b0, _seg(e - j), j)
	_bone(b0 + 1, _seg(h - e), e)
	_bone(b0 + 2, _seg(fd), h)


static func _seg(dir: Vector3) -> Basis:
	var y := -dir.normalized()
	var x := (Vector3.RIGHT - y * y.x).normalized()
	return Basis(x, y, x.cross(y))


# ------------------------------------------------------------------ death
func die(push: Vector2, quick := false) -> void:
	if dead:
		return
	dead = true
	still = false
	fall_t = 0.0
	var tr := global_transform
	var pel := sk.get_bone_pose(PELV)
	var che := sk.get_bone_pose(CHEST)
	var loc := [[PELV, Vector3(WH, HH, ZH)], [PELV, Vector3(-WH, HH, ZH)], [CHEST, Vector3(WF, HF, ZF)], [CHEST, Vector3(-WF, HF, ZF)],
		[PELV, Vector3(0, 0.73, -0.3)], [CHEST, Vector3(0, 0.76, 0.24)], [CHEST, Vector3(0, 0.38, 0.22)], [PELV, Vector3(0, 0.47, -0.3)], [HEAD, Vector3(0, 0.82, 0.72)]]
	rp.resize(17)
	ro.resize(17)
	var rq: Array = []
	for i in 9:
		rq.append(loc[i][1])
		var bp := pel if loc[i][0] == PELV else (che if loc[i][0] == CHEST else sk.get_bone_pose(HEAD))
		rp[i] = tr * (bp * ((loc[i][1] as Vector3) - rest[loc[i][0]]))
	for i in 4:
		var b0: int = [FL, FR, HL, HR][i]
		rp[9 + i * 2] = tr * sk.get_bone_pose_position(b0 + 1)
		var f := sk.get_bone_pose(b0 + 2)
		rp[10 + i * 2] = tr * (f * Vector3(0, -(LF[2] if i < 2 else LH[2]), 0))
	links = []
	for i in 8:
		for k in range(i + 1, 8):
			links.append([i, k, (rq[i] as Vector3).distance_to(rq[k])])
	for k in [5, 2, 3]:
		links.append([8, k, (rq[8] as Vector3).distance_to(rq[k])])
	for i in 4:
		var j: int = [2, 3, 0, 1][i]
		var l: Array = LF if i < 2 else LH
		links.append([j, 9 + i * 2, l[0]])
		links.append([9 + i * 2, 10 + i * 2, float(l[1]) + float(l[2]) * 0.9])
	var p3 := Vector3(push.x, 0, push.y)
	var v3 := Vector3(vel.x, 0, vel.y)
	var side := (tr.basis.x * (1.0 if p3.dot(tr.basis.x) + randf_range(-0.5, 0.5) > 0.0 else -1.0))
	for i in 17:
		var hi := clampf(rp[i].y / 0.75, 0.0, 1.1)
		var v := v3 * 0.75 + p3 * hi + side * (hi - 0.35) * 2.6 + Vector3(0, randf_range(0.2, 0.7) * hi, 0)
		ro[i] = rp[i] - v / 60.0
	if quick:
		hurry = 80


func _fall(dt: float) -> void:
	if hurry > 0:
		var m := hurry if visible else mini(hurry, 5)
		for i in m:
			_sim()
		hurry -= m
		if hurry <= 0:
			_lay()
			still = true
		return
	fall_t += dt
	for i in clampi(int(round(dt * 60.0)), 1, 4):
		_sim()
	_lay()
	if fall_t > 2.6:
		still = true


func _sim() -> void:
	for i in 17:
		var v: Vector3 = (rp[i] - ro[i]) * 0.985
		ro[i] = rp[i]
		var q := rp[i] + v + Vector3(0, -9.8 / 3600.0, 0)
		var lo: float = 0.085 if i < 4 else (0.06 if i < 9 else 0.035)
		if q.y < lo:
			q.y = lo
			ro[i] = Vector3(lerpf(ro[i].x, q.x, 0.3), q.y, lerpf(ro[i].z, q.z, 0.3))
		if solid.is_valid() and (i == 4 or i == 5 or i == 8) and solid.call(Vector2(q.x, q.z)):
			q.x = rp[i].x
			q.z = rp[i].z
			ro[i] = Vector3(q.x, ro[i].y, q.z)
		rp[i] = q
	for it in 5:
		for l in links:
			var a: Vector3 = rp[l[0]]
			var b: Vector3 = rp[l[1]]
			var v := b - a
			var ln := v.length()
			if ln > 0.0001:
				var c: Vector3 = v * (0.5 * (ln - float(l[2])) / ln)
				rp[l[0]] = a + c
				rp[l[1]] = b - c


func _lay() -> void:
	var inv := global_transform.affine_inverse()
	var q: Array = []
	for i in 17:
		q.append(inv * rp[i])
	var f: Vector3 = (q[5] + q[6] + q[2] + q[3]) * 0.25 - (q[4] + q[7] + q[0] + q[1]) * 0.25
	var u: Vector3 = (q[4] - q[7]) + (q[5] - q[6])
	var bs := _look(f, u)
	var pc: Vector3 = (q[0] + q[1]) * 0.5 + bs * Vector3(0, 0.6 - HH, 0)
	var cc: Vector3 = (q[2] + q[3]) * 0.5 + bs * Vector3(0, 0.6 - HF, 0)
	_bone(PELV, bs, pc)
	_bone(CHEST, bs, cc)
	_bone(MID, bs, pc.lerp(cc, 0.48) + bs * Vector3(0, 0.02, 0))
	var np := cc + bs * (rest[NECK] - rest[CHEST])
	var hd: Vector3 = (q[8] as Vector3) - np
	var nb := _look(hd, bs.y)
	var rd := (Vector3(0, 0.82, 0.72) - rest[NECK]).normalized()
	_bone(NECK, nb * _look(rd).inverse(), np)
	var hp := np + hd.normalized() * (rest[HEAD] - rest[NECK]).length()
	var hb := nb * Basis(Vector3.RIGHT, 0.1)
	_bone(HEAD, hb, hp)
	_bone(JAW, hb * Basis(Vector3.RIGHT, 0.35), hp + hb * (rest[JAW] - rest[HEAD]))
	var tp := pc + bs * (rest[TAIL1] - rest[PELV])
	var back := Vector3(-bs.z.x, 0, -bs.z.z).normalized() * 0.42
	back.y = 0.04 - tp.y
	var lie := _look(-back) * Basis(Vector3.RIGHT, 0.24)
	_bone(TAIL1, lie, tp)
	_bone(TAIL2, lie, tp + lie * (rest[TAIL2] - rest[TAIL1]))
	for i in 4:
		var b0: int = [FL, FR, HL, HR][i]
		var j: Vector3 = q[[2, 3, 0, 1][i]]
		var k: Vector3 = q[9 + i * 2]
		var p: Vector3 = q[10 + i * 2]
		var l: Array = LF if i < 2 else LH
		var d2 := (p - k).normalized()
		_bone(b0, _frame(j - k, bs.x), j)
		_bone(b0 + 1, _frame(-d2, bs.x), k)
		_bone(b0 + 2, _frame(-d2, bs.x) * Basis(Vector3.RIGHT, 0.4 if i < 2 else -0.3), k + d2 * float(l[1]))
	chest_w = global_transform * cc
	head_w = rp[8]


static func _frame(y: Vector3, x: Vector3) -> Basis:
	var yy := y.normalized()
	var xx := (x - yy * x.dot(yy)).normalized()
	return Basis(xx, yy, xx.cross(yy))


func paint(flash: float, gone := 0.0, blood := 0.0) -> void:
	mi.set_instance_shader_parameter("body", Vector4(seen, flash, gone, blood))


# ================================================================== crows
## All birds of Raid.crows in five batches: bodies, arms of the wings (left, right), hands with the long feathers (left, right).
class Flock:
	extends Node3D

	const N := 80
	var mm: Array = []
	var mis: Array = []
	var box := AABB()
	var lamps: Array = []        # lamps with shadows: crows that peck near one would make it draw them anew all the time

	func _init() -> void:
		for k in 5:
			var m := MultiMesh.new()
			m.transform_format = MultiMesh.TRANSFORM_3D
			m.mesh = _body() if k == 0 else (_arm(1.0 if k == 1 else -1.0) if k < 3 else _hand(1.0 if k == 3 else -1.0))
			m.instance_count = N
			m.visible_instance_count = 0
			var i := MultiMeshInstance3D.new()
			i.multimesh = m
			i.material_override = Mats.prop({"own": 1.0, "out": 0.0, "wear": 0.0, "line": 0.007})
			add_child(i)
			mm.append(m)
			mis.append(i)

	static func _body() -> ArrayMesh:
		var b := MB.new()
		var c := Color(0.11, 0.11, 0.135)
		b.m(MB.FABRIC, 0.75)
		b.ellipsoid(Vector3(0, 0.15, 0), Vector3(0.062, 0.062, 0.135), c, 0.0, 1.0, Basis(Vector3.RIGHT, -0.35))
		b.ellipsoid(Vector3(0, 0.232, 0.115), Vector3(0.042, 0.042, 0.05), c)
		b.hexa([Vector3(-0.02, 0.1, -0.1), Vector3(0.02, 0.1, -0.1), Vector3(0.045, 0.055, -0.27), Vector3(-0.045, 0.055, -0.27),
			Vector3(-0.02, 0.125, -0.1), Vector3(0.02, 0.125, -0.1), Vector3(0.045, 0.066, -0.27), Vector3(-0.045, 0.066, -0.27)], c.darkened(0.2), 0.0)
		b.m(MB.RUBBER, 0.8)
		b.tube(Vector3(0, 0.232, 0.15), Vector3(0, 0.218, 0.222), 0.016, 0.003, Color(0.16, 0.16, 0.17), 7)
		for s in [-1, 1]:
			b.rod(Vector3(s * 0.025, 0.1, 0.0), Vector3(s * 0.028, 0.0, 0.02), 0.009, Color(0.14, 0.13, 0.13))
			b.box(s * 0.028, 0.0, 0.03, 0.014, 0.006, 0.06, Color(0.14, 0.13, 0.13), 0.0)
		return b.commit()

	const WRIST := 0.2
	const FEATHER := Color(0.075, 0.075, 0.092)

	## From the shoulder to the wrist: [along the wing, front edge, back edge], a little vaulted.
	static func _arm(s: float) -> ArrayMesh:
		var b := MB.new()
		b.m(MB.FABRIC, 0.3)
		var cut := [[0.0, 0.05, -0.1], [0.07, 0.066, -0.118], [0.14, 0.088, -0.128], [WRIST + 0.012, 0.094, -0.128]]
		for i in cut.size() - 1:
			var p: Array = cut[i]
			var q: Array = cut[i + 1]
			for part in [[0.0, 0.45, 0.0, 0.013, FEATHER.lightened(0.06)], [0.45, 1.0, 0.013, -0.004, FEATHER]]:
				b.quad(Vector3(p[0] * s, part[2], lerpf(p[1], p[2], part[0])), Vector3(q[0] * s, part[2], lerpf(q[1], q[2], part[0])),
					Vector3(q[0] * s, part[3], lerpf(q[1], q[2], part[1])), Vector3(p[0] * s, part[3], lerpf(p[1], p[2], part[1])), part[4])
		return b.commit()

	## Beyond the wrist (origin there): a short palm and six long feathers that stand apart at the tips.
	static func _hand(s: float) -> ArrayMesh:
		var b := MB.new()
		b.m(MB.FABRIC, 0.3)
		var edge := [Vector2(0.055, 0.084), Vector2(0.066, 0.05), Vector2(0.07, 0.014), Vector2(0.068, -0.024), Vector2(0.06, -0.06), Vector2(0.046, -0.095), Vector2(0.026, -0.126)]
		var tips := [[Vector2(0.25, 0.022), Vector2(0.257, -0.002)], [Vector2(0.262, -0.026), Vector2(0.252, -0.05)], [Vector2(0.24, -0.074), Vector2(0.224, -0.096)],
			[Vector2(0.2, -0.114), Vector2(0.18, -0.132)], [Vector2(0.15, -0.145), Vector2(0.128, -0.154)], [Vector2(0.092, -0.156), Vector2(0.06, -0.152)]]
		for i in 6:
			var a0: Vector2 = edge[i]
			var a1: Vector2 = edge[i + 1]
			var r0 := Vector2(0.0, lerpf(0.094, -0.128, i / 6.0))
			var r1 := Vector2(0.0, lerpf(0.094, -0.128, (i + 1) / 6.0))
			b.quad(Vector3(r0.x * s, 0.003, r0.y), Vector3(a0.x * s, 0.006, a0.y), Vector3(a1.x * s, 0.006, a1.y), Vector3(r1.x * s, 0.003, r1.y), FEATHER.lightened(0.03))
			var t0: Vector2 = tips[i][0]
			var t1: Vector2 = tips[i][1]
			b.quad(Vector3(a0.x * s, 0.006, a0.y), Vector3(t0.x * s, 0.012, t0.y), Vector3(t1.x * s, 0.012, t1.y), Vector3(a1.x * s, 0.006, a1.y), FEATHER.darkened(0.08 * (i % 2)))
		return b.commit()

	func update(birds: Array, c: Vector2) -> void:
		var n := 0
		var lo := Vector3(1e6, 1e6, 1e6)
		var hi := -lo
		for b in birds:
			if n >= N:
				break
			if (b.pos as Vector2).distance_squared_to(c) > 800.0 * 800.0:
				continue
			var fly: bool = b.fly and b.delay <= 0.0
			var at := Vector3(b.pos.x / 16.0, b.z / 23.0, b.pos.y / 16.0)
			lo = lo.min(at)
			hi = hi.max(at)
			var h: Vector2 = b.vel
			var ya: float = atan2(h.x, h.y) if h.length() > 1.0 else atan2(float(b.face), -float(b.face)) + b.phase
			var pit := 0.0
			if not fly and b.peck > 0.0:
				pit = sin(b.peck / 0.3 * PI) * 0.95
			elif fly:
				pit = -0.3 * clampf(b.vz / 50.0, 0.0, 1.0) * (1.0 - clampf(b.z / maxf(b.cruise, 1.0), 0.0, 1.0)) + 0.3
			var bs := Basis(Vector3.UP, ya) * Basis(Vector3.RIGHT, pit)
			(mm[0] as MultiMesh).set_instance_transform(n, Transform3D(bs, at))
			var fl := sin(b.phase) * 0.95 if fly else 0.0
			for k in 2:
				var s := 1.0 if k == 0 else -1.0
				var wb: Basis
				if fly:
					wb = bs * Basis(Vector3(0, 0, 1), s * (fl + 0.15)) * Basis(Vector3.UP, s * 0.15 * cos(b.phase))
				else:        # folded along the back
					wb = bs * Basis(Vector3.RIGHT, -0.35) * Basis(Vector3(0, 0, 1), -s * 1.15) * Basis(Vector3.UP, s * 1.45) * Basis.from_scale(Vector3(0.55, 1.0, 0.75))
				var arm := Transform3D(wb, at + bs * Vector3(s * 0.045, 0.175, 0.03))
				(mm[k + 1] as MultiMesh).set_instance_transform(n, arm)
				# the hand follows a little later: it droops on the way up and spreads on the way down
				var bend := -s * (0.12 + 0.5 * clampf(cos(b.phase), -0.3, 1.0)) if fly else 0.0
				(mm[k + 3] as MultiMesh).set_instance_transform(n, arm * Transform3D(Basis(Vector3(0, 0, 1), bend), Vector3(s * WRIST, 0.0, 0.0)))
			n += 1
		for m: MultiMesh in mm:
			m.visible_instance_count = n
		visible = n > 0
		# a box as big as the flock and no bigger: whatever moves inside the reach of a lamp makes it draw its shadows
		# anew, and a box over the whole map did that to every lamp in every frame
		if n > 0 and not (box.has_point(lo - Vector3(0.4, 0.1, 0.4)) and box.has_point(hi + Vector3(0.4, 0.5, 0.4)) and box.size.x < hi.x - lo.x + 6.0 and box.size.z < hi.z - lo.z + 6.0):
			box = AABB(lo - Vector3(1.4, 0.6, 1.4), hi - lo + Vector3(2.8, 2.0, 2.8))
			var near := false
			for l: Light3D in lamps:
				if l.shadow_enabled and box.grow(l.spot_range if l is SpotLight3D else l.omni_range).has_point(l.position):
					near = true
			for i: MultiMeshInstance3D in mis:
				i.custom_aabb = box
				i.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if near else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
