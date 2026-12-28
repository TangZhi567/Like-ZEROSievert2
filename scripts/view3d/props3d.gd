class_name Props3D
extends RefCounted
## Things of the forest and the camp, put together with MB: crates, barrels, vehicles, rail cars, the mast, stashes.
## The camp's facilities are in camp3d.gd, the town's furniture in models3d.gd.
## Units: metres, the origin is the middle of the footprint on the ground.

const WOOD := Color(0.5, 0.39, 0.27)
const WOOD_D := Color(0.36, 0.27, 0.19)
const WOOD_L := Color(0.62, 0.5, 0.35)
const STEEL := Color(0.5, 0.52, 0.53)
const STEEL_D := Color(0.27, 0.29, 0.31)
const BLACK := Color(0.11, 0.11, 0.12)
const OLIVE := Color(0.34, 0.39, 0.26)
const OLIVE_D := Color(0.25, 0.29, 0.2)
const RED := Color(0.62, 0.2, 0.15)
const YELLOW := Color(0.8, 0.62, 0.18)
const BLUE := Color(0.22, 0.36, 0.55)
const WHITE := Color(0.76, 0.77, 0.75)
const CANVAS := Color(0.52, 0.5, 0.38)
const ROPE := Color(0.66, 0.56, 0.36)

const NEW := ["grenade", "casing", "flare", "chute", "probe", "finder", "lantern"]     # not a scratch on them

static var _c := {}


static func glow(c: Color) -> Color:
	return Color(c, 0.72)


static func blink(c: Color) -> Color:
	return Color(c, 0.22)


static func mesh(name_: String, v := 0) -> ArrayMesh:
	var key := "%s %d" % [name_, v]
	if not _c.has(key):
		_c[key] = ModelLib.find("props", key)
	if _c[key] == null:
		var b := MB.new()
		var rng := RandomNumberGenerator.new()
		rng.seed = hash(key)
		b.old(0.0 if name_ in NEW else 1.0, hash(key + "old"))
		_build(name_, v, b, rng)
		_c[key] = b.commit()
	return _c[key]


## Which look of a thing stands at p (m). The layout only knows what it is, and the colour of a drum.
static func variant(nm: String, v: int, p: Vector3) -> int:
	var k := absi(hash(Vector2i(roundi(p.x * 8.0), roundi(p.z * 8.0))))
	match nm:
		"barrel":
			return v + 4 * (k % 3)
		"hay", "radsign", "relaybox", "fuel_pump", "log":
			return k % 3
	return v


static func bolt(b: MB, p: Vector3, d: Vector3, r := 0.016, col := STEEL_D) -> void:
	b.tube(p, p + d.normalized() * 0.012, r, r * 0.8, col, 6)


static func _build(name_: String, v: int, b: MB, rng: RandomNumberGenerator) -> void:
	match name_:
		"barrel":
			_barrel(b, v)
		"crate":
			_crate(b, v, rng)
		"ammo_box":
			_ammo_box(b, v)
		"safe":
			_safe(b)
		"leadbox":
			_lead(b)
		"sandbags":
			_sandbags(b, rng)
		"logpile":
			_logpile(b, rng)
		"car_wreck":
			_car(b)
		"fuel_pump":
			_pump(b, v)
		"campfire":
			_campfire(b, rng)
		"log":
			_seat(b)
		"hay":
			_hay(b, v)
		"tractor":
			_tractor(b)
		"radsign":
			_radsign(b, v)
		"mast":
			_mast(b)
		"relaybox":
			_relay(b, v)
		"watertower":
			_tower(b)
		"rubble":
			_rubble(b, rng)
		"truck":
			_truck(b)
		"airdrop":
			_airdrop(b)
		"chute":
			_chute(b)
		"chute_down":
			_chute_down(b, rng)
		"flare":
			_flare(b)
		"cache":
			_cache(b)
		"probe":
			_probe(b, false)
		"finder":
			_probe(b, true)
		"grenade":
			_grenade(b)
		"casing":
			_casing(b, v)
		"lantern":
			_lantern(b)
		"palisade":
			_palisade(b, rng)


# ------------------------------------------------------------------ small things
## v: colour + 4 * state (0 closed, 1 open with rain water in it, 2 shot through and leaking).
static func _barrel(b: MB, v: int) -> void:
	var col: Color = [Color(0.22, 0.36, 0.52), Color(0.46, 0.29, 0.2), Color(0.34, 0.4, 0.28), Color(0.6, 0.45, 0.18)][v % 4]
	var how := v / 4 % 3
	var lay := MB.RUST if v % 4 == 1 else MB.PAINT
	var keep := b.age
	b.age = 0.0              # the dents come last and go through everything
	b.m(lay)
	var r := 0.29
	var side := [Vector2(0, 0), Vector2(r - 0.02, 0.0), Vector2(r + 0.01, 0.012), Vector2(r + 0.01, 0.03), Vector2(r, 0.045), Vector2(r, 0.28), Vector2(r + 0.018, 0.295),
		Vector2(r + 0.018, 0.318), Vector2(r, 0.335), Vector2(r, 0.56), Vector2(r + 0.018, 0.575), Vector2(r + 0.018, 0.598), Vector2(r, 0.615), Vector2(r, 0.83), Vector2(r + 0.01, 0.845),
		Vector2(r + 0.01, 0.875), Vector2(r - 0.02, 0.875)]
	b.lathe(Vector3.ZERO, side + ([Vector2(r - 0.025, 0.7)] if how == 1 else [Vector2(r - 0.025, 0.85), Vector2(0, 0.85)]), col, 18)
	if how == 1:
		b.m(MB.RUBBER, 0.95)
		b.cyl(0, 0.68, 0, r - 0.02, r - 0.02, 0.02, Color(0.07, 0.085, 0.08), 16)
		b.m(MB.WOOD)
		b.age = keep
		b.rod(Vector3(-0.12, 0.5, 0.05), Vector3(0.22, 1.12, -0.12), 0.045, WOOD_D)
		b.age = 0.0
	else:
		b.m(MB.PAINT)
		b.cyl(0.13, 0.85, 0.08, 0.035, 0.03, 0.02, STEEL_D, 8)
		b.cyl(-0.15, 0.85, -0.05, 0.02, 0.018, 0.016, STEEL_D, 6)
	b.m(MB.CARD)
	if v % 4 == 0:
		for k in 5:       # a stencilled plate
			var a := 0.55 + k * 0.09
			b.obox(Vector3(cos(a) * (r + 0.003), 0.45, sin(a) * (r + 0.003)), Vector3(0.03, 0.14, 0.012), Vector3(0, PI * 0.5 - a, 0), Color(0.72, 0.7, 0.62), 0.0)
	# holes: rust round them and what has run out
	var holes := [[0.9, 0.52], [1.25, 0.4], [0.25, 0.7]] if how == 2 else ([[b.rnd(0.2, 1.4), b.rnd(0.12, 0.24)]] if how == 1 else [])
	for q in holes:
		var d := Vector3(cos(q[0]), 0, sin(q[0]))
		var p: Vector3 = d * (r + 0.004) + Vector3(0, q[1], 0)
		b.m(MB.RUST)
		b.splat(p, d, Vector2(0.075, 0.085), Color(0.42, 0.27, 0.18), 9)
		var s := d.cross(Vector3.UP) * 0.026
		b.quad(p - s * 1.2, p + s * 1.2, Vector3(p.x, 0.02, p.z) + s * 0.5 + d * 0.004, Vector3(p.x, 0.02, p.z) - s * 0.7 + d * 0.004, Color(0.33, 0.21, 0.15), Vector3.ZERO)
		b.m(MB.RUBBER)
		b.splat(p + d * 0.004, d, Vector2(0.028, 0.03), Color(0.04, 0.035, 0.035), 6)
	b.age = keep
	for k in 2 + how:
		var a := b.rnd(0.0, TAU) if k > 0 else b.rnd(0.1, 1.5)       # one of them where the camera sees it
		b.dent(0, Vector3(cos(a) * r, b.rnd(0.16, 0.8), sin(a) * r), b.rnd(0.12, 0.24), -Vector3(cos(a), 0, sin(a)) * b.rnd(0.035, 0.075))
	b.settle(Vector2(b.rnd(-0.07, 0.07), b.rnd(-0.07, 0.07)))         # stands crooked in the mud
	b.m(-1)


## Boards nailed round a dark hollow, standing at the origin. how: 0 whole, 1 the lid lies askew, 2 one side is burst.
static func box_of_boards(b: MB, w: float, h: float, d: float, c: Color, how := 0) -> void:
	var keep := b.age
	b.m(MB.RUBBER)
	b.age = 0.0
	b.box(0, 0.05, 0, w - 0.1, h - 0.12, d - 0.1, Color(0.055, 0.045, 0.04), 0.0)
	b.age = keep
	b.m(MB.WOOD)
	var bw := clampf(h / 3.0, 0.16, 0.26)
	var y0 := 0.04
	var hi := h - y0 - 0.03
	var sides := [[Vector3(-w * 0.5, y0, d * 0.5 - 0.02), Vector3(w, 0, 0)], [Vector3(w * 0.5 - 0.02, y0, d * 0.5), Vector3(0, 0, -d)],
		[Vector3(w * 0.5, y0, -d * 0.5 + 0.02), Vector3(-w, 0, 0)], [Vector3(-w * 0.5 + 0.02, y0, -d * 0.5), Vector3(0, 0, d)]]
	for i in 4:
		var hit := how == 2 and i < 2
		b.boards(sides[i][0], sides[i][1], Vector3(0, hi, 0), 0.028, bw, c, {"gap": 0.016, "jut": 0.025, "broken": 0.34 if hit else 0.06, "loose": 0.3 if hit else 0.12, "skew": 0.07, "miss": 0.0, "keep": not hit})
	for sx: float in [-1.0, 1.0]:          # battens over the corners, not two alike
		for sz: float in [-1.0, 1.0]:
			var x := sx * (w * 0.5 - b.rnd(0.06, 0.1))
			var z := sz * (d * 0.5 - b.rnd(0.06, 0.1))
			b.plank(Vector3(x, b.rnd(0.0, 0.03), sz * (d * 0.5)), Vector3(x + b.rnd(-0.02, 0.02), h - b.rnd(0.0, 0.07), sz * (d * 0.5)), Vector3.RIGHT, b.rnd(0.085, 0.12), 0.028, WOOD_L)
			b.plank(Vector3(sx * (w * 0.5), b.rnd(0.0, 0.03), z), Vector3(sx * (w * 0.5), h - b.rnd(0.0, 0.07), z + b.rnd(-0.02, 0.02)), Vector3(0, 0, 1), b.rnd(0.085, 0.12), 0.028, WOOD_L)
	if how < 2 and w > 0.9:
		b.plank(Vector3(-w * 0.5 + 0.13, 0.12, d * 0.5 + 0.004), Vector3(w * 0.5 - 0.13, h - 0.12, d * 0.5 + 0.004), Vector3.UP, 0.095, 0.024, WOOD_L)
	# the lid: boards on two battens
	var lid := b.v.size()
	b.boards(Vector3(-w * 0.5 - 0.02, h + 0.004, d * 0.5 + 0.02), Vector3(w + 0.04, 0, 0), Vector3(0, 0, -d - 0.04), 0.03, d / 3.6, c.lightened(0.06),
		{"gap": 0.016, "jut": 0.045, "broken": 0.2, "loose": 0.12, "miss": 0.0 if how == 1 else 0.2, "skew": 0.05})
	for s: float in [-1.0, 1.0]:
		var x := s * (w * 0.5 - b.rnd(0.1, 0.2))
		b.plank(Vector3(x, h + 0.018, -d * 0.5 + 0.02), Vector3(x + b.rnd(-0.03, 0.03), h + 0.018, d * 0.5 - 0.02), Vector3.RIGHT, 0.09, 0.026, WOOD_L, 0.0, 0.07 if b.odds(0.3) else 0.0)
	if how == 1:
		var bs := Basis.from_euler(Vector3(0.03, 0.2, -0.05))
		b.warp(lid, func(p: Vector3) -> Vector3: return bs * (p - Vector3(0, h, 0)) + Vector3(0.1, h + 0.035, 0.07))


static func _crate(b: MB, v: int, rng: RandomNumberGenerator) -> void:
	var w := 1.16
	var h := 0.72
	var d := 0.76
	box_of_boards(b, w, h, d, [WOOD, Color(0.44, 0.39, 0.27), Color(0.42, 0.31, 0.22)][v % 3], v % 3)
	b.m(MB.PAINT)
	for sx: float in [-1.0, 1.0]:          # what is left of the steel corners, a rope handle
		for sz: float in [-1.0, 1.0]:
			if rng.randf() < 0.6:
				b.box(sx * (w * 0.5 - 0.02), h - 0.13, sz * (d * 0.5 - 0.02), 0.085, 0.1, 0.085, Color(0.36, 0.29, 0.25))
	b.m(MB.FABRIC)
	b.pipe([Vector3(w * 0.5 + 0.01, 0.48, -0.14), Vector3(w * 0.5 + 0.05, 0.4, -0.08), Vector3(w * 0.5 + 0.05, 0.4, 0.08), Vector3(w * 0.5 + 0.01, 0.48, 0.14)], 0.017, ROPE, 5)
	if v % 3 == 2:                         # boards that have come off
		b.m(MB.WOOD)
		b.plank(Vector3(-0.3, 0.02, 0.62), Vector3(0.42, 0.025, 0.5), Vector3(0, 0, 1), 0.17, 0.028, WOOD, 0.0, 0.1)
		b.plank(Vector3(0.62, 0.0, 0.5), Vector3(0.66, 0.6, 0.3), Vector3(0, 0, 1), 0.16, 0.028, WOOD_D, 0.0, 0.08)
	b.m(-1)


static func _ammo_box(b: MB, v: int) -> void:
	# v: 0 weapons, 1 medicine, 2 electronics, 3 supplies
	var col: Color = [OLIVE, Color(0.7, 0.71, 0.68), Color(0.36, 0.38, 0.4), Color(0.42, 0.38, 0.28)][v % 4]
	b.m(MB.PAINT)
	b.box(0, 0.03, 0, 0.86, 0.3, 0.46, col)
	b.tbox(0, 0.335, 0, 0.9, 0.09, 0.5, 0.84, 0.44, col.lightened(0.05))
	for s in [-1, 1]:
		b.box(s * 0.28, 0.0, 0, 0.07, 0.42, 0.53, col.darkened(0.25))
		b.box(s * 0.28, 0.26, 0.262, 0.06, 0.12, 0.02, STEEL)
		b.pipe([Vector3(s * 0.43, 0.24, -0.1), Vector3(s * 0.475, 0.2, -0.07), Vector3(s * 0.475, 0.2, 0.07), Vector3(s * 0.43, 0.24, 0.1)], 0.012, STEEL_D, 5)
	b.m(MB.CARD)
	if v == 1:
		b.box(0, 0.1, 0.231, 0.05, 0.17, 0.008, RED, 0.0)
		b.box(0, 0.16, 0.231, 0.17, 0.05, 0.009, RED, 0.0)
		b.box(0, 0.425, 0, 0.06, 0.006, 0.22, RED, 0.0)
		b.box(0, 0.425, 0, 0.22, 0.007, 0.06, RED, 0.0)
	else:
		b.box(0, 0.12, 0.231, 0.26, 0.1, 0.008, Color(0.74, 0.72, 0.62), 0.0)
		for k in 3:
			b.box(-0.02 + k * 0.01, 0.14 + k * 0.025, 0.236, 0.16, 0.01, 0.008, BLACK, 0.0)
	b.m(-1)


static func _safe(b: MB) -> void:
	var c := Color(0.36, 0.39, 0.36)
	b.m(MB.PAINT)
	b.box(0, 0.04, 0, 0.72, 0.9, 0.6, c)
	b.box(0, 0.09, 0.29, 0.62, 0.8, 0.05, c.lightened(0.08))
	for s in [-1, 1]:
		b.box(s * 0.28, 0, 0.2, 0.1, 0.05, 0.1, BLACK)
		b.cyl(-0.335, 0.28 + (s + 1) * 0.2, 0.31, 0.022, 0.022, 0.12, STEEL, 6)
	b.tube(Vector3(0.08, 0.55, 0.31), Vector3(0.08, 0.55, 0.345), 0.075, 0.065, STEEL, 12)
	b.tube(Vector3(0.08, 0.55, 0.345), Vector3(0.08, 0.55, 0.36), 0.03, 0.03, BLACK, 8)
	b.tube(Vector3(-0.1, 0.5, 0.32), Vector3(-0.1, 0.5, 0.37), 0.02, 0.02, STEEL, 6)
	for k in 3:
		var a := k * TAU / 3.0 + 0.3
		b.rod(Vector3(-0.1, 0.5, 0.365), Vector3(-0.1 + cos(a) * 0.1, 0.5 + sin(a) * 0.1, 0.365), 0.022, STEEL)
	b.m(-1)


static func _lead(b: MB) -> void:
	b.m(MB.PAINT, 0.4)
	b.box(0, 0.03, 0, 0.95, 0.48, 0.62, Color(0.36, 0.38, 0.39))
	b.box(0, 0.52, 0, 1.0, 0.08, 0.67, Color(0.3, 0.31, 0.32))
	for k in 8:
		b.obox(Vector3(-0.42 + k * 0.12, 0.3, 0.313), Vector3(0.06, 0.13, 0.012), Vector3(0, 0, 0.5), YELLOW if k % 2 == 0 else BLACK, 0.0)
	for x in [-0.3, 0.3]:
		b.box(x, 0.0, 0, 0.08, 0.64, 0.7, Color(0.24, 0.25, 0.26))
		b.box(x, 0.4, 0.35, 0.07, 0.16, 0.03, STEEL)
	b.box(0, 0.6, 0, 0.3, 0.02, 0.3, YELLOW)
	b.cyl(0, 0.618, 0, 0.035, 0.035, 0.01, BLACK, 8)
	for k in 3:
		b.rbox(sin(k * TAU / 3.0) * 0.085, 0.618, cos(k * TAU / 3.0) * 0.085, 0.07, 0.008, 0.09, k * TAU / 3.0, BLACK, 0.0)
	b.m(-1)


## One filled bag lying at p, long side along yaw: sewn flat at the ends, fuller on one side than on the other.
static func bag(b: MB, p: Vector3, yaw: float, ln: float, w: float, h: float, col: Color, tilt := 0.0) -> void:
	var bs := Basis(Vector3.UP, yaw) * Basis(Vector3(0, 0, 1), tilt)
	var rings: Array = []
	var seg := 10
	var ks := [0.0, 0.08, 0.3, 0.7, 0.92, 1.0]
	var hs := [0.22, 0.64, 1.0, 1.0, 0.64, 0.22]
	var ws := [0.7, 0.92, 1.0, 1.0, 0.92, 0.7]
	var full := b.rnd(-0.16, 0.16) * b.age
	var bend := b.rnd(-0.05, 0.05) * b.age
	for i in 6:
		var ring: Array = []
		var t: float = (ks[i] - 0.5) * 2.0
		for k in seg:
			var a := TAU * (k + 0.5) / seg
			var cs := cos(a)
			var sn := sin(a)
			var hh: float = h * 0.5 * hs[i] * (1.0 + full * t)
			var y := signf(sn) * pow(absf(sn), 0.55) * hh
			if b.age > 0.0:
				y *= 1.0 + b.rnd(-0.09, 0.09)
			var q := Vector3(t * 0.5 * ln, y - (1.0 - hs[i]) * h * 0.16, -signf(cs) * pow(absf(cs), 0.6) * w * 0.5 * ws[i] * (1.0 - full * t * 0.4) + bend * ln * (1.0 - t * t))
			ring.append(p + bs * q)
		rings.append(ring)
	b.loft(rings, b.tone(col, 0.6 * b.age) if b.age > 0.0 else col)


## Sand that has run out of a torn bag.
static func spill(b: MB, p: Vector3, r: float) -> void:
	b.m(MB.DIRT, 0.4)
	b.ellipsoid(p, Vector3(r, r * 0.34, r * 0.8), Color(0.66, 0.57, 0.42), 0.5, 1.0, Basis(Vector3.UP, b.rnd(0.0, 3.0)))
	b.m(MB.FABRIC, 0.4)


static func _sandbags(b: MB, rng: RandomNumberGenerator) -> void:
	b.m(MB.FABRIC, 0.4)
	var low := 1.0 if rng.randf() < 0.5 else -1.0          # the end where it has begun to slide
	for row in 4:
		var n := 5 if row % 2 == 0 else 4
		for i in n:
			var u := (i - (n - 1) * 0.5) * 0.56
			var at_low := u * low / 1.12                        # 1 at the sliding end
			if row == 3 and (at_low > 0.4 or rng.randf() < 0.12):
				continue
			if row == 2 and at_low > 0.9:
				continue
			var cc := Color(0.56, 0.49, 0.36).lerp(Color(0.44, 0.41, 0.31), rng.randf())
			var sink := maxf(0.0, at_low) * 0.035 * row
			bag(b, Vector3(u + low * maxf(0.0, at_low) * 0.03 * row + rng.randf_range(-0.03, 0.03), 0.1 + row * 0.172 - sink, sin(u * 1.7) * 0.06 + rng.randf_range(-0.035, 0.035)),
				rng.randf_range(-0.12, 0.12), rng.randf_range(0.54, 0.64), 0.44 - row * 0.02, 0.215, cc, rng.randf_range(-0.07, 0.07) - low * maxf(0.0, at_low) * 0.12)
	bag(b, Vector3(-low * 1.27, 0.1, 0.1), -1.3 * low, 0.56, 0.36, 0.2, Color(0.5, 0.45, 0.33))
	bag(b, Vector3(low * 1.2, 0.09, 0.34), 0.5 * low, 0.58, 0.4, 0.17, Color(0.53, 0.47, 0.34), 0.05 * low)
	bag(b, Vector3(low * 0.62, 0.075, 0.46), -0.35, 0.56, 0.4, 0.14, Color(0.47, 0.42, 0.31))          # torn, half empty
	b.m(MB.RUBBER)
	b.splat(Vector3(low * 0.64, 0.12, 0.6), Vector3(0, 0.55, 1), Vector2(0.11, 0.035), Color(0.1, 0.085, 0.065), 7)
	spill(b, Vector3(low * 0.66, 0.0, 0.68), 0.2)
	b.m(MB.WOOD)
	b.plank(Vector3(-low * 0.55, 0.02, 0.36), Vector3(-low * 0.75, 0.82, 0.18), Vector3.RIGHT, 0.17, 0.03, WOOD, 0.0, 0.1 if rng.randf() < 0.5 else 0.0)
	b.m(-1)


static func _logpile(b: MB, rng: RandomNumberGenerator) -> void:
	var y := 0.14
	for row in 3:
		var n := 4 - row
		for i in n:
			if row == 2 and i == 1 and rng.randf() < 0.5:
				continue
			var r := rng.randf_range(0.105, 0.15)
			var z := (i - (n - 1) * 0.5) * 0.28 + rng.randf_range(-0.02, 0.02)
			var yaw := rng.randf_range(-0.03, 0.03)
			var l := rng.randf_range(1.02, 1.28)
			var x := rng.randf_range(-0.1, 0.1)
			var skin := rng.randf()
			var d := Vector3(cos(yaw), rng.randf_range(-0.01, 0.01), sin(yaw))
			var p := Vector3(x, y + (r - 0.13), z)
			b.m(MB.BARK if skin < 0.7 else MB.WOOD)
			b.tube(p - d * l, p + d * l, r, r * rng.randf_range(0.82, 0.96), Flora3D.BARK_C if skin < 0.7 else WOOD, 9, Color(0, 0, 0, 0), false)
			b.m(MB.WOOD)
			for s: float in [-1.0, 1.0]:
				b.tube(p + d * s * (l - 0.02), p + d * s * (l + 0.004), r * (0.97 if s < 0.0 else 0.87), r * (0.9 if s < 0.0 else 0.8), WOOD_L, 9)
		y += 0.235
	b.m(MB.BARK)           # one has rolled off, bark lies about
	b.tube(Vector3(-0.7, 0.1, 0.78), Vector3(0.9, 0.11, 0.7), 0.1, 0.085, Flora3D.BARK_C, 9, WOOD_L, false)
	for k in 4:
		b.sheet(Vector3(-0.9 + k * 0.5, 0.012, 0.62 + 0.1 * (k % 2)), Vector3(-0.65 + k * 0.5, 0.012, 0.6), Vector3(-0.62 + k * 0.5, 0.016, 0.72), Vector3(-0.92 + k * 0.5, 0.016, 0.74), Flora3D.BARK_C, 0.008, 0.02, 1, 1)
	for x: float in [-0.8, 0.8]:
		for s: float in [-1.0, 1.0]:
			b.m(MB.WOOD)
			b.tube(Vector3(x, 0, s * 0.6), Vector3(x + b.rnd(-0.08, 0.08), b.rnd(0.6, 0.95), s * b.rnd(0.58, 0.72)), 0.036, 0.03, WOOD_D, 6)
	b.m(-1)


static func _pump(b: MB, v := 0) -> void:
	b.m(MB.CONCRETE)
	b.box(0, 0, 0, 1.0, 0.12, 0.7, Color(0.45, 0.45, 0.44))
	var from := b.v.size()
	b.m(MB.PAINT)
	b.box(0, 0.12, 0, 0.6, 0.85, 0.4, RED)
	b.box(0, 0.97, 0, 0.66, 0.5, 0.44, Color(0.7, 0.68, 0.6))
	b.tbox(0, 1.47, 0, 0.7, 0.12, 0.48, 0.6, 0.38, RED.darkened(0.15))
	b.box(0, 1.08, 0.222, 0.44, 0.24, 0.02, BLACK)
	b.m(MB.CARD)
	for k in 3:
		if k != v % 3:
			b.box(0, 1.11 + k * 0.07, 0.234, 0.3, 0.045, 0.008, Color(0.75, 0.74, 0.66), 0.0)
	b.m(MB.PAINT)
	if v % 3 == 1:                 # the cover is gone, one sees into the works
		b.m(MB.RUBBER)
		b.box(0, 0.3, 0.2, 0.42, 0.5, 0.012, Color(0.05, 0.05, 0.05), 0.0)
		b.m(MB.RUST)
		b.tube(Vector3(-0.12, 0.34, 0.21), Vector3(-0.1, 0.76, 0.21), 0.03, 0.03, STEEL_D, 7)
		b.tube(Vector3(0.08, 0.5, 0.2), Vector3(0.08, 0.5, 0.235), 0.09, 0.09, STEEL_D, 10)
		b.m(MB.PAINT)
	else:
		b.obox(Vector3(0.01, 0.55, 0.222), Vector3(0.44, 0.5, 0.015), Vector3(-0.03, 0, 0.05), RED.darkened(0.25))
	b.box(0.34, 0.85, 0.02, 0.06, 0.2, 0.12, STEEL_D)
	b.dent(from, Vector3(-0.3, 0.6, 0.2), 0.24, Vector3(0.06, 0, -0.05))
	b.dent(from, Vector3(0.33, 1.4, 0.2), 0.2, Vector3(-0.05, -0.02, -0.04))
	b.settle(Vector2([0.03, -0.09, 0.06][v % 3], [0.02, 0.03, -0.05][v % 3]), 0.03, from)
	b.m(MB.RUBBER)
	if v % 3 == 0:
		b.m(MB.PAINT)
		b.rod(Vector3(0.39, 0.95, 0.0), Vector3(0.41, 0.8, 0.14), 0.04, STEEL)
		b.m(MB.RUBBER)
		b.pipe([Vector3(0.32, 1.2, -0.05), Vector3(0.5, 1.0, -0.05), Vector3(0.52, 0.5, 0.0), Vector3(0.46, 0.28, 0.05), Vector3(0.4, 0.5, 0.06), Vector3(0.4, 0.85, 0.03)], 0.022, BLACK, 6)
	else:                          # the hose lies in the dirt
		b.pipe([Vector3(0.32, 1.2, -0.05), Vector3(0.5, 0.96, 0.0), Vector3(0.5, 0.4, 0.08), Vector3(0.48, 0.15, 0.2), Vector3(0.3, 0.03, 0.46), Vector3(-0.1, 0.03, 0.56), Vector3(-0.36, 0.03, 0.44)], 0.022, BLACK, 6)
		b.m(MB.PAINT)
		b.rod(Vector3(-0.36, 0.035, 0.44), Vector3(-0.5, 0.03, 0.34), 0.04, STEEL)
	b.m(-1)


static func _campfire(b: MB, rng: RandomNumberGenerator) -> void:
	b.m(MB.GRAVEL)
	b.cyl(0, 0, 0, 0.5, 0.42, 0.03, Color(0.16, 0.15, 0.15), 12)
	b.m(MB.CONCRETE, 0.35)
	for k in 10:
		var a := TAU * k / 10.0 + rng.randf_range(-0.1, 0.1)
		var r := rng.randf_range(0.095, 0.14)
		b.ellipsoid(Vector3(cos(a) * 0.5, r * 0.5, sin(a) * 0.5), Vector3(r * 1.15, r * 0.85, r), Color(0.4, 0.39, 0.38).lerp(Color(0.24, 0.23, 0.23), rng.randf()), 0.0, 1.0, Basis(Vector3.UP, a))
	b.m(MB.BARK)
	for k in 5:
		var a := TAU * k / 5.0 + 0.3
		b.tube(Vector3(cos(a) * 0.36, 0.05, sin(a) * 0.36), Vector3(cos(a + 2.6) * 0.07, 0.24, sin(a + 2.6) * 0.07), 0.045, 0.04, Color(0.2, 0.17, 0.15), 7)
	for k in 4:
		var a := TAU * k / 4.0
		b.ball(cos(a) * 0.12, 0.07, sin(a) * 0.12, 0.06, glow(Color(1.0, 0.36, 0.1)))
	b.m(-1)


static func _seat(b: MB) -> void:
	b.m(MB.BARK)
	b.tube(Vector3(-0.62, 0.17, 0), Vector3(0.62, 0.17, 0), 0.18, 0.165, Flora3D.BARK_C, 11, Color(0, 0, 0, 0), false)
	b.m(MB.WOOD)
	for s in [-1.0, 1.0]:
		b.tube(Vector3(s * 0.6, 0.17, 0), Vector3(s * 0.625, 0.17, 0), 0.165, 0.155, WOOD_L, 11)
	b.box(0, 0.325, 0, 1.0, 0.025, 0.2, WOOD_L)          # hewn flat to sit on
	b.m(-1)


## A round bale that has lain out all winter: slumped, the twine rotten, straw coming loose.
static func _hay(b: MB, v := 0) -> void:
	var col := Color(0.66, 0.545, 0.31)
	b.m(MB.WOOD, 0.35)
	b.across = true
	var keep := b.age
	b.age = 0.0
	var r := 0.48
	var pts: Array = []
	for q in [[0.0, -0.44], [0.1, -0.455], [0.17, -0.435], [0.26, -0.46], [0.33, -0.44], [0.42, -0.45], [0.475, -0.4], [0.48, -0.2], [0.47, 0.0], [0.485, 0.2], [0.47, 0.4],
			[0.42, 0.455], [0.33, 0.44], [0.26, 0.47], [0.17, 0.44], [0.1, 0.465], [0.0, 0.45]]:
		pts.append(Vector2(q[0], q[1]))
	b.lathe(Vector3.ZERO, pts, col, 18, Basis(Vector3(0, 0, 1), -PI * 0.5))
	b.age = keep
	b.across = false
	var ph := b.rnd(0.0, TAU)
	b.warp(0, func(p: Vector3) -> Vector3:
		var a := atan2(p.z, p.y)
		var k := 1.0 + 0.045 * sin(a * 3.0 + ph) + 0.03 * sin(a * 7.0 + p.x * 5.0 + ph * 2.0) + 0.03 * sin(p.x * 7.0 + ph)
		var y := p.y * k
		var z := p.z * k * (1.1 - 0.16 * clampf(y / r, -1.0, 1.0))       # wide at the foot
		return Vector3(p.x * (1.0 + 0.05 * sin(a * 2.0 + ph)), maxf(y * 0.92, -0.36) + 0.36, z))
	b.m(MB.FABRIC)
	for x: float in [-0.27, 0.24] if v == 0 else [-0.2]:
		var ring: Array = []
		for k in 13:
			var a := TAU * k / 12.0 + PI * 0.5
			ring.append(Vector3(x + 0.02 * sin(k * 2.0), maxf(sin(a) * 0.475 * 0.95, -0.35) + 0.37, cos(a) * 0.485 * (1.1 - 0.16 * sin(a))))
		b.pipe(ring, 0.012, ROPE.darkened(0.2), 4)
	b.m(MB.WOOD, 0.35)
	b.blades(Vector3(0, 0.8, 0), Vector3(0, 1, 0), Vector3(0.4, 0.03, 0.16), 16, 0.15, 0.022, col.lightened(0.1))
	b.blades(Vector3(0, 0.4, 0.5), Vector3(0, 0, 1), Vector3(0.4, 0.26, 0.02), 16, 0.13, 0.022, col.lightened(0.1))
	b.blades(Vector3(0.45, 0.4, 0), Vector3(1, 0, 0), Vector3(0.02, 0.3, 0.34), 12, 0.13, 0.022, col)
	for k in 14:                       # what has fallen round it
		var a := b.rnd(0.0, TAU)
		var p := Vector3(cos(a) * b.rnd(0.5, 0.8), 0.012, sin(a) * b.rnd(0.5, 0.76))
		var d := Vector3(b.rnd(-1.0, 1.0), 0, b.rnd(-1.0, 1.0)).normalized() * 0.16
		var s := Vector3(-d.z, 0, d.x) * 0.5
		b.quad(p - d - s * 0.6, p + d * 0.8 - s, p + d + s * 0.7, p - d * 0.7 + s, b.tone(col.darkened(0.12), 0.8), p - Vector3.UP)
	b.m(-1)


# ------------------------------------------------------------------ vehicles
static func wheel(b: MB, c: Vector3, r: float, w: float, rim: Color, flat := 0.0) -> void:
	var s := signf(c.z) if c.z != 0.0 else 1.0
	var o := c - Vector3(0, flat, 0)
	b.m(MB.RUBBER)
	b.tube(o - Vector3(0, 0, w * 0.5), o + Vector3(0, 0, w * 0.5), r, r, BLACK, 18)
	b.m(MB.PAINT)
	b.tube(o + Vector3(0, 0, s * w * 0.4), o + Vector3(0, 0, s * (w * 0.5 + 0.012)), r * 0.62, r * 0.56, rim, 14)
	b.tube(o + Vector3(0, 0, s * (w * 0.5 + 0.005)), o + Vector3(0, 0, s * (w * 0.5 + 0.03)), r * 0.2, r * 0.17, rim.darkened(0.3), 8)
	for k in 5:
		var a := k * TAU / 5.0
		bolt(b, o + Vector3(cos(a) * r * 0.36, sin(a) * r * 0.36, s * (w * 0.5 + 0.012)), Vector3(0, 0, s), 0.018)


static func _car(b: MB) -> void:
	# a stripped saloon: no glass, one door open, flat tyres
	var c := Color(0.36, 0.45, 0.43)
	b.m(MB.PAINT, 0.4)
	b.tbox(0, 0.22, 0, 4.0, 0.34, 1.66, 3.96, 1.7, c)
	b.tbox(1.28, 0.55, 0, 1.4, 0.22, 1.66, 1.3, 1.52, c.lightened(0.04))          # bonnet
	b.tbox(-1.5, 0.55, 0, 1.0, 0.26, 1.64, 0.94, 1.5, c)            # boot
	b.m(MB.RUST)
	b.box(-0.2, 0.5, 0, 1.75, 0.1, 1.5, Color(0.3, 0.2, 0.15))
	b.m(MB.PAINT, 0.4)
	for s in [-1, 1]:
		b.box(-0.22, 0.55, s * 0.8, 1.8, 0.2, 0.06, c)
		for q in [[0.66, 0.36, 0.06], [-0.22, -0.2, 0.07], [-1.02, -0.72, 0.1]]:
			b.rod(Vector3(q[0], 0.74, s * 0.78), Vector3(q[1], 1.26, s * 0.66), q[2], c.darkened(0.06))
	b.tbox(-0.2, 1.24, 0, 1.2, 0.06, 1.42, 1.06, 1.3, c.lightened(0.05))
	b.m(MB.FABRIC)
	for s in [-0.36, 0.36]:
		b.tbox(0.12, 0.6, s, 0.46, 0.14, 0.48, 0.46, 0.44, Color(0.3, 0.26, 0.22))
		b.tbox(-0.12, 0.66, s, 0.14, 0.46, 0.46, 0.12, 0.36, Color(0.3, 0.26, 0.22), -0.1)
	b.tbox(-0.66, 0.6, 0, 0.46, 0.16, 1.3, 0.46, 1.26, Color(0.27, 0.24, 0.21))
	b.m(MB.PAINT, 0.4)
	b.box(2.02, 0.28, 0, 0.1, 0.14, 1.72, STEEL_D)
	b.box(-2.02, 0.3, 0, 0.1, 0.14, 1.72, STEEL_D)
	b.box(1.99, 0.46, 0, 0.04, 0.12, 0.8, BLACK)
	for s in [-1, 1]:
		b.tube(Vector3(1.97, 0.5, s * 0.62), Vector3(2.01, 0.5, s * 0.62), 0.1, 0.09, STEEL, 10, BLACK)
		b.box(-2.0, 0.5, s * 0.66, 0.04, 0.12, 0.22, RED.darkened(0.3))
	b.obox(Vector3(0.28, 0.6, 1.2), Vector3(0.84, 0.5, 0.05), Vector3(0, -0.95, 0.04), c)         # open door
	b.pipe([Vector3(0.52, 0.86, 0.36), Vector3(0.5, 1.0, 0.24), Vector3(0.5, 1.0, 0.48), Vector3(0.52, 0.86, 0.36)], 0.014, BLACK, 5)
	for q in [[1.25, 0.86, 0.06], [-1.28, 0.86, 0.04], [1.25, -0.86, 0.02], [-1.28, -0.86, 0.07]]:
		wheel(b, Vector3(q[0], 0.31, q[1] * 0.94), 0.31, 0.2, Color(0.42, 0.36, 0.32), q[2])
	b.m(MB.RUST)
	b.box(0.9, 0.765, 0.3, 0.5, 0.012, 0.46, Color(0.42, 0.28, 0.2))
	b.dent(0, Vector3(1.6, 0.76, 0.5), 0.5, Vector3(0, -0.11, -0.04))
	b.dent(0, Vector3(-1.2, 0.5, 0.84), 0.45, Vector3(0.02, 0, -0.1))
	b.dent(0, Vector3(-0.1, 1.3, 0.3), 0.5, Vector3(0, -0.09, 0))
	b.m(MB.MOSS)
	b.splat(Vector3(-1.5, 0.822, -0.3), Vector3.UP, Vector2(0.42, 0.34), Color(0.5, 0.5, 0.42), 11)
	b.m(-1)


static func _tractor(b: MB) -> void:
	var red := Color(0.6, 0.24, 0.16)
	b.m(MB.PAINT, 0.45)
	b.tbox(0.62, 0.55, 0, 1.5, 0.5, 0.62, 1.46, 0.52, red)
	b.box(1.36, 0.56, 0, 0.06, 0.46, 0.54, BLACK)
	for k in 5:
		b.box(1.4, 0.6 + k * 0.08, 0, 0.02, 0.03, 0.48, STEEL)
		b.box(0.5 + k * 0.14, 0.66, 0.295, 0.06, 0.22, 0.01, BLACK)
	for s in [-1, 1]:
		b.tube(Vector3(1.3, 0.86, s * 0.34), Vector3(1.4, 0.86, s * 0.34), 0.07, 0.075, STEEL_D, 9, WHITE)
		b.tbox(-0.62, 1.0, s * 0.62, 1.1, 0.1, 0.3, 0.8, 0.28, red)
		b.rod(Vector3(-0.1, 1.05, s * 0.42), Vector3(-0.14, 1.78, s * 0.4), 0.06, BLACK)
		b.rod(Vector3(-0.98, 1.05, s * 0.42), Vector3(-0.94, 1.78, s * 0.4), 0.06, BLACK)
	b.box(0.3, 0.42, 0, 2.0, 0.16, 0.34, STEEL_D)
	b.box(-0.55, 0.5, 0, 0.7, 0.4, 0.6, STEEL_D)
	b.box(-0.54, 1.76, 0, 1.1, 0.05, 1.06, red.darkened(0.15))
	b.m(MB.FABRIC)
	b.tbox(-0.56, 0.92, 0, 0.42, 0.1, 0.44, 0.42, 0.4, Color(0.3, 0.26, 0.2))
	b.box(-0.8, 1.0, 0, 0.08, 0.36, 0.42, Color(0.3, 0.26, 0.2))
	b.m(MB.PAINT)
	b.cyl(0.8, 1.04, 0.16, 0.035, 0.035, 0.62, Color(0.3, 0.25, 0.22), 8)
	b.cyl(0.8, 1.64, 0.16, 0.05, 0.05, 0.05, BLACK, 8)
	b.rod(Vector3(-0.06, 1.0, 0), Vector3(-0.22, 1.26, 0), 0.04, BLACK)
	b.tube(Vector3(-0.22, 1.26, 0), Vector3(-0.235, 1.28, 0), 0.17, 0.17, BLACK, 14)
	for s in [-0.62, 0.62]:
		wheel(b, Vector3(-0.6, 0.62, s), 0.62, 0.32, YELLOW.darkened(0.2))
		wheel(b, Vector3(1.0, 0.34, s * 0.82), 0.34, 0.2, YELLOW.darkened(0.2))
	b.m(-1)


## The wardens' pickup: olive cab, canvas over the bed. The front is +X.
static func _truck(b: MB) -> void:
	var c := Color(0.36, 0.41, 0.28)
	b.m(MB.PAINT, 0.5)
	b.box(0, 0.42, 0, 4.7, 0.2, 1.5, BLACK)
	b.tbox(1.95, 0.6, 0, 1.1, 0.52, 1.8, 1.04, 1.7, c)
	b.tbox(0.95, 0.6, 0, 1.3, 0.55, 1.86, 1.3, 1.84, c)
	b.m(MB.CARD, 0.95)
	b.tbox(0.88, 1.15, 0, 1.2, 0.62, 1.8, 0.95, 1.62, Color(0.2, 0.24, 0.27))
	b.m(MB.PAINT, 0.5)
	b.tbox(0.85, 1.75, 0, 1.06, 0.08, 1.7, 0.98, 1.6, c)
	for s in [-1, 1]:
		b.rod(Vector3(1.46, 1.14, s * 0.87), Vector3(1.32, 1.76, s * 0.79), 0.07, c)
		b.rod(Vector3(0.3, 1.14, s * 0.88), Vector3(0.36, 1.76, s * 0.8), 0.1, c)
		b.rod(Vector3(0.95, 1.14, s * 0.89), Vector3(0.95, 1.76, s * 0.81), 0.05, c)
		b.tube(Vector3(2.48, 0.86, s * 0.62), Vector3(2.52, 0.86, s * 0.62), 0.12, 0.12, STEEL_D, 12, glow(Color(1.0, 0.93, 0.72)))
		b.box(-2.36, 0.8, s * 0.78, 0.04, 0.16, 0.14, glow(Color(0.8, 0.1, 0.06)))
		b.tbox(-1.1, 0.62, s * 0.88, 2.6, 0.56, 0.08, 2.6, 0.08, c.darkened(0.06))
		b.box(1.15, 0.9, s * 0.95, 0.16, 0.03, 0.03, BLACK)
		b.rod(Vector3(1.3, 1.2, s * 0.92), Vector3(1.34, 1.24, s * 1.08), 0.03, BLACK)
		b.box(1.36, 1.16, s * 1.1, 0.04, 0.2, 0.12, BLACK)
	b.box(-2.36, 0.62, 0, 0.08, 0.56, 1.8, c.darkened(0.06))
	b.box(2.52, 0.48, 0, 0.14, 0.2, 1.86, BLACK)
	b.box(2.5, 0.74, 0, 0.03, 0.28, 0.9, BLACK)
	for k in 6:
		b.box(2.52, 0.75, -0.38 + k * 0.152, 0.02, 0.26, 0.03, c.lightened(0.1))
	b.m(MB.FABRIC, 0.5)
	var rings: Array = []
	for i in 10:                       # hangs between its hoops, one bay has filled with rain
		var ring: Array = []
		var t := i / 9.0
		var sag := absf(sin(t * PI * 3.0)) * (0.13 if i in [4, 5] else 0.075)
		for q in [[-0.9, 1.15], [-0.94, 1.7], [-0.72, 2.05], [-0.34, 2.13], [0.0, 2.16], [0.34, 2.13], [0.72, 2.05], [0.94, 1.7], [0.9, 1.15 + 0.05 * sin(i * 1.7)]]:
			var top: bool = q[1] > 1.2
			ring.append(Vector3(-2.38 + t * 2.6, float(q[1]) - (sag if top else 0.0), float(q[0]) * (1.0 - (sag * 0.5 if top else 0.0))))
		rings.append(ring)
	b.loft(rings, Color(0.5, 0.49, 0.36), true)
	b.skin([[Vector3(-1.5, 2.1, 0.3), Vector3(-1.1, 2.02, 0.32), Vector3(-0.78, 2.1, 0.3)], [Vector3(-1.5, 2.16, 0.02), Vector3(-1.12, 2.07, 0.0), Vector3(-0.8, 2.15, 0.02)], [Vector3(-1.46, 2.14, -0.24), Vector3(-1.1, 2.05, -0.26), Vector3(-0.8, 2.13, -0.22)]],
		Color(0.42, 0.4, 0.34), false)             # a patch
	for k in 4:
		var x := -2.3 + k * 0.83
		b.pipe([Vector3(x, 1.14, -0.92), Vector3(x, 1.71, -0.96), Vector3(x, 2.06, -0.73), Vector3(x, 2.175, 0), Vector3(x, 2.06, 0.73), Vector3(x, 1.71, 0.96), Vector3(x, 1.14, 0.92)], 0.016, Color(0.36, 0.36, 0.27), 5)
	for q in [-1.45, 1.75]:
		for s in [-0.86, 0.86]:
			wheel(b, Vector3(q, 0.42, s), 0.42, 0.28, c.darkened(0.2))
	b.m(-1)


# ------------------------------------------------------------------ signs, masts, railway
static func _trefoil(b: MB, o: Vector3, r: float) -> void:
	b.tube(o, o + Vector3(0, 0, 0.012), r * 0.22, r * 0.22, BLACK, 8)
	for k in 3:
		var a := k * TAU / 3.0 - PI / 2
		for j in 3:
			var aa := a + (j - 1) * 0.3
			b.obox(o + Vector3(cos(aa), sin(aa), 0) * r * 0.64 + Vector3(0, 0, 0.005), Vector3(r * 0.58, r * 0.34, 0.012), Vector3(0, 0, aa), BLACK, 0.0)


static func _radsign(b: MB, v := 0) -> void:
	b.m(MB.WOOD)
	var lean := [Vector2(0.06, 0.05), Vector2(-0.17, 0.03), Vector2(0.1, -0.13)][v % 3] as Vector2
	b.plank(Vector3(0, -0.02, -0.03), Vector3(0.02, 1.36, -0.03), Vector3.RIGHT, 0.085, 0.065, WOOD_D, 0.0, 0.06 if v % 3 == 2 else 0.0)
	b.m(MB.RUBBER)
	var from := b.v.size()
	var keep := b.age
	b.age = 0.0
	b.m(MB.PAINT)
	b.sheet(Vector3(-0.33, 0.83, 0.022), Vector3(0.33, 0.87, 0.022), Vector3(0.31, 1.42, 0.022), Vector3(-0.34, 1.38, 0.022), YELLOW, 0.0, 0.0, 5, 5)
	_trefoil(b, Vector3(0, 1.125, 0.026), 0.2)
	b.age = keep
	b.m(MB.RUBBER)
	for k in 1 + v % 3 * 2:             # somebody has tried his gun on it
		b.splat(Vector3(b.rnd(-0.26, 0.26), b.rnd(0.92, 1.34), 0.044), Vector3(0, 0, 1), Vector2(0.017, 0.017), Color(0.03, 0.03, 0.03), 6)
	var c := Vector3(0.3 if v % 2 == 0 else -0.3, 1.36 if v % 3 < 2 else 0.9, 0.0)
	b.dent(from, c, 0.22, Vector3(0, 0, 0.13 if v % 2 == 0 else -0.12))
	b.dent(from, Vector3(-c.x * 0.7, 1.0, 0.0), 0.14, Vector3(0, 0, -0.035))
	b.settle(lean, 0.1 * (v % 3 - 1))
	b.m(-1)


static func _mast(b: MB) -> void:
	var segs := 9
	var sh := 1.6
	b.m(MB.CONCRETE)
	b.box(0, 0, 0, 2.0, 0.18, 2.0, Color(0.46, 0.46, 0.45))
	b.m(MB.PAINT)
	for k in segs:
		var w0 := lerpf(1.6, 0.35, float(k) / segs) * 0.5
		var w1 := lerpf(1.6, 0.35, float(k + 1) / segs) * 0.5
		var y := 0.18 + k * sh
		var col := Color(0.74, 0.73, 0.7) if k % 2 == 1 else Color(0.62, 0.24, 0.18)
		for c in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
			b.rod(Vector3(c.x * w0, y, c.y * w0), Vector3(c.x * w1, y + sh, c.y * w1), 0.075, col)
		for f in 4:
			var an := f * PI / 2
			var nn := Vector3(cos(an), 0, sin(an))
			var td := Vector3(-sin(an), 0, cos(an))
			b.rod(nn * w1 - td * w1 + Vector3(0, y + sh, 0), nn * w1 + td * w1 + Vector3(0, y + sh, 0), 0.04, STEEL)
			for s: float in [-1.0, 1.0]:
				var p := nn * w0 - td * w0 * s + Vector3(0, y, 0)
				var q := nn * w1 + td * w1 * s + Vector3(0, y + sh, 0)
				if b.odds(0.1):          # rusted through: only the upper half still hangs there
					b.rod(q, q.lerp(p, 0.4) - Vector3(0, 0.22, 0) + nn * 0.12, 0.03, STEEL)
				elif b.odds(0.16):
					var m3 := p.lerp(q, 0.5) + nn * 0.1
					b.rod(p, m3, 0.03, STEEL)
					b.rod(m3, q, 0.03, STEEL)
				else:
					b.rod(p, q, 0.03, STEEL)
	var top := 0.18 + segs * sh
	for k in int(top / 0.4):
		if not b.odds(0.12):
			b.rod(Vector3(0.1, 0.4 + k * 0.4, 0.1), Vector3(0.1, 0.4 + k * 0.4, -0.1), 0.025, STEEL)
	b.cyl(0, top, 0, 0.03, 0.02, 2.2, STEEL, 6)
	b.lathe(Vector3(0.35, top - 2.0, 0), [Vector2(0.02, 0), Vector2(0.2, 0.05), Vector2(0.34, 0.16)], WHITE, 14, Basis(Vector3(0, 0, 1), -PI / 2))
	b.m(MB.RUBBER)
	b.cable(Vector3(0.5, 5.0, 0.3), Vector3(1.4, 0.3, 1.5), 0.3, 0.02, BLACK)
	b.cable(Vector3(0.3, 8.0, -0.2), Vector3(0.62, 2.6, 0.62), -0.5, 0.016, BLACK, 7)       # torn loose, swings along the side
	b.m(MB.PAINT)
	b.box(0, top + 2.15, 0, 0.16, 0.16, 0.16, blink(Color(1.0, 0.2, 0.14)))
	b.m(-1)


static func _relay(b: MB, v := 0) -> void:
	var c := Color(0.5, 0.55, 0.54)
	b.m(MB.CONCRETE)
	b.box(0, 0, 0, 1.0, 0.12, 0.75, Color(0.45, 0.45, 0.44))
	b.m(MB.RUBBER)
	b.box(0, 0.16, 0.02, 0.76, 1.2, 0.515, Color(0.06, 0.06, 0.065), 0.0)
	b.m(MB.PAINT)
	var from := b.v.size()
	b.box(0, 0.12, -0.02, 0.84, 1.3, 0.5, c)
	b.tbox(0, 1.42, 0, 0.94, 0.09, 0.68, 0.86, 0.6, c.darkened(0.2))
	b.dent(from, Vector3(0.42, 1.0, 0.1), 0.26, Vector3(-0.06, 0, 0))
	b.dent(from, Vector3(-0.2, 1.5, 0.3), 0.3, Vector3(0, -0.07, -0.02))
	for s: float in [-1.0, 1.0]:
		var leaf := b.v.size()
		b.m(MB.PAINT)
		b.box(s * 0.205, 0.18, 0.285, 0.385, 1.16, 0.02, c.lightened(0.05))
		for k in 4:
			b.box(s * 0.205, 1.02 + k * 0.06, 0.3, 0.26, 0.022, 0.012, BLACK)
		if s < 0.0:
			b.box(-0.2, 0.5, 0.3, 0.2, 0.16, 0.008, YELLOW)
		if s > 0.0 or v == 2:       # a door stands open and hangs from one hinge
			var hinge := Vector3(s * 0.4, 1.3, 0.285)
			var bs := Basis(Vector3(0, 0, 1), -s * 0.06) * Basis(Vector3.UP, s * [0.95, 0.45, 1.5][v % 3])
			b.warp(leaf, func(p: Vector3) -> Vector3: return bs * (p - hinge) + hinge)
	b.m(MB.PAINT)
	for k in 3:                         # what is behind the door
		b.box(0.2, 0.34 + k * 0.32, 0.25, 0.28, 0.2, 0.06, [STEEL_D, Color(0.3, 0.36, 0.33), STEEL][k], 0.0)
	b.box(0.3, 0.92, 0.285, 0.06, 0.06, 0.02, blink(Color(0.3, 1.0, 0.45)))
	b.m(MB.RUBBER)
	for k in 3:
		b.pipe([Vector3(0.1 + k * 0.08, 0.9 - k * 0.2, 0.28), Vector3(0.12 + k * 0.07, 0.6 - k * 0.14, 0.4), Vector3(0.05 + k * 0.12, 0.2, 0.42 + k * 0.04), Vector3(0.1 + k * 0.1, 0.13, 0.36)], 0.012, [BLACK, RED.darkened(0.3), BLUE.darkened(0.3)][k], 4)
	b.cable(Vector3(0.3, 1.45, -0.2), Vector3(1.3, 1.9, -1.2), 0.25, 0.025, BLACK)
	b.pipe([Vector3(-0.3, 0.25, -0.28), Vector3(-0.4, 0.06, -0.5), Vector3(-0.9, 0.03, -0.7), Vector3(-1.5, 0.03, -0.5)], 0.028, BLACK, 6)
	b.m(-1)


## Track of length ln along +X from the origin.
static func rails(ln: float) -> ArrayMesh:
	var key := "rails %d" % int(ln * 10.0)
	if not _c.has(key):
		_c[key] = ModelLib.find("props", key)
	if _c[key]:
		return _c[key]
	var b := MB.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	b.old(1.0, 51)
	for i in int(ln / 0.66):
		b.m(MB.WOOD)
		b.rbox(0.33 + i * 0.66, 0.0, rng.randf_range(-0.04, 0.04), 0.25, 0.09, 1.9, rng.randf_range(-0.03, 0.03), Color(0.34, 0.28, 0.22).darkened(rng.randf() * 0.2))
		b.m(MB.PAINT)
		for zz in [-0.6, 0.6]:
			b.box(0.33 + i * 0.66, 0.09, zz, 0.17, 0.02, 0.2, Color(0.36, 0.25, 0.19))
	for zz in [-0.6, 0.6]:
		b.m(MB.RUST, 0.6)
		b.box(ln * 0.5, 0.1, zz, ln, 0.025, 0.14, Color(0.46, 0.34, 0.27))
		b.box(ln * 0.5, 0.12, zz, ln, 0.06, 0.03, Color(0.4, 0.3, 0.25))
		b.m(MB.PAINT, 0.8, 0.8)
		b.box(ln * 0.5, 0.175, zz, ln, 0.03, 0.065, Color(0.56, 0.54, 0.52))
	_c[key] = b.commit()
	return _c[key]


## sd: every car has had its own life (what is missing, patched, rusted through).
static func boxcar(ln: float, col: Color, open: bool, sd := 0) -> ArrayMesh:
	var key := "boxcar %d %s %s %d" % [int(ln * 10.0), col.to_html(false), "open" if open else "shut", sd]
	if not _c.has(key):
		_c[key] = ModelLib.find("props", key)
	if _c[key] == null:
		_c[key] = _boxcar(ln, col, open, sd)
	return _c[key]


static func _boxcar(ln: float, col: Color, open: bool, sd: int) -> ArrayMesh:
	var b := MB.new()
	b.old(1.0, hash([int(ln * 10.0), col.to_html(), open, sd]))
	var worse := b.rnd(0.6, 1.9)
	col = b.tone(col, 1.2)
	var w := 2.25
	var bl := ln - 0.3
	var y0 := 0.72
	var h := 2.15
	b.m(MB.RUBBER)
	b.age = 0.0              # the dark inside, seen where boards are gone
	for s: float in [-1.0, 1.0]:
		var lx := bl * 0.5 - 0.88
		b.box(s * (0.84 + lx * 0.5), y0 + 0.06, 0, lx, h - 0.1, w - 0.22, Color(0.05, 0.045, 0.045), 0.0)
	b.age = 1.0
	b.m(MB.PAINT, 0.42)
	b.box(0, y0 - 0.02, 0, bl, 0.12, w, col.darkened(0.35))
	# body: boards between steel ribs, some gone, some broken, some closed with a sheet of iron
	var ribs := int(bl / 1.15)
	for s: float in [-1.0, 1.0]:
		var z := s * (w * 0.5 - 0.005)
		for t: float in [-1.0, 1.0]:
			var x0 := minf(t * 0.82, t * bl * 0.5)
			var x1 := maxf(t * 0.82, t * bl * 0.5)
			b.m(MB.WOOD, 0.42)
			b.boards(Vector3(x1 if s > 0.0 else x0, y0 + 0.1, z), Vector3(0, h - 0.1, 0), Vector3(-s * (x1 - x0), 0, 0), 0.05, 0.25, col.darkened(0.05),
				{"gap": 0.016, "jut": 0.006, "miss": 0.06 * worse, "broken": 0.09 * worse, "loose": 0.08, "skew": 0.06})
			if b.odds(0.55):
				var x := lerpf(x0, x1, b.rnd(0.3, 0.7))
				var y := y0 + b.rnd(0.12, 1.15)
				var pw := b.rnd(0.3, 0.66)
				b.m(MB.CORR if b.odds(0.5) else MB.PAINT, 0.45)
				var tl := b.rnd(-0.07, 0.07)
				b.sheet(Vector3(x - pw * s, y - tl, z + s * 0.062), Vector3(x + pw * s, y + tl, z + s * 0.062), Vector3(x + (pw - tl) * s, y + 0.8 + tl, z + s * 0.062), Vector3(x - (pw + tl) * s, y + 0.8 - tl, z + s * 0.062),
					[Color(0.46, 0.47, 0.46), Color(0.42, 0.3, 0.23), Color(0.34, 0.4, 0.36)][b._rng.randi() % 3], 0.012, 0.1)
		b.m(MB.PAINT, 0.42)
		for i in ribs + 1:
			var x := -bl * 0.5 + 0.05 + i * (bl - 0.1) / ribs
			if absf(x) > 0.7:
				b.box(x, y0, s * (w * 0.5 + 0.02), 0.09, h, 0.07, col.darkened(0.28))
		b.box(0, y0 + h - 0.1, s * (w * 0.5 + 0.02), bl, 0.12, 0.07, col.darkened(0.28))
		b.box(s * (bl * 0.5 - 0.03), y0 + 0.1, 0, 0.06, h - 0.1, w - 0.06, col.darkened(0.08))
		for k in 3:
			b.box(s * (bl * 0.5 + 0.02), y0 + 0.4 + k * 0.6, 0, 0.05, 0.08, w, col.darkened(0.28))
		# door
		var shift := 1.5 if open and s > 0 else 0.0
		if shift > 0.0:
			b.m(MB.RUBBER)
			b.box(0, y0 + 0.12, s * (w * 0.5 - 0.5), 1.64, h - 0.2, 0.05, Color(0.05, 0.05, 0.05))
			b.m(MB.PLANKS)
			b.box(0, y0 + 0.1, s * (w * 0.5 - 0.26), 1.6, 0.03, 0.5, MB.RAW)
		b.m(MB.PAINT, 0.42)
		var leaf := b.v.size()
		b.box(shift, y0 + 0.08, s * (w * 0.5 + 0.065), 1.62, h - 0.18, 0.05, col.lightened(0.05))
		for k in 3:
			b.box(shift - 0.72 + k * 0.72, y0 + 0.08, s * (w * 0.5 + 0.1), 0.08, h - 0.18, 0.03, col.darkened(0.25))
		b.rod(Vector3(shift - 0.7, y0 + 0.2, s * (w * 0.5 + 0.1)), Vector3(shift, y0 + h - 0.3, s * (w * 0.5 + 0.1)), 0.06, col.darkened(0.25), 0.03)
		b.dent(leaf, Vector3(shift + 0.35, y0 + 0.7, s * (w * 0.5 + 0.09)), 0.34, Vector3(0, 0, -s * 0.05))
		if shift > 0.0:          # a roller is gone: the leaf hangs down at one end
			var bs := Basis(Vector3(0, 0, 1), 0.045)
			var hang := Vector3(shift - 0.8, y0 + h - 0.1, 0)
			b.warp(leaf, func(p: Vector3) -> Vector3: return bs * (p - hang) + hang)
		b.box(0.6, y0 + h - 0.04, s * (w * 0.5 + 0.1), 3.6, 0.06, 0.06, STEEL_D)
	# roof with a walkway, half of it rotten
	b.m(MB.PAINT, 0.42)
	var roof := b.v.size()
	for s: float in [-1.0, 1.0]:
		var rw := w * 0.5 + 0.08
		var rl := bl * 0.5 + 0.06
		b.sheet(Vector3(-rl * s, y0 + h, rw * s), Vector3(rl * s, y0 + h, rw * s), Vector3(rl * s, y0 + h + 0.26, 0), Vector3(-rl * s, y0 + h + 0.26, 0), Color(0.4, 0.41, 0.41), 0.014, 0.0, maxi(4, int(bl / 1.1)), 1)
	b.dent(roof, Vector3(bl * 0.22, y0 + h + 0.1, 0.6), 0.5, Vector3(0, -0.09, 0))
	b.box(0, y0 + h - 0.02, 0, bl + 0.12, 0.04, w + 0.12, Color(0.34, 0.35, 0.35))
	for s: float in [-1.0, 1.0]:          # rusted through here and there, moss on the side the sun does not reach
		var nn := Vector3(0, 0.977, s * 0.211)
		for k in 2:
			var z := b.rnd(0.3, 0.9)
			var at := Vector3(b.rnd(-0.42, 0.42) * bl, y0 + h + 0.26 * (1.0 - z / (w * 0.5 + 0.08)), s * z) + nn * 0.026
			if b.odds(0.46 * worse):
				b.m(MB.RUST, 0.4)
				b.splat(at, nn, Vector2(b.rnd(0.4, 0.95), b.rnd(0.22, 0.4)), Color(0.48, 0.34, 0.26), 11)
				if b.odds(0.4):
					b.m(MB.RUBBER)
					b.splat(at + nn * 0.004, nn, Vector2(b.rnd(0.16, 0.34), b.rnd(0.1, 0.2)), Color(0.05, 0.045, 0.045), 9)
			elif b.odds(0.3):
				b.m(MB.MOSS, 0.5)
				b.splat(at, nn, Vector2(b.rnd(0.4, 0.8), b.rnd(0.2, 0.34)), Color(0.35, 0.37, 0.25), 11)
	for s: float in [-1.0, 1.0]:          # gable ends
		b.quad(Vector3(s * bl * 0.5, y0 + h, -w * 0.5), Vector3(s * bl * 0.5, y0 + h, w * 0.5), Vector3(s * bl * 0.5, y0 + h + 0.25, 0.02), Vector3(s * bl * 0.5, y0 + h + 0.25, -0.02), col.darkened(0.2), Vector3(0, y0 + h, 0))
	b.m(MB.WOOD)
	var x := -bl * 0.5
	while x < bl * 0.5 - 0.5:
		var l := minf(b.rnd(1.6, 2.6), bl * 0.5 - x)
		for z: float in [-0.11, 0.11]:
			if b.odds(0.8):
				b.plank(Vector3(x + 0.02, y0 + h + 0.275, z), Vector3(x + l - 0.02, y0 + h + 0.275, z), Vector3(0, 0, 1), 0.19, 0.035, WOOD, 0.0, 0.12 if b.odds(0.22) else 0.0)
		x += l
	for s: float in [-1.0, 1.0]:          # the plate with the number, most have lost it
		if b.odds(0.45):
			b.m(MB.PAINT, 0.45)
			b.obox(Vector3(-bl * 0.32, y0 + 1.4, s * (w * 0.5 + 0.065)), Vector3(0.62, 0.26, 0.014), Vector3(0, 0, b.rnd(-0.12, 0.12)), Color(0.5, 0.48, 0.42), 0.0)
			b.daub(Vector3(-bl * 0.32 - s * 0.22, y0 + 1.38, s * (w * 0.5 + 0.075)), Vector3(-bl * 0.32 + s * 0.2, y0 + 1.38, s * (w * 0.5 + 0.075)), Vector3(-bl * 0.32 + s * 0.2, y0 + 1.46, s * (w * 0.5 + 0.075)), Vector3(-bl * 0.32 - s * 0.22, y0 + 1.46, s * (w * 0.5 + 0.075)), Color(0.12, 0.12, 0.12), 0.75)
	b.m(MB.RUST, 0.45)
	b.box(0, 0.5, 0, bl * 0.98, 0.2, 0.5, Color(0.28, 0.24, 0.22))
	for s in [-1, 1]:
		var cx: float = s * (bl * 0.5 - 1.35)
		for zz in [-0.72, 0.72]:
			b.box(cx, 0.36, zz, 1.7, 0.2, 0.1, Color(0.26, 0.22, 0.2))
			for k in [-0.55, 0.55]:
				b.tube(Vector3(cx + k, 0.4, zz * 0.78), Vector3(cx + k, 0.4, zz * 0.9), 0.37, 0.37, Color(0.34, 0.29, 0.26), 18)
				b.tube(Vector3(cx + k, 0.4, zz * 0.9), Vector3(cx + k, 0.4, zz * 1.12), 0.11, 0.1, Color(0.24, 0.2, 0.19), 8)
		b.box(s * (bl * 0.5 + 0.1), 0.56, 0, 0.3, 0.16, 0.2, STEEL_D)
		for zz in [-0.75, 0.75]:
			b.tube(Vector3(s * bl * 0.5, 0.66, zz), Vector3(s * (bl * 0.5 + 0.2), 0.66, zz), 0.05, 0.05, STEEL_D, 8)
			b.tube(Vector3(s * (bl * 0.5 + 0.2), 0.66, zz), Vector3(s * (bl * 0.5 + 0.24), 0.66, zz), 0.15, 0.15, STEEL_D, 12)
	var tilt := Basis(Vector3(1, 0, 0), b.rnd(-0.02, 0.02))      # springs gone on one side
	b.warp(0, func(p: Vector3) -> Vector3: return tilt * (p - Vector3(0, 0.6, 0)) + Vector3(0, 0.6, 0) if p.y > 0.7 else p)
	return b.commit()


static func _tower(b: MB) -> void:
	var h := 5.2
	b.m(MB.PAINT, 0.4)
	for k in 4:
		var a := k * PI / 2 + PI / 4
		var a2 := a + PI / 2
		var f := Vector3(cos(a), 0, sin(a))
		var f2 := Vector3(cos(a2), 0, sin(a2))
		b.rod(f * 1.3, f * 0.95 + Vector3(0, h, 0), 0.15, Color(0.4, 0.36, 0.33))
		for j in 2:
			var y0 := 0.5 + j * 2.35
			var y1 := y0 + 2.1
			var r0 := lerpf(1.3, 0.95, y0 / h)
			var r1 := lerpf(1.3, 0.95, y1 / h)
			b.rod(f * r0 + Vector3(0, y0, 0), f2 * r1 + Vector3(0, y1, 0), 0.05, STEEL_D)
			if k == 0 and j == 0:         # broken off at the foot
				b.rod(f * r1 + Vector3(0, y1, 0), (f * r1).lerp(f2 * r0, 0.62) + Vector3(0.1, y0 + 0.5, 0.16), 0.05, STEEL_D)
			else:
				b.rod(f2 * r0 + Vector3(0, y0, 0), f * r1 + Vector3(0, y1, 0), 0.05, STEEL_D)
			b.rod(f * r1 + Vector3(0, y1, 0), f2 * r1 + Vector3(0, y1, 0), 0.07, STEEL_D)
		b.m(MB.CONCRETE)
		b.box(f.x * 1.3, 0, f.z * 1.3, 0.5, 0.2, 0.5, Color(0.45, 0.45, 0.44))
		b.m(MB.PAINT, 0.4)
	b.cyl(0, h - 0.06, 0, 1.75, 1.75, 0.07, STEEL_D, 24)
	b.m(MB.RUST, 0.45)
	var tank := b.v.size()
	b.lathe(Vector3(0, h, 0), [Vector2(1.35, 0), Vector2(1.36, 0.05), Vector2(1.36, 0.75), Vector2(1.39, 0.77), Vector2(1.39, 0.83), Vector2(1.36, 0.85), Vector2(1.36, 1.55), Vector2(1.39, 1.57),
		Vector2(1.39, 1.63), Vector2(1.36, 1.65), Vector2(1.36, 2.3), Vector2(1.5, 2.3), Vector2(1.46, 2.38), Vector2(0.15, 3.05), Vector2(0, 3.08)], Color(0.5, 0.4, 0.34), 24)
	b.dent(tank, Vector3(0.95, h + 2.55, 0.75), 0.5, Vector3(0, -0.16, 0))
	# plates welded over the holes, and what still runs out below them
	for q in [[0.5, 0.5, 0.34, 0.3], [1.15, 1.2, 0.42, 0.26], [2.5, 0.7, 0.4, 0.4], [-0.5, 1.75, 0.36, 0.3]]:
		var a: float = q[0]
		var hw: float = q[2] * 0.5 / 1.38
		var p := func(u: float, y: float) -> Vector3: return Vector3(cos(a + u) * 1.392, h + y, sin(a + u) * 1.392)
		var y0: float = q[1]
		var y1: float = y0 + q[3] * 1.5
		b.m(MB.PAINT, 0.45)
		var pc: Color = [Color(0.42, 0.46, 0.46), Color(0.36, 0.42, 0.36), Color(0.5, 0.38, 0.28), Color(0.45, 0.46, 0.44)][int(y0 * 10.0) % 4]
		for s: float in [-1.0, 0.0]:
			b.quad(p.call((s + 1.0) * hw, y0 + 0.02 * s), p.call(s * hw, y0), p.call(s * hw, y1), p.call((s + 1.0) * hw, y1 - 0.03 * s), pc, Vector3(0, h + y0, 0))
		b.m(MB.RUST)
		b.quad(p.call(hw * 0.4, y0), p.call(-hw * 0.5, y0), p.call(-hw * 0.16, maxf(0.06, y0 - 0.7)), p.call(hw * 0.12, maxf(0.06, y0 - 0.7)), Color(0.28, 0.19, 0.14), Vector3(0, h + y0, 0))
	b.m(MB.PAINT)
	for k in 14:
		var a := k * TAU / 14.0
		if k == 3:               # somebody went through the railing here
			continue
		var out_ := b.rnd(1.67, 1.74)
		b.rod(Vector3(cos(a) * 1.7, h, sin(a) * 1.7), Vector3(cos(a) * out_, h + 0.75, sin(a) * out_), 0.035, STEEL)
		var a1 := a + TAU / 14.0
		for yy: float in [0.4, 0.75]:
			if k == 2:
				b.rod(Vector3(cos(a) * 1.7, h + yy, sin(a) * 1.7), Vector3(cos(a1) * 1.85, h + yy - 0.5, sin(a1) * 1.85), 0.03, STEEL)
			elif not b.odds(0.08):
				b.rod(Vector3(cos(a) * 1.7, h + yy, sin(a) * 1.7), Vector3(cos(a1) * 1.7, h + yy, sin(a1) * 1.7), 0.03, STEEL)
	for s in [-0.18, 0.18]:
		b.rod(Vector3(1.0 + s, 0.1, 1.15 - s), Vector3(0.95 + s, h + 0.7, 1.05 - s), 0.035, STEEL)
	for k in 14:
		if k in [5, 9]:
			continue
		var t := 0.09 if k == 3 else 0.0
		b.rod(Vector3(0.82, 0.35 + k * 0.38 - t, 1.33), Vector3(1.18, 0.35 + k * 0.38 + t, 0.97), 0.028, STEEL)
	b.cyl(0, 0, 0, 0.09, 0.09, h, Color(0.34, 0.28, 0.25), 8)
	b.m(-1)


static func _rubble(b: MB, rng: RandomNumberGenerator) -> void:
	for k in 9:
		var s := rng.randf_range(0.1, 0.34) * (1.0 if k < 4 else 0.5)
		b.m(MB.CONCRETE if k % 3 else MB.BRICK)
		b.obox(Vector3(rng.randf_range(-0.5, 0.5), s * 0.28, rng.randf_range(-0.45, 0.45)), Vector3(s * 1.3, s * 0.7, s), Vector3(rng.randf_range(-0.5, 0.5), rng.randf() * TAU, rng.randf_range(-0.5, 0.5)), Color(0.5, 0.49, 0.47), 0.02)
	b.m(MB.RUST)
	b.pipe([Vector3(-0.3, 0.1, 0.1), Vector3(0.0, 0.32, 0.05), Vector3(0.3, 0.2, -0.2)], 0.014, Color(0.45, 0.3, 0.22), 5)
	b.m(-1)


# ------------------------------------------------------------------ events and side work
static func _airdrop(b: MB) -> void:
	b.m(MB.PAINT)
	b.box(0, 0.08, 0, 1.1, 0.66, 0.86, OLIVE)
	for x in [-0.38, 0.38]:
		b.box(x, 0, 0, 0.1, 0.78, 0.92, OLIVE_D)
	b.box(0, 0.36, 0, 1.14, 0.08, 0.9, OLIVE_D)
	b.m(MB.FABRIC)
	for x in [-0.16, 0.16]:
		b.box(x, 0.05, 0, 0.05, 0.71, 0.9, Color(0.72, 0.68, 0.5))
	b.m(MB.CARD)
	b.box(0, 0.5, 0.435, 0.24, 0.16, 0.008, Color(0.76, 0.74, 0.66), 0.0)
	b.m(MB.PAINT)
	b.cyl(0.42, 0.78, 0.3, 0.035, 0.03, 0.09, blink(Color(1.0, 0.32, 0.16)), 8)
	b.m(-1)


static func _chute(b: MB) -> void:
	b.m(MB.FABRIC)
	var cols := _gores()
	var dark: Array = cols.map(func(c): return (c as Color).darkened(0.35))
	var rings: Array = []
	var inner: Array = []
	for q in [[2.05, 2.75], [2.06, 3.1], [1.85, 3.5], [1.4, 3.85], [0.8, 4.06], [0.2, 4.12]]:
		var ring: Array = []
		for k in 8:
			for e: float in [0.0, 0.25, 0.5, 0.75, 0.999]:
				var a := TAU * (k + e) / 8.0
				var r: float = q[0] * (0.94 + 0.09 * sin(e * PI))      # every panel bulges
				ring.append(Vector3(cos(a) * r, q[1] - (0.1 * sin(e * PI) if q[1] < 2.8 else 0.0), -sin(a) * r))
		rings.append(ring)
		inner.append(ring.map(func(p): return Vector3(p.x * 0.985, p.y - 0.02, p.z * 0.985)))
	b.loft(rings, cols[0], false, false, cols)
	b.loft(inner, dark[0], false, true, dark)
	for k in 8:
		var a := TAU * k / 8.0
		b.tube(Vector3(cos(a) * 0.4, 0.75, -sin(a) * 0.3), Vector3(cos(a) * 1.93, 2.76, -sin(a) * 1.93), 0.01, 0.01, Color(0.75, 0.74, 0.68), 4)
	b.m(-1)


## Orange and white panels, five points each.
static func _gores() -> Array:
	var cols: Array = []
	for k in 8:
		for e in 5:
			cols.append(Color(0.82, 0.4, 0.13) if k % 2 == 0 else Color(0.8, 0.77, 0.69))
	return cols


## The canopy after landing: it lies in folds beside the crate (the crate stands at 0, 0).
static func _chute_down(b: MB, rng: RandomNumberGenerator) -> void:
	b.m(MB.FABRIC)
	var cols := _gores()
	var o := Vector3(2.75, 0, 0.75)
	var rings: Array = []
	var ph := rng.randf() * TAU
	for i in 9:
		var f := i / 8.0
		var ring: Array = []
		for k in 8:
			for e in 5:
				var a: float = TAU * (k + minf(e * 0.25, 0.999)) / 8.0
				var rim := 1.0 + 0.2 * sin(a * 2.0 + ph) + 0.12 * sin(a * 5.0 + ph * 2.0) + 0.05 * sin(a * 11.0)
				var r := lerpf(1.75, 0.05, f) * rim
				var fold := absf(sin(a * 8.0 + sin(f * 5.0 + a * 2.0 + ph) * 0.9))
				var lump := maxf(0.0, sin(f * 7.0 + a * 3.0 + ph)) * 0.16 + maxf(0.0, sin(a * 2.0 - f * 4.0)) * 0.12
				var h := 0.012 if i == 0 else 0.05 + (fold * 0.17 + lump) * sin(minf(1.0, f * 1.6 + 0.15) * PI * 0.62)
				ring.append(o + Vector3(cos(a) * r * 1.25, h, -sin(a) * r * 0.95))
		rings.append(ring)
	b.loft(rings, cols[0], false, false, cols)
	for k in 7:
		var a := PI + (k - 3) * 0.28
		var to: Vector3 = o + Vector3(cos(a) * 2.0, 0.05, -sin(a) * 1.6)
		var from := Vector3(0.35, 0.5, (k - 3) * 0.08)
		b.pipe([from, Vector3(0.62 + 0.02 * k, 0.1, 0.1 + (k - 3) * 0.09), from.lerp(to, 0.55) * Vector3(1, 0, 1) + Vector3(0, 0.03, sin(k * 2.1) * 0.12), to],
			0.009, Color(0.75, 0.74, 0.68), 4)
	b.m(-1)


static func _flare(b: MB) -> void:
	b.m(MB.CARD)
	b.obox(Vector3(0, 0.17, 0), Vector3(0.05, 0.36, 0.05), Vector3(0, 0, 0.22), Color(0.72, 0.16, 0.12))
	b.obox(Vector3(0.012, 0.09, 0), Vector3(0.056, 0.05, 0.056), Vector3(0, 0, 0.22), WHITE)
	b.m(-1)


static func _cache(b: MB) -> void:
	b.m(MB.DIRT)
	b.ellipsoid(Vector3(0, -0.02, 0), Vector3(0.62, 0.17, 0.48), Color(0.5, 0.48, 0.46))
	b.m(MB.WOOD)
	b.obox(Vector3(-0.05, 0.16, 0.05), Vector3(0.5, 0.05, 0.14), Vector3(0.1, 0.4, 0.06), WOOD)
	b.cyl(0.42, 0.02, -0.22, 0.018, 0.018, 0.8, WOOD_L, 6)
	b.m(MB.FABRIC)
	b.box(0.42, 0.6, -0.14, 0.02, 0.2, 0.16, RED)
	b.m(-1)


static func _probe(b: MB, finder: bool) -> void:
	b.m(MB.PAINT)
	for k in 3:
		var a := k * TAU / 3.0 + 0.4
		b.rod(Vector3(cos(a) * 0.05, 0.78, sin(a) * 0.05), Vector3(cos(a) * 0.36, 0.0, sin(a) * 0.36), 0.03, BLACK)
		b.box(cos(a) * 0.36, 0, sin(a) * 0.36, 0.07, 0.02, 0.07, BLACK)
	b.box(0, 0.74, 0, 0.32, 0.24, 0.24, OLIVE)
	b.box(0, 0.98, 0, 0.34, 0.02, 0.26, OLIVE_D)
	b.box(-0.05, 0.8, 0.122, 0.16, 0.1, 0.01, BLACK)
	for k in 2:
		b.tube(Vector3(0.1, 0.8 + k * 0.08, 0.12), Vector3(0.1, 0.8 + k * 0.08, 0.145), 0.018, 0.016, STEEL, 7)
	if finder:
		var pts: Array = []
		for k in 17:
			var a := k * TAU / 16.0 - PI * 0.5
			pts.append(Vector3(cos(a) * 0.26, 1.32 + sin(a) * 0.26, 0))
		b.pipe(pts, 0.013, STEEL, 5)
		b.cyl(0, 0.98, 0, 0.02, 0.02, 0.1, STEEL, 6)
	else:
		b.cyl(0.08, 1.0, 0, 0.012, 0.006, 0.75, STEEL, 5)
		b.cyl(-0.07, 1.0, 0.0, 0.045, 0.05, 0.08, BLACK, 8)
	b.box(-0.1, 0.92, 0.125, 0.035, 0.035, 0.012, blink(Color(0.35, 0.85, 1.0)))
	b.m(-1)


static func _grenade(b: MB) -> void:
	b.m(MB.PAINT)
	b.ellipsoid(Vector3(0, 0, 0), Vector3(0.062, 0.078, 0.062), OLIVE)
	b.cyl(0, 0.07, 0, 0.022, 0.022, 0.035, STEEL_D, 6)
	b.rod(Vector3(0.02, 0.1, 0), Vector3(0.07, 0.02, 0), 0.016, STEEL)
	b.m(-1)


static func _casing(b: MB, v: int) -> void:
	b.m(MB.PAINT, 0.9, 0.9)
	if v == 1:
		b.tube(Vector3(0, 0.014, -0.035), Vector3(0, 0.014, 0.035), 0.016, 0.016, Color(0.62, 0.16, 0.12), 7, Color(0.75, 0.6, 0.3))
	else:
		b.tube(Vector3(0, 0.01, -0.025), Vector3(0, 0.01, 0.025), 0.01, 0.008, Color(0.82, 0.64, 0.28), 6)
	b.m(-1)


static func _lantern(b: MB) -> void:
	b.m(MB.PAINT)
	b.cyl(0, 0, 0, 0.07, 0.06, 0.05, STEEL_D, 9)
	b.cyl(0, 0.05, 0, 0.045, 0.045, 0.11, glow(Color(1.0, 0.8, 0.5)), 9)
	b.cyl(0, 0.16, 0, 0.07, 0.03, 0.05, STEEL_D, 9)
	for k in 4:
		var a := k * PI * 0.5
		b.rod(Vector3(cos(a) * 0.058, 0.04, sin(a) * 0.058), Vector3(cos(a) * 0.058, 0.17, sin(a) * 0.058), 0.01, STEEL_D)
	b.pipe([Vector3(-0.06, 0.18, 0), Vector3(-0.05, 0.27, 0), Vector3(0.05, 0.27, 0), Vector3(0.06, 0.18, 0)], 0.006, STEEL_D, 4)
	b.m(-1)


static func _palisade(b: MB, _rng: RandomNumberGenerator) -> void:
	Palisade3D.stretch(b, -1.5, 1.5, true)          # a sample for the lab; the camp's fence is built in one piece
	b.m(-1)
