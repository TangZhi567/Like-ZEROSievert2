class_name Roof3D
extends RefCounted
## Roofs and what stands on them. The camera looks down from the south-east, so it sees the southern and the eastern
## slope and whatever lies flat. A point of height h hides the ground 0.66 * h further north and west: what rises from a
## house by RISE m with every metre from its north and west walls hides nothing that those walls do not hide already.

const RISE := 1.5
const BASE := Walls3D.H

## Coverings: how big a piece is (m), its layer, the colours it comes in, and the colours of what it was mended with.
const KINDS := {
	"corr": [1.0, 1.9, MB.CORR, [Color(0.55, 0.56, 0.57), Color(0.5, 0.5, 0.5), Color(0.6, 0.6, 0.6)], [Color(0.52, 0.34, 0.26), Color(0.36, 0.46, 0.42), Color(0.36, 0.42, 0.52), Color(0.66, 0.62, 0.5)]],
	"red": [1.0, 1.9, MB.CORR, [Color(0.56, 0.3, 0.24), Color(0.5, 0.27, 0.22), Color(0.6, 0.34, 0.27)], [Color(0.55, 0.56, 0.57), Color(0.4, 0.4, 0.4), Color(0.34, 0.44, 0.38)]],
	"green": [1.0, 1.9, MB.CORR, [Color(0.3, 0.44, 0.36), Color(0.27, 0.4, 0.33), Color(0.34, 0.47, 0.38)], [Color(0.55, 0.56, 0.57), Color(0.52, 0.32, 0.25), Color(0.6, 0.58, 0.5)]],
	"blue": [1.0, 1.9, MB.CORR, [Color(0.3, 0.42, 0.54), Color(0.27, 0.38, 0.5), Color(0.34, 0.46, 0.57)], [Color(0.55, 0.56, 0.57), Color(0.5, 0.3, 0.24)]],
	"slate": [1.08, 1.5, MB.CORR, [Color(0.62, 0.64, 0.6), Color(0.56, 0.58, 0.55), Color(0.5, 0.53, 0.48)], [Color(0.42, 0.42, 0.4), Color(0.55, 0.4, 0.32)]],
	"tin": [0.8, 2.6, MB.PAINT, [Color(0.36, 0.2, 0.16), Color(0.4, 0.23, 0.18), Color(0.33, 0.19, 0.16)], [Color(0.5, 0.5, 0.48), Color(0.3, 0.36, 0.32)]],
	"board": [0.34, 1.5, MB.WOOD, [Color(0.36, 0.31, 0.26), Color(0.42, 0.37, 0.31), Color(0.31, 0.27, 0.23)], [Color(0.5, 0.44, 0.36), Color(0.28, 0.3, 0.22)]],
	"tar": [1.05, 4.5, MB.ASPHALT, [Color(0.62, 0.62, 0.62), Color(0.54, 0.54, 0.55), Color(0.7, 0.68, 0.66)], [Color(0.5, 0.56, 0.5), Color(0.78, 0.76, 0.72)]],
}


## A flat roof to put things on: r is free, whatever was put down is taken.
class Deck:
	var r: Rect2
	var y := 0.0
	var nw := Vector2.ZERO          # the north-west corner of the house
	var taken: Array = []

	func _init(r_: Rect2, y_: float, nw_: Vector2) -> void:
		r = r_
		y = y_
		nw = nw_

	## Middle of a free place w x d for something h high, or INF.
	func spot(rng: RandomNumberGenerator, w: float, d: float, h := 0.0, gap := 0.25) -> Vector3:
		if r.size.x < w or r.size.y < d:
			return Vector3.INF
		for t in 30:
			var q := Rect2(rng.randf_range(r.position.x, r.end.x - w), rng.randf_range(r.position.y, r.end.y - d), w, d)
			if y + h > BASE + RISE * minf(q.position.x - nw.x, q.position.y - nw.y) + 0.25:
				continue
			var ok := true
			for k: Rect2 in taken:
				if k.intersects(q.grow(gap)):
					ok = false
					break
			if ok:
				taken.append(q)
				return Vector3(q.get_center().x, y, q.get_center().y)
		return Vector3.INF


static func _v(c: Color, rng: RandomNumberGenerator, k := 0.04) -> Color:
	return Facade3D.vary(c, rng, k)


# ------------------------------------------------------------------ sheets
## Sheets on a slope: o its lower left corner, u along the eaves, v up the slope, n away from it (unit vectors), w x l its
## size. left: how far in the slope begins at its foot and at its top. holes: share of missing sheets. sag: how far the
## middle of the top hangs through.
static func sheets(b: MB, rng: RandomNumberGenerator, o: Vector3, u: Vector3, v: Vector3, n: Vector3, w: float, l: float, kind: String, left := Vector2.ZERO, holes := 0.0, sag := 0.0, odd := 0.12) -> void:
	var kd: Array = KINDS[kind]
	var rows := maxi(1, int(round(l / float(kd[1]))))
	var cols := maxi(1, int(round(w / float(kd[0]))))
	var rl := l / rows
	var cw := w / cols
	var th := 0.035 if kind == "board" else 0.018
	var gaps: Array = []
	if holes > 0.0:
		for i in maxi(1, int(holes * w * l / 9.0)):
			gaps.append(Vector3(rng.randf_range(0.1, 0.9) * w, rng.randf_range(0.25, 0.95) * l, rng.randf_range(0.8, 1.7) * (0.7 + holes)))
	var at := func(x: float, t: float, h: float) -> Vector3:
		return o + u * x + v * t + n * h - Vector3(0, sag * sin(PI * clampf(x / w, 0.0, 1.0)) * t / l, 0)
	for j in rows:
		for i in cols:
			var x0 := i * cw - 0.02
			var x1 := (i + 1) * cw + 0.03
			var t0 := j * rl - 0.1
			var t1 := (j + 1) * rl
			if kind == "board" or kind == "tin":
				t0 += rng.randf_range(-0.05, 0.05)
			if j == 0:
				t0 = rng.randf_range(-0.04, 0.03)
			var mid := Vector2((x0 + x1) * 0.5, (t0 + t1) * 0.5)
			var gone := false
			for g: Vector3 in gaps:
				if mid.distance_to(Vector2(g.x, g.y)) < g.z:
					gone = true
			if gone or rng.randf() < holes * 0.18:
				continue
			var a0 := maxf(x0, lerpf(left.x, left.y, t0 / l))
			var a1 := maxf(x0, lerpf(left.x, left.y, t1 / l))
			if a0 >= x1 - 0.03:
				continue
			a1 = minf(a1, x1 - 0.01)
			var c: Color = Facade3D.pick(rng, kd[3] if rng.randf() > odd else kd[4])
			c = _v(c, rng, 0.04)
			var lift := 0.03 + rng.randf_range(0.0, 0.015)
			var cor := 0.0
			var slip := 0.0
			var r := rng.randf()
			if r < 0.07:
				cor = rng.randf_range(0.06, 0.2)                  # a corner the wind has bent up
			elif r < 0.11 and j > 0:
				slip = rng.randf_range(0.15, 0.45)                # off its nails
			b.m(kd[2])
			if kind == "tin":
				b.m(MB.PAINT, 0.55)
			elif rng.randf() < 0.05 and kd[2] == MB.CORR:
				b.m(MB.RUST)
				c = _v(Color(0.5, 0.5, 0.5), rng, 0.06)
			var tw := rng.randf_range(-0.02, 0.02)
			var p := [at.call(a1, t1 - slip + tw, 0.0), at.call(x1, t1 - slip - tw, 0.0), at.call(x1, t0 - slip - tw, lift + (cor if i % 2 else 0.0)), at.call(a0, t0 - slip + tw, lift + (0.0 if i % 2 else cor))]
			b.hexa([p[0], p[1], p[2], p[3], p[0] + n * th, p[1] + n * th, p[2] + n * th, p[3] + n * th], c, 0.0)
			if kind == "tin":
				b.rod(at.call(x1 - 0.03, t0, lift + 0.02), at.call(x1 - 0.03, t1, 0.03), 0.04, c.darkened(0.1))


## What somebody nailed and threw over the holes later.
static func mend(b: MB, rng: RandomNumberGenerator, o: Vector3, u: Vector3, v: Vector3, n: Vector3, w: float, l: float, cnt: int, snow := false) -> void:
	for i in cnt:
		var x := rng.randf_range(0.8, maxf(0.9, w - 1.6))
		var t := rng.randf_range(0.4, maxf(0.5, l - 1.6))
		var a := rng.randf_range(-0.25, 0.25)
		var uu := u * cos(a) + v * sin(a)
		var vv := v * cos(a) - u * sin(a)
		var p := o + u * x + v * t + n * (0.07 + i * 0.006)
		match rng.randi() % 4:
			0:
				var c := _v(Facade3D.pick(rng, [Color(0.24, 0.36, 0.5), Color(0.3, 0.4, 0.28), Color(0.56, 0.5, 0.36)]), rng)
				tarp(b, rng, p, uu, vv, n, rng.randf_range(1.6, 2.6), rng.randf_range(1.3, 2.1), c)
			1:
				b.m(MB.WOOD)
				for k in 4:
					var q := p + vv * k * 0.3
					b.hexa([q, q + uu * 1.5, q + uu * 1.5 + vv * 0.24, q + vv * 0.24, q + n * 0.035, q + uu * 1.5 + n * 0.035, q + uu * 1.5 + vv * 0.24 + n * 0.035, q + vv * 0.24 + n * 0.035], _v(Facade3D.OLD_WOOD, rng, 0.06), 0.0)
			2:
				var c := _v(Facade3D.pick(rng, [Color(0.56, 0.32, 0.25), Color(0.3, 0.42, 0.52), Color(0.6, 0.6, 0.58), Color(0.62, 0.54, 0.3)]), rng)
				var ww := rng.randf_range(1.0, 2.0)
				var ll := rng.randf_range(0.9, 1.5)
				b.m(MB.CORR)
				b.hexa([p + vv * ll, p + uu * ww + vv * ll, p + uu * ww, p, p + vv * ll + n * 0.02, p + uu * ww + vv * ll + n * 0.02, p + uu * ww + n * 0.02, p + n * 0.02], c, 0.0)
				tyre(b, p + uu * ww * 0.5 + vv * ll * 0.5 + n * 0.02, n)
			_:
				b.m(MB.ASPHALT)
				var ww := rng.randf_range(0.9, 1.8)
				b.hexa([p + vv * 1.1, p + uu * ww + vv * 1.1, p + uu * ww, p, p + vv * 1.1 + n * 0.015, p + uu * ww + vv * 1.1 + n * 0.015, p + uu * ww + n * 0.015, p + n * 0.015], _v(Color(0.5, 0.5, 0.5), rng, 0.1), 0.0)
				b.m(MB.WOOD)
				for s: float in [0.15, 0.95]:
					b.rod(p + vv * s + n * 0.03, p + vv * s + uu * ww + n * 0.03, 0.05, Facade3D.OLD_WOOD)


static func tyre(b: MB, p: Vector3, n := Vector3.UP, r := 0.33) -> void:
	var q := Basis(Quaternion(Vector3.UP, n)) if n.y < 0.999 else Basis.IDENTITY
	b.m(MB.RUBBER)
	b.lathe(p, [Vector2(r * 0.6, 0.0), Vector2(r, 0.03), Vector2(r, 0.16), Vector2(r * 0.6, 0.19), Vector2(r * 0.58, 0.02)], Color(0.17, 0.17, 0.17), 14, q)


## A sheet of canvas: it follows what lies under it and its rim is uneven.
static func tarp(b: MB, rng: RandomNumberGenerator, p: Vector3, u: Vector3, v: Vector3, n: Vector3, w: float, l: float, c: Color) -> void:
	b.m(MB.FABRIC, 0.6)
	var pts: Array = []
	for j in 4:
		for i in 5:
			var rim := i == 0 or i == 4 or j == 0 or j == 3
			pts.append(p + u * (w * i / 4.0 + (rng.randf_range(-0.07, 0.07) if rim else 0.0)) + v * (l * j / 3.0 + (rng.randf_range(-0.07, 0.07) if rim else 0.0))
				+ n * (0.015 if rim else rng.randf_range(0.03, 0.12)))
	for j in 3:
		for i in 4:
			b.quad(pts[j * 5 + i], pts[j * 5 + i + 1], pts[j * 5 + i + 6], pts[j * 5 + i + 5], c.darkened(0.06 * ((i + j) % 2)), p - n)
	for k in 3:
		var q: Vector3 = pts[[0, 4, 17][k]]
		if rng.randf() < 0.5:
			b.m(MB.BRICK)
			b.obox(q.lerp(p + u * w * 0.5 + v * l * 0.5, 0.18) + n * 0.1, Vector3(0.25, 0.13, 0.13), Vector3(0, rng.randf() * 3.0, 0), Color(0.55, 0.5, 0.48), 0.0)


## A roof with a ridge along x over 0..L x 0..D (in the frame b.xf), its eaves at height y. Its western end is hipped, so
## that the ridge does not hide the ground beyond. o: kind, rise, over, holes, sag, mend, gable [layer, colour], trim, hip
static func gabled(b: MB, rng: RandomNumberGenerator, L: float, D: float, y: float, o: Dictionary) -> void:
	var base := b.xf
	var over: float = o.get("over", 0.3)
	var rise: float = o.rise
	var slope := rise / (D * 0.5)
	var hip: float = o.get("hip", maxf(rise / 1.35, D * 0.2))
	var kind: String = o.kind
	var holes: float = o.get("holes", 0.0)
	var sag: float = o.get("sag", 0.06)
	var trim: Color = o.get("trim", Facade3D.OLD_WOOD)
	var ye := y - over * slope
	var run := D * 0.5 + over
	var up := rise + over * slope
	var sl := sqrt(run * run + up * up)
	var w := L + over * 2.0
	# the far slope and the hip: only their shade is ever seen
	b.m(KINDS[kind][2])
	var fc: Color = KINDS[kind][3][0]
	var r0 := Vector3(hip, y + rise, D * 0.5)
	var r1 := Vector3(L + over, y + rise, D * 0.5)
	b.quad(Vector3(-over, ye, -over), Vector3(L + over, ye, -over), r1, r0, fc)
	b.quad(Vector3(-over, ye, -over), Vector3(-over, ye, D + over), r0, r0, fc)
	# boards under the sheets
	var q0 := Vector3(-over, ye - 0.03, D + over - 0.02)
	var q1 := Vector3(L + over - 0.02, ye - 0.03, D + over - 0.02)
	if holes < 0.25:
		b.m(MB.PLANKS)
		b.quad(q0, q1, r1 - Vector3(0.02, 0.03, 0), r0 - Vector3(0, 0.03, 0), Color(0.34, 0.32, 0.3))
	else:
		b.m(MB.WOOD)
		var k := int(w / 0.95)
		for i in k + 1:
			var x := lerpf(-over + 0.05, L + over - 0.08, float(i) / k)
			var t := 1.0 if x > hip else clampf((x + over) / (hip + over), 0.05, 1.0)
			b.rod(Vector3(x, ye - 0.06, D + over), Vector3(x, ye + up * t - 0.06, D + over - run * t), 0.09, _v(Color(0.36, 0.3, 0.25), rng, 0.05), 0.13)
		for i in int(sl / 0.8):
			var t := (i + 0.5) / int(sl / 0.8)
			b.rod(Vector3(lerpf(-over, hip, t), ye + up * t, D + over - run * t), Vector3(L + over, ye + up * t, D + over - run * t), 0.05, Color(0.4, 0.34, 0.28))
	var v := Vector3(0, up, -run) / sl
	var n := Vector3(0, run, up) / sl
	var e0 := Vector3(-over, ye, D + over)
	sheets(b, rng, e0, Vector3.RIGHT, v, n, w, sl, kind, Vector2(0.0, hip + over), holes, sag, o.get("odd", 0.12))
	if o.get("mend", 0) > 0:
		mend(b, rng, e0 + Vector3.RIGHT * hip, Vector3.RIGHT, v, n, w - hip, sl, o.mend)
	# ridge and hip caps
	b.m(MB.PAINT if kind != "board" else MB.WOOD)
	var cc: Color = (KINDS[kind][3][1] as Color).darkened(0.12)
	var k := maxi(2, int((L - hip) / 2.2))
	for i in k:
		var a := lerpf(hip - 0.05, L + over, float(i) / k)
		var e := lerpf(hip - 0.05, L + over, float(i + 1) / k) + 0.06
		var ya := y + rise - sag * sin(PI * clampf((a + over) / w, 0, 1)) + 0.015 * (i % 2)
		var yb := y + rise - sag * sin(PI * clampf((e + over) / w, 0, 1)) + 0.015 * (i % 2)
		if holes > 0.3 and rng.randf() < 0.4:
			continue
		b.hexa([Vector3(a, ya - 0.07, D * 0.5 - 0.2), Vector3(e, yb - 0.07, D * 0.5 - 0.2), Vector3(e, yb - 0.07, D * 0.5 + 0.2), Vector3(a, ya - 0.07, D * 0.5 + 0.2),
			Vector3(a, ya + 0.05, D * 0.5 - 0.03), Vector3(e, yb + 0.05, D * 0.5 - 0.03), Vector3(e, yb + 0.05, D * 0.5 + 0.03), Vector3(a, ya + 0.05, D * 0.5 + 0.03)], cc, 0.0)
	b.rod(Vector3(-over, ye + 0.04, D + over), r0 + Vector3(0, 0.03, 0), 0.2, cc, 0.05)
	# rafter ends under the eaves
	b.m(MB.WOOD)
	for i in int(w / 0.9):
		var x := -over + 0.25 + i * 0.9
		b.rod(Vector3(x, ye - 0.07, D + over - 0.03), Vector3(x, ye - 0.07 + slope * over, D - 0.1), 0.08, trim.darkened(0.15), 0.1)
	# the gable: wall up to the ridge, barge boards
	var g: Array = o.get("gable", [MB.PLANKS, Color(0.5, 0.46, 0.4)])
	b.m(g[0])
	_tri(b, Vector3(L, y, D), Vector3(L, y, 0), Vector3(L, y + rise, D * 0.5), g[1])
	b.m(MB.WOOD)
	for s: float in [-1.0, 1.0]:
		var z := D * 0.5 + s * run
		b.hexa([Vector3(L + over - 0.04, ye - 0.14, z), Vector3(L + over + 0.02, ye - 0.14, z), Vector3(L + over + 0.02, y + rise - 0.14, D * 0.5), Vector3(L + over - 0.04, y + rise - 0.14, D * 0.5),
			Vector3(L + over - 0.04, ye + 0.07, z), Vector3(L + over + 0.02, ye + 0.07, z), Vector3(L + over + 0.02, y + rise + 0.07, D * 0.5), Vector3(L + over - 0.04, y + rise + 0.07, D * 0.5)], trim)
	var lit: int = o.get("lit", 0)
	if rise > 1.5:                                            # a window under the roof
		b.xf = base * Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(L + 0.01, 0, D * 0.5))
		var yy := y + rise * 0.22
		Facade3D.pane(b, rng, -0.38, 0.38, yy, yy + 0.72, trim.lightened(0.15), lit, 0.0)
		b.m(MB.WOOD)
		Facade3D.bars(b, -0.38, 0.38, yy, yy + 0.72, 0.12, 0.06, trim)
		if rise > 2.1:
			b.tbox(0, yy + 0.84, 0.03, 0.98, 0.18, 0.06, 0.1, 0.06, trim)
		b.xf = base


static func _tri(b: MB, p0: Vector3, p1: Vector3, p2: Vector3, c: Color) -> void:
	b.quad(p0, p1, p2, p2, c, (p0 + p1) * 0.5 - Vector3(3, 0, 0))


## A roof with one slope over 0..L x 0..D that rises toward the front (z = D) by rise.
static func shed(b: MB, rng: RandomNumberGenerator, L: float, D: float, y: float, o: Dictionary) -> void:
	var over: float = o.get("over", 0.25)
	var rise: float = o.rise
	var kind: String = o.kind
	var holes: float = o.get("holes", 0.0)
	var run := D + over * 2.0
	var sl := sqrt(run * run + rise * rise)
	var w := L + over * 2.0
	# sheets overlap downhill: the lower end is at the back
	var u := Vector3.LEFT
	var v := Vector3(0, rise, run) / sl
	var n := Vector3(0, run, -rise) / sl
	var e0 := Vector3(L + over, y + 0.04, -over)
	b.m(MB.PLANKS)
	var a := Vector3(-over, y + 0.01, -over)
	if holes < 0.25:
		b.quad(a, a + Vector3(w, 0, 0), a + Vector3(w, 0, 0) + v * sl, a + v * sl, Color(0.34, 0.32, 0.3))
	else:
		b.m(MB.WOOD)
		for i in int(w / 0.95) + 1:
			var x := -over + i * 0.95
			b.rod(Vector3(x, y - 0.02, -over), Vector3(x, y - 0.02, -over) + v * sl, 0.09, _v(Color(0.36, 0.3, 0.25), rng, 0.05), 0.13)
	sheets(b, rng, e0, u, v, n, w, sl, kind, Vector2.ZERO, holes, o.get("sag", 0.05), o.get("odd", 0.2))
	if o.get("mend", 0) > 0:
		mend(b, rng, e0, u, v, n, w, sl, o.mend)
	# front and side under the slope
	var g: Array = o.get("gable", [MB.PLANKS, Color(0.5, 0.46, 0.4)])
	var rs := rise * D / run
	b.m(g[0])
	b.quad(Vector3(0, y, D), Vector3(L, y, D), Vector3(L, y + rs + 0.04, D), Vector3(0, y + rs + 0.04, D), g[1], Vector3(L * 0.5, y, 0))
	b.quad(Vector3(L, y, D), Vector3(L, y, 0), Vector3(L, y + 0.04, 0), Vector3(L, y + rs + 0.04, D), g[1], Vector3(0, y, D * 0.5))
	b.quad(Vector3(0, y, D), Vector3(0, y, 0), Vector3(0, y + 0.04, 0), Vector3(0, y + rs + 0.04, D), g[1], Vector3(L, y, D * 0.5))
	b.m(MB.WOOD)
	var trim: Color = o.get("trim", Facade3D.OLD_WOOD)
	b.box(L * 0.5, y + rise * (D + over) / run - 0.12, D + over, w, 0.16, 0.05, trim)
	b.rod(Vector3(L + over, y - 0.04, -over), Vector3(L + over, y - 0.04, -over) + v * sl, 0.05, trim, 0.16)


# ------------------------------------------------------------------ flat roofs
## Tar paper in strips (or gravel, concrete slabs, sheet metal) over r (m), with patches. ink: where marks go.
static func deck(b: MB, ink: Paper3D, rng: RandomNumberGenerator, r: Rect2, y: float, kind := "tar") -> void:
	var lay := MB.ASPHALT
	var cols: Array = [Color(0.62, 0.62, 0.63), Color(0.56, 0.55, 0.55), Color(0.7, 0.69, 0.66), Color(0.52, 0.53, 0.54)]
	b.m(MB.CONCRETE)
	b.box(r.get_center().x, y - 0.1, r.get_center().y, r.size.x, 0.1, r.size.y, Color(0.4, 0.4, 0.4), 0.0)
	match kind:
		"gravel":
			b.m(MB.GRAVEL)
			b.box(r.get_center().x, y, r.get_center().y, r.size.x, 0.015, r.size.y, Color(0.46, 0.45, 0.43), 0.0)
		"slab":
			b.m(MB.CONCRETE)
			b.box(r.get_center().x, y, r.get_center().y, r.size.x, 0.015, r.size.y, Color(0.5, 0.5, 0.49), 0.0)
		_:
			var along_x := r.size.x >= r.size.y
			var ln := r.size.y if along_x else r.size.x
			var wd := r.size.x if along_x else r.size.y
			var k := maxi(1, int(round(wd / 1.15)))
			for i in k:
				var a := wd * i / k
				var t := 0.0
				while t < ln - 0.05:
					var e := minf(ln, t + rng.randf_range(2.6, 6.5))
					if ln - e < 0.8:
						e = ln
					var c: Color = _v(Facade3D.pick(rng, cols), rng, 0.05)
					if rng.randf() < 0.07:
						c = _v(Facade3D.pick(rng, [Color(0.86, 0.85, 0.82), Color(0.54, 0.6, 0.52), Color(0.66, 0.5, 0.42)]), rng, 0.03)
					var h := 0.012 + rng.randf_range(0.0, 0.016)
					b.m(lay)
					if along_x:
						b.box(r.position.x + a + wd / k * 0.5, y, r.position.y + (t + e) * 0.5, wd / k + 0.05, h, e - t + 0.06, c, 0.0)
					else:
						b.box(r.position.x + (t + e) * 0.5, y, r.position.y + a + wd / k * 0.5, e - t + 0.06, h, wd / k + 0.05, c, 0.0)
					t = e
	var area := r.size.x * r.size.y
	for i in int(area / 26.0) + 1:                              # patches
		var w := rng.randf_range(0.7, 2.0)
		var d := rng.randf_range(0.6, 1.4)
		if r.size.x < w + 0.4 or r.size.y < d + 0.4:
			continue
		b.m(lay)
		b.rbox(rng.randf_range(r.position.x + w * 0.5, r.end.x - w * 0.5), y + 0.028 + i % 4 * 0.004, rng.randf_range(r.position.y + d * 0.5, r.end.y - d * 0.5), w, 0.012, d, rng.randf_range(-0.2, 0.2), _v(Color(0.48, 0.48, 0.49), rng, 0.1), 0.0)
	if ink:
		for i in int(area / 30.0) + 1:
			var s := rng.randf_range(1.6, 3.6)
			if r.size.x > s and r.size.y > s * 0.7:
				ink.flat(Facade3D.pick(rng, Paper3D.BLOTS), Vector3(rng.randf_range(r.position.x + s * 0.5, r.end.x - s * 0.5), y + 0.05, rng.randf_range(r.position.y + s * 0.35, r.end.y - s * 0.35)), s, s * 0.7, rng.randf() * TAU,
					Color(0.1, 0.1, 0.09, rng.randf_range(0.35, 0.7)) if rng.randf() < 0.6 else Color(0.36, 0.34, 0.3, 0.5))


## Low wall around a flat roof from p to q (the outer face runs through both; out: the side it looks to), in lengths of
## about a metre and a half, each weathered in its own way. cap: colour of the sheet metal on top, or concrete slabs.
static func parapet(b: MB, rng: RandomNumberGenerator, p: Vector2, q: Vector2, out: Vector2, y: float, h: float, lay: int, col: Color, cap: Color, hurt := 0.06, metal := true) -> void:
	var ln := p.distance_to(q)
	var k := maxi(1, int(round(ln / 1.6)))
	var d := (q - p) / ln
	var th := 0.2
	for i in k:
		var a := p + d * ln * i / k
		var e := p + d * ln * (i + 1) / k
		var hh := h
		if rng.randf() < hurt:
			hh = h * rng.randf_range(0.25, 0.8)
		var m := (a + e) * 0.5 - out * th * 0.5
		var sx := absf(e.x - a.x) + (th if absf(d.y) > 0.5 else 0.0)
		var sz := absf(e.y - a.y) + (th if absf(d.x) > 0.5 else 0.0)
		b.m(lay)
		b.box(m.x, y, m.y, sx, hh, sz, _v(col, rng, 0.015), 0.0)
		if hh < h:
			if rng.randf() < 0.5:
				b.m(MB.BRICK)
				b.obox(Vector3(m.x, y + 0.1, m.y) - Vector3(out.x, 0, out.y) * 0.4, Vector3(0.25, 0.12, 0.13), Vector3(0, rng.randf() * 3.0, 0), Color(0.52, 0.48, 0.46), 0.0)
			continue
		if rng.randf() < 0.05:
			continue
		b.m(MB.PAINT if metal else MB.CONCRETE)
		var tilt := rng.randf_range(-0.012, 0.012) if rng.randf() < 0.85 else rng.randf_range(-0.06, 0.06)
		b.obox(Vector3(m.x, y + hh + (0.015 if metal else 0.035), m.y), Vector3(sx + (0.012 if absf(d.x) > 0.5 else 0.1), 0.03 if metal else 0.07, sz + (0.012 if absf(d.y) > 0.5 else 0.1)),
			Vector3(tilt if absf(d.y) > 0.5 else 0.0, 0, tilt if absf(d.x) > 0.5 else 0.0), _v(cap, rng, 0.03), 0.0 if metal else 0.012)


# ------------------------------------------------------------------ things on roofs
static func chimney(b: MB, rng: RandomNumberGenerator, x: float, y: float, z: float, h: float, w := 0.55, d := 0.55, white := false) -> void:
	b.m(Facade3D.RENDER if white else MB.BRICK)
	var c := _v(Color(0.56, 0.55, 0.52) if white else Color(0.52, 0.48, 0.45), rng)
	b.box(x, y, z, w, h, d, c, 0.008)
	b.box(x, y + h, z, w + 0.1, 0.08, d + 0.1, c.darkened(0.06), 0.008)
	b.box(x, y + h + 0.08, z, w + 0.02, 0.1, d + 0.02, c, 0.008)
	b.m(MB.RUBBER)
	b.box(x, y + h + 0.16, z, w - 0.2, 0.03, d - 0.2, Color(0.06, 0.06, 0.06), 0.0)
	if rng.randf() < 0.55:                                     # a little roof against the rain
		b.m(MB.PAINT)
		for s in 4:
			b.rod(Vector3(x + (s % 2 * 2 - 1) * (w * 0.5 - 0.06), y + h + 0.16, z + (s / 2 * 2 - 1) * (d * 0.5 - 0.06)), Vector3(x + (s % 2 * 2 - 1) * (w * 0.5 - 0.06), y + h + 0.42, z + (s / 2 * 2 - 1) * (d * 0.5 - 0.06)), 0.025, Facade3D.IRON)
		b.tbox(x, y + h + 0.42, z, w + 0.14, 0.14, d + 0.14, 0.06, 0.06, Color(0.42, 0.4, 0.4))


static func vent(b: MB, rng: RandomNumberGenerator, x: float, y: float, z: float, h := 0.6, r := 0.09) -> void:
	var c := _v(Color(0.48, 0.49, 0.5), rng, 0.06)
	b.m(MB.PAINT)
	b.box(x, y, z, r * 4.0, 0.05, r * 4.0, c.darkened(0.2), 0.0)
	b.cyl(x, y, z, r, r, h, c)
	b.lathe(Vector3(x, y + h + 0.06, z), [Vector2(r * 1.9, 0.0), Vector2(0.01, r * 1.3)], c.darkened(0.1), 10)


## Ventilator in a round housing on a square foot.
static func blower(b: MB, rng: RandomNumberGenerator, x: float, y: float, z: float, s := 0.9) -> void:
	var c := _v(Color(0.5, 0.52, 0.5), rng, 0.06)
	b.m(MB.PAINT)
	b.box(x, y, z, s, 0.4, s, c)
	b.lathe(Vector3(x, y + 0.4, z), [Vector2(s * 0.44, 0.0), Vector2(s * 0.44, 0.2), Vector2(s * 0.37, 0.2), Vector2(s * 0.37, 0.02)], c.lightened(0.06), 18)
	b.m(MB.RUBBER)
	b.lathe(Vector3(x, y + 0.42, z), [Vector2(s * 0.37, 0.0), Vector2(0.001, 0.0)], Color(0.08, 0.08, 0.08), 16)
	b.m(MB.PAINT)
	for i in 4:
		b.obox(Vector3(x, y + 0.5, z), Vector3(s * 0.7, 0.02, 0.12), Vector3(0.0, i * PI / 4.0 + 0.3, 0.0), c.darkened(0.3), 0.0)


## Box of sheet metal with ducts: air for a whole house.
static func airbox(b: MB, rng: RandomNumberGenerator, x: float, y: float, z: float, w: float, d: float, h: float) -> void:
	var c := _v(Color(0.54, 0.55, 0.53), rng, 0.05)
	b.m(MB.PAINT)
	for s in 4:
		b.box(x + (s % 2 * 2 - 1) * (w * 0.5 - 0.1), y, z + (s / 2 * 2 - 1) * (d * 0.5 - 0.1), 0.1, 0.16, 0.1, Facade3D.IRON, 0.0)
	b.box(x, y + 0.14, z, w, h, d, c, 0.03)
	for i in int(w / 0.55):
		b.box(x - w * 0.5 + 0.3 + i * 0.55, y + 0.24, z + d * 0.5 + 0.005, 0.42, h - 0.22, 0.02, c.darkened(0.14), 0.0)
		for k in 4:
			b.box(x - w * 0.5 + 0.3 + i * 0.55, y + 0.3 + k * (h - 0.3) / 4.0, z + d * 0.5 + 0.02, 0.38, 0.03, 0.02, c.lightened(0.05), 0.0)
	b.lathe(Vector3(x - w * 0.2, y + 0.14 + h, z), [Vector2(minf(w, d) * 0.36, 0.0), Vector2(minf(w, d) * 0.36, 0.08), Vector2(minf(w, d) * 0.3, 0.08), Vector2(minf(w, d) * 0.3, 0.01), Vector2(0.001, 0.01)], c.darkened(0.2), 16)


## Duct over the roof along the points (x, z), on little feet.
static func ducts(b: MB, rng: RandomNumberGenerator, pts: Array, y: float, w := 0.42) -> void:
	for i in pts.size() - 1:
		var p: Vector2 = pts[i]
		var q: Vector2 = pts[i + 1]
		var ln := p.distance_to(q)
		var k := maxi(1, int(ln / 1.2))
		for j in k:
			var a := p.lerp(q, float(j) / k)
			var e := p.lerp(q, float(j + 1) / k)
			var m := (a + e) * 0.5
			b.m(MB.PAINT, 0.6, 0.25)
			var c := _v(Color(0.54, 0.55, 0.55), rng, 0.04)
			b.box(m.x, y + 0.16, m.y, absf(e.x - a.x) + (w if absf(e.x - a.x) < 0.01 else -0.02), w * 0.8, absf(e.y - a.y) + (w if absf(e.y - a.y) < 0.01 else -0.02), c, 0.01)
			b.m(MB.PAINT)
			b.box(a.x, y + 0.13, a.y, w * 1.16 if absf(e.x - a.x) < 0.01 else 0.05, w * 0.8 + 0.06, w * 1.16 if absf(e.y - a.y) < 0.01 else 0.05, c.darkened(0.15), 0.0)
			b.box(m.x, y, m.y, 0.08, 0.17, 0.08, Facade3D.IRON, 0.0)
	var l: Vector2 = pts[pts.size() - 1]
	b.box(l.x, y + 0.02, l.y, w * 1.1, w, w * 1.1, Color(0.46, 0.47, 0.47), 0.02)


static func hatch(b: MB, rng: RandomNumberGenerator, x: float, y: float, z: float, open := true) -> void:
	b.m(MB.PAINT)
	var c := _v(Color(0.4, 0.42, 0.4), rng)
	b.box(x, y, z, 1.0, 0.32, 1.0, c, 0.01)
	if open:
		b.m(MB.RUBBER)
		b.box(x, y + 0.3, z, 0.84, 0.03, 0.84, Color(0.05, 0.05, 0.05), 0.0)
		b.m(MB.PAINT)
		b.obox(Vector3(x - 0.62, y + 0.72, z), Vector3(0.04, 0.98, 1.0), Vector3(0, 0, 0.35), c.lightened(0.06))
		for s: float in [-0.2, 0.2]:
			b.rod(Vector3(x + 0.1, y + 0.2, z + s), Vector3(x + 0.36, y + 0.95, z + s), 0.035, Facade3D.IRON)
	else:
		b.box(x, y + 0.32, z, 1.08, 0.05, 1.08, c.lightened(0.06), 0.01)


## Glazed roof light with a ridge along x; some panes are out, some are covered with sheet metal.
static func skylight(b: MB, rng: RandomNumberGenerator, x: float, y: float, z: float, w: float, d: float, lit := false) -> void:
	var fr := _v(Color(0.4, 0.42, 0.4), rng)
	b.m(MB.CONCRETE)
	b.box(x, y, z, w, 0.22, d, Color(0.44, 0.44, 0.43), 0.01)
	var h := d * 0.42
	var k := maxi(2, int(w / 0.7))
	for i in k:
		var a := x - w * 0.5 + w * i / k
		var e := a + w / k
		for s: float in [-1.0, 1.0]:
			var r := rng.randf()
			var p := [Vector3(a, y + 0.22, z + s * d * 0.5), Vector3(e, y + 0.22, z + s * d * 0.5), Vector3(e, y + 0.22 + h, z), Vector3(a, y + 0.22 + h, z)]
			if r < 0.14:
				b.m(MB.CORR)
				b.quad(p[0], p[1], p[2], p[3], Color(0.5, 0.46, 0.42), Vector3(x, y, z))
			elif r < 0.34:
				b.m(MB.RUBBER)
				b.quad(p[0], p[1], p[2], p[3], Color(0.05, 0.05, 0.05), Vector3(x, y, z))
			else:
				b.m(MB.CARD, 0.94)
				var dim := rng.randf_range(0.62, 1.0)                # years of soot on the glass
				b.quad(p[0], p[1], p[2], p[3], Facade3D.mains(Color(0.66 * dim, 0.5 * dim, 0.29 * dim)) if lit else Color(0.2, 0.25, 0.27), Vector3(x, y, z))
			b.m(MB.PAINT)
			b.rod(p[0], p[3], 0.05, fr)
	b.m(MB.PAINT)
	b.rod(Vector3(x - w * 0.5, y + 0.22 + h, z), Vector3(x + w * 0.5, y + 0.22 + h, z), 0.07, fr)
	for s: float in [-1.0, 1.0]:
		b.m(MB.CARD, 0.94)
		b.quad(Vector3(x + s * w * 0.5, y + 0.22, z - d * 0.5), Vector3(x + s * w * 0.5, y + 0.22, z + d * 0.5), Vector3(x + s * w * 0.5, y + 0.22 + h, z), Vector3(x + s * w * 0.5, y + 0.22 + h, z), Color(0.2, 0.25, 0.27))


## Aerials: 0 rake, 1 two diamonds, 2 whip with stays
static func aerial(b: MB, rng: RandomNumberGenerator, x: float, y: float, z: float, h: float, kind := 0) -> void:
	var c := _v(Color(0.4, 0.4, 0.4), rng, 0.05)
	var lean := Vector3(rng.randf_range(-0.12, 0.12), 0, rng.randf_range(-0.12, 0.12)) * h * 0.5
	var top := Vector3(x, y + h, z) + lean
	b.m(MB.PAINT)
	b.rod(Vector3(x, y, z), top, 0.045, c, 0.045)
	match kind:
		0:
			var a := rng.randf() * PI
			for j in 2:
				var o := top - Vector3(0, 0.15 + j * 0.5, 0)
				var d := Vector3(cos(a + j * 0.4), 0, sin(a + j * 0.4))
				var s := Vector3(-d.z, 0, d.x)
				b.rod(o - d * 0.5, o + d * 0.7, 0.035, c)
				for i in 6:
					var q := o - d * 0.45 + d * 0.22 * i
					var l := 0.46 - 0.045 * i
					if rng.randf() < 0.12:
						continue
					b.rod(q - s * l, q + s * l, 0.02, c)
		1:
			for s: float in [-1.0, 1.0]:              # two diamonds of wire, side by side on a lath
				var mid := top - Vector3(0, 0.3, 0)
				var ring := [mid, mid + Vector3(s * 0.26, 0.26, 0), mid + Vector3(s * 0.52, 0, 0), mid + Vector3(s * 0.26, -0.26, 0)]
				for i in 4:
					b.rod(ring[i], ring[(i + 1) % 4], 0.02, c)
			b.rod(top + Vector3(-0.6, -0.3, 0.03), top + Vector3(0.6, -0.3, 0.03), 0.035, c)
		_:
			for k in 3:
				var a := k * TAU / 3.0 + 0.5
				b.rod(top - Vector3(0, h * 0.25, 0), Vector3(x + cos(a) * h * 0.4, y, z + sin(a) * h * 0.4), 0.012, Facade3D.DARK)
			b.rod(top - Vector3(0.3, 0.4, 0), top + Vector3(0.3, -0.4, 0), 0.025, c)


static func dish(b: MB, rng: RandomNumberGenerator, x: float, y: float, z: float, r := 0.5) -> void:
	var c := _v(Color(0.6, 0.6, 0.57), rng, 0.06)
	var bs := Basis(Vector3.UP, rng.randf_range(0.2, 1.3)) * Basis(Vector3.RIGHT, 0.95)
	var o := Vector3(x, y + r + 0.25, z)
	b.m(MB.PAINT)
	b.rod(Vector3(x, y, z), o, 0.07, Facade3D.IRON)
	b.lathe(o, [Vector2(0.02, 0.0), Vector2(r * 0.5, r * 0.07), Vector2(r * 0.85, r * 0.2), Vector2(r, r * 0.3), Vector2(r * 0.84, r * 0.24), Vector2(r * 0.5, r * 0.1), Vector2(0.001, 0.03)], c, 18, bs)
	b.rod(o + bs * Vector3(0, 0, r * 0.95) + bs * Vector3(0, r * 0.3, 0), o + bs * Vector3(0, r * 0.95, 0), 0.025, Facade3D.IRON)
	b.box((o + bs * Vector3(0, r * 0.95, 0)).x, (o + bs * Vector3(0, r * 0.95, 0)).y - 0.06, (o + bs * Vector3(0, r * 0.95, 0)).z, 0.1, 0.12, 0.1, Color(0.3, 0.3, 0.3), 0.0)


## Water tank on feet.
static func tank(b: MB, rng: RandomNumberGenerator, x: float, y: float, z: float, r := 0.7) -> void:
	var c: Color = _v(Facade3D.pick(rng, [Color(0.36, 0.46, 0.52), Color(0.5, 0.5, 0.46), Color(0.46, 0.3, 0.24)]), rng)
	b.m(MB.WOOD)
	for s: float in [-0.5, 0.5]:
		b.box(x + s * r, y, z, 0.14, 0.2, r * 2.0, Facade3D.OLD_WOOD)
	b.m(MB.PAINT)
	b.lathe(Vector3(x, y + 0.2, z), [Vector2(0.001, 0.0), Vector2(r, 0.02), Vector2(r, r * 1.5), Vector2(r * 0.9, r * 1.62), Vector2(0.25, r * 1.7), Vector2(0.24, r * 1.78), Vector2(0.001, r * 1.78)], c, 20)
	for t: float in [0.35, 1.0]:
		b.lathe(Vector3(x, y + 0.2 + r * t, z), [Vector2(r, -0.025), Vector2(r + 0.02, 0.0), Vector2(r, 0.025)], c.darkened(0.2), 20)
	b.tube(Vector3(x + r, y + 0.35, z), Vector3(x + r + 0.4, y + 0.1, z), 0.035, 0.035, Facade3D.ZINC)


## Snow that the wind has heaped up: a few swells that run into each other; its rim sinks below the roof in a ragged line.
static func drift(b: MB, rng: RandomNumberGenerator, x: float, y: float, z: float, w: float, d: float, h := 0.14) -> void:
	var nx := clampi(int(w / 0.2), 7, 15)
	var nz := clampi(int(d / 0.17), 6, 13)
	var small := minf(w, d)
	var swells: Array = []
	for i in 3 + int(maxf(w, d)):
		var q := Vector2(rng.randf_range(-0.36, 0.36) * w, rng.randf_range(-0.2, 0.2) * d) if w > d else Vector2(rng.randf_range(-0.2, 0.2) * w, rng.randf_range(-0.36, 0.36) * d)
		swells.append([q, small * rng.randf_range(0.2, 0.42), rng.randf_range(0.55, 1.05)])
	for i in 7:                                                  # what the wind has nibbled off and put beside it
		swells.append([Vector2(rng.randf_range(-0.46, 0.46) * w, rng.randf_range(-0.42, 0.42) * d), small * rng.randf_range(0.09, 0.17), rng.randf_range(-0.5, 0.55)])
	var hs := PackedFloat32Array()
	for j in nz + 1:
		for i in nx + 1:
			var q := Vector2((float(i) / nx - 0.5) * w * 1.16, (float(j) / nz - 0.5) * d * 1.16)
			var s := -0.34
			for sw: Array in swells:
				s += sw[2] * exp(-q.distance_squared_to(sw[0]) / (sw[1] * sw[1]))
			if i == 0 or j == 0 or i == nx or j == nz:
				s = minf(s, -0.1)
			hs.append(h * (1.5 * s / (s + 0.55) if s > 0.0 else maxf(s, -0.4) * 1.6))
	b.m(MB.SNOW, 0.45)
	var i0 := b.v.size()
	var sd := b._next_seed()
	var dx := w * 1.16 / nx
	var dz := d * 1.16 / nz
	for j in nz + 1:
		for i in nx + 1:
			var gx := hs[j * (nx + 1) + mini(i + 1, nx)] - hs[j * (nx + 1) + maxi(i - 1, 0)]
			var gz := hs[mini(j + 1, nz) * (nx + 1) + i] - hs[maxi(j - 1, 0) * (nx + 1) + i]
			var p := Vector3(x - w * 0.58 + i * dx, y + hs[j * (nx + 1) + i], z - d * 0.58 + j * dz)
			b._put(p, Vector3(-gx / (2.0 * dx), 1.0, -gz / (2.0 * dz)).normalized(), Color(0.52, 0.52, 0.53), Vector2(p.x, p.z), Vector2(-1, -1), MB.SNOW, sd)
	for j in nz:
		for i in nx:
			var a := i0 + j * (nx + 1) + i
			var e := a + nx + 1
			if maxf(maxf(hs[a - i0], hs[a - i0 + 1]), maxf(hs[e - i0], hs[e - i0 + 1])) > 0.0:
				b.ix.append_array([a, a + 1, e + 1, a, e + 1, e])


## A heap of old things: 0 boards, 1 bricks, 2 crates, 3 tyres, 4 chair and bottles, 5 roll of tar paper, 6 bucket
static func junk(b: MB, rng: RandomNumberGenerator, x: float, y: float, z: float, kind: int) -> void:
	match kind:
		0:
			b.m(MB.WOOD)
			for i in 5:
				b.rbox(x + rng.randf_range(-0.2, 0.2), y + i * 0.035, z + rng.randf_range(-0.2, 0.2), rng.randf_range(1.2, 2.2), 0.035, rng.randf_range(0.12, 0.2), rng.randf_range(-0.3, 0.3), _v(Facade3D.OLD_WOOD, rng, 0.07), 0.0)
		1:
			b.m(MB.BRICK)
			for i in 9:
				b.rbox(x + rng.randf_range(-0.35, 0.35), y + (0.12 if i > 6 else 0.0), z + rng.randf_range(-0.25, 0.25), 0.25, 0.12, 0.12, rng.randf() * 3.0, _v(Color(0.52, 0.48, 0.46), rng, 0.06), 0.0)
		2:
			b.m(MB.WOOD)
			for i in 2:
				var q := Vector3(x + i * 0.66 - 0.3, y, z + rng.randf_range(-0.1, 0.1))
				b.rbox(q.x, q.y, q.z, 0.56, 0.4, 0.42, rng.randf_range(-0.2, 0.2), _v(Color(0.46, 0.38, 0.28), rng))
				b.rbox(q.x, q.y + 0.14, q.z, 0.58, 0.04, 0.44, rng.randf_range(-0.05, 0.05), Color(0.3, 0.25, 0.2), 0.0)
		3:
			for i in 3:
				tyre(b, Vector3(x + (0.0 if i < 2 else 0.6), y + (0.17 if i == 1 else 0.0), z + i * 0.05))
		4:
			b.m(MB.WOOD)
			b.rbox(x, y + 0.4, z, 0.42, 0.04, 0.42, 0.5, _v(Color(0.44, 0.34, 0.26), rng))
			for s in 4:
				var q := Vector3(x, 0, z) + Basis(Vector3.UP, 0.5) * Vector3((s % 2 * 2 - 1) * 0.18, 0, (s / 2 * 2 - 1) * 0.18)
				b.box(q.x, y, q.z, 0.04, 0.4, 0.04, Facade3D.OLD_WOOD, 0.0)
			b.rbox(x - 0.1, y + 0.42, z - 0.18, 0.42, 0.45, 0.04, 0.5, Facade3D.OLD_WOOD)
			b.m(MB.CARD, 0.94)
			for i in 4:
				b.cyl(x + 0.45 + rng.randf_range(-0.2, 0.2), y, z + rng.randf_range(-0.3, 0.3), 0.035, 0.03, 0.22, Color(0.18, 0.3, 0.2))
		5:
			b.m(MB.ASPHALT)
			for i in 2:
				b.tube(Vector3(x - 0.5, y + 0.12, z + i * 0.26), Vector3(x + 0.5, y + 0.12, z + i * 0.26 + rng.randf_range(-0.1, 0.1)), 0.12, 0.12, Color(0.6, 0.6, 0.6))
		_:
			b.m(MB.PAINT)
			b.lathe(Vector3(x, y, z), [Vector2(0.001, 0.01), Vector2(0.12, 0.0), Vector2(0.16, 0.3), Vector2(0.14, 0.3), Vector2(0.11, 0.04)], _v(Color(0.5, 0.52, 0.5), rng), 14)


## Little house for pigeons.
static func coop(b: MB, rng: RandomNumberGenerator, x: float, y: float, z: float) -> void:
	b.m(MB.PLANKS)
	b.box(x, y + 0.25, z, 1.6, 1.0, 1.0, _v(Color(0.5, 0.46, 0.4), rng))
	b.m(MB.WOOD)
	for s in 4:
		b.box(x + (s % 2 * 2 - 1) * 0.7, y, z + (s / 2 * 2 - 1) * 0.4, 0.08, 0.26, 0.08, Facade3D.OLD_WOOD, 0.0)
	b.m(MB.RUBBER)
	for i in 3:
		b.box(x - 0.5 + i * 0.5, y + 0.75, z + 0.5, 0.22, 0.26, 0.02, Color(0.05, 0.05, 0.05), 0.0)
	b.m(MB.WOOD)
	b.box(x, y + 0.66, z + 0.62, 1.5, 0.04, 0.24, Facade3D.OLD_WOOD)
	b.m(MB.CORR)
	b.obox(Vector3(x, y + 1.34, z), Vector3(1.9, 0.03, 1.4), Vector3(0.14, 0, 0), Color(0.5, 0.5, 0.5), 0.0)


## Sandbags in a bow, laid like bricks.
static func sandbags(b: MB, rng: RandomNumberGenerator, p: Vector3, q: Vector3, rows := 3) -> void:
	var ln := p.distance_to(q)
	var d := (q - p) / ln
	var ang := atan2(-d.z, d.x)
	b.m(MB.FABRIC)
	for j in rows:
		var k := maxi(1, int(ln / 0.52))
		for i in k:
			if j == rows - 1 and rng.randf() < 0.25:
				continue
			var o := p + d * ((i + 0.5 + (0.25 if j % 2 else 0.0)) * ln / k)
			b.ellipsoid(o + Vector3(0, 0.1 + j * 0.17, 0), Vector3(0.3, 0.11, 0.17), _v(Color(0.5, 0.45, 0.34), rng, 0.04), 0.0, 1.0, Basis(Vector3.UP, ang + rng.randf_range(-0.12, 0.12)))


## Washing line between two posts.
static func washing(b: MB, rng: RandomNumberGenerator, p: Vector3, q: Vector3) -> void:
	b.m(MB.WOOD)
	for e: Vector3 in [p, q]:
		b.rod(e, e + Vector3(0, 1.7, 0), 0.07, Facade3D.OLD_WOOD)
		b.rod(e + Vector3(0, 1.6, 0) - Vector3(q.z - p.z, 0, p.x - q.x).normalized() * 0.4, e + Vector3(0, 1.6, 0) + Vector3(q.z - p.z, 0, p.x - q.x).normalized() * 0.4, 0.05, Facade3D.OLD_WOOD)
	var a := p + Vector3(0, 1.62, 0)
	var e := q + Vector3(0, 1.62, 0)
	b.rod(a, e, 0.012, Facade3D.WHITE)
	var f := b.xf
	var d := (q - p).normalized()
	b.xf = f * Transform3D(Basis(d, Vector3.UP, d.cross(Vector3.UP)), a)
	var x := 0.3
	var ln := p.distance_to(q)
	while x < ln - 0.5:
		var w := rng.randf_range(0.3, 0.8)
		if rng.randf() < 0.8 and x + w < ln - 0.1:
			Facade3D.cloth(b, rng, x, x + w, 0.0, rng.randf_range(0.5, 1.05), 0.0)
		x += w + rng.randf_range(0.05, 0.4)
	b.xf = f


## Railing of a roof from p to q.
static func rail(b: MB, rng: RandomNumberGenerator, p: Vector3, q: Vector3, h := 0.7, col := Color(0.4, 0.4, 0.38)) -> void:
	var k := maxi(1, int(p.distance_to(q) / 1.5))
	b.m(MB.PAINT)
	for i in k + 1:
		var o := p.lerp(q, float(i) / k)
		b.rod(o, o + Vector3(rng.randf_range(-0.03, 0.03), h, rng.randf_range(-0.03, 0.03)), 0.035, col)
	for t: float in [0.5, 1.0]:
		for i in k:
			if rng.randf() < 0.1:
				continue
			b.rod(p.lerp(q, float(i) / k) + Vector3(0, h * t, 0), p.lerp(q, float(i + 1) / k) + Vector3(0, h * t - (0.12 if rng.randf() < 0.08 else 0.0), 0), 0.03, col)


## Letters a man's height on an iron frame: one reads them from the street. x: their middle, they look to +z of b.xf.
static func roof_sign(b: MB, rng: RandomNumberGenerator, txt: String, x: float, y: float, z: float, h: float, col: Color, gone := -1, hang := -1, glow := 0) -> void:
	var w := Glyphs3D.width(txt) * h
	b.m(MB.PAINT)
	var k := maxi(2, txt.length() + 1)
	for i in k:
		var xx := x - w * 0.5 + w * i / (k - 1)
		b.rod(Vector3(xx, y, z - 0.08), Vector3(xx, y + h * 1.05 + 0.2, z - 0.08), 0.06, Facade3D.IRON)
		b.rod(Vector3(xx, y, z - 0.9), Vector3(xx, y + h * 0.8, z - 0.08), 0.045, Facade3D.IRON)
	var f := b.xf
	b.xf = f * Transform3D(Basis.IDENTITY, Vector3(0, 0, z))
	Facade3D.letters(b, rng, txt, x, y + 0.2, h, col, 0.0, gone, hang, glow)
	b.xf = f
