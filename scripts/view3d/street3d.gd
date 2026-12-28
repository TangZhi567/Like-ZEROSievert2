class_name Street3D
extends RefCounted
## What stands outdoors in the town, put together with MB: vehicles, street furniture, the playground, yards and the
## grounds of the institute. Furniture is in models3d.gd, which also knows the footprints of all of them (INFO).
## Every part says what it is made of (paint, cloth, glass, stone ...), nothing is guessed from its colour.
## Units: metres, the origin is the middle of the footprint on the ground, the front looks to +Z, the nose of a vehicle to +X.

const P := preload("res://scripts/view3d/props3d.gd")
const GLASS := Color(0.14, 0.18, 0.21)
const STONE := Color(0.55, 0.55, 0.52)
const CREAM := Color(0.74, 0.7, 0.59)
const GREEN := Color(0.29, 0.42, 0.33)
const TEAL := Color(0.25, 0.41, 0.41)
const ORANGE := Color(0.76, 0.42, 0.15)
const LENS := Color(0.84, 0.84, 0.78)
const TAIL := Color(0.52, 0.1, 0.08)
const GAP := Color(0.07, 0.07, 0.08)


static func glow(c: Color) -> Color:
	return Color(c, 0.72)


## glows while the town has power
static func power(c: Color) -> Color:
	return Color(c, 0.47)


static func blink(c: Color) -> Color:
	return Color(c, 0.22)


static func paint(b: MB, gloss := 0.55) -> void:
	b.m(MB.PAINT, gloss)


static func stone(b: MB) -> void:
	b.m(MB.RUBBER, 0.3)


## Plastic, paper, china, cardboard: no rust, no chips.
static func clean(b: MB, gloss := 0.5) -> void:
	b.m(MB.CARD, gloss)


static func chrome(b: MB) -> void:
	b.m(MB.CARD, 0.78, 0.55)


static func glass(b: MB) -> void:
	b.m(MB.CARD, 0.95)


static func cloth(b: MB, gloss := 0.35) -> void:
	b.m(MB.FABRIC, gloss, 0.0)


static func wood(b: MB) -> void:
	b.m(MB.WOOD)


static func rust(b: MB) -> void:
	b.m(MB.RUST, 0.4)


static func rubber(b: MB) -> void:
	b.m(MB.RUBBER, 0.4)


const CHE := [[0.18, 0.88, 0.82, 0.88], [0.46, 1.0, 0.24, 0.56], [0.24, 0.56, 0.8, 0.56], [0.04, 0.28, 0.96, 0.28], [0.52, 0.74, 0.52, 0.0]]
const ZHAN := [[0.2, 1.0, 0.26, 0.86], [0.02, 0.76, 0.44, 0.76], [0.12, 0.62, 0.17, 0.3], [0.36, 0.62, 0.3, 0.3], [0.0, 0.14, 0.46, 0.2], [0.7, 1.0, 0.7, 0.5],
	[0.7, 0.76, 0.98, 0.76], [0.54, 0.5, 0.94, 0.5], [0.54, 0.5, 0.54, 0.04], [0.94, 0.5, 0.94, 0.04], [0.54, 0.1, 0.94, 0.1]]
const RI := [[0.22, 0.96, 0.78, 0.96], [0.22, 0.96, 0.22, 0.02], [0.78, 0.96, 0.78, 0.02], [0.22, 0.51, 0.78, 0.51], [0.22, 0.06, 0.78, 0.06]]
const YONG := [[0.18, 0.96, 0.86, 0.96], [0.18, 0.96, 0.18, 0.3], [0.18, 0.3, 0.06, 0.0], [0.86, 0.96, 0.86, 0.02], [0.18, 0.66, 0.86, 0.66], [0.18, 0.36, 0.86, 0.36], [0.52, 0.96, 0.52, 0.04]]
const PIN := [[0.28, 0.96, 0.72, 0.96], [0.28, 0.96, 0.28, 0.58], [0.72, 0.96, 0.72, 0.58], [0.28, 0.62, 0.72, 0.62], [0.06, 0.42, 0.42, 0.42], [0.06, 0.42, 0.06, 0.0], [0.42, 0.42, 0.42, 0.0], [0.06, 0.05, 0.42, 0.05],
	[0.58, 0.42, 0.94, 0.42], [0.58, 0.42, 0.58, 0.0], [0.94, 0.42, 0.94, 0.0], [0.58, 0.05, 0.94, 0.05]]
const SEGS := [[0, 1, 1, 1], [0, 0.5, 0, 1], [1, 0.5, 1, 1], [0, 0.5, 1, 0.5], [0, 0, 0, 0.5], [1, 0, 1, 0.5], [0, 0, 1, 0]]
const DIGITS := [119, 36, 93, 109, 46, 107, 123, 37, 127, 111]        # which of the seven strokes


## A sign of straight strokes painted on a wall that looks to +Z (or to -Z with back). p: lower left corner, s: size.
static func sign_(b: MB, p: Vector3, s: Vector2, strokes: Array, col: Color, th := 0.1, back := false) -> void:
	var d := -1.0 if back else 1.0
	for q in strokes:
		var a := Vector3(p.x + d * float(q[0]) * s.x, p.y + float(q[1]) * s.y, p.z)
		var e := Vector3(p.x + d * float(q[2]) * s.x, p.y + float(q[3]) * s.y, p.z)
		var u := (e - a).normalized() * th * s.y * 0.5
		var n := Vector3(-u.y, u.x, 0)
		b.quad(a - u - n, e + u - n, e + u + n, a - u + n, col, p - Vector3(0, 0, d))


static func number(b: MB, p: Vector3, h: float, digits: String, col: Color, back := false) -> void:
	var x := p.x
	for c in digits:
		var segs: Array = []
		for k in 7:
			if DIGITS[int(c)] >> k & 1:
				segs.append(SEGS[k])
		sign_(b, Vector3(x, p.y, p.z), Vector2(h * 0.5, h), segs, col, 0.15, back)
		x += h * 0.8 * (-1.0 if back else 1.0)


static func build(name_: String, b: MB) -> bool:
	match name_:
		"car_a", "car_b", "car_c", "pcar": _car(b, name_)
		"ambul": _ambulance(b)
		"bus": _bus(b)
		"truck": _truck(b)
		"cont_a": _container(b, Color(0.43, 0.2, 0.15), "472190")
		"cont_b": _container(b, Color(0.21, 0.31, 0.39), "305518")
		"cont_c": _container(b, Color(0.5, 0.51, 0.48), "861034")
		"statue": _statue(b)
		"fountain": _fountain(b)
		"bench": _bench(b)
		"luggage": _luggage(b)
		"barrier": _barrier(b)
		"hedgehog": _hedgehog(b)
		"dumpster": _dumpster(b)
		"busstop": _busstop(b)
		"kiosk": _kiosk(b)
		"lamp": _lamp(b)
		"flood": _flood(b)
		"bin": _bin(b)
		"column": Dress3D.column(b)
		"pole": _pole(b)
		"flagpole": _flagpole(b)
		"hoop": _hoop(b)
		"swing": _swing(b)
		"slide": _slide(b)
		"seesaw": _seesaw(b)
		"climber": _climber(b)
		"sandbox": _sandbox(b)
		"snowman": _snowman(b)
		"woodpile": _woodpile(b)
		"shedbox": _shed(b)
		"sandbag": _sandbags(b)
		"tent3": _aid_tent(b)
		"watchtower": _watchtower(b)
		"whitetower": _tower(b)
		"transformer": _transformer(b)
		"breaker": _breaker(b)
		"genset": _genset(b)
		_: return false
	return true


# ------------------------------------------------------------------ vehicles
## Bodywork from x0 to x1: underside y, upper edge ya at x0 and yb at x1, w wide below and tw above.
static func slab(b: MB, x0: float, x1: float, y: float, ya: float, yb: float, w: float, tw: float, col: Color, bv := 0.03) -> void:
	var a := w * 0.5
	var t := tw * 0.5
	b.hexa([Vector3(x0, y, -a), Vector3(x1, y, -a), Vector3(x1, y, a), Vector3(x0, y, a),
		Vector3(x0, ya, -t), Vector3(x1, yb, -t), Vector3(x1, yb, t), Vector3(x0, ya, t)], col, bv)


## Windows all around with posts and a roof. lo, hi: rear and front end below and above; w0, w1: half widths; mid: where
## further posts stand (0 rear .. 1 front). lay: what posts and roof are made of.
static func cabin(b: MB, lo: Vector2, hi: Vector2, y0: float, y1: float, w0: float, w1: float, col: Color, mid: Array, lay := MB.PAINT, panes := true) -> void:
	if panes:
		glass(b)
		b.hexa([Vector3(lo.x, y0, -w0), Vector3(lo.y, y0, -w0), Vector3(lo.y, y0, w0), Vector3(lo.x, y0, w0),
			Vector3(hi.x, y1, -w1), Vector3(hi.y, y1, -w1), Vector3(hi.y, y1, w1), Vector3(hi.x, y1, w1)], GLASS, 0.0)
		rubber(b)
		for s in [-1.0, 1.0]:
			b.rod(Vector3(lo.x, y0 + 0.012, s * (w0 + 0.004)), Vector3(lo.y, y0 + 0.012, s * (w0 + 0.004)), 0.032, P.BLACK)
		b.rod(Vector3(lo.y + 0.004, y0 + 0.012, -w0), Vector3(lo.y + 0.004, y0 + 0.012, w0), 0.034, P.BLACK)
		b.rod(Vector3(lo.x - 0.004, y0 + 0.012, -w0), Vector3(lo.x - 0.004, y0 + 0.012, w0), 0.034, P.BLACK)
	b.m(lay, 0.55)
	for s in [-1.0, 1.0]:
		b.rod(Vector3(lo.y - 0.012, y0, s * (w0 - 0.006)), Vector3(hi.y, y1, s * (w1 - 0.004)), 0.06, col)
		b.rod(Vector3(lo.x + 0.012, y0, s * (w0 - 0.006)), Vector3(hi.x, y1, s * (w1 - 0.004)), 0.085, col)
		for m: float in mid:
			b.rod(Vector3(lerpf(lo.x, lo.y, m), y0, s * (w0 + 0.002)), Vector3(lerpf(hi.x, hi.y, m), y1, s * (w1 + 0.002)), 0.06, col.darkened(0.06))
	slab(b, hi.x - 0.06, hi.y + 0.07, y1 - 0.01, y1 + 0.07, y1 + 0.055, w1 * 2.0 + 0.07, w1 * 2.0 - 0.12, col.lightened(0.04), 0.04)


## The dark hollow over a wheel, flat on the side of the body.
static func _arch(b: MB, x: float, y: float, z: float, r: float) -> void:
	rubber(b)
	var n := 10
	for k in n:
		var a0 := PI * k / n
		var a1 := PI * (k + 1) / n
		b.quad(Vector3(x + cos(a0) * r, y + sin(a0) * r, z), Vector3(x + cos(a1) * r, y + sin(a1) * r, z),
			Vector3(x + cos(a1) * r, y - 0.08, z), Vector3(x + cos(a0) * r, y - 0.08, z), Color(0.045, 0.045, 0.05), Vector3(x, y, 0))


## hw: where the side of the body is. flat: wheels without air (index: axle * 2 + side).
static func _wheels(b: MB, xs: Array, hw: float, r: float, w: float, rim: Color, flat: Array = []) -> void:
	var i := 0
	for x: float in xs:
		for s in [-1.0, 1.0]:
			_arch(b, x, r, s * (hw + 0.005), r * 1.18)
			P.wheel(b, Vector3(x, r, s * (hw + 0.016 - w * 0.5)), r, w, rim, 0.06 if i in flat else 0.0)
			i += 1


static func _lights(b: MB, x: float, y: float, z: float, r: float) -> void:
	for s in [-1.0, 1.0]:
		chrome(b)
		b.tube(Vector3(x - 0.04, y, s * z), Vector3(x + 0.02, y, s * z), r, r, P.STEEL, 14, LENS)


static func _car(b: MB, kind: String) -> void:
	var wreck := kind == "car_c"
	var estate := kind == "car_b"
	var col: Color = {"car_a": Color(0.23, 0.35, 0.45), "car_b": Color(0.6, 0.46, 0.24), "car_c": Color(0.4, 0.34, 0.32), "pcar": Color(0.76, 0.77, 0.76)}[kind]
	var lay := MB.RUST if wreck else MB.PAINT
	if wreck:
		b.at(0, -0.04, 0, 0, 0, -0.03)
	var dk := col.darkened(0.62)
	b.m(lay, 0.62)
	slab(b, -2.04, 2.04, 0.24, 0.64, 0.62, 1.68, 1.74, col, 0.05)
	if wreck:
		_burnt(b, col)
	else:
		slab(b, 0.74, 2.03, 0.6, 0.87, 0.76, 1.73, 1.5, col.lightened(0.04), 0.055)           # bonnet
		slab(b, -2.02 if estate else -1.3, 0.8, 0.6, 0.875, 0.875, 1.74, 1.6, col, 0.03)      # doors
		if not estate:
			slab(b, -2.03, -1.22, 0.6, 0.83, 0.875, 1.73, 1.5, col.lightened(0.03), 0.055)      # boot
	for s in [-1.0, 1.0]:
		b.m(lay, 0.5)
		for x: float in [0.76, -0.28, -1.16]:            # gaps of the doors
			b.box(x, 0.32, s * 0.861, 0.018, 0.31, 0.024, dk, 0.0)
			b.rod(Vector3(x, 0.62, s * 0.871), Vector3(x, 0.872, s * 0.804), 0.018, dk)
		if not wreck:
			chrome(b)
			b.box(-0.2, 0.475, s * 0.868, 3.2, 0.028, 0.016, P.STEEL, 0.0)
			for x: float in [-0.14, -1.02]:
				b.box(x, 0.7, s * 0.858, 0.14, 0.03, 0.028, P.STEEL, 0.0)
			clean(b)
			b.box(2.035, 0.49, s * 0.79, 0.03, 0.11, 0.1, ORANGE)
			b.box(-2.04, 0.46, s * 0.67, 0.03, 0.19, 0.3, TAIL)
			b.box(-2.043, 0.46, s * 0.47, 0.03, 0.19, 0.1, ORANGE.darkened(0.1))
			rubber(b)
			b.rod(Vector3(0.74, 0.92, s * 0.78), Vector3(0.72, 0.97, s * 0.93), 0.03, P.BLACK)
			b.m(lay, 0.6)
			b.box(0.72, 0.92, s * 0.98, 0.08, 0.11, 0.16, col.darkened(0.05), 0.03)
			rubber(b)
			b.rod(Vector3(0.87, 0.9, s * 0.34 - 0.18), Vector3(0.64, 1.07, s * 0.34 + 0.12), 0.016, P.BLACK)
	if not wreck:
		var lo := Vector2(-1.97 if estate else -1.34, 0.92)
		var hi := Vector2(-1.78 if estate else -0.92, 0.22)
		cabin(b, lo, hi, 0.865, 1.33, 0.765, 0.64, col, [0.3, 0.63] if estate else [0.45])
		_lights(b, 2.05, 0.545, 0.6, 0.105)
	clean(b, 0.3)
	b.box(2.04, 0.45, 0, 0.024, 0.17, 0.86, GAP, 0.0)
	chrome(b)
	for k in 4:
		b.box(2.056, 0.47 + k * 0.038, 0, 0.012, 0.011, 0.84, P.STEEL if not wreck else P.STEEL_D, 0.0)
	for x: float in [2.09, -2.09]:
		b.box(x, 0.31, 0, 0.11, 0.13, 1.74, P.STEEL_D if wreck else P.STEEL.darkened(0.1), 0.035)
	if not wreck:
		clean(b)
		b.box(2.15, 0.33, 0, 0.012, 0.09, 0.42, P.WHITE, 0.0)
		b.box(-2.05, 0.5, 0, 0.02, 0.1, 0.44, P.WHITE, 0.0)
		rust(b)
		b.tube(Vector3(-2.2, 0.22, 0.5), Vector3(-1.8, 0.22, 0.5), 0.03, 0.03, Color(0.4, 0.36, 0.34), 8, P.BLACK)
	match kind:
		"car_a":
			_wheels(b, [-1.26, 1.28], 0.862, 0.31, 0.2, P.STEEL, [3])
		"car_b":
			_wheels(b, [-1.26, 1.28], 0.862, 0.31, 0.2, P.STEEL.darkened(0.2))
			# a family's things on the roof rack
			chrome(b)
			for x: float in [-1.45, -0.75, -0.1]:
				b.rod(Vector3(x, 1.43, -0.6), Vector3(x, 1.43, 0.6), 0.03, P.STEEL_D)
			for s in [-1.0, 1.0]:
				b.rod(Vector3(-1.6, 1.45, s * 0.58), Vector3(0.05, 1.45, s * 0.58), 0.03, P.STEEL_D)
			cloth(b, 0.55)
			b.rbox(-0.95, 1.46, -0.16, 0.78, 0.24, 0.5, 0.06, Color(0.42, 0.22, 0.15), 0.035)
			b.rbox(-0.3, 1.46, -0.1, 0.42, 0.2, 0.62, -0.1, Color(0.24, 0.33, 0.4), 0.035)
			P.bag(b, Vector3(-0.95, 1.56, 0.34), 0.1, 0.9, 0.3, 0.24, Color(0.4, 0.43, 0.3))
			for x: float in [-1.15, -0.72, -0.26]:
				b.pipe([Vector3(x, 1.44, -0.6), Vector3(x, 1.72, -0.36), Vector3(x, 1.72, 0.1), Vector3(x, 1.69, 0.42), Vector3(x, 1.44, 0.6)], 0.011, P.ROPE, 4)
		"pcar":
			_wheels(b, [-1.26, 1.28], 0.862, 0.31, 0.2, P.STEEL_D, [0, 1])
			paint(b, 0.6)
			for s in [-1.0, 1.0]:
				b.box(-0.2, 0.53, s * 0.872, 3.1, 0.085, 0.014, P.BLUE, 0.0)
				b.rod(Vector3(-1.28, 0.72, s * 0.851), Vector3(0.72, 0.72, s * 0.851), 0.03, P.BLUE, 0.1)
			b.box(-0.36, 1.395, 0, 0.3, 0.05, 1.14, P.STEEL_D, 0.01)
			clean(b, 0.85)
			b.tbox(-0.36, 1.44, -0.33, 0.26, 0.12, 0.44, 0.2, 0.4, Color(0.56, 0.13, 0.1), 0, 0, 0.03)
			b.tbox(-0.36, 1.44, 0.33, 0.26, 0.12, 0.44, 0.2, 0.4, Color(0.14, 0.27, 0.6), 0, 0, 0.03)
			b.tube(Vector3(-0.36, 1.45, -0.08), Vector3(-0.36, 1.45, 0.08), 0.06, 0.06, P.STEEL, 10)
			rubber(b)
			b.rod(Vector3(-1.6, 0.85, 0.5), Vector3(-1.75, 1.75, 0.5), 0.012, P.BLACK)
		"car_c":
			# it burnt down to the rims and sank onto its nose
			for q in [[-1.26, 0.0], [1.28, 0.08]]:
				for s in [-1.0, 1.0]:
					_arch(b, q[0], 0.31, s * 0.867, 0.365)
					rust(b)
					b.tube(Vector3(q[0], 0.24 - q[1], s * 0.68), Vector3(q[0], 0.24 - q[1], s * 0.86), 0.2, 0.2, Color(0.34, 0.31, 0.3), 14, Color(0.22, 0.2, 0.2))
			b.home()


## Inside of the burnt car: open engine bay, seats down to the springs, the bonnet against the empty windscreen.
static func _burnt(b: MB, col: Color) -> void:
	b.m(MB.RUST, 0.3)
	for s in [-1.0, 1.0]:
		b.hexa([Vector3(-1.3, 0.6, s * 0.82 - 0.035), Vector3(0.8, 0.6, s * 0.82 - 0.035), Vector3(0.8, 0.6, s * 0.82 + 0.035), Vector3(-1.3, 0.6, s * 0.82 + 0.035),
			Vector3(-1.3, 0.87, s * 0.8 - 0.025), Vector3(0.8, 0.87, s * 0.8 - 0.025), Vector3(0.8, 0.87, s * 0.8 + 0.025), Vector3(-1.3, 0.87, s * 0.8 + 0.025)], col, 0.015)
		for i in 2:              # wings
			b.box(1.4 - i * 3.06, 0.6, s * 0.79, 1.24 - i * 0.44, 0.2, 0.12, col, 0.03)
	slab(b, -2.03, -1.24, 0.6, 0.82, 0.86, 1.68, 1.5, col.darkened(0.1), 0.05)
	rubber(b)
	b.box(-0.24, 0.6, 0, 2.0, 0.05, 1.58, GAP, 0.0)
	b.box(1.4, 0.6, 0, 1.14, 0.03, 1.46, GAP, 0.0)
	rust(b)
	b.box(1.36, 0.62, 0.05, 0.62, 0.2, 0.42, Color(0.3, 0.28, 0.27), 0.03)
	b.tube(Vector3(1.1, 0.86, 0.0), Vector3(1.62, 0.86, 0.0), 0.07, 0.07, Color(0.26, 0.25, 0.25), 9)
	b.box(1.2, 0.62, -0.5, 0.3, 0.2, 0.2, Color(0.22, 0.2, 0.2), 0.02)
	for z: float in [-0.38, 0.38]:
		for k in 4:
			b.rod(Vector3(-0.08 + k * 0.12, 0.74, z - 0.22), Vector3(-0.08 + k * 0.12, 0.74, z + 0.22), 0.02, Color(0.3, 0.27, 0.26))
			b.rod(Vector3(-0.2 - k * 0.02, 0.78 + k * 0.12, z - 0.2), Vector3(-0.2 - k * 0.02, 0.78 + k * 0.12, z + 0.2), 0.02, Color(0.3, 0.27, 0.26))
	b.obox(Vector3(1.1, 1.34, 0), Vector3(1.18, 0.045, 1.5), Vector3(0, 0, 1.02), col.darkened(0.12), 0.02)
	cabin(b, Vector2(-1.34, 0.86), Vector2(-0.92, 0.22), 0.865, 1.3, 0.765, 0.64, col.darkened(0.05), [0.45], MB.RUST, false)


static func _ambulance(b: MB) -> void:
	var w := P.WHITE
	var red := Color(0.6, 0.16, 0.12)
	paint(b)
	b.box(0, 0.32, 0, 4.66, 0.2, 1.66, P.BLACK)
	slab(b, -2.4, 0.98, 0.44, 2.3, 2.3, 1.92, 1.82, w, 0.07)
	slab(b, 0.94, 1.66, 0.44, 1.18, 1.16, 1.9, 1.82, w, 0.03)
	slab(b, 1.56, 2.38, 0.44, 1.15, 0.95, 1.9, 1.62, w, 0.07)
	cabin(b, Vector2(1.0, 1.84), Vector2(1.0, 1.34), 1.15, 1.95, 0.89, 0.8, w, [])
	for s in [-1.0, 1.0]:
		paint(b, 0.6)
		b.box(-0.72, 1.0, s * 0.94, 3.32, 0.17, 0.026, red, 0.0)
		b.box(1.3, 0.92, s * 0.928, 0.66, 0.12, 0.03, red, 0.0)
		b.box(-1.0, 1.36, s * 0.926, 0.19, 0.6, 0.024, red, 0.0)
		b.box(-1.0, 1.565, s * 0.926, 0.6, 0.19, 0.026, red, 0.0)
		for x: float in [0.9, 0.06]:
			b.rod(Vector3(x, 0.5, s * 0.958), Vector3(x, 2.2, s * 0.914), 0.018, GAP)
		glass(b)
		b.hexa([Vector3(0.2, 1.4, s * 0.91), Vector3(0.76, 1.4, s * 0.91), Vector3(0.76, 1.4, s * 0.938), Vector3(0.2, 1.4, s * 0.938),
			Vector3(0.2, 1.84, s * 0.9), Vector3(0.76, 1.84, s * 0.9), Vector3(0.76, 1.84, s * 0.926), Vector3(0.2, 1.84, s * 0.926)], GLASS, 0.0)
		b.box(-2.41, 1.36, s * 0.42, 0.03, 0.5, 0.56, GLASS, 0.0)
		clean(b)
		b.box(-2.41, 0.72, s * 0.8, 0.04, 0.34, 0.13, TAIL)
		b.box(2.34, 0.6, s * 0.84, 0.05, 0.12, 0.1, ORANGE)
		rubber(b)
		b.rod(Vector3(1.6, 1.3, s * 0.88), Vector3(1.66, 1.36, s * 1.04), 0.03, P.BLACK)
		b.box(1.68, 1.2, s * 1.08, 0.05, 0.28, 0.16, P.BLACK)
		chrome(b)
		b.box(1.2, 1.0, s * 0.93, 0.14, 0.03, 0.03, P.STEEL, 0.0)
	_lights(b, 2.37, 0.74, 0.62, 0.11)
	clean(b, 0.3)
	b.box(2.375, 0.64, 0, 0.02, 0.2, 0.9, GAP, 0.0)
	b.box(-2.405, 0.56, 0, 0.02, 1.6, 0.02, GAP, 0.0)
	chrome(b)
	for k in 4:
		b.box(2.39, 0.66 + k * 0.046, 0, 0.012, 0.012, 0.88, P.STEEL, 0.0)
	b.box(-2.43, 1.06, 0.07, 0.03, 0.22, 0.03, P.STEEL, 0.0)
	paint(b)
	b.box(2.42, 0.36, 0, 0.12, 0.18, 1.88, P.STEEL_D, 0.03)
	b.box(-2.44, 0.36, 0, 0.12, 0.16, 1.86, P.STEEL_D, 0.03)
	b.box(-1.2, 2.3, 0, 0.7, 0.07, 0.6, P.STEEL, 0.02)
	b.box(0.6, 2.3, 0, 0.32, 0.05, 1.36, P.STEEL_D, 0.01)
	clean(b, 0.85)
	for s in [-1.0, 1.0]:
		b.tbox(0.6, 2.345, s * 0.44, 0.28, 0.15, 0.44, 0.2, 0.38, Color(0.14, 0.28, 0.62), 0, 0, 0.04)
	b.box(2.485, 0.4, 0, 0.012, 0.1, 0.42, P.WHITE, 0.0)
	_wheels(b, [-1.5, 1.62], 0.955, 0.36, 0.22, P.STEEL, [0])


static func _bus(b: MB) -> void:
	var lo := Color(0.18, 0.41, 0.43)
	var hi := Color(0.77, 0.73, 0.61)
	paint(b)
	b.box(0, 0.3, 0, 10.2, 0.22, 2.1, P.BLACK)
	slab(b, -5.3, 5.3, 0.42, 1.24, 1.24, 2.36, 2.42, lo, 0.08)
	b.box(0, 1.2, 0, 10.63, 0.13, 2.46, hi, 0.03)
	glass(b)
	slab(b, -5.24, 5.26, 1.32, 2.28, 2.28, 2.38, 2.26, GLASS, 0.0)
	paint(b)
	for s in [-1.0, 1.0]:
		for k in 9:
			var x := -5.2 + k * 1.3
			b.rod(Vector3(x, 1.3, s * 1.188), Vector3(x, 2.3, s * 1.13), 0.13, hi)
		b.rod(Vector3(-5.2, 2.0, s * 1.155), Vector3(5.2, 2.0, s * 1.155), 0.035, hi.darkened(0.15))
		for k in 8:                # panels below the windows
			b.box(-4.55 + k * 1.3, 0.5, s * 1.196, 0.016, 0.7, 0.024, lo.darkened(0.5), 0.0)
		b.box(0, 0.78, s * 1.202, 10.4, 0.05, 0.024, hi.darkened(0.08), 0.0)
	slab(b, -5.32, 5.32, 2.26, 2.52, 2.52, 2.42, 2.3, hi, 0.05)
	slab(b, -5.24, 5.24, 2.5, 2.68, 2.68, 2.28, 1.64, hi.lightened(0.04), 0.05)
	# nose
	b.box(5.27, 1.3, 0, 0.06, 0.98, 0.09, hi, 0.0)
	b.box(5.31, 2.28, 0, 0.06, 0.26, 1.66, P.BLACK, 0.01)
	clean(b)
	var from := b.v.size()
	number(b, Vector3(-0.2, 2.32, 0), 0.17, "12", glow(Color(0.5, 0.36, 0.14)))
	for i in range(from, b.v.size()):          # the board looks ahead
		b.v[i] = Vector3(5.344, b.v[i].y, -b.v[i].x)
		b.n[i] = Vector3(b.n[i].z, b.n[i].y, -b.n[i].x)
	_lights(b, 5.32, 0.78, 0.9, 0.13)
	clean(b, 0.3)
	b.box(5.31, 0.62, 0, 0.02, 0.3, 1.2, GAP, 0.0)
	chrome(b)
	for k in 5:
		b.box(5.325, 0.65 + k * 0.055, 0, 0.012, 0.014, 1.18, P.STEEL, 0.0)
	paint(b)
	for x: float in [5.36, -5.36]:
		b.box(x, 0.36, 0, 0.14, 0.2, 2.4, P.STEEL_D, 0.04)
	clean(b)
	for s in [-1.0, 1.0]:
		b.box(-5.31, 0.72, s * 0.98, 0.04, 0.34, 0.16, TAIL)
		b.box(-5.31, 1.08, s * 0.98, 0.04, 0.1, 0.16, ORANGE)
		rubber(b)
		b.rod(Vector3(5.25, 2.3, s * 1.1), Vector3(5.6, 2.2, s * 1.26), 0.035, P.BLACK)
		b.box(5.62, 1.8, s * 1.28, 0.06, 0.42, 0.2, P.BLACK)
		b.rod(Vector3(5.29, 1.4, s * 0.5), Vector3(5.27, 2.0, s * 0.2), 0.02, P.BLACK)
		clean(b)
	# folding doors towards the pavement, one leaf is missing
	for q in [[4.28, 0.98], [-0.65, 1.2]]:
		var x: float = q[0]
		var w: float = q[1]
		rubber(b)
		b.box(x, 0.44, 1.205, w + 0.1, 1.86, 0.07, GAP, 0.0)
		for t in [-1, 1]:
			if x < 0.0 and t > 0:
				continue
			paint(b)
			b.box(x + t * w * 0.25, 0.48, 1.245, w * 0.46, 1.78, 0.03, lo.lightened(0.08), 0.01)
			glass(b)
			b.box(x + t * w * 0.25, 0.64, 1.26, w * 0.32, 0.62, 0.012, GLASS, 0.0)
			b.box(x + t * w * 0.25, 1.38, 1.26, w * 0.32, 0.76, 0.012, GLASS, 0.0)
	paint(b)
	for k in 2:
		b.box(-2.4 + k * 4.2, 2.66, 0, 1.05, 0.1, 0.94, hi.darkened(0.14), 0.04)
	b.tube(Vector3(3.9, 2.74, 0), Vector3(4.6, 2.74, 0), 0.11, 0.11, hi.darkened(0.25), 10)
	_wheels(b, [-3.2, 2.9], 1.206, 0.46, 0.28, P.STEEL_D, [1])


static func _truck(b: MB) -> void:
	var c := Color(0.36, 0.41, 0.26)
	paint(b)
	b.box(0, 0.5, 0, 6.4, 0.2, 1.0, P.BLACK)
	slab(b, 1.5, 3.12, 0.66, 1.7, 1.6, 2.04, 1.94, c, 0.06)
	cabin(b, Vector2(1.58, 3.0), Vector2(1.6, 2.68), 1.63, 2.34, 0.94, 0.85, c, [0.34])
	rubber(b)
	b.box(3.11, 0.82, 0, 0.04, 0.5, 1.1, GAP, 0.0)
	paint(b)
	for k in 8:
		b.box(3.14, 0.84, -0.49 + k * 0.14, 0.04, 0.46, 0.035, c.lightened(0.06), 0.0)
	_lights(b, 3.13, 1.06, 0.78, 0.13)
	paint(b)
	b.box(3.2, 0.5, 0, 0.18, 0.24, 2.12, P.STEEL_D, 0.04)
	for s in [-1.0, 1.0]:
		b.box(2.36, 1.0, s * 1.03, 1.26, 0.06, 0.24, c.darkened(0.12), 0.02)
		b.rod(Vector3(1.94, 0.7, s * 1.018), Vector3(1.94, 1.64, s * 0.982), 0.018, GAP)
		b.box(1.66, 0.44, s * 0.95, 0.4, 0.05, 0.24, P.STEEL_D)
		b.tube(Vector3(0.5, 0.72, s * 0.78), Vector3(1.26, 0.72, s * 0.78), 0.24, 0.24, P.STEEL_D, 14)
		b.rod(Vector3(2.86, 1.76, s * 0.92), Vector3(2.98, 1.86, s * 1.14), 0.03, P.BLACK)
		b.box(3.0, 1.66, s * 1.17, 0.05, 0.36, 0.18, P.BLACK)
		clean(b)
		b.box(3.1, 1.2, s * 0.96, 0.05, 0.1, 0.1, ORANGE)
		b.box(-3.36, 0.78, s * 0.86, 0.04, 0.12, 0.26, TAIL)
		paint(b)
		# sides of the bed
		for k in 3:
			b.box(-1.08, 0.94 + k * 0.17, s * 1.05, 4.5, 0.15, 0.05, c.darkened(0.04 * k), 0.012)
		for k in 5:
			b.box(-3.24 + k * 1.08, 0.86, s * 1.09, 0.08, 0.62, 0.04, c.darkened(0.3))
	b.box(-1.08, 0.82, 0, 4.5, 0.12, 2.1, P.STEEL_D)
	for k in 3:
		b.box(-3.35, 0.94 + k * 0.17, 0, 0.05, 0.15, 2.1, c.darkened(0.04 * k), 0.012)
	canvas(b, -3.3, 1.14, [[-1.03, 1.4], [-1.07, 2.0], [-0.82, 2.48], [0.0, 2.64], [0.82, 2.48], [1.07, 2.0], [1.03, 1.4]], 5, Color(0.5, 0.49, 0.35))
	cloth(b)
	b.box(-3.33, 1.42, 0.1, 0.02, 0.86, 1.16, Color(0.12, 0.12, 0.1), 0.0)
	b.tube(Vector3(-3.35, 2.28, -0.5), Vector3(-3.35, 2.28, 0.7), 0.07, 0.07, Color(0.46, 0.45, 0.32), 9)
	for x: float in [2.36, -1.75, -2.8]:
		for s in [-1.0, 1.0]:
			P.wheel(b, Vector3(x, 0.46, s * 0.9), 0.46, 0.3, c.darkened(0.15), 0.0)


## Cloth over hoops between x0 and x1; sec: the hoop as [z, y]; it sags a little between them.
static func canvas(b: MB, x0: float, x1: float, sec: Array, hoops: int, col: Color) -> void:
	cloth(b, 0.45)
	var rings: Array = []
	var n := (hoops - 1) * 2
	for i in n + 1:
		var sag := 0.045 if i % 2 else 0.0
		var ring: Array = []
		for k in sec.size():
			var inner: bool = k > 0 and k < sec.size() - 1
			ring.append(Vector3(lerpf(x0, x1, float(i) / n), float(sec[k][1]) - (sag if inner else 0.0), float(sec[k][0]) * (1.0 - (sag * 0.4 if inner else 0.0))))
		rings.append(ring)
	b.loft(rings, col, true)
	for h in hoops:
		var pts: Array = []
		for q in sec:
			pts.append(Vector3(lerpf(x0 + 0.02, x1 - 0.02, float(h) / (hoops - 1)), q[1] + 0.012, q[0] * 1.012))
		b.pipe(pts, 0.014, col.darkened(0.12), 5)


static func _container(b: MB, col: Color, id: String) -> void:
	paint(b, 0.5)
	var dk := col.darkened(0.2)
	b.box(0, 0.12, 0, 5.72, 2.26, 1.74, col, 0.0)
	for s in [-1.0, 1.0]:
		for k in 15:
			b.tbox(-2.66 + k * 0.38, 0.16, s * 0.885, 0.26, 2.2, 0.07, 0.26, 0.07, col.lightened(0.03 * (k % 2)), 0, 0, 0.03)
		for k in 5:
			b.box(-2.875, 0.16, -0.68 + k * 0.34, 0.06, 2.2, 0.22, col, 0.025)
		for y: float in [0.0, 2.34]:
			b.box(0, y, s * 0.91, 5.8, 0.15, 0.12, dk)
		for x: float in [-2.9, 2.9]:
			b.box(x, 0, s * 0.9, 0.14, 2.48, 0.14, dk)
		# doors with their bars at the +x end
		b.box(2.9, 0.16, s * 0.42, 0.05, 2.18, 0.8, col.lightened(0.04), 0.015)
		for k in 3:
			b.box(2.925, 0.5 + k * 0.62, s * 0.42, 0.03, 0.1, 0.78, col, 0.012)
	for x: float in [-2.9, 2.9]:
		for y: float in [0.0, 2.34]:
			b.box(x, y, 0, 0.12, 0.15, 1.8, dk)
	b.box(0, 2.4, 0, 5.74, 0.05, 1.78, col.lightened(0.05), 0.0)
	for k in 11:
		b.box(-2.6 + k * 0.52, 2.44, 0, 0.26, 0.03, 1.7, col.lightened(0.05), 0.012)
	chrome(b)
	for s in [-1.0, 1.0]:
		for t: float in [0.2, 0.64]:
			b.tube(Vector3(2.965, 0.18, s * t), Vector3(2.965, 2.34, s * t), 0.022, 0.022, P.STEEL, 8)
			for y: float in [0.3, 2.2]:
				b.box(2.96, y, s * t, 0.04, 0.07, 0.11, P.STEEL_D)
			b.box(2.985, 1.02, s * (t + 0.11), 0.025, 0.04, 0.24, P.STEEL)
	paint(b)
	for x: float in [-2.9, 2.9]:
		for y: float in [0.0, 2.36]:
			for s in [-1.0, 1.0]:
				b.box(x, y, s * 0.9, 0.19, 0.14, 0.19, P.STEEL_D, 0.02)
	clean(b)
	for s in [-1.0, 1.0]:
		b.box(2.1, 1.78, s * 0.924, 0.96, 0.3, 0.006, P.WHITE.darkened(0.08), 0.0)
		number(b, Vector3(2.1 - s * 0.43, 1.85, s * 0.929), 0.17, id, GAP, s < 0.0)
	b.box(2.93, 1.5, -0.42, 0.01, 0.34, 0.34, Color(0.8, 0.64, 0.16), 0.0)


# ------------------------------------------------------------------ the square
## The worker with the atom: plinth of cast stone, the figure in weathered bronze.
static func _statue(b: MB) -> void:
	stone(b)
	b.box(0, 0, 0, 1.9, 0.15, 1.9, STONE, 0.025)
	b.box(0, 0.15, 0, 1.58, 0.15, 1.58, STONE.lightened(0.05), 0.025)
	b.tbox(0, 0.3, 0, 1.26, 1.04, 1.26, 1.1, 1.1, STONE.darkened(0.08), 0, 0, 0.03)
	b.box(0, 1.34, 0, 1.3, 0.15, 1.3, STONE.lightened(0.04), 0.04)
	b.m(MB.CARD, 0.7, 0.4)
	b.obox(Vector3(0, 0.82, 0.602), Vector3(0.72, 0.44, 0.03), Vector3(-0.077, 0, 0), Color(0.52, 0.41, 0.2), 0.01)
	for k in 4:
		b.obox(Vector3(-0.05 * (k % 2), 0.95 - k * 0.085, 0.612 + k * 0.0066), Vector3(0.5 - 0.1 * (k % 2), 0.028, 0.02), Vector3(-0.077, 0, 0), Color(0.28, 0.21, 0.1), 0.0)
	var br := Color(0.27, 0.39, 0.34)
	b.m(MB.CARD, 0.62, 0.3)
	b.lathe(Vector3(0, 1.48, 0), [Vector2(0.48, 0), Vector2(0.46, 0.07), Vector2(0.0, 0.1)], br.darkened(0.2), 18)
	for s in [-1.0, 1.0]:
		b.tbox(s * 0.14, 1.56, 0.07 + s * 0.05, 0.16, 0.12, 0.34, 0.12, 0.24, br.darkened(0.1), 0, -0.03, 0.03)
		b.tube(Vector3(s * 0.14, 1.64, s * 0.05), Vector3(s * 0.12, 2.5, 0), 0.09, 0.12, br, 11)
	# the long coat, open at the hem and tied at the waist
	var rings: Array = []
	for q in [[1.98, 0.36, 0.27, 0.07], [2.2, 0.32, 0.24, 0.05], [2.48, 0.265, 0.195, 0.02], [2.6, 0.25, 0.18, 0.0], [2.78, 0.27, 0.19, 0.0], [3.0, 0.325, 0.205, 0.0], [3.14, 0.335, 0.2, 0.0], [3.25, 0.285, 0.165, 0.0], [3.32, 0.13, 0.11, 0.0]]:
		var ring: Array = []
		for k in 18:
			var a := TAU * k / 18.0
			var f: float = 1.0 + q[3] * cos(a * 6.0)
			ring.append(Vector3(cos(a) * q[1] * f, q[0], -sin(a) * q[2] * f))
		rings.append(ring)
	b.loft(rings, br)
	b.m(MB.CARD, 0.62, 0.35)
	b.ellipsoid(Vector3(0, 2.6, 0), Vector3(0.262, 0.04, 0.194), br.darkened(0.25))
	for s in [-1.0, 1.0]:         # lapels
		b.obox(Vector3(s * 0.075, 3.06, 0.2), Vector3(0.05, 0.36, 0.02), Vector3(-0.06, 0, s * 0.28), br.lightened(0.08), 0.005)
	b.obox(Vector3(0.012, 2.3, 0.235), Vector3(0.018, 0.5, 0.02), Vector3(-0.12, 0, 0), br.darkened(0.45), 0.0)
	b.tube(Vector3(0, 3.26, 0), Vector3(0, 3.44, 0.012), 0.07, 0.065, br, 10)
	b.ellipsoid(Vector3(0, 3.56, 0.02), Vector3(0.115, 0.155, 0.135), br)
	b.ellipsoid(Vector3(0, 3.6, -0.022), Vector3(0.13, 0.13, 0.142), br.darkened(0.2))
	b.tbox(0, 3.53, 0.15, 0.03, 0.07, 0.03, 0.02, 0.01, br)
	# left arm: a roll of plans
	b.tube(Vector3(0.29, 3.16, 0), Vector3(0.43, 2.82, 0.02), 0.095, 0.075, br, 10)
	b.ellipsoid(Vector3(0.43, 2.82, 0.02), Vector3(0.076, 0.076, 0.076), br)
	b.tube(Vector3(0.43, 2.82, 0.02), Vector3(0.37, 2.55, 0.21), 0.075, 0.055, br, 10)
	b.ellipsoid(Vector3(0.365, 2.52, 0.25), Vector3(0.055, 0.06, 0.06), br)
	b.tube(Vector3(0.5, 2.44, 0.2), Vector3(0.18, 2.6, 0.34), 0.04, 0.04, br.lightened(0.1), 9)
	# right arm: the atom
	b.tube(Vector3(-0.29, 3.16, 0), Vector3(-0.5, 3.42, 0.04), 0.095, 0.075, br, 10)
	b.ellipsoid(Vector3(-0.5, 3.42, 0.04), Vector3(0.076, 0.076, 0.076), br)
	b.tube(Vector3(-0.5, 3.42, 0.04), Vector3(-0.5, 3.86, 0.08), 0.075, 0.05, br, 10)
	b.ellipsoid(Vector3(-0.5, 3.92, 0.09), Vector3(0.055, 0.07, 0.055), br)
	var o := Vector3(-0.5, 4.32, 0.1)
	b.m(MB.CARD, 0.75, 0.5)
	b.tube(Vector3(-0.5, 3.96, 0.09), o - Vector3(0, 0.09, 0), 0.016, 0.016, br, 7)
	b.ellipsoid(o, Vector3(0.1, 0.1, 0.1), Color(0.5, 0.42, 0.22))
	for k in 3:
		var bs := Basis(Vector3.UP, 0.6) * Basis(Vector3(0, 0, 1), k * PI / 3.0)
		var pts: Array = []
		for j in 25:
			var a := TAU * j / 24.0
			pts.append(o + bs * Vector3(cos(a) * 0.38, sin(a) * 0.15, 0))
		b.pipe(pts, 0.016, Color(0.5, 0.42, 0.22), 6)
		b.ellipsoid(o + bs * Vector3(cos(k * 2.2) * 0.38, sin(k * 2.2) * 0.15, 0), Vector3(0.036, 0.036, 0.036), br)


static func _fountain(b: MB) -> void:
	stone(b)
	b.lathe(Vector3.ZERO, [Vector2(1.93, 0), Vector2(1.93, 0.07), Vector2(1.84, 0.1), Vector2(1.84, 0.36), Vector2(1.94, 0.4), Vector2(1.94, 0.48), Vector2(1.6, 0.48), Vector2(1.58, 0.44), Vector2(1.56, 0.12), Vector2(0.0, 0.12)], STONE, 40)
	glass(b)
	b.lathe(Vector3.ZERO, [Vector2(1.575, 0.33), Vector2(0.0, 0.335)], Color(0.37, 0.42, 0.44), 40)         # frozen over
	stone(b)
	b.lathe(Vector3.ZERO, [Vector2(0.44, 0.12), Vector2(0.42, 0.42), Vector2(0.28, 0.5), Vector2(0.2, 0.74), Vector2(0.18, 1.0), Vector2(0.26, 1.16), Vector2(0.62, 1.28), Vector2(0.84, 1.4), Vector2(0.86, 1.47),
		Vector2(0.78, 1.48), Vector2(0.56, 1.38), Vector2(0.2, 1.36), Vector2(0.12, 1.46), Vector2(0.1, 1.72), Vector2(0.15, 1.8), Vector2(0.11, 1.92), Vector2(0.0, 1.97)], STONE.lightened(0.05), 26)
	# icicles under the bowl, leaves and a can on the ice
	b.m(MB.CARD, 0.9)
	for k in 14:
		var a := TAU * k / 14.0 + 0.2 * (k % 3)
		b.tube(Vector3(cos(a) * 0.82, 1.39, sin(a) * 0.82), Vector3(cos(a) * 0.82, 1.39 - 0.12 - 0.09 * ((k * 5) % 4), sin(a) * 0.82), 0.022, 0.003, Color(0.66, 0.74, 0.78), 5)
	clean(b)
	b.tube(Vector3(0.9, 0.36, 0.62), Vector3(0.98, 0.36, 0.7), 0.035, 0.035, P.RED, 9, P.STEEL)
	b.m(-1)


static func _bench(b: MB) -> void:
	stone(b)
	for s in [-1.0, 1.0]:
		b.tbox(s * 0.7, 0, 0.0, 0.13, 0.4, 0.52, 0.11, 0.46, STONE, 0, 0, 0.02)
		b.hexa([Vector3(s * 0.7 - 0.05, 0.36, -0.27), Vector3(s * 0.7 + 0.05, 0.36, -0.27), Vector3(s * 0.7 + 0.05, 0.36, -0.17), Vector3(s * 0.7 - 0.05, 0.36, -0.17),
			Vector3(s * 0.7 - 0.045, 0.9, -0.36), Vector3(s * 0.7 + 0.045, 0.9, -0.36), Vector3(s * 0.7 + 0.045, 0.9, -0.3), Vector3(s * 0.7 - 0.045, 0.9, -0.3)], STONE, 0.015)
	wood(b)
	for k in 4:
		b.box(0, 0.4, -0.14 + k * 0.12, 1.8, 0.04, 0.095, P.WOOD.lightened(0.04 * (k % 2)), 0.012)
	for k in 3:
		b.obox(Vector3(0, 0.58 + k * 0.125, -0.21 - k * 0.022), Vector3(1.8, 0.095, 0.035), Vector3(-0.17, 0, 0), P.WOOD.lightened(0.04 * (k % 2)), 0.012)
	b.m(-1)


## What people dropped when they ran: two suitcases, one burst open, and a bag.
static func _luggage(b: MB) -> void:
	var br := Color(0.43, 0.23, 0.15)
	cloth(b, 0.6)
	b.rbox(-0.2, 0.02, -0.12, 0.62, 0.42, 0.2, 0.3, br, 0.035)
	rubber(b)
	for x: float in [-0.17, 0.17]:
		b.rbox(-0.2 + x * cos(0.3), 0.012, -0.12 - x * sin(0.3), 0.035, 0.438, 0.212, 0.3, br.darkened(0.45), 0.01)
	b.rbox(-0.2, 0.44, -0.12, 0.17, 0.03, 0.03, 0.3, P.BLACK)
	# the open one: shell, lid and clothes
	cloth(b, 0.6)
	b.rbox(0.2, 0, 0.16, 0.62, 0.12, 0.42, -0.45, Color(0.24, 0.33, 0.39), 0.025)
	b.obox(Vector3(0.33, 0.2, -0.12), Vector3(0.6, 0.06, 0.4), Vector3(1.15, -0.45, 0), Color(0.22, 0.3, 0.36), 0.02)
	cloth(b, 0.3)
	P.bag(b, Vector3(0.14, 0.15, 0.14), 0.5, 0.4, 0.26, 0.13, Color(0.66, 0.62, 0.52))
	P.bag(b, Vector3(0.3, 0.15, 0.24), -0.9, 0.34, 0.2, 0.12, Color(0.52, 0.2, 0.17))
	b.rbox(-0.12, 0.0, 0.4, 0.4, 0.02, 0.26, 0.9, Color(0.34, 0.4, 0.5), 0.0)
	P.bag(b, Vector3(-0.3, 0.1, 0.34), 1.2, 0.34, 0.2, 0.18, Color(0.36, 0.38, 0.27))
	clean(b)
	b.rbox(0.44, 0.004, 0.42, 0.2, 0.012, 0.14, 1.0, CREAM, 0.0)
	b.m(-1)


static func _barrier(b: MB) -> void:
	stone(b)
	b.tbox(0, 0, 0, 1.92, 0.1, 0.62, 1.92, 0.62, STONE, 0, 0, 0.02)
	b.tbox(0, 0.1, 0, 1.92, 0.24, 0.6, 1.92, 0.3, STONE, 0, 0, 0.015)
	b.tbox(0, 0.34, 0, 1.92, 0.5, 0.3, 1.92, 0.19, STONE.lightened(0.05), 0, 0, 0.025)
	clean(b, 0.4)
	for s in [-1.0, 1.0]:
		for k in 5:
			b.hexa([Vector3(-0.86 + k * 0.38, 0.44, s * 0.135), Vector3(-0.68 + k * 0.38, 0.44, s * 0.135), Vector3(-0.68 + k * 0.38, 0.44, s * 0.146), Vector3(-0.86 + k * 0.38, 0.44, s * 0.146),
				Vector3(-0.76 + k * 0.38, 0.74, s * 0.102), Vector3(-0.58 + k * 0.38, 0.74, s * 0.102), Vector3(-0.58 + k * 0.38, 0.74, s * 0.113), Vector3(-0.76 + k * 0.38, 0.74, s * 0.113)], Color(0.62, 0.2, 0.14) if k % 2 == 0 else P.WHITE, 0.0)
	rust(b)
	for x: float in [-0.55, 0.55]:
		b.pipe([Vector3(x - 0.08, 0.82, 0), Vector3(x - 0.07, 0.9, 0), Vector3(x + 0.07, 0.9, 0), Vector3(x + 0.08, 0.82, 0)], 0.012, Color(0.4, 0.36, 0.33), 5)
	b.m(-1)


## Three beams welded crosswise.
static func _hedgehog(b: MB) -> void:
	rust(b)
	var col := Color(0.42, 0.36, 0.33)
	for q in [[Vector3(-0.5, 0, -0.42), Vector3(0.5, 1.08, 0.42)], [Vector3(0.5, 0, -0.42), Vector3(-0.5, 1.08, 0.42)], [Vector3(0, 0, 0.58), Vector3(0, 1.08, -0.58)]]:
		var d: Vector3 = ((q[1] as Vector3) - q[0]).normalized()
		var u: Vector3 = b._frame(d)[1]
		b.rod(q[0], q[1], 0.026, col.darkened(0.1), 0.13)
		for s in [-1.0, 1.0]:
			b.rod((q[0] as Vector3) + u * s * 0.07, (q[1] as Vector3) + u * s * 0.07, 0.13, col, 0.024)
	b.box(0, 0.44, 0, 0.22, 0.2, 0.22, col.darkened(0.15))
	b.m(-1)


static func _dumpster(b: MB) -> void:
	paint(b, 0.45)
	b.tbox(0, 0.14, 0, 1.7, 0.94, 0.78, 1.84, 0.94, GREEN, 0, 0, 0.02)
	for s in [-1.0, 1.0]:
		for k in 4:
			b.hexa([Vector3(-0.62 + k * 0.4, 0.2, s * 0.385), Vector3(-0.54 + k * 0.4, 0.2, s * 0.385), Vector3(-0.54 + k * 0.4, 0.2, s * 0.425), Vector3(-0.62 + k * 0.4, 0.2, s * 0.425),
				Vector3(-0.64 + k * 0.42, 1.0, s * 0.45), Vector3(-0.56 + k * 0.42, 1.0, s * 0.45), Vector3(-0.56 + k * 0.42, 1.0, s * 0.49), Vector3(-0.64 + k * 0.42, 1.0, s * 0.49)], GREEN.darkened(0.12), 0.012)
		b.tube(Vector3(s * 0.92, 0.78, -0.2), Vector3(s * 0.92, 0.78, 0.2), 0.03, 0.03, P.STEEL_D, 8)
	b.box(0, 1.04, 0, 1.92, 0.07, 1.0, GREEN.darkened(0.2), 0.02)
	rubber(b)
	b.box(0, 1.09, 0.02, 1.74, 0.03, 0.82, GAP, 0.0)
	for q in [[-0.5, 1.2, 0.06, 0.4, 0.62], [0.06, 1.17, 0.14, -0.5, 0.56], [-0.2, 1.29, -0.12, 1.2, 0.48]]:
		P.bag(b, Vector3(q[0], q[1], q[2]), q[3], q[4], 0.44, 0.34, Color(0.1, 0.1, 0.12))
	paint(b, 0.45)
	b.obox(Vector3(0.5, 1.14, -0.02), Vector3(0.86, 0.035, 0.98), Vector3(0, 0, 0.05), GREEN.darkened(0.3), 0.01)       # one lid shut,
	b.obox(Vector3(-0.46, 1.5, -0.52), Vector3(0.9, 0.9, 0.035), Vector3(-0.22, 0, 0), GREEN.darkened(0.3), 0.01)    # one thrown back
	clean(b)
	b.rbox(0.3, 1.17, 0.3, 0.32, 0.12, 0.2, 0.5, Color(0.6, 0.48, 0.32), 0.0)
	for s in [-1.0, 1.0]:
		for t in [-1.0, 1.0]:
			rubber(b)
			b.tube(Vector3(s * 0.7, 0.08, t * 0.3 - 0.03), Vector3(s * 0.7, 0.08, t * 0.3 + 0.03), 0.08, 0.08, P.BLACK, 10)
	b.m(-1)


## Shelter at the bus stop; most of its panes are gone.
static func _busstop(b: MB) -> void:
	paint(b)
	for s in [-1.0, 1.0]:
		b.box(s * 1.38, 0, -0.38, 0.08, 2.32, 0.08, P.STEEL_D)
		b.box(s * 1.38, 0, 0.36, 0.07, 2.36, 0.07, P.STEEL_D)
		b.box(s * 1.38, 0.28, 0, 0.04, 0.05, 0.7, P.STEEL_D)
		b.box(s * 1.38, 1.96, 0, 0.04, 0.05, 0.7, P.STEEL_D)
		b.box(s * 0.46, 0, -0.38, 0.05, 2.3, 0.05, P.STEEL_D)
		b.box(s * 1.38, 0.32, 0, 0.025, 0.62, 0.68, TEAL.darkened(0.12))
	for y: float in [0.28, 0.96, 1.98]:
		b.box(0, y, -0.38, 2.72, 0.045, 0.045, P.STEEL_D)
	b.box(0, 0.32, -0.385, 2.7, 0.64, 0.025, TEAL.darkened(0.12))
	glass(b)
	var gs := Color(0.36, 0.46, 0.5)
	for q in [[-1.34, 1.0, 0.0, 0.0], [-0.48, 1.0, -0.42, 0.72], [0.46, 1.0, 0.36, 0.95]]:
		var x: float = q[0]
		b.quad(Vector3(x, 1.0, -0.38), Vector3(x + 0.8, 1.0, -0.38), Vector3(x + 0.5 + q[2] * 0.3, 1.22 + q[3] * 0.3, -0.38), Vector3(x, 1.5 + q[3] * 0.45, -0.38), gs)
	b.quad(Vector3(0.88, 1.97, -0.38), Vector3(0.48, 1.97, -0.38), Vector3(0.48, 1.5, -0.38), Vector3(0.6, 1.8, -0.38), gs)
	b.quad(Vector3(1.38, 1.0, -0.34), Vector3(1.38, 1.0, 0.32), Vector3(1.38, 1.36, 0.1), Vector3(1.38, 1.94, -0.34), gs)
	paint(b)
	b.hexa([Vector3(-1.56, 2.3, -0.6), Vector3(1.56, 2.3, -0.6), Vector3(1.56, 2.4, 0.66), Vector3(-1.56, 2.4, 0.66),
		Vector3(-1.56, 2.38, -0.6), Vector3(1.56, 2.38, -0.6), Vector3(1.56, 2.5, 0.66), Vector3(-1.56, 2.5, 0.66)], TEAL, 0.02)
	for k in 5:
		b.hexa([Vector3(-1.42 + k * 0.7, 2.37, -0.58), Vector3(-1.36 + k * 0.7, 2.37, -0.58), Vector3(-1.36 + k * 0.7, 2.49, 0.64), Vector3(-1.42 + k * 0.7, 2.49, 0.64),
			Vector3(-1.42 + k * 0.7, 2.41, -0.58), Vector3(-1.36 + k * 0.7, 2.41, -0.58), Vector3(-1.36 + k * 0.7, 2.53, 0.64), Vector3(-1.42 + k * 0.7, 2.53, 0.64)], TEAL.darkened(0.15), 0.0)
	b.box(0, 2.29, 0.69, 3.16, 0.25, 0.05, CREAM.darkened(0.06), 0.01)
	clean(b)
	b.box(-0.8, 2.34, 0.716, 0.14, 0.14, 0.01, P.RED, 0.0)
	for k in 2:
		sign_(b, Vector3(-0.54 + k * 0.26, 2.32, 0.722), Vector2(0.19, 0.185), [CHE, ZHAN][k], GAP, 0.11)
	wood(b)
	for k in 3:
		b.box(-0.2, 0.44, -0.24 + k * 0.13, 1.9, 0.045, 0.11, P.WOOD, 0.01)
	paint(b)
	for x: float in [-0.95, 0.55]:
		b.box(x, 0, -0.12, 0.06, 0.44, 0.3, P.STEEL_D)
	clean(b)
	b.box(0.92, 1.06, -0.35, 0.5, 0.74, 0.02, CREAM, 0.0)
	b.box(0.92, 1.66, -0.338, 0.44, 0.1, 0.01, P.RED, 0.0)
	for k in 8:
		b.box(0.92, 1.12 + k * 0.064, -0.338, 0.42, 0.012, 0.008, Color(0.3, 0.3, 0.32), 0.0)
	b.m(-1)


static func _kiosk(b: MB) -> void:
	var c := Color(0.33, 0.49, 0.46)
	paint(b, 0.45)
	b.box(0, 0, 0, 2.7, 0.14, 1.7, P.STEEL_D)
	b.box(0, 0.14, 0, 2.66, 1.96, 1.66, c, 0.02)
	for s in [-1.0, 1.0]:
		for t in [-1.0, 1.0]:
			b.box(s * 1.31, 0.1, t * 0.81, 0.09, 2.02, 0.09, c.darkened(0.25))
		for k in 5:
			b.box(s * 1.335, 0.2, -0.62 + k * 0.31, 0.02, 1.84, 0.03, c.darkened(0.2), 0.0)
	for k in 8:
		b.box(-1.15 + k * 0.33, 0.2, -0.835, 0.03, 1.84, 0.02, c.darkened(0.2), 0.0)
	b.box(0, 2.1, 0.02, 2.96, 0.1, 1.94, c.darkened(0.35), 0.02)
	b.box(0, 2.2, 0.02, 2.8, 0.06, 1.78, P.STEEL_D, 0.02)
	b.box(0.6, 2.26, -0.3, 0.5, 0.22, 0.4, P.STEEL, 0.02)
	# the window with what is left on the shelves
	rubber(b)
	b.box(-0.2, 0.98, 0.826, 1.94, 0.9, 0.02, Color(0.1, 0.12, 0.13), 0.0)
	clean(b)
	for k in 7:
		var cc: Color = [P.RED, CREAM, P.BLUE, P.YELLOW, P.WHITE, TEAL, ORANGE][k]
		if k != 3:
			b.box(-1.02 + k * 0.27, 1.06, 0.845, 0.18, 0.2 + 0.07 * (k % 3), 0.03, cc, 0.0)
		if k % 3 != 1:
			b.box(-1.0 + k * 0.27, 1.5, 0.845, 0.13, 0.22, 0.03, cc.darkened(0.2), 0.0)
	paint(b)
	b.box(-0.2, 1.46, 0.85, 1.9, 0.03, 0.05, P.STEEL_D, 0.0)
	for x: float in [-1.16, -0.52, 0.12, 0.76]:
		b.box(x, 0.96, 0.85, 0.05, 0.94, 0.05, c.lightened(0.2), 0.0)
	wood(b)
	b.box(-0.2, 0.9, 0.96, 2.06, 0.05, 0.3, P.WOOD_L, 0.012)
	paint(b)
	b.box(-0.2, 0.2, 0.838, 1.9, 0.64, 0.02, c.lightened(0.1), 0.01)
	b.box(1.06, 0.16, 0.838, 0.48, 1.8, 0.02, c.lightened(0.04), 0.01)
	chrome(b)
	b.box(0.9, 1.0, 0.86, 0.03, 0.16, 0.03, P.STEEL, 0.0)
	# striped awning
	cloth(b)
	for k in 9:
		var x0 := -1.3 + k * 0.245
		var col := Color(0.62, 0.2, 0.15) if k % 2 == 0 else Color(0.76, 0.72, 0.62)
		b.quad(Vector3(x0, 2.08, 0.86), Vector3(x0 + 0.245, 2.08, 0.86), Vector3(x0 + 0.245, 1.8, 1.42), Vector3(x0, 1.8, 1.42), col)
		b.quad(Vector3(x0, 1.8, 1.42), Vector3(x0 + 0.245, 1.8, 1.42), Vector3(x0 + 0.245, 1.66, 1.43), Vector3(x0, 1.64 + 0.05 * (k % 2), 1.43), col.darkened(0.1))
	paint(b)
	for x: float in [-1.28, 0.9]:
		b.rod(Vector3(x, 1.5, 0.86), Vector3(x, 1.79, 1.4), 0.025, P.STEEL_D)
	b.box(0.0, 2.26, 0.92, 2.3, 0.36, 0.06, Color(0.6, 0.18, 0.14), 0.015)
	clean(b)
	for k in 3:
		sign_(b, Vector3(-0.66 + k * 0.5, 2.315, 0.952), Vector2(0.28, 0.25), [RI, YONG, PIN][k], CREAM, 0.12)
	b.m(-1)


static func _lamp(b: MB) -> void:
	paint(b)
	b.lathe(Vector3.ZERO, [Vector2(0.17, 0), Vector2(0.17, 0.06), Vector2(0.13, 0.1), Vector2(0.12, 0.5), Vector2(0.075, 0.58), Vector2(0.06, 2.4), Vector2(0.048, 4.7)], P.STEEL_D, 12)
	b.box(0, 0.2, 0.115, 0.1, 0.22, 0.03, P.STEEL_D.lightened(0.08), 0.01)
	b.pipe([Vector3(0, 4.66, 0), Vector3(0, 4.86, 0.06), Vector3(0, 4.95, 0.26), Vector3(0, 4.96, 0.6), Vector3(0, 4.92, 1.0)], 0.04, P.STEEL_D, 8)
	b.tbox(0, 4.85, 1.17, 0.28, 0.14, 0.64, 0.16, 0.5, P.STEEL, 0, 0, 0.03)
	clean(b)
	b.box(0, 4.8, 1.18, 0.22, 0.055, 0.5, power(Color(1.0, 0.88, 0.62)), 0.015)
	b.m(-1)


static func _flood(b: MB) -> void:
	paint(b)
	for k in 3:
		var a := TAU * k / 3.0 + 0.5
		b.tube(Vector3(0, 1.2, 0), Vector3(cos(a) * 0.44, 0.02, sin(a) * 0.44), 0.02, 0.02, Color(0.72, 0.56, 0.18), 7)
	b.tube(Vector3(0, 0.95, 0), Vector3(0, 2.28, 0), 0.032, 0.026, P.STEEL_D, 8)
	b.cyl(0, 1.16, 0, 0.05, 0.05, 0.1, P.BLACK, 9)
	b.box(0, 2.2, 0, 0.9, 0.05, 0.05, P.STEEL_D)
	for s in [-1.0, 1.0]:
		b.box(s * 0.26, 2.0, 0.07, 0.42, 0.34, 0.14, P.STEEL_D, 0.025)
		for k in 5:
			b.box(s * 0.26 - 0.15 + k * 0.075, 2.02, -0.02, 0.015, 0.3, 0.06, P.STEEL_D.darkened(0.2), 0.0)
		clean(b)
		b.box(s * 0.26, 2.03, 0.145, 0.36, 0.28, 0.015, glow(Color(0.95, 0.98, 1.0)), 0.0)
		paint(b)
	rubber(b)
	b.pipe([Vector3(0, 2.1, -0.04), Vector3(0.05, 1.5, -0.06), Vector3(0.02, 0.6, -0.1), Vector3(0.14, 0.03, -0.3), Vector3(0.4, 0.02, -0.34)], 0.014, P.BLACK, 5)
	b.m(-1)


static func _bin(b: MB) -> void:
	paint(b, 0.45)
	b.lathe(Vector3.ZERO, [Vector2(0.17, 0.02), Vector2(0.2, 0.04), Vector2(0.245, 0.68), Vector2(0.27, 0.7), Vector2(0.27, 0.74), Vector2(0.22, 0.74), Vector2(0.21, 0.58), Vector2(0.0, 0.56)], GREEN, 16)
	for k in 8:
		var a := TAU * k / 8.0
		b.rod(Vector3(cos(a) * 0.2, 0.06, sin(a) * 0.2), Vector3(cos(a) * 0.25, 0.68, sin(a) * 0.25), 0.03, GREEN.darkened(0.2))
	clean(b)
	P.bag(b, Vector3(0.02, 0.68, 0.02), 0.5, 0.32, 0.28, 0.16, CREAM.darkened(0.1))
	b.tube(Vector3(-0.1, 0.72, -0.06), Vector3(-0.04, 0.86, -0.1), 0.035, 0.03, P.RED, 8)
	b.m(-1)


static func _pole(b: MB) -> void:
	wood(b)
	b.cyl(0, 0, 0, 0.14, 0.1, 7.0, P.WOOD_D, 11)
	for k in 2:
		b.box(0, 6.1 + k * 0.5, 0, 0.1, 0.1, 1.7 - k * 0.4, P.WOOD_D)
		clean(b, 0.8)
		for s in [-1.0, 1.0]:
			b.lathe(Vector3(0, 6.2 + k * 0.5, s * (0.75 - k * 0.2)), [Vector2(0.03, 0), Vector2(0.055, 0.03), Vector2(0.035, 0.06), Vector2(0.05, 0.1), Vector2(0.0, 0.15)], P.WHITE, 9)
		wood(b)
	paint(b)
	b.rod(Vector3(0, 5.6, 0.1), Vector3(0, 6.1, 0.5), 0.03, P.STEEL_D)
	b.rod(Vector3(0, 5.6, -0.1), Vector3(0, 6.1, -0.5), 0.03, P.STEEL_D)
	clean(b)
	b.box(0.145, 1.5, 0, 0.012, 0.24, 0.18, P.YELLOW, 0.0)
	b.m(-1)


static func _flagpole(b: MB) -> void:
	stone(b)
	b.lathe(Vector3.ZERO, [Vector2(0.3, 0), Vector2(0.28, 0.1), Vector2(0.2, 0.14), Vector2(0.18, 0.26), Vector2(0.0, 0.27)], STONE, 16)
	paint(b)
	b.cyl(0, 0.24, 0, 0.05, 0.032, 6.5, P.WHITE, 10)
	b.ball(0, 6.8, 0, 0.06, Color(0.6, 0.48, 0.2))
	# torn flag
	cloth(b)
	var blue := Color(0.27, 0.36, 0.47)
	var n := 7
	for i in n:
		for row in 3:
			var q: Array = []
			for c in [[i, row], [i + 1, row], [i + 1, row + 1], [i, row + 1]]:
				var u := float(c[0]) / n
				q.append(Vector3(0.05 + u * 0.92, 6.56 - float(c[1]) * 0.3 - u * u * 0.34, sin(u * 5.5 + float(c[1]) * 0.5) * 0.13 * u))
			if i == n - 1 and row == 2:
				q[2] = (q[2] as Vector3).lerp(q[0], 0.5)
			b.quad(q[0], q[1], q[2], q[3], Color(0.72, 0.71, 0.66) if row == 1 else blue)
	b.m(-1)


# ------------------------------------------------------------------ playground
static func _hoop(b: MB) -> void:
	paint(b)
	b.cyl(0, 0, -0.2, 0.08, 0.065, 3.0, P.STEEL_D, 10)
	b.rod(Vector3(0, 2.9, -0.2), Vector3(0, 2.9, 0.27), 0.07, P.STEEL_D)
	b.rod(Vector3(0, 2.4, -0.2), Vector3(0, 2.66, 0.27), 0.05, P.STEEL_D)
	b.box(0, 2.48, 0.3, 1.24, 0.88, 0.045, P.WHITE, 0.012)
	for q in [[0.0, 2.64, 0.46, 0.03], [0.0, 2.96, 0.46, 0.03], [-0.215, 2.64, 0.03, 0.35], [0.215, 2.64, 0.03, 0.35]]:
		b.box(q[0], q[1], 0.326, q[2], q[3], 0.008, P.RED, 0.0)
	var pts: Array = []
	for k in 17:
		pts.append(Vector3(cos(TAU * k / 16.0) * 0.24, 2.6, 0.58 + sin(TAU * k / 16.0) * 0.24))
	b.pipe(pts, 0.018, ORANGE, 6)
	cloth(b)
	for k in 8:                   # what is left of the net
		var a := TAU * k / 8.0
		if k % 5 != 2:
			b.tube(Vector3(cos(a) * 0.23, 2.59, 0.58 + sin(a) * 0.23), Vector3(cos(a + 0.4) * 0.14, 2.28 + 0.05 * (k % 3), 0.58 + sin(a + 0.4) * 0.14), 0.007, 0.007, P.WHITE, 4)
	b.m(-1)


static func _swing(b: MB) -> void:
	paint(b)
	for s in [-1.0, 1.0]:
		for t in [-1.0, 1.0]:
			b.tube(Vector3(s * 1.34, 0, t * 0.82), Vector3(s * 1.22, 2.1, 0), 0.04, 0.04, P.RED, 9)
		b.rod(Vector3(s * 1.3, 0.7, -0.54), Vector3(s * 1.3, 0.7, 0.54), 0.035, P.RED.darkened(0.15))
	b.tube(Vector3(-1.36, 2.1, 0), Vector3(1.36, 2.1, 0), 0.045, 0.045, P.RED, 9)
	for s in [-1.0, 1.0]:
		var z: float = 0.12 * s
		var tilt := 0.16 if s > 0.0 else 0.0           # one hangs by a single chain
		chrome(b)
		for t in [-1.0, 1.0]:
			if s > 0.0 and t > 0.0:
				b.tube(Vector3(s * 0.52 + 0.2, 2.08, 0), Vector3(s * 0.52 + 0.22, 1.2, 0.02), 0.01, 0.01, P.STEEL_D, 5)
				continue
			b.tube(Vector3(s * 0.52 + t * 0.2, 2.08, 0), Vector3(s * 0.52 + t * 0.2, 0.52, z), 0.01, 0.01, P.STEEL_D, 5)
		wood(b)
		b.obox(Vector3(s * 0.52 + tilt * 0.4, 0.5 - tilt * 1.1, z), Vector3(0.5, 0.045, 0.2), Vector3(0, 0, -tilt * 5.6), P.WOOD, 0.012)
		paint(b)
	b.m(-1)


static func _slide(b: MB) -> void:
	paint(b)
	for s in [-1.0, 1.0]:
		b.tube(Vector3(s * 0.3, 0, -1.4), Vector3(s * 0.3, 1.6, -0.94), 0.028, 0.028, P.BLUE, 8)
		b.pipe([Vector3(s * 0.3, 1.5, -0.97), Vector3(s * 0.32, 2.12, -0.82), Vector3(s * 0.33, 2.14, -0.56), Vector3(s * 0.33, 1.72, -0.42)], 0.024, P.BLUE, 7)
		b.tube(Vector3(s * 0.28, 0, 0.5), Vector3(s * 0.28, 0.84, 0.5), 0.026, 0.026, P.BLUE, 8)
		b.tube(Vector3(s * 0.28, 0, -0.5), Vector3(s * 0.28, 1.56, -0.5), 0.026, 0.026, P.BLUE, 8)
	for k in 5:
		b.box(0, 0.24 + k * 0.28, -1.33 + k * 0.08, 0.6, 0.035, 0.1, P.STEEL)
	b.box(0, 1.55, -0.7, 0.64, 0.05, 0.54, Color(0.78, 0.6, 0.2))
	# the chute: a polished trough between painted rims
	var last: Array = []
	for q in [[1.58, -0.44], [1.3, -0.12], [0.84, 0.42], [0.46, 0.9], [0.26, 1.22], [0.2, 1.5]]:
		if not last.is_empty():
			b.m(MB.CARD, 0.72, 0.35)
			b.quad(Vector3(-0.27, last[0], last[1]), Vector3(0.27, last[0], last[1]), Vector3(0.27, q[0], q[1]), Vector3(-0.27, q[0], q[1]), Color(0.66, 0.66, 0.64))
			paint(b)
			for s in [-1.0, 1.0]:
				b.rod(Vector3(s * 0.29, last[0] + 0.06, last[1]), Vector3(s * 0.29, q[0] + 0.06, q[1]), 0.04, Color(0.78, 0.56, 0.16), 0.16)
		last = q
	b.m(-1)


static func _seesaw(b: MB) -> void:
	paint(b)
	for s in [-1.0, 1.0]:
		b.tube(Vector3(-0.22, 0, s * 0.16), Vector3(0, 0.52, s * 0.1), 0.03, 0.03, P.BLUE, 8)
		b.tube(Vector3(0.22, 0, s * 0.16), Vector3(0, 0.52, s * 0.1), 0.03, 0.03, P.BLUE, 8)
	b.tube(Vector3(0, 0.53, -0.16), Vector3(0, 0.53, 0.16), 0.045, 0.045, P.STEEL_D, 9)
	wood(b)
	b.rod(Vector3(-1.38, 0.2, 0), Vector3(1.38, 0.94, 0), 0.17, Color(0.6, 0.22, 0.15), 0.07)
	chrome(b)
	for q in [[-0.98, 0.34], [0.98, 0.86]]:
		b.pipe([Vector3(q[0], q[1], -0.04), Vector3(q[0], q[1] + 0.26, -0.13), Vector3(q[0], q[1] + 0.3, 0.0), Vector3(q[0], q[1] + 0.26, 0.13), Vector3(q[0], q[1], 0.04)], 0.016, P.STEEL, 6)
	paint(b)
	b.obox(Vector3(-1.28, 0.27, 0), Vector3(0.3, 0.04, 0.32), Vector3(0, 0, 0.26), P.YELLOW)
	b.obox(Vector3(1.28, 0.96, 0), Vector3(0.3, 0.04, 0.32), Vector3(0, 0, 0.26), P.YELLOW)
	b.m(-1)


static func _climber(b: MB) -> void:
	paint(b)
	for i in 3:
		for j in 3:
			var x := -0.8 + i * 0.8
			var z := -0.8 + j * 0.8
			b.tube(Vector3(x, 0, z), Vector3(x, 1.62 if i == 1 or j == 1 else 1.08, z), 0.028, 0.028, TEAL, 8)
	for k in 2:
		var y := 0.55 + k * 0.5
		for i in 3:
			var x := -0.8 + i * 0.8
			b.tube(Vector3(x, y, -0.8), Vector3(x, y, 0.8), 0.024, 0.024, [P.YELLOW, P.RED][k], 8)
			b.tube(Vector3(-0.8, y, x), Vector3(0.8, y, x), 0.024, 0.024, [P.YELLOW, P.RED][k], 8)
	b.tube(Vector3(0, 1.6, -0.8), Vector3(0, 1.6, 0.8), 0.028, 0.028, TEAL, 8)
	b.tube(Vector3(-0.8, 1.6, 0), Vector3(0.8, 1.6, 0), 0.028, 0.028, TEAL, 8)
	b.m(-1)


static func _sandbox(b: MB) -> void:
	wood(b)
	for s in [-1.0, 1.0]:
		b.box(s * 0.9, 0, 0, 0.12, 0.22, 1.92, P.WOOD, 0.015)
		b.box(0, 0, s * 0.9, 1.68, 0.22, 0.12, P.WOOD.darkened(0.06), 0.015)
		for t in [-1.0, 1.0]:
			b.box(s * 0.82, 0.22, t * 0.82, 0.34, 0.04, 0.34, P.WOOD_L, 0.01)
	b.m(MB.DIRT, 0.2)
	b.box(0, 0.02, 0, 1.7, 0.1, 1.7, Color(0.8, 0.72, 0.55), 0.0)
	b.lathe(Vector3(0.3, 0.1, -0.22), [Vector2(0.46, 0.0), Vector2(0.3, 0.1), Vector2(0.14, 0.2), Vector2(0.0, 0.23)], Color(0.84, 0.76, 0.58), 14)
	b.lathe(Vector3(-0.42, 0.1, -0.4), [Vector2(0.13, 0.0), Vector2(0.1, 0.15), Vector2(0.0, 0.155)], Color(0.82, 0.74, 0.57), 12)
	clean(b, 0.6)
	b.lathe(Vector3(-0.4, 0.12, 0.34), [Vector2(0.085, 0.0), Vector2(0.12, 0.16), Vector2(0.13, 0.17), Vector2(0.11, 0.17), Vector2(0.08, 0.04), Vector2(0.0, 0.04)], P.RED, 14)
	b.obox(Vector3(0.1, 0.15, 0.42), Vector3(0.36, 0.02, 0.03), Vector3(0, 0.5, 0.1), P.BLUE, 0.0)
	b.obox(Vector3(0.28, 0.14, 0.32), Vector3(0.14, 0.02, 0.11), Vector3(0, 0.5, 0.1), P.BLUE, 0.0)
	b.m(-1)


static func _snowman(b: MB) -> void:
	b.m(MB.SNOW, 0.3)
	var sn := Color(0.54, 0.55, 0.57)
	b.ball(0, 0.3, 0, 0.38, sn, 0.9)
	b.ball(0.01, 0.82, 0, 0.28, sn, 0.94)
	b.ball(0, 1.22, 0.01, 0.2, sn)
	clean(b)
	b.tube(Vector3(0, 1.22, 0.18), Vector3(0.02, 1.2, 0.42), 0.034, 0.004, ORANGE, 8)
	for s in [-1.0, 1.0]:
		b.ball(s * 0.07, 1.29, 0.19, 0.022, P.BLACK)
	for k in 4:
		b.ball(-0.07 + k * 0.046, 1.12 - 0.02 * (1.0 - absf(k - 1.5)), 0.185, 0.014, P.BLACK)
	for k in 3:
		b.ball(0.0, 0.7 + k * 0.12, 0.275 - 0.01 * absf(k - 1), 0.024, P.BLACK)
	b.m(MB.BARK)
	for s in [-1.0, 1.0]:
		b.pipe([Vector3(s * 0.24, 0.88, 0), Vector3(s * 0.46, 1.04, 0.04), Vector3(s * 0.66, 1.1, 0.06)], 0.014, Color(0.36, 0.28, 0.2), 5)
		b.tube(Vector3(s * 0.56, 1.07, 0.05), Vector3(s * 0.62, 1.2, 0.1), 0.01, 0.006, Color(0.36, 0.28, 0.2), 5)
	paint(b)
	b.lathe(Vector3(0.02, 1.36, 0), [Vector2(0.155, 0), Vector2(0.165, 0.02), Vector2(0.115, 0.2), Vector2(0.0, 0.2)], P.BLUE, 14)        # a bucket for a hat
	b.pipe([Vector3(-0.14, 1.4, 0.02), Vector3(-0.1, 1.5, 0.14), Vector3(0.12, 1.5, 0.14), Vector3(0.18, 1.4, 0.02)], 0.008, P.STEEL_D, 5)
	cloth(b)
	b.lathe(Vector3(0, 1.02, 0), [Vector2(0.2, 0), Vector2(0.245, 0.03), Vector2(0.235, 0.09), Vector2(0.18, 0.11)], Color(0.6, 0.18, 0.15), 14)
	b.obox(Vector3(0.12, 0.88, 0.25), Vector3(0.09, 0.32, 0.03), Vector3(-0.12, 0.2, 0.1), Color(0.56, 0.17, 0.14), 0.01)
	b.m(-1)


# ------------------------------------------------------------------ yards
static func _woodpile(b: MB) -> void:
	var i := 0
	for row in 5:
		for k in 5 - row % 2:
			var z := -0.35 + k * 0.175 + (row % 2) * 0.0875
			var r := 0.082 + 0.008 * ((i * 7) % 3)
			var x0 := -0.88 + 0.03 * ((i * 5) % 3)
			var x1 := 0.84 + 0.03 * ((i * 3) % 3)
			var y := 0.1 + row * 0.148
			b.m(MB.BARK)
			b.tube(Vector3(x0, y, z), Vector3(x1, y, z), r, r, Flora3D.BARK_C.lightened(0.06 * (i % 3)), 9, Color(0, 0, 0, 0), false)
			wood(b)
			b.tube(Vector3(x0 + 0.01, y, z), Vector3(x0 - 0.004, y, z), r * 0.94, r * 0.9, P.WOOD_L, 9)
			b.tube(Vector3(x1 - 0.01, y, z), Vector3(x1 + 0.004, y, z), r * 0.94, r * 0.9, P.WOOD_L, 9)
			i += 1
	wood(b)
	for s in [-1.0, 1.0]:
		for t in [-1.0, 1.0]:
			b.box(s * 0.7, 0, t * 0.47, 0.06, 0.94, 0.06, P.WOOD_D)
	cloth(b)
	b.obox(Vector3(0, 0.84, 0.02), Vector3(1.5, 0.025, 0.94), Vector3(0.05, 0, 0.02), Color(0.27, 0.38, 0.42), 0.01)        # a tarpaulin on top
	b.quad(Vector3(-0.74, 0.83, 0.49), Vector3(0.74, 0.85, 0.49), Vector3(0.7, 0.6, 0.53), Vector3(-0.72, 0.64, 0.53), Color(0.25, 0.35, 0.39))
	b.m(-1)


static func _shed(b: MB) -> void:
	b.m(MB.SIDING)
	b.box(0, 0, 0, 1.8, 1.8, 1.7, Color(0.62, 0.5, 0.38), 0.01)
	wood(b)
	for s in [-1.0, 1.0]:
		for t in [-1.0, 1.0]:
			b.box(s * 0.88, 0, t * 0.83, 0.09, 1.82, 0.09, P.WOOD_D)
	b.m(MB.SIDING)
	b.gable(0, 1.8, 0, 1.8, 0.56, 1.7, Color(0.62, 0.5, 0.38), true)
	b.m(MB.CORR, 0.45)
	for s in [-1.0, 1.0]:
		b.hexa([Vector3(-1.06, 1.7, s * 1.04), Vector3(1.06, 1.7, s * 1.04), Vector3(1.06, 2.39, 0), Vector3(-1.06, 2.39, 0),
			Vector3(-1.06, 1.74, s * 1.04), Vector3(1.06, 1.74, s * 1.04), Vector3(1.06, 2.43, 0), Vector3(-1.06, 2.43, 0)], Color(0.5, 0.48, 0.47), 0.0)
	b.m(MB.PLANKS)
	b.box(0.2, 0.04, 0.86, 0.76, 1.6, 0.04, Color(0.66, 0.56, 0.44), 0.012)
	wood(b)
	for y: float in [0.34, 1.3]:
		b.box(0.2, y, 0.885, 0.74, 0.1, 0.03, P.WOOD_D, 0.01)
	b.rod(Vector3(-0.1, 0.44, 0.888), Vector3(0.5, 1.3, 0.888), 0.09, P.WOOD_D, 0.03)
	chrome(b)
	b.box(0.5, 0.84, 0.9, 0.05, 0.12, 0.03, P.STEEL_D)
	b.m(MB.PAINT)
	b.box(-0.55, 1.0, 0.865, 0.4, 0.4, 0.03, P.WHITE.darkened(0.15))
	glass(b)
	b.box(-0.55, 1.04, 0.885, 0.32, 0.32, 0.01, GLASS, 0.0)
	b.m(-1)


static func _sandbags(b: MB) -> void:
	cloth(b, 0.4)
	for row in 4:
		var n := 4 if row % 2 == 0 else 3
		for k in n:
			var x := (k - (n - 1) * 0.5) * 0.48
			for s in ([-1, 1] if row < 2 else [0]):
				var h := float((k * 7 + row * 3 + s * 2) % 5) / 5.0
				P.bag(b, Vector3(x + 0.03 * (h - 0.5), 0.1 + row * 0.18, s * 0.2 + 0.02 * (h - 0.4)), 0.12 * (h - 0.5), 0.52, 0.42, 0.22, Color(0.56, 0.49, 0.36).lerp(Color(0.46, 0.42, 0.31), h), 0.08 * (h - 0.5))
	b.m(-1)


## Big tent of the relief agency: sagging roof, orange band, the door rolled up.
static func _aid_tent(b: MB) -> void:
	var cv := Color(0.7, 0.69, 0.6)
	var sec := [Vector2(-1.75, 0.0), Vector2(-1.78, 1.3), Vector2(-0.92, 1.88), Vector2(0.0, 2.32), Vector2(0.92, 1.88), Vector2(1.78, 1.3), Vector2(1.75, 0.0)]
	cloth(b, 0.45)
	var n := 8
	var hw := 2.36
	for i in n:
		var x0 := lerpf(-hw, hw, float(i) / n)
		var x1 := lerpf(-hw, hw, float(i + 1) / n)
		var s0 := 0.07 if i % 2 else 0.0
		var s1 := 0.07 - s0
		for k in 6:
			var p: Vector2 = sec[k]
			var q: Vector2 = sec[k + 1]
			var roof: bool = k in [1, 2, 3, 4]
			if k == 5 and absf((x0 + x1) * 0.5) < 0.6:
				continue                 # the way in
			var pd0 := s0 if roof and k != 1 else 0.0
			var pd1 := s1 if roof and k != 1 else 0.0
			var qd0 := s0 if roof and k != 4 else 0.0
			var qd1 := s1 if roof and k != 4 else 0.0
			b.quad(Vector3(x0, p.y - pd0, p.x), Vector3(x1, p.y - pd1, p.x), Vector3(x1, q.y - qd1, q.x), Vector3(x0, q.y - qd0, q.x), cv if roof else cv.darkened(0.1), Vector3(0, 0.9, 0))
	# gable ends, the hem of the roof, a band around it
	for s in [-1.0, 1.0]:
		for k in [0, 1, 2]:
			var p: Vector2 = sec[k]
			var q: Vector2 = sec[k + 1]
			b.quad(Vector3(s * hw, p.y, p.x), Vector3(s * hw, q.y, q.x), Vector3(s * hw, q.y, -q.x), Vector3(s * hw, p.y, -p.x), cv.darkened(0.08), Vector3(0, 0.9, 0))
		b.box(0, 1.16, s * 1.8, hw * 2.0 + 0.06, 0.16, 0.03, cv.darkened(0.05), 0.0)
		b.box(s * (hw + 0.012), 0.72, 0, 0.02, 0.24, 3.5, ORANGE, 0.0)
		if s < 0.0:
			b.box(0, 0.72, s * 1.775, hw * 2.0, 0.24, 0.02, ORANGE, 0.0)
		else:
			for t in [-1.0, 1.0]:
				b.box(t * 1.48, 0.72, 1.775, 1.76, 0.24, 0.02, ORANGE, 0.0)
	for i in 5:                        # seams over the frames
		var x := lerpf(-hw, hw, i / 4.0)
		var pts: Array = []
		for q: Vector2 in sec.slice(1, 6):
			pts.append(Vector3(x, q.y + 0.012, q.x))
		b.pipe(pts, 0.016, cv.darkened(0.08), 5)
	rubber(b)
	b.box(0, 0.0, 1.5, 1.2, 1.28, 0.02, Color(0.06, 0.06, 0.065), 0.0)
	cloth(b, 0.4)
	b.tube(Vector3(-0.62, 1.22, 1.84), Vector3(0.62, 1.2, 1.84), 0.085, 0.085, cv.darkened(0.04), 11)
	for s in [-1.0, 1.0]:
		b.box(s * 0.32, 1.1, 1.84, 0.035, 0.24, 0.19, ORANGE.darkened(0.2), 0.0)
		b.quad(Vector3(s * 0.6, 0, 1.77), Vector3(s * 0.34, 0, 1.94), Vector3(s * 0.5, 1.14, 1.82), Vector3(s * 0.6, 1.18, 1.78), cv.darkened(0.14))
	glass(b)
	for s in [-1.0, 1.0]:
		b.box(s * 1.66, 0.3, 1.78, 0.62, 0.36, 0.012, GLASS, 0.0)
	b.box(hw + 0.014, 0.3, 0.6, 0.012, 0.36, 0.62, GLASS, 0.0)
	cloth(b)
	for s in [-1.0, 1.0]:
		b.box(s * 1.66, 0.3, 1.79, 0.03, 0.36, 0.01, cv, 0.0)
		b.box(s * 1.66, 0.47, 1.79, 0.62, 0.03, 0.01, cv, 0.0)
		for x: float in [-hw, 0.0, hw]:
			if x == 0.0 and s > 0.0:
				continue
			b.tube(Vector3(x, 1.28, s * 1.8), Vector3(x * 1.06, 0.03, s * 2.3), 0.009, 0.009, P.ROPE, 4)
	wood(b)
	for s in [-1.0, 1.0]:
		for x: float in [-hw, 0.0, hw]:
			if x == 0.0 and s > 0.0:
				continue
			b.obox(Vector3(x * 1.06, 0.06, s * 2.3), Vector3(0.035, 0.18, 0.035), Vector3(0.3 * s, 0, 0), P.WOOD_D)
	clean(b)
	b.obox(Vector3(-0.98, 1.0, 1.79), Vector3(0.36, 0.36, 0.012), Vector3.ZERO, P.WHITE, 0.0)
	for q in [[0.26, 0.085], [0.085, 0.26]]:
		b.obox(Vector3(-0.98, 1.0, 1.799), Vector3(q[0], q[1], 0.006), Vector3.ZERO, Color(0.6, 0.16, 0.12), 0.0)
	b.m(-1)


static func _watchtower(b: MB) -> void:
	paint(b)
	for s in [-1.0, 1.0]:
		for t in [-1.0, 1.0]:
			b.rod(Vector3(s * 1.3, 0, t * 1.3), Vector3(s * 1.0, 3.4, t * 1.0), 0.14, P.STEEL_D)
			stone(b)
			b.tbox(s * 1.3, 0, t * 1.3, 0.4, 0.14, 0.4, 0.3, 0.3, STONE)
			paint(b)
		for t in [-1.0, 1.0]:
			b.rod(Vector3(-1.22 * t, 0.4, s * 1.24), Vector3(1.05 * t, 3.0, s * 1.04), 0.06, P.STEEL_D)
			b.rod(Vector3(s * 1.24, 0.4, 1.22 * t), Vector3(s * 1.04, 3.0, -1.05 * t), 0.06, P.STEEL_D)
	b.m(MB.PLANKS)
	b.box(0, 3.4, 0, 2.5, 0.12, 2.5, Color(0.5, 0.46, 0.42))
	paint(b)
	for s in [-1.0, 1.0]:
		b.box(s * 1.16, 3.52, 0, 0.06, 0.8, 2.38, P.OLIVE)
		b.box(0, 3.52, s * 1.16, 2.38, 0.8, 0.06, P.OLIVE)
		for k in 4:
			b.box(s * 1.2, 3.54, -0.9 + k * 0.6, 0.03, 0.76, 0.06, P.OLIVE.darkened(0.25), 0.0)
			b.box(-0.9 + k * 0.6, 3.54, s * 1.2, 0.06, 0.76, 0.03, P.OLIVE.darkened(0.25), 0.0)
		for t in [-1.0, 1.0]:
			b.box(s * 1.14, 4.3, t * 1.14, 0.09, 0.9, 0.09, P.STEEL_D)
	cloth(b, 0.4)
	for k in 4:
		P.bag(b, Vector3(-0.78 + k * 0.52, 4.4, 1.17), 0.04 * (k % 2), 0.54, 0.3, 0.18, Color(0.54, 0.48, 0.35).darkened(0.05 * (k % 2)))
	b.m(MB.CORR, 0.45)
	b.tbox(0, 5.2, 0, 3.0, 0.5, 3.0, 0.3, 0.3, Color(0.42, 0.44, 0.42))
	paint(b)
	b.box(1.3, 4.36, 1.3, 0.36, 0.36, 0.34, P.STEEL_D, 0.03)
	clean(b)
	b.box(1.34, 4.4, 1.478, 0.28, 0.28, 0.015, glow(Color(0.95, 0.98, 1.0)), 0.0)
	paint(b)
	for k in 10:
		b.rod(Vector3(0.2, 0.3 + k * 0.33, 1.4 - k * 0.019), Vector3(0.6, 0.3 + k * 0.33, 1.4 - k * 0.019), 0.035, P.STEEL)
	for x: float in [0.18, 0.62]:
		b.rod(Vector3(x, 0, 1.42), Vector3(x, 3.6, 1.2), 0.05, P.STEEL)
	b.m(-1)


static func _tower(b: MB) -> void:
	var wh := Color(0.78, 0.8, 0.8)
	var rd := Color(0.56, 0.2, 0.15)
	stone(b)
	for s in [-1.0, 1.0]:
		for t in [-1.0, 1.0]:
			b.tbox(s * 2.4, 0, t * 2.4, 1.2, 0.22, 1.2, 1.1, 1.1, STONE.darkened(0.05), 0, 0, 0.03)
			b.tbox(s * 2.4, 0.22, t * 2.4, 0.86, 0.34, 0.86, 0.66, 0.66, STONE, 0, 0, 0.03)
	paint(b)
	var lv := [0.4, 3.2, 6.0, 8.8, 11.6, 14.2, 16.6]
	var hw := func(y: float) -> float: return lerpf(2.4, 0.62, clampf((y - 0.4) / 16.2, 0.0, 1.0))
	for k in lv.size() - 1:
		var y0: float = lv[k]
		var y1: float = lv[k + 1]
		var a: float = hw.call(y0)
		var e: float = hw.call(y1)
		var col: Color = wh if k % 2 == 0 else rd
		var th := 0.2 - k * 0.016
		var c0 := [Vector3(-a, y0, -a), Vector3(a, y0, -a), Vector3(a, y0, a), Vector3(-a, y0, a)]
		var c1 := [Vector3(-e, y1, -e), Vector3(e, y1, -e), Vector3(e, y1, e), Vector3(-e, y1, e)]
		for i in 4:
			var j := (i + 1) % 4
			b.tube(c0[i], c1[i], th * 0.55, th * 0.52, col, 9)
			b.rod(c1[i], c1[j], th * 0.6, col)
			b.rod(c0[i], c1[j], th * 0.42, col)
			b.rod(c0[j], c1[i], th * 0.42, col)
			b.box(c1[i].x, y1 - 0.12, c1[i].z, th * 1.5, 0.24, th * 1.5, col.darkened(0.1), 0.02)         # flanges
			var m0: Vector3 = ((c0[i] as Vector3) + c0[j] + c1[i] + c1[j]) * 0.25
			b.ball(m0.x, m0.y, m0.z, th * 0.5, col.darkened(0.1))
	for y: float in [8.8, 16.6]:
		var a: float = hw.call(y) + 0.5
		b.box(0, y, 0, a * 2.0, 0.08, a * 2.0, P.STEEL_D)
		for s in [-1.0, 1.0]:
			for h: float in [0.45, 0.85]:
				b.box(s * a, y + h, 0, 0.04, 0.04, a * 2.0, wh, 0.0)
				b.box(0, y + h, s * a, a * 2.0, 0.04, 0.04, wh, 0.0)
			for t in [-1.0, 0.0, 1.0]:
				b.box(s * a, y, t * a, 0.05, 0.88, 0.05, wh, 0.0)
				b.box(t * a, y, s * a, 0.05, 0.88, 0.05, wh, 0.0)
	# dishes
	for q in [[Vector3(1.9, 10.4, 0.9), Vector3(1, 0, 0.4)], [Vector3(-0.6, 9.9, 1.9), Vector3(-0.3, 0, 1)], [Vector3(0.9, 12.8, 1.5), Vector3(0.6, 0, 1)], [Vector3(1.0, 17.8, 0.5), Vector3(1, 0, 0.6)]]:
		var d: Vector3 = (q[1] as Vector3).normalized()
		var bs := Basis(Vector3.UP.cross(d).normalized(), d, Vector3.UP.cross(d).normalized().cross(d))
		b.lathe(q[0], [Vector2(0.12, -0.1), Vector2(0.4, -0.02), Vector2(0.62, 0.14), Vector2(0.74, 0.32), Vector2(0.74, 0.42), Vector2(0.7, 0.42), Vector2(0.5, 0.2), Vector2(0.0, 0.1)], wh, 22, bs)
		b.rod(q[0], (q[0] as Vector3) - d * 0.8, 0.09, P.STEEL_D)
		b.tube((q[0] as Vector3) + d * 0.1, (q[0] as Vector3) + d * 0.5, 0.02, 0.05, P.STEEL_D, 7)
	b.cyl(0, 16.6, 0, 0.3, 0.22, 4.4, wh, 12)
	b.cyl(0, 21.0, 0, 0.2, 0.14, 3.0, rd, 12)
	b.cyl(0, 24.0, 0, 0.1, 0.05, 2.6, wh, 10)
	clean(b)
	for y: float in [8.95, 16.75]:
		for s in [-1.0, 1.0]:
			b.box(s * (hw.call(y) + 0.5), y + 0.85, s * (hw.call(y) + 0.5), 0.24, 0.24, 0.24, blink(Color(1.0, 0.24, 0.18)))
	b.box(0, 26.6, 0, 0.26, 0.3, 0.26, blink(Color(1.0, 0.24, 0.18)))
	# cables and ladder down the south side
	rubber(b)
	for k in 3:
		b.tube(Vector3(0.16 + k * 0.07, 0.3, 2.46), Vector3(0.1 + k * 0.05, 16.6, 0.7), 0.03, 0.03, P.BLACK, 6)
	paint(b)
	for x: float in [-0.52, -0.12]:
		b.rod(Vector3(x, 0.3, float(hw.call(0.4)) + 0.06), Vector3(x, 16.6, float(hw.call(16.6)) + 0.06), 0.04, P.STEEL)
	for k in 40:
		var y := 0.6 + k * 0.4
		var z: float = hw.call(y) + 0.06
		b.rod(Vector3(-0.52, y, z), Vector3(-0.12, y, z), 0.028, P.STEEL)
	# equipment hut between the legs
	b.box(-0.4, 0, -0.4, 2.2, 0.12, 1.8, P.STEEL_D)
	b.box(-0.4, 0.12, -0.4, 2.16, 1.78, 1.76, Color(0.56, 0.6, 0.6), 0.02)
	for k in 6:
		b.box(-1.3 + k * 0.36, 0.16, 0.485, 0.03, 1.7, 0.02, Color(0.44, 0.48, 0.48), 0.0)
		b.box(0.685, 0.16, -1.2 + k * 0.32, 0.02, 1.7, 0.03, Color(0.44, 0.48, 0.48), 0.0)
	b.box(-0.4, 1.9, -0.4, 2.4, 0.09, 2.0, P.STEEL_D)
	b.box(-0.4, 1.99, -0.4, 0.7, 0.3, 0.6, P.STEEL, 0.02)
	b.box(-0.6, 0.14, 0.5, 0.74, 1.6, 0.03, P.STEEL_D.lightened(0.1), 0.015)
	chrome(b)
	b.box(-0.34, 0.9, 0.53, 0.04, 0.14, 0.03, P.STEEL)
	clean(b)
	b.box(-0.6, 1.24, 0.52, 0.22, 0.22, 0.01, P.YELLOW, 0.0)
	b.m(-1)


# ------------------------------------------------------------------ power
static func _transformer(b: MB) -> void:
	stone(b)
	b.box(0, 0, 0, 2.8, 0.2, 1.8, STONE, 0.03)
	var c := Color(0.4, 0.47, 0.46)
	paint(b, 0.45)
	b.box(0, 0.22, 0, 1.8, 1.28, 1.06, c, 0.03)
	for k in 9:
		for s in [-1.0, 1.0]:
			b.box(-0.76 + k * 0.19, 0.36, s * 0.67, 0.05, 1.0, 0.28, c.darkened(0.1), 0.015)
	for s in [-1.0, 1.0]:
		for y: float in [0.42, 1.28]:
			b.tube(Vector3(-0.82, y, s * 0.66), Vector3(0.82, y, s * 0.66), 0.045, 0.045, c.darkened(0.05), 9)
	b.box(0, 1.5, 0, 1.94, 0.09, 1.2, c.lightened(0.05), 0.02)
	b.m(MB.CARD, 0.85)
	for k in 3:
		var x := -0.6 + k * 0.6
		b.lathe(Vector3(x, 1.59, -0.1), [Vector2(0.09, 0), Vector2(0.08, 0.06), Vector2(0.15, 0.1), Vector2(0.07, 0.16), Vector2(0.15, 0.23), Vector2(0.065, 0.29), Vector2(0.135, 0.36), Vector2(0.055, 0.42), Vector2(0.05, 0.56), Vector2(0.0, 0.6)], Color(0.44, 0.22, 0.15), 14)
		rubber(b)
		b.pipe([Vector3(x, 2.16, -0.1), Vector3(x, 2.5, -0.24), Vector3(x, 2.9, -0.7)], 0.016, P.BLACK, 5)
		b.m(MB.CARD, 0.85)
	paint(b, 0.45)
	b.tube(Vector3(-0.74, 1.84, 0.36), Vector3(0.74, 1.84, 0.36), 0.17, 0.17, c.lightened(0.04), 14)
	for x: float in [-0.5, 0.5]:
		b.box(x, 1.56, 0.36, 0.06, 0.2, 0.2, c.darkened(0.2))
	b.box(1.02, 0.5, 0.2, 0.22, 0.74, 0.5, Color(0.5, 0.55, 0.5), 0.02)
	clean(b)
	b.box(1.136, 0.8, 0.2, 0.01, 0.24, 0.24, P.YELLOW, 0.0)
	for q in [[0.95, 0.87, 0.23], [1.0, 0.8, 0.17]]:
		b.rod(Vector3(1.145, q[0], 0.2), Vector3(1.145, q[1] + 0.02, q[2]), 0.02, P.BLACK)
	b.m(-1)


static func _breaker(b: MB) -> void:
	stone(b)
	b.box(0, 0, -0.14, 0.9, 0.18, 0.64, STONE, 0.025)
	var c := Color(0.4, 0.48, 0.44)
	paint(b, 0.45)
	b.box(0, 0.18, -0.14, 0.82, 1.5, 0.5, c, 0.02)
	b.tbox(0, 1.68, -0.14, 0.94, 0.1, 0.64, 0.86, 0.5, c.darkened(0.18), 0, 0, 0.02)
	b.box(-0.1, 0.32, 0.115, 0.5, 1.24, 0.02, c.lightened(0.07), 0.012)
	for k in 4:
		b.box(-0.1, 0.42 + k * 0.05, 0.13, 0.34, 0.02, 0.01, c.darkened(0.5), 0.0)
	clean(b)
	b.box(-0.1, 1.2, 0.13, 0.24, 0.24, 0.01, P.YELLOW, 0.0)
	b.rod(Vector3(-0.06, 1.4, 0.14), Vector3(-0.14, 1.32, 0.14), 0.03, P.BLACK)
	b.rod(Vector3(-0.14, 1.32, 0.14), Vector3(-0.06, 1.3, 0.14), 0.025, P.BLACK)
	b.rod(Vector3(-0.06, 1.3, 0.14), Vector3(-0.13, 1.23, 0.14), 0.02, P.BLACK)
	rubber(b)
	b.box(0.3, 0.66, 0.12, 0.15, 0.56, 0.03, P.BLACK)
	paint(b)
	b.rod(Vector3(0.3, 0.92, 0.14), Vector3(0.3, 1.14, 0.22), 0.05, P.RED)
	rubber(b)
	for x: float in [-0.24, -0.1]:
		b.pipe([Vector3(x, 0.3, -0.38), Vector3(x, 0.24, -0.48), Vector3(x - 0.02, 0.02, -0.52)], 0.03, P.BLACK, 7)
	b.m(-1)


static func _genset(b: MB) -> void:
	paint(b, 0.5)
	b.box(0, 0, 0, 2.8, 0.14, 1.46, P.STEEL_D, 0.02)
	b.box(-0.1, 0.14, 0, 2.4, 1.24, 1.28, GREEN, 0.04)
	b.box(-0.1, 1.38, 0, 2.48, 0.08, 1.36, GREEN.darkened(0.22), 0.03)
	for s in [-1.0, 1.0]:
		b.box(-0.45, 0.3, s * 0.645, 1.1, 0.9, 0.02, GREEN.lightened(0.05), 0.012)
		rubber(b)
		for k in 9:
			b.box(-0.45, 0.42 + k * 0.075, s * 0.658, 0.86, 0.035, 0.012, GAP, 0.0)
		paint(b, 0.5)
		b.box(-1.18, 0.3, s * 0.64, 0.02, 1.0, 0.02, GREEN.darkened(0.5), 0.0)
	b.box(0.7, 0.56, 0.65, 0.5, 0.56, 0.03, Color(0.22, 0.24, 0.24), 0.012)
	clean(b)
	b.box(0.62, 0.86, 0.668, 0.18, 0.12, 0.01, glow(Color(0.5, 1.0, 0.6)), 0.0)
	b.box(0.84, 0.88, 0.668, 0.06, 0.06, 0.01, blink(Color(1.0, 0.4, 0.2)), 0.0)
	for k in 4:
		b.box(0.54 + k * 0.1, 0.68, 0.668, 0.05, 0.05, 0.015, [P.RED, P.YELLOW, P.WHITE, P.WHITE][k], 0.0)
	rust(b)
	b.tube(Vector3(-0.9, 1.45, -0.3), Vector3(-0.9, 2.0, -0.3), 0.075, 0.075, Color(0.46, 0.42, 0.4), 11, P.BLACK)
	b.tube(Vector3(-0.9, 1.6, -0.3), Vector3(-0.9, 1.86, -0.3), 0.12, 0.12, Color(0.42, 0.38, 0.36), 12)
	paint(b)
	b.tube(Vector3(1.1, 0.74, 0), Vector3(1.24, 0.74, 0), 0.52, 0.52, P.STEEL_D, 20, GAP)
	for k in 6:
		var a := PI * k / 6.0
		b.rod(Vector3(1.25, 0.74 + sin(a) * 0.5, cos(a) * 0.5), Vector3(1.25, 0.74 - sin(a) * 0.5, -cos(a) * 0.5), 0.02, P.STEEL)
	rubber(b)
	b.pipe([Vector3(0.9, 0.4, 0.66), Vector3(1.0, 0.1, 0.8), Vector3(1.2, 0.04, 0.84), Vector3(1.38, 0.04, 0.7)], 0.026, P.BLACK, 7)
	b.m(-1)
