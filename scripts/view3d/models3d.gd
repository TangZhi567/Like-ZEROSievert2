class_name Models3D
extends RefCounted
## Everything the town places by name: INFO knows the footprints of all of them, furniture, fences and doors are put
## together here, what stands in the streets in street3d.gd, the camp's yard in yard3d.gd. One mesh per model, built with
## MB; every part says what it is made of (S.paint, S.wood, S.cloth, S.glass ...), nothing is guessed from its colour.
## The front of a model looks to +Z (south) at rot 0; rot turns it in quarter turns (1: +X, 2: -Z, 3: -X).
## Units: metres, the origin is the middle of the footprint on the floor.
## The alpha of a colour says what kind of surface it is (see the shader): g() glows, pw() glows while the town has
## power, bl() blinks, mesh() is wire mesh.

## name: [width, depth, cover, sound, collider radius in px (thin things)]. Width and depth in cells.
## cover: 0 walk through, 1 stops people, 2 also bullets, 3 also sight, 4 people and sight but not bullets (cloth)
const INFO := {
	"rug": [3, 2, 0, ""], "sofa": [2, 1, 1, "wood"], "armchair": [1, 1, 1, "wood"], "table": [2, 1, 1, "wood"],
	"chair": [1, 1, 0, "wood"], "bed": [1, 2, 1, "wood"], "bunk": [1, 2, 1, "metal"], "wardrobe": [1, 1, 2, "wood"],
	"fridge": [1, 1, 2, "metal"], "stove": [1, 1, 2, "metal"], "kitchen": [2, 1, 2, "wood"], "tv": [1, 1, 1, "wood"],
	"cabinet": [1, 1, 2, "wood"], "bookshelf": [2, 1, 2, "wood"], "desk": [2, 1, 1, "wood"], "toybox": [1, 1, 1, "wood"],
	"filecab": [1, 1, 2, "metal"], "hbed": [1, 2, 1, "metal"], "medcab": [1, 1, 2, "metal"], "screen": [2, 1, 4, ""],
	"counter": [3, 1, 2, "wood"], "benchin": [2, 1, 1, "metal"], "optable": [2, 1, 1, "metal"], "labbench": [2, 1, 2, "metal"],
	"shelf": [2, 1, 2, "metal"], "pallet": [2, 1, 2, "wood"], "locker": [1, 1, 2, "metal"], "toolrack": [2, 1, 2, "metal"],
	"tyres": [1, 1, 2, "sand"], "labcab": [1, 1, 2, "metal"], "tank": [1, 1, 2, "metal"], "console": [2, 1, 2, "metal"],
	"blackboard": [3, 1, 0, ""], "sdesk": [1, 1, 1, "wood"], "shopshelf": [3, 1, 3, "metal"], "safe3": [1, 1, 2, "metal"],
	"rack": [1, 1, 3, "metal"], "leadbox": [1, 1, 2, "metal"],
	"statue": [2, 2, 2, ""], "bench": [2, 1, 1, "wood"], "tent3": [5, 4, 4, ""], "luggage": [1, 1, 0, ""],
	"barrier": [2, 1, 2, ""], "bus": [11, 3, 3, "metal"], "flagpole": [1, 1, 2, "metal", 3], "lamp": [1, 1, 2, "metal", 3],
	"hoop": [1, 1, 2, "metal", 4], "swing": [3, 2, 1, "metal"], "slide": [1, 3, 1, "metal"], "seesaw": [3, 1, 1, "wood"],
	"climber": [2, 2, 1, "metal"], "sandbox": [2, 2, 0, ""], "snowman": [1, 1, 2, "sand", 6], "ambul": [5, 2, 3, "metal"],
	"kiosk": [3, 2, 3, "metal"], "bin": [1, 1, 2, "metal", 5], "car_a": [4, 2, 2, "metal"], "car_b": [4, 2, 2, "metal"],
	"car_c": [4, 2, 2, "metal"], "pcar": [4, 2, 2, "metal"], "dumpster": [2, 1, 2, "metal"], "truck": [7, 2, 3, "metal"],
	"cont_a": [6, 2, 3, "metal"], "cont_b": [6, 2, 3, "metal"], "cont_c": [6, 2, 3, "metal"], "woodpile": [2, 1, 2, "wood"],
	"shedbox": [2, 2, 3, "wood"], "breaker": [1, 1, 2, "metal"], "transformer": [3, 2, 2, "metal"], "pole": [1, 1, 2, "wood", 4],
	"fountain": [4, 4, 2, ""], "whitetower": [6, 6, 2, "metal"], "txconsole": [2, 1, 2, "metal"], "sandbag": [2, 1, 2, "sand"],
	"genset": [3, 2, 2, "metal"], "flood": [1, 1, 2, "metal", 4], "watchtower": [3, 3, 2, "metal"], "hedgehog": [1, 1, 1, "metal"],
	"busstop": [3, 1, 1, "metal"], "woodcrate": [1, 1, 2, "wood"], "ammobox": [1, 1, 1, "metal"],
	# the camp (yard3d.gd)
	"firebarrel": [1, 1, 2, "metal", 5], "bivouac": [2, 3, 4, ""], "spool": [1, 1, 2, "wood", 7], "stump": [1, 1, 1, "wood", 6],
	"cargo": [3, 2, 2, "wood"], "laundry": [3, 1, 1, ""], "board": [2, 1, 2, "wood"], "duck": [2, 1, 0, ""], "litpole": [1, 1, 2, "wood", 2],
	"jerry": [1, 1, 1, "metal"], "kettle": [1, 1, 0, ""], "pickup": [5, 2, 3, "metal"], "camptable": [2, 1, 1, "wood"],
	"dummy": [1, 1, 1, "wood", 4], "lookout": [3, 3, 2, "wood"], "plankbench": [2, 1, 1, "wood"],
}
## 3D cover boxes (metres, local: +X right, +Y up, +Z front) for models whose real shape has empty
## space under an overhead part. Bullets, shots and the crosshair are tested against these boxes
## instead of one full-height footprint block; walking still uses the whole footprint.
## "board" (the camp notice board): board panel at 0.80-1.84 m, roof at 1.92-2.26 m, two posts.
## The open space below the panel and between the posts lets shots pass through.
const COVER_BOXES := {
	"board": [
		{"c": Vector3(0.0, 1.31, 0.05), "s": Vector3(1.96, 1.04, 0.12), "mat": "wood"},
		{"c": Vector3(0.0, 2.09, 0.0), "s": Vector3(2.16, 0.34, 0.74), "mat": "wood"},
		{"c": Vector3(-0.88, 1.09, -0.02), "s": Vector3(0.14, 2.18, 0.14), "mat": "wood"},
		{"c": Vector3(0.87, 1.01, -0.02), "s": Vector3(0.13, 2.02, 0.13), "mat": "wood"},
	],
}
const WOOD := Color(0.46, 0.34, 0.23)
const WOOD_D := Color(0.32, 0.23, 0.16)
const WOOD_L := Color(0.6, 0.47, 0.32)
const WHITE := Color(0.76, 0.77, 0.75)
const CREAM := Color(0.72, 0.68, 0.57)
const STEEL := Color(0.47, 0.5, 0.53)
const STEEL_D := Color(0.27, 0.29, 0.32)
const BLACK := Color(0.12, 0.12, 0.14)
const GREY := Color(0.56, 0.57, 0.57)
const GREEN := Color(0.3, 0.41, 0.33)
const OLIVE := Color(0.33, 0.36, 0.25)
const BLUE := Color(0.25, 0.38, 0.52)
const RED := Color(0.58, 0.2, 0.17)
const YELLOW := Color(0.78, 0.6, 0.2)
const ORANGE := Color(0.74, 0.42, 0.17)
const TEAL := Color(0.24, 0.45, 0.45)
const GLASS := Color(0.2, 0.27, 0.33)
const CONC := Color(0.55, 0.55, 0.53)
const BRASS := Color(0.6, 0.47, 0.2)
## how old a thing is (MB.old); 1 when it is not listed. Instruments and glass stay true to shape, rooms are kinder than rain
const AGE := {"tv": 0.4, "console": 0.4, "txconsole": 0.4, "labbench": 0.4, "optable": 0.4, "labcab": 0.5, "tank": 0.5, "breaker": 0.5,
	"rug": 0.5, "snowman": 0.0, "statue": 0.5, "w_frame": 0.5, "door2": 0.6, "kettle": 0.5, "jerry": 0.6, "pcar": 0.7, "ambul": 0.7, "fridge": 0.7}
## things one sees often come in several states: how many. mesh("chair#2") is one of them, variant() picks by the place
const WAYS := {"woodcrate": 3, "pallet": 3, "chair": 4, "table": 2, "duck": 4, "plankbench": 2, "litpole": 2, "f_picket": 5, "f_chain": 4, "f_iron": 4,
	"sandbag": 3, "barrier": 3, "bin": 2, "bench": 3, "woodpile": 3, "dumpster": 2, "cont_a": 3, "cont_b": 3, "cont_c": 3, "shopshelf": 3, "bookshelf": 2, "shedbox": 2, "locker": 2, "wardrobe": 2, "cabinet": 2, "bivouac": 2, "dummy": 2, "w_frame": 2}
const P := preload("res://scripts/view3d/props3d.gd")
const S := preload("res://scripts/view3d/street3d.gd")

static var cache := {}


static func g(c: Color) -> Color:
	return Color(c, 0.72)


static func pw(c: Color) -> Color:
	return Color(c, 0.47)


static func bl(c: Color) -> Color:
	return Color(c, 0.22)


static func wire(c: Color) -> Color:
	return Color(c, 0.88)


## "name#2" is the same thing with other scars: another seed for the ageing, and for some a shape of its own.
static func mesh(name_: String) -> ArrayMesh:
	if not cache.has(name_):
		cache[name_] = ModelLib.find("things", name_)
	if cache[name_] == null:
		var b := MB.new()
		var nm := name_.get_slice("#", 0)
		b.old(AGE.get(nm, 1.0), hash(name_))
		_build(nm, b, int(name_.get_slice("#", 1)) if name_.contains("#") else 0)
		cache[name_] = b.commit()
	return cache[name_]


## Which of its states a model shows at p (m): always the same one at the same place.
static func variant(nm: String, p: Vector3) -> String:
	var k := absi(hash(Vector2i(roundi(p.x * 4.0), roundi(p.z * 4.0)))) % int(WAYS.get(nm, 1))
	return nm if k == 0 else "%s#%d" % [nm, k]


static func _legs(b: MB, w: float, d: float, h: float, th: float, col: Color, x := 0.0, z := 0.0) -> void:
	for sx in [-1, 1]:
		for sz in [-1, 1]:
			b.box(x + sx * (w - th) * 0.5, 0, z + sz * (d - th) * 0.5, th, h, th, col)


## Cushion: a box blown up like a pillow. c: centre, s: full size, n: how square it is seen from above (2 round).
static func puff(b: MB, c: Vector3, s: Vector3, col: Color, rot := Vector3.ZERO, n := 5.0) -> void:
	var bs := Basis.from_euler(rot)
	var rings: Array = []
	for q in [[-1.0, 0.76], [-0.76, 0.94], [-0.3, 1.0], [0.3, 1.0], [0.76, 0.94], [0.98, 0.78], [1.08, 0.42]]:
		var ring: Array = []
		for k in 16:
			var a := TAU * (k + 0.5) / 16.0
			var cs := cos(a)
			var sn := sin(a)
			ring.append(c + bs * Vector3(signf(cs) * pow(absf(cs), 2.0 / n) * s.x * 0.5 * float(q[1]), float(q[0]) * s.y * 0.5, -signf(sn) * pow(absf(sn), 2.0 / n) * s.z * 0.5 * float(q[1])))
		rings.append(ring)
	b.loft(rings, col)


## Blanket over a mattress whose top is at y, from z0 to z1, hanging down the long sides by `drop`.
static func drape(b: MB, y: float, hx: float, z0: float, z1: float, drop: float, col: Color, sd := 0.0) -> void:
	var rings: Array = []
	var n := maxi(3, int(absf(z1 - z0) * 8.0))
	for i in n + 1:
		var z := lerpf(z0, z1, float(i) / n)
		var ring: Array = []
		for q in [[1.04, 1.0], [1.03, 0.16], [0.93, -0.06], [0.5, -0.12], [0.0, -0.14], [-0.5, -0.12], [-0.93, -0.06], [-1.03, 0.16], [-1.04, 1.0]]:
			var u: float = q[0]
			var f := sin(z * 17.0 + u * 5.0 + sd)
			var hang: bool = q[1] > 0.9
			ring.append(Vector3(hx * u + (0.014 * f if absf(u) > 1.0 else 0.0), y - float(q[1]) * drop + (0.03 * sin(z * 9.0 + sd + u) if hang else 0.007 * f), z))
		ring.append(Vector3(-hx * 0.9, y - drop * 0.4, z))
		ring.append(Vector3(hx * 0.9, y - drop * 0.4, z))
		rings.append(ring)
	b.loft(rings, col)


static func _bottle(b: MB, p: Vector3, h: float, col: Color, r := 0.035) -> void:
	b.lathe(p, [Vector2(r, 0), Vector2(r, h * 0.58), Vector2(r * 0.42, h * 0.78), Vector2(r * 0.4, h), Vector2(0, h)], col, 8)


static func _plate(b: MB, p: Vector3, r: float, col := WHITE) -> void:
	b.lathe(p, [Vector2(r * 0.6, 0), Vector2(r, 0.022), Vector2(r * 0.95, 0.028), Vector2(r * 0.6, 0.01), Vector2(0, 0.01)], col, 14)


static func _mug(b: MB, p: Vector3, col: Color) -> void:
	b.lathe(p, [Vector2(0.038, 0), Vector2(0.04, 0.09), Vector2(0.032, 0.09), Vector2(0.03, 0.02), Vector2(0, 0.02)], col, 10)
	b.pipe([p + Vector3(0.036, 0.075, 0), p + Vector3(0.066, 0.06, 0), p + Vector3(0.036, 0.025, 0)], 0.006, col, 4)


## Cardboard box with its tape.
static func _carton(b: MB, x: float, y: float, z: float, w: float, h: float, d: float, ang := 0.0, col := Color(0.6, 0.47, 0.32)) -> void:
	S.clean(b, 0.3)
	b.rbox(x, y, z, w, h, d, ang, col, 0.006)
	b.rbox(x, y + h - 0.0005, z, w * 1.002, 0.002, 0.055, ang, Color(0.72, 0.63, 0.46), 0.0)
	for s in [-1.0, 1.0]:
		b.rbox(x + s * cos(ang) * w * 0.5, y + h * 0.66, z - s * sin(ang) * w * 0.5, 0.003, h * 0.34, 0.055, ang, Color(0.72, 0.63, 0.46), 0.0)
		b.rbox(x + s * sin(ang) * d * 0.5, y + h * 0.2, z + s * cos(ang) * d * 0.5, w * 0.3, h * 0.28, 0.003, ang, Color(0.74, 0.72, 0.66), 0.0)


static func _build(name_: String, b: MB, v := 0) -> void:
	if Junk3D.build(name_, b, v) or Yard3D.build(name_, b):
		return
	if Street3D.build(name_, b):
		Junk3D.years(name_, b, v)
		return
	match name_:
		# ------------------------------------------------ homes
		"rug":
			S.cloth(b, 0.2)
			b.box(0, 0, 0, 2.7, 0.014, 1.8, Color(0.38, 0.16, 0.15), 0.0)
			b.box(0, 0.01, 0, 2.5, 0.008, 1.58, Color(0.62, 0.49, 0.33), 0.0)
			b.box(0, 0.014, 0, 2.38, 0.008, 1.46, Color(0.42, 0.18, 0.16), 0.0)
			for k in 3:
				var x := -0.76 + k * 0.76
				b.rbox(x, 0.018, 0, 0.52, 0.008, 0.52, PI / 4.0, Color(0.62, 0.49, 0.33), 0.0)
				b.rbox(x, 0.022, 0, 0.4, 0.008, 0.4, PI / 4.0, Color(0.22, 0.28, 0.33), 0.0)
				b.rbox(x, 0.026, 0, 0.18, 0.008, 0.18, PI / 4.0, Color(0.56, 0.24, 0.18), 0.0)
			for s in [-1.0, 1.0]:
				for k in 9:
					b.rbox(-1.04 + k * 0.26, 0.018, s * 0.6, 0.09, 0.008, 0.09, PI / 4.0, Color(0.62, 0.49, 0.33), 0.0)
				for k in 22:
					b.box(s * 1.39, 0, -0.861 + k * 0.082, 0.09, 0.008, 0.036, Color(0.7, 0.64, 0.5), 0.0)
			b.m(-1)
		"sofa":
			_sofa(b)
		"armchair":
			var cl := Color(0.31, 0.39, 0.34)
			S.wood(b)
			for s in [-1.0, 1.0]:
				for t in [-1.0, 1.0]:
					b.cyl(s * 0.36, 0, t * 0.32, 0.022, 0.034, 0.11, WOOD_D, 8)
			S.cloth(b)
			b.box(0, 0.1, 0, 0.84, 0.2, 0.8, cl.darkened(0.22), 0.04)
			puff(b, Vector3(0, 0.56, -0.31), Vector3(0.82, 0.22, 0.64), cl, Vector3(PI * 0.5 - 0.14, 0, 0))
			puff(b, Vector3(0, 0.38, 0.09), Vector3(0.6, 0.2, 0.62), cl.lightened(0.07))
			for s in [-1.0, 1.0]:
				puff(b, Vector3(s * 0.37, 0.37, 0.03), Vector3(0.2, 0.46, 0.82), cl.darkened(0.06), Vector3.ZERO, 7.0)
			_antimacassar(b, Vector3(0, 0.885, -0.37), 0.46, Color(0.64, 0.6, 0.5))
			_tear(b, Vector3(0.12, 0.49, 0.16), Vector3(0.05, 1, 0.1), Vector2(0.11, 0.05))
			b.m(-1)
		"table":
			S.wood(b)
			_legs(b, 1.68, 0.78, 0.7, 0.075, WOOD_D)
			for s in [-1.0, 1.0]:
				b.box(0, 0.59, s * 0.35, 1.54, 0.11, 0.03, WOOD_D)
				b.box(s * 0.8, 0.59, 0, 0.03, 0.11, 0.66, WOOD_D)
			b.boards(Vector3(-0.92, 0.745, 0.46), Vector3(1.84, 0, 0), Vector3(0, 0, -0.92), 0.04, 0.23, WOOD_L, {"gap": 0.014, "jut": 0.02, "broken": 0.0, "loose": 0.12, "skew": 0.02})
			if v == 0:
				S.clean(b, 0.75)
				_plate(b, Vector3(-0.42, 0.745, 0.14), 0.14)
				_plate(b, Vector3(0.3, 0.745, -0.22), 0.13)
				_plate(b, Vector3(0.3, 0.762, -0.22), 0.12)
				_mug(b, Vector3(0.02, 0.745, -0.16), RED)
				_bottle(b, Vector3(-0.1, 0.745, -0.3), 0.3, Color(0.2, 0.32, 0.22), 0.04)
				S.chrome(b)
				b.rbox(-0.22, 0.746, 0.14, 0.02, 0.006, 0.19, 0.08, STEEL, 0.0)
			else:                  # somebody has searched here: things knocked over and broken
				S.clean(b, 0.75)
				_plate(b, Vector3(-0.5, 0.75, -0.2), 0.14)
				b.lathe(Vector3(0.1, 0.79, 0.1), [Vector2(0.04, 0), Vector2(0.04, 0.17), Vector2(0.017, 0.23), Vector2(0.016, 0.3), Vector2(0, 0.3)], Color(0.36, 0.24, 0.12), 8, Basis(Vector3(0.3, 0, 1).normalized(), PI * 0.5))
				for k in 5:
					b.quad(Vector3(0.3 + k * 0.07, 0.752, 0.2 - k * 0.08), Vector3(0.35 + k * 0.07, 0.752, 0.22 - k * 0.07), Vector3(0.36 + k * 0.06, 0.756, 0.17 - k * 0.08), Vector3(0.36 + k * 0.06, 0.756, 0.17 - k * 0.08), WHITE, Vector3(0.3, 0, 0))
				S.cloth(b)
				b.sheet(Vector3(-0.2, 0.752, 0.4), Vector3(0.26, 0.755, 0.48), Vector3(0.3, 0.76, 0.1), Vector3(-0.16, 0.757, 0.04), Color(0.46, 0.42, 0.36), 0.012, 0.08, 3, 3)
			S.clean(b, 0.3)
			b.rbox(0.56, 0.748, 0.16, 0.34, 0.012, 0.26, 0.35, Color(0.72, 0.7, 0.63), 0.0)
			b.rbox(0.56, 0.759, 0.16, 0.28, 0.002, 0.03, 0.35, Color(0.4, 0.4, 0.4), 0.0)
			b.m(-1)
		"chair":
			S.wood(b)
			for s: float in [-1.0, 1.0]:
				if not (v == 2 and s > 0.0):       # one leg short: it lies on its side
					b.rod(Vector3(s * 0.205, 0, 0.2), Vector3(s * 0.19, 0.44, 0.185), 0.045, WOOD_D)
				else:
					b.plank(Vector3(s * 0.19, 0.44, 0.185), Vector3(s * 0.196, 0.27, 0.19), Vector3(1, 0, 0), 0.045, 0.045, WOOD_D, 0.0, 0.06)
				b.rod(Vector3(s * 0.205, 0, -0.23), Vector3(s * 0.19, 0.46, -0.19), 0.045, WOOD_D)
				b.rod(Vector3(s * 0.19, 0.44, -0.19), Vector3(s * 0.185, 0.95, -0.265), 0.042, WOOD_D)
				b.rod(Vector3(s * 0.2, 0.2, -0.21), Vector3(s * 0.2, 0.2, 0.2), 0.026, WOOD_D)
			b.boards(Vector3(-0.23, 0.475, 0.23), Vector3(0.46, 0, 0), Vector3(0, 0, -0.46), 0.04, 0.155, WOOD, {"gap": 0.01, "jut": 0.012, "miss": 0.5 if v == 3 else 0.0})
			for k in 3:
				if v == 1 and k == 1:
					b.plank(Vector3(-0.18, 0.755, -0.236), Vector3(0.14, 0.56, -0.2), Vector3.UP, 0.08, 0.022, WOOD_L, 0.0, 0.05)
				elif v != 3 or k == 2:
					b.obox(Vector3(0, 0.62 + k * 0.135, -0.216 - k * 0.02), Vector3(0.36, 0.08, 0.022), Vector3(-0.145, 0, 0), WOOD_L, 0.008)
			if v == 2:
				b.warp(0, func(p: Vector3) -> Vector3: return Basis(Vector3(0, 1, 0), 0.5) * (Basis(Vector3(0, 0, 1), -PI * 0.5 + 0.06) * (p - Vector3(0.2, 0.45, 0))) + Vector3(0, 0.03, 0.0))
				for i in b.n.size():
					b.n[i] = Basis(Vector3(0, 1, 0), 0.5) * (Basis(Vector3(0, 0, 1), -PI * 0.5 + 0.06) * b.n[i])
			elif v == 3:
				b.settle(Vector2(0.07, -0.05), 0.1)
			b.m(-1)
		"bed":
			S.wood(b)
			for s in [-1.0, 1.0]:
				b.box(s * 0.46, 0, -0.94, 0.075, 1.0, 0.075, WOOD_D)
				b.box(s * 0.46, 0, 0.94, 0.075, 0.56, 0.075, WOOD_D)
				b.box(s * 0.465, 0.17, 0, 0.04, 0.2, 1.82, WOOD)
			b.box(0, 0.34, -0.94, 0.86, 0.5, 0.035, WOOD)
			b.box(0, 0.86, -0.94, 0.98, 0.075, 0.07, WOOD_D, 0.02)
			b.box(0, 0.2, 0.94, 0.86, 0.26, 0.035, WOOD)
			b.box(0, 0.47, 0.94, 0.98, 0.06, 0.07, WOOD_D, 0.02)
			S.cloth(b)
			puff(b, Vector3(0, 0.39, 0), Vector3(0.88, 0.21, 1.8), Color(0.7, 0.69, 0.63), Vector3.ZERO, 12.0)
			drape(b, 0.51, 0.455, -0.28, 0.88, 0.21, Color(0.29, 0.38, 0.5), 1.0)
			drape(b, 0.524, 0.458, -0.42, -0.2, 0.19, Color(0.74, 0.75, 0.74), 2.0)
			puff(b, Vector3(0.02, 0.56, -0.66), Vector3(0.64, 0.15, 0.38), Color(0.76, 0.76, 0.74), Vector3(0.14, 0.07, 0), 4.0)
			b.m(-1)
		"bunk":
			S.paint(b)
			for s in [-1.0, 1.0]:
				for t in [-1.0, 1.0]:
					b.tube(Vector3(s * 0.44, 0, t * 0.92), Vector3(s * 0.44, 1.78, t * 0.92), 0.026, 0.026, STEEL_D, 8)
				for y: float in [0.36, 1.28]:
					b.box(s * 0.44, y, 0, 0.035, 0.07, 1.82, STEEL_D)
				for y: float in [0.36, 0.66, 1.28, 1.62]:
					b.tube(Vector3(-0.44, y, s * 0.92), Vector3(0.44, y, s * 0.92), 0.018, 0.018, STEEL_D, 7)
			for k in 4:
				b.tube(Vector3(0.47, 0.3 + k * 0.32, 0.46), Vector3(0.47, 0.3 + k * 0.32, 0.8), 0.014, 0.014, STEEL, 6)
			for z: float in [0.46, 0.8]:
				b.rod(Vector3(0.475, 0.05, z), Vector3(0.475, 1.66, z), 0.03, STEEL)
			S.cloth(b)
			for k in 2:
				var y := 0.43 + k * 0.92
				puff(b, Vector3(0, y + 0.07, 0), Vector3(0.82, 0.14, 1.76), Color(0.6, 0.59, 0.52), Vector3.ZERO, 12.0)
				drape(b, y + 0.155, 0.425, -0.28, 0.84, 0.12, [Color(0.35, 0.39, 0.29), Color(0.45, 0.35, 0.27)][k], 3.0 * k)
				puff(b, Vector3(0.01, y + 0.2, -0.64), Vector3(0.56, 0.13, 0.34), Color(0.72, 0.72, 0.69), Vector3(0.1, 0.08 - 0.2 * k, 0), 4.0)
			P.bag(b, Vector3(0.1, 0.12, 0.45), 1.5, 0.62, 0.34, 0.22, OLIVE)          # kit bag under the bed
			b.m(-1)
		"wardrobe":
			S.wood(b)
			b.box(0, 0, -0.16, 0.88, 0.08, 0.54, WOOD_D)
			b.box(0, 0.08, -0.17, 0.94, 1.84, 0.58, WOOD, 0.012)
			b.box(0, 1.92, -0.14, 1.02, 0.07, 0.7, WOOD_D, 0.02)
			S.rubber(b)
			b.box(0.232, 0.13, 0.122, 0.42, 1.74, 0.004, Color(0.05, 0.045, 0.04), 0.0)
			for s: float in [-1.0, 1.0]:
				var leaf := b.v.size()
				S.wood(b)
				b.box(s * 0.232, 0.13, 0.148, 0.446, 1.74, 0.024, WOOD.lightened(0.07), 0.008)
				b.box(s * 0.232, 0.22, 0.163, 0.3, 0.66, 0.014, WOOD.darkened(0.1), 0.005)
				b.box(s * 0.232, 1.02, 0.163, 0.3, 0.74, 0.014, WOOD.darkened(0.1), 0.005)
				S.chrome(b)
				b.ball(s * 0.045, 0.98, 0.178, 0.02, BRASS)
				if s > 0.0:          # ajar, hanging from the lower hinge
					var bs := Basis(Vector3(0, 0, 1), -0.035) * Basis(Vector3.UP, 0.5 if v == 0 else 1.1)
					var hinge := Vector3(0.455, 0.13, 0.15)
					b.warp(leaf, func(p: Vector3) -> Vector3: return bs * (p - hinge) + hinge)
					for i in range(leaf, b.n.size()):
						b.n[i] = bs * b.n[i]
			S.cloth(b)
			b.sheet(Vector3(0.1, 0.5, 0.135), Vector3(0.34, 0.46, 0.15), Vector3(0.3, 1.5, 0.128), Vector3(0.14, 1.52, 0.128), Color(0.34, 0.36, 0.4), 0.015, 0.0, 3, 4)       # a coat left behind
			_carton(b, -0.14, 1.99, -0.16, 0.5, 0.24, 0.4, 0.12)
			S.cloth(b, 0.5)
			b.rbox(0.3, 1.99, -0.14, 0.2, 0.16, 0.44, -0.1, Color(0.36, 0.24, 0.17), 0.02)
			b.m(-1)
		"fridge":
			S.rubber(b)
			b.box(0, 0, -0.1, 0.68, 0.06, 0.58, BLACK)
			S.paint(b, 0.72)
			b.box(0, 0.06, -0.11, 0.74, 1.68, 0.62, WHITE, 0.03)
			b.box(0, 0.08, 0.235, 0.73, 1.12, 0.06, WHITE.lightened(0.05), 0.018)
			b.box(0, 1.22, 0.235, 0.73, 0.5, 0.06, WHITE.lightened(0.05), 0.018)
			S.chrome(b)
			for q in [[0.78, 1.1], [1.28, 1.5]]:
				b.pipe([Vector3(-0.3, q[0], 0.262), Vector3(-0.3, q[0] + 0.02, 0.305), Vector3(-0.3, q[1] - 0.02, 0.305), Vector3(-0.3, q[1], 0.262)], 0.013, STEEL, 6)
			b.box(0.24, 1.6, 0.268, 0.14, 0.035, 0.006, STEEL_D, 0.0)
			S.clean(b)
			b.obox(Vector3(0.1, 0.96, 0.268), Vector3(0.2, 0.26, 0.004), Vector3(0, 0, 0.06), Color(0.78, 0.76, 0.68), 0.0)        # a child's drawing
			b.obox(Vector3(0.07, 0.93, 0.271), Vector3(0.07, 0.07, 0.003), Vector3(0, 0, 0.06), RED, 0.0)
			b.obox(Vector3(0.07, 0.99, 0.271), Vector3(0.07, 0.07, 0.003), Vector3(0, 0, 0.84), BLUE, 0.0)
			b.obox(Vector3(0.1, 0.87, 0.271), Vector3(0.17, 0.02, 0.003), Vector3(0, 0, 0.06), GREEN, 0.0)
			for q in [[0.1, 1.08, RED], [-0.1, 1.36, YELLOW], [0.02, 1.42, TEAL]]:
				b.ball(q[0], q[1], 0.27, 0.016, q[2])
			S.cloth(b)
			b.box(0.06, 1.74, -0.1, 0.5, 0.012, 0.44, CREAM, 0.0)
			S.clean(b, 0.7)
			b.lathe(Vector3(0.12, 1.752, -0.1), [Vector2(0.07, 0), Vector2(0.15, 0.08), Vector2(0.155, 0.1), Vector2(0.13, 0.1), Vector2(0.06, 0.02), Vector2(0, 0.02)], Color(0.34, 0.48, 0.52), 14)
			b.m(-1)
		"stove":
			S.rubber(b)
			b.box(0, 0, -0.1, 0.7, 0.07, 0.58, BLACK)
			S.paint(b, 0.72)
			b.box(0, 0.06, -0.11, 0.76, 0.78, 0.66, WHITE, 0.018)
			b.box(0, 0.12, 0.222, 0.7, 0.56, 0.024, WHITE.lightened(0.05), 0.01)
			b.box(0, 0.865, -0.425, 0.76, 0.15, 0.03, WHITE, 0.01)
			S.clean(b, 0.75)
			b.box(0, 0.84, -0.11, 0.78, 0.025, 0.68, BLACK, 0.008)
			S.glass(b)
			b.box(0, 0.2, 0.236, 0.5, 0.3, 0.006, GLASS, 0.0)
			S.rubber(b)
			for s in [-1.0, 1.0]:
				for t in [-1.0, 1.0]:
					b.cyl(s * 0.18, 0.862, -0.1 + t * 0.16, 0.105, 0.1, 0.018, STEEL_D, 14)
					b.cyl(s * 0.18, 0.88, -0.1 + t * 0.16, 0.035, 0.035, 0.006, BLACK, 8)
			S.chrome(b)
			b.tube(Vector3(-0.27, 0.6, 0.272), Vector3(0.27, 0.6, 0.272), 0.013, 0.013, STEEL, 8)
			for s in [-1.0, 1.0]:
				b.rod(Vector3(s * 0.25, 0.6, 0.23), Vector3(s * 0.25, 0.6, 0.272), 0.016, STEEL)
			S.clean(b)
			for k in 5:
				b.tube(Vector3(-0.28 + k * 0.14, 0.755, 0.215), Vector3(-0.28 + k * 0.14, 0.755, 0.25), 0.024, 0.021, BLACK, 10)
			S.clean(b, 0.75)
			b.lathe(Vector3(0.18, 0.88, -0.26), [Vector2(0.12, 0), Vector2(0.13, 0.02), Vector2(0.13, 0.15), Vector2(0.138, 0.155), Vector2(0.12, 0.155), Vector2(0.115, 0.05), Vector2(0.0, 0.05)], Color(0.5, 0.22, 0.17), 16)
			for s in [-1.0, 1.0]:
				b.box(0.18 + s * 0.145, 1.0, -0.26, 0.04, 0.02, 0.07, BLACK)
			b.lathe(Vector3(-0.18, 0.88, 0.05), [Vector2(0.1, 0), Vector2(0.115, 0.03), Vector2(0.1, 0.11), Vector2(0.05, 0.15), Vector2(0.015, 0.155), Vector2(0.015, 0.18), Vector2(0, 0.185)], Color(0.46, 0.5, 0.5), 14)
			b.tube(Vector3(-0.1, 0.94, 0.08), Vector3(0.0, 1.02, 0.12), 0.018, 0.012, Color(0.46, 0.5, 0.5), 7)
			b.pipe([Vector3(-0.27, 0.99, 0.02), Vector3(-0.24, 1.11, 0.03), Vector3(-0.12, 1.11, 0.07), Vector3(-0.09, 0.99, 0.08)], 0.008, BLACK, 5)
			b.m(-1)
		"kitchen":
			_kitchen(b)
		"tv":
			S.wood(b)
			b.box(0, 0.06, -0.1, 0.94, 0.36, 0.5, WOOD, 0.012)
			b.box(0, 0, -0.1, 0.84, 0.06, 0.42, WOOD_D)
			b.box(0, 0.42, -0.1, 0.98, 0.03, 0.54, WOOD_D, 0.01)
			for s in [-1.0, 1.0]:
				b.box(s * 0.23, 0.1, 0.155, 0.43, 0.28, 0.018, WOOD.lightened(0.08), 0.006)
				b.box(s * 0.05, 0.22, 0.17, 0.02, 0.06, 0.016, BRASS, 0.0)
			b.box(0, 0.47, -0.1, 0.72, 0.5, 0.34, Color(0.34, 0.22, 0.14), 0.02)
			S.clean(b, 0.6)
			b.box(0, 0.48, 0.085, 0.7, 0.48, 0.03, Color(0.14, 0.13, 0.13), 0.01)
			b.tbox(0, 0.5, -0.36, 0.5, 0.4, 0.2, 0.44, 0.14, Color(0.15, 0.14, 0.14), 0, 0.02, 0.02)
			S.glass(b)
			b.box(-0.07, 0.51, 0.1, 0.5, 0.42, 0.012, Color(0.17, 0.22, 0.22), 0.004)
			S.chrome(b)
			for k in 2:
				b.tube(Vector3(0.275, 0.86 - k * 0.1, 0.1), Vector3(0.275, 0.86 - k * 0.1, 0.13), 0.03, 0.027, STEEL, 10)
			for k in 5:
				b.box(0.275, 0.53 + k * 0.035, 0.102, 0.09, 0.012, 0.006, STEEL_D, 0.0)
			b.tube(Vector3(0.02, 0.97, -0.1), Vector3(-0.24, 1.42, -0.16), 0.007, 0.004, STEEL, 5)
			b.tube(Vector3(0.05, 0.97, -0.1), Vector3(0.28, 1.4, -0.16), 0.007, 0.004, STEEL, 5)
			S.cloth(b)
			b.box(0.0, 0.97, -0.1, 0.36, 0.008, 0.28, CREAM, 0.0)
			b.m(-1)
		"cabinet":
			S.wood(b)
			b.box(0, 0, -0.16, 0.84, 0.07, 0.46, WOOD_D)
			b.box(0, 0.07, -0.16, 0.94, 0.88, 0.54, WOOD, 0.012)
			b.box(0, 0.95, -0.15, 1.0, 0.045, 0.62, WOOD_D, 0.014)
			S.rubber(b)
			b.box(0, 0.385, 0.1125, 0.85, 0.25, 0.004, Color(0.05, 0.045, 0.04), 0.0)
			for k in 3:
				var out := [0.0, 0.2 if v == 0 else 0.3, 0.05][k] as float           # drawers that were searched
				var leaf := b.v.size()
				S.wood(b)
				b.box(0, 0.11 + k * 0.275, 0.118 + out, 0.87, 0.25, 0.024, WOOD.lightened(0.08), 0.01)
				if out > 0.1:
					for s: float in [-1.0, 1.0]:
						b.box(s * 0.4, 0.13 + k * 0.275, 0.118 + out * 0.5, 0.02, 0.17, out, WOOD_D, 0.0)
					b.box(0, 0.13 + k * 0.275, 0.118 + out * 0.5, 0.8, 0.015, out, WOOD_D, 0.0)
					S.cloth(b)
					b.rbox(-0.12, 0.15 + k * 0.275, 0.1 + out * 0.5, 0.34, 0.12, out * 0.7, 0.1, Color(0.5, 0.48, 0.42), 0.02)
				S.chrome(b)
				for s: float in [-1.0, 1.0]:
					b.ball(s * 0.22, 0.235 + k * 0.275, 0.142 + out, 0.02, BRASS)
				if out > 0.1:
					var bs := Basis(Vector3(0, 0, 1), 0.03) * Basis(Vector3.RIGHT, 0.1)
					var o := Vector3(0, 0.235 + k * 0.275, 0.11)
					b.warp(leaf, func(p: Vector3) -> Vector3: return bs * (p - o) + o)
			S.cloth(b)
			b.rbox(0.08, 0.995, -0.14, 0.44, 0.006, 0.36, 0.5, CREAM, 0.0)
			S.wood(b)
			b.obox(Vector3(-0.28, 1.1, -0.2), Vector3(0.2, 0.24, 0.02), Vector3(-0.2, 0.3, 0), WOOD_L, 0.006)
			S.clean(b, 0.7)
			b.obox(Vector3(-0.277, 1.1, -0.188), Vector3(0.15, 0.18, 0.012), Vector3(-0.2, 0.3, 0), Color(0.5, 0.48, 0.44), 0.0)
			b.lathe(Vector3(0.2, 1.0, -0.16), [Vector2(0.05, 0), Vector2(0.075, 0.07), Vector2(0.06, 0.15), Vector2(0.03, 0.19), Vector2(0.045, 0.23), Vector2(0.03, 0.23), Vector2(0, 0.16)], TEAL, 14)
			b.m(MB.BARK)
			for k in 3:
				b.tube(Vector3(0.2, 1.18, -0.16), Vector3(0.2 + cos(k * 2.1) * 0.12, 1.46 + 0.04 * k, -0.16 + sin(k * 2.1) * 0.1), 0.006, 0.004, WOOD_D, 4)
			b.m(-1)
		"bookshelf":
			_bookshelf(b, v)
		"desk":
			_desk(b)
		"toybox":
			S.wood(b)
			b.box(0, 0.02, -0.1, 0.84, 0.4, 0.52, Color(0.3, 0.42, 0.56), 0.02)
			for k in 2:
				b.box(0, 0.03 + k * 0.34, 0.165, 0.86, 0.05, 0.02, Color(0.72, 0.6, 0.3), 0.006)
			b.obox(Vector3(0, 0.7, -0.4), Vector3(0.86, 0.56, 0.03), Vector3(-0.24, 0, 0), Color(0.34, 0.46, 0.6), 0.01)
			S.rubber(b)
			b.box(0, 0.415, -0.1, 0.76, 0.01, 0.44, BLACK, 0.0)
			S.clean(b, 0.6)
			b.rbox(-0.26, 0.4, -0.16, 0.16, 0.16, 0.16, 0.4, RED, 0.012)
			b.rbox(-0.1, 0.4, -0.04, 0.14, 0.14, 0.14, 0.9, YELLOW, 0.012)
			b.rbox(-0.2, 0.54, -0.12, 0.13, 0.13, 0.13, 0.2, TEAL, 0.012)
			b.ball(-0.02, 0.48, -0.2, 0.1, Color(0.3, 0.5, 0.4))
			b.ball(0.34, 0.11, 0.32, 0.11, ORANGE)
			S.cloth(b)                 # a bear that nobody came back for
			var fur := Color(0.5, 0.35, 0.21)
			b.ellipsoid(Vector3(0.23, 0.5, -0.06), Vector3(0.1, 0.12, 0.09), fur)
			b.ellipsoid(Vector3(0.23, 0.69, -0.04), Vector3(0.085, 0.08, 0.08), fur)
			b.ellipsoid(Vector3(0.23, 0.675, 0.035), Vector3(0.035, 0.03, 0.03), fur.lightened(0.25))
			for s in [-1.0, 1.0]:
				b.ellipsoid(Vector3(0.23 + s * 0.065, 0.76, -0.04), Vector3(0.03, 0.03, 0.018), fur)
				b.tube(Vector3(0.23 + s * 0.08, 0.57, -0.05), Vector3(0.23 + s * 0.15, 0.47, 0.06), 0.035, 0.032, fur, 8)
			S.rubber(b)
			for s in [-1.0, 1.0]:
				b.ball(0.23 + s * 0.03, 0.71, 0.034, 0.01, BLACK)
			b.ball(0.23, 0.685, 0.064, 0.011, BLACK)
			b.m(-1)
		# ------------------------------------------------ offices, school, shops
		"filecab":
			var fc := Color(0.42, 0.47, 0.42)
			for s in [-1.0, 1.0]:
				S.paint(b, 0.5)
				b.box(s * 0.235, 0, -0.14, 0.45, 1.32, 0.58, fc, 0.01)
				for k in 4:
					var out := 0.2 if s > 0.0 and k == 2 else 0.0        # one drawer was pulled out
					S.paint(b, 0.5)
					b.box(s * 0.235, 0.05 + k * 0.315, 0.158 + out * 0.5, 0.41, 0.285, 0.02 + out, fc.lightened(0.08), 0.008)
					S.chrome(b)
					b.box(s * 0.235, 0.17 + k * 0.315, 0.178 + out, 0.14, 0.025, 0.024, STEEL, 0.006)
					S.clean(b)
					b.box(s * 0.235, 0.235 + k * 0.315, 0.17 + out, 0.1, 0.045, 0.004, CREAM, 0.0)
			S.clean(b, 0.3)
			for k in 7:
				b.obox(Vector3(0.235, 0.94, 0.175 + k * 0.026), Vector3(0.33, 0.1, 0.012), Vector3(0.12, 0, 0), [CREAM, Color(0.6, 0.5, 0.32), WHITE][k % 3], 0.0)
			_carton(b, -0.2, 1.32, -0.14, 0.36, 0.2, 0.32, 0.1)
			S.clean(b, 0.3)
			b.rbox(0.24, 1.32, -0.12, 0.24, 0.07, 0.32, -0.2, WHITE, 0.0)
			b.m(-1)
		"blackboard":
			S.wood(b)
			b.box(0, 0.78, 0.0, 2.74, 1.14, 0.045, WOOD, 0.012)
			S.clean(b, 0.3)
			b.box(0, 0.85, 0.012, 2.6, 1.0, 0.03, Color(0.13, 0.23, 0.19), 0.0)
			S.wood(b)
			for s in [-1.0, 1.0]:
				b.box(s * 1.33, 0.8, 0.02, 0.07, 1.1, 0.04, WOOD_L, 0.01)
				b.box(0, 1.345 + s * 0.53, 0.02, 2.72, 0.06, 0.04, WOOD_L, 0.01)
			b.box(0, 0.74, 0.07, 2.6, 0.025, 0.1, WOOD_D)
			S.clean(b, 0.2)
			var ch := Color(0.7, 0.73, 0.69)
			for q in [[-0.86, 1.62, 0.6], [-0.78, 1.48, 0.76], [-0.92, 1.34, 0.5], [-0.8, 1.04, 0.42]]:
				var x: float = float(q[0]) - float(q[2]) * 0.5
				var i := 0
				while x < float(q[0]) + float(q[2]) * 0.5:
					var w := 0.016 + 0.013 * ((i * 5) % 3)
					b.obox(Vector3(x, float(q[1]) + 0.01 * ((i * 3) % 3), 0.0285), Vector3(w, 0.013 if i % 3 else 0.05, 0.002), Vector3(0, 0, 0.5 * ((i * 7) % 5 - 2)), ch, 0.0)
					x += w + (0.05 if i % 6 == 5 else 0.012)
					i += 1
			for k in 12:                 # the orbit, drawn once more
				var a := TAU * k / 12.0
				for t: float in [0.0, 1.05, 2.1]:
					var p0 := Vector2(cos(a) * 0.36, sin(a) * 0.13).rotated(t) + Vector2(0.62, 1.35)
					b.obox(Vector3(p0.x, p0.y, 0.029), Vector3(0.12, 0.014, 0.002), Vector3(0, 0, t + atan2(cos(a) * 0.13, -sin(a) * 0.36)), ch, 0.0)
			b.ball(0.62, 1.35, 0.02, 0.03, ch)
			b.box(0.5, 0.765, 0.07, 0.07, 0.016, 0.018, ch, 0.0)
			b.box(0.95, 0.765, 0.07, 0.16, 0.045, 0.06, Color(0.5, 0.42, 0.3))
			b.m(-1)
		"sdesk":
			var mg := Color(0.26, 0.4, 0.33)
			S.paint(b)
			for s in [-1.0, 1.0]:
				b.pipe([Vector3(s * 0.36, 0.01, 0.4), Vector3(s * 0.36, 0.01, 0.02), Vector3(s * 0.36, 0.05, 0.0), Vector3(s * 0.36, 0.64, 0.02), Vector3(s * 0.36, 0.66, 0.38)], 0.017, mg, 6)
				b.pipe([Vector3(s * 0.18, 0.01, -0.08), Vector3(s * 0.18, 0.4, -0.1), Vector3(s * 0.18, 0.41, -0.4), Vector3(s * 0.18, 0.86, -0.46)], 0.015, mg, 6)
				b.tube(Vector3(s * 0.18, 0.01, -0.46), Vector3(s * 0.18, 0.4, -0.38), 0.015, 0.015, mg, 6)
			S.wood(b)
			b.obox(Vector3(0, 0.685, 0.2), Vector3(0.84, 0.035, 0.48), Vector3(0.05, 0, 0), WOOD_L, 0.01)
			b.box(0, 0.41, -0.26, 0.42, 0.03, 0.36, WOOD, 0.01)
			b.obox(Vector3(0, 0.74, -0.445), Vector3(0.4, 0.2, 0.025), Vector3(-0.13, 0, 0), WOOD, 0.008)
			S.clean(b, 0.3)
			b.obox(Vector3(-0.14, 0.71, 0.18), Vector3(0.22, 0.02, 0.28), Vector3(0.05, 0.2, 0), Color(0.36, 0.46, 0.56), 0.0)
			b.obox(Vector3(0.2, 0.706, 0.2), Vector3(0.3, 0.006, 0.22), Vector3(0.05, -0.15, 0), Color(0.76, 0.75, 0.69), 0.0)
			b.m(-1)
		"counter":
			S.wood(b)
			b.box(0, 0, 0, 2.86, 0.96, 0.6, WOOD, 0.01)
			b.box(0, 0.96, 0.02, 3.0, 0.055, 0.74, WOOD_L, 0.018)
			b.box(0, 0, 0.3, 2.88, 0.1, 0.03, WOOD_D)
			for k in 5:
				b.box(-1.13 + k * 0.565, 0.14, 0.302, 0.52, 0.76, 0.018, WOOD.lightened(0.07), 0.008)
				b.box(-1.13 + k * 0.565, 0.22, 0.313, 0.38, 0.6, 0.012, WOOD.darkened(0.06), 0.005)
			S.clean(b, 0.55)
			b.tbox(0.9, 1.015, -0.04, 0.44, 0.12, 0.42, 0.42, 0.4, Color(0.24, 0.25, 0.28), 0, 0, 0.012)
			b.tbox(0.9, 1.135, 0.0, 0.42, 0.14, 0.34, 0.42, 0.14, Color(0.3, 0.31, 0.34), 0, -0.1, 0.012)
			for k in 12:
				var row := k / 4
				b.obox(Vector3(0.78 + (k % 4) * 0.055, 1.185 + row * 0.035, 0.135 - row * 0.035), Vector3(0.04, 0.025, 0.03), Vector3(0.95, 0, 0), RED if k == 11 else [WHITE, CREAM][k % 2], 0.0)
			b.box(0.98, 1.275, -0.12, 0.24, 0.13, 0.06, Color(0.2, 0.21, 0.24), 0.01)
			b.box(0.98, 1.3, -0.088, 0.19, 0.07, 0.006, Color(0.3, 0.42, 0.36), 0.0)
			b.rbox(-0.8, 1.015, 0.06, 0.28, 0.012, 0.36, 0.15, WHITE, 0.0)
			b.rbox(-0.42, 1.015, -0.06, 0.2, 0.05, 0.28, -0.1, Color(0.42, 0.2, 0.16), 0.004)
			S.chrome(b)
			b.ellipsoid(Vector3(-0.1, 1.02, 0.18), Vector3(0.05, 0.045, 0.05), BRASS, 0.5, 1.0)
			b.m(-1)
		"shopshelf":
			_shop_shelf(b, v)
		"pallet":
			S.wood(b)
			for k in 3:
				b.box(0, 0, -0.38 + k * 0.38, 1.86, 0.09, 0.1, WOOD_D)
			b.boards(Vector3(-0.96, 0.115, -0.47), Vector3(0, 0, 0.94), Vector3(1.92, 0, 0), 0.025, 0.26, WOOD, {"gap": 0.07, "jut": 0.04, "miss": 0.08, "broken": 0.16, "loose": 0.12, "skew": 0.06})
			if v == 1:              # sacks, one torn
				S.cloth(b)
				for q in [[-0.6, 0.22, 0.12, 0.1], [0.1, 0.22, -0.08, -0.14], [0.64, 0.21, 0.16, 1.2], [-0.3, 0.41, 0.0, 0.2], [0.34, 0.4, 0.06, -0.1]]:
					P.bag(b, Vector3(q[0], q[1], q[2]), q[3], 0.72, 0.46, 0.22, Color(0.58, 0.53, 0.42))
				P.spill(b, Vector3(0.72, 0.0, 0.5), 0.22)
			else:
				_carton(b, -0.46, 0.115, 0, 0.84, 0.5, 0.76, 0.02)
				_carton(b, 0.44, 0.115, 0.02, 0.8, 0.42, 0.74, 0.05, Color(0.56, 0.43, 0.29))
				if v == 0:
					_carton(b, -0.38, 0.615, 0.03, 0.6, 0.36, 0.5, 0.15, Color(0.64, 0.5, 0.35))
					_carton(b, 0.5, 0.535, -0.06, 0.42, 0.26, 0.36, -0.3, Color(0.6, 0.48, 0.34))
				else:               # half a tarpaulin over it
					S.cloth(b, 0.5)
					var rows: Array = []
					for j in 6:
						var row: Array = []
						for i in 9:
							var x := -1.0 + i * 0.16
							var z := 0.62 - j * 0.25
							var top := 0.64 if x < -0.04 else 0.56
							var y := top * smoothstep(1.06, 0.8, absf(x + 0.3) * 1.15) * smoothstep(0.66, 0.36, absf(z))
							row.append(Vector3(x, maxf(0.1 + 0.02 * sin(i * 2.0 + j), y + 0.03 * sin(i * 1.7 + j * 2.3)), z))
						rows.append(row)
					b.skin(rows, Color(0.36, 0.4, 0.33))
			# a soaked carton has burst at one corner
			b.dent(0, Vector3(0.85, 0.5, 0.4), 0.2, Vector3(-0.05, -0.07, -0.04))
			b.m(-1)
		"shelf":
			S.paint(b)
			for s in [-1.0, 1.0]:
				for t in [-1.0, 1.0]:
					b.box(s * 0.94, 0, -0.2 + t * 0.22, 0.045, 1.94, 0.045, STEEL_D, 0.006)
				b.rod(Vector3(s * 0.94, 0.2, -0.42), Vector3(s * 0.94, 1.6, 0.02), 0.02, STEEL_D)
			for k in 4:
				b.box(0, 0.1 + k * 0.52, -0.2, 1.92, 0.035, 0.48, STEEL, 0.008)
			_carton(b, -0.6, 0.135, -0.2, 0.5, 0.36, 0.4, 0.04)
			_carton(b, 0.02, 0.135, -0.18, 0.44, 0.28, 0.38, -0.08, Color(0.55, 0.43, 0.3))
			_carton(b, 0.62, 0.655, -0.2, 0.46, 0.3, 0.38, 0.06)
			_carton(b, -0.36, 1.695, -0.2, 0.62, 0.26, 0.4, 0.08)
			S.paint(b, 0.5)
			b.box(0.6, 0.135, -0.18, 0.5, 0.26, 0.3, OLIVE, 0.012)
			b.box(-0.62, 0.655, -0.18, 0.46, 0.2, 0.26, RED.darkened(0.1), 0.012)
			b.box(-0.62, 0.855, -0.18, 0.24, 0.03, 0.03, STEEL_D)
			S.clean(b, 0.5)
			for k in 4:
				b.cyl(-0.2 + k * 0.13, 0.655, -0.1 - 0.16 * (k % 2), 0.055, 0.055, 0.15 + 0.03 * (k % 2), [GREEN, CREAM, BLUE, ORANGE][k], 10, STEEL)
			for k in 3:
				b.tbox(-0.62 + k * 0.62, 1.175, -0.2, 0.42, 0.22, 0.36, 0.48, 0.42, [Color(0.28, 0.4, 0.52), Color(0.46, 0.46, 0.44), Color(0.28, 0.4, 0.52)][k], 0, 0, 0.012)
				b.box(-0.62 + k * 0.62, 1.385, -0.2, 0.4, 0.012, 0.34, Color(0.12, 0.12, 0.13), 0.0)
			for k in 3:
				_bottle(b, Vector3(0.28 + k * 0.13, 1.695, -0.16 - 0.06 * k), 0.24, [TEAL, CREAM, RED][k], 0.04)
			b.m(-1)
		# ------------------------------------------------ clinic
		"hbed":
			_hospital_bed(b)
		"medcab":
			S.paint(b, 0.7)
			b.box(0, 0.04, -0.22, 0.92, 1.78, 0.44, WHITE, 0.014)
			b.box(0, 0.12, 0.004, 0.84, 0.72, 0.014, WHITE.darkened(0.06), 0.005)
			for x: float in [-0.42, 0.0, 0.42]:
				b.box(x, 0.9, 0.008, 0.035, 0.84, 0.016, WHITE, 0.004)
			for y: float in [0.88, 1.72]:
				b.box(0, y, 0.008, 0.88, 0.035, 0.016, WHITE, 0.004)
			S.glass(b)
			b.box(0, 0.91, 0.0, 0.82, 0.81, 0.008, Color(0.2, 0.28, 0.3), 0.0)
			S.clean(b, 0.7)
			for k in 3:
				b.box(0, 0.93 + k * 0.265, 0.0065, 0.8, 0.014, 0.004, WHITE.darkened(0.2), 0.0)
				for i in 8:
					if (i * 3 + k * 2) % 7 != 2:
						var h := 0.1 + 0.035 * ((i * 5 + k) % 3)
						b.box(-0.34 + i * 0.098, 0.944 + k * 0.265, 0.0075, 0.06, h, 0.004, [CREAM, ORANGE, TEAL, WHITE, Color(0.4, 0.22, 0.14)][(i * 2 + k) % 5], 0.0)
			b.box(0, 0.3, 0.013, 0.1, 0.32, 0.004, RED, 0.0)
			b.box(0, 0.41, 0.014, 0.32, 0.1, 0.004, RED, 0.0)
			_carton(b, 0.16, 1.82, -0.2, 0.4, 0.16, 0.28, 0.08, Color(0.74, 0.74, 0.7))
			b.m(-1)
		"screen":
			for k in 3:
				var a: float = [0.45, -0.45, 0.45][k]
				var ax := Vector3(cos(a), 0, -sin(a))
				var c := Vector3(-0.62 + k * 0.62, 0, 0)
				S.chrome(b)
				for s: float in [-1.0, 1.0]:
					b.tube(c + ax * 0.31 * s, c + ax * 0.31 * s + Vector3(0, 1.78, 0), 0.016, 0.016, STEEL, 7)
				for y: float in [0.24, 1.74]:
					b.tube(c - ax * 0.31 + Vector3(0, y, 0), c + ax * 0.31 + Vector3(0, y, 0), 0.013, 0.013, STEEL, 7)
				S.cloth(b, 0.3)
				var n := 10
				for i in n:
					var u0 := lerpf(-0.29, 0.29, float(i) / n)
					var u1 := lerpf(-0.29, 0.29, float(i + 1) / n)
					var dz := Vector3(sin(a), 0, cos(a)) * (0.022 if i % 2 else -0.022)
					var q0 := c + ax * u0 + dz
					var q1 := c + ax * u1 - dz
					b.quad(q0 + Vector3(0, 0.26, 0), q1 + Vector3(0, 0.26, 0), q1 + Vector3(0, 1.73, 0), q0 + Vector3(0, 1.73, 0), Color(0.48, 0.62, 0.56) if i % 4 < 2 else Color(0.53, 0.66, 0.6))
			b.m(-1)
		"benchin":
			S.paint(b)
			b.box(0, 0.34, 0, 1.8, 0.055, 0.07, STEEL_D)
			for s in [-1.0, 1.0]:
				b.tube(Vector3(s * 0.7, 0.36, 0), Vector3(s * 0.7, 0.02, 0.27), 0.022, 0.022, STEEL_D, 8)
				b.tube(Vector3(s * 0.7, 0.36, 0), Vector3(s * 0.7, 0.02, -0.25), 0.022, 0.022, STEEL_D, 8)
			S.clean(b, 0.62)
			for k in 3:
				var col: Color = [ORANGE, ORANGE, Color(0.4, 0.47, 0.52)][k]
				var x := -0.6 + k * 0.6
				puff(b, Vector3(x, 0.435, 0.03), Vector3(0.52, 0.08, 0.5), col, Vector3.ZERO, 6.0)
				puff(b, Vector3(x, 0.66, -0.27), Vector3(0.5, 0.07, 0.42), col, Vector3(PI * 0.5 - 0.18, 0, 0), 5.0)
				b.box(x, 0.43, -0.22, 0.2, 0.12, 0.05, col.darkened(0.15), 0.015)
			S.clean(b, 0.3)
			b.rbox(0.62, 0.482, 0.05, 0.22, 0.008, 0.3, 0.4, Color(0.7, 0.66, 0.56), 0.0)
			b.m(-1)
		"optable":
			_operating_table(b)
		"labbench":
			_lab_bench(b)
		"labcab":
			var lc := Color(0.66, 0.71, 0.72)
			S.rubber(b)
			b.box(0, 0, -0.2, 0.84, 0.05, 0.42, BLACK)
			S.paint(b, 0.6)
			b.box(0, 0.04, -0.2, 0.92, 1.86, 0.5, lc.darkened(0.12), 0.014)
			b.box(0, 0.1, 0.055, 0.84, 0.78, 0.016, lc, 0.006)
			for x: float in [-0.425, 0.425]:
				b.box(x, 0.96, 0.058, 0.04, 0.86, 0.018, lc, 0.004)
			for y: float in [0.94, 1.8]:
				b.box(0, y, 0.058, 0.88, 0.04, 0.018, lc, 0.004)
			S.glass(b)
			b.box(0, 0.97, 0.05, 0.82, 0.84, 0.01, Color(0.15, 0.22, 0.24), 0.0)
			S.clean(b, 0.7)
			for k in 3:
				b.box(0, 1.0 + k * 0.27, 0.056, 0.8, 0.014, 0.004, STEEL, 0.0)
				for i in 5:
					if (i + k) % 3 != 1:
						b.box(-0.3 + i * 0.15, 1.014 + k * 0.27, 0.0575, 0.075, 0.12 + 0.03 * ((i * 3 + k) % 3), 0.004, [g(Color(0.3, 0.7, 0.38)), WHITE, ORANGE, g(Color(0.25, 0.52, 0.75)), CREAM][(i + k) % 5], 0.0)
			b.box(-0.16, 0.36, 0.064, 0.28, 0.28, 0.004, YELLOW, 0.0)
			_trefoil(b, Vector3(-0.16, 0.5, 0.067), 0.07)
			S.chrome(b)
			b.box(0.34, 0.46, 0.08, 0.03, 0.22, 0.03, STEEL, 0.008)
			b.m(-1)
		"tank":
			S.paint(b, 0.6)
			b.lathe(Vector3.ZERO, [Vector2(0.47, 0), Vector2(0.47, 0.06), Vector2(0.43, 0.1), Vector2(0.43, 0.28), Vector2(0.45, 0.3), Vector2(0.45, 0.35), Vector2(0.0, 0.36)], STEEL_D, 22)
			b.lathe(Vector3(0, 1.74, 0), [Vector2(0.44, 0), Vector2(0.45, 0.04), Vector2(0.42, 0.1), Vector2(0.3, 0.2), Vector2(0.12, 0.24), Vector2(0, 0.24)], STEEL, 22)
			for k in 4:
				var a := TAU * k / 4.0 + 0.4
				b.tube(Vector3(cos(a) * 0.4, 0.34, sin(a) * 0.4), Vector3(cos(a) * 0.4, 1.76, sin(a) * 0.4), 0.018, 0.018, STEEL, 7)
			S.glass(b)
			b.cyl(0, 0.35, 0, 0.37, 0.37, 1.4, g(Color(0.2, 0.46, 0.37)), 22)
			# the thing inside, pressed against the glass
			var th := Color(0.08, 0.17, 0.15)
			S.clean(b, 0.8)
			b.ellipsoid(Vector3(0.14, 0.88, 0.3), Vector3(0.12, 0.28, 0.09), th)
			b.ellipsoid(Vector3(0.16, 1.28, 0.3), Vector3(0.1, 0.13, 0.09), th)
			b.pipe([Vector3(0.24, 1.08, 0.28), Vector3(0.33, 0.96, 0.2), Vector3(0.31, 1.12, 0.22), Vector3(0.28, 1.24, 0.26)], 0.032, th, 7)
			b.pipe([Vector3(0.03, 1.06, 0.36), Vector3(-0.1, 0.92, 0.37), Vector3(-0.14, 1.1, 0.35)], 0.032, th, 7)
			for k in 4:
				b.rod(Vector3(-0.14, 1.1, 0.352), Vector3(-0.18 + k * 0.028, 1.2, 0.338 + 0.008 * k), 0.013, th)
			b.pipe([Vector3(0.16, 0.66, 0.3), Vector3(0.22, 0.5, 0.31), Vector3(0.1, 0.38, 0.33)], 0.042, th, 7)
			S.rubber(b)
			b.pipe([Vector3(0.1, 1.95, 0), Vector3(0.12, 2.16, -0.06), Vector3(0.12, 2.28, -0.24), Vector3(0.12, 2.2, -0.44)], 0.045, BLACK, 8)
			S.clean(b)
			b.box(0.1, 0.12, 0.425, 0.2, 0.1, 0.03, bl(Color(0.4, 1.0, 0.5)), 0.0)
			b.box(-0.16, 0.13, 0.41, 0.16, 0.08, 0.02, YELLOW, 0.0)
			b.m(-1)
		# ------------------------------------------------ police, barracks, garage
		"locker":
			S.rubber(b)
			b.box(0, 0, -0.2, 0.88, 0.05, 0.42, BLACK)
			for k in 3:
				var x := -0.31 + k * 0.31
				S.paint(b, 0.5)
				b.box(x, 0.04, -0.2, 0.3, 1.82, 0.48, Color(0.34, 0.42, 0.47), 0.008)
				b.box(x, 0.08, 0.046, 0.272, 1.74, 0.018, Color(0.4, 0.49, 0.54), 0.007)
				S.rubber(b)
				for i in 4:
					b.box(x, 1.52 + i * 0.055, 0.056, 0.15, 0.016, 0.004, Color(0.06, 0.07, 0.08), 0.0)
					b.box(x, 0.2 + i * 0.055, 0.056, 0.15, 0.016, 0.004, Color(0.06, 0.07, 0.08), 0.0)
				S.chrome(b)
				b.box(x + 0.095, 0.92, 0.066, 0.026, 0.1, 0.022, STEEL, 0.006)
				S.clean(b)
				b.box(x, 1.4, 0.056, 0.1, 0.05, 0.003, CREAM, 0.0)
			S.cloth(b)
			P.bag(b, Vector3(0.1, 1.97, -0.2), 0.1, 0.62, 0.34, 0.24, OLIVE.darkened(0.1))
			b.m(-1)
		"toolrack":
			_workbench(b)
		"woodcrate":
			P.box_of_boards(b, 0.88, 0.8, 0.88, [Color(0.56, 0.44, 0.29), Color(0.47, 0.4, 0.28), Color(0.5, 0.36, 0.24)][v % 3], v % 3)
			b.m(-1)
		"ammobox":
			var am := Color(0.31, 0.36, 0.23)
			S.paint(b, 0.45)
			b.box(0, 0, 0, 0.9, 0.34, 0.46, am, 0.012)
			b.box(0, 0.34, 0, 0.94, 0.09, 0.5, am.lightened(0.07), 0.014)
			for s in [-1.0, 1.0]:
				S.paint(b, 0.45)
				b.box(s * 0.3, 0.02, 0.235, 0.05, 0.3, 0.014, am.darkened(0.15), 0.004)
				S.chrome(b)
				b.box(s * 0.3, 0.26, 0.252, 0.06, 0.14, 0.022, STEEL_D, 0.006)
				S.cloth(b)
				b.pipe([Vector3(s * 0.46, 0.24, -0.11), Vector3(s * 0.5, 0.17, -0.08), Vector3(s * 0.5, 0.17, 0.08), Vector3(s * 0.46, 0.24, 0.11)], 0.014, Color(0.5, 0.44, 0.3), 5)
			S.clean(b, 0.3)
			b.box(0, 0.2, 0.232, 0.32, 0.03, 0.003, Color(0.76, 0.72, 0.5), 0.0)
			b.box(-0.04, 0.13, 0.232, 0.24, 0.03, 0.003, Color(0.76, 0.72, 0.5), 0.0)
			b.m(-1)
		"tyres":
			S.rubber(b)
			for k in 3:
				var o := Vector3([0.02, -0.04, 0.03][k], k * 0.235, [0.0, 0.03, -0.03][k])
				b.lathe(o, [Vector2(0.24, 0.02), Vector2(0.3, 0.0), Vector2(0.36, 0.02), Vector2(0.385, 0.055), Vector2(0.385, 0.17), Vector2(0.36, 0.21), Vector2(0.3, 0.23), Vector2(0.24, 0.21), Vector2(0.23, 0.12), Vector2(0.24, 0.02)], Color(0.15, 0.15, 0.16), 24)
				for i in 24:                # tread
					var a := TAU * i / 24.0
					b.obox(o + Vector3(cos(a) * 0.386, 0.112, sin(a) * 0.386), Vector3(0.02, 0.13, 0.055), Vector3(0, -a, 0.0), Color(0.12, 0.12, 0.13), 0.0)
			b.m(-1)
		# ------------------------------------------------ institute
		"console":
			S.paint(b, 0.55)
			b.box(0, 0, 0, 1.9, 0.7, 0.6, STEEL_D, 0.012)
			for k in 3:
				b.box(-0.62 + k * 0.62, 0.1, 0.302, 0.56, 0.52, 0.012, STEEL_D.lightened(0.07), 0.005)
			b.tbox(0, 0.7, 0, 1.92, 0.14, 0.64, 1.92, 0.42, Color(0.36, 0.4, 0.43), 0, -0.1, 0.012)
			S.clean(b, 0.6)
			for s in [-1.0, 1.0]:
				b.box(s * 0.48, 0.84, -0.2, 0.76, 0.54, 0.1, Color(0.13, 0.13, 0.14), 0.014)
				b.box(s * 0.48, 0.89, -0.148, 0.64, 0.42, 0.008, g(Color(0.1, 0.34, 0.37) if s < 0 else Color(0.12, 0.32, 0.18)), 0.0)
				for i in 7:
					b.box(s * 0.48 - 0.26 + i * 0.085, 0.94, -0.143, 0.045, 0.05 + 0.05 * ((i * 3) % 6), 0.003, g(Color(0.45, 0.95, 0.85)), 0.0)
				b.box(s * 0.48, 1.22, -0.143, 0.54, 0.014, 0.003, g(Color(0.7, 1.0, 0.9)), 0.0)
			for i in 14:
				b.obox(Vector3(-0.82 + i * 0.126, 0.792, 0.17), Vector3(0.055, 0.022, 0.05), Vector3(0.75, 0, 0), bl([Color(1.0, 0.3, 0.2), Color(0.4, 1.0, 0.5), Color(1.0, 0.8, 0.3)][(i * 5) % 3]) if i % 3 == 0 else Color(0.6, 0.6, 0.57), 0.0)
			b.box(0.3, 0.842, -0.02, 0.42, 0.02, 0.14, Color(0.55, 0.55, 0.5), 0.005)
			_mug(b, Vector3(-0.2, 0.842, -0.06), WHITE)
			b.m(-1)
		"rack":
			S.paint(b, 0.5)
			b.box(0, 0, -0.04, 0.84, 2.06, 0.82, Color(0.16, 0.17, 0.19), 0.012)
			S.clean(b, 0.55)
			for k in 9:
				b.box(0, 0.12 + k * 0.21, 0.372, 0.74, 0.175, 0.016, Color(0.21, 0.23, 0.26), 0.005)
				for i in 4:
					b.box(-0.3 + i * 0.07, 0.185 + k * 0.21, 0.382, 0.035, 0.03, 0.004, bl([Color(0.3, 1.0, 0.5), Color(0.35, 0.75, 1.0), Color(0.3, 1.0, 0.5), Color(1.0, 0.6, 0.2)][(i + k) % 4]), 0.0)
				for i in 8:
					b.box(0.06 + i * 0.034, 0.15 + k * 0.21, 0.382, 0.016, 0.11, 0.004, Color(0.05, 0.055, 0.06), 0.0)
			S.chrome(b)
			for s in [-1.0, 1.0]:
				b.box(s * 0.395, 0.06, 0.375, 0.03, 1.94, 0.02, STEEL_D, 0.004)
			S.rubber(b)
			for k in 3:
				b.pipe([Vector3(-0.24 + k * 0.09, 2.04, -0.2), Vector3(-0.24 + k * 0.09, 2.22, -0.24), Vector3(-0.22 + k * 0.07, 2.3, -0.42)], 0.028, [Color(0.16, 0.26, 0.46), BLACK, Color(0.5, 0.4, 0.14)][k], 6)
			b.m(-1)
		"leadbox":
			S.paint(b, 0.45)
			b.box(0, 0, 0, 0.86, 0.5, 0.64, Color(0.36, 0.38, 0.4), 0.02)
			b.box(0, 0.5, 0, 0.92, 0.12, 0.7, Color(0.42, 0.44, 0.47), 0.025)
			for s in [-1.0, 1.0]:
				b.box(s * 0.34, 0.34, 0.34, 0.08, 0.22, 0.04, STEEL, 0.01)
				b.pipe([Vector3(s * 0.43, 0.3, -0.14), Vector3(s * 0.5, 0.28, -0.12), Vector3(s * 0.5, 0.28, 0.12), Vector3(s * 0.43, 0.3, 0.14)], 0.016, STEEL_D, 6)
			S.clean(b)
			b.box(0, 0.12, 0.321, 0.3, 0.3, 0.004, YELLOW, 0.0)
			_trefoil(b, Vector3(0, 0.27, 0.324), 0.075)
			b.m(-1)
		"safe3":
			S.paint(b, 0.5)
			b.box(0, 0, -0.08, 0.76, 0.92, 0.7, Color(0.22, 0.3, 0.28), 0.025)
			b.box(0, 0.08, 0.28, 0.62, 0.76, 0.035, Color(0.28, 0.37, 0.35), 0.014)
			for y: float in [0.2, 0.64]:
				b.cyl(-0.33, y, 0.28, 0.022, 0.022, 0.12, STEEL_D, 8)
			S.chrome(b)
			b.tube(Vector3(-0.06, 0.58, 0.29), Vector3(-0.06, 0.58, 0.335), 0.085, 0.075, STEEL, 16)
			for k in 3:
				var a := TAU * k / 3.0 + 0.3
				b.rod(Vector3(0.17, 0.4, 0.345), Vector3(0.17 + cos(a) * 0.11, 0.4 + sin(a) * 0.11, 0.345), 0.02, STEEL)
				b.ball(0.17 + cos(a) * 0.11, 0.4 + sin(a) * 0.11, 0.345, 0.018, STEEL)
			b.tube(Vector3(0.17, 0.4, 0.29), Vector3(0.17, 0.4, 0.355), 0.03, 0.028, STEEL, 10)
			b.box(-0.08, 0.2, 0.3, 0.24, 0.06, 0.006, BRASS, 0.0)
			b.m(-1)
		"txconsole":
			S.paint(b, 0.6)
			b.box(0, 0, -0.05, 1.8, 1.0, 0.68, Color(0.6, 0.64, 0.65), 0.014)
			for s in [-1.0, 1.0]:
				b.box(s * 0.45, 0.1, 0.292, 0.82, 0.82, 0.014, Color(0.67, 0.71, 0.72), 0.006)
				for k in 5:
					b.box(s * 0.45, 0.2 + k * 0.05, 0.302, 0.5, 0.018, 0.004, Color(0.2, 0.22, 0.23), 0.0)
			b.tbox(0, 1.0, -0.05, 1.84, 0.3, 0.72, 1.84, 0.4, Color(0.36, 0.41, 0.44), 0, -0.16, 0.014)
			S.clean(b, 0.6)
			b.box(0, 1.3, -0.22, 1.56, 0.62, 0.16, Color(0.13, 0.13, 0.14), 0.016)
			b.box(-0.3, 1.37, -0.138, 0.76, 0.46, 0.006, g(Color(0.1, 0.34, 0.31)), 0.0)
			for i in 9:
				b.box(-0.6 + i * 0.075, 1.42, -0.134, 0.045, 0.05 + 0.06 * ((i * 5) % 6), 0.003, g(Color(0.75, 1.0, 0.8)), 0.0)
			b.box(0.44, 1.4, -0.138, 0.42, 0.42, 0.006, Color(0.28, 0.31, 0.33), 0.0)
			for i in 6:
				var row := i / 3
				b.box(0.32 + (i % 3) * 0.12, 1.48 + row * 0.16, -0.134, 0.06, 0.06, 0.008, bl([Color(1.0, 0.3, 0.2), Color(0.4, 1.0, 0.5), Color(1.0, 0.8, 0.3)][i % 3]), 0.0)
			for i in 10:
				b.obox(Vector3(-0.56 + i * 0.12, 1.14, 0.155), Vector3(0.05, 0.03, 0.05), Vector3(0.85, 0, 0), [STEEL, RED, STEEL, YELLOW][i % 4], 0.0)
			S.chrome(b)
			for s in [-1.0, 1.0]:
				b.rod(Vector3(0.66 * s, 1.14, 0.16), Vector3(0.66 * s, 1.25, 0.26), 0.022, STEEL)
				b.ball(0.66 * s, 1.26, 0.27, 0.026, RED if s > 0 else BLACK)
			S.rubber(b)
			b.pipe([Vector3(0.6, 1.4, -0.3), Vector3(0.58, 0.9, -0.48), Vector3(0.4, 0.04, -0.5)], 0.03, BLACK, 7)
			b.m(-1)
		# ------------------------------------------------ fences (1 m from cell centre to cell centre), doors
		"f_chain":
			S.paint(b)
			var rust := Color(0.46, 0.42, 0.38)
			b.tube(Vector3(-0.5, 0, 0), Vector3(-0.5 + b.rnd(-0.03, 0.03), 1.98, [0.0, 0.05, -0.06, 0.03][v % 4]), 0.035, 0.035, STEEL if v != 1 else rust, 8)
			if v != 1:              # the rail, or the wire that is left of it
				b.tube(Vector3(-0.5, 1.86, 0), Vector3(0.5, 1.86, 0), 0.02, 0.02, STEEL if v != 3 else rust, 7)
			b.tube(Vector3(-0.5, 0.08, 0), Vector3(0.5, 0.08, 0), 0.012, 0.012, STEEL_D, 6)
			var rows: Array = []
			for j in 7:
				var row: Array = []
				for i in 7:
					var u := i / 6.0
					var t := j / 6.0
					var slack := sin(u * PI)
					var p := Vector3(u - 0.5, 0.08 + 1.78 * t, 0.035 * sin(t * 5.0 + v) * slack)
					if v == 1:         # hangs down between the posts
						p.y -= 0.34 * slack * t
						p.z += 0.1 * slack * t
					elif v == 2:       # cut open at the foot, the flap bent out
						if j < 4 and i in [2, 3, 4] and j < 4 - absi(i - 3):
							p = Vector3.INF
						elif j < 4 and i > 4:
							p.z += 0.1 * (1.0 - t)
					elif v == 3:
						p.z += 0.09 * slack * sin(t * PI)        # something has run against it
					row.append(p)
				rows.append(row)
			b.skin(rows, wire(Color(0.5, 0.53, 0.55) if v != 1 else Color(0.48, 0.42, 0.37)))
			if v == 2:
				b.sheet(Vector3(0.02, 0.06, 0.04), Vector3(0.36, 0.06, 0.3), Vector3(0.2, 0.5, 0.16), Vector3(0.02, 0.55, 0.02), wire(Color(0.5, 0.48, 0.45)), 0.02, 0.0)
			b.m(-1)
		"f_picket":
			S.wood(b)
			var pc := Color(0.6, 0.59, 0.54) if v != 3 else Color(0.5, 0.43, 0.34)
			for k in 4:
				var x := -0.4 + k * 0.25 + b.rnd(-0.025, 0.025)
				var h := b.rnd(0.76, 0.96)
				var w := b.rnd(0.12, 0.17)
				var lean := b.rnd(-0.03, 0.03) * (3.5 if b.odds(0.16) else 1.0)
				if (v == 1 and k == 1) or (v == 3 and k == 2) or (v == 4 and k in [0, 1]):
					continue
				if (v == 2 and k == 2) or (v == 3 and k == 0):          # broken off
					b.plank(Vector3(x, 0.04, 0.02), Vector3(x + lean, b.rnd(0.34, 0.52), 0.02), Vector3(1, 0, 0), w, 0.028, pc, 0.0, 0.1)
					continue
				var q := Vector3(x + lean, h, 0.02 + b.rnd(-0.01, 0.02))
				var cc := b.tone(pc, 0.9)
				b.age = 0.0
				var p0 := Vector3(x, b.rnd(0.02, 0.07), 0.02)
				var sd := b._next_seed()
				var rings: Array = []
				for r in [[p0, 1.0], [q, 1.0], [q + Vector3(b.rnd(-0.02, 0.02), b.rnd(0.06, 0.1), 0), 0.22]]:
					var hw := Vector3(w * 0.5 * float(r[1]), 0, 0)
					var c: Vector3 = r[0]
					rings.append([c - hw - Vector3(0, 0, 0.014), c + hw - Vector3(0, 0, 0.014), c + hw + Vector3(0, 0, 0.014), c - hw + Vector3(0, 0, 0.014)])
				b.beam(rings, cc, 0.0, 0.0, MB.WOOD, sd)
				b.age = 1.0
			for k in 2:
				if v == 4 and k == 1:         # the upper rail has come down
					b.plank(Vector3(0.5, 0.64, -0.02), Vector3(-0.42, 0.06, 0.1), Vector3.UP, 0.07, 0.04, pc.darkened(0.12), 0.0, 0.08)
				else:
					b.plank(Vector3(-0.53, 0.28 + k * 0.4 + b.rnd(-0.03, 0.03), -0.02), Vector3(0.53, 0.28 + k * 0.4 + b.rnd(-0.03, 0.03), -0.02), Vector3.UP, 0.075, 0.04, pc.darkened(0.12))
			if v == 3:                        # mended with whatever was there
				b.plank(Vector3(-0.1, 0.36, 0.045), Vector3(0.48, 0.66, 0.045), Vector3.UP, 0.15, 0.028, WOOD_L)
			b.plank(Vector3(-0.5, -0.02, 0), Vector3(-0.5 + b.rnd(-0.05, 0.05), b.rnd(0.94, 1.1), b.rnd(-0.04, 0.04)), Vector3(1, 0, 0), 0.1, 0.1, pc.darkened(0.1))
			b.m(-1)
		"f_iron":
			b.m(MB.BRICK)
			b.box(0, 0, 0, 1.0, 0.3, 0.2, Color(0.56, 0.52, 0.5), 0.0)
			b.box(-0.5, 0, 0, 0.3, 0.42, 0.3, Color(0.56, 0.52, 0.5), 0.0)
			S.stone(b)
			b.box(0, 0.3, 0, 1.0, 0.05, 0.26, CONC)
			b.obox(Vector3(-0.5 + b.rnd(-0.03, 0.03), 0.45, b.rnd(-0.03, 0.03)), Vector3(0.36, 0.06, 0.36), Vector3(b.rnd(-0.05, 0.05), b.rnd(-0.1, 0.1), b.rnd(-0.05, 0.05)), CONC, 0.015)
			S.paint(b)
			b.bevel = 0.0
			for k in 5:
				var x := -0.4 + k * 0.2
				if v == 1 and k == 2:
					continue
				if v == 3 and k in [1, 2]:
					if k == 1:              # pushed apart: somebody goes in and out here
						b.pipe([Vector3(x, 0.35, 0), Vector3(x - 0.06, 0.7, 0.05), Vector3(x - 0.07, 0.95, 0.05), Vector3(x, 1.29, 0)], 0.016, STEEL_D, 5)
					else:
						b.pipe([Vector3(x, 0.35, 0), Vector3(x + 0.07, 0.65, 0.03), Vector3(x + 0.08, 0.9, 0.06), Vector3(x, 1.2, 0)], 0.016, STEEL_D, 5)
					continue
				var t := Vector3(x + b.rnd(-0.015, 0.015), 1.29, b.rnd(-0.015, 0.015))
				if v == 2 and k == 3:        # bent out at the top
					t = Vector3(x + 0.05, 1.22, 0.16)
				b.rod(Vector3(x, 0.35, 0), t, 0.03, STEEL_D)
				b.rod(t, t + Vector3(0, 0.13, 0.0), 0.034, STEEL_D, 0.02)
			for k in 2:
				b.box(0, 0.5 + k * 0.62, 0, 1.0, 0.04, 0.045, STEEL_D, 0.0)
			b.m(-1)
		"gate":
			S.paint(b, 0.5)
			b.box(0, 0.06, 0, 7.0, 2.2, 0.1, Color(0.4, 0.45, 0.47), 0.0)
			for k in 8:
				b.box(-3.44 + k * 0.982, 0.06, 0, 0.12, 2.2, 0.2, STEEL_D)
			for k in 7:
				for s in [-1.0, 1.0]:
					b.box(-2.95 + k * 0.982, 0.2, s * 0.056, 0.74, 0.84, 0.02, Color(0.44, 0.49, 0.51), 0.008)
					b.box(-2.95 + k * 0.982, 1.24, s * 0.056, 0.74, 0.86, 0.02, Color(0.44, 0.49, 0.51), 0.008)
			for y: float in [0.06, 1.1, 2.16]:
				b.box(0, y, 0, 7.0, 0.1, 0.18, STEEL_D)
			S.clean(b, 0.4)
			for k in 24:
				var x := -3.36 + k * 0.292
				for s in [-1.0, 1.0]:
					b.hexa([Vector3(x - 0.14, 0.5, s * 0.068), Vector3(x, 0.5, s * 0.068), Vector3(x, 0.5, s * 0.073), Vector3(x - 0.14, 0.5, s * 0.073),
						Vector3(x, 0.78, s * 0.068), Vector3(x + 0.14, 0.78, s * 0.068), Vector3(x + 0.14, 0.78, s * 0.073), Vector3(x, 0.78, s * 0.073)], YELLOW.darkened(0.1), 0.0)
			b.box(0, 1.4, 0.075, 1.6, 0.5, 0.02, WHITE, 0.0)
			b.box(-0.5, 1.5, 0.088, 0.3, 0.3, 0.004, TEAL, 0.0)
			for k in 4:
				b.box(0.2 + 0.04 * (k % 2), 1.5 + k * 0.085, 0.088, 0.78 - 0.12 * (k % 2), 0.035, 0.004, Color(0.3, 0.34, 0.36), 0.0)
			b.dent(0, Vector3(1.9, 0.8, 0.06), 0.6, Vector3(0, 0, -0.07))
			b.dent(0, Vector3(-2.2, 1.5, 0.06), 0.45, Vector3(0, 0, -0.05))
			b.m(-1)
		"door2":
			for s in [-1.0, 1.0]:
				S.paint(b, 0.55)
				b.box(s * 0.5, 0, 0, 0.98, 2.2, 0.1, Color(0.48, 0.54, 0.57), 0.012)
				for t in [-1.0, 1.0]:
					b.box(s * 0.5, 0.36, t * 0.054, 0.74, 0.72, 0.014, Color(0.53, 0.59, 0.62), 0.006)
					b.box(s * 0.5, 1.26, t * 0.054, 0.6, 0.62, 0.016, Color(0.53, 0.59, 0.62), 0.006)
				S.glass(b)
				for t in [-1.0, 1.0]:
					b.box(s * 0.5, 1.31, t * 0.062, 0.5, 0.52, 0.006, GLASS, 0.0)
				S.chrome(b)
				for t in [-1.0, 1.0]:
					b.pipe([Vector3(s * 0.1, 0.92, t * 0.045), Vector3(s * 0.1, 0.94, t * 0.09), Vector3(s * 0.1, 1.2, t * 0.09), Vector3(s * 0.1, 1.22, t * 0.045)], 0.014, STEEL, 6)
				S.clean(b, 0.4)
				for t in [-1.0, 1.0]:
					for k in 6:
						var x: float = s * 0.5 - 0.42 + k * 0.152
						b.hexa([Vector3(x - 0.04, 0.12, t * 0.051), Vector3(x + 0.04, 0.12, t * 0.051), Vector3(x + 0.04, 0.12, t * 0.055), Vector3(x - 0.04, 0.12, t * 0.055),
							Vector3(x + 0.04, 0.28, t * 0.051), Vector3(x + 0.12, 0.28, t * 0.051), Vector3(x + 0.12, 0.28, t * 0.055), Vector3(x + 0.04, 0.28, t * 0.055)], YELLOW, 0.0)
			S.paint(b)
			b.box(0, 2.2, 0, 2.0, 0.2, 0.2, STEEL_D)
			b.m(-1)
		"w_frame":
			var fr := Color(0.62, 0.62, 0.57)
			S.wood(b)
			b.box(0, 0.5, 0, 1.0, 0.06, 0.34, fr)
			b.box(0, 1.84, 0, 1.0, 0.06, 0.16, fr)
			for s in [-1.0, 1.0]:
				b.box(s * 0.47, 0.56, 0, 0.06, 1.28, 0.1, fr)
			b.box(0, 1.46, 0, 0.9, 0.045, 0.06, fr)
			b.box(0.1, 1.5, 0, 0.04, 0.34, 0.055, fr)
			# what is left of the panes
			S.glass(b)
			var gs := Color(0.36, 0.47, 0.52)
			b.quad(Vector3(-0.44, 0.56, 0), Vector3(-0.1, 0.56, 0), Vector3(-0.3, 0.72, 0), Vector3(-0.44, 0.98, 0), gs)
			b.quad(Vector3(0.44, 1.46, 0), Vector3(0.44, 1.06, 0), Vector3(0.36, 1.28, 0), Vector3(0.2, 1.46, 0), gs)
			b.quad(Vector3(0.44, 0.56, 0), Vector3(0.44, 0.74, 0), Vector3(0.34, 0.64, 0), Vector3(0.24, 0.56, 0), gs)
			b.quad(Vector3(-0.44, 1.5, 0), Vector3(0.08, 1.5, 0), Vector3(0.08, 1.84, 0), Vector3(-0.44, 1.84, 0), gs)
			b.m(-1)
		_:
			b.box(0, 0, 0, 0.8, 0.8, 0.8, Color(1, 0, 1))


# ------------------------------------------------------------------ bigger pieces
## Radiation sign: three blades and a dot, flat on a wall that looks to +Z.
static func _trefoil(b: MB, p: Vector3, r: float) -> void:
	for k in 3:
		var a := TAU * k / 3.0 + PI * 0.5
		var q: Array = []
		for s in [[0.42, -0.42], [1.5, -0.5], [1.5, 0.5], [0.42, 0.42]]:
			var t: float = a + float(s[1])
			q.append(p + Vector3(cos(t), sin(t), 0) * r * float(s[0]))
		b.quad(q[0], q[1], q[2], q[3], BLACK, p - Vector3(0, 0, 1))
	b.tube(p - Vector3(0, 0, 0.002), p + Vector3(0, 0, 0.002), r * 0.3, r * 0.3, BLACK, 9)


## A crocheted cloth over the back of a chair.
static func _antimacassar(b: MB, p: Vector3, w: float, col: Color) -> void:
	for q in [[-0.1, -0.2, -0.08, -0.01], [-0.08, -0.01, 0.06, 0.005], [0.06, 0.005, 0.15, -0.2]]:
		b.quad(p + Vector3(-w * 0.5, q[1], q[0]), p + Vector3(w * 0.5, q[1], q[0]), p + Vector3(w * 0.5, q[3], q[2]), p + Vector3(-w * 0.5, q[3], q[2]), col)


## A slit in a cushion with the stuffing coming out.
static func _tear(b: MB, p: Vector3, nn: Vector3, r: Vector2) -> void:
	nn = nn.normalized()
	b.splat(p + nn * 0.006, nn, r * 1.25, Color(0.13, 0.1, 0.08), 8)
	b.splat(p + nn * 0.012, nn, r * 0.8, Color(0.72, 0.68, 0.56), 7)


static func _sofa(b: MB) -> void:
	var cl := Color(0.45, 0.32, 0.24)
	S.wood(b)
	for s in [-1.0, 1.0]:
		for t in [-1.0, 1.0]:
			b.cyl(s * 0.84, 0, t * 0.34, 0.024, 0.036, 0.11, WOOD_D, 8)
	S.cloth(b)
	b.box(0, 0.1, 0, 1.8, 0.2, 0.82, cl.darkened(0.24), 0.04)
	b.tbox(0, 0.26, -0.36, 1.8, 0.46, 0.18, 1.76, 0.14, cl.darkened(0.14), 0, -0.02, 0.04)
	for s in [-1.0, 1.0]:
		puff(b, Vector3(s * 0.4, 0.58, -0.25), Vector3(0.8, 0.22, 0.5), cl, Vector3(PI * 0.5 - 0.16, 0, 0.02 * s))
		puff(b, Vector3(s * 0.4, 0.38, 0.1), Vector3(0.79, 0.2, 0.64), cl.lightened(0.07))
		puff(b, Vector3(s * 0.86, 0.38, 0.02), Vector3(0.22, 0.5, 0.86), cl.darkened(0.05), Vector3.ZERO, 7.0)
	puff(b, Vector3(0.54, 0.6, -0.06), Vector3(0.38, 0.13, 0.36), Color(0.66, 0.5, 0.22), Vector3(PI * 0.5 - 0.4, 0.2, 0.25), 4.0)
	_tear(b, Vector3(0.36, 0.49, 0.2), Vector3(0, 1, 0.12), Vector2(0.14, 0.06))
	_tear(b, Vector3(-0.1, 0.74, -0.13), Vector3(0, 0.2, 1), Vector2(0.05, 0.12))
	# a blanket left over one arm
	var sec := [Vector2(-0.99, 0.2), Vector2(-0.985, 0.6), Vector2(-0.94, 0.655), Vector2(-0.79, 0.655), Vector2(-0.735, 0.6), Vector2(-0.7, 0.5), Vector2(-0.4, 0.495)]
	for k in sec.size() - 1:
		for i in 4:
			var z0 := -0.16 + i * 0.12
			var p: Vector2 = sec[k]
			var q: Vector2 = sec[k + 1]
			var f0 := 0.012 * sin(i * 2.4)
			var f1 := 0.012 * sin((i + 1) * 2.4)
			b.quad(Vector3(p.x, p.y + f0, z0), Vector3(q.x, q.y + f0, z0), Vector3(q.x, q.y + f1, z0 + 0.12), Vector3(p.x, p.y + f1, z0 + 0.12), Color(0.32, 0.4, 0.44).lightened(0.05 * (i % 2)))
	b.m(-1)


static func _kitchen(b: MB) -> void:
	var body := Color(0.6, 0.63, 0.54)
	var door := Color(0.68, 0.71, 0.61)
	S.wood(b)
	b.box(0, 0.08, -0.14, 1.94, 0.76, 0.6, body, 0.008)
	b.box(0, 0, -0.18, 1.9, 0.09, 0.5, BLACK)
	b.box(0, 0.84, -0.12, 2.0, 0.05, 0.7, WOOD_L, 0.014)
	b.box(0, 1.46, -0.3, 1.94, 0.58, 0.32, body, 0.008)
	for k in 4:
		var x := -0.72 + k * 0.48
		b.box(x, 0.12, 0.166, 0.45, 0.69, 0.02, door, 0.008)
		b.box(x, 0.2, 0.176, 0.32, 0.5, 0.012, body.darkened(0.06), 0.005)
		if k != 2:
			b.box(x, 1.49, -0.134, 0.45, 0.52, 0.02, door, 0.008)
			b.box(x, 1.56, -0.124, 0.32, 0.38, 0.012, body.darkened(0.06), 0.005)
		else:                          # its door stands open
			b.box(x, 1.49, -0.138, 0.44, 0.52, 0.006, Color(0.2, 0.19, 0.17), 0.0)
			b.box(x, 1.74, -0.13, 0.42, 0.02, 0.01, body, 0.0)
			b.obox(Vector3(x + 0.31, 1.72, 0.02), Vector3(0.44, 0.52, 0.02), Vector3(0, 1.1, 0.06), door, 0.008)
	S.chrome(b)
	for k in 4:
		var x := -0.72 + k * 0.48
		b.box(x, 0.745, 0.184, 0.14, 0.018, 0.018, STEEL, 0.004)
		if k != 2:
			b.box(x, 1.515, -0.116, 0.14, 0.018, 0.018, STEEL, 0.004)
	b.box(0.42, 0.888, -0.12, 0.62, 0.01, 0.46, STEEL, 0.004)
	b.box(0.42, 0.8985, -0.1, 0.46, 0.002, 0.34, Color(0.2, 0.21, 0.22), 0.0)
	b.pipe([Vector3(0.42, 0.89, -0.38), Vector3(0.42, 1.12, -0.38), Vector3(0.42, 1.19, -0.33), Vector3(0.42, 1.2, -0.24), Vector3(0.42, 1.13, -0.18)], 0.014, STEEL, 7)
	for s in [-1.0, 1.0]:
		b.rod(Vector3(0.42 + s * 0.04, 0.93, -0.38), Vector3(0.42 + s * 0.11, 0.95, -0.36), 0.02, STEEL)
	S.clean(b, 0.7)
	for k in 5:
		_plate(b, Vector3(-0.04, 0.89 + k * 0.014, -0.22), 0.11)
	b.lathe(Vector3(-0.36, 0.89, -0.24), [Vector2(0.06, 0), Vector2(0.065, 0.02), Vector2(0.065, 0.15), Vector2(0.05, 0.16), Vector2(0, 0.17)], TEAL, 12)
	b.lathe(Vector3(-0.54, 0.89, -0.26), [Vector2(0.05, 0), Vector2(0.055, 0.02), Vector2(0.055, 0.12), Vector2(0.04, 0.13), Vector2(0, 0.14)], CREAM, 12)
	_bottle(b, Vector3(-0.78, 0.89, -0.3), 0.3, Color(0.36, 0.24, 0.12), 0.042)
	_mug(b, Vector3(0.82, 0.89, -0.02), BLUE)
	for k in 3:                       # seen through the open cupboard
		b.cyl(0.14 + k * 0.1, 1.5, -0.13, 0.036, 0.036, 0.1 + 0.02 * k, [RED, CREAM, GREEN][k], 8)
	S.wood(b)
	b.rbox(-0.62, 0.89, 0.02, 0.34, 0.02, 0.22, 0.2, WOOD_D, 0.006)
	S.chrome(b)
	b.rbox(-0.62, 0.911, 0.03, 0.2, 0.004, 0.035, 0.5, STEEL, 0.0)
	b.m(-1)


static func _bookshelf(b: MB, v := 0) -> void:
	S.wood(b)
	b.box(0, 0, -0.44, 1.9, 2.0, 0.03, WOOD_D, 0.0)
	for s in [-1, 0, 1]:
		b.box(s * 0.94, 0, -0.27, 0.045, 2.0, 0.36, WOOD)
	b.box(0, 2.0, -0.26, 1.98, 0.05, 0.42, WOOD_D, 0.014)
	var cols := [RED.darkened(0.15), BLUE.darkened(0.1), GREEN, CREAM, Color(0.5, 0.36, 0.2), TEAL.darkened(0.1), Color(0.36, 0.24, 0.34), ORANGE.darkened(0.3), Color(0.2, 0.2, 0.22)]
	for k in 4:
		var y := 0.06 + k * 0.48
		S.wood(b)
		b.box(0, y - 0.02, -0.27, 1.9, 0.035, 0.36, WOOD, 0.006)
		S.clean(b, 0.35)
		for half in 2:
			var x: float = [-0.91, 0.03][half]
			var end := x + 0.88
			var i := k * 5 + half * 6 + 4
			while x < end - 0.06:
				var w := 0.034 + 0.014 * ((i * 7 + k) % 4)
				var h := 0.24 + 0.035 * ((i * 5) % 5)
				var col: Color = cols[(i * 4 + k) % 9]
				if v and (k * 2 + half + i / 7) % 3 == 0:                     # pulled out
					x += w
					i += 1
					continue
				if (i * 11 + k * 3) % 23 == 0 and x < end - 0.3:              # a pile lying down
					for j in 4:
						b.rbox(x + 0.13, y + 0.015 + j * 0.04, -0.25, 0.24 - 0.02 * (j % 2), 0.036, 0.18, 0.06 * (j % 3 - 1), cols[(i + j * 2) % 9], 0.0)
					x += 0.28
				elif (i * 5 + k) % 13 == 0 and x < end - 0.2:                 # one leans over a gap
					b.obox(Vector3(x + 0.07, y + 0.015 + h * 0.48, -0.24), Vector3(w, h, 0.2), Vector3(0, 0, 0.3), col, 0.0)
					x += 0.15
				else:
					b.box(x + w * 0.5, y + 0.015, -0.24 - 0.012 * (i % 3), w * 0.94, h, 0.2, col, 0.0)
					if i % 2 == 0:
						b.box(x + w * 0.5, y + 0.015 + h * 0.7, -0.139 - 0.012 * (i % 3), w * 0.95, 0.03, 0.003, BRASS if i % 4 else WHITE, 0.0)
					x += w
				i += 1
	if v:                              # they lie in front of it
		for j in 9:
			b.obox(Vector3(b.rnd(-0.85, 0.85), 0.03 + 0.03 * (j % 3), b.rnd(0.0, 0.34)), Vector3(0.2, 0.04, 0.27), Vector3(b.rnd(-0.15, 0.15), b.rnd(0.0, 3.0), b.rnd(-0.1, 0.1)), cols[j], 0.0)
	S.clean(b, 0.7)
	b.lathe(Vector3(0.6, 2.05, -0.26), [Vector2(0.06, 0), Vector2(0.02, 0.03), Vector2(0.015, 0.07), Vector2(0.015, 0.08)], BRASS, 10)
	b.ellipsoid(Vector3(0.6, 2.22, -0.26), Vector3(0.13, 0.13, 0.13), Color(0.3, 0.45, 0.52))
	b.m(-1)


static func _desk(b: MB) -> void:
	S.wood(b)
	b.box(0, 0.7, 0, 1.86, 0.045, 0.9, WOOD_L, 0.014)
	b.box(-0.68, 0, 0, 0.44, 0.7, 0.8, WOOD, 0.01)
	b.box(0.86, 0, 0, 0.05, 0.7, 0.8, WOOD, 0.01)
	b.box(0.1, 0.3, 0.36, 1.2, 0.4, 0.03, WOOD, 0.008)
	for k in 3:
		b.box(-0.68, 0.06 + k * 0.215, -0.405, 0.4, 0.19, 0.02, WOOD.lightened(0.07), 0.007)
	S.chrome(b)
	for k in 3:
		b.box(-0.68, 0.145 + k * 0.215, -0.422, 0.12, 0.02, 0.016, STEEL, 0.004)
	var pc := Color(0.6, 0.58, 0.5)
	S.clean(b, 0.45)
	b.box(0.12, 0.745, 0.1, 0.46, 0.09, 0.42, pc, 0.012)
	b.box(0.12, 0.85, 0.05, 0.42, 0.36, 0.12, pc, 0.016)
	b.tbox(0.12, 0.87, 0.24, 0.36, 0.3, 0.28, 0.3, 0.2, pc.darkened(0.08), 0, -0.02, 0.016)
	b.box(0.12, 0.745, -0.24, 0.44, 0.026, 0.16, pc.darkened(0.04), 0.008)
	for r in 3:
		b.box(0.12, 0.77, -0.285 + r * 0.044, 0.4, 0.006, 0.034, Color(0.42, 0.41, 0.37), 0.0)
	S.glass(b)
	b.box(0.12, 0.885, -0.012, 0.33, 0.27, 0.008, Color(0.14, 0.19, 0.19), 0.0)
	S.clean(b, 0.3)
	for k in 5:
		b.rbox(-0.52, 0.745 + k * 0.014, 0.1, 0.22, 0.013, 0.3, 0.05 * ((k * 3) % 4 - 1.5), WHITE.darkened(0.05 * (k % 2)), 0.0)
	b.rbox(0.62, 0.745, -0.1, 0.22, 0.004, 0.3, 0.3, Color(0.76, 0.74, 0.66), 0.0)
	b.rbox(0.7, 0.75, -0.02, 0.22, 0.004, 0.3, -0.2, Color(0.72, 0.7, 0.62), 0.0)
	_mug(b, Vector3(-0.24, 0.745, -0.28), GREEN)
	# desk lamp
	S.paint(b, 0.6)
	b.lathe(Vector3(-0.76, 0.745, 0.2), [Vector2(0.085, 0), Vector2(0.08, 0.02), Vector2(0.02, 0.03), Vector2(0, 0.03)], Color(0.3, 0.16, 0.13), 14)
	b.pipe([Vector3(-0.76, 0.77, 0.2), Vector3(-0.78, 0.98, 0.22), Vector3(-0.72, 1.16, 0.1), Vector3(-0.66, 1.17, -0.02)], 0.009, STEEL, 6)
	b.lathe(Vector3(-0.64, 1.07, -0.06), [Vector2(0.095, 0), Vector2(0.06, 0.07), Vector2(0.03, 0.11), Vector2(0, 0.12)], Color(0.3, 0.16, 0.13), 14, Basis(Vector3.RIGHT, 0.35))
	b.m(-1)


static func _shop_shelf(b: MB, v := 0) -> void:
	S.paint(b)
	b.box(0, 0, 0, 2.94, 0.14, 0.78, STEEL_D, 0.01)
	b.box(0, 0.14, 0, 2.9, 1.5, 0.04, Color(0.6, 0.6, 0.55), 0.0)
	for s in [-1.0, 1.0]:
		b.box(s * 1.45, 0.1, 0, 0.04, 1.56, 0.5, Color(0.55, 0.55, 0.52), 0.01)
		for k in 2:
			b.box(0, 0.62 + k * 0.48, s * 0.2, 2.88, 0.025, 0.36, GREY, 0.006)
			b.box(0, 0.605 + k * 0.48, s * 0.385, 2.88, 0.045, 0.012, CREAM, 0.0)
	b.box(0, 1.62, 0, 2.94, 0.07, 0.14, RED.darkened(0.1), 0.015)
	S.clean(b, 0.5)
	var cols := [RED, YELLOW, BLUE, CREAM, GREEN, ORANGE, WHITE, TEAL]
	for side in 2:
		var sz: float = [-1.0, 1.0][side]
		for k in 3:
			var y := 0.14 if k == 0 else 0.165 + k * 0.48
			var x := -1.38
			var i := k * 2 + side * 3
			while x < 1.2:
				var w := 0.2 + 0.07 * ((i * 5) % 3)
				var col: Color = cols[(i * 3 + k + side) % 8]
				if (i * 7 + k * 3) % 5 < [3, 2, 1][v]:
					match (i + k) % 3:
						0:        # cartons
							b.box(x + w * 0.5, y, sz * 0.2, w * 0.8, 0.2 + 0.07 * (i % 3), 0.24, col, 0.006)
							b.box(x + w * 0.5, y + 0.06, sz * 0.322, w * 0.5, 0.08, 0.004, WHITE, 0.0)
						1:        # tins
							for j in 2:
								b.cyl(x + w * (0.28 + 0.44 * j), y, sz * 0.25, 0.048, 0.048, 0.13, col, 9, STEEL)
								b.cyl(x + w * (0.28 + 0.44 * j), y, sz * 0.12, 0.048, 0.048, 0.13, col, 9, STEEL)
							if i % 2 == 0:
								b.cyl(x + w * 0.5, y + 0.13, sz * 0.24, 0.048, 0.048, 0.13, col, 9, STEEL)
						2:        # bottles
							for j in 3:
								_bottle(b, Vector3(x + w * (0.2 + 0.3 * j), y, sz * (0.2 + 0.05 * (j % 2))), 0.27, col.darkened(0.15), 0.034)
				x += w
				i += 1
	if v:                              # the shelf on this side has come down at one end, what was on it lies about
		for j in 6:
			b.obox(Vector3(b.rnd(-1.3, 1.3), 0.07, b.rnd(0.42, 0.56)), Vector3(0.2, 0.13, 0.16), Vector3(b.rnd(-0.3, 0.3), b.rnd(0.0, 3.0), 0), cols[(j * 3 + v) % 8], 0.004)
		S.paint(b)
		b.obox(Vector3(0.35 - 0.7 * (v - 1), 0.86, 0.36), Vector3(1.5, 0.02, 0.34), Vector3(0.25, 0, 0.2 - 0.4 * (v - 1)), GREY, 0.0)
	b.m(-1)


static func _hospital_bed(b: MB) -> void:
	S.chrome(b)
	for s in [-1.0, 1.0]:
		var h := 0.98 if s < 0.0 else 0.74
		var z: float = s * 0.95
		b.pipe([Vector3(-0.42, 0.1, z), Vector3(-0.42, h - 0.08, z), Vector3(-0.36, h, z), Vector3(0.36, h, z), Vector3(0.42, h - 0.08, z), Vector3(0.42, 0.1, z)], 0.02, STEEL, 8)
		for k in 4:
			b.tube(Vector3(-0.24 + k * 0.16, 0.42, z), Vector3(-0.24 + k * 0.16, h, z), 0.009, 0.009, STEEL, 6)
		b.box(s * 0.42, 0.38, 0, 0.03, 0.055, 1.88, STEEL, 0.006)
		b.tube(Vector3(s * 0.45, 0.66, -0.2), Vector3(s * 0.45, 0.66, 0.5), 0.013, 0.013, STEEL, 7)
		for t: float in [-0.2, 0.5]:
			b.tube(Vector3(s * 0.45, 0.42, t), Vector3(s * 0.45, 0.66, t), 0.011, 0.011, STEEL, 6)
	S.rubber(b)
	for s in [-1.0, 1.0]:
		for t in [-1.0, 1.0]:
			b.tube(Vector3(s * 0.42 - 0.015, 0.06, t * 0.95), Vector3(s * 0.42 + 0.015, 0.06, t * 0.95), 0.06, 0.06, BLACK, 10)
	S.cloth(b)
	puff(b, Vector3(0, 0.51, 0.26), Vector3(0.8, 0.16, 1.28), Color(0.74, 0.75, 0.74), Vector3.ZERO, 12.0)
	puff(b, Vector3(0, 0.63, -0.6), Vector3(0.8, 0.15, 0.68), Color(0.74, 0.75, 0.74), Vector3(0.52, 0, 0), 12.0)
	puff(b, Vector3(0.0, 0.79, -0.68), Vector3(0.52, 0.13, 0.32), Color(0.78, 0.79, 0.78), Vector3(0.52, 0.05, 0), 4.0)
	drape(b, 0.605, 0.415, -0.1, 0.84, 0.15, Color(0.42, 0.58, 0.56), 5.0)
	S.chrome(b)
	b.tube(Vector3(0.44, 0.04, -0.82), Vector3(0.44, 1.84, -0.82), 0.013, 0.011, STEEL, 7)
	b.pipe([Vector3(0.34, 1.8, -0.82), Vector3(0.36, 1.85, -0.82), Vector3(0.52, 1.85, -0.82), Vector3(0.54, 1.8, -0.82)], 0.008, STEEL, 5)
	S.clean(b, 0.85)
	b.box(0.35, 1.52, -0.82, 0.12, 0.2, 0.04, Color(0.66, 0.74, 0.72), 0.014)
	S.rubber(b)
	b.pipe([Vector3(0.35, 1.52, -0.82), Vector3(0.36, 1.2, -0.78), Vector3(0.3, 0.8, -0.5), Vector3(0.22, 0.66, -0.3)], 0.005, Color(0.5, 0.52, 0.5), 4)
	S.clean(b, 0.3)
	b.obox(Vector3(0.0, 0.58, 0.975), Vector3(0.24, 0.3, 0.012), Vector3(0.08, 0, 0), Color(0.76, 0.75, 0.68), 0.0)
	b.m(-1)


static func _operating_table(b: MB) -> void:
	S.paint(b, 0.65)
	b.box(0, 0, 0, 0.62, 0.1, 0.5, STEEL_D, 0.025)
	S.chrome(b)
	b.cyl(0, 0.1, 0, 0.1, 0.1, 0.4, STEEL, 14)
	b.cyl(0, 0.46, 0, 0.14, 0.14, 0.3, STEEL_D, 14)
	b.box(0, 0.75, 0, 1.84, 0.045, 0.52, STEEL, 0.01)
	for s in [-1.0, 1.0]:
		b.box(0.1, 0.77, s * 0.285, 1.3, 0.03, 0.02, STEEL, 0.0)
	S.clean(b, 0.6)
	puff(b, Vector3(0.22, 0.84, 0), Vector3(1.4, 0.1, 0.54), Color(0.2, 0.3, 0.29), Vector3.ZERO, 14.0)
	puff(b, Vector3(-0.72, 0.85, 0), Vector3(0.4, 0.12, 0.42), Color(0.23, 0.34, 0.33), Vector3.ZERO, 7.0)
	S.cloth(b)
	var from := b.v.size()
	drape(b, 0.893, 0.3, -0.36, 0.52, 0.2, Color(0.4, 0.5, 0.45), 4.0)
	b.turn(from, PI * 0.5)
	for i in range(from, b.v.size()):
		b.v[i] += Vector3(0.2, 0, 0)
	S.clean(b, 0.7)
	b.rbox(0.3, 0.922, 0.02, 0.3, 0.003, 0.22, 0.4, Color(0.3, 0.07, 0.06), 0.0)
	S.chrome(b)
	b.tube(Vector3(0.86, 0, -0.4), Vector3(0.86, 2.05, -0.4), 0.03, 0.026, STEEL, 9)
	b.lathe(Vector3(0.86, 0, -0.4), [Vector2(0.2, 0), Vector2(0.18, 0.05), Vector2(0.0, 0.07)], STEEL_D, 14)
	b.pipe([Vector3(0.86, 2.03, -0.4), Vector3(0.62, 2.16, -0.28), Vector3(0.22, 2.16, -0.06), Vector3(0.1, 2.04, 0)], 0.022, STEEL, 7)
	S.clean(b, 0.7)
	b.lathe(Vector3(0.1, 1.86, 0), [Vector2(0.35, 0.0), Vector2(0.36, 0.04), Vector2(0.26, 0.13), Vector2(0.1, 0.18), Vector2(0.0, 0.19)], WHITE, 22)
	b.cyl(0.1, 1.853, 0, 0.345, 0.345, 0.006, Color(0.6, 0.62, 0.62), 22)
	for k in 7:
		var a := TAU * k / 6.0
		var r := 0.22 if k < 6 else 0.0
		b.cyl(0.1 + cos(a) * r, 1.845, sin(a) * r, 0.075, 0.075, 0.01, pw(Color(0.9, 1.0, 1.0)), 12)
	b.m(-1)


static func _lab_bench(b: MB) -> void:
	S.paint(b, 0.65)
	b.box(0, 0.06, -0.06, 1.94, 0.76, 0.72, WHITE, 0.01)
	S.rubber(b)
	b.box(0, 0, -0.08, 1.88, 0.07, 0.62, BLACK)
	S.clean(b, 0.6)
	b.box(0, 0.82, -0.06, 2.0, 0.045, 0.82, Color(0.2, 0.22, 0.23), 0.012)
	S.paint(b, 0.65)
	for k in 4:
		b.box(-0.72 + k * 0.48, 0.1, 0.304, 0.45, 0.69, 0.016, Color(0.69, 0.73, 0.73), 0.006)
	S.chrome(b)
	for k in 4:
		b.box(-0.72 + k * 0.48, 0.72, 0.32, 0.16, 0.02, 0.016, STEEL, 0.004)
	for s in [-1.0, 1.0]:
		b.box(s * 0.92, 0.865, -0.42, 0.035, 0.66, 0.035, STEEL, 0.005)
	for k in 2:
		b.box(0, 1.2 + k * 0.3, -0.4, 1.94, 0.022, 0.2, STEEL, 0.005)
	# microscope
	S.clean(b, 0.65)
	b.box(-0.68, 0.865, -0.02, 0.2, 0.04, 0.26, BLACK, 0.012)
	b.pipe([Vector3(-0.68, 0.89, -0.12), Vector3(-0.68, 1.04, -0.15), Vector3(-0.68, 1.16, -0.11), Vector3(-0.68, 1.2, -0.03)], 0.03, Color(0.2, 0.21, 0.23), 8)
	b.box(-0.68, 1.0, 0.0, 0.16, 0.016, 0.16, BLACK, 0.004)
	S.chrome(b)
	b.tube(Vector3(-0.68, 1.02, 0.0), Vector3(-0.68, 1.16, 0.0), 0.018, 0.026, STEEL, 9)
	b.tube(Vector3(-0.68, 1.14, 0.0), Vector3(-0.68, 1.3, -0.13), 0.028, 0.024, STEEL, 9)
	# glassware
	S.glass(b)
	b.lathe(Vector3(-0.28, 0.865, 0.02), [Vector2(0.1, 0), Vector2(0.105, 0.015), Vector2(0.035, 0.16), Vector2(0.03, 0.22), Vector2(0.038, 0.225), Vector2(0, 0.226)], g(Color(0.3, 0.7, 0.36)), 14)
	b.ellipsoid(Vector3(-0.04, 0.97, 0.06), Vector3(0.085, 0.085, 0.085), g(Color(0.75, 0.48, 0.18)))
	b.tube(Vector3(-0.04, 1.04, 0.06), Vector3(-0.04, 1.16, 0.06), 0.024, 0.024, Color(0.55, 0.62, 0.62), 9)
	b.lathe(Vector3(0.12, 0.865, 0.16), [Vector2(0.045, 0), Vector2(0.045, 0.12), Vector2(0.04, 0.12), Vector2(0.038, 0.02), Vector2(0, 0.02)], Color(0.5, 0.58, 0.58), 12)
	S.chrome(b)
	b.lathe(Vector3(-0.04, 0.865, 0.06), [Vector2(0.06, 0), Vector2(0.06, 0.02), Vector2(0.05, 0.03)], STEEL_D, 12)
	# analyser
	S.clean(b, 0.5)
	b.box(0.52, 0.865, -0.12, 0.54, 0.3, 0.38, Color(0.6, 0.62, 0.6), 0.02)
	b.box(0.42, 0.95, 0.072, 0.26, 0.15, 0.006, g(Color(0.14, 0.4, 0.44)), 0.0)
	for k in 4:
		b.box(0.34 + k * 0.05, 0.97, 0.077, 0.03, 0.03 + 0.03 * ((k * 3) % 4), 0.003, g(Color(0.55, 1.0, 0.95)), 0.0)
	for k in 6:
		var row := k / 3
		b.box(0.62 + (k % 3) * 0.05, 0.95 + row * 0.06, 0.073, 0.034, 0.034, 0.01, [WHITE, WHITE, RED, WHITE, GREEN, WHITE][k], 0.0)
	S.clean(b, 0.7)
	for k in 11:
		var h := 0.17 + 0.03 * ((k * 5) % 3)
		_bottle(b, Vector3(-0.82 + k * 0.162, 1.222 + (k % 2) * 0.3, -0.4), h, [TEAL, WHITE, ORANGE, CREAM, Color(0.4, 0.22, 0.12)][(k * 3) % 5], 0.04)
	b.m(-1)


static func _workbench(b: MB) -> void:
	S.wood(b)
	b.box(0, 0.78, -0.02, 1.94, 0.07, 0.8, WOOD, 0.016)
	S.paint(b)
	_legs(b, 1.86, 0.74, 0.78, 0.08, STEEL_D, 0, -0.02)
	b.box(0, 0.2, -0.02, 1.8, 0.035, 0.66, STEEL_D)
	S.wood(b)
	b.box(0, 0.93, -0.44, 1.94, 0.97, 0.04, Color(0.5, 0.44, 0.34), 0.008)
	# the tool board: wrenches, saw, hammers, screwdrivers, pliers
	S.chrome(b)
	for k in 4:
		var x := -0.84 + k * 0.09
		var l := 0.2 + 0.06 * k
		b.box(x, 1.74 - l, -0.412, 0.022, l, 0.012, STEEL, 0.003)
		for e in 2:
			b.tube(Vector3(x, 1.74 - l * e, -0.418), Vector3(x, 1.74 - l * e, -0.402), 0.028, 0.028, STEEL, 8)
	b.hexa([Vector3(-0.36, 1.5, -0.412), Vector3(0.12, 1.54, -0.412), Vector3(0.12, 1.54, -0.406), Vector3(-0.36, 1.5, -0.406),
		Vector3(-0.36, 1.56, -0.412), Vector3(0.12, 1.68, -0.412), Vector3(0.12, 1.68, -0.406), Vector3(-0.36, 1.56, -0.406)], STEEL, 0.0)
	b.box(0.34, 1.7, -0.4, 0.13, 0.04, 0.04, STEEL_D, 0.006)
	b.box(0.52, 1.695, -0.4, 0.16, 0.05, 0.05, STEEL_D, 0.006)
	for k in 4:
		b.cyl(0.68 + k * 0.07, 1.42, -0.41, 0.006, 0.006, 0.16, STEEL, 5)
	b.rod(Vector3(-0.3, 1.16, -0.405), Vector3(-0.2, 1.36, -0.405), 0.02, STEEL)
	b.rod(Vector3(-0.2, 1.16, -0.405), Vector3(-0.3, 1.36, -0.405), 0.02, STEEL)
	S.wood(b)
	b.obox(Vector3(0.18, 1.62, -0.404), Vector3(0.13, 0.16, 0.03), Vector3(0, 0, 0.1), WOOD_L, 0.02)
	b.cyl(0.34, 1.44, -0.4, 0.015, 0.013, 0.28, WOOD_L, 7)
	b.cyl(0.52, 1.36, -0.4, 0.018, 0.015, 0.36, WOOD_L, 7)
	S.clean(b, 0.6)
	for k in 4:
		b.cyl(0.68 + k * 0.07, 1.56, -0.41, 0.018, 0.016, 0.12, [RED, YELLOW, RED, BLUE][k], 7)
	for s in [-1.0, 1.0]:
		b.rod(Vector3(-0.25 + s * 0.05, 1.04, -0.405), Vector3(-0.25 + s * 0.05, 1.16, -0.405), 0.026, RED)
	# on the bench: tool box, vice, a tyre
	S.paint(b, 0.55)
	b.box(-0.58, 0.85, 0.04, 0.52, 0.2, 0.28, RED, 0.012)
	b.tbox(-0.58, 1.05, 0.04, 0.52, 0.08, 0.28, 0.5, 0.12, RED.darkened(0.12), 0, 0, 0.012)
	S.chrome(b)
	b.pipe([Vector3(-0.76, 1.12, 0.04), Vector3(-0.74, 1.19, 0.04), Vector3(-0.42, 1.19, 0.04), Vector3(-0.4, 1.12, 0.04)], 0.011, STEEL, 6)
	S.paint(b, 0.5)
	var vice := Color(0.2, 0.3, 0.38)
	b.box(0.62, 0.85, 0.16, 0.2, 0.05, 0.24, vice, 0.012)
	b.box(0.62, 0.9, 0.1, 0.22, 0.12, 0.09, vice, 0.014)
	b.box(0.62, 0.9, 0.27, 0.22, 0.12, 0.07, vice, 0.014)
	S.chrome(b)
	b.tube(Vector3(0.62, 0.95, 0.2), Vector3(0.62, 0.95, 0.42), 0.014, 0.014, STEEL, 7)
	b.rod(Vector3(0.52, 0.95, 0.4), Vector3(0.72, 0.95, 0.4), 0.014, STEEL)
	S.rubber(b)
	b.lathe(Vector3(0.12, 0.85, -0.06), [Vector2(0.1, 0.0), Vector2(0.15, 0.01), Vector2(0.17, 0.05), Vector2(0.15, 0.09), Vector2(0.1, 0.1), Vector2(0.09, 0.05), Vector2(0.1, 0.0)], Color(0.14, 0.14, 0.15), 16)
	S.paint(b, 0.5)
	b.box(-0.3, 0.235, 0, 0.5, 0.3, 0.4, OLIVE, 0.014)
	b.lathe(Vector3(0.5, 0.235, 0), [Vector2(0.16, 0), Vector2(0.16, 0.16), Vector2(0.168, 0.17), Vector2(0.16, 0.18), Vector2(0.16, 0.34), Vector2(0.15, 0.35), Vector2(0, 0.35)], Color(0.56, 0.45, 0.2), 16)
	b.m(-1)
