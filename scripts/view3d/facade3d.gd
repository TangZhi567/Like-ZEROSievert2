class_name Facade3D
extends RefCounted
## What hangs on the front of a house: casings, sills, shutters, doors that stand open, canopies, signs, pipes, meters,
## balconies, whole upper storeys. Everything is built in the frame of the front (Houses3D.Front.xf): x runs to the right
## along the wall in metres from its left corner, y up, z out of it; z = 0 is the face of the wall.
## Nothing below head height stands out more than 0.2 m: that far the cell of the wall reaches, where nobody walks.

const LO := Walls3D.LOW
const HI := Walls3D.HIGH
const TOP := Walls3D.H
const ZINC := Color(0.46, 0.48, 0.49)
const IRON := Color(0.2, 0.2, 0.2)
const RUSTY := Color(0.5, 0.5, 0.5)
const WHITE := Color(0.66, 0.65, 0.6)
const OLD_WOOD := Color(0.42, 0.37, 0.31)
const DARK := Color(0.1, 0.11, 0.12)
const BULB := Color(1.0, 0.86, 0.58)
const GAS := Color(0.66, 0.53, 0.16)
const RENDER := MB.CARD                   # smooth plaster, stained; where it fell off is a matter for Paper3D.mark


## Glows while the town has power / on a battery / with power, but stuttering.
static func mains(c: Color) -> Color:
	return Color(c.r, c.g, c.b, 0.47)


static func own(c: Color) -> Color:
	return Color(c.r, c.g, c.b, 0.72)


static func flick(c: Color) -> Color:
	return Color(c.r, c.g, c.b, 0.29)


## A small warning lamp, on and off.
static func blink(c: Color) -> Color:
	return Color(c.r, c.g, c.b, 0.22)


static func vary(c: Color, rng: RandomNumberGenerator, k := 0.05) -> Color:
	var d := rng.randf_range(-k, k)
	return Color(clampf(c.r + d + rng.randf_range(-k, k) * 0.3, 0.02, 0.98), clampf(c.g + d, 0.02, 0.98), clampf(c.b + d + rng.randf_range(-k, k) * 0.3, 0.02, 0.98), c.a)


static func pick(rng: RandomNumberGenerator, a: Array) -> Variant:
	return a[rng.randi() % a.size()]


# ------------------------------------------------------------------ plain pieces
## A piece of wall: its picture goes on in metres from one piece to the next.
static func skin(b: MB, x0: float, x1: float, y0: float, y1: float, lay: int, col: Color, z := 0.0, sd := 7) -> void:
	if x1 - x0 < 0.005 or y1 - y0 < 0.005:
		return
	var i := b.v.size()
	b.gloss = 0.5
	b.metal = -1.0
	for q: Vector2 in [Vector2(x0, y0), Vector2(x1, y0), Vector2(x1, y1), Vector2(x0, y1)]:
		b._put(Vector3(q.x, q.y, z), Vector3(0, 0, 1), col, Vector2(q.x, TOP - q.y), Vector2(-1, -1), lay, sd)
	if b.xf.basis.determinant() < 0.0:
		b.ix.append_array([i, i + 1, i + 2, i, i + 2, i + 3])
	else:
		b.ix.append_array([i, i + 2, i + 1, i, i + 3, i + 2])


## Bars around an opening.
static func bars(b: MB, x0: float, x1: float, y0: float, y1: float, w: float, d: float, col: Color, z := 0.0, below := true) -> void:
	b.box((x0 + x1) * 0.5, y1, z + d * 0.5, x1 - x0 + w * 2.0, w, d, col)
	if below:
		b.box((x0 + x1) * 0.5, y0 - w, z + d * 0.5, x1 - x0 + w * 2.0, w, d, col)
	b.box(x0 - w * 0.5, y0, z + d * 0.5, w, y1 - y0, d, col)
	b.box(x1 + w * 0.5, y0, z + d * 0.5, w, y1 - y0, d, col)


static func nails(b: MB, pts: Array) -> void:
	b.m(MB.RUST)
	for p: Vector3 in pts:
		b.box(p.x, p.y - 0.015, p.z, 0.03, 0.03, 0.02, RUSTY, 0.0)


# ------------------------------------------------------------------ windows of the ground floor (the opening is 0.5 .. 1.9 m)
## Carved casing of a wooden house.
static func casing(b: MB, rng: RandomNumberGenerator, x0: float, x1: float, col: Color, trim: Color) -> void:
	b.m(MB.WOOD)
	for s in [0, 1]:
		var x := x0 - 0.085 if s == 0 else x1 + 0.085
		b.box(x, LO - 0.08, 0.035, 0.17, HI - LO + 0.1, 0.07, vary(col, rng, 0.03))
		b.box(x, LO + 0.5, 0.08, 0.11, 0.11, 0.03, trim)
	var m := (x0 + x1) * 0.5
	var w := x1 - x0 + 0.42
	b.box(m, HI, 0.045, w, 0.15, 0.09, vary(col, rng, 0.03))
	# a little gable over it
	var h := 0.24
	b.hexa([Vector3(m - w * 0.5, HI + 0.15, 0), Vector3(m + w * 0.5, HI + 0.15, 0), Vector3(m + w * 0.5, HI + 0.15, 0.08), Vector3(m - w * 0.5, HI + 0.15, 0.08),
		Vector3(m - 0.06, HI + 0.15 + h, 0), Vector3(m + 0.06, HI + 0.15 + h, 0), Vector3(m + 0.06, HI + 0.15 + h, 0.08), Vector3(m - 0.06, HI + 0.15 + h, 0.08)], trim)
	for s: float in [-1.0, 1.0]:
		b.rod(Vector3(m + s * (w * 0.5 + 0.05), HI + 0.13, 0.08), Vector3(m, HI + 0.2 + h, 0.08), 0.07, col, 0.05)
	b.box(m, LO - 0.1, 0.07, w, 0.07, 0.14, vary(col, rng, 0.03))
	# the board under the sill, cut into points
	var k := int(w / 0.2)
	for i in k:
		var x := m - w * 0.5 + (i + 0.5) * w / k
		if rng.randf() < 0.08:
			continue
		b.tbox(x, LO - 0.27, 0.03, 0.04, 0.17, 0.04, w / k - 0.012, 0.04, trim if i % 2 else col)


## Wooden shutters, folded back on both sides.
static func shutters(b: MB, rng: RandomNumberGenerator, x0: float, x1: float, col: Color, sides := 3) -> void:
	for s in [0, 1]:
		if not (sides >> s & 1):
			continue
		var w := 0.46
		var sg := -1.0 if s == 0 else 1.0
		var x := (x0 - 0.2 - w * 0.5) if s == 0 else (x1 + 0.2 + w * 0.5)
		var tilt := rng.randf_range(-0.02, 0.02) if rng.randf() < 0.75 else rng.randf_range(0.1, 0.16) * sg
		b.m(MB.WOOD)
		for i in 3:
			b.obox(Vector3(x + (i - 1) * w / 3.0, (LO + HI) * 0.5, 0.05), Vector3(w / 3.0 - 0.012, HI - LO, 0.04), Vector3(0, 0, tilt), vary(col, rng, 0.035))
		for y: float in [LO + 0.22, HI - 0.22]:
			b.obox(Vector3(x - tilt * (y - 1.2), y, 0.08), Vector3(w - 0.04, 0.09, 0.03), Vector3(0, 0, tilt), vary(col, rng, 0.03).darkened(0.12))


static func sill(b: MB, x0: float, x1: float, col: Color, metal := true) -> void:
	b.m(MB.PAINT if metal else MB.CONCRETE)
	var m := (x0 + x1) * 0.5
	b.hexa([Vector3(x0 - 0.08, LO - 0.06, 0), Vector3(x1 + 0.08, LO - 0.06, 0), Vector3(x1 + 0.08, LO - 0.08, 0.14), Vector3(x0 - 0.08, LO - 0.08, 0.14),
		Vector3(x0 - 0.08, LO + 0.02, 0), Vector3(x1 + 0.08, LO + 0.02, 0), Vector3(x1 + 0.08, LO - 0.04, 0.14), Vector3(x0 - 0.08, LO - 0.04, 0.14)], col)
	if not metal:
		b.box(m, HI, 0.02, x1 - x0 + 0.3, 0.17, 0.05, col)


## Iron bars; they bulge at the bottom like the cages in front of flats.
static func grille(b: MB, rng: RandomNumberGenerator, x0: float, x1: float, col: Color, cage := false) -> void:
	b.m(MB.PAINT)
	var d := 0.17 if cage else 0.07
	var k := maxi(3, int((x1 - x0) / 0.2))
	for i in k + 1:
		var x := lerpf(x0 - 0.03, x1 + 0.03, float(i) / k)
		if rng.randf() < 0.07:
			continue
		b.rod(Vector3(x, LO - 0.04, d), Vector3(x + (rng.randf_range(-0.05, 0.05) if rng.randf() < 0.12 else 0.0), HI + 0.04, d), 0.024, col)
	for y: float in [LO + 0.02, (LO + HI) * 0.5, HI - 0.02]:
		b.rod(Vector3(x0 - 0.05, y, d), Vector3(x1 + 0.05, y, d), 0.03, col)
	for x: float in [x0 - 0.05, x1 + 0.05]:
		for y: float in [LO + 0.02, HI - 0.02]:
			b.rod(Vector3(x, y, 0), Vector3(x, y, d), 0.03, col)


## Planks nailed over a window; the gaps stay wide enough to look and shoot through.
static func planks(b: MB, rng: RandomNumberGenerator, x0: float, x1: float, y0 := LO, y1 := HI, many := false) -> void:
	var m := (x0 + x1) * 0.5
	var w := x1 - x0 + 0.34
	var cnt := (4 if many else 2) + rng.randi() % 2
	for i in cnt:
		var y := lerpf(y0 + 0.18, y1 - 0.12, (i + rng.randf_range(0.2, 0.8)) / cnt)
		var a := rng.randf_range(-0.09, 0.09) if rng.randf() < 0.8 else rng.randf_range(-0.42, 0.42)
		b.m(MB.WOOD)
		b.obox(Vector3(m + rng.randf_range(-0.05, 0.05), y, 0.03 + i * 0.012), Vector3(w * rng.randf_range(0.9, 1.1), rng.randf_range(0.14, 0.2), 0.03), Vector3(0, 0, a), vary(OLD_WOOD, rng, 0.07))
		nails(b, [Vector3(x0 - 0.09, y - sin(a) * w * 0.45, 0.07 + i * 0.012), Vector3(x1 + 0.09, y + sin(a) * w * 0.45, 0.07 + i * 0.012)])


## Roller shutter over a shop window or a gate: the box, and a curtain that got stuck on its way down.
static func roller(b: MB, rng: RandomNumberGenerator, x0: float, x1: float, drop: float, col: Color, y := HI, d := 0.2) -> void:
	var m := (x0 + x1) * 0.5
	var w := x1 - x0
	b.m(MB.PAINT)
	b.box(m, y, d * 0.5, w + 0.2, 0.26, d, col)
	b.box(m, y - 0.02, d + 0.005, w + 0.1, 0.06, 0.02, col.darkened(0.25))
	for s: float in [x0 - 0.04, x1 + 0.04]:
		b.box(s, y - 1.4 if y < 2.0 else 0.04, 0.05, 0.07, 1.4 if y < 2.0 else y, 0.08, col.darkened(0.2))
	var k := int(drop / 0.1)
	var bent := rng.randf_range(-0.05, 0.05)
	for i in k:
		var t := float(i + 1) / maxf(1.0, k)
		var yy := y - (i + 1) * 0.1
		var ang := bent * t * t
		b.m(MB.PAINT)
		b.obox(Vector3(m, yy + 0.05, 0.05 + (0.012 if i % 2 else 0.0) + (rng.randf_range(0.0, 0.04) if rng.randf() < 0.2 else 0.0)), Vector3(w - 0.02, 0.094, 0.025), Vector3(0, 0, ang), vary(col.lightened(0.06), rng, 0.02), 0.0)
	if k > 0:
		b.obox(Vector3(m, y - k * 0.1 - 0.02, 0.06), Vector3(w, 0.07, 0.05), Vector3(0, 0, bent), col.darkened(0.3))


## A window that was walled up years ago (a solid stretch of wall): bricks in the opening, the old sill and lintel.
static func walled(b: MB, rng: RandomNumberGenerator, x0: float, x1: float, y0: float, y1: float, frame: Color) -> void:
	b.m(MB.BRICK)
	var c := vary(Color(0.56, 0.5, 0.47), rng, 0.05)
	b.box((x0 + x1) * 0.5, y0, 0.0, x1 - x0, y1 - y0, 0.02, c, 0.0)
	b.m(MB.CONCRETE)
	bars(b, x0, x1, y0, y1, 0.09, 0.05, frame)


## Blind window: a frame with dark or broken glass in front of a wall that goes on behind it.
static func blind(b: MB, rng: RandomNumberGenerator, x0: float, x1: float, y0: float, y1: float, frame: Color, lit := 0) -> void:
	pane(b, rng, x0, x1, y0, y1, frame, lit, 0.0)
	b.m(MB.CONCRETE)
	b.box((x0 + x1) * 0.5, y0 - 0.1, 0.06, x1 - x0 + 0.2, 0.06, 0.14, Color(0.46, 0.46, 0.45))


# ------------------------------------------------------------------ windows of upper storeys
## Frame, glass and what one sees behind it, set back by z. lit: 0 dark, 1 mains, 2 battery, 3 flickers.
static func pane(b: MB, rng: RandomNumberGenerator, x0: float, x1: float, y0: float, y1: float, frame: Color, lit := 0, z := -0.13) -> void:
	var w := x1 - x0
	var m := (x0 + x1) * 0.5
	var broken := rng.randf() < 0.24 and lit == 0
	var sheets := 2 if w > 0.85 else 1
	for i in sheets:
		var a := x0 + w * i / sheets
		var e := x0 + w * (i + 1) / sheets
		var g := Color(0.16, 0.19, 0.21)
		b.m(MB.CARD, 0.94)
		if broken and rng.randf() < 0.75:
			g = Color(0.05, 0.05, 0.055)
			b.m(MB.CARD, 0.4)
		elif lit > 0:
			g = [g, mains(Color(0.9, 0.64, 0.34)), own(Color(0.86, 0.52, 0.24)), flick(Color(0.6, 0.76, 0.86))][lit]
		b.quad(Vector3(a, y0, z), Vector3(e, y0, z), Vector3(e, y1, z), Vector3(a, y1, z), g, Vector3(m, y0, z - 1.0))
		var q := rng.randf()
		if not broken and q < 0.5:               # a curtain, a newspaper
			b.m(MB.FABRIC)
			var cc: Color = pick(rng, [Color(0.6, 0.56, 0.48), Color(0.5, 0.22, 0.18), Color(0.34, 0.42, 0.36), Color(0.64, 0.6, 0.56)])
			var cw := (e - a) * rng.randf_range(0.25, 0.8)
			var ca := a if rng.randf() < 0.5 else e - cw
			b.quad(Vector3(ca, y0 + 0.04, z + 0.008), Vector3(ca + cw, y0 + 0.04, z + 0.008), Vector3(ca + cw, y1, z + 0.008), Vector3(ca, y1, z + 0.008), cc, Vector3(m, y0, z - 1.0))
		elif broken and q < 0.6:
			b.m(MB.CARD, 0.94)                    # splinters in the frame
			b.quad(Vector3(a + 0.04, y0, z + 0.01), Vector3(a + 0.3, y0, z + 0.01), Vector3(a + 0.12, y0 + 0.4, z + 0.01), Vector3(a + 0.04, y0 + 0.5, z + 0.01), Color(0.3, 0.35, 0.37), Vector3(m, y0, z - 1.0))
	b.m(MB.WOOD)
	var t := 0.065
	b.box(m, y0, z + 0.02, w, t, 0.06, frame, 0.0)
	b.box(m, y1 - t, z + 0.02, w, t, 0.06, frame, 0.0)
	for i in sheets + 1:
		var x := clampf(x0 + w * i / sheets, x0 + t * 0.5, x1 - t * 0.5)
		b.box(x, y0, z + 0.025, t, y1 - y0, 0.06, frame, 0.0)
	if y1 - y0 > 1.0:
		b.box(m, y1 - 0.42, z + 0.025, w, 0.045, 0.05, frame, 0.0)


## A row of wall with window openings: x0..x1, from y0 to y1; wins: [[left, right], ...] all between w0 and w1.
static func storey(b: MB, rng: RandomNumberGenerator, x0: float, x1: float, y0: float, y1: float, w0: float, w1: float, wins: Array, lay: int, col: Color, frame: Color, o := {}) -> void:
	skin(b, x0, x1, y0, w0, o.get("lay2", lay), o.get("col2", col))
	skin(b, x0, x1, w1, y1, lay, col)
	var x := x0
	for w: Array in wins:
		skin(b, x, w[0], w0, w1, lay, col)
		x = w[1]
	skin(b, x, x1, w0, w1, lay, col)
	var lit_k: float = o.get("lit", 0.14)
	var board: float = o.get("board", 0.1)
	for w: Array in wins:
		var d := -0.14
		b.m(RENDER)
		var jc := Color(0.46, 0.45, 0.42)
		var mid := Vector3((w[0] + w[1]) * 0.5, (w0 + w1) * 0.5, -5.0)
		for q: Array in [[Vector3(w[0], w0, 0), Vector3(w[0], w0, d), Vector3(w[0], w1, d), Vector3(w[0], w1, 0)], [Vector3(w[1], w0, 0), Vector3(w[1], w0, d), Vector3(w[1], w1, d), Vector3(w[1], w1, 0)],
			[Vector3(w[0], w0, 0), Vector3(w[1], w0, 0), Vector3(w[1], w0, d), Vector3(w[0], w0, d)], [Vector3(w[0], w1, 0), Vector3(w[1], w1, 0), Vector3(w[1], w1, d), Vector3(w[0], w1, d)]]:
			b.quad(q[0], q[1], q[2], q[3], jc)
		var r := rng.randf()
		if r < board:
			b.m(MB.BRICK)
			b.quad(Vector3(w[0], w0, -0.06), Vector3(w[1], w0, -0.06), Vector3(w[1], w1, -0.06), Vector3(w[0], w1, -0.06), vary(Color(0.55, 0.5, 0.47), rng), mid)
		else:
			pane(b, rng, w[0], w[1], w0, w1, vary(frame, rng, 0.04), (1 if rng.randf() < 0.85 else 3) if rng.randf() < lit_k else 0, d)
			if rng.randf() < board * 0.9:
				planks(b, rng, w[0], w[1], w0, w1, rng.randf() < 0.5)
		if o.get("sill", true):
			b.m(MB.PAINT)
			b.box((w[0] + w[1]) * 0.5, w0 - 0.05, 0.05, w[1] - w[0] + 0.14, 0.05, 0.13, o.get("sill_col", ZINC), 0.0)
		if o.has("trim"):
			b.m(RENDER)
			bars(b, w[0], w[1], w0, w1, 0.12, 0.05, o.trim, 0.0, false)
			b.box((w[0] + w[1]) * 0.5, w1 + 0.12, 0.06, w[1] - w[0] + 0.42, 0.08, 0.13, o.trim)


## Balcony: slab, sheet-metal front, things people keep there. Some are glazed.
static func balcony(b: MB, rng: RandomNumberGenerator, x0: float, x1: float, y: float, p := 0.8) -> void:
	var m := (x0 + x1) * 0.5
	var w := x1 - x0
	b.m(MB.CONCRETE)
	b.box(m, y - 0.14, p * 0.5, w + 0.1, 0.14, p, Color(0.46, 0.46, 0.45))
	var fc: Color = pick(rng, [Color(0.36, 0.46, 0.42), Color(0.5, 0.42, 0.3), Color(0.34, 0.42, 0.5), Color(0.5, 0.5, 0.48), Color(0.5, 0.3, 0.24), Color(0.58, 0.56, 0.5)])
	var lay := MB.CORR if rng.randf() < 0.55 else MB.PAINT
	var h := 0.92
	b.m(lay)
	b.box(m, y + 0.06, p - 0.03, w, h - 0.06, 0.035, fc, 0.0)
	if rng.randf() < 0.3:                                    # one sheet is gone
		b.m(MB.PLANKS)
		b.box(m + w * 0.22, y + 0.1, p + 0.005, w * 0.4, h - 0.2, 0.03, OLD_WOOD)
	b.m(lay)
	for s: float in [x0 + 0.02, x1 - 0.02]:
		b.box(s, y + 0.06, p * 0.5, 0.035, h - 0.06, p, fc.darkened(0.08), 0.0)
	b.m(MB.PAINT)
	for s: float in [x0 + 0.02, x1 - 0.02]:
		b.box(s, y, p - 0.03, 0.05, h + 0.05, 0.05, IRON)
	b.box(m, y + h, p - 0.03, w + 0.04, 0.04, 0.07, vary(Color(0.4, 0.3, 0.22), rng))
	var r := rng.randf()
	if r < 0.42:                                             # glazed
		var fr: Color = pick(rng, [Color(0.62, 0.6, 0.55), Color(0.36, 0.42, 0.46), Color(0.44, 0.34, 0.24)])
		var k := maxi(2, int(w / 0.75))
		for i in k:
			pane(b, rng, x0 + w * i / k, x0 + w * (i + 1) / k, y + h + 0.04, y + 2.1, fr, 1 if rng.randf() < 0.1 else 0, p - 0.05)
		b.m(MB.CORR)
		b.hexa([Vector3(x0 - 0.1, y + 2.12, 0), Vector3(x1 + 0.1, y + 2.12, 0), Vector3(x1 + 0.1, y + 2.08, p + 0.12), Vector3(x0 - 0.1, y + 2.08, p + 0.12),
			Vector3(x0 - 0.1, y + 2.3, 0), Vector3(x1 + 0.1, y + 2.3, 0), Vector3(x1 + 0.1, y + 2.12, p + 0.12), Vector3(x0 - 0.1, y + 2.12, p + 0.12)], vary(Color(0.5, 0.5, 0.5), rng, 0.08), 0.0)
	elif r < 0.8:                                            # washing, forgotten years ago
		for s: float in [0.0, 1.0]:
			b.rod(Vector3(lerpf(x0, x1, s), y + h, p), Vector3(lerpf(x0, x1, s), y + h + 0.1, p + 0.3), 0.03, IRON)
		b.rod(Vector3(x0, y + h + 0.1, p + 0.28), Vector3(x1, y + h + 0.1, p + 0.28), 0.012, WHITE)
		var x := x0 + 0.1
		b.m(MB.FABRIC)
		while x < x1 - 0.3:
			var cw := rng.randf_range(0.22, 0.6)
			if rng.randf() < 0.75 and x + cw < x1:
				cloth(b, rng, x, x + cw, y + h + 0.1, rng.randf_range(0.35, 0.85), p + 0.28)
			x += cw + rng.randf_range(0.06, 0.3)
	if rng.randf() < 0.5:
		b.m(MB.WOOD)
		b.box(rng.randf_range(x0 + 0.3, x1 - 0.3), y + h * 0.4, p * 0.4, 0.5, 0.75, 0.36, vary(Color(0.46, 0.36, 0.26), rng))


## A cloth on a line: its lower edge is uneven.
static func cloth(b: MB, rng: RandomNumberGenerator, x0: float, x1: float, y: float, h: float, z: float, col := Color(0, 0, 0, 0)) -> void:
	var c: Color = col if col.a > 0.0 else pick(rng, [Color(0.62, 0.6, 0.55), Color(0.5, 0.24, 0.2), Color(0.3, 0.38, 0.46), Color(0.44, 0.44, 0.34), Color(0.6, 0.5, 0.3), Color(0.56, 0.55, 0.52)])
	b.m(MB.FABRIC)
	var k := 3
	for i in k:
		var a := lerpf(x0, x1, float(i) / k)
		var e := lerpf(x0, x1, float(i + 1) / k)
		var za := z + 0.05 * sin(i * 2.1 + x0 * 5.0)
		var ze := z + 0.05 * sin((i + 1) * 2.1 + x0 * 5.0)
		b.quad(Vector3(a, y - h + 0.03 * (i % 2), za), Vector3(e, y - h + 0.03 * ((i + 1) % 2), ze), Vector3(e, y, z), Vector3(a, y, z), c.darkened(0.08 * (i % 2)))


# ------------------------------------------------------------------ doorways
## Lintel over a doorway in the thickness of the wall, and the lining of its sides.
static func lintel(b: MB, x0: float, x1: float, lay: int, col: Color, trim: Color, y := 2.06) -> void:
	skin(b, x0 - 0.02, x1 + 0.02, y, TOP, lay, col)
	b.m(MB.CONCRETE)
	b.quad(Vector3(x0, y, 0), Vector3(x1, y, 0), Vector3(x1, y, -0.6), Vector3(x0, y, -0.6), Color(0.3, 0.3, 0.29))
	b.quad(Vector3(x0, y, -0.6), Vector3(x1, y, -0.6), Vector3(x1, TOP, -0.6), Vector3(x0, TOP, -0.6), Color(0.42, 0.42, 0.4))
	b.m(MB.WOOD)
	b.box((x0 + x1) * 0.5, y - 0.02, 0.03, x1 - x0 + 0.3, 0.14, 0.07, trim)


static func jambs(b: MB, x0: float, x1: float, trim: Color, y := 2.06) -> void:
	b.m(MB.WOOD)
	for x: float in [x0 - 0.08, x1 + 0.08]:
		b.box(x, 0, 0.03, 0.15, y, 0.07, trim)


## A door leaf that stands open against the wall, hinged at x; dir -1: it lies to the left of the hinge.
static func leaf(b: MB, rng: RandomNumberGenerator, x: float, dir: float, kind: int, col: Color, w := 0.96, h := 1.98) -> void:
	var ang := rng.randf_range(0.06, 0.15)
	var f := b.xf
	b.xf = f * Transform3D(Basis(Vector3.UP, -dir * ang) * Basis(Vector3.FORWARD, rng.randf_range(-0.015, 0.015)), Vector3(x, 0.02, 0.04))
	var m := dir * w * 0.5
	match kind:
		0:                                                   # planks with a Z of battens
			b.m(MB.WOOD)
			for i in 5:
				b.box(dir * (i + 0.5) * w / 5.0, rng.randf_range(0.0, 0.03), 0.02, w / 5.0 - 0.01, h, 0.035, vary(col, rng, 0.05))
			for y: float in [0.28, h - 0.36]:
				b.box(m, y, 0.05, w * 0.94, 0.11, 0.03, col.darkened(0.2))
			b.rod(Vector3(dir * 0.08, 0.36, 0.055), Vector3(dir * (w - 0.08), h - 0.32, 0.055), 0.1, col.darkened(0.15), 0.03)
		1:                                                   # steel, a band of rivets
			b.m(MB.PAINT)
			b.box(m, 0, 0.02, w, h, 0.045, col)
			b.box(m, 0.12, 0.048, w * 0.84, h * 0.36, 0.02, col.lightened(0.05))
			b.box(m, h * 0.5, 0.048, w * 0.84, h * 0.42, 0.02, col.lightened(0.05))
			b.m(MB.PAINT)
			b.box(dir * w * 0.86, h * 0.46, 0.08, 0.05, 0.2, 0.05, IRON)
		2:                                                   # padded with oilcloth against the cold
			b.m(MB.RUBBER)
			b.box(m, 0, 0.03, w, h, 0.07, col, 0.03)
			b.m(MB.PAINT)
			for i in 4:
				b.rod(Vector3(dir * 0.06, h * (i + 0.5) / 4.0 - 0.2, 0.07), Vector3(dir * (w - 0.06), h * (i + 0.5) / 4.0 + 0.2, 0.07), 0.012, Color(0.6, 0.5, 0.3))
				b.rod(Vector3(dir * 0.06, h * (i + 0.5) / 4.0 + 0.2, 0.07), Vector3(dir * (w - 0.06), h * (i + 0.5) / 4.0 - 0.2, 0.07), 0.012, Color(0.6, 0.5, 0.3))
		_:                                                   # wood below, glass above
			b.m(MB.WOOD)
			b.box(m, 0, 0.02, w, h * 0.45, 0.045, col)
			b.box(m, 0.14, 0.045, w * 0.7, h * 0.26, 0.02, col.darkened(0.15))
			b.box(m, h - 0.12, 0.02, w, 0.12, 0.045, col)
			for x_: float in [dir * 0.06, dir * (w - 0.06)]:
				b.box(x_, h * 0.45, 0.02, 0.12, h * 0.5, 0.045, col)
			b.m(MB.CARD, 0.94)
			b.quad(Vector3(minf(0, dir * w), h * 0.45, 0.02), Vector3(maxf(0, dir * w), h * 0.45, 0.02), Vector3(maxf(0, dir * w), h - 0.1, 0.02), Vector3(minf(0, dir * w), h - 0.1, 0.02), Color(0.2, 0.24, 0.26), Vector3(m, h * 0.5, -1))
	b.xf = f


## The step in front of a door: flat enough to walk on, cheeks only as deep as the cell of the wall.
static func step(b: MB, rng: RandomNumberGenerator, x0: float, x1: float, col := Color(0.47, 0.47, 0.45)) -> void:
	b.m(MB.CONCRETE)
	b.box((x0 + x1) * 0.5, 0.0, 0.42, x1 - x0 + 0.5, 0.035, 1.1, vary(col, rng, 0.03), 0.01)
	b.m(MB.RUBBER)
	b.box((x0 + x1) * 0.5 + rng.randf_range(-0.2, 0.2), 0.035, 0.4, 0.8, 0.012, 0.5, Color(0.24, 0.2, 0.17), 0.0)
	b.m(MB.CONCRETE)
	for x: float in [x0 - 0.2, x1 + 0.2]:
		b.box(x, 0.0, 0.1, 0.2, 0.3, 0.2, col)


## Roof over a door, 0 concrete slab on iron straps, 1 bent sheets on brackets, 2 small wooden gable, 3 sheet-metal arch
static func canopy(b: MB, rng: RandomNumberGenerator, x0: float, x1: float, y: float, kind: int, col: Color, p := 0.8) -> void:
	var m := (x0 + x1) * 0.5
	var a := (x1 - x0) * 0.5 + 0.28
	match kind:
		0:
			b.m(MB.CONCRETE)
			b.box(m, y, p * 0.5 - 0.05, a * 2.0, 0.15, p + 0.1, Color(0.46, 0.46, 0.45), 0.02)
			b.m(MB.PAINT)
			b.box(m, y + 0.01, p + 0.005, a * 2.0 + 0.02, 0.12, 0.02, col)
			for s: float in [-1.0, 1.0]:
				b.rod(Vector3(m + s * (a - 0.2), y + 0.15, p - 0.15), Vector3(m + s * (a - 0.2), y + 0.75, 0.0), 0.025, IRON)
		1:
			for s: float in [-1.0, 0.0, 1.0]:
				b.m(MB.PAINT)
				b.rod(Vector3(m + s * (a - 0.1), y + 0.02, 0.0), Vector3(m + s * (a - 0.1), y - 0.04, p), 0.04, IRON)
				b.rod(Vector3(m + s * (a - 0.1), y - 0.4, 0.02), Vector3(m + s * (a - 0.1), y - 0.04, p * 0.75), 0.03, IRON)
			var k := int(ceil(a * 2.0 / 0.95))
			for i in k:
				var q0 := m - a + a * 2.0 * i / k
				var q1 := m - a + a * 2.0 * (i + 1) / k + 0.05
				var l := rng.randf_range(-0.02, 0.04)
				b.m(MB.CORR)
				b.hexa([Vector3(q0, y + 0.24, -0.02), Vector3(q1, y + 0.24 + l, -0.02), Vector3(q1, y + 0.02 + l, p + 0.1), Vector3(q0, y, p + 0.1 + l),
					Vector3(q0, y + 0.26, -0.02), Vector3(q1, y + 0.26 + l, -0.02), Vector3(q1, y + 0.04 + l, p + 0.1), Vector3(q0, y + 0.02, p + 0.1 + l)], vary(col, rng, 0.06), 0.0)
		2:
			b.m(MB.WOOD)
			for s: float in [-1.0, 1.0]:
				b.rod(Vector3(m + s * (a - 0.1), y - 0.5, 0.03), Vector3(m + s * (a - 0.1), y, p - 0.1), 0.07, OLD_WOOD)
				b.rod(Vector3(m + s * (a - 0.1), y + 0.02, 0.0), Vector3(m + s * (a - 0.1), y + 0.02, p), 0.08, OLD_WOOD)
			b.m(MB.PLANKS)
			b.quad(Vector3(m - a, y + 0.05, p - 0.02), Vector3(m + a, y + 0.05, p - 0.02), Vector3(m, y + 0.55, p - 0.02), Vector3(m, y + 0.55, p - 0.02), col)
			for s: float in [-1.0, 1.0]:
				b.m(MB.CORR)
				var e := Vector3(m + s * (a + 0.14), y - 0.02, 0)
				var r := Vector3(m, y + 0.6, 0)
				var z1 := Vector3(0, 0, p + 0.1)
				var u := Vector3(0, 0.025, 0)
				b.hexa([r, r + z1, e + z1, e, r + u, r + z1 + u, e + z1 + u, e + u] if s > 0.0 else [r + z1, r, e, e + z1, r + z1 + u, r + u, e + u, e + z1 + u], vary(Color(0.48, 0.5, 0.5), rng, 0.06), 0.0)
				b.m(MB.WOOD)
				b.rod(Vector3(e.x, e.y + 0.02, p + 0.11), Vector3(m, y + 0.62, p + 0.11), 0.09, col.lightened(0.1), 0.04)
		_:
			var last := Vector3.ZERO
			for i in 9:
				var t := i / 8.0 * PI
				var q := Vector3(m - cos(t) * a, y + sin(t) * 0.36, 0)
				if i > 0:
					b.m(MB.PAINT)
					b.hexa([last, q, q + Vector3(0, 0, p), last + Vector3(0, 0, p), last + Vector3(0, 0.03, 0), q + Vector3(0, 0.03, 0), q + Vector3(0, 0.03, p), last + Vector3(0, 0.03, p)], col if i % 2 else col.lightened(0.12), 0.0)
				last = q
			for s: float in [-1.0, 1.0]:
				b.rod(Vector3(m + s * (a - 0.02), y - 0.4, 0.02), Vector3(m + s * (a - 0.02), y, p - 0.1), 0.035, IRON)


## Striped awning over a shop window; some of its stripes are only rags.
static func awning(b: MB, rng: RandomNumberGenerator, x0: float, x1: float, y: float, p: float, c1: Color, c2: Color) -> void:
	var k := maxi(3, int((x1 - x0) / 0.34))
	var h := 0.42
	b.m(MB.PAINT)
	b.rod(Vector3(x0, y - h, p), Vector3(x1, y - h, p), 0.035, IRON)
	for x: float in [x0, (x0 + x1) * 0.5, x1]:
		b.rod(Vector3(x, y - h - 0.05, 0.02), Vector3(x, y - h, p), 0.03, IRON)
	for i in k:
		var a := lerpf(x0, x1, float(i) / k)
		var e := lerpf(x0, x1, float(i + 1) / k)
		var c := c1 if i % 2 == 0 else c2
		var l := 1.0
		if rng.randf() < 0.14:
			l = rng.randf_range(0.2, 0.8)
		b.m(MB.FABRIC)
		var sag := rng.randf_range(0.0, 0.05)
		var f0 := Vector3(a, y, 0.02)
		var f1 := Vector3(e, y, 0.02)
		var g0 := Vector3(a, y - h * l - sag, p * l)
		var g1 := Vector3(e, y - h * l - sag * 0.5 - (rng.randf_range(0.0, 0.3) if l < 1.0 else 0.0), p * l)
		b.quad(g0, g1, f1, f0, c)
		if l >= 1.0:
			var v := rng.randf_range(0.14, 0.2)
			b.quad(g0 - Vector3(0, v, 0), g1 - Vector3(0, v * rng.randf_range(0.8, 1.1), 0), g1, g0, c.darkened(0.1))


# ------------------------------------------------------------------ pipes, boxes, cables
static func drain(b: MB, rng: RandomNumberGenerator, x: float, y0: float, y1: float, col: Color) -> void:
	var y := y1
	b.m(MB.PAINT)
	while y > y0 + 0.05:
		var e := maxf(y0, y - rng.randf_range(0.9, 1.2))
		var o := rng.randf_range(-0.012, 0.012)
		b.tube(Vector3(x + o, e, 0.1), Vector3(x, y, 0.1), 0.062, 0.058, vary(col, rng, 0.04), 8)
		b.box(x, e + 0.02, 0.06, 0.17, 0.035, 0.13, IRON, 0.0)
		y = e


static func drain_foot(b: MB, x: float, col: Color) -> void:
	b.m(MB.PAINT)
	b.tube(Vector3(x, 0.34, 0.1), Vector3(x, 0.16, 0.17), 0.062, 0.062, col, 8)


static func funnel(b: MB, x: float, y: float, col: Color) -> void:
	b.m(MB.PAINT)
	b.tbox(x, y, 0.12, 0.16, 0.2, 0.16, 0.3, 0.26, col)


static func meter(b: MB, rng: RandomNumberGenerator, x: float, y: float, up := TOP) -> void:
	var c := vary(Color(0.46, 0.48, 0.46), rng, 0.06)
	b.m(MB.PAINT)
	b.box(x, y, 0.09, 0.44, 0.54, 0.17, c, 0.015)
	b.box(x, y + 0.04, 0.182, 0.38, 0.46, 0.015, c.lightened(0.08), 0.0)
	b.m(MB.CARD, 0.94)
	b.box(x - 0.06, y + 0.3, 0.195, 0.16, 0.12, 0.01, DARK, 0.0)
	b.m(MB.PAINT)
	b.box(x, y + 0.1, 0.195, 0.14, 0.12, 0.01, Color(0.66, 0.56, 0.14), 0.0)
	b.rod(Vector3(x + 0.12, y + 0.54, 0.05), Vector3(x + 0.12, up, 0.05), 0.04, ZINC)
	b.rod(Vector3(x - 0.1, y + 0.54, 0.04), Vector3(x - 0.1, up, 0.04), 0.022, DARK)


## Outdoor unit of an air conditioner on its bracket.
static func cooler(b: MB, rng: RandomNumberGenerator, x: float, y: float, z := 0.06) -> void:
	var c := vary(Color(0.6, 0.6, 0.56), rng, 0.05)
	b.m(MB.PAINT)
	b.box(x, y, z + 0.15, 0.8, 0.56, 0.28, c, 0.03)
	b.lathe(Vector3(x - 0.12, y + 0.28, z + 0.29), [Vector2(0.23, 0.0), Vector2(0.23, 0.02), Vector2(0.19, 0.02), Vector2(0.185, -0.005)], c.darkened(0.15), 16, Basis(Vector3.RIGHT, PI * 0.5))
	b.m(MB.RUBBER)
	b.lathe(Vector3(x - 0.12, y + 0.28, z + 0.292), [Vector2(0.19, 0.0), Vector2(0.001, 0.0)], Color(0.1, 0.1, 0.1), 14, Basis(Vector3.RIGHT, PI * 0.5))
	b.m(MB.PAINT)
	for i in 3:
		b.obox(Vector3(x - 0.12, y + 0.28, z + 0.303), Vector3(0.37, 0.016, 0.01), Vector3(0, 0, i * PI / 3.0 + 0.2), c.darkened(0.2), 0.0)
	for i in 4:
		b.box(x + 0.26, y + 0.1 + i * 0.1, z + 0.295, 0.16, 0.03, 0.012, c.darkened(0.3), 0.0)
	for s: float in [-0.28, 0.28]:
		b.rod(Vector3(x + s, y - 0.03, 0.0), Vector3(x + s, y - 0.03, z + 0.3), 0.04, IRON)
		b.rod(Vector3(x + s, y - 0.28, 0.0), Vector3(x + s, y - 0.03, z + 0.26), 0.03, IRON)
	b.m(MB.RUBBER)
	b.pipe([Vector3(x + 0.4, y + 0.14, z + 0.1), Vector3(x + 0.5, y + 0.06, z + 0.06), Vector3(x + 0.48, y - 0.2, 0.03), Vector3(x + 0.5, y - 0.5, 0.02)], 0.025, Color(0.58, 0.57, 0.52), 5)


## Goose-neck lamp over a sign.
static func goose(b: MB, x: float, y: float, col: Color, lit := 1) -> void:
	b.m(MB.PAINT)
	b.pipe([Vector3(x, y, 0.0), Vector3(x, y + 0.16, 0.08), Vector3(x, y + 0.24, 0.26), Vector3(x, y + 0.16, 0.44), Vector3(x, y + 0.06, 0.5)], 0.018, IRON, 5)
	b.lathe(Vector3(x, y - 0.05, 0.5), [Vector2(0.15, 0.0), Vector2(0.11, 0.08), Vector2(0.035, 0.13), Vector2(0.001, 0.14)], col, 12)
	b.m(MB.CARD, 0.94)
	b.ball(x, y - 0.03, 0.5, 0.05, [Color(0.3, 0.28, 0.24), mains(BULB), own(BULB), flick(BULB)][lit])


## Square duct from a kitchen, up the wall.
static func duct(b: MB, rng: RandomNumberGenerator, x: float, y0: float, y1: float, cap := true) -> void:
	var y := y0
	while y < y1 - 0.02:
		var e := minf(y1, y + 0.85)
		b.m(MB.PAINT, 0.6, 0.3)
		b.box(x, y, 0.13, 0.26, e - y - 0.015, 0.24, vary(Color(0.5, 0.51, 0.5), rng, 0.04), 0.01)
		b.box(x, e - 0.04, 0.13, 0.3, 0.035, 0.27, Color(0.4, 0.4, 0.4), 0.0)
		y = e
	if cap:
		b.box(x, y1, 0.13, 0.2, 0.1, 0.18, IRON, 0.0)
		b.box(x, y1 + 0.1, 0.13, 0.4, 0.04, 0.4, Color(0.46, 0.46, 0.45), 0.0)


## Yellow gas pipe on brackets: along the wall at y, with bends around doors (pts in x, y).
static func gas(b: MB, pts: Array, col := GAS, z := 0.11, r := 0.026) -> void:
	b.m(MB.PAINT)
	for i in pts.size() - 1:
		var p := Vector3(pts[i].x, pts[i].y, z)
		var q := Vector3(pts[i + 1].x, pts[i + 1].y, z)
		b.tube(p, q, r, r, col, 7)
		b.ball(q.x, q.y, q.z, r * 1.25, col)
		var k := int(p.distance_to(q) / 1.8)
		for j in k:
			var o := p.lerp(q, (j + 0.5) / k)
			b.box(o.x, o.y - 0.02, z * 0.5, 0.03, 0.04, z, IRON, 0.0)


## Cables stapled along the wall from x0 to x1: n of them, hanging through between the clips.
static func cables(b: MB, rng: RandomNumberGenerator, x0: float, x1: float, y: float, cnt: int, z := 0.04) -> void:
	b.m(MB.RUBBER)
	var k := maxi(1, int((x1 - x0) / 1.4))
	for i in k:
		var a := lerpf(x0, x1, float(i) / k)
		var e := lerpf(x0, x1, float(i + 1) / k)
		for j in cnt:
			var d := rng.randf_range(0.02, 0.07) + (rng.randf_range(0.1, 0.3) if rng.randf() < 0.12 else 0.0)
			var yy := y - j * 0.035
			b.rod(Vector3(a, yy, z), Vector3((a + e) * 0.5, yy - d, z + 0.02 * j), 0.018, DARK)
			b.rod(Vector3((a + e) * 0.5, yy - d, z + 0.02 * j), Vector3(e, yy, z), 0.018, DARK)
		b.box(a, y - cnt * 0.035, z * 0.6, 0.04, cnt * 0.035 + 0.05, 0.05, ZINC, 0.0)


## Insulators on an iron arm, where the wires from the pole arrive. Returns their place (in the frame of the front).
static func bracket(b: MB, x: float, y: float, arm := 0.34) -> Vector3:
	b.m(MB.PAINT)
	b.rod(Vector3(x - 0.3, y, 0.0), Vector3(x - 0.3, y, arm), 0.04, IRON)
	b.rod(Vector3(x + 0.3, y, 0.0), Vector3(x + 0.3, y, arm), 0.04, IRON)
	b.rod(Vector3(x - 0.42, y, arm), Vector3(x + 0.42, y, arm), 0.05, IRON)
	b.m(MB.CARD, 0.8)
	for s: float in [-0.34, 0.0, 0.34]:
		b.cyl(x + s, y + 0.02, arm, 0.035, 0.045, 0.12, Color(0.6, 0.6, 0.56))
	b.m(MB.PAINT)
	b.box(x + 0.02, y - 0.5, 0.07, 0.24, 0.3, 0.13, ZINC)
	return Vector3(x, y + 0.12, arm)


## Loudspeaker.
static func horn(b: MB, p: Vector3, yaw: float, col := Color(0.5, 0.52, 0.5)) -> void:
	var bs := Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, PI * 0.5 + 0.12)
	b.m(MB.PAINT)
	b.lathe(p, [Vector2(0.06, -0.1), Vector2(0.07, 0.04), Vector2(0.11, 0.2), Vector2(0.26, 0.42), Vector2(0.27, 0.43), Vector2(0.24, 0.42), Vector2(0.06, 0.18), Vector2(0.001, 0.16)], col, 14, bs)


# ------------------------------------------------------------------ signs
## Colours that go together: [board, frame, letters]
const SIGNS := [
	[Color(0.16, 0.3, 0.46), Color(0.62, 0.6, 0.54), Color(0.8, 0.78, 0.7)],
	[Color(0.5, 0.13, 0.1), Color(0.62, 0.5, 0.24), Color(0.82, 0.68, 0.3)],
	[Color(0.2, 0.36, 0.25), Color(0.6, 0.58, 0.5), Color(0.8, 0.78, 0.68)],
	[Color(0.66, 0.5, 0.18), Color(0.3, 0.2, 0.14), Color(0.36, 0.1, 0.08)],
	[Color(0.62, 0.6, 0.52), Color(0.3, 0.32, 0.34), Color(0.46, 0.1, 0.08)],
	[Color(0.14, 0.14, 0.15), Color(0.4, 0.4, 0.4), Color(0.78, 0.6, 0.24)],
]


## Board with a frame and letters cut from plywood: x0..x1 at y, h high. gone: letters that fell off (their shade stays).
static func board(b: MB, rng: RandomNumberGenerator, txt: String, x0: float, x1: float, y: float, h: float, cols: Array, gone: Array = [], lamps := 0) -> void:
	var m := (x0 + x1) * 0.5
	var w := x1 - x0
	var k := maxi(1, int(round(w / 1.5)))
	b.m(MB.PAINT)
	for i in k:                                               # sheets side by side, one of them replaced
		var a := x0 + w * i / k
		var c: Color = vary(cols[0], rng, 0.025)
		if rng.randf() < 0.1 and txt.length() < k:
			c = Color(0.46, 0.4, 0.32)
		b.box(a + w / k * 0.5, y, 0.1, w / k - 0.015, h, 0.06, c, 0.0)
	for s: float in [y - 0.05, y + h]:
		b.box(m, s, 0.11, w + 0.12, 0.06, 0.12, cols[1])
	for s: float in [x0 - 0.03, x1 + 0.03]:
		b.box(s, y - 0.05, 0.11, 0.07, h + 0.11, 0.12, cols[1])
	for i in maxi(2, k):
		var x := lerpf(x0 + 0.3, x1 - 0.3, float(i) / maxi(1, maxi(2, k) - 1))
		b.rod(Vector3(x, y + h * 0.5, 0.0), Vector3(x, y + h * 0.5, 0.1), 0.05, IRON)
	var lh := minf(h * 0.74, (w - 0.3) / Glyphs3D.width(txt))
	b.m(MB.PAINT)
	Glyphs3D.write(b, txt, Vector3(m, y + (h - lh) * 0.5, 0.135), lh, 0.035, cols[2], 1.15, gone)
	for i: int in gone:                                       # the paint under a lost letter kept its colour
		var gx := m - Glyphs3D.width(txt) * lh * 0.5 + i * 1.18 * lh
		if i < txt.length():
			Glyphs3D.letter(b, txt[i], Vector3(gx, y + (h - lh) * 0.5, 0.128), lh, 0.004, (cols[0] as Color).darkened(0.35), 1.1)
	for i in lamps:
		goose(b, lerpf(x0, x1, (i + 0.5) / lamps), y + h + 0.06, (cols[0] as Color).darkened(0.1), pick(rng, [1, 1, 1, 0, 3]))


## Box of milk glass with tubes inside: whole panels glow while the town has power; one is broken.
static func lightbox(b: MB, rng: RandomNumberGenerator, txt: String, x0: float, x1: float, y: float, h: float, cols: Array, hurt := -1, batt := false) -> void:
	var w := x1 - x0
	var d := 0.2
	var m := (x0 + x1) * 0.5
	b.m(MB.PAINT)
	b.box(m, y - 0.05, d * 0.5, w + 0.1, 0.06, d + 0.04, ZINC)
	b.box(m, y + h, d * 0.5, w + 0.1, 0.06, d + 0.06, ZINC)
	for s: float in [x0 - 0.02, x1 + 0.02]:
		b.box(s, y, d * 0.5, 0.06, h, d + 0.04, ZINC)
	b.box(m, y, 0.02, w, h, 0.03, Color(0.3, 0.3, 0.3), 0.0)
	var k := txt.length()
	var face: Color = cols[0]
	for i in k:
		var a := x0 + w * i / k
		var e := a + w / k
		if i == hurt:
			b.m(MB.PAINT)
			for t: float in [0.3, 0.7]:
				b.tube(Vector3(a + 0.05, y + h * t, 0.09), Vector3(e - 0.05, y + h * t, 0.09), 0.02, 0.02, flick(Color(0.86, 0.95, 1.0)), 6)
			b.m(MB.CARD, 0.5)                                    # what is left of the panel
			b.quad(Vector3(a, y, d), Vector3(e, y, d), Vector3(e, y + h * 0.3, d), Vector3(a, y + h * 0.55, d), face)
			continue
		b.m(MB.CARD, 0.5)
		var fc := vary(face, rng, 0.02)
		b.quad(Vector3(a + 0.008, y, d), Vector3(e - 0.008, y, d), Vector3(e - 0.008, y + h, d), Vector3(a + 0.008, y + h, d), own(fc) if batt else mains(fc), Vector3(m, y, -3))
		var lh := minf(h * 0.78, w / k * 0.86)
		b.m(MB.PAINT)
		var ink: Color = cols[2]
		if ink.get_luminance() > face.get_luminance():           # light letters on a dark board shine as well
			ink = own(ink) if batt else mains(ink)
		Glyphs3D.letter(b, txt[i], Vector3((a + e) * 0.5 - lh * 0.5, y + (h - lh) * 0.5, d + 0.004), lh, 0.014, ink, 1.15)


## Single letters on two rails. Every one of them has had its own fate: hang: the one that came off its upper bolt.
static func letters(b: MB, rng: RandomNumberGenerator, txt: String, m: float, y: float, h: float, col: Color, z := 0.12, gone := -1, hang := -1, glow := 0, rails := true) -> void:
	var w := Glyphs3D.width(txt) * h
	if rails:
		b.m(MB.PAINT)
		for t: float in [0.2, 0.8]:
			b.box(m, y + h * t, z - 0.05, w + 0.2, 0.05, 0.04, IRON, 0.0)
	var x := m - w * 0.5
	var f := b.xf
	for i in txt.length():
		if i != gone:
			b.m(MB.PAINT)
			var c := vary(col, rng, 0.03)
			if glow > 0:
				c = [c, mains(col), own(col), flick(col)][3 if rng.randf() < 0.15 and glow == 1 else glow]
			if i == hang:
				b.xf = f * Transform3D(Basis(Vector3(0, 0, 1), -0.34), Vector3(x + h * 0.1, y - h * 0.16, z))
				Glyphs3D.letter(b, txt[i], Vector3.ZERO, h, 0.07, c, 1.2)
				b.xf = f
			else:
				Glyphs3D.letter(b, txt[i], Vector3(x, y + rng.randf_range(-0.015, 0.015), z), h, 0.07, c, 1.2)
		x += (0.78 if txt[i].is_valid_int() else 1.18) * h


## Narrow sign on brackets that stands out from the wall: one reads it from both sides, letters from above to below.
static func blade(b: MB, rng: RandomNumberGenerator, txt: String, x: float, y: float, cols: Array, lh := 0.42, glow := 0) -> void:
	var h := txt.length() * lh * 1.14 + 0.18
	var w := lh + 0.2
	var z := 0.18 + w * 0.5
	b.m(MB.PAINT)
	b.box(x, y, z, 0.13, h, w, cols[0])
	b.box(x, y - 0.04, z, 0.16, 0.05, w + 0.05, cols[1])
	b.box(x, y + h, z, 0.16, 0.05, w + 0.05, cols[1])
	for t: float in [0.16, 0.84]:
		b.rod(Vector3(x, y + h * t, 0.0), Vector3(x, y + h * t, 0.2), 0.05, IRON)
	var f := b.xf
	for s: float in [-1.0, 1.0]:
		b.xf = f * Transform3D(Basis(Vector3.UP, s * PI * 0.5), Vector3(x + s * 0.068, 0, z))
		var c: Color = cols[2]
		if glow > 0:
			c = [c, mains(c), own(c), flick(c)][glow]
		Glyphs3D.column(b, txt, Vector3(0, y + h - 0.1, 0), lh, 0.02, c, 1.1)
	b.xf = f


## Neon: bent tubes on a dark board.
static func neon(b: MB, txt: String, m: float, y: float, h: float, col: Color, mode := 1, z := 0.16) -> void:
	var w := Glyphs3D.width(txt) * h
	b.m(MB.PAINT)
	b.box(m, y - 0.1, z - 0.07, w + 0.24, h + 0.2, 0.05, Color(0.12, 0.12, 0.13))
	var x := m - w * 0.5
	b.m(MB.CARD, 0.5)
	for i in txt.length():
		var c: Color = [col, mains(col), own(col), flick(col)][mode]
		for s: Array in Glyphs3D.strokes(txt[i]):
			for k in s.size() - 1:
				b.tube(Vector3(x + s[k].x * h, y + s[k].y * h, z), Vector3(x + s[k + 1].x * h, y + s[k + 1].y * h, z), 0.022, 0.022, c, 5, Color(0, 0, 0, 0), false)
		x += 1.18 * h


## A cloth with a slogan, tied at its corners: x0..x1 at y, h high. It hangs through a little; one corner may be loose.
static func banner(b: MB, rng: RandomNumberGenerator, txt: String, x0: float, x1: float, y: float, h: float, col := Color(0.5, 0.12, 0.1), ink := Color(0.8, 0.77, 0.68), z := 0.06) -> void:
	var k := maxi(6, int((x1 - x0) / 0.5))
	var sag := rng.randf_range(0.04, 0.14)
	var tired := rng.randf() < 0.4
	var at := func(t: float, v: float) -> Vector3:
		var d := sag * 4.0 * t * (1.0 - t) + (0.34 * smoothstep(0.82, 1.0, t) * v if tired else 0.0)
		return Vector3(lerpf(x0, x1, t), y + h * v - d, z + 0.03 * sin(t * 19.0 + x0) + 0.02 * sin(t * 41.0))
	for i in k:
		var t0 := float(i) / k
		var t1 := float(i + 1) / k
		b.m(MB.FABRIC)
		b.quad(at.call(t0, 0.0), at.call(t1, 0.0), at.call(t1, 1.0), at.call(t0, 1.0), col.darkened(0.07 * (i % 2)), Vector3((x0 + x1) * 0.5, y, z - 4.0))
	b.m(MB.RUBBER)
	for s: float in [0.0, 1.0]:
		for v: float in [0.0, 1.0]:
			if tired and s > 0.5 and v > 0.5:
				continue
			var p: Vector3 = at.call(s, v)
			b.rod(p, p + Vector3(0.22 * (s * 2.0 - 1.0), 0.1 * (v * 2.0 - 1.0), -z + 0.01), 0.014, WHITE)
	var n := txt.length()
	var lh := minf(h * 0.66, (x1 - x0 - 0.5) / Glyphs3D.width(txt))
	b.m(MB.CARD)
	for i in n:
		var t := 0.5 + (i - (n - 1) * 0.5) * 1.18 * lh / (x1 - x0)
		var p: Vector3 = at.call(t, 0.5)
		Glyphs3D.letter(b, txt[i], Vector3(p.x - lh * 0.5, p.y - lh * 0.5, p.z + 0.02), lh, 0.006, ink, 1.15)


## Hoarding on two lattice legs: sheets on a frame, one of them gone. Its face lies on z; x0..x1, from y, h high. The picture
## comes from the marks' atlas (Houses3D._bill).
static func hoarding(b: MB, rng: RandomNumberGenerator, x0: float, x1: float, y: float, h: float, z: float, foot: float, col: Color, gone := -1) -> void:
	var w := x1 - x0
	var k := maxi(3, int(round(w / 1.25)))
	b.m(MB.PAINT)
	for i in k:
		if i == gone:
			continue
		for j in 2:
			b.box(x0 + w * (i + 0.5) / k, y + h * j * 0.5, z - 0.03, w / k - 0.012, h * 0.5 - 0.012, 0.03, vary(col, rng, 0.02), 0.0)
	for t: float in [0.0, 0.5, 1.0]:
		b.box((x0 + x1) * 0.5, y + h * t - 0.04, z - 0.09, w + 0.1, 0.07, 0.07, IRON, 0.0)
	b.m(MB.RUST)
	b.box((x0 + x1) * 0.5, y + h, z - 0.02, w + 0.14, 0.07, 0.1, RUSTY, 0.0)
	b.box((x0 + x1) * 0.5, y - 0.07, z - 0.02, w + 0.14, 0.07, 0.1, RUSTY, 0.0)
	for s: float in [x0 - 0.04, x1 + 0.04]:
		b.box(s, y, z - 0.02, 0.07, h, 0.1, RUSTY, 0.0)
	var legs := maxi(2, int(w / 1.9) + 1)
	for i in legs:
		var x := lerpf(x0 + 0.2, x1 - 0.2, float(i) / (legs - 1))
		b.m(MB.PAINT)
		b.rod(Vector3(x, foot, z - 0.12), Vector3(x, y + h, z - 0.12), 0.07, IRON)
		b.rod(Vector3(x, foot, z - 1.15), Vector3(x, y + h * 0.75, z - 0.14), 0.06, IRON)
		b.rod(Vector3(x, foot + (y - foot) * 0.5, z - 0.12), Vector3(x, foot + 0.1, z - 1.05), 0.04, IRON)
		if i > 0:
			var q := lerpf(x0 + 0.2, x1 - 0.2, float(i - 1) / (legs - 1))
			b.rod(Vector3(q, foot + 0.1, z - 0.12), Vector3(x, y, z - 0.12), 0.035, IRON)


## What still lies in a shop window: on the sill behind the glass, low enough to look over.
static func goods(b: MB, rng: RandomNumberGenerator, x0: float, x1: float) -> void:
	var x := x0 + 0.1
	var kind := rng.randi() % 4
	b.m(MB.WOOD)
	b.box((x0 + x1) * 0.5, LO, -0.3, x1 - x0 - 0.04, 0.03, 0.5, vary(Color(0.46, 0.4, 0.32), rng))
	while x < x1 - 0.1:
		var z := rng.randf_range(-0.42, -0.14)
		match (kind if rng.randf() < 0.75 else rng.randi() % 4):
			0:                                                   # bottles
				b.m(MB.CARD, 0.94)
				var c: Color = pick(rng, [Color(0.1, 0.2, 0.12), Color(0.2, 0.12, 0.06), Color(0.3, 0.36, 0.36)])
				b.lathe(Vector3(x, LO + 0.03, z), [Vector2(0.04, 0.0), Vector2(0.042, 0.15), Vector2(0.015, 0.21), Vector2(0.015, 0.27), Vector2(0.001, 0.272)], c, 8)
				b.m(MB.CARD)
				b.box(x, LO + 0.07, z + 0.042, 0.05, 0.07, 0.006, vary(Color(0.7, 0.66, 0.54), rng), 0.0)
				x += rng.randf_range(0.1, 0.2)
			1:                                                   # tins, some of them on top of each other
				for i in 1 + rng.randi() % 3:
					b.m(MB.PAINT)
					b.cyl(x, LO + 0.03 + i * 0.11, z, 0.045, 0.045, 0.105, vary(pick(rng, [Color(0.5, 0.14, 0.1), Color(0.18, 0.34, 0.44), Color(0.6, 0.5, 0.2)]), rng), 9)
				x += rng.randf_range(0.11, 0.2)
			2:                                                   # cartons
				b.m(MB.CARD)
				b.rbox(x + 0.06, LO + 0.03, z, rng.randf_range(0.14, 0.24), rng.randf_range(0.1, 0.26), 0.14, rng.randf_range(-0.4, 0.4), vary(pick(rng, [Color(0.6, 0.5, 0.36), Color(0.5, 0.2, 0.16), Color(0.36, 0.44, 0.4)]), rng), 0.0)
				x += rng.randf_range(0.24, 0.36)
			_:                                                   # price tags, dead flies, a cup
				b.m(MB.CARD)
				b.obox(Vector3(x, LO + 0.07, z + 0.1), Vector3(0.1, 0.07, 0.006), Vector3(-0.4, 0.2, 0), Color(0.68, 0.64, 0.54), 0.0)
				x += rng.randf_range(0.2, 0.4)


## Enamelled plate with a warning: yellow with a black rim, or white and red. txt: up to four characters.
static func plate(b: MB, rng: RandomNumberGenerator, txt: String, x: float, y: float, h := 0.34, warn := true, z := 0.012) -> void:
	var w := Glyphs3D.width(txt) * h * 0.62 + 0.16
	var roll := rng.randf_range(-0.05, 0.05) if rng.randf() < 0.8 else rng.randf_range(-0.3, 0.3)
	var f := b.xf
	b.xf = f * Transform3D(Basis(Vector3(0, 0, 1), roll), Vector3(x, y, z))
	b.m(MB.PAINT)
	b.box(0, 0, 0, w, h, 0.014, Color(0.16, 0.15, 0.14) if warn else Color(0.5, 0.12, 0.1), 0.0)
	b.box(0, 0.025, 0.006, w - 0.05, h - 0.05, 0.012, Color(0.68, 0.54, 0.14) if warn else Color(0.68, 0.66, 0.6), 0.0)
	Glyphs3D.write(b, txt, Vector3(0, h * 0.19, 0.012), h * 0.62, 0.004, Color(0.12, 0.11, 0.1) if warn else Color(0.46, 0.1, 0.08), 1.0)
	b.xf = f


## Bent pipe at the edge of a roof through which the wires enter a house, with its insulators. Returns where they arrive.
static func mast(b: MB, x: float, y0: float, y1: float, z := 0.1, out := 0.0) -> Vector3:
	b.m(MB.PAINT)
	b.pipe([Vector3(x, y0, z), Vector3(x, lerpf(y0, y1, 0.45), z + out), Vector3(x, y1, z + out), Vector3(x + 0.08, y1 + 0.12, z + out + 0.08), Vector3(x + 0.12, y1 + 0.04, z + out + 0.16)], 0.035, ZINC, 6)
	b.rod(Vector3(x - 0.4, y1 - 0.24, z + out), Vector3(x + 0.4, y1 - 0.24, z + out), 0.05, IRON)
	b.m(MB.CARD, 0.8)
	for s: float in [-0.34, 0.0, 0.34]:
		b.cyl(x + s, y1 - 0.2, z + out + 0.02, 0.035, 0.045, 0.12, Color(0.6, 0.6, 0.56))
	b.m(MB.RUBBER)
	for s: float in [-0.34, 0.34]:
		b.pipe([Vector3(x + s, y1 - 0.1, z + out + 0.02), Vector3(x + s * 0.7, y1 - 0.34, z + out + 0.16), Vector3(x + 0.1, y1 - 0.12, z + out + 0.2), Vector3(x + 0.12, y1 + 0.04, z + out + 0.16)], 0.012, DARK, 4)
	return Vector3(x, y1 - 0.08, z + out + 0.04)
