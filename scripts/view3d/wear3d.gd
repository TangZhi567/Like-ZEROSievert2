class_name Wear3D
extends RefCounted
## What years have done to the wooden and the tin houses (Walls3D kinds 2 and 3): boards that hang by one nail or are gone,
## holes closed with whatever was there, log ends standing out at the corners, posts at the doorways, torn ends where a
## wall has fallen, broken rafters on top, things leaning against it. Loose bricks for the houses of stone. Built into the
## meshes of the walls, so it costs no draw call and goes down with its wall.
## _side: only sides that look to the camera (+x, +z). Local frame of a side: x along it, y up, +z out of it, 0 on its face.

const P := preload("res://scripts/view3d/props3d.gd")
const LOGC := Color(0.44, 0.35, 0.27)
const TIN := [Color(0.37, 0.39, 0.39), Color(0.4, 0.28, 0.22), Color(0.29, 0.35, 0.32), Color(0.32, 0.35, 0.39), Color(0.42, 0.34, 0.24)]


static func build(w: Walls3D, cells: Array) -> void:
	var map := w.map
	for ax in 2:
		var d := Vector2i(1, 0) if ax == 0 else Vector2i(0, 1)
		var u := Vector2i(0, 1) if ax == 0 else Vector2i(1, 0)
		var lines := {}        # [line, kind, inside, goes down with] -> cells along it
		for c: Vector2i in cells:
			if map.wall_at(c) in [2, 3] and map.wall_at(c + d) < 0 and map.in_bounds(c + d):
				lines.get_or_add([c.x if ax == 0 else c.y, map.wall_at(c), w._in(c + d), w.alike[w._i(c)]], []).append(c.y if ax == 0 else c.x)
		for key: Array in lines:
			var l: Array = lines[key]
			l.sort()
			var a: int = l[0]
			for i in range(1, l.size() + 1):
				if i < l.size() and l[i] == l[i - 1] + 1:
					continue
				_side(w, ax, u, key, a, int(l[i - 1]) + 1)
				if i < l.size():
					a = l[i]
	for c: Vector2i in cells:
		if map.wall_at(c) == 2:
			_corner(w, c)
	for ax in 2:                # what lies on top, along whole runs of wall
		var u := Vector2i(1, 0) if ax == 0 else Vector2i(0, 1)
		for c: Vector2i in cells:
			var k := map.wall_at(c)
			if k < 0 or k > 3 or map.wall_at(c - u) == k:
				continue
			var n := 1
			while map.wall_at(c + u * n) == k:
				n += 1
			if n > 1:
				_crown(w, c, u, n, k)


static func _begin(w: Walls3D, c: Vector2i, sd: int) -> MB:
	var b := w._mb(c, w._house(c))
	b.old(1.0, sd)
	b.cell = w._i(c)
	return b


static func _end(b: MB) -> void:
	b.m(-1)
	b.home()
	b.cell = -1
	b.age = 0.0


static func _side(w: Walls3D, ax: int, u: Vector2i, key: Array, a: int, e: int) -> void:
	var map := w.map
	var cell := func(q: int) -> Vector2i: return Vector2i(key[0], q) if ax == 0 else Vector2i(q, key[0])
	var ins: bool = key[2]
	var x0 := a + (0.22 if map.wall_at(cell.call(a) - u) < 0 else 0.04)
	var x1 := e - (0.22 if map.wall_at(cell.call(e)) < 0 else 0.04)
	var xf := Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(key[0] + 0.8, 0, 0)) if ax == 0 else Transform3D(Basis.IDENTITY, Vector3(0, 0, key[0] + 0.8))
	var b := _begin(w, cell.call(a), hash([key[0], a, ax, map.cw]))
	b.xf = xf
	var m := -1.0 if ax == 0 else 1.0          # cells run against the local x on sides that look to +x
	var x := x0 + b.rnd(0.2, 1.1) * (1.6 if ins else 1.0)
	while x < x1 - 0.35:
		var c: Vector2i = cell.call(int(x))
		var hw := b.rnd(0.34, 0.62)
		var lo := maxf(x0, x - hw)
		var hi := minf(x1, x + hw)
		var win := map.windows.has(c) or map.windows.has(cell.call(int(lo))) or map.windows.has(cell.call(int(hi)))
		b.cell = w._i(c)
		var mid := (lo + hi) * 0.5 * m
		var half := (hi - lo) * 0.5
		if win:
			if key[1] == 2 and not ins and map.windows.has(c) and b.odds(0.8):
				_shutter(b, (int(x) + (0.0 if b.odds(0.5) else 1.0)) * m, b.odds(0.5))
		elif key[1] == 2:
			_wood(b, mid, half, ins)
		else:
			_tin(b, mid, half, ins)
		x += (hi - lo) * 0.5 + (b.rnd(0.7, 2.1) if not ins else b.rnd(1.6, 4.2))
	_end(b)


## One place on a wooden wall that has gone.
static func _wood(b: MB, x: float, hw: float, ins: bool) -> void:
	var q := b.rnd(0.0, 1.0)
	b.m(MB.WOOD)
	if ins:
		q *= 0.62
	if q < 0.34:                  # a board is gone, what is left of it hangs by one nail
		var y := b.rnd(0.5, 1.9)
		var h := b.rnd(0.13, 0.2)
		_hole(b, x - hw, x + hw, y, h)
		b.plank(Vector3(x - hw, y + h * 0.4, 0.035), Vector3(x + hw * b.rnd(0.2, 0.7), y - b.rnd(0.16, 0.42), 0.055), Vector3.UP, h, 0.028, LOGC, 0.0, b.rnd(0.06, 0.14))
	elif q < 0.5:                 # one nailed over a crack
		var t := b.rnd(-0.16, 0.16)
		var y := b.rnd(0.6, 1.9)
		b.plank(Vector3(x - hw * 1.1, y - t * hw, 0.02), Vector3(x + hw * 1.1, y + t * hw, 0.025), Vector3.UP, b.rnd(0.14, 0.22), 0.03, P.WOOD if b.odds(0.6) else P.WOOD_L, 0.0, 0.08 if b.odds(0.3) else 0.0)
	elif q < 0.78:                # boarded up
		var y := b.rnd(0.45, 1.15)
		var h := b.rnd(0.5, 0.85)
		_hole(b, x - hw * 0.8, x + hw * 0.8, y + 0.05, h - 0.1)
		var yy := y
		while yy < y + h:
			var bw := b.rnd(0.13, 0.22)
			var t := b.rnd(-0.06, 0.06)
			b.plank(Vector3(x - hw - b.rnd(0.02, 0.14), yy + bw * 0.5 - t, 0.02), Vector3(x + hw + b.rnd(0.02, 0.14), yy + bw * 0.5 + t, 0.024), Vector3.UP, bw, 0.028, P.WOOD if b.odds(0.7) else P.WOOD_L, 0.0, 0.1 if b.odds(0.2) else 0.0)
			yy += bw + b.rnd(0.015, 0.1)
		b.plank(Vector3(x + b.rnd(-0.2, 0.2), y - 0.12, 0.05), Vector3(x + b.rnd(-0.2, 0.2), y + h + 0.12, 0.05), Vector3.RIGHT, 0.13, 0.028, P.WOOD_D)
	elif q < 0.9:                 # a sheet of iron
		_sheet(b, x, b.rnd(0.15, 0.7), hw, b.rnd(0.8, 1.25))
	else:                         # boards put against the wall and forgotten
		for k in 2 + b._rng.randi() % 2:
			var xx := x + (k - 1) * 0.2 + b.rnd(-0.06, 0.06)
			b.plank(Vector3(xx, 0.0, b.rnd(0.16, 0.26)), Vector3(xx + b.rnd(-0.28, 0.28), b.rnd(1.3, 2.15), 0.03), Vector3.RIGHT, b.rnd(0.13, 0.2), 0.032, P.WOOD if k else P.WOOD_L, 0.0, 0.08 if b.odds(0.3) else 0.0)


## One place on a shed of corrugated iron.
static func _tin(b: MB, x: float, hw: float, ins: bool) -> void:
	var q := b.rnd(0.0, 1.0)
	if q < 0.62 or ins:           # another sheet over the hole
		_sheet(b, x, b.rnd(0.4, 1.0), hw, b.rnd(0.7, 1.2))
	elif q < 0.82:                # the sheet itself has torn loose at the foot and bends out
		var y := 0.5
		var h := b.rnd(0.5, 0.9)
		_hole(b, x - hw * 0.8, x + hw * 0.7, y + 0.02, h * 0.75)
		b.m(MB.CORR, 0.45)
		var rows: Array = []
		for j in 4:
			var t := j / 3.0
			var row: Array = []
			for i in 4:
				var s := i / 3.0
				row.append(Vector3(x - hw * 0.85 + s * hw * 1.7, y + t * h, 0.012 + 0.3 * pow(1.0 - t, 2.0) * (0.35 + 0.65 * s)))
			rows.append(row)
		b.skin(rows, TIN[b._rng.randi() % TIN.size()])
	else:
		b.m(MB.WOOD)
		for k in 3:
			var y := 0.7 + k * 0.34 + b.rnd(-0.05, 0.05)
			b.plank(Vector3(x - hw - b.rnd(0.0, 0.2), y, 0.04), Vector3(x + hw + b.rnd(0.0, 0.2), y + b.rnd(-0.1, 0.1), 0.045), Vector3.UP, b.rnd(0.14, 0.21), 0.03, P.WOOD, 0.0, 0.1 if b.odds(0.3) else 0.0)


static func _sheet(b: MB, x: float, y: float, hw: float, h: float) -> void:
	b.m(MB.CORR if b.odds(0.6) else MB.PAINT, 0.45)
	var t := b.rnd(-0.08, 0.08)
	b.sheet(Vector3(x - hw, y - t * hw, 0.03), Vector3(x + hw, y + t * hw, 0.03), Vector3(x + hw - t * h, y + h + t * hw, 0.03), Vector3(x - hw - t * h, y + h - t * hw, 0.03), TIN[b._rng.randi() % TIN.size()], 0.012, b.rnd(0.02, 0.14))
	b.m(MB.WOOD)
	if b.odds(0.5):
		b.plank(Vector3(x - hw - 0.1, y + h * b.rnd(0.3, 0.8), 0.06), Vector3(x + hw + 0.12, y + h * b.rnd(0.3, 0.8), 0.06), Vector3.UP, 0.12, 0.03, P.WOOD_D)


## The dark where a board was.
static func _hole(b: MB, x0: float, x1: float, y: float, h: float) -> void:
	b.m(MB.RUBBER)
	var l := x1 - x0
	b.quad(Vector3(x0 + b.rnd(0.0, 0.05) * l, y, 0.004), Vector3(x1 - b.rnd(0.0, 0.07) * l, y + b.rnd(0.0, 0.02), 0.004), Vector3(x1, y + h, 0.004), Vector3(x0, y + h - b.rnd(0.0, 0.02), 0.004), Color(0.035, 0.03, 0.028), Vector3(x0, y, -1.0))
	b.m(MB.WOOD)


## A shutter beside a window, down to its last hinge. at: the side of the window it hangs on.
static func _shutter(b: MB, at: float, right: bool) -> void:
	b.m(MB.WOOD)
	var s := 1.0 if right else -1.0
	var keep := b.xf
	b.xf = keep * Transform3D(Basis(Vector3(0, 0, 1), -s * b.rnd(0.04, 0.16)) * Basis(Vector3.UP, -s * b.rnd(0.1, 0.6)), Vector3(at, 0.5, 0.03))
	var c := [Color(0.3, 0.38, 0.36), Color(0.42, 0.33, 0.24), Color(0.36, 0.4, 0.44)][b._rng.randi() % 3] as Color
	b.boards(Vector3(0.5 if right else -0.02, 0.0, 0.03), Vector3(0, 1.36, 0), Vector3(-0.48, 0, 0), 0.03, 0.15, c, {"gap": 0.014, "jut": 0.03, "miss": 0.18, "broken": 0.14, "keep": false})
	for y: float in [0.24, 1.08]:
		b.plank(Vector3(s * 0.03, y, 0.045), Vector3(s * 0.5, y + b.rnd(-0.02, 0.02), 0.045), Vector3.UP, 0.1, 0.024, c.darkened(0.2))
	b.xf = keep


## The top of a wall after the roof is gone. c: first cell, u: the way it runs, n: cells.
static func _crown(w: Walls3D, c: Vector2i, u: Vector2i, n: int, kind: int) -> void:
	var b := _begin(w, c, hash([c, u, "top"]))
	var lived := not w.map.palisade.is_empty()        # the camp keeps its houses in order
	var dir := Vector3(u.x, 0, u.y)
	var side := Vector3(u.y, 0, u.x)
	var o := Vector3(c.x + 0.5, Walls3D.H, c.y + 0.5) - dir * 0.3
	var ln := n - 0.4
	var here := func(x: float) -> void: b.cell = w._i(c + u * clampi(int(x + 0.3), 0, n - 1))
	if kind == 2:
		b.m(MB.WOOD)
		var x := b.rnd(0.0, 0.3)
		while x < ln - 0.5:                            # the plate the rafters stood on, in pieces
			var l := minf(b.rnd(1.1, 3.2), ln - x)
			here.call(x + l * 0.5)
			var q := b.rnd(-0.1, 0.1)
			var t := b.rnd(-0.05, 0.05)
			b.plank(o + dir * x + side * (q - t) + Vector3(0, 0.035, 0), o + dir * (x + l) + side * (q + t) + Vector3(0, b.rnd(0.03, 0.06), 0), side, b.rnd(0.2, 0.32), 0.07,
				P.WOOD_D if b.odds(0.5) else P.WOOD, 0.14 if b.odds(0.35) else 0.0, b.rnd(0.1, 0.22) if b.odds(0.45) else 0.0)
			x += l + (b.rnd(0.02, 0.1) if b.odds(0.5) else b.rnd(0.3, 1.1))
		x = b.rnd(0.3, 1.2)
		while x < ln - 0.2:                            # rafters, broken off
			here.call(x)
			var p := o + dir * x
			var up := b.rnd(-0.05, 0.16)
			var l0 := b.rnd(0.2, 0.36)
			var l1 := b.rnd(0.34, 0.62)
			if b.odds(0.5):
				var h := l0
				l0 = l1
				l1 = h
			if b.odds(0.72):
				b.plank(p - side * l0 + Vector3(0, 0.12 - up * 0.5, 0), p + side * l1 + dir * b.rnd(-0.07, 0.07) + Vector3(0, 0.12 + up, 0), dir, 0.11, 0.1, P.WOOD_D, 0.0 if lived else 0.1, 0.0 if lived else b.rnd(0.06, 0.16))
			elif not lived:                            # a stud still stands
				b.plank(p + side * b.rnd(-0.2, 0.2) - Vector3(0, 0.06, 0), p + side * b.rnd(-0.2, 0.2) + dir * b.rnd(-0.08, 0.08) + Vector3(0, b.rnd(0.22, 0.6), 0), dir, 0.12, 0.07, P.WOOD, 0.0, b.rnd(0.08, 0.18))
			x += b.rnd(1.1, 2.4)
	elif kind == 3:                                    # the edges of the sheets, none as high as the next
		b.m(MB.CORR, 0.45)
		for s: float in [-1.0, 1.0]:
			var x := 0.0
			while x < ln - 0.2:
				var l := minf(b.rnd(0.5, 0.95), ln - x)
				here.call(x + l * 0.5)
				if b.odds(0.75):
					var h := b.rnd(0.02, 0.15)
					var out_ := side * s * (0.3 + (b.rnd(0.04, 0.14) if b.odds(0.22) else 0.006))
					var a := o + dir * x + side * s * 0.303 - Vector3(0, 0.1, 0)
					b.sheet(a, a + dir * l, o + dir * (x + l) + out_ + Vector3(0, h + b.rnd(-0.02, 0.02), 0), o + dir * x + out_ + Vector3(0, h, 0), TIN[b._rng.randi() % TIN.size()] if b.odds(0.35) else Color(0.46, 0.5, 0.52), 0.0, 0.0, 1, 1)
				x += l
	else:                                              # bricks and lumps of plaster
		b.m(MB.BRICK if kind == 1 else MB.CONCRETE)
		var col := Color(0.56, 0.46, 0.42) if kind == 1 else Color(0.46, 0.46, 0.45)
		var x := b.rnd(0.2, 3.0)
		while x < ln - 0.2:                            # lying in heaps where the wall begins to go, with bare wall between
			here.call(x)
			for k in 2 + b._rng.randi() % 4:
				var s := b.rnd(0.11, 0.2) * (1.0 if kind == 1 else 1.3)
				b.obox(o + dir * clampf(x + b.rnd(-0.4, 0.5), 0.0, ln) + side * b.rnd(-0.2, 0.2) + Vector3(0, s * 0.3, 0), Vector3(s * 1.7, s * 0.65, s * 0.85), Vector3(b.rnd(-0.12, 0.12), b.rnd(0.0, 3.0), b.rnd(-0.12, 0.12)), col.darkened(b.rnd(0.0, 0.25)), 0.0)
			x += b.rnd(1.8, 6.0)
	_end(b)


## A log that has been torn off: from a along d, as long as ln, with a splintered end.
static func _torn(b: MB, a: Vector3, d: Vector3, ln: float, r: float) -> void:
	var fr := b._frame(d)
	var e := a + d * ln
	var side := b.rnd(0.0, TAU)
	var rings: Array = [[], []]
	for k in 9:
		var an := TAU * k / 9.0
		var out_: Vector3 = ((fr[0] as Vector3) * cos(an) - (fr[1] as Vector3) * sin(an)) * r
		rings[0].append(a + out_)
		rings[1].append(e + out_ * b.rnd(0.86, 1.0) + d * (b.rnd(-0.03, 0.03) + (0.15 * maxf(0.0, cos(an - side)) if k % 2 else 0.0) * b.rnd(0.5, 1.6)))
	b.loft(rings, b.tone(LOGC, 0.8), false)
	b.fan(rings[1], e - d * b.rnd(0.01, 0.07), b.tone(P.WOOD_L, 0.6).darkened(0.08))


## Where two walls of logs cross, the ends stand out, the rows of the one between the rows of the other. Where a wall ends
## at a doorway it gets a post, where the rest of it has fallen the logs are torn off.
static func _corner(w: Walls3D, c: Vector2i) -> void:
	var map := w.map
	var b: MB = null
	var alone := true
	for k in 4:
		alone = alone and map.wall_at(c + [Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0), Vector2i(0, -1)][k]) < 0
	var lies := absi(hash(c)) % 2          # which way the logs of a lone piece ran
	for k in 4:
		var d: Vector2i = [Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0), Vector2i(0, -1)][k]
		if map.wall_at(c + d) >= 0 or (map.wall_at(c - d) < 0 and not (alone and k % 2 == lies)):
			continue
		var s := Vector2i(d.y, d.x)
		if b == null:
			b = _begin(w, c, hash([c, "ends"]))
		b.m(MB.WOOD)
		var dir := Vector3(d.x, 0, d.y)
		var side := Vector3(s.x, 0, s.y)
		var o := Vector3(c.x + 0.5, 0, c.y + 0.5)
		if map.wall_at(c + s) >= 0 or map.wall_at(c - s) >= 0:       # a corner
			var y := 0.13 + (0.16 if k % 2 else 0.0)
			while y < 2.3:
				var r := b.rnd(0.095, 0.125)
				b.tube(o + dir * 0.1 + Vector3(0, y, 0), o + dir * (0.3 + b.rnd(0.07, 0.24)) + Vector3(0, y + b.rnd(-0.015, 0.015), 0) + side * b.rnd(-0.03, 0.03), r, r * 0.95, LOGC, 8, P.WOOD_L.darkened(0.1))
				y += 0.32
			continue
		var door := false
		for q in [2, 3]:
			door = door or (map.wall_at(c + d * q) >= 0 and not alone)
		if door:                                                      # posts either side
			for t: float in [-1.0, 1.0]:
				b.plank(o + dir * 0.32 + side * t * 0.22, o + dir * (0.32 + b.rnd(-0.005, 0.02)) + side * t * b.rnd(0.19, 0.24) + Vector3(0, b.rnd(2.3, 2.46), 0), side, b.rnd(0.14, 0.2), 0.045, P.WOOD_D if t < 0.0 else P.WOOD)
			continue
		var lean := b.rnd(0.0, 0.2)
		for i in 8:
			var y := 0.14 + i * 0.3
			if b.odds(0.14):
				continue
			_torn(b, o + dir * 0.1 + side * b.rnd(-0.13, 0.13) + Vector3(0, y, 0), (dir + Vector3(0, b.rnd(-0.12, 0.06), 0)).normalized(), 0.2 + b.rnd(0.02, 0.2) + lean * (1.0 - absf(i - 3.5) / 4.0), b.rnd(0.09, 0.13))
	if b:
		_end(b)
