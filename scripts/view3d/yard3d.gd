class_name Yard3D
extends Node3D
## What makes the camp a place where people live: models that only stand there (they go through the Models3D table, so
## the map places them like the town's furniture), strings of lights over the yard, and wardens who sit around.

const P := preload("res://scripts/view3d/props3d.gd")
const BULB := Color(1.0, 0.76, 0.42)

var view: View3D
var folk: Array = []             # [Rig3D, pose, yaw, next look (s), yaw now]
var beam: SpotLight3D = null     # the searchlight on the lookout
var t := 0.0


func setup(v: View3D) -> void:
	view = v


# ------------------------------------------------------------------ models (front to +Z)
## false: not one of these.
static func build(name_: String, b: MB) -> bool:
	match name_:
		"firebarrel":
			_firebarrel(b)
		"bivouac":
			_bivouac(b)
		"spool":
			_spool(b)
		"stump":
			_stump(b)
		"cargo":
			_cargo(b)
		"laundry":
			_laundry(b)
		"board":
			_board(b)
		"duck":
			_duck(b)
		"litpole":
			_litpole(b)
		"jerry":
			_jerry(b)
		"kettle":
			_kettle(b)
		"pickup":
			P._truck(b)
		"camptable":
			_camptable(b)
		"dummy":
			_dummy(b)
		"lookout":
			_lookout(b)
		"plankbench":
			_plankbench(b)
		_:
			return false
	return true


## Oil drum with a fire in it, burnt through near the bottom.
static func _firebarrel(b: MB) -> void:
	b.m(MB.RUST, 0.35)
	var keep := b.age
	b.age = 0.0
	b.lathe(Vector3.ZERO, [Vector2(0, 0.02), Vector2(0.28, 0.02), Vector2(0.28, 0.28), Vector2(0.296, 0.3), Vector2(0.28, 0.32), Vector2(0.28, 0.56),
		Vector2(0.296, 0.58), Vector2(0.28, 0.6), Vector2(0.28, 0.84), Vector2(0.298, 0.85), Vector2(0.298, 0.875), Vector2(0.262, 0.875), Vector2(0.258, 0.7)], Color(0.36, 0.29, 0.25), 18)
	b.m(MB.CARD)
	for k in 9:                # holes burnt through, no two alike
		var a := TAU * k / 9.0 + b.rnd(-0.15, 0.15)
		var d := Vector3(cos(a), 0, sin(a))
		b.splat(d * 0.285 + Vector3(0, b.rnd(0.12, 0.26), 0), d, Vector2(b.rnd(0.025, 0.06), b.rnd(0.03, 0.06)), P.glow(Color(1.0, 0.36, 0.1)), 6)
	b.age = keep
	for k in 3:
		var a := b.rnd(0.0, TAU) if k else 0.9
		b.dent(0, Vector3(cos(a) * 0.28, b.rnd(0.4, 0.86), sin(a) * 0.28), b.rnd(0.12, 0.2), -Vector3(cos(a), 0.3, sin(a)) * b.rnd(0.04, 0.07))
	b.m(MB.CARD)
	b.cyl(0, 0.72, 0, 0.246, 0.246, 0.02, P.glow(Color(1.0, 0.33, 0.08)), 14)
	b.m(MB.BARK)
	for k in 5:
		var a := TAU * k / 5.0 + b.rnd(-0.3, 0.3)
		b.tube(Vector3(-cos(a) * 0.12, 0.55, -sin(a) * 0.12), Vector3(cos(a) * b.rnd(0.22, 0.36), b.rnd(0.92, 1.16), sin(a) * b.rnd(0.22, 0.36)), 0.036, 0.028, Color(0.2, 0.17, 0.15), 6)
	b.m(MB.WOOD)
	b.plank(Vector3(0.3, 0.03, 0.42), Vector3(0.78, 0.03, 0.06), Vector3(0.6, 0, 0.8), 0.15, 0.04, P.WOOD_D, 0.0, 0.08)
	b.plank(Vector3(0.28, 0.07, 0.22), Vector3(0.74, 0.1, 0.3), Vector3(0, 0, 1), 0.13, 0.04, P.WOOD, 0.07)
	b.plank(Vector3(0.36, 0.11, 0.46), Vector3(0.56, 0.12, -0.02), Vector3(1, 0, 0), 0.1, 0.035, P.WOOD_L, 0.0, 0.06)
	b.settle(Vector2(0.03, -0.04))
	b.m(-1)


## Small ridge tent, open to the front: a bed roll inside, a pack and boots before it.
static func _bivouac(b: MB) -> void:
	var from := b.v.size()
	Camp3D.tent(b, Vector3(0, 0, 0), 2.35, 1.65, 1.22, Color(0.43, 0.46, 0.33))
	b.m(MB.FABRIC, 0.4)
	b.box(0.3, 0.02, 0.08, 1.75, 0.07, 0.62, Color(0.28, 0.31, 0.36))
	b.box(0.05, 0.08, 0.08, 1.2, 0.05, 0.64, Color(0.5, 0.31, 0.25))
	b.tube(Vector3(1.0, 0.16, -0.2), Vector3(1.0, 0.16, 0.36), 0.08, 0.08, Color(0.6, 0.57, 0.48), 10)
	b.m(MB.PAINT)
	b.cyl(1.28, 0.0, -0.46, 0.06, 0.07, 0.14, P.STEEL, 9, P.BLACK)
	b.m(MB.RUBBER)
	for s in [0.0, 0.14]:
		b.box(1.24, 0, 0.42 + s, 0.26, 0.07, 0.09, Color(0.2, 0.16, 0.13))
		b.box(1.16, 0.07, 0.42 + s, 0.1, 0.17, 0.09, Color(0.2, 0.16, 0.13))
	b.m(-1)
	b.turn(from, -PI * 0.5)


## A cable reel laid flat: the camp's round table.
static func _spool(b: MB) -> void:
	b.m(MB.WOOD)
	for y: float in [0.025, 0.625]:          # each flange is cut out of boards
		var yaw := b.rnd(-0.2, 0.2) + (0.8 if y > 0.1 else 0.0)
		var d := Vector3(cos(yaw), 0, sin(yaw))
		var s := Vector3(-d.z, 0, d.x)
		var gone := b._rng.randi() % 5
		for k in 5:
			var off := (k - 2) * 0.186
			var l := sqrt(maxf(0.02, 0.49 * 0.49 - off * off))
			var c := Vector3(0, y + b.rnd(-0.006, 0.008), 0) + s * off
			var br := 0.09 if k == gone and y > 0.1 else 0.0
			b.plank(c - d * l, c + d * l * (0.45 if br > 0.0 else 1.0), s, 0.178, 0.05, P.WOOD if k % 2 else P.WOOD_L, 0.0, br)
	b.m(MB.RUBBER, 0.6)
	for k in 7:
		b.lathe(Vector3(0, 0.055 + k * 0.077, 0), [Vector2(0.3, 0), Vector2(0.335, 0.038), Vector2(0.3, 0.076)], Color(0.13, 0.13, 0.14), 18)
	b.pipe([Vector3(0.3, 0.1, 0.1), Vector3(0.5, 0.03, 0.3), Vector3(0.66, 0.025, 0.12), Vector3(0.82, 0.025, 0.3)], 0.024, Color(0.13, 0.13, 0.14), 6)
	b.m(MB.PAINT)
	b.cyl(0.16, 0.65, 0.12, 0.045, 0.05, 0.1, Color(0.62, 0.2, 0.16), 10, P.BLACK)
	b.cyl(-0.2, 0.65, -0.05, 0.045, 0.05, 0.1, P.WHITE, 10, P.BLACK)
	b.cyl(0.05, 0.65, -0.24, 0.07, 0.07, 0.14, Color(0.45, 0.5, 0.4), 10)
	b.m(MB.CARD)
	for k in 4:
		b.rbox(-0.06 + k * 0.05, 0.655 + k * 0.002, 0.2 - (k % 2) * 0.05, 0.06, 0.002, 0.09, 0.5 * k, Color(0.78, 0.76, 0.68), 0.0)
	b.m(-1)


## Chopping block with the axe in it, split wood around.
static func _stump(b: MB) -> void:
	b.m(MB.BARK)
	var ring := func(y: float, r: float, rough: float) -> Array:
		var out: Array = []
		for k in 12:
			var a := TAU * k / 12.0
			var rr := r * (1.0 + rough * sin(a * 5.0 + 1.0) + rough * 0.6 * sin(a * 3.0))
			out.append(Vector3(cos(a) * rr, y, -sin(a) * rr))
		return out
	b.loft([ring.call(-0.02, 0.33, 0.13), ring.call(0.1, 0.275, 0.07), ring.call(0.41, 0.24, 0.03)], Flora3D.BARK_C, false)
	b.m(MB.WOOD)
	b.fan(ring.call(0.41, 0.24, 0.03), Vector3(0.01, 0.425, 0.0), P.WOOD_L)
	b.rod(Vector3(0.0, 0.5, 0.0), Vector3(0.42, 0.9, 0.12), 0.036, P.WOOD_L)
	b.m(MB.PAINT, 0.7)
	b.obox(Vector3(-0.01, 0.47, 0), Vector3(0.1, 0.22, 0.045), Vector3(0, -0.25, 0.8), P.STEEL)
	b.m(MB.WOOD)
	for k in 10:             # split wood, each piece three-sided
		var a := b.rnd(0.0, TAU)
		var r := b.rnd(0.36, 0.56)
		var l := b.rnd(0.15, 0.2)
		var yaw := b.rnd(0.0, PI)
		var d := Vector3(cos(yaw), 0, sin(yaw))
		var s := Vector3(-d.z, 0, d.x)
		var o := Vector3(cos(a) * r, 0.002, sin(a) * r)
		var rings: Array = []
		for t: float in [-l, l]:
			var w := b.rnd(0.05, 0.075)
			rings.append([o + d * t - s * w, o + d * t + s * w, o + d * t + s * b.rnd(0.0, 0.03) + Vector3(0, w * 1.5, 0), o + d * t - s * 0.015 + Vector3(0, w * 1.55, 0)])
		b.beam(rings, b.tone(P.WOOD_L if b.odds(0.6) else P.WOOD, 0.8))
	b.m(-1)


## Supplies on pallets, most of them under a tarpaulin held down with rope.
static func _cargo(b: MB) -> void:
	b.m(MB.WOOD)
	for x: float in [-0.72, 0.72]:
		for k in 3:
			b.box(x, 0, -0.55 + k * 0.55, 1.3, 0.09, 0.1, P.WOOD_D)
		b.boards(Vector3(x + 0.65, 0.12, 0.65), Vector3(0, 0, -1.3), Vector3(-1.3, 0, 0), 0.03, 0.22, P.WOOD, {"gap": 0.06, "jut": 0.05, "broken": 0.2, "loose": 0.1})
	var crate := MB.new()
	crate.old(1.0, 77)
	P.box_of_boards(crate, 0.8, 0.58, 0.74, Color(0.5, 0.4, 0.28), 0)
	b.add(crate, Transform3D(Basis(Vector3.UP, 0.07), Vector3(1.0, 0.12, -0.2)))
	b.m(MB.PAINT)
	b.rbox(0.94, 0.75, -0.26, 0.5, 0.24, 0.36, 0.22, P.OLIVE)
	b.rbox(0.98, 0.85, -0.08, 0.1, 0.06, 0.016, 0.22, P.STEEL)
	b.m(MB.CARD)
	b.rbox(0.96, 0.12, 0.42, 0.42, 0.3, 0.32, 0.2, Color(0.6, 0.48, 0.34))
	b.m(MB.FABRIC)
	P.bag(b, Vector3(1.32, 0.22, 0.5), 0.5, 0.5, 0.3, 0.22, Color(0.58, 0.52, 0.38))
	P.bag(b, Vector3(1.36, 0.1, 0.78), -0.3, 0.5, 0.34, 0.18, Color(0.5, 0.46, 0.34))
	# the tarpaulin: a cloth over two lumps, in folds, one corner thrown back
	b.m(MB.FABRIC, 0.6)
	var h := func(x: float, z: float) -> float:
		var l := 1.12 * smoothstep(0.84, 0.46, absf(x + 0.95)) * smoothstep(0.88, 0.46, absf(z))
		var r := 0.78 * smoothstep(0.8, 0.42, absf(x + 0.1)) * smoothstep(0.86, 0.44, absf(z))
		var k := maxf(l, r)
		var hang := 4.0 * k * (1.12 - k) / 1.26          # folds where it hangs down, flat on top
		return maxf(k, 0.03) + hang * 0.05 * sin((x * absf(z) + z) * 9.0 + x * 13.0) + 0.02 * sin(x * 4.0 + z * 6.0)
	var nx := 14
	var nz := 11
	var rows: Array = []
	for j in nz + 1:
		var row: Array = []
		for i in nx + 1:
			var x := lerpf(-1.66, 0.6, float(i) / nx) + 0.04 * sin(j * 2.3)
			var z := lerpf(-0.96, 0.96, float(j) / nz) + 0.04 * sin(i * 1.9)
			row.append(Vector3.INF if i > nx - 2 and j > nz - 4 or i == nx - 2 and j == nz else Vector3(x, h.call(x, z), z))
		rows.append(row)
	rows.reverse()
	b.skin(rows, Color(0.3, 0.36, 0.33), false)
	b.sheet(Vector3(0.1, 0.8, 0.42), Vector3(0.52, 0.68, 0.3), Vector3(0.5, 0.64, -0.2), Vector3(0.02, 0.83, -0.1), Color(0.4, 0.42, 0.36), 0.03, 0.12, 3, 3)      # its lighter underside
	for q in [[-1.1, 0.18, 0.24, 0.2], [-0.5, 0.5, 0.2, 0.16]]:         # patches sewn on
		b.splat(Vector3(q[0], float(h.call(q[0], q[1])) + 0.022, q[1]), Vector3(0, 1, 0.12 if q[1] < 0.4 else 0.9), Vector2(q[2], q[3]), Color(0.44, 0.4, 0.3), 5)
	b.m(MB.FABRIC)
	for x: float in [-1.24, -0.7, -0.1]:
		var pts: Array = []
		for k in 13:
			var z := lerpf(-1.0, 1.0, k / 12.0)
			pts.append(Vector3(x + 0.05 * z * signf(x + 0.7) + 0.015 * sin(k * 2.0), maxf(0.02, float(h.call(x, z)) + 0.016), z))
		b.pipe(pts, 0.012, P.ROPE.darkened(0.1), 5)
	b.m(MB.RUBBER)           # an old tyre holds it down
	b.lathe(Vector3(-1.0, 1.12, -0.12), [Vector2(0.2, 0.01), Vector2(0.28, 0.0), Vector2(0.32, 0.05), Vector2(0.32, 0.12), Vector2(0.28, 0.16), Vector2(0.2, 0.15), Vector2(0.19, 0.08), Vector2(0.2, 0.01)], Color(0.13, 0.13, 0.14), 16)
	b.m(-1)


## Washing on a line between two posts.
static func _laundry(b: MB) -> void:
	b.m(MB.WOOD)
	b.tube(Vector3(-1.46, 0, 0.03), Vector3(-1.38, 1.9, 0), 0.05, 0.036, P.WOOD, 8)
	b.tube(Vector3(1.5, 0, -0.02), Vector3(1.39, 1.86, 0), 0.046, 0.036, P.WOOD_D, 8)
	b.tube(Vector3(-1.95, 0, 0.2), Vector3(-1.42, 1.1, 0.02), 0.035, 0.03, P.WOOD_D, 7)
	b.m(MB.FABRIC, 0.4)
	b.cable(Vector3(-1.4, 1.78, 0), Vector3(1.4, 1.78, 0), 0.16, 0.009, P.ROPE, 10)
	var wave := func(x: float, y: float) -> float:
		return 0.06 * sin(x * 11.0 + y * 3.0) * (1.0 - clampf((y - 0.7) / 1.0, 0.0, 1.0))
	for c in [[-0.95, 0.56, 0.72, Color(0.56, 0.55, 0.5), 0.0], [-0.28, 0.44, 0.94, Color(0.3, 0.36, 0.28), 0.1], [0.35, 0.62, 0.5, Color(0.55, 0.28, 0.22), -0.13], [0.98, 0.36, 0.8, Color(0.34, 0.38, 0.46), 0.05]]:
		var x: float = c[0]
		var w: float = c[1]
		var ln: float = c[2]
		var top := 1.78 - 0.16 * sin(PI * (x + 1.4) / 2.8)
		var rows: Array = []
		for j in 5:
			var row: Array = []
			for i in 6:
				var u := i / 5.0
				var v := 1.0 - j / 4.0
				var xx := x + (u - 0.5) * w * (1.0 - 0.1 * v)
				var yy: float = top - v * ln - (u - 0.5) * c[4] * v - 0.03 * sin(u * PI) * (1.0 - v)
				row.append(Vector3.INF if j == 0 and i == int(x * 7.0 + 9.0) % 6 else Vector3(xx, yy, wave.call(xx, yy)))        # torn at the hem
			rows.append(row)
		b.skin(rows, c[3])
	b.m(-1)


## Notice board under a little roof: orders, a map of the woods, missing people.
static func _board(b: MB) -> void:
	b.m(MB.BARK)
	b.tube(Vector3(-0.9, -0.02, -0.02), Vector3(-0.86, 2.18, -0.03), 0.062, 0.05, Flora3D.BARK_C, 8, P.WOOD_L)
	b.tube(Vector3(0.84, -0.02, -0.03), Vector3(0.9, 2.02, -0.02), 0.055, 0.048, Flora3D.BARK_C, 8, P.WOOD_L)
	b.m(MB.WOOD)
	b.boards(Vector3(-0.96, 0.8, 0.045), Vector3(1.92, 0, 0), Vector3(0, 1.02, 0), 0.028, 0.2, P.WOOD, {"gap": 0.02, "jut": 0.09, "broken": 0.12, "loose": 0.1, "skew": 0.05, "back": Color(0.1, 0.08, 0.06)})
	b.plank(Vector3(-0.2, 0.0, -0.5), Vector3(-0.1, 1.5, -0.05), Vector3.RIGHT, 0.1, 0.04, P.WOOD_D)        # propped up from behind
	# a little roof of slabs, one has slid down
	for s: float in [-1.0, 1.0]:
		var sl := Vector3(0, 0.23, -0.32 * s).normalized()
		for k in 8:
			var x := -1.0 + k * 0.265
			if s > 0.0 and k == 5:
				continue
			var off := sl * (-0.12 if s > 0.0 and k == 2 else b.rnd(-0.03, 0.03))
			b.plank(Vector3(x + 0.07, 1.93, 0.34 * s) + off, Vector3(x + 0.07 + b.rnd(-0.02, 0.02), 2.2, 0.0) + off, Vector3.RIGHT, b.rnd(0.22, 0.3), 0.022, Color(0.4, 0.33, 0.27))
	b.plank(Vector3(-1.1, 2.215, 0.0), Vector3(1.12, 2.2, 0.0), Vector3(0, 0, 1), 0.12, 0.03, P.WOOD_D)
	b.m(MB.CARD)
	var z := 0.06
	b.sheet(Vector3(-0.74, 1.04, z), Vector3(-0.17, 1.0, z), Vector3(-0.14, 1.63, z), Vector3(-0.71, 1.67, z), Color(0.55, 0.6, 0.45), 0.004, 0.06)
	b.obox(Vector3(-0.5, 1.3, z + 0.012), Vector3(0.34, 0.012, 0.004), Vector3(0, 0, 0.5), Color(0.4, 0.36, 0.26), 0.0)
	b.obox(Vector3(-0.38, 1.36, z + 0.012), Vector3(0.05, 0.05, 0.004), Vector3(0, 0, 0.4), P.RED, 0.0)
	for q in [[0.06, 1.3, 0.22, 0.3, 0.05], [0.34, 1.34, 0.2, 0.26, -0.14], [0.64, 1.22, 0.22, 0.32, 0.09], [0.1, 0.9, 0.24, 0.26, -0.05], [0.42, 0.86, 0.3, 0.22, 0.12]]:
		var bs := Basis(Vector3(0, 0, 1), q[4])
		var o := Vector3(q[0], q[1], z)
		var hx := Vector3(q[2] * 0.5, 0, 0)
		var hy := Vector3(0, q[3], 0)
		b.sheet(o + bs * -hx, o + bs * hx, o + bs * (hx + hy), o + bs * (hy - hx), Color(0.78, 0.74, 0.62), 0.003, 0.07, 2, 2)
		for k in 3:
			b.obox(Vector3(q[0], q[1] + q[3] * (0.35 + k * 0.17), z + 0.013), Vector3(q[2] * [0.7, 0.5, 0.62][k], 0.012, 0.003), Vector3(0, 0, q[4]), Color(0.36, 0.34, 0.32), 0.0)
	b.m(MB.BARK)
	b.settle(Vector2(-0.045, 0.02), 0.02)
	b.m(-1)


## Boards over the mud.
static func _duck(b: MB) -> void:
	b.m(MB.WOOD)
	for z: float in [-0.28, 0.28]:
		var s := b.rnd(-0.05, 0.05)
		b.plank(Vector3(b.rnd(-1.04, -0.9), 0.018, z + s), Vector3(b.rnd(0.9, 1.04), 0.018, z - s), Vector3(0, 0, 1), 0.1, 0.035, P.WOOD_D)
	var x := -0.97
	while x < 0.9:
		var w := b.rnd(0.12, 0.25)
		var q := b.rnd(0.0, 1.0)
		var a := Vector3(x + w * 0.5 + b.rnd(-0.035, 0.035), 0.05, -b.rnd(0.34, 0.5))
		var c := Vector3(x + w * 0.5 + b.rnd(-0.035, 0.035), 0.05, b.rnd(0.34, 0.5))
		var th := b.rnd(0.02, 0.03)
		if q < 0.11:                       # gone
			pass
		elif q < 0.22:                     # trodden through
			var m := a.lerp(c, b.rnd(0.4, 0.62))
			b.plank(a, Vector3(m.x - 0.02, 0.014, m.z - 0.03), Vector3(1, 0, 0), w, th, P.WOOD, 0.0, 0.07)
			b.plank(c, Vector3(m.x + 0.03, 0.02, m.z + 0.05), Vector3(1, 0, 0), w, th, P.WOOD, 0.0, 0.08)
		elif q < 0.32:                     # an end broken off
			b.plank(a, a.lerp(c, b.rnd(0.55, 0.8)), Vector3(1, 0, 0), w, th, P.WOOD, 0.0, 0.1)
		elif q < 0.41:                     # come loose, lies across its neighbours
			b.plank(a + Vector3(-0.1, 0.022, 0.06), c + Vector3(0.13, 0.03, 0.1), Vector3(1, 0, 0), w, th, P.WOOD_L)
		else:
			b.plank(a, c, Vector3(1, 0, 0), w, th, [P.WOOD, P.WOOD_L, P.WOOD_D.lightened(0.1)][b._rng.randi() % 3], 0.0, 0.0, b.rnd(0.0, 0.012))
		x += w + b.rnd(0.012, 0.05)
	b.m(-1)


## Post that carries the lights.
static func _litpole(b: MB) -> void:
	b.m(MB.WOOD)
	b.tube(Vector3(0, -0.03, 0), Vector3(0.0, 3.36, 0.0), 0.078, 0.048, P.WOOD_D, 8, P.WOOD)
	b.plank(Vector3(-0.3, 3.1, 0.05), Vector3(0.26, 3.17, 0.05), Vector3.UP, 0.08, 0.05, P.WOOD, 0.0, 0.05)
	if b.odds(0.6):          # it has been set straight once
		b.tube(Vector3(0.62, 0.0, b.rnd(-0.3, 0.3)), Vector3(0.03, 1.5, 0), 0.045, 0.036, P.WOOD_D, 7, P.WOOD_L)
	b.m(MB.FABRIC)
	b.lash(Vector3(0, 3.13, 0.02), Vector3.UP, Vector3.RIGHT, 0.08, P.ROPE.darkened(0.2))
	b.m(MB.CONCRETE, 0.4)
	for k in 6:
		var a := TAU * k / 6.0 + b.rnd(-0.3, 0.3)
		var r := b.rnd(0.08, 0.14)
		b.ellipsoid(Vector3(cos(a) * 0.18, 0.04, sin(a) * 0.18), Vector3(r, r * 0.75, r * 0.9), Color(0.38, 0.37, 0.36))
	b.m(-1)


static func _jerry(b: MB) -> void:
	b.m(MB.PAINT, 0.55)
	for q in [[-0.24, -0.1, 0.1, P.OLIVE], [0.0, -0.12, -0.05, P.OLIVE_D], [0.23, -0.08, 0.06, P.RED], [0.02, 0.24, 1.2, P.OLIVE]]:
		b.at(q[0], 0, q[1], q[2])
		b.tbox(0, 0, 0, 0.17, 0.42, 0.34, 0.16, 0.31, q[3])
		for s in [-1, 1]:
			b.obox(Vector3(s * 0.087, 0.22, 0), Vector3(0.012, 0.3, 0.03), Vector3(0.75, 0, 0), (q[3] as Color).darkened(0.2), 0.0)
			b.obox(Vector3(s * 0.087, 0.22, 0), Vector3(0.012, 0.3, 0.03), Vector3(-0.75, 0, 0), (q[3] as Color).darkened(0.2), 0.0)
		b.pipe([Vector3(0, 0.42, -0.1), Vector3(0, 0.47, -0.08), Vector3(0, 0.47, 0.06), Vector3(0, 0.42, 0.08)], 0.016, q[3], 5)
		b.cyl(0, 0.41, 0.13, 0.035, 0.035, 0.05, P.STEEL, 8)
		b.home()
	b.m(-1)


## Tripod with a kettle over the camp fire.
static func _kettle(b: MB) -> void:
	b.m(MB.BARK)
	for k in 3:
		var a := TAU * k / 3.0 + 0.4
		b.tube(Vector3(cos(a) * 0.82, 0, sin(a) * 0.82), Vector3(-cos(a) * 0.07, 1.62, -sin(a) * 0.07), 0.032, 0.026, Flora3D.BARK_C, 7)
	b.m(MB.PAINT)
	b.rod(Vector3(0, 1.48, 0), Vector3(0, 0.86, 0), 0.014, P.STEEL_D)
	b.lathe(Vector3(0, 0.55, 0), [Vector2(0, 0), Vector2(0.13, 0.01), Vector2(0.17, 0.08), Vector2(0.165, 0.18), Vector2(0.13, 0.22), Vector2(0.05, 0.24), Vector2(0.03, 0.28), Vector2(0, 0.285)], Color(0.15, 0.15, 0.16), 14)
	b.pipe([Vector3(-0.14, 0.75, 0), Vector3(-0.1, 0.87, 0), Vector3(0.1, 0.87, 0), Vector3(0.14, 0.75, 0)], 0.01, P.STEEL_D, 5)
	b.tube(Vector3(0.14, 0.66, 0), Vector3(0.27, 0.77, 0), 0.03, 0.018, Color(0.15, 0.15, 0.16), 7)
	b.m(-1)


## Boards on trestles: map, lantern, mugs, a radio, magazines being filled.
static func _camptable(b: MB) -> void:
	b.m(MB.WOOD)
	for x: float in [-0.7, 0.7]:
		for s: float in [-1.0, 1.0]:
			b.plank(Vector3(x + b.rnd(-0.03, 0.03), 0, s * 0.38), Vector3(x, 0.68, s * 0.08), Vector3.RIGHT, 0.09, 0.05, P.WOOD_D)
		b.plank(Vector3(x, 0.34, -0.26), Vector3(x, 0.36, 0.28), Vector3.UP, 0.08, 0.035, P.WOOD_D)
	b.plank(Vector3(-0.74, 0.3, 0.0), Vector3(0.7, 0.52, 0.02), Vector3.UP, 0.09, 0.035, P.WOOD)
	b.boards(Vector3(-0.96, 0.72, 0.45), Vector3(1.92, 0, 0), Vector3(0, 0, -0.9), 0.035, 0.2, P.WOOD, {"gap": 0.02, "jut": 0.11, "broken": 0.0, "loose": 0.14, "skew": 0.04, "miss": 0.0})
	b.m(MB.CARD)
	b.sheet(Vector3(-0.64, 0.732, 0.27), Vector3(0.02, 0.732, 0.35), Vector3(0.06, 0.732, -0.14), Vector3(-0.6, 0.732, -0.22), Color(0.58, 0.6, 0.46), 0.003, 0.05)
	b.rbox(0.28, 0.728, 0.2, 0.2, 0.004, 0.28, -0.3, Color(0.8, 0.77, 0.67), 0.0)
	b.m(MB.PAINT)
	b.cyl(0.12, 0.72, -0.22, 0.045, 0.05, 0.1, Color(0.62, 0.2, 0.16), 10, P.BLACK)
	b.cyl(-0.02, 0.72, 0.3, 0.045, 0.05, 0.1, P.WHITE, 10, P.BLACK)
	b.box(0.64, 0.72, -0.2, 0.34, 0.24, 0.14, P.OLIVE_D)
	b.cyl(0.74, 0.96, -0.2, 0.008, 0.004, 0.5, P.BLACK, 5)
	b.box(0.58, 0.8, -0.127, 0.1, 0.08, 0.006, P.STEEL_D, 0.0)
	b.box(0.72, 0.82, -0.127, 0.05, 0.04, 0.006, P.glow(Color(1.0, 0.66, 0.26)), 0.0)
	b.m(MB.PAINT, 0.6)
	for k in 3:
		b.rbox(0.5 + k * 0.09, 0.72, 0.24, 0.05, 0.03, 0.2, 0.15 * k, P.BLACK)
	b.add(_mb_lantern(), Transform3D(Basis.IDENTITY, Vector3(-0.74, 0.72, -0.18)))
	b.m(-1)


static func _mb_lantern() -> MB:
	var b := MB.new()
	P._lantern(b)
	return b


static func _plankbench(b: MB) -> void:
	b.m(MB.BARK)           # two ends of a trunk, a brick under the shorter one
	b.cyl(-0.64, 0, 0, 0.15, 0.14, 0.4, Flora3D.BARK_C, 9, P.WOOD_L)
	b.cyl(0.62, 0.05, 0.02, 0.13, 0.135, 0.35, Flora3D.BARK_C, 9, P.WOOD_L)
	b.m(MB.BRICK)
	b.rbox(0.62, 0, 0.0, 0.24, 0.06, 0.13, 0.4, Color(0.5, 0.38, 0.32))
	b.m(MB.WOOD)
	b.plank(Vector3(-0.96, 0.425, -0.085), Vector3(b.rnd(0.8, 0.98), 0.42, -0.1), Vector3(0, 0, 1), 0.17, 0.045, P.WOOD, 0.0, 0.0, 0.015)
	b.plank(Vector3(b.rnd(-0.94, -0.8), 0.43, 0.1), Vector3(0.97, 0.425, 0.085), Vector3(0, 0, 1), 0.15, 0.045, P.WOOD_L, 0.0, 0.1 if b.odds(0.5) else 0.0, 0.02)
	b.m(-1)


## Something to shoot at: sacking on a cross of wood, a target painted on it.
static func _dummy(b: MB) -> void:
	b.m(MB.WOOD)
	b.tube(Vector3(0, -0.02, 0), Vector3(0.02, 1.5, 0), 0.05, 0.045, P.WOOD_D, 8)
	b.tube(Vector3(-0.46, b.rnd(1.2, 1.34), 0), Vector3(0.42, b.rnd(1.2, 1.34), 0), 0.034, 0.028, P.WOOD_D, 7)
	b.m(MB.FABRIC, 0.4)
	var from := b.v.size()
	b.ellipsoid(Vector3(0, 1.04, 0.02), Vector3(0.24, 0.36, 0.15), Color(0.6, 0.53, 0.38))
	b.ellipsoid(Vector3(0.02, 1.54, 0.02), Vector3(0.12, 0.15, 0.12), Color(0.6, 0.53, 0.38))
	b.tube(Vector3(0, 1.4, 0), Vector3(0, 1.45, 0), 0.07, 0.07, P.ROPE, 9)
	b.warp(from, func(p: Vector3) -> Vector3: return p + Vector3(0.012 * sin(p.y * 19.0), 0.0, 0.016 * sin(p.x * 17.0 + p.y * 9.0)) * (1.0 if p.y < 1.4 else 0.6) + Vector3(0, -0.03 * smoothstep(1.1, 0.7, p.y), 0.03 * smoothstep(1.1, 0.75, p.y)))
	b.m(MB.CARD)
	for q in [[0.15, P.WHITE], [0.1, P.RED], [0.05, P.WHITE]]:
		b.tube(Vector3(0, 1.08, 0.165 + 0.004 * (0.16 - float(q[0])) * 10.0), Vector3(0, 1.08, 0.18 + 0.004 * (0.16 - float(q[0])) * 10.0), q[0], q[0], q[1], 16)
	b.m(MB.RUBBER)
	for k in 7:
		b.splat(Vector3(b.rnd(-0.13, 0.14), b.rnd(0.86, 1.2), 0.197), Vector3(0, 0, 1), Vector2(0.016, 0.016), P.BLACK, 6)
	b.m(MB.WOOD, 0.35)           # the straw comes out
	b.blades(Vector3(0.12, 0.86, 0.14), Vector3(0.2, -0.4, 1), Vector3(0.05, 0.05, 0.01), 14, 0.16, 0.02, Color(0.72, 0.6, 0.34))
	b.blades(Vector3(-0.2, 1.2, 0.04), Vector3(-1, 0.2, 0.4), Vector3(0.02, 0.05, 0.04), 8, 0.13, 0.02, Color(0.72, 0.6, 0.34))
	b.settle(Vector2(b.rnd(-0.1, 0.1), b.rnd(-0.08, 0.03)))
	b.m(-1)


const DECK := 3.0               # m: the floor of the lookout


## Lookout by the gate: a deck on four trunks, ladder, rail, a searchlight.
static func _lookout(b: MB) -> void:
	var bark := Flora3D.BARK_C
	b.m(MB.BARK)
	for s: float in [-1.0, 1.0]:
		for q: float in [-1.0, 1.0]:
			b.m(MB.BARK)
			var head := Vector3(s * 1.08, DECK, q * 1.08)
			b.tube(Vector3(s * b.rnd(1.2, 1.38), -0.03, q * b.rnd(1.2, 1.38)), head, b.rnd(0.115, 0.145), b.rnd(0.085, 0.11), bark, 9)
			# the post of the rail is tied on beside the trunk
			var up := Vector3(s * 1.08 + b.rnd(-0.07, 0.07), DECK + b.rnd(0.92, 1.16), q * 1.08 + b.rnd(-0.07, 0.07))
			b.m(MB.BARK if b.odds(0.5) else MB.WOOD)
			b.tube(head + Vector3(-s * 0.1, -0.45, 0), up, 0.06, 0.05, bark, 7, P.WOOD_L)
			b.m(MB.FABRIC)
			b.lash(head + Vector3(-s * 0.04, -0.14, 0), Vector3.UP, Vector3(0, 0, 1), 0.15, P.ROPE.darkened(0.3))
			b.m(MB.CONCRETE, 0.35)
			for k in 2:
				var a := b.rnd(0.0, TAU)
				b.ellipsoid(Vector3(s * 1.29 + cos(a) * 0.2, 0.03, q * 1.29 + sin(a) * 0.2), Vector3(0.12, 0.08, 0.1) * b.rnd(0.8, 1.3), Color(0.38, 0.37, 0.36))
	# braces: what was at hand, nailed or tied
	b.m(MB.WOOD)
	b.plank(Vector3(-1.3, 0.36, 1.3), Vector3(1.16, 2.72, 1.18), Vector3(0, 1, 0), 0.13, 0.04, P.WOOD_D)
	b.tube(Vector3(1.34, 0.9, 1.28), Vector3(-1.16, 2.5, 1.2), 0.045, 0.036, P.WOOD, 7)
	b.plank(Vector3(1.3, 0.5, 1.2), Vector3(1.18, 2.62, -1.12), Vector3(0, 1, 0), 0.12, 0.04, P.WOOD)
	b.tube(Vector3(-1.28, 0.4, 1.22), Vector3(-1.12, 2.75, -1.1), 0.045, 0.04, P.WOOD_D, 7)
	b.plank(Vector3(-1.22, 0.4, -1.26), Vector3(1.1, 2.7, -1.12), Vector3(0, 1, 0), 0.12, 0.04, P.WOOD_D, 0.0, 0.1)
	b.m(MB.FABRIC)
	b.lash(Vector3(0.1, 1.72, 1.25), Vector3(1, 0.96, 0), Vector3(1, -0.64, 0), 0.1, P.ROPE.darkened(0.3))
	b.m(MB.WOOD)
	for s: float in [-1.0, 1.0]:          # beams under the deck stick out as they were cut
		b.tube(Vector3(b.rnd(-1.6, -1.36), DECK - 0.07, s * 1.08), Vector3(b.rnd(1.36, 1.62), DECK - 0.07 + b.rnd(-0.03, 0.03), s * 1.06), 0.085, 0.07, P.WOOD_D, 8, P.WOOD_L)
	b.boards(Vector3(-1.3, DECK + 0.05, -1.3), Vector3(0, 0, 2.6), Vector3(2.6, 0, 0), 0.05, 0.215, P.WOOD, {"gap": 0.035, "jut": 0.17, "broken": 0.14, "loose": 0.16, "skew": 0.07})
	b.plank(Vector3(-0.9, DECK + 0.075, 0.5), Vector3(0.1, DECK + 0.08, 0.78), Vector3(0.3, 0, -1), 0.19, 0.03, P.WOOD_L)      # nailed over a hole
	# the railing: one pole has come down at one end, one is a rope, the gap is for the ladder
	b.tube(Vector3(-1.26, DECK + 0.95, 1.1), Vector3(1.24, DECK + 0.86, 1.1), 0.046, 0.036, P.WOOD, 7)
	b.tube(Vector3(-1.2, DECK + 0.5, 1.12), Vector3(0.5, DECK + 0.12, 1.2), 0.04, 0.034, P.WOOD_D, 7)
	b.plank(Vector3(1.11, DECK + 0.9, 1.2), Vector3(1.11, DECK + 0.88, -0.16), Vector3.UP, 0.12, 0.035, P.WOOD)
	b.plank(Vector3(1.12, DECK + 0.42, 1.16), Vector3(1.12, DECK + 0.5, -0.1), Vector3.UP, 0.13, 0.03, P.WOOD, 0.0, 0.11)
	b.tube(Vector3(-1.1, DECK + 0.9, -1.2), Vector3(-1.1, DECK + 0.95, 1.2), 0.04, 0.04, P.WOOD, 7)
	b.plank(Vector3(-1.1, DECK + 0.45, -1.1), Vector3(-1.1, DECK + 0.42, 0.2), Vector3.UP, 0.12, 0.03, P.WOOD_D, 0.0, 0.13)
	b.tube(Vector3(-1.24, DECK + 0.92, -1.1), Vector3(1.22, DECK + 0.9, -1.1), 0.042, 0.036, P.WOOD_D, 7)
	b.tube(Vector3(1.08, DECK, -0.2), Vector3(1.1, DECK + 0.98, -0.18), 0.045, 0.04, P.WOOD, 7)
	b.m(MB.FABRIC)
	b.cable(Vector3(-1.1, DECK + 0.55, -1.1), Vector3(1.1, DECK + 0.6, -1.1), 0.13, 0.014, P.ROPE.darkened(0.2), 6)
	# a tarpaulin against the wind, torn at its free corner
	var cloth := b.v.size()
	b.sheet(Vector3(-1.02, DECK + 0.06, -1.07), Vector3(0.62, DECK + 0.24, -1.05), Vector3(0.7, DECK + 0.93, -1.1), Vector3(-1.08, DECK + 0.95, -1.1), Color(0.34, 0.4, 0.31), 0.025, 0.0, 6, 3)
	b.warp(cloth, func(p: Vector3) -> Vector3: return p + Vector3(0, 0, 0.05 * sin(p.x * 7.0) * (1.0 - clampf((p.y - DECK) / 0.9, 0.0, 1.0))))
	# a sheet of iron and sandbags behind the front rail, a box of cartridges
	b.m(MB.CORR, 0.45)
	b.sheet(Vector3(0.06, DECK + 0.02, 1.17), Vector3(1.08, DECK + 0.1, 1.17), Vector3(1.02, DECK + 0.86, 1.16), Vector3(0.0, DECK + 0.8, 1.16), Color(0.46, 0.43, 0.4), 0.015, 0.1)
	b.m(MB.FABRIC)
	for q in [[-0.8, 0.14, 0.92, 0.12], [-0.28, 0.14, 0.86, -0.1], [0.24, 0.13, 0.92, 0.05], [0.74, 0.14, 0.88, 0.1], [-0.56, 0.31, 0.9, -0.06], [0.0, 0.3, 0.88, 0.16]]:
		P.bag(b, Vector3(q[0], DECK + q[1], q[2]), q[3], 0.52, 0.3, 0.19, Color(0.54, 0.49, 0.36).darkened(0.1 * absf(q[3])), 0.04)
	b.m(MB.PAINT)
	b.rbox(-0.72, DECK + 0.05, -0.72, 0.46, 0.22, 0.26, 0.3, P.OLIVE)
	# ladder: one rung snapped, one gone, one is a rope
	b.m(MB.WOOD)
	var l0 := Vector3(1.78, 0, -0.95)
	var top := Vector3(1.16, DECK + 0.62, -0.9)
	for z: float in [0.0, 0.5]:
		b.tube(l0 + Vector3(0, 0, z), top + Vector3(0, b.rnd(-0.12, 0.2), z), 0.042, 0.034, P.WOOD, 7, P.WOOD_L)
	for k in 10:
		var u := (k + 0.7) / 10.8
		var p := l0.lerp(top, u) - Vector3(0, 0, 0.05)
		var q := p + Vector3(0, b.rnd(-0.03, 0.03), 0.6)
		if k == 6:
			continue
		if k == 3:
			b.plank(p, p.lerp(q, 0.48) - Vector3(0, 0.11, 0), Vector3(1, 0, 0), 0.06, 0.035, P.WOOD, 0.0, 0.07)
			b.plank(q, q.lerp(p, 0.3) - Vector3(0, 0.05, 0), Vector3(1, 0, 0), 0.06, 0.035, P.WOOD, 0.0, 0.06)
		elif k == 8:
			b.m(MB.FABRIC)
			b.cable(p, q, 0.05, 0.016, P.ROPE, 4)
			b.m(MB.WOOD)
		else:
			b.plank(p, q, Vector3(1, 0, 0), 0.06, 0.036, P.WOOD_L if k % 3 == 0 else P.WOOD)
	# a bucket on a rope
	b.m(MB.FABRIC)
	b.cable(Vector3(1.5, DECK - 0.05, 1.06), Vector3(1.5, 1.2, 1.02), 0.0, 0.012, P.ROPE, 2)
	b.m(MB.PAINT, 0.45)
	b.lathe(Vector3(1.5, 0.92, 1.02), [Vector2(0.0, 0.0), Vector2(0.1, 0.0), Vector2(0.14, 0.26), Vector2(0.15, 0.27), Vector2(0.13, 0.26), Vector2(0.09, 0.03)], P.STEEL, 11)
	# mast and what wind has left of the flag
	b.m(MB.WOOD)
	b.tube(Vector3(-1.08, DECK + 0.4, -1.08), Vector3(-1.02, DECK + 3.22, -1.14), 0.04, 0.024, P.WOOD, 7)
	b.m(MB.FABRIC, 0.5)
	var ends := [0.98, 0.7, 0.94, 0.62]
	for half in 2:
		var rows: Array = []
		for j in 3:
			var v := 1.0 - half * 0.5 - j * 0.25
			var row: Array = []
			for i in 8:
				var u := i / 7.0
				row.append(Vector3(-1.03 + u * ends[mini(int(v * 4.0), 3)], DECK + 3.1 - v * 0.6 - u * 0.12 - 0.05 * u * u, -1.13 + 0.11 * sin(u * 6.0 + v) * u))
			rows.append(row)
		b.skin(rows, Color(0.6, 0.56, 0.42) if half == 0 else Color(0.24, 0.35, 0.27))
	b.m(MB.PAINT)
	b.tube(Vector3(1.08, DECK, 0.58), Vector3(1.08, DECK + 1.2, 0.58), 0.035, 0.03, P.STEEL_D, 7)       # stand of the searchlight
	b.m(-1)


## The board over a gate: five planks between two trunks, the name painted across them by hand. The letters are cut where
## one plank ends and go along with each of them, and the paint comes off both alike (same place in the same picture).
static func gate_sign(b: MB, txt: String, w: float, y: float, col: Color) -> void:
	b.old(1.0, hash(txt))
	for s: float in [-1.0, 1.0]:
		var x := s * (w * 0.5 + 0.12)
		b.m(MB.BARK)
		b.tube(Vector3(x + b.rnd(-0.05, 0.05), -0.03, -0.1), Vector3(x + b.rnd(-0.06, 0.06), y + b.rnd(1.2, 1.5), -0.09), 0.115, 0.08, Flora3D.BARK_C, 9, P.WOOD_L)
		b.m(MB.WOOD)
		b.plank(Vector3(x - s * 0.5, y + b.rnd(0.1, 0.2), -0.045), Vector3(x - s * 0.42, y + b.rnd(1.12, 1.22), -0.045), Vector3.RIGHT, 0.13, 0.035, P.WOOD_D)
	b.tube(Vector3(-w * 0.5 - 0.5, y + 0.96, -0.09), Vector3(w * 0.5 + 0.42, y + 0.9, -0.09), 0.065, 0.05, P.WOOD_D, 8, P.WOOD_L)
	b.m(MB.FABRIC)
	for s: float in [-1.0, 1.0]:
		b.lash(Vector3(s * (w * 0.5 + 0.12), y + 0.93, -0.09), Vector3.UP, Vector3.RIGHT, 0.15, P.ROPE.darkened(0.3))
	# letters as flat triangles, x to the right, y up, the middle of the line at 0
	var tri := PackedVector3Array()
	var tm := TextMesh.new()
	tm.font = Game.font_big
	tm.font_size = 96
	tm.pixel_size = 0.8 / 96.0
	tm.depth = 0.0
	tm.curve_step = 4.0
	tm.text = txt
	var arr := tm.get_mesh_arrays()
	if arr.size() > 0 and arr[Mesh.ARRAY_VERTEX] != null:
		for i in (arr[Mesh.ARRAY_INDEX] as PackedInt32Array):
			tri.append((arr[Mesh.ARRAY_VERTEX] as PackedVector3Array)[i])
	b.m(MB.WOOD)
	var lo := 0.0
	var hs := [0.24, 0.2, 0.25, 0.19, 0.23]
	for k in 5:
		var h: float = hs[k]
		var x0 := -w * 0.5 - b.rnd(0.02, 0.2)
		var x1 := w * 0.5 + b.rnd(0.02, 0.2)
		var br := 0.16 if k == 4 else 0.0
		if k == 4:                      # the upper right has rotted away beyond the last letter
			x1 = w * 0.5 - 0.22
		var sl := b.rnd(-0.004, 0.004) if k != 0 else -0.018          # the lowest hangs a little
		var o := Vector3(b.rnd(-0.02, 0.02), y + lo, b.rnd(0.0, 0.016))
		var cc := b.tone(col, 0.7)
		var rings: Array = []
		for e: float in [x0, 0.0, x1]:
			var c := Vector3(e, sl * e - (0.012 if e == 0.0 else 0.0), 0.0) + o
			rings.append([c, c + Vector3(0, h - 0.014, 0), c + Vector3(0, h - 0.014, -0.035), c + Vector3(0, 0, -0.035)])
		var sd := b._next_seed()
		b.beam(rings, cc, 0.0, br, MB.WOOD, sd)
		for i in range(0, tri.size(), 3):
			var poly: Array = [tri[i], tri[i + 1], tri[i + 2]]
			for side: float in [1.0, -1.0]:       # keep what lies on this plank
				var lim := (lo if side > 0.0 else lo + h - 0.014) - 0.53
				var out: Array = []
				for q in poly.size():
					var p0: Vector3 = poly[q]
					var p1: Vector3 = poly[(q + 1) % poly.size()]
					var d0 := (p0.y - lim) * side
					var d1 := (p1.y - lim) * side
					if d0 >= 0.0:
						out.append(p0)
					if (d0 >= 0.0) != (d1 >= 0.0):
						out.append(p0.lerp(p1, d0 / (d0 - d1)))
				poly = out
			if poly.size() < 3:
				continue
			var i0 := b.v.size()
			for p: Vector3 in poly:
				var u := p.y + 0.53 - lo
				b._put(Vector3(p.x, u + sl * p.x - 0.012 * (1.0 - absf(p.x) / (w * 0.5)), 0.004) + o, Vector3(0, 0, 1), Color(0.78, 0.75, 0.64), Vector2(p.x - x0, u), Vector2(x1 - x0, h - 0.014), MB.WOOD, sd)
			for q in range(1, poly.size() - 1):
				b.ix.append_array([i0, i0 + q, i0 + q + 1])
		lo += h
	b.m(-1)


# ------------------------------------------------------------------ in the scene
## Bulbs on a wire through pts (m). A few of them carry a real light.
func strings(pts: Array) -> void:
	var b := MB.new()
	var lights: Array = []
	var run := 1.4
	for i in pts.size() - 1:
		var p: Vector3 = pts[i]
		var q: Vector3 = pts[i + 1]
		var ln := p.distance_to(q)
		var sag := ln * 0.055
		b.m(MB.RUBBER)
		b.cable(p, q, sag, 0.011, Color(0.12, 0.12, 0.13), 14)
		var n := maxi(2, int(ln / 0.72))
		for k in range(1, n):
			var u := float(k) / n
			var at := p.lerp(q, u) - Vector3(0, sin(u * PI) * sag, 0)
			b.m(MB.RUBBER)
			b.cyl(at.x, at.y - 0.07, at.z, 0.02, 0.016, 0.07, Color(0.16, 0.16, 0.17), 6)
			b.m(MB.CARD)
			b.ball(at.x, at.y - 0.11, at.z, 0.045, P.glow(BULB), 1.25)
			run += ln / n
			if run > 3.1:
				run = 0.0
				lights.append(at - Vector3(0, 0.25, 0))
	b.m(-1)
	Mats.put(self, b.commit(), view.scenery.low_mat, Vector3.ZERO, 0.0, false)
	for at in lights:
		var l := OmniLight3D.new()
		l.light_color = BULB
		l.light_energy = 0.85
		l.omni_range = 4.6
		l.omni_attenuation = 1.2
		l.light_specular = 0.2
		l.position = at
		add_child(l)


## Black cables over the ground, from the generator to whoever needs power.
func wires(pts: Array) -> void:
	var b := MB.new()
	b.m(MB.RUBBER, 0.6)
	for line: Array in pts:
		var out: Array = []
		for i in line.size() - 1:
			var p: Vector2 = line[i]
			var q: Vector2 = line[i + 1]
			var n := maxi(2, int(p.distance_to(q) / 0.6))
			var nrm := (q - p).normalized().orthogonal()
			for k in n:
				var u := float(k) / n
				var w := p.lerp(q, u) + nrm * 0.12 * sin(u * 11.0 + i * 2.0) * sin(u * PI)
				out.append(Vector3(w.x, 0.022, w.y))
		out.append(Vector3(line[-1].x, 0.022, line[-1].y))
		b.pipe(out, 0.02, Color(0.1, 0.1, 0.11), 5)
	b.m(-1)
	Mats.put(self, b.commit(), view.scenery.low_mat, Vector3.ZERO, 0.0, false)


## Somebody who belongs here: pose sit, warm (hands to the fire), stand, watch (looks around, up on the lookout).
func person(kind: String, at: Vector3, yaw: float, pose: String, gun := "", o := {}) -> void:
	var r := Rig3D.new()
	add_child(r)
	r.setup(kind, o)
	r.set_gun(gun)
	r.position = at
	r.face = yaw
	r.stance = Rig3D.RELAX
	r.sit = 1.0 if pose in ["sit", "warm"] else 0.0
	r.warm = 1.0 if pose == "warm" else 0.0
	folk.append([r, pose, yaw, randf_range(1.0, 4.0), yaw])


## A gun somebody has put down: the muzzle points along dir, flat: it lies on its side.
func gun(id: String, at: Vector3, dir: Vector3, flat := false) -> void:
	var z := dir.normalized()
	var x := (Vector3.UP if absf(z.y) < 0.8 else Vector3(0.4, 0, 1)).cross(z).normalized()
	var bs := Basis(x, z.cross(x), z)
	if flat:
		bs = bs * Basis(Vector3(0, 0, 1), PI * 0.5)
	var xf := Transform3D(bs, at)
	var g := Guns3D.make(id, {})
	for m in [g.mesh, g.mag_mesh, g.slide_mesh]:
		if m:
			var mi := Mats.put(self, m, Mats.prop({"own": 1.0, "out": 0.0, "wear": 0.22, "line": 0.011, "fill": Rig3D.FILL}))
			mi.transform = xf


func searchlight(at: Vector3) -> void:
	beam = SpotLight3D.new()
	beam.light_color = Color(1.0, 0.95, 0.82)
	beam.light_energy = 7.0
	beam.spot_range = 24.0
	beam.spot_angle = 17.0
	beam.spot_attenuation = 0.6
	beam.shadow_enabled = true
	beam.position = at
	add_child(beam)
	var b := MB.new()
	b.m(MB.PAINT, 0.6)
	b.tube(Vector3(0, 0, 0.2), Vector3(0, 0, -0.16), 0.14, 0.19, P.OLIVE_D, 14, P.STEEL_D)
	b.m(MB.CARD)
	b.tube(Vector3(0, 0, -0.15), Vector3(0, 0, -0.17), 0.165, 0.165, P.glow(Color(1.0, 0.96, 0.84)), 14)
	b.m(-1)
	Mats.put(beam, b.commit(), view.scenery.low_mat, Vector3.ZERO, 0.0, false)


func update(dt: float) -> void:
	t += dt
	for f in folk:
		var r: Rig3D = f[0]
		var sp := view.cam.unproject_position(r.position)
		var vs := Game.view_size()
		r.visible = sp.x > -60.0 and sp.y > -60.0 and sp.x < vs.x + 60.0 and sp.y < vs.y + 140.0
		if not r.visible:
			continue
		f[3] -= dt
		if f[3] <= 0.0:
			f[3] = randf_range(3.0, 8.0)
			f[4] = f[2] + randf_range(-1.1, 1.1) if f[1] == "watch" else f[2] + randf_range(-0.12, 0.12)
		r.face = lerp_angle(r.face, f[4], 1.0 - exp(-1.6 * dt))
		r.seen = 1.0
		r.update(dt)
		r.paint(0.0)
	if beam:
		beam.rotation = Vector3(-0.24 - 0.05 * sin(t * 0.31), PI + 0.62 * sin(t * 0.19) + 0.25, 0)
		view.beams.append([beam.position - beam.basis.z * 0.2, 1.0])
