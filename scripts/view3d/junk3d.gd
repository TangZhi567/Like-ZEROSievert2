class_name Junk3D
extends RefCounted
## What stands about in yards and streets and has seen better days, each in several states (v): sandbags, stacked wood,
## the bench, the garden shed, the concrete barrier (build()); and what the years did to things other files put together
## (years()): containers, the big tent, the watchtower, the dumpster. Models3D asks here before and after Yard3D and Street3D.

const P := preload("res://scripts/view3d/props3d.gd")
const S := preload("res://scripts/view3d/street3d.gd")
const CONC := Color(0.55, 0.55, 0.53)
const DARK := Color(0.04, 0.036, 0.032)
const RUSTY := Color(0.48, 0.33, 0.25)


static func build(name_: String, b: MB, v: int) -> bool:
	match name_:
		"sandbag": _sandbags(b, v)
		"woodpile": _woodpile(b, v)
		"bench": _bench(b, v)
		"shedbox": _shed(b, v)
		"barrier": _barrier(b, v)
		_: return false
	b.m(-1)
	return true


static func years(name_: String, b: MB, v: int) -> void:
	match name_:
		"cont_a": _container(b, v, Color(0.43, 0.2, 0.15))
		"cont_b": _container(b, v + 1, Color(0.21, 0.31, 0.39))
		"cont_c": _container(b, v + 2, Color(0.5, 0.51, 0.48))
		"tent3": _aid_tent(b)
		"watchtower": _watchtower(b)
		"dumpster": _dumpster(b, v)
		"car_a": _parked(b, [[Vector3(-0.35, 1.405, 0.2), 0.5], [Vector3(1.0, 0.852, -0.4), 0.4], [Vector3(-1.6, 0.87, 0.35), 0.3]], Vector3(1.5, 0.82, 0.35), 0.014)
		"car_b": _parked(b, [[Vector3(1.15, 0.845, 0.25), 0.55], [Vector3(-1.5, 1.405, -0.1), 0.35]], Vector3(1.6, 0.815, -0.5), 0.008)
		"pcar": _parked(b, [[Vector3(-1.62, 0.868, -0.2), 0.45]], Vector3(1.2, 0.842, -0.45), 0.018)
		"ambul": _parked(b, [[Vector3(-1.7, 2.31, 0.5), 0.6], [Vector3(1.9, 1.09, -0.2), 0.3]], Vector3(-0.4, 2.31, -0.4), 0.01)
		"bus": _parked(b, [[Vector3(-3.6, 2.69, 0.3), 0.8], [Vector3(2.4, 2.69, -0.4), 0.7], [Vector3(0.2, 2.69, 0.55), 0.5]], Vector3(3.3, 2.69, 0.3), 0.009)
		"truck": _truck(b)
		"busstop":
			b.m(MB.RUST, 0.35)
			b.splat(Vector3(0.5, 2.462, -0.1), Vector3(0, 1, -0.095), Vector2(0.5, 0.34), Color(0.46, 0.31, 0.23), 9)
			_litter(b, Vector3(-0.8, 2.43, -0.42), Vector3(0, 1, -0.095), 0.5)
			b.settle(Vector2(0.012, 0.02))
	b.m(-1)


static func _sandbags(b: MB, v: int) -> void:
	S.cloth(b, 0.4)
	var low := 1.0 if v % 2 else -1.0                  # the end that has slid
	var gone: float = [0.1, 0.6, 1.0][v % 3]
	for row in 4:
		var n := 4 if row % 2 == 0 else 3
		for k in n:
			var u := (k - (n - 1) * 0.5) * 0.48
			var t := u * low / 0.72                    # 1 at that end
			if (row == 3 and (t > 0.9 - gone or (v == 0 and k == 1))) or (row == 2 and t > 1.5 - gone):
				continue
			for s in ([-1, 1] if row < 2 else [0]):
				var slip := maxf(0.0, t) * gone * row
				P.bag(b, Vector3(u + low * slip * 0.04 + b.rnd(-0.03, 0.03), 0.1 + row * 0.172 - slip * 0.035, s * 0.2 + b.rnd(-0.035, 0.035)), b.rnd(-0.13, 0.13),
					b.rnd(0.49, 0.56), 0.42, 0.22, Color(0.56, 0.49, 0.36).lerp(Color(0.44, 0.41, 0.31), b.rnd(0.0, 1.0)), b.rnd(-0.08, 0.08) - low * slip * 0.06)
	P.bag(b, Vector3(low * 0.5, 0.085, 0.5), 0.5 * low, 0.54, 0.4, 0.17, Color(0.5, 0.45, 0.33), 0.04)
	if v > 0:                                          # one is torn
		P.bag(b, Vector3(-low * 0.28, 0.07, 0.53), -0.3, 0.5, 0.38, 0.13, Color(0.47, 0.42, 0.31))
		b.m(MB.RUBBER)
		b.splat(Vector3(-low * 0.26, 0.11, 0.67), Vector3(0, 0.55, 1), Vector2(0.1, 0.035), Color(0.1, 0.085, 0.065), 7)
		P.spill(b, Vector3(-low * 0.24, 0.0, 0.74), 0.18)
	if v == 2:
		b.m(MB.CORR, 0.45)
		b.sheet(Vector3(-low * 0.95, 0.0, 0.52), Vector3(-low * 0.1, 0.0, 0.5), Vector3(-low * 0.14, 0.86, 0.22), Vector3(-low * 0.9, 0.8, 0.2), RUSTY, 0.012, 0.1)


## A round of wood between two points with its pale sawn ends.
static func _log(b: MB, a: Vector3, e: Vector3, r: float) -> void:
	b.m(MB.BARK if b.odds(0.82) else MB.WOOD)
	b.tube(a, e, r, r * b.rnd(0.88, 1.04), Color(0.36, 0.29, 0.23), 8, Color(0, 0, 0, 0), false)
	S.wood(b)
	var d := (e - a).normalized()
	var fr := b._frame(d)
	for s: float in [-1.0, 1.0]:
		var o := e if s > 0.0 else a
		var ring: Array = []
		for k in 9:
			var an := -s * TAU * k / 9.0
			ring.append(o + ((fr[0] as Vector3) * cos(an) + (fr[1] as Vector3) * sin(an)) * r)
		b.fan(ring, o + d * s * 0.004, b.tone(P.WOOD_L, 0.8).darkened(0.12))


static func _woodpile(b: MB, v: int) -> void:
	var used: float = [0.0, 1.0, 0.45][v % 3]          # taken from the front
	for row in 5:
		for k in 5 - row % 2:
			var z := -0.35 + k * 0.175 + (row % 2) * 0.0875
			if used > 0.0 and z > 0.42 - used * row * 0.19:
				continue
			var p := Vector3(b.rnd(-0.07, 0.07), 0.1 + row * 0.146, z)
			var d := Vector3(1, b.rnd(-0.015, 0.015), b.rnd(-0.035, 0.035)) * b.rnd(0.76, 0.92)
			_log(b, p - d, p + d, b.rnd(0.072, 0.094))
	for s in [-1.0, 1.0]:
		for t in [-1.0, 1.0]:
			b.plank(Vector3(s * 0.7, 0, t * 0.47), Vector3(s * (0.7 + b.rnd(-0.03, 0.07)), b.rnd(0.82, 1.06), t * (0.48 + b.rnd(0.0, 0.07))), Vector3.RIGHT, 0.07, 0.06, P.WOOD_D, 0.0, 0.07 if b.odds(0.25) else 0.0)
	_log(b, Vector3(-0.5, 0.085, 0.66), Vector3(0.56, 0.085, 0.58), 0.085)
	if v != 1:                                         # a tarpaulin over it, one corner blown open
		S.cloth(b, 0.45)
		var rows: Array = []
		for q in [[-0.53, 0.46], [-0.49, 0.8], [-0.22, 0.86], [0.12, 0.85], [0.42, 0.79], [0.53, 0.56], [0.56, 0.36]]:
			var row: Array = []
			for i in 8:
				var x := -0.84 + i * 0.24
				var y: float = q[1] - (0.08 * used if q[0] > 0.0 else 0.0) + 0.025 * sin(i * 2.3 + float(q[0]) * 6.0)
				var z: float = q[0]
				if i > 5 and z > 0.3:
					y += 0.14 * (i - 5) * (z - 0.1)
					z -= 0.12 * (i - 5)
				row.append(Vector3(x + 0.02 * sin(z * 9.0), y + (0.05 * sin(i * 1.9) if q[1] < 0.6 else 0.0), z + (0.03 * sin(i * 2.6) if q[1] < 0.6 else 0.0)))
			rows.append(row)
		b.skin(rows, Color(0.3, 0.4, 0.44))
		_log(b, Vector3(-0.66, 0.92, -0.06), Vector3(0.5, 0.91, 0.04), 0.055)
	else:
		b.m(MB.CORR, 0.45)
		b.sheet(Vector3(-0.95, 0.78, 0.1), Vector3(0.86, 0.75, 0.14), Vector3(0.9, 0.8, -0.56), Vector3(-0.9, 0.84, -0.54), RUSTY, 0.015, 0.1)
		S.stone(b)
		b.rbox(0.3, 0.8, -0.2, 0.22, 0.11, 0.16, 0.4, CONC)


static func _bench(b: MB, v: int) -> void:
	S.stone(b)
	for s in [-1.0, 1.0]:
		b.tbox(s * 0.7, 0, 0.0, 0.14, 0.4, 0.52, 0.12, 0.46, CONC, 0, 0, 0.02)
		b.hexa([Vector3(s * 0.7 - 0.05, 0.36, -0.27), Vector3(s * 0.7 + 0.05, 0.36, -0.27), Vector3(s * 0.7 + 0.05, 0.36, -0.17), Vector3(s * 0.7 - 0.05, 0.36, -0.17),
			Vector3(s * 0.7 - 0.045, 0.94, -0.37), Vector3(s * 0.7 + 0.045, 0.94, -0.37), Vector3(s * 0.7 + 0.045, 0.94, -0.31), Vector3(s * 0.7 - 0.045, 0.94, -0.31)], CONC, 0.015)
	S.wood(b)
	var col: Color = [Color(0.5, 0.39, 0.28), Color(0.36, 0.42, 0.34), Color(0.48, 0.42, 0.35)][v % 3]
	b.boards(Vector3(-0.92, 0.445, 0.26), Vector3(1.84, 0, 0), Vector3(0, 0, -0.48), 0.04, 0.118, col, {"gap": 0.022, "jut": 0.04, "miss": [0.0, 0.5, 0.12][v % 3], "broken": 0.16, "loose": 0.14, "skew": 0.05})
	b.boards(Vector3(-0.92, 0.55, -0.195), Vector3(1.84, 0, 0), Vector3(0, 0.39, -0.1), 0.034, 0.128, col, {"gap": 0.03, "jut": 0.04, "miss": 0.14, "broken": 0.18, "loose": 0.25, "skew": 0.06, "keep": false})
	if v == 1:                                         # what came off lies in front of it
		b.plank(Vector3(-0.7, 0.02, 0.42), Vector3(0.5, 0.025, 0.56), Vector3(0, 0, 1), 0.11, 0.035, col, 0.1, 0.0)
	var tip := Basis(Vector3(0, 0, 1), [0.015, -0.05, 0.035][v % 3]) * Basis(Vector3.RIGHT, [-0.02, 0.03, -0.05][v % 3])
	b.warp(0, func(p: Vector3) -> Vector3: return tip * p if p.y > 0.06 else p)


## Garden shed of upright boards, 1.8 x 1.7: the door hangs open on one hinge, the roof is a sheet short.
static func _shed(b: MB, v: int) -> void:
	var col: Color = [Color(0.53, 0.43, 0.33), Color(0.4, 0.41, 0.36)][v % 2]
	var hx := 0.86
	var hz := 0.8
	b.m(MB.RUBBER)
	b.box(0, 0.02, 0, hx * 2.0 - 0.1, 1.74, hz * 2.0 - 0.1, DARK, 0.0)
	S.wood(b)
	for s in [-1.0, 1.0]:
		for t in [-1.0, 1.0]:
			b.plank(Vector3(s * hx, 0, t * hz), Vector3(s * (hx + b.rnd(-0.02, 0.03)), 1.84, t * (hz + b.rnd(-0.02, 0.03))), Vector3.RIGHT, 0.1, 0.1, P.WOOD_D)
	var up := Vector3(0, 1.8, 0)
	var opt := {"gap": 0.022, "jut": 0.035, "miss": 0.08, "broken": 0.12, "loose": 0.14, "skew": 0.05}
	b.boards(Vector3(-0.2, 0.02, hz + 0.02), up, Vector3(-hx + 0.2, 0, 0), 0.028, 0.2, col, opt)
	b.boards(Vector3(hx, 0.02, hz + 0.02), up, Vector3(-0.28, 0, 0), 0.028, 0.15, col, opt)
	b.boards(Vector3(hx + 0.02, 0.02, -hz), up, Vector3(0, 0, hz * 2.0), 0.028, 0.22, col, opt)
	b.boards(Vector3(-hx, 0.02, -hz - 0.02), up, Vector3(hx * 2.0, 0, 0), 0.028, 0.22, col, opt)
	b.boards(Vector3(-hx - 0.02, 0.02, hz), up, Vector3(0, 0, -hz * 2.0), 0.028, 0.22, col, opt)
	b.m(MB.SIDING)
	b.gable(0, 1.8, 0, hx * 2.0, 0.54, hz * 2.0, col.darkened(0.12), true)
	# the door: ledges, a brace, one hinge
	S.wood(b)
	var keep := b.xf
	b.xf = keep * Transform3D(Basis(Vector3.UP, -[0.42, 1.1][v % 2]) * Basis(Vector3(0, 0, 1), -0.05), Vector3(-0.18, 0.05, hz + 0.05))
	b.boards(Vector3(0.74, 0, 0), Vector3(0, 1.6, 0), Vector3(-0.72, 0, 0), 0.028, 0.18, col.lightened(0.06), {"gap": 0.012, "jut": 0.02, "miss": 0.0, "broken": 0.14})
	for y: float in [0.28, 1.28]:
		b.plank(Vector3(0.02, y, 0.016), Vector3(0.72, y + b.rnd(-0.02, 0.02), 0.016), Vector3.UP, 0.1, 0.028, P.WOOD_D)
	b.plank(Vector3(0.1, 0.36, 0.018), Vector3(0.66, 1.22, 0.018), Vector3.UP, 0.09, 0.024, P.WOOD_D)
	b.xf = keep
	# window with two boards nailed over it
	b.m(MB.RUBBER)
	b.quad(Vector3(-0.74, 0.96, hz + 0.027), Vector3(-0.34, 0.96, hz + 0.027), Vector3(-0.34, 1.36, hz + 0.027), Vector3(-0.74, 1.36, hz + 0.027), Color(0.1, 0.12, 0.13), Vector3(0, 1, 0))
	S.wood(b)
	b.plank(Vector3(-0.83, 1.02, hz + 0.045), Vector3(-0.24, 1.24, hz + 0.045), Vector3.UP, 0.13, 0.025, P.WOOD_L)
	b.plank(Vector3(-0.8, 1.36, hz + 0.045), Vector3(-0.28, 1.32, hz + 0.045), Vector3.UP, 0.1, 0.025, P.WOOD)
	# roof: battens, sheets of three kinds; where one is missing hangs a piece of tarpaulin
	var open := 2 if v % 2 == 0 else 0
	for s: float in [1.0, -1.0]:
		for y in 2:
			b.plank(Vector3(-1.04, 1.86 + y * 0.36, s * (0.8 - y * 0.54)), Vector3(1.04, 1.86 + y * 0.36, s * (0.8 - y * 0.54)), Vector3(0, 0, 1), 0.09, 0.04, P.WOOD_D)
		for k in 3:
			if s > 0.0 and k == open:
				continue
			b.m(MB.CORR if (k + v) % 3 != 1 else MB.PAINT, 0.45)
			var x0 := -1.08 + k * 0.7 + b.rnd(-0.03, 0.02)
			var x1 := x0 + 0.78
			var t := b.rnd(-0.03, 0.03)
			var lo := Vector3(0, 1.755 + b.rnd(-0.02, 0.01), s * (1.03 + b.rnd(-0.05, 0.05)))
			var hi := Vector3(0, 2.43 + 0.012 * (k % 2), s * -0.02)
			var c := [Color(0.5, 0.48, 0.47), RUSTY, Color(0.4, 0.44, 0.42)][(k + v + (1 if s < 0.0 else 0)) % 3] as Color
			if s > 0.0:
				b.sheet(Vector3(x0 + t, 0, 0) + lo, Vector3(x1 + t, 0, 0) + lo, Vector3(x1, 0, 0) + hi, Vector3(x0, 0, 0) + hi, c, 0.012, b.rnd(0.02, 0.12))
			else:
				b.sheet(Vector3(x1 + t, 0, 0) + lo, Vector3(x0 + t, 0, 0) + lo, Vector3(x0, 0, 0) + hi, Vector3(x1, 0, 0) + hi, c, 0.012, b.rnd(0.02, 0.12))
		S.wood(b)
	b.m(MB.PAINT, 0.4)
	b.plank(Vector3(-1.1, 2.45, 0), Vector3(1.04, 2.47, 0.02), Vector3(0, 0, 1), 0.2, 0.02, Color(0.4, 0.36, 0.34), 0.0, 0.0, 0.03)
	S.cloth(b, 0.4)
	var x := -1.1 + open * 0.7
	var rows: Array = []
	for j in 4:
		var row: Array = []
		for i in 4:
			var q := j / 3.0
			row.append(Vector3(x + i * 0.27 + 0.02 * sin(j * 2.0), lerpf(2.42, 1.88, q) - 0.06 * sin(i * PI / 3.0) * sin(q * PI), lerpf(0.0, 0.82, q) + (0.05 * sin(i * 2.0) if j == 3 else 0.0)))
		rows.append(row)
	b.skin(rows, Color(0.33, 0.37, 0.33))
	b.settle(Vector2([0.03, -0.035][v % 2], 0.02), 0.012)


static func _barrier(b: MB, v: int) -> void:
	S.stone(b)
	var cut: float = [0.96, 0.4, 0.12][v % 3]          # from here on the crown is knocked off
	b.tbox(0, 0, 0, 1.92, 0.1, 0.62, 1.92, 0.62, CONC, 0, 0, 0.02)
	b.tbox(0, 0.1, 0, 1.92, 0.24, 0.6, 1.92, 0.3, CONC, 0, 0, 0.015)
	var w := cut + 0.96
	b.tbox(cut - w * 0.5, 0.34, 0, w, 0.5, 0.3, w, 0.19, CONC.lightened(0.04), 0, 0, 0.025)
	if cut < 0.9:
		var h0 := b.rnd(0.6, 0.74)
		var h1 := b.rnd(0.4, 0.5)
		b.hexa([Vector3(cut, 0.33, -0.15), Vector3(0.96, 0.33, -0.15), Vector3(0.96, 0.33, 0.15), Vector3(cut, 0.33, 0.15),
			Vector3(cut, h0, -0.1), Vector3(0.95, h1, -0.13), Vector3(0.95, h1 - 0.05, 0.14), Vector3(cut, h0 - 0.09, 0.115)], CONC.darkened(0.12), 0.0)
		for k in 3:
			var r := b.rnd(0.06, 0.13)
			b.obox(Vector3(cut + 0.14 + k * 0.24, r * 0.5, 0.42 + b.rnd(-0.05, 0.12)), Vector3(r * 1.6, r, r * 1.2), Vector3(b.rnd(-0.5, 0.5), b.rnd(0.0, 3.0), b.rnd(-0.4, 0.4)), CONC, 0.0)
		S.rust(b)                                      # the iron inside
		for k in 3:
			var z := -0.05 + k * 0.05
			b.pipe([Vector3(cut - 0.02, 0.52 + k * 0.09, z), Vector3(cut + 0.16, 0.56 + k * 0.1, z * 2.0), Vector3(cut + b.rnd(0.24, 0.4), 0.5 + k * 0.14 + b.rnd(-0.05, 0.08), z * 4.0)], 0.011, Color(0.42, 0.33, 0.28), 5)
	S.clean(b, 0.4)
	for s: float in [-1.0, 1.0]:
		for k in 4:
			var x := -0.9 + k * 0.48
			var w2 := minf(0.24, cut - x - 0.2)
			if w2 < 0.06:
				continue
			var lo := Vector3(x, 0.36, s * 0.152)
			var hi := Vector3(x + 0.2, 0.83, s * 0.101)
			var e := Vector3(w2, 0, 0)
			if s > 0.0:
				b.daub(lo, lo + e, hi + e, hi, Color(0.5, 0.17, 0.12), b.rnd(0.35, 0.75))
			else:
				b.daub(lo + e, lo, hi, hi + e, Color(0.5, 0.17, 0.12), b.rnd(0.35, 0.75))
	S.rust(b)
	b.pipe([Vector3(-0.63, 0.82, 0), Vector3(-0.62, 0.9, 0), Vector3(-0.48, 0.91, 0), Vector3(-0.47, 0.82, 0)], 0.012, Color(0.4, 0.36, 0.33), 5)
	if v == 2:
		b.settle(Vector2(0.02, 0.09))


## Rust eats through the roof, sheets are welded over holes, one door does not shut any more, the thing stands crooked.
static func _container(b: MB, v: int, c: Color) -> void:
	for k in 3:
		var p := Vector3(-2.0 + k * 1.7 + b.rnd(-0.5, 0.5), 2.481, b.rnd(-0.6, 0.6))
		var r := Vector2(b.rnd(0.4, 0.85), b.rnd(0.25, 0.5))
		b.m(MB.RUST, 0.35)
		b.splat(p, Vector3.UP, r, Color(0.46, 0.31, 0.23), 9)
		if k == v % 3:
			b.m(MB.RUBBER)
			b.splat(p + Vector3(0, 0.004, 0), Vector3.UP, r * 0.55, DARK, 8)
	b.m(MB.MOSS, 0.3)
	for k in 3:
		b.splat(Vector3(b.rnd(0.2, 2.2) if v % 3 == 2 else b.rnd(-2.2, 2.2), 2.484, 0.74 if k else -0.74), Vector3.UP, Vector2(b.rnd(0.4, 0.9), 0.17), Color(0.42, 0.46, 0.28), 9)
	for s: float in [1.0, -1.0]:                       # patches on the long sides
		var x := b.rnd(-2.0, 0.6)
		var y := b.rnd(0.25, 1.0)
		var w := b.rnd(0.6, 1.0)
		var t := b.rnd(-0.05, 0.05)
		b.m(MB.PAINT if v % 2 else MB.CORR, 0.4)
		var z := s * 0.93
		var a := Vector3(x, y, z)
		var e := Vector3(x + w, y + t, z)
		b.sheet(a if s > 0.0 else e, e if s > 0.0 else a, (e if s > 0.0 else a) + Vector3(-t, 0.85, 0), (a if s > 0.0 else e) + Vector3(-t, 0.8, 0), [Color(0.42, 0.42, 0.4), RUSTY, Color(0.36, 0.42, 0.44)][(v + (1 if s > 0.0 else 0)) % 3], 0.01, b.rnd(0.03, 0.13))
	if v % 3 == 1:                                     # one door ajar
		b.m(MB.RUBBER)
		b.quad(Vector3(2.995, 0.18, 0.82), Vector3(2.995, 0.18, 0.03), Vector3(2.995, 2.32, 0.03), Vector3(2.995, 2.32, 0.82), DARK, Vector3(0, 1, 0.4))
		S.paint(b, 0.45)
		var keep := b.xf
		b.xf = keep * Transform3D(Basis(Vector3.UP, -0.5) * Basis(Vector3(0, 0, 1), 0.02), Vector3(3.0, 0.15, 0.85))
		b.box(0.0, 0, -0.41, 0.05, 2.16, 0.8, c, 0.015)
		for k in 3:
			b.box(0.035, 0.34 + k * 0.62, -0.41, 0.03, 0.1, 0.76, c.darkened(0.12), 0.0)
		S.rust(b)
		for z: float in [-0.2, -0.62]:
			b.tube(Vector3(0.06, 0.04, z), Vector3(0.06, 2.12, z), 0.02, 0.02, P.STEEL_D, 7)
		b.xf = keep
	elif v % 3 == 2:                                   # a tarpaulin thrown over one end, weighed down with a tyre
		S.cloth(b, 0.4)
		var rows: Array = []
		for q in [[-0.7, 2.52], [-0.2, 2.53], [0.4, 2.53], [0.93, 2.5], [0.99, 2.1], [1.01, 1.62]]:
			var row: Array = []
			for i in 7:
				var x := -2.5 + i * 0.36
				row.append(Vector3(x + 0.06 * sin(float(q[0]) * 4.0), float(q[1]) + (0.02 * sin(i * 2.1) if q[1] > 2.4 else 0.14 * sin(i * 1.7) * (2.4 - float(q[1]))), float(q[0]) + (0.05 * sin(i * 2.5) if q[1] < 2.4 else 0.0)))
			rows.append(row)
		b.skin(rows, Color(0.34, 0.39, 0.3))
		S.rubber(b)
		b.lathe(Vector3(-1.5, 2.5, 0.1), [Vector2(0.17, 0.0), Vector2(0.28, 0.01), Vector2(0.32, 0.08), Vector2(0.28, 0.16), Vector2(0.18, 0.17), Vector2(0.17, 0.0)], Color(0.14, 0.14, 0.15), 14)
	b.settle(Vector2(b.rnd(-0.008, 0.008), b.rnd(-0.014, 0.014)))


## Needles and leaves that have gathered on something, moss under them.
static func _litter(b: MB, p: Vector3, nn: Vector3, r: float) -> void:
	b.m(MB.NEEDLES, 0.3)
	b.splat(p + nn * 0.004, nn, Vector2(r, r * 0.6), Color(0.46, 0.44, 0.4), 9)


## A car nobody has started for years: litter on it, rust on the bonnet, down on one side.
static func _parked(b: MB, litter: Array, rust: Vector3, lean: float) -> void:
	for q in litter:
		_litter(b, q[0], Vector3.UP, q[1])
	b.m(MB.RUST, 0.35)
	b.splat(rust + Vector3(0, 0.008, 0), Vector3.UP, Vector2(0.42, 0.26), Color(0.46, 0.31, 0.23), 9)
	b.settle(Vector2(b.rnd(-0.004, 0.004), lean if b.odds(0.5) else -lean))


## The army lorry: its canvas full of pockets, torn over one bay and patched on another.
static func _truck(b: MB) -> void:
	S.cloth(b, 0.4)
	b.sheet(Vector3(-2.7, 2.6, 0.5), Vector3(-2.0, 2.6, 0.48), Vector3(-2.04, 2.66, -0.02), Vector3(-2.66, 2.665, 0.0), Color(0.42, 0.39, 0.32), 0.004, 0.0, 2, 1)
	b.m(MB.RUBBER)
	b.splat(Vector3(0.18, 2.535, 0.62), Vector3(0, 0.93, 0.36), Vector2(0.36, 0.2), DARK, 10)
	S.cloth(b, 0.4)
	b.sheet(Vector3(-0.1, 2.5, 0.74), Vector3(0.42, 2.5, 0.75), Vector3(0.5, 2.2, 1.06), Vector3(0.0, 2.1, 1.08), Color(0.47, 0.46, 0.34), 0.02, 0.06)
	_litter(b, Vector3(2.3, 2.41, 0.1), Vector3.UP, 0.5)
	b.warp(0, func(p: Vector3) -> Vector3:
		if p.x < 1.1 and p.x > -3.28 and p.y > 1.6:
			var bay := sin((p.x + 3.3) / 4.44 * PI * 4.0)
			p.y -= 0.10 * bay * bay * (1.5 if p.x < -0.7 and p.x > -2.0 else 0.8) * smoothstep(1.6, 2.4, p.y)
		return p)
	b.settle(Vector2(-0.004, 0.012))


## The big tent: patched, torn at one place, and one end has come down.
static func _aid_tent(b: MB) -> void:
	S.cloth(b, 0.4)
	var rows: Array = []
	for q in [[1.84, 1.2], [1.79, 1.34], [1.36, 1.64], [0.92, 1.925], [0.45, 2.16], [0.0, 2.37], [-0.45, 2.16], [-0.92, 1.925], [-1.36, 1.64], [-1.79, 1.34], [-1.84, 1.2]]:
		var row: Array = []
		for i in 17:
			row.append(Vector3(-2.4 + i * 0.3, float(q[1]) + (b.rnd(-0.05, 0.05) if absf(q[0]) > 1.8 else 0.0), q[0]))
		rows.append(row)
	b.skin(rows, Color(0.66, 0.65, 0.57), false)
	var on := func(x: float, t: float, s: float, o: float) -> Vector3: return Vector3(x, lerpf(1.88, 1.3, t) + o * 0.83, s * (lerpf(0.92, 1.78, t) + o * 0.56))
	S.cloth(b, 0.4)
	for q in [[-1.9, 0.16, 0.7, 0.5, 1.0, Color(0.55, 0.57, 0.5)], [0.9, 0.36, 0.5, 0.55, 1.0, Color(0.64, 0.58, 0.46)], [-0.6, 0.2, 0.8, 0.6, -1.0, Color(0.52, 0.53, 0.48)]]:
		var a: Vector3 = on.call(q[0], float(q[1]) + float(q[3]), q[4], 0.065)
		var c: Vector3 = on.call(float(q[0]) + float(q[2]), float(q[1]) + float(q[3]), q[4], 0.065)
		var d: Vector3 = on.call(float(q[0]) + float(q[2]) + 0.04, q[1], q[4], 0.065)
		var e: Vector3 = on.call(q[0], q[1], q[4], 0.065)
		if q[4] > 0.0:
			b.sheet(a, c, d, e, q[5], 0.006, 0.0, 3, 2)
		else:
			b.sheet(c, a, e, d, q[5], 0.006, 0.0, 3, 2)
	b.m(MB.RUBBER)
	var hole: Vector3 = on.call(-0.35, 0.55, 1.0, 0.07)
	b.splat(hole, Vector3(0, 0.83, 0.56), Vector2(0.3, 0.17), DARK, 9)
	S.cloth(b, 0.4)
	b.sheet(hole + Vector3(-0.24, -0.14, 0.12), hole + Vector3(0.2, -0.16, 0.14), hole + Vector3(0.26, -0.34, 0.44), hole + Vector3(-0.1, -0.38, 0.42), Color(0.6, 0.6, 0.53), 0.02, 0.1)
	b.m(MB.MOSS, 0.3)
	b.splat(on.call(-1.7, 0.86, 1.0, 0.065), Vector3(0, 0.83, 0.56), Vector2(0.5, 0.1), Color(0.44, 0.46, 0.3), 9)
	b.splat(on.call(1.5, 0.84, -1.0, 0.065), Vector3(0, 0.83, -0.56), Vector2(0.6, 0.1), Color(0.44, 0.46, 0.3), 9)
	b.warp(0, func(p: Vector3) -> Vector3:
		var k := smoothstep(0.7, 2.2, p.y)
		var bay := sin((p.x + 2.36) / 4.72 * PI * 4.0)
		p.y *= 1.0 - 0.13 * smoothstep(0.7, 2.5, p.x) * k                                  # the frame at this end has given way
		p.y -= k * 0.09 * bay * bay * clampf(1.0 - absf(absf(p.z) - 0.9) / 0.9, 0.0, 1.0)     # water has stood in the cloth
		p.z += 0.05 * sin(p.x * 1.4 + 0.6) * smoothstep(0.1, 1.3, p.y)
		p.x += 0.035 * p.y
		return p)


static func _watchtower(b: MB) -> void:
	S.cloth(b, 0.35)
	var rows: Array = []                               # camouflage netting off the roof, in rags
	for j in 4:
		var row: Array = []
		for i in 8:
			var q := j / 3.0
			if (j == 3 and i in [1, 2, 5]) or (j == 2 and i == 5):
				row.append(Vector3.INF)
			else:
				row.append(Vector3(-1.45 + i * 0.36, lerpf(5.24, 4.42, q) - 0.1 * absf(sin(i * 1.3)) * q, 1.5 + 0.06 * sin(i * 2.2 + j) - 0.14 * q))
		rows.append(row)
	b.skin(rows, Color(0.36, 0.38, 0.27))
	b.m(MB.RUST, 0.35)
	b.sheet(Vector3(-0.2, 3.5, 1.235), Vector3(0.72, 3.54, 1.235), Vector3(0.7, 4.24, 1.235), Vector3(-0.24, 4.2, 1.235), Color(0.5, 0.36, 0.28), 0.012, 0.12)
	S.wood(b)
	b.plank(Vector3(1.235, 3.62, -1.1), Vector3(1.235, 4.1, 0.6), Vector3.UP, 0.16, 0.03, P.WOOD)
	b.plank(Vector3(1.235, 4.22, -0.9), Vector3(1.235, 4.12, 1.05), Vector3.UP, 0.14, 0.03, P.WOOD_L, 0.0, 0.1)
	b.plank(Vector3(1.0, 0.02, 1.05), Vector3(-0.3, 0.03, 1.2), Vector3(0, 0, 1), 0.17, 0.03, P.WOOD)
	S.cloth(b, 0.4)
	P.bag(b, Vector3(0.95, 0.1, 0.75), 0.7, 0.56, 0.36, 0.19, Color(0.5, 0.45, 0.33))
	b.settle(Vector2(0.008, -0.01))


static func _dumpster(b: MB, v: int) -> void:
	b.m(MB.RUST, 0.35)
	b.splat(Vector3(-0.3 + 0.5 * v, 0.42, 0.448), Vector3(0, -0.08, 1), Vector2(0.26, 0.16), Color(0.46, 0.32, 0.24), 9)
	b.warp(0, func(p: Vector3) -> Vector3:              # it has lost a wheel
		return Vector3(p.x, p.y - 0.05 * clampf(p.x * (1.0 if v else -1.0) + 0.3, 0.0, 1.2) * smoothstep(0.0, 0.3, p.y), p.z))
	S.clean(b, 0.6)
	P.bag(b, Vector3(0.72 if v else -0.7, 0.15, 0.56), 0.4, 0.5, 0.4, 0.3, Color(0.11, 0.11, 0.13))
	S.clean(b, 0.3)
	b.rbox(0.2 if v else -0.14, 0.0, 0.62, 0.36, 0.13, 0.26, 0.5, Color(0.56, 0.45, 0.31), 0.0)
