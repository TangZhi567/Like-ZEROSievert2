class_name Camp3D
extends RefCounted
## The camp's facilities as models, one per level (Base). sx / sz: footprint in metres. Glowing parts and lamps that
## need power are only built once the generator runs.

const P := preload("res://scripts/view3d/props3d.gd")


static func build(fid: String, lv: int, sx: float, sz: float, power: bool, lamps: Array) -> ArrayMesh:
	var b := MB.new()
	b.old(1.0, hash("%s %d" % [fid, lv]))
	if lv == 0 and fid != "storage":
		_site(b, sx, sz)
		return b.commit()
	match fid:
		"workbench":
			_workbench(b, lv, power, lamps)
		"generator":
			_generator(b, lv)
		"radio":
			_radio(b, lv)
		"medbay":
			_medbay(b, lv, sx, sz, power, lamps)
		"water":
			_water(b, lv)
		"smokehouse":
			_smokehouse(b, lv)
		"tent":
			_tent(b, lv, sx, sz, power, lamps)
		"storage":
			_storage(b, lv)
	return b.commit()


## A lamp on a cord or a stand: [position, colour, range, energy].
static func _lamp(b: MB, lamps: Array, p: Vector3, col := Color(1.0, 0.84, 0.58), rng := 4.5, e := 1.3) -> void:
	b.m(MB.PAINT)
	b.cyl(p.x, p.y + 0.06, p.z, 0.11, 0.04, 0.08, P.STEEL_D, 10)
	b.ball(p.x, p.y + 0.03, p.z, 0.05, P.glow(col))
	lamps.append([p, col, rng, e])


static func _site(b: MB, sx: float, sz: float) -> void:
	var hx := sx * 0.5 - 0.15
	var hz := sz * 0.5 - 0.15
	var cs := [Vector3(-hx, 0, -hz), Vector3(hx, 0, -hz), Vector3(hx, 0, hz), Vector3(-hx, 0, hz)]
	for i in 4:
		b.m(MB.WOOD)
		var c: Vector3 = cs[i]
		b.tbox(c.x, 0, c.z, 0.07, 0.58, 0.07, 0.06, 0.06, P.WOOD_L)
		b.m(MB.FABRIC)
		b.cable(c + Vector3(0, 0.46, 0), (cs[(i + 1) % 4] as Vector3) + Vector3(0, 0.46, 0), 0.06, 0.01, Color(0.82, 0.66, 0.24), 6)
		b.box(c.x, 0.4, c.z, 0.08, 0.08, 0.08, Color(0.75, 0.2, 0.14))
	b.m(MB.WOOD)
	for i in 5:
		b.rbox(-0.2 + (i % 2) * 0.06, 0.02 + (i / 2) * 0.07, 0.1 - (i % 2) * 0.26, 1.35, 0.055, 0.2, 0.12 * (i - 2), P.WOOD.lightened(0.04 * (i % 3)))
	b.m(MB.CARD)
	b.box(0.6, 0, -0.25, 0.4, 0.28, 0.32, Color(0.56, 0.44, 0.3))
	b.m(MB.FABRIC)
	P.bag(b, Vector3(0.62, 0.1, 0.3), 0.5, 0.55, 0.38, 0.2, Color(0.56, 0.54, 0.5))
	b.m(-1)


static func _workbench(b: MB, lv: int, power: bool, lamps: Array) -> void:
	var tx := -0.35
	var tw := 2.0
	b.m(MB.WOOD)
	for s in [-1, 1]:
		for z in [-0.3, 0.35]:
			b.box(tx + s * (tw * 0.5 - 0.08), 0, z, 0.09, 0.82, 0.09, P.WOOD_D)
		b.box(tx + s * (tw * 0.5 - 0.08), 0.28, 0.02, 0.06, 0.08, 0.6, P.WOOD_D)
	b.boards(Vector3(tx - tw * 0.5, 0.885, 0.43), Vector3(tw, 0, 0), Vector3(0, 0, -0.82), 0.06, 0.2, P.WOOD, {"gap": 0.016, "jut": 0.05, "loose": 0.1, "skew": 0.02})
	b.boards(Vector3(tx - tw * 0.5 + 0.06, 0.3, 0.36), Vector3(tw - 0.12, 0, 0), Vector3(0, 0, -0.66), 0.035, 0.2, P.WOOD_D, {"gap": 0.03, "jut": 0.06, "miss": 0.3, "broken": 0.2})
	# board with the tools, nailed together from what was there
	b.boards(Vector3(tx - tw * 0.5, 0.92, -0.42), Vector3(tw, 0, 0), Vector3(0, 0.94, 0), 0.04, 0.19, Color(0.52, 0.43, 0.32), {"gap": 0.016, "jut": 0.08, "broken": 0.12, "loose": 0.16, "skew": 0.03})
	for s: float in [-0.8, 0.74]:
		b.plank(Vector3(tx + s, 0.5, -0.48), Vector3(tx + s + b.rnd(-0.05, 0.05), b.rnd(1.9, 2.04), -0.49), Vector3.RIGHT, 0.09, 0.05, P.WOOD_D, 0.0, 0.06)
	b.m(MB.PAINT, 0.6, 0.5)
	b.box(tx - 0.72, 1.3, -0.41, 0.05, 0.34, 0.02, P.STEEL)            # hammer, spanners, saw
	b.box(tx - 0.72, 1.6, -0.41, 0.18, 0.07, 0.04, P.STEEL_D)
	for k in 4:
		b.box(tx - 0.5 + k * 0.09, 1.34 + k * 0.02, -0.41, 0.03, 0.26 - k * 0.03, 0.015, P.STEEL)
		b.box(tx - 0.5 + k * 0.09, 1.58 - k * 0.01, -0.41, 0.055, 0.05, 0.017, P.STEEL)
	b.obox(Vector3(tx + 0.2, 1.46, -0.41), Vector3(0.5, 0.12, 0.012), Vector3(0, 0, 0.12), P.STEEL)
	b.m(MB.WOOD)
	b.obox(Vector3(tx + 0.5, 1.5, -0.41), Vector3(0.14, 0.13, 0.03), Vector3(0, 0, 0.12), P.WOOD_L)
	b.m(MB.PAINT)
	b.pipe([Vector3(tx + 0.75, 1.62, -0.4), Vector3(tx + 0.66, 1.5, -0.4), Vector3(tx + 0.75, 1.36, -0.4), Vector3(tx + 0.84, 1.5, -0.4), Vector3(tx + 0.75, 1.62, -0.4)], 0.016, Color(0.7, 0.3, 0.14), 5)
	# vice, tool box, jars, a stripped gun
	b.m(MB.PAINT, 0.55, 0.3)
	b.box(tx + 0.78, 0.89, 0.22, 0.16, 0.1, 0.2, Color(0.28, 0.36, 0.44))
	b.box(tx + 0.78, 0.97, 0.3, 0.18, 0.08, 0.05, Color(0.28, 0.36, 0.44))
	b.box(tx + 0.78, 0.97, 0.17, 0.18, 0.08, 0.05, Color(0.28, 0.36, 0.44))
	b.tube(Vector3(tx + 0.78, 0.95, 0.32), Vector3(tx + 0.78, 0.95, 0.46), 0.015, 0.015, P.STEEL, 6)
	b.rod(Vector3(tx + 0.7, 0.95, 0.45), Vector3(tx + 0.86, 0.95, 0.45), 0.016, P.STEEL)
	b.m(MB.PAINT)
	b.box(tx - 0.62, 0.89, 0.08, 0.42, 0.17, 0.22, Color(0.62, 0.22, 0.16))
	b.box(tx - 0.62, 1.06, 0.08, 0.2, 0.04, 0.03, P.BLACK)
	b.m(MB.PAINT, 0.7, 0.4)
	for k in 3:
		b.cyl(tx - 0.2 + k * 0.1, 0.89, -0.2, 0.035, 0.035, 0.1, [P.STEEL, Color(0.5, 0.4, 0.2), P.STEEL_D][k], 9)
	b.tube(Vector3(tx - 0.1, 0.915, 0.14), Vector3(tx + 0.36, 0.915, 0.22), 0.014, 0.012, P.BLACK, 7)
	b.rbox(tx - 0.06, 0.89, 0.2, 0.24, 0.05, 0.05, -0.2, P.BLACK)
	b.m(MB.WOOD)
	b.rbox(tx + 0.22, 0.89, 0.06, 0.26, 0.05, 0.07, 0.4, P.WOOD)
	if lv >= 2:      # drill press
		b.m(MB.PAINT, 0.55)
		b.box(1.08, 0, 0.0, 0.52, 0.1, 0.5, P.STEEL_D)
		b.cyl(1.08, 0.1, -0.14, 0.04, 0.04, 1.36, P.STEEL, 9)
		b.tbox(1.08, 1.16, 0.0, 0.24, 0.26, 0.42, 0.2, 0.36, Color(0.24, 0.44, 0.38))
		b.box(1.08, 0.72, 0.06, 0.32, 0.04, 0.32, P.STEEL_D)
		b.cyl(1.08, 0.98, 0.1, 0.03, 0.04, 0.18, P.STEEL, 8)
		b.cyl(1.08, 0.82, 0.1, 0.008, 0.012, 0.16, P.STEEL, 6)
		for k in 3:
			var a := k * TAU / 3.0
			b.rod(Vector3(1.21, 1.26, 0.06), Vector3(1.22, 1.26 + cos(a) * 0.16, 0.06 + sin(a) * 0.16), 0.018, P.BLACK)
	if lv >= 3:
		b.m(MB.PAINT)
		b.box(-1.5, 0, -0.35, 0.36, 0.95, 0.56, Color(0.64, 0.23, 0.16))
		for k in 5:
			b.box(-1.5, 0.08 + k * 0.17, -0.062, 0.32, 0.14, 0.02, Color(0.7, 0.28, 0.2))
			b.box(-1.5, 0.15 + k * 0.17, -0.045, 0.16, 0.02, 0.02, P.STEEL)
		b.tbox(tx + 0.2, 0.89, -0.2, 0.36, 0.2, 0.24, 0.3, 0.2, Color(0.28, 0.34, 0.4))
	if lv >= 4:      # a stand with a plate vest on it
		b.m(MB.PAINT)
		b.cyl(1.2, 0, 0.72, 0.2, 0.2, 0.03, P.STEEL_D, 12)
		b.cyl(1.2, 0.03, 0.72, 0.025, 0.025, 1.1, P.STEEL, 7)
		b.m(MB.FABRIC)
		b.tbox(1.2, 0.66, 0.72, 0.4, 0.5, 0.26, 0.36, 0.22, Color(0.34, 0.38, 0.27))
		b.box(1.2, 0.76, 0.86, 0.27, 0.3, 0.04, Color(0.24, 0.27, 0.2))
		for k in 3:
			b.box(1.1 + k * 0.1, 0.66, 0.87, 0.085, 0.13, 0.05, Color(0.28, 0.31, 0.23))
		b.ball(1.2, 1.25, 0.72, 0.1, Color(0.62, 0.54, 0.42), 1.2)
	if power:
		b.m(MB.PAINT)
		b.rod(Vector3(tx, 1.8, -0.42), Vector3(tx, 1.72, -0.12), 0.02, P.STEEL_D)
		_lamp(b, lamps, Vector3(tx, 1.62, -0.1))
	b.m(-1)


static func _generator(b: MB, lv: int) -> void:
	b.m(MB.PAINT)
	for s in [-0.36, 0.36]:
		b.box(-0.1, 0, s, 1.6, 0.09, 0.1, P.BLACK)
	b.tbox(-0.1, 0.09, 0, 1.4, 0.62, 0.82, 1.34, 0.78, Color(0.35, 0.42, 0.28))
	b.box(-0.1, 0.7, 0, 1.2, 0.05, 0.66, Color(0.28, 0.33, 0.23))
	for s in [-1, 1]:
		for k in 6:
			b.box(0.2 + k * 0.07, 0.25, s * 0.41, 0.035, 0.32, 0.015, P.BLACK)
	b.box(-0.55, 0.3, 0.415, 0.32, 0.3, 0.02, P.STEEL_D)
	for k in 2:
		b.tube(Vector3(-0.63 + k * 0.15, 0.5, 0.425), Vector3(-0.63 + k * 0.15, 0.5, 0.44), 0.05, 0.05, P.STEEL, 12, Color(0.8, 0.79, 0.72))
		b.rod(Vector3(-0.63 + k * 0.15, 0.5, 0.443), Vector3(-0.61 + k * 0.15, 0.53, 0.443), 0.01, P.RED)
	b.box(-0.48, 0.34, 0.43, 0.06, 0.06, 0.02, P.blink(Color(0.4, 1.0, 0.4)))
	b.box(0.25, 0.75, 0, 0.56, 0.2, 0.5, Color(0.64, 0.23, 0.15))
	b.cyl(0.25, 0.95, 0, 0.05, 0.05, 0.03, P.BLACK, 9)
	b.m(MB.RUST)
	b.pipe([Vector3(-0.5, 0.74, -0.2), Vector3(-0.5, 1.05, -0.2), Vector3(-0.5, 1.28, -0.22), Vector3(-0.42, 1.4, -0.24)], 0.045, Color(0.45, 0.36, 0.3), 9)
	b.m(MB.PAINT)
	b.cyl(-0.5, 0.9, -0.2, 0.08, 0.08, 0.26, P.STEEL_D, 10)
	P.wheel(b, Vector3(0.45, 0.17, 0.52), 0.17, 0.1, P.STEEL)
	P.wheel(b, Vector3(0.45, 0.17, -0.52), 0.17, 0.1, P.STEEL)
	# jerry cans, cable
	for k in 2:
		b.m(MB.PAINT)
		b.box(0.95, 0, 0.1 + k * 0.28, 0.34, 0.42, 0.18, [P.RED, P.OLIVE][k])
		b.box(0.95, 0.43, 0.1 + k * 0.28, 0.2, 0.04, 0.03, P.BLACK)
		b.cyl(1.08, 0.42, 0.1 + k * 0.28, 0.03, 0.03, 0.05, P.BLACK, 7)
	b.m(MB.RUBBER)
	b.pipe([Vector3(-0.8, 0.4, 0.2), Vector3(-0.95, 0.06, 0.3), Vector3(-1.1, 0.03, 0.7), Vector3(-0.7, 0.03, 0.95), Vector3(-1.2, 0.03, 1.1)], 0.02, P.BLACK, 6)
	if lv >= 2:
		for q in [Vector3(-0.95, 0, -0.75), Vector3(0.95, 0, -0.75), Vector3(-0.95, 0, 0.75), Vector3(0.95, 0, 0.75)]:
			b.m(MB.WOOD)
			b.plank(Vector3(q.x * 1.03, 0, q.z), Vector3(q.x + b.rnd(-0.05, 0.05), 1.75 if q.z < 0 else 1.56, q.z + b.rnd(-0.05, 0.05)), Vector3.RIGHT, 0.1, 0.09, P.WOOD_D)
		for z: float in [-0.75, 0.75]:
			b.plank(Vector3(-1.1, 1.74 if z < 0 else 1.55, z), Vector3(1.1, 1.71 if z < 0 else 1.57, z), Vector3(0, 0, 1), 0.09, 0.07, P.WOOD_D, 0.0, 0.0, 0.03)
		# three sheets that do not match, a tarpaulin over the gap, stones so that it does not fly off
		b.m(MB.CORR, 0.45)
		b.sheet(Vector3(-1.16, 1.585, 0.98), Vector3(-0.36, 1.575, 1.02), Vector3(-0.38, 1.8, -0.96), Vector3(-1.1, 1.8, -0.94), Color(0.5, 0.52, 0.52), 0.014, 0.09)
		b.sheet(Vector3(0.28, 1.6, 0.92), Vector3(1.14, 1.6, 0.97), Vector3(1.1, 1.82, -0.97), Vector3(0.26, 1.81, -0.94), Color(0.46, 0.33, 0.26), 0.014, 0.12)
		b.m(MB.FABRIC, 0.45)
		var rows: Array = []
		for j in 5:
			var row: Array = []
			for i in 5:
				var t := j / 4.0
				row.append(Vector3(-0.5 + i * 0.23 + 0.02 * sin(j * 2.0), lerpf(1.6, 1.83, t) - 0.05 * sin(i * PI / 4.0) + (0.0 if j else -0.12 + 0.05 * sin(i * 2.4)), lerpf(1.06, -0.98, t)))
			rows.append(row)
		b.skin(rows, Color(0.35, 0.4, 0.36))
		b.m(MB.CONCRETE, 0.35)
		for q in [[-0.7, 1.7, 0.2], [0.62, 1.73, -0.1], [0.1, 1.79, -0.7]]:
			b.obox(Vector3(q[0], q[1], q[2]), Vector3(0.22, 0.11, 0.15), Vector3(0.12, b.rnd(0.0, 3.0), 0.04), Color(0.42, 0.41, 0.39), 0.02)
		b.m(MB.PAINT)
		b.box(-0.93, 0.08, -0.35, 0.3, 0.92, 0.46, Color(0.36, 0.42, 0.45))
	if lv >= 3:
		for k in 2:     # two power cells out of the town
			var cz := -0.6 + k * 0.4
			b.m(MB.PAINT, 0.65)
			b.box(0.86, 0, cz, 0.36, 0.6, 0.32, Color(0.8, 0.62, 0.22))
			b.box(0.86, 0.6, cz, 0.24, 0.08, 0.22, P.BLACK)
			b.box(1.045, 0.16, cz, 0.015, 0.34, 0.09, P.glow(Color(0.35, 0.9, 1.0)))
	b.m(-1)


static func _radio(b: MB, lv: int) -> void:
	b.m(MB.WOOD)
	for s in [-0.48, 0.48]:
		for z in [0.12, 0.52]:
			b.box(s, 0, z, 0.07, 0.75, 0.07, P.WOOD_D)
	for k in 3:
		b.box(0, 0.75, 0.15 + k * 0.175, 1.14, 0.05, 0.165, P.WOOD.lightened(0.05 * (k % 2)))
	b.m(MB.PAINT)
	b.box(-0.16, 0.8, 0.28, 0.62, 0.34, 0.34, Color(0.3, 0.35, 0.28))
	b.box(-0.16, 0.83, 0.452, 0.56, 0.28, 0.015, Color(0.2, 0.23, 0.2))
	b.box(-0.3, 0.98, 0.465, 0.2, 0.09, 0.01, P.glow(Color(1.0, 0.62, 0.25)))
	for k in 3:
		b.tube(Vector3(-0.05 + k * 0.09, 1.02, 0.46), Vector3(-0.05 + k * 0.09, 1.02, 0.49), 0.03, 0.026, P.STEEL, 9)
	for k in 5:
		b.box(-0.36 + k * 0.05, 0.87, 0.465, 0.025, 0.05, 0.01, P.BLACK)
	b.box(0.36, 0.8, 0.36, 0.16, 0.05, 0.12, P.BLACK)         # headset and a note pad
	b.pipe([Vector3(0.28, 0.84, 0.36), Vector3(0.3, 0.97, 0.34), Vector3(0.42, 0.97, 0.34), Vector3(0.44, 0.84, 0.36)], 0.012, P.BLACK, 5)
	b.m(MB.CARD)
	b.rbox(0.12, 0.8, 0.52, 0.16, 0.012, 0.12, 0.2, Color(0.74, 0.72, 0.62))
	var mh := 4.2 if lv == 1 else 6.0
	b.m(MB.PAINT)
	var pole := b.v.size()
	b.cyl(0.3, 0, -0.45, 0.07, 0.045, mh, P.STEEL, 9)
	for k in int(mh / 1.3):
		var y := 1.3 + k * 1.25
		b.rod(Vector3(0.3 - 0.36 + k * 0.05, y, -0.45), Vector3(0.3 + 0.36 - k * 0.05, y, -0.45), 0.025, P.STEEL)
		for s in [-1, 1]:
			b.rod(Vector3(0.3 + s * (0.34 - k * 0.05), y - 0.1, -0.45), Vector3(0.3 + s * (0.34 - k * 0.05), y + 0.1, -0.45), 0.018, P.STEEL)
	b.box(0.3, mh, -0.45, 0.11, 0.11, 0.11, P.blink(Color(1.0, 0.2, 0.15)))
	b.warp(pole, func(p: Vector3) -> Vector3: return p + Vector3(0.0075, 0, -0.005) * p.y * p.y)
	b.m(MB.RUBBER)
	for k in 3:
		var a := k * TAU / 3.0 + 0.5
		b.tube(Vector3(0.3 + 0.0075 * mh * mh * 0.64, mh * 0.8, -0.45 - 0.005 * mh * mh * 0.64), Vector3(0.3 + cos(a) * 1.1, 0.02, -0.45 + sin(a) * 1.0), 0.008, 0.008, P.STEEL_D, 4)
	b.cable(Vector3(0.28, 1.6, -0.42), Vector3(-0.3, 1.1, 0.12), 0.25, 0.012, P.BLACK)
	if lv >= 2:
		b.m(MB.PAINT)
		b.cyl(-0.6, 0, -0.5, 0.035, 0.035, 1.65, P.STEEL, 7)
		b.lathe(Vector3(-0.6, 1.7, -0.42), [Vector2(0.02, 0), Vector2(0.2, 0.04), Vector2(0.36, 0.13), Vector2(0.37, 0.15)], P.WHITE, 16, Basis.from_euler(Vector3(0.9, 0.5, 0)))
		b.rod(Vector3(-0.6, 1.7, -0.42), Vector3(-0.46, 1.95, -0.2), 0.016, P.STEEL)
	if lv >= 3:
		b.m(MB.PAINT)
		b.lathe(Vector3(0.34, 3.6, -0.34), [Vector2(0.03, 0), Vector2(0.34, 0.07), Vector2(0.62, 0.22), Vector2(0.64, 0.25)], P.WHITE, 20, Basis.from_euler(Vector3(1.1, 0.65, 0)))
		b.rod(Vector3(0.34, 3.6, -0.34), Vector3(0.6, 3.85, 0.0), 0.02, P.STEEL)
		b.box(-0.78, 0, 0.3, 0.36, 1.1, 0.42, Color(0.28, 0.32, 0.3))
		for k in 4:
			b.box(-0.78, 0.2 + k * 0.22, 0.515, 0.3, 0.17, 0.012, Color(0.18, 0.2, 0.2))
			b.box(-0.86 + (k % 3) * 0.08, 0.28 + k * 0.22, 0.525, 0.04, 0.04, 0.01, P.glow(Color(0.4, 1.0, 0.55) if k % 2 else Color(1.0, 0.62, 0.25)))
	b.m(-1)


## Ridge tent: cloth over poles with an open front and guy lines. w along x, d along z.
static func tent(b: MB, o: Vector3, w: float, d: float, h: float, col: Color) -> void:
	b.m(MB.FABRIC, 0.45)
	var a := w * 0.5
	var e := d * 0.5
	var eave := h * 0.28
	# cross-section from the back (-z) over the ridge to the front (+z); between the poles it hangs through, the rain has
	# made bags of it, and one side is slacker than the other
	var sec := [Vector2(-e, 0.0), Vector2(-e * 0.96, eave), Vector2(-e * 0.72, h * 0.48), Vector2(-e * 0.36, h * 0.74), Vector2(0, h), Vector2(e * 0.36, h * 0.74), Vector2(e * 0.72, h * 0.48), Vector2(e * 0.96, eave), Vector2(e, 0.0)]
	var steps := clampi(int(w * 3.4), 6, 9)
	var ph := b.rnd(0.0, TAU)
	var pt := func(i: int, k: int) -> Vector3:
		var u := float(i) / steps
		var q: Vector2 = sec[k]
		var sl := absf(q.x) / e                # 0 ridge .. 1 foot
		var slack := sin(u * PI)
		var y := q.y - slack * (0.075 * h * (1.0 - sl * 0.4) if q.y > eave * 0.5 else 0.0)
		var fold := 0.03 * sin(u * 14.0 + sl * 3.0 + ph) * sl + 0.022 * sin(u * 23.0 - sl * 5.0 + ph * 2.0) * sl
		if q.y > eave * 0.5 and k != 4:
			y += fold - 0.05 * h * slack * sin(sl * PI) * (1.2 if q.x > 0.0 else 0.6)
		var z := q.x * (1.0 - 0.05 * slack * (1.0 if k in [0, 8] else 0.0)) + (fold * 1.4 if q.y < eave * 0.5 else 0.0)
		return o + Vector3(-a + w * u, maxf(y, 0.01), z)
	for half in 2:                      # two lengths of cloth, sewn together along the ridge
		var rows: Array = []
		for k in range(half * 4, half * 4 + 5):
			var row: Array = []
			for i in steps + 1:
				row.append(pt.call(i, k))
			rows.append(row)
		rows.reverse()
		b.skin(rows, col if half == 1 else b.tone(col, 0.5))
	for q in [[1, 5, Color(0.46, 0.42, 0.32)], [steps - 2, 6, col.darkened(0.3)]]:        # sewn-on patches
		var p0: Vector3 = pt.call(q[0], q[1])
		var p1: Vector3 = pt.call(q[0] + 1, q[1])
		var p2: Vector3 = pt.call(q[0], q[1] + 1)
		var nn := (p2 - p0).cross(p1 - p0).normalized()
		b.splat(p0.lerp(p1, 0.6).lerp(p2, 0.4) + nn * 0.02, nn, Vector2(0.2, 0.15) * b.rnd(0.8, 1.2), q[2], 5)
	for s: float in [-1.0, 1.0]:
		var iu := 0 if s < 0.0 else steps
		for k in 4:
			if s > 0.0 and k > 0:       # the front flap stands open
				continue
			for t in 2:
				var p: Vector3 = pt.call(iu, k if t == 0 else 8 - k)
				var q: Vector3 = pt.call(iu, k + 1 if t == 0 else 7 - k)
				b.quad(p, Vector3(p.x, o.y, o.z), Vector3(p.x, q.y, o.z), q, col.darkened(0.12))
		if s > 0.0:                     # rolled aside and tied
			b.tube(o + Vector3(a, 0.04, e * 0.82), o + Vector3(a, h * 0.8, e * 0.16), 0.06, 0.03, col.darkened(0.1), 7)
	b.m(MB.WOOD)
	for s: float in [-1.0, 1.0]:
		b.tube(Vector3(o.x + s * (a - 0.03) + b.rnd(-0.04, 0.04), o.y, o.z), Vector3(o.x + s * (a - 0.03), o.y + h + b.rnd(0.06, 0.2), o.z + b.rnd(-0.04, 0.04)), 0.034, 0.028, P.WOOD, 7)
	b.m(MB.FABRIC)
	for s: float in [-1.0, 1.0]:
		for t: float in [-1.0, 1.0]:
			var peg := o + Vector3(s * (a + b.rnd(0.16, 0.34)), 0.02, t * (e + b.rnd(0.24, 0.42)))
			if s < 0.0 and t > 0.0:      # this one has come loose
				b.pipe([pt.call(0, 7), o + Vector3(-a - 0.06, 0.1, e * 1.02), o + Vector3(-a - 0.2, 0.015, e * 1.2), o + Vector3(-a - 0.12, 0.015, e * 1.4)], 0.009, P.ROPE, 4)
				continue
			b.m(MB.FABRIC)
			b.tube(pt.call(0 if s < 0.0 else steps, 1 if t < 0.0 else 7), peg, 0.009, 0.009, P.ROPE, 4)
			b.m(MB.WOOD)
			b.obox(peg + Vector3(0, 0.04, 0), Vector3(0.035, 0.16, 0.035), Vector3(0.3 * t, 0, 0.3 * s), P.WOOD_D)
			b.m(MB.FABRIC)
	b.m(-1)


static func _medbay(b: MB, lv: int, sx: float, sz: float, power: bool, lamps: Array) -> void:
	var canvas := Color(0.66, 0.65, 0.56)
	tent(b, Vector3(-0.1, 0, -0.05), sx - 0.5, sz - 0.4, 1.75, canvas)
	b.m(MB.CARD)
	# red cross on the slope that faces the camera
	var n := Vector3(0, 0.75, 0.66).normalized()
	var o := Vector3(-0.1, 1.22, (sz - 0.4) * 0.5 * 0.46) + n * 0.02
	var tilt := Vector3(-atan2(n.y, n.z), 0, 0)
	b.obox(o, Vector3(0.5, 0.15, 0.012), tilt, P.RED, 0.0)
	b.obox(o, Vector3(0.15, 0.5, 0.013), tilt, P.RED, 0.0)
	b.m(MB.PAINT)
	b.box(-1.3, 0, 0.95, 0.5, 0.4, 0.3, P.WHITE)
	b.m(MB.CARD)
	b.box(-1.3, 0.1, 1.103, 0.06, 0.2, 0.008, P.RED, 0.0)
	b.box(-1.3, 0.17, 1.103, 0.2, 0.06, 0.009, P.RED, 0.0)
	if lv >= 2:     # field bed
		b.m(MB.PAINT)
		for q in [Vector3(1.28, 0, -0.45), Vector3(1.78, 0, -0.45), Vector3(1.28, 0, 0.85), Vector3(1.78, 0, 0.85)]:
			b.box(q.x, 0, q.z, 0.04, 0.36, 0.04, P.STEEL)
		b.m(MB.FABRIC)
		b.box(1.53, 0.34, 0.2, 0.6, 0.07, 1.5, Color(0.36, 0.43, 0.32))
		b.tbox(1.53, 0.41, -0.38, 0.46, 0.1, 0.26, 0.4, 0.2, P.WHITE)
		b.box(1.53, 0.41, 0.4, 0.62, 0.04, 0.9, Color(0.5, 0.36, 0.3))
	if lv >= 3:
		b.m(MB.PAINT)
		b.box(-1.75, 0, 0.35, 0.4, 1.1, 0.4, Color(0.78, 0.79, 0.77))
		for k in 3:
			b.box(-1.75, 0.1 + k * 0.33, 0.56, 0.34, 0.29, 0.015, Color(0.84, 0.85, 0.83))
			b.box(-1.64, 0.22 + k * 0.33, 0.575, 0.03, 0.08, 0.02, P.STEEL)
	if lv >= 4:     # bench with the microscope and three vials
		b.m(MB.PAINT)
		b.box(-0.6, 0, 1.2, 0.86, 0.6, 0.4, Color(0.72, 0.75, 0.74))
		b.box(-0.82, 0.6, 1.2, 0.18, 0.04, 0.2, P.BLACK)
		b.rod(Vector3(-0.82, 0.63, 1.13), Vector3(-0.82, 0.88, 1.12), 0.05, P.BLACK)
		b.tube(Vector3(-0.82, 0.74, 1.24), Vector3(-0.82, 0.96, 1.15), 0.03, 0.026, P.WHITE, 8)
		for k in 3:
			b.cyl(-0.5 + k * 0.1, 0.6, 1.22, 0.026, 0.026, 0.14, P.glow(Color(0.35, 0.95, 0.85)), 7)
	if power:
		_lamp(b, lamps, Vector3(-0.1, 1.3, 0.2), Color(0.85, 0.95, 1.0))
	b.m(-1)


static func _water(b: MB, lv: int) -> void:
	var pos := [Vector3(-0.4, 0, 0.1), Vector3(0.45, 0, 0.35), Vector3(0.45, 0, -0.42)]
	for i in mini(lv, 3):
		var q: Vector3 = pos[i]
		b.at(q.x, 0, q.z).m(MB.PAINT)
		var r := 0.3
		b.lathe(Vector3.ZERO, [Vector2(0, 0), Vector2(r, 0), Vector2(r, 0.28), Vector2(r + 0.016, 0.3), Vector2(r, 0.32), Vector2(r, 0.58), Vector2(r + 0.016, 0.6), Vector2(r, 0.62), Vector2(r, 0.88), Vector2(r - 0.02, 0.88), Vector2(r - 0.03, 0.8)], [Color(0.25, 0.36, 0.48), Color(0.34, 0.4, 0.36), Color(0.48, 0.36, 0.24)][i], 16)
		b.m(MB.RUBBER, 0.95)
		b.cyl(0, 0.76, 0, r - 0.02, r - 0.02, 0.03, Color(0.12, 0.17, 0.2), 16)
		b.m(MB.PAINT)
		b.tube(Vector3(0, 0.14, r - 0.01), Vector3(0, 0.14, r + 0.07), 0.02, 0.02, Color(0.7, 0.56, 0.3), 7)
		b.home()
	b.m(MB.WOOD)
	for q in [Vector3(-0.95, 0, -0.85), Vector3(0.95, 0, -0.85)]:
		b.cyl(q.x, 0, q.z, 0.035, 0.03, 1.75, P.WOOD, 7)
	for q in [Vector3(-0.95, 0, 0.1), Vector3(0.95, 0, 0.1)]:
		b.cyl(q.x, 0, q.z, 0.03, 0.028, 1.3, P.WOOD, 7)
	# tarpaulin that catches the rain, sagging toward the barrel
	b.m(MB.FABRIC, 0.6)
	var rows: Array = []
	for j in 6:
		var row: Array = []
		for i in 10:
			var u := i / 9.0
			var w := j / 5.0
			var s := sin(u * PI) * 0.24
			var hang := 0.06 * absf(sin(u * PI * 2.5)) * (1.0 if j == 5 else 0.0)            # tied at a few points, loose between
			row.append(Vector3(lerpf(-1.0, 1.0, u), lerpf(1.72, 1.28, w) - s * (0.4 + 0.6 * w) - hang + 0.015 * sin(u * 19.0 + w * 7.0), lerpf(-0.9, 0.16, w) + hang * 0.5))
		rows.append(row)
	rows[0][9] = Vector3.INF
	rows.reverse()
	b.skin(rows, Color(0.27, 0.37, 0.4))
	if lv >= 3:
		b.m(MB.PAINT)
		b.box(-0.75, 0, -0.5, 0.36, 0.5, 0.3, P.STEEL_D)
		b.pipe([Vector3(-0.55, 0.3, -0.5), Vector3(-0.2, 0.3, -0.55), Vector3(0.1, 0.2, -0.5), Vector3(0.2, 0.2, -0.45)], 0.025, P.STEEL, 7)
	b.m(MB.PAINT)
	b.cyl(-0.05, 0, 0.62, 0.11, 0.14, 0.22, P.STEEL, 10, P.BLACK)
	b.m(-1)


static func _smokehouse(b: MB, lv: int) -> void:
	if lv >= 2:
		var col := Color(0.46, 0.38, 0.3)
		var up := Vector3(0, 1.36, 0)
		var opt := {"gap": 0.02, "jut": 0.03, "miss": 0.07, "broken": 0.1, "loose": 0.14, "skew": 0.04}
		b.m(MB.RUBBER)
		b.box(0, 0.02, 0, 1.32, 1.34, 1.08, Color(0.04, 0.036, 0.032), 0.0)
		b.m(MB.WOOD)
		for s in [-1.0, 1.0]:
			for t in [-1.0, 1.0]:
				b.plank(Vector3(s * 0.71, 0, t * 0.585), Vector3(s * (0.71 + b.rnd(-0.02, 0.03)), 1.38, t * (0.585 + b.rnd(-0.02, 0.03))), Vector3.RIGHT, 0.09, 0.09, P.WOOD_D)
		b.boards(Vector3(0.71, 0.02, 0.6), up, Vector3(-1.42, 0, 0), 0.026, 0.19, col, opt)
		b.boards(Vector3(0.725, 0.02, -0.585), up, Vector3(0, 0, 1.17), 0.026, 0.19, col, opt)
		b.boards(Vector3(-0.71, 0.02, -0.6), up, Vector3(1.42, 0, 0), 0.026, 0.19, col, opt)
		b.boards(Vector3(-0.725, 0.02, 0.585), up, Vector3(0, 0, -1.17), 0.026, 0.19, col, opt)
		b.m(MB.SIDING)
		b.gable(0, 1.35, 0, 1.44, 0.47, 1.2, col.darkened(0.15), true)
		b.m(MB.WOOD)
		for s: float in [1.0, -1.0]:
			b.boards(Vector3(-0.86 * s, 1.31, 0.8 * s), Vector3(1.72 * s, 0, 0), Vector3(0, 0.54, -0.78 * s), 0.03, 0.17, Color(0.42, 0.34, 0.27), {"gap": 0.012, "jut": 0.08, "miss": 0.08, "broken": 0.14, "loose": 0.16, "skew": 0.05})
		b.plank(Vector3(-0.9, 1.86, 0.05), Vector3(0.88, 1.885, 0.04), Vector3(0, -0.5, 1), 0.15, 0.028, P.WOOD_D, 0.0, 0.1)
		b.m(MB.CORR, 0.45)
		b.sheet(Vector3(-0.72, 1.4, 0.74), Vector3(-0.1, 1.42, 0.72), Vector3(-0.12, 1.74, 0.26), Vector3(-0.68, 1.75, 0.25), Color(0.44, 0.32, 0.25), 0.012, 0.1)
		# the door hangs on one hinge and stands ajar
		b.m(MB.WOOD)
		var keep := b.xf
		b.xf = keep * Transform3D(Basis(Vector3.UP, -0.3) * Basis(Vector3(0, 0, 1), -0.045), Vector3(-0.3, 0.05, 0.63))
		b.boards(Vector3(0.6, 0, 0), Vector3(0, 1.14, 0), Vector3(-0.58, 0, 0), 0.026, 0.17, P.WOOD, {"gap": 0.014, "jut": 0.03, "broken": 0.1})
		for y: float in [0.22, 0.86]:
			b.plank(Vector3(0.02, y, 0.015), Vector3(0.58, y + b.rnd(-0.02, 0.02), 0.015), Vector3.UP, 0.08, 0.024, P.WOOD_D)
		b.m(MB.PAINT)
		b.box(0.5, 0.56, 0.02, 0.03, 0.12, 0.03, P.STEEL)
		b.xf = keep
		b.m(MB.RUST)
		b.tube(Vector3(0.45, 1.5, -0.1), Vector3(0.5, 2.22, -0.13), 0.08, 0.08, Color(0.4, 0.34, 0.3), 9)
		b.tube(Vector3(0.5, 2.24, -0.13), Vector3(0.53, 2.34, -0.12), 0.13, 0.03, Color(0.36, 0.3, 0.27), 9)
		b.m(MB.BARK)
		for k in 5:
			b.tube(Vector3(0.95, 0.08 + (k / 3) * 0.14, -0.35 + (k % 3) * 0.16 + (k / 3) * 0.08), Vector3(1.35, 0.08 + (k / 3) * 0.14, -0.35 + (k % 3) * 0.16 + (k / 3) * 0.08), 0.07, 0.065, Flora3D.BARK_C, 7, P.WOOD_L)
	else:
		b.m(MB.WOOD)
		for x in [-0.75, 0.75]:
			b.rod(Vector3(x, 0, -0.18), Vector3(x, 1.5, 0.02), 0.06, P.WOOD_D)
			b.rod(Vector3(x, 0, 0.22), Vector3(x, 1.5, 0.02), 0.06, P.WOOD_D)
		b.tube(Vector3(-0.85, 1.42, 0.02), Vector3(0.85, 1.42, 0.02), 0.03, 0.03, P.WOOD, 7)
		b.m(MB.FABRIC, 0.7)
		for k in 5:
			b.ellipsoid(Vector3(-0.5 + k * 0.25, 1.14, 0.02), Vector3(0.07, 0.2, 0.045), Color(0.5, 0.24, 0.18).darkened(0.1 * (k % 2)))
			b.tube(Vector3(-0.5 + k * 0.25, 1.3, 0.02), Vector3(-0.5 + k * 0.25, 1.42, 0.02), 0.006, 0.006, P.ROPE, 4)
		b.m(MB.CONCRETE, 0.35)
		for k in 8:
			var a := k * TAU / 8.0
			b.ellipsoid(Vector3(cos(a) * 0.38, 0.05, sin(a) * 0.3), Vector3(0.1, 0.08, 0.09), Color(0.34, 0.33, 0.32))
		b.m(MB.BARK)
		for k in 3:
			var a := k * 1.1
			b.tube(Vector3(-cos(a) * 0.24, 0.05, -sin(a) * 0.2), Vector3(cos(a) * 0.24, 0.1, sin(a) * 0.2), 0.04, 0.035, Color(0.22, 0.18, 0.16), 6)
		b.ball(0, 0.07, 0, 0.1, P.glow(Color(1.0, 0.4, 0.14)), 0.5)
	b.m(-1)


static func _tent(b: MB, lv: int, sx: float, sz: float, power: bool, lamps: Array) -> void:
	var olive := Color(0.4, 0.45, 0.3)
	if lv == 1:
		tent(b, Vector3.ZERO, 2.3, 1.7, 1.2, olive)
	else:
		tent(b, Vector3(-0.1, 0, -0.1), sx - 0.5, sz - 0.4, 1.8, olive)
		b.m(MB.FABRIC)
		b.tube(Vector3(1.25, 0.1, 0.85), Vector3(1.25, 0.1, 1.25), 0.1, 0.1, Color(0.46, 0.3, 0.24), 10)
		b.m(MB.WOOD)
		b.box(-1.0, 0, 1.15, 0.5, 0.36, 0.36, P.WOOD)
	if lv >= 3:
		b.m(MB.RUST)
		b.cyl(0.9, 1.0, -0.35, 0.06, 0.06, 1.15, Color(0.38, 0.33, 0.3), 8)
		b.cyl(0.9, 2.15, -0.35, 0.1, 0.03, 0.08, Color(0.34, 0.29, 0.26), 8)
	if power or lv >= 3:
		b.m(MB.WOOD)
		b.cyl(-1.35, 0, 0.95, 0.03, 0.03, 1.35, P.WOOD_D, 6)
		_lamp(b, lamps, Vector3(-1.35, 1.2, 1.0), Color(1.0, 0.78, 0.45), 4.0, 1.0)
	b.m(-1)


static func _storage(b: MB, lv: int) -> void:
	var cols := [Color(0.54, 0.44, 0.3), Color(0.34, 0.4, 0.28), Color(0.56, 0.5, 0.4), Color(0.38, 0.41, 0.43), Color(0.58, 0.26, 0.18)]
	for i in lv + 1:
		var ox := -1.0 + i * 1.02
		b.m(MB.WOOD)
		for x in [-0.47, 0.47]:
			for z in [-0.2, 0.2]:
				b.box(ox + x, 0, z, 0.06, 1.85, 0.06, P.WOOD_D)
		var full := 0.4 + 0.3 * lv
		for k in 4:
			var y := 0.12 + k * 0.5
			b.m(MB.WOOD)
			for j in 2:              # they bend under what lies on them
				b.plank(Vector3(ox - 0.52, y + 0.018, -0.12 + j * 0.24), Vector3(ox + 0.52, y + 0.018 + b.rnd(-0.015, 0.015), -0.12 + j * 0.24), Vector3(0, 0, 1), 0.21, 0.03, P.WOOD, 0.0, 0.08 if b.odds(0.15) else 0.0, 0.025)
			var n := int(full * 3.0 + 0.5) if k < 3 else int(full * 2.0)
			for q in mini(n, 3):
				var hh := 0.2 + ((q + k + i) % 3) * 0.06
				var cc: Color = cols[(q * 2 + k + i) % 5]
				b.m([MB.CARD, MB.PAINT, MB.WOOD][(q + k) % 3])
				b.rbox(ox - 0.31 + q * 0.31, y + 0.035, 0, 0.26, hh, 0.32, 0.06 * ((q + k) % 3 - 1), cc)
				b.m(MB.CARD)
				b.box(ox - 0.31 + q * 0.31, y + 0.1, 0.17, 0.1, 0.06, 0.006, Color(0.72, 0.7, 0.6), 0.0)
	b.m(-1)
