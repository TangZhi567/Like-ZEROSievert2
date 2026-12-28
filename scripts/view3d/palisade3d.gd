class_name Palisade3D
extends RefCounted
## The fence round the camp: trunks rammed into the ground one by one, each of them grown, cut and rotted in its own way,
## mended for years with whatever was at hand. One mesh per ten metres of a side, so that lights and the camera can skip
## what is far. Everything stays inside the wall cells (one metre), the way through the gate is left open.
## Local frame of a side: x along it, +z outward, -z into the camp. The camera sees the outside of the south and east
## side and the inside of the other two.

const PIECE := 10.0
const BARK := Color(0.47, 0.40, 0.335)
const BARE := Color(0.50, 0.455, 0.39)         # peeled and gone silver
const NEW := Color(0.60, 0.47, 0.31)           # a trunk put in last year
const PALE := Color(0.60, 0.52, 0.41)          # cut wood
const SEG := 8


static func build(parent: Node3D, map: MapData, mat: Material) -> void:
	var lines := {}          # [axis, line] -> cells along it
	for c: Vector2i in map.palisade:
		if map.palisade.has(c + Vector2i(1, 0)) or map.palisade.has(c - Vector2i(1, 0)):
			lines.get_or_add([0, c.y], []).append(c.x)
		if map.palisade.has(c + Vector2i(0, 1)) or map.palisade.has(c - Vector2i(0, 1)):
			lines.get_or_add([1, c.x], []).append(c.y)
	for key: Array in lines:
		var l: Array = lines[key]
		l.sort()
		var runs: Array = []
		for q: int in l:
			if runs.is_empty() or runs[-1][1] != q:
				runs.append([q, q + 1])
			else:
				runs[-1][1] = q + 1
		for i in runs.size():
			var gates := [i > 0 and runs[i][0] - runs[i - 1][1] <= 6, i < runs.size() - 1 and runs[i + 1][0] - runs[i][1] <= 6]
			_side(parent, map, mat, key, runs[i][0], runs[i][1], gates)


## One straight stretch from a to e (cells). gates: there is a way through at its lower / upper end.
static func _side(parent: Node3D, map: MapData, mat: Material, key: Array, a: int, e: int, gates: Array) -> void:
	var flat: bool = key[0] == 0
	var line: float = key[1] + 0.5
	var far: bool = key[1] * 2 < (map.ch if flat else map.cw)       # north or west: seen from inside
	var yaw := (PI if far else 0.0) if flat else (-PI * 0.5 if far else PI * 0.5)
	var ln := float(e - a)
	var o := Vector3(e if far else a, 0, line) if flat else Vector3(line, 0, a if far else e)
	var backward := far if flat else not far          # local x runs against the cells
	var n := maxi(1, int(roundf(ln / PIECE)))
	for i in n:
		var b := MB.new()
		b.old(1.0, hash([key, a, i]))
		b.xf = Transform3D(Basis(Vector3.UP, yaw), o)
		b.bevel = 0.0
		var x0 := ln * i / n
		var x1 := ln * (i + 1) / n
		stretch(b, x0, x1, not far)
		var lo: bool = gates[1 if backward else 0] and i == 0
		var hi: bool = gates[0 if backward else 1] and i == n - 1
		if lo:
			_wing(b, x0, 1.0, not far)
		if hi:
			_wing(b, x1, -1.0, not far)
		for q in [[x0, i == 0 and not lo], [x1, i == n - 1 and not hi]]:
			if q[1]:         # the post in the corner
				trunk(b, q[0] + (0.5 if q[0] == x0 else -0.5), 0.0, 0.17, b.rnd(2.85, 3.1), Vector2(b.rnd(-0.02, 0.02), b.rnd(-0.02, 0.02)), 1, 0)
		Mats.tag(Mats.put(parent, b.commit(), mat), "walls", "open")


## Trunks from x0 to x1 with everything that holds them up. front: the outside is what the camera sees.
static func stretch(b: MB, x0: float, x1: float, front: bool) -> void:
	var s := 1.0 if front else -1.0
	# where it once gave way: middle, half width, how it was mended
	var holes: Array = []
	var q := x0 + b.rnd(1.2, 3.4)
	while q < x1 - 0.9:
		holes.append([q, b.rnd(0.34, 0.62), b._rng.randi() % 5])
		q += b.rnd(3.0, 5.4)
	var x := x0 + 0.06
	var bow := b.rnd(0.0, TAU)
	var last_h := 2.5
	while x < x1 - 0.04:
		var r := b.rnd(0.076, 0.128)
		if b.odds(0.07):
			r = b.rnd(0.14, 0.165)
		var z := sin(x * 0.75 + bow) * 0.06 + b.rnd(-0.035, 0.035)
		# neighbours were cut from the same pile: the height wanders, with single ones far off
		last_h = clampf(last_h + b.rnd(-0.22, 0.22), 2.2, 2.75)
		var h := last_h + b.rnd(-0.12, 0.12)
		if b.odds(0.1):
			h += b.rnd(-0.5, 0.32)
		var lean := Vector2(b.rnd(-0.022, 0.022), b.rnd(-0.03, 0.03))
		if b.odds(0.12):
			lean.x *= 3.0
		var skin := 0
		var t := b.rnd(0.0, 1.0)
		if t > 0.52:
			skin = 1 if t < 0.80 else (2 if t < 0.93 else 3)
		var top := 0 if b.odds(0.66) else 1
		var gone := false
		for k: Array in holes:
			var d: float = absf(x - k[0]) / k[1]
			if d < 1.0:
				gone = b.odds(0.35)
				top = 2
				h = b.rnd(0.45, 1.25) + d * 0.5
				lean *= 1.6
		if top != 2 and b.odds(0.05):
			top = 2
			h *= b.rnd(0.72, 0.95)
		if not gone:
			trunk(b, x + r, z, r, h, lean, skin, top)
		x += r * 2.0 * b.rnd(0.9, 1.04)
	for k: Array in holes:
		_mend(b, k[0], k[1], k[2], s)
	if not front:
		_rails(b, x0, x1)
	if b.odds(0.7):
		_barbed(b, x0, x1)


## One trunk. skin: 0 bark, 1 peeled and silver, 2 bark below and bare above, 3 new; top: 0 pointed, 1 sawn off, 2 broken.
static func trunk(b: MB, x: float, z: float, r: float, h: float, lean: Vector2, skin: int, top: int) -> void:
	var rings: Array = []
	var ph := b.rnd(0.0, TAU)
	var oval := b.rnd(0.03, 0.12)
	var bent := Vector2(b.rnd(-0.035, 0.035), b.rnd(-0.03, 0.03))
	var mid := h * b.rnd(0.4, 0.62)
	var rows := [[-0.04, r * 1.07, 0.0], [mid, r * b.rnd(0.94, 1.03), 1.0], [h, r * b.rnd(0.8, 0.92), 0.0]]
	if h < 1.3:
		rows = [[-0.04, r * 1.05, 0.0], [h, r * 0.95, 0.0]]
	for q in rows:
		var ring: Array = []
		for k in SEG:
			var a := TAU * k / SEG
			var rr: float = q[1] * (1.0 + oval * sin(a * 2.0 + ph) + oval * 0.6 * sin(a * 3.0 + ph * 2.0))
			ring.append(Vector3(x + lean.x * q[0] + bent.x * q[2] + cos(a) * rr, q[0], z + lean.y * q[0] + bent.y * q[2] - sin(a) * rr))
		rings.append(ring)
	var last: Array = rings[-1]
	var c := Vector3(x + lean.x * h, h, z + lean.y * h)
	if top == 2:             # torn: one side stands up in splinters
		var side := b.rnd(0.0, TAU)
		for k in SEG:
			var a := TAU * k / SEG
			last[k] += Vector3(0, b.rnd(-0.05, 0.05) + (0.16 * maxf(0.0, cos(a - side)) if k % 2 else 0.0) * b.rnd(0.6, 1.5), 0)
	elif top == 1:           # sawn at an angle
		var tilt := Vector2(b.rnd(-0.35, 0.35), b.rnd(-0.35, 0.35))
		for k in SEG:
			var d: Vector3 = last[k] - c
			last[k] += Vector3(0, d.x * tilt.x + d.z * tilt.y, 0)
	var tone := b.tone(BARK if skin == 0 or skin == 2 else (BARE if skin == 1 else NEW), 0.8)
	if skin == 2 and rings.size() > 2:
		b.m(MB.BARK)
		b.loft([rings[0], rings[1]], tone, false)
		b.m(MB.WOOD)
		b.loft([rings[1], rings[2]], b.tone(BARE, 0.7), false)
	else:
		b.m(MB.BARK if skin == 0 or skin == 2 else MB.WOOD)
		b.loft(rings, tone, false)
	b.m(MB.WOOD)
	if top == 0:             # hewn with an axe: never in the middle
		var off := r * 0.45
		b.fan(last, c + Vector3(b.rnd(-off, off), r * b.rnd(1.7, 3.2), b.rnd(-off, off)), b.tone(PALE.lerp(BARE, b.rnd(0.2, 1.0)), 0.7))
	elif top == 1:
		b.fan(last, c + Vector3(0, 0.004, 0), b.tone(PALE, 0.6).darkened(0.1))
	else:
		b.fan(last, c - Vector3(0, b.rnd(0.02, 0.12), 0), b.tone(NEW, 0.5))


## The poles on the inner side, lashed to the trunks, with props against the ground.
static func _rails(b: MB, x0: float, x1: float) -> void:
	for y0: float in [0.78, 1.76]:
		var x := x0 + b.rnd(-0.1, 0.1)
		while x < x1 - 0.3:
			var l := b.rnd(2.2, 4.4)
			var e := minf(x + l, x1 + 0.1)
			var y := y0 + b.rnd(-0.08, 0.08)
			var y2 := y0 + b.rnd(-0.12, 0.12)
			var down := b.odds(0.13)
			b.m(MB.WOOD)
			var p := Vector3(x - 0.12, y, -0.2)
			var q := Vector3(e + 0.12, 0.08 if down else y2, -0.42 if down else -0.21)
			b.tube(p, q, b.rnd(0.048, 0.064), b.rnd(0.038, 0.052), b.tone(BARE if b.odds(0.6) else BARK), 6, Color(0, 0, 0, 0), false)
			b.m(MB.FABRIC)
			for t: float in [0.08, 0.5, 0.92]:
				if down and t > 0.2:
					break
				if b.odds(0.75):
					var at := p.lerp(q, clampf(t + b.rnd(-0.05, 0.05), 0.0, 1.0))
					b.lash(at, Vector3.RIGHT, Vector3.UP, 0.075, Props3D.ROPE.darkened(0.25))
			x = e
	b.m(MB.WOOD)
	var x := x0 + b.rnd(1.0, 2.6)
	while x < x1 - 0.6:
		b.tube(Vector3(x + b.rnd(-0.3, 0.3), 0.0, -0.46), Vector3(x, b.rnd(1.5, 1.95), -0.16), 0.06, 0.05, b.tone(BARE), 6, b.tone(PALE, 0.5), false)
		x += b.rnd(3.2, 5.5)


## A hole in the row, closed with what there was. s: the side the camera sees.
static func _mend(b: MB, x: float, hw: float, how: int, s: float) -> void:
	var z := s * 0.15
	var out := Vector3(0, 0, s)
	if how <= 1 or how == 4:          # boards nailed across
		b.m(MB.WOOD)
		var y := b.rnd(0.28, 0.5)
		var lim := b.rnd(1.75, 2.2)
		while y < lim:
			var l := hw + b.rnd(0.16, 0.5)
			var r := hw + b.rnd(0.16, 0.5)
			var t := b.rnd(-0.07, 0.07) if b.odds(0.75) else b.rnd(-0.2, 0.2)
			var w := b.rnd(0.12, 0.22)
			b.plank(Vector3(x - l, y - t * l, z + s * b.rnd(0.0, 0.05)), Vector3(x + r, y + t * r, z + s * b.rnd(0.0, 0.05)), Vector3.UP, w, 0.028,
				Props3D.WOOD if b.odds(0.7) else Props3D.WOOD_L, 0.1 if b.odds(0.16) else 0.0, 0.12 if b.odds(0.22) else 0.0, 0.015)
			y += w + (b.rnd(0.02, 0.09) if b.odds(0.7) else b.rnd(0.16, 0.3))
		if b.odds(0.6):
			b.plank(Vector3(x + b.rnd(-0.2, 0.2), 0.05, z + s * 0.07), Vector3(x + b.rnd(-0.25, 0.25), b.rnd(1.9, 2.3), z + s * 0.07), Vector3.RIGHT, 0.14, 0.03, Props3D.WOOD_D)
	elif how == 2:                    # a sheet of iron off some roof
		b.m(MB.CORR, 0.45)
		var t := b.rnd(-0.07, 0.07)
		var w := hw + b.rnd(0.14, 0.26)
		var h := b.rnd(1.55, 2.0)
		var y0 := b.rnd(0.0, 0.12)
		var cols := [Color(0.5, 0.53, 0.54), Color(0.36, 0.45, 0.42), Color(0.5, 0.36, 0.28)]
		var c: Color = cols[b._rng.randi() % 3]
		var p0 := Vector3(x - w * s, y0, z)
		b.sheet(p0, Vector3(x + w * s, y0 + t, z), Vector3(x + (w - t) * s, y0 + h + t, z + s * 0.02), Vector3(x - (w + t) * s, y0 + h, z + s * 0.03), c, 0.018, 0.16)
		b.m(MB.WOOD)
		if b.odds(0.7):
			b.plank(Vector3(x - w - 0.15, y0 + h * 0.68, z + s * 0.05), Vector3(x + w + 0.2, y0 + h * b.rnd(0.6, 0.76), z + s * 0.05), Vector3.UP, 0.13, 0.03, Props3D.WOOD)
	else:                             # wire netting between two stakes, and a pallet
		b.m(MB.WOOD)
		for e in [-1.0, 1.0]:
			b.tube(Vector3(x + e * (hw + 0.1), 0, z), Vector3(x + e * (hw + 0.1) + b.rnd(-0.07, 0.07), b.rnd(1.9, 2.3), z), 0.045, 0.036, BARE, 6, PALE, false)
		b.m(MB.PAINT, 0.4)
		b.sheet(Vector3(x - (hw + 0.1) * s, 0.12, z), Vector3(x + (hw + 0.1) * s, 0.06, z), Vector3(x + (hw + 0.08) * s, 1.85, z), Vector3(x - (hw + 0.08) * s, 1.72, z), Color(0.42, 0.36, 0.31, 0.88), 0.03, 0.0, 3, 2)
		b.m(MB.WOOD)
		var y := 0.12
		for i in 5:
			var w := b.rnd(0.09, 0.13)
			if b.odds(0.86):
				b.plank(Vector3(x - hw - 0.05, y + 0.02 * i, z + s * (0.16 - y * 0.1)), Vector3(x + hw + 0.12, y - 0.015 * i, z + s * (0.16 - y * 0.1)), Vector3.UP, w, 0.022, Props3D.WOOD, 0.0, 0.1 if i == 3 else 0.0)
			y += w + 0.07
		for e: float in [-0.8, 0.1, 0.85]:
			b.plank(Vector3(x + e * hw, 0.0, z + s * 0.12), Vector3(x + e * hw, y, z + s * 0.04), out, 0.09, 0.05, Props3D.WOOD_D)


## Barbed wire on crooked arms that lean outward, torn here and there.
static func _barbed(b: MB, x0: float, x1: float) -> void:
	var arms: Array = []
	var x := x0 + b.rnd(0.2, 0.8)
	while x < x1 - 0.1:
		var foot := Vector3(x, b.rnd(2.1, 2.3), 0.12)
		var tip := Vector3(x + b.rnd(-0.1, 0.1), b.rnd(2.86, 3.06), b.rnd(0.28, 0.42))
		b.m(MB.WOOD)
		b.rod(foot, tip, 0.05, BARE)
		arms.append([foot, tip])
		x += b.rnd(2.0, 3.1)
	b.m(MB.RUST, 0.45)
	for i in arms.size() - 1:
		for t: float in [0.42, 0.72, 0.97]:
			var p: Vector3 = (arms[i][0] as Vector3).lerp(arms[i][1], t)
			var q: Vector3 = (arms[i + 1][0] as Vector3).lerp(arms[i + 1][1], t)
			if b.odds(0.14):        # torn: hangs down to the trunks
				q = p.lerp(q, b.rnd(0.35, 0.6)) - Vector3(0, b.rnd(0.5, 1.1), -0.1)
			wire(b, p, q, b.rnd(0.03, 0.12), 0.013, Color(0.30, 0.25, 0.22), 4)


## Three-sided wire that sags.
static func wire(b: MB, p: Vector3, q: Vector3, sag: float, r: float, col: Color, steps := 5) -> void:
	var keep := b.age
	b.age = 0.0
	var pts: Array = []
	for i in steps + 1:
		var t := float(i) / steps
		pts.append(p.lerp(q, t) - Vector3(0, sin(t * PI) * sag, 0))
	b.pipe(pts, r, col, 3)
	b.age = keep


## A wing of the gate, swung right back against the outside of the row. x: the end of the row, d: the way the row goes
## from there. It has sunk at its free end; a board is missing.
static func _wing(b: MB, x: float, d: float, front: bool) -> void:
	var w := 1.95
	var h := 2.05
	var sink := b.rnd(0.05, 0.11)
	var keep := b.xf
	# a thick post to hang it on
	trunk(b, x + d * 0.2, 0.05, 0.15, b.rnd(2.9, 3.05), Vector2(-d * 0.015, 0.01), 1, 1)
	b.xf = keep * Transform3D(Basis(Vector3(0, 0, 1), -d * sink / w) * Basis(Vector3.UP, -d * 0.05), Vector3(x + d * 0.34, 0.16, 0.30))
	b.m(MB.WOOD)
	var c := Color(0.45, 0.35, 0.25)
	b.boards(Vector3(w if d > 0.0 else 0.0, 0.0, 0.03), Vector3(0, h, 0), Vector3(-w, 0, 0), 0.032, 0.19, c, {"miss": 0.12, "broken": 0.16, "loose": 0.1, "jut": 0.07, "gap": 0.02})
	var fz := 0.06
	for y: float in [0.3, h - 0.34]:
		b.plank(Vector3(0.0, y, fz), Vector3(d * (w - 0.02), y + b.rnd(-0.03, 0.03), fz), Vector3.UP, 0.15, 0.04, Props3D.WOOD_D, 0.0, 0.0, 0.0)
	b.plank(Vector3(d * 0.1, 0.36, fz + 0.005), Vector3(d * (w - 0.12), h - 0.4, fz + 0.005), Vector3.UP, 0.13, 0.035, Props3D.WOOD_D)
	b.m(MB.RUST, 0.4)
	for y: float in [0.3, h - 0.34]:
		b.box(d * 0.2, y - 0.035, fz + 0.025, 0.62, 0.07, 0.014, Color(0.4, 0.3, 0.25))
	b.xf = keep
