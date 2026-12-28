extends RefCounted

const IRON := Color("414849")
const RUST := Color("98533a")
const BRASS := Color("db9e49")
const OAK := Color("865c3d")
const ASH := Color("b38a5a")
const BLACK := Color("202226")
const TEAL := Color("36706d")
const OAR_PIVOT := Vector3(0.61, 0.44, 0.27)
const OAR_HANDLE := Vector3(-0.42, 0.32, 0.0)
const AXLE := Vector3(0, 0.32, 0.10)


static func oar_rotation(phase: float) -> Vector3:
	return Vector3(0.0, -0.55 * sin(phase), -0.16 * cos(phase))


static func oar_grip(phase: float) -> Vector3:
	return OAR_PIVOT + Basis.from_euler(oar_rotation(phase)) * OAR_HANDLE


static func pedal(phase: float, side: float) -> Vector3:
	return AXLE + Vector3(0.16, -0.14 * sin(phase), 0.14 * cos(phase)) * side


static func part(root: Node3D, b: MB, at := Vector3.ZERO) -> MeshInstance3D:
	return Mats.put(root, b.commit(), Mats.prop({"own": 1.0, "wear": 0.38, "line": 0.009}), at)


## A striped checkpoint boom spans the exact collision width of the camp exit.
static func checkpoint(parent: Node3D, gate: Rect2) -> void:
	var b := MB.new()
	var w := gate.size.x / MapData.CELL
	var cream := Color("ebd8a1")
	for s in [-1, 1]:
		var x: float = s * (w * 0.5 - 0.13)
		b.box(x, 0.55, 0, 0.19, 1.1, 0.20, IRON)
		b.box(x, 0.16, 0, 0.26, 0.32, 0.25, BLACK)
		b.box(x, 1.12, 0, 0.22, 0.1, 0.22, BRASS)
		b.box(x, 0.72, 0, 0.20, 0.13, 0.21, cream)
	b.box(0, 0.93, 0, w, 0.19, 0.13, cream)
	for i in int(w * 2):
		var x := -w * 0.5 + 0.25 + i * 0.5
		b.box(x, 0.93, 0, 0.24, 0.195, 0.14, Color("b43f28"))
	b.box(0, 0.91, 0, 0.51, 0.4, 0.17, IRON)
	b.box(0, 0.91, 0, 0.43, 0.33, 0.18, Color("b43f28"))
	b.box(0, 0.91, 0, 0.31, 0.075, 0.19, cream)
	part(parent, b, View3D.to3(gate.get_center()))


static func track(parent: Node3D, segment: Rect2) -> void:
	var b := MB.new()
	var span := segment.size.x / 16.0
	for i in range(int(span * 1.5) + 1):
		b.box(i / 1.5, 0.015, 0, 0.18, 0.07, 1.65, OAK if i % 3 else ASH)
	for s in [-1, 1]:
		b.box(span * 0.5, 0.083, s * 0.56, span, 0.08, 0.09, IRON)
		var x := 0.0 if s < 0 else span
		b.box(x, 0.12, 0, 0.18, 0.44, 1.5, RUST)
		b.box(x, 0.56, 0, 0.2, 0.06, 1.5, BRASS)
	part(parent, b, View3D.to3(segment.position))


static func build(parent: Node3D, kind: String) -> Dictionary:
	var root := Node3D.new()
	parent.add_child(root)
	var b := MB.new()
	var moving := []
	match kind:
		"bike":
			for s in [-1, 1]:
				var wheel := MB.new()
				for i in 24:
					var a := Vector3.UP.rotated(Vector3.RIGHT, TAU * i / 24)
					var z := Vector3.UP.rotated(Vector3.RIGHT, TAU * (i + 1) / 24)
					wheel.tube(a * 0.335, z * 0.335, 0.035, 0.035, BLACK, 6)
					if i % 2 == 0:
						wheel.rod(Vector3.ZERO, a * 0.31, 0.012, Color.SILVER)
				moving.append(part(root, wheel, Vector3(0, 0.375, s * 0.6)))
				b.rod(Vector3(0, 0.375, s * 0.6), Vector3(0, 0.86, 0.47 if s > 0 else -0.08), 0.048, TEAL)
			b.pipe([Vector3(0, 0.375, -0.6), Vector3(0, 0.34, 0.09), Vector3(0, 0.84, 0.47), Vector3(0, 0.79, -0.06), Vector3(0, 0.34, 0.09)], 0.037, TEAL)
			b.box(0, 0.84, -0.08, 0.22, 0.08, 0.29, BLACK)
			b.rod(Vector3(0, 0.8, 0.47), Vector3(0, 1.13, 0.44), 0.044, IRON)
			b.box(0, 1.1, 0.44, 0.62, 0.05, 0.05, BLACK)
			b.ball(0, 1.02, 0.54, 0.074, BRASS)
			b.box(0, 0.76, -0.59, 0.44, 0.2, 0.44, OAK)
			var crank := MB.new()
			crank.rod(Vector3(-0.11, 0, 0), Vector3(0.11, 0, 0), 0.033, IRON)
			for s in [-1, 1]:
				crank.rod(Vector3(0.09 * s, 0, 0), Vector3(0.09 * s, 0, 0.14 * s), 0.031, BRASS)
			moving.append(part(root, crank, AXLE))
			for s in [-1, 1]:
				var step := MB.new()
				step.box(0, 0, 0, 0.15, 0.03, 0.095, BLACK)
				step.box(0, 0, -0.05, 0.095, 0.02, 0.012, BRASS)
				moving.append(part(root, step, pedal(0.0, s)))
				b.box(0.15 * s, 0.755, -0.59, 0.035, 0.22, 0.46, IRON)
		"boat":
			for i in 13:
				var z := (i - 6) * 0.22
				var w := 1.28 - 0.51 * z * z
				b.box(0, 0.04, z, w, 0.07, 0.227, OAK)
				for s in [-1, 1]:
					b.box(s * w * 0.49, 0.08, z, 0.085, 0.29, 0.23, TEAL)
					b.box(s * w * 0.49, 0.37, z, 0.1, 0.048, 0.23, ASH)
			for z in [-1.35, 1.35]:
				b.box(0, 0.08, z, 0.45, 0.28, 0.08, TEAL)
			b.box(0, 0.3, 0, 1.25, 0.065, 0.32, ASH)
			b.box(0, 0.11, -0.78, 0.66, 0.32, 0.48, OAK)
			for s in [-1, 1]:
				var o := MB.new()
				var mirror := Vector3(s, 1.0, 1.0)
				o.rod(OAR_HANDLE * mirror, Vector3(s * 0.94, -0.32, 0), 0.05, ASH)
				o.box(s * 0.93, -0.35, 0, 0.43, 0.048, 0.19, BRASS)
				moving.append(part(root, o, OAR_PIVOT * mirror))
		"cart":
			for s in [-1, 1]:
				for z in [-0.57, 0.57]:
					b.tube(Vector3(0.48 * s, 0.34, z), Vector3(0.64 * s, 0.34, z), 0.19, 0.19, IRON, 12, RUST)
				b.box(s * 0.6, 0.44, 0, 0.09, 0.12, 1.85, RUST)
			for i in 9:
				b.box(0, 0.55, (i - 4) * 0.2, 1.42, 0.065, 0.185, ASH if i % 2 else OAK)
			b.box(0, 0.61, 0.66, 0.15, 1.06, 0.18, TEAL)
			b.box(0, 0.61, -0.69, 1.14, 0.32, 0.39, OAK)
			var lever := MB.new()
			lever.box(0, 0, 0, 0.07, 0.07, 0.84, RUST)
			for end in [-1, 1]:
				lever.box(0, 0, end * 0.4, 0.72, 0.07, 0.07, BRASS)
			moving.append(part(root, lever, Vector3(0, 1.65, 0.66)))
	part(root, b)
	return {"root": root, "moving": moving}


static func sync(v: Dictionary, phase: float, offset := Vector2.ZERO, heading := Vector2.ZERO) -> void:
	var root: Node3D = v.model.root
	root.position = View3D.to3(v.pos + offset)
	if heading == Vector2.ZERO:
		heading = v.dir
	root.rotation.y = atan2(heading.x, heading.y)
	for i in v.model.moving.size():
		var a: Node3D = v.model.moving[i]
		match v.kind:
			"bike":
				if i < 2:
					a.rotation.x = phase * 9.0 / 5.36
				elif i == 2:
					a.rotation.x = phase
				else:
					a.position = pedal(phase, -1.0 if i == 3 else 1.0)
			"cart": a.rotation.x = 0.45 * sin(phase)
			"boat":
				a.rotation = oar_rotation(phase) * (-1.0 if i == 0 else 1.0)


static func landing(parent: Node3D, pos: Vector2, island: bool) -> void:
	var b := MB.new()
	var at := View3D.to3(pos)
	if island:
		at.z -= 4.0
	else:
		at.z -= 2.0
	for i in 10:
		b.box(0, 0.05, (i - 5) * 0.22, 2.05, 0.08, 0.21, ASH if i % 3 else OAK)
	for s in [-1, 1]:
		for z in [-1, 1]:
			b.cyl(s, -0.2, z, 0.09, 0.085, 0.88, OAK)
			b.cyl(s, 0.54, z, 0.096, 0.096, 0.09, BRASS)
		b.cable(Vector3(s,0.53,-1), Vector3(s,0.53,1), 0.24, 0.023, ASH)
	b.box(-1, 0.12, 0, 0.09, 2.55, 0.09, IRON)
	b.box(-0.63, 2.08, 0, 0.76, 0.48, 0.04, Color("c44c25"))
	b.box(-0.63, 2.28, 0, 0.77, 0.075, 0.05, Color("ffe3a0"))
	if island:
		for s in [0, 1]:
			b.cyl(-2.3 + s * 0.7, 0, 3.2, 0.31, 0.31, 0.87, TEAL if s else RUST, 14)
			for h in [0.15, 0.68]:
				b.cyl(-2.3 + s * 0.7, h, 3.2, 0.325, 0.325, 0.05, IRON, 14)
		b.box(1.9, 0, 4.2, 1.2, 0.5, 0.85, OAK)
		b.box(1.9, 0.5, 4.2, 1.24, 0.07, 0.88, ASH)
	part(parent, b, at)
