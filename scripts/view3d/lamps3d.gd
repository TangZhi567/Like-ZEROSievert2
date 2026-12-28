class_name Lamps3D
extends Node3D
## The lamps LampPlan has put on the map: what each hangs on, the light it throws into the mist, how it burns (loose
## contacts, flames, beacons) and the glow round it. Also the bulbs that carry the lights the map makers placed in rooms.

const P := preload("res://scripts/view3d/props3d.gd")
const FAR := 30.0            # m from the middle of the picture: lamps beyond are asleep

## kind: where the light sits in the thing; lamp: "spot" looks along dir, "omni"; e energy, r reach (m), deg half angle of
## the cone, shadow, fill: a second, weak light all round (the lit shade, the ground under it), glow: size of the halo (m)
const KIND := {
	"post": {"at": Vector3(0.0, 3.92, 0.86), "lamp": "spot", "dir": Vector3(0, -1, 0.06), "e": 9.0, "r": 9.5, "deg": 60.0, "shadow": true, "fill": 0.8, "glow": 0.62},
	"solar": {"at": Vector3(0.0, 4.02, 0.78), "lamp": "spot", "dir": Vector3(0, -1, 0.15), "e": 9.0, "r": 9.5, "deg": 58.0, "shadow": true, "fill": 0.5, "glow": 0.6},
	"hook": {"at": Vector3(0.0, 1.22, 0.36), "lamp": "omni", "e": 2.3, "r": 6.5, "shadow": true, "glow": 0.42},
	"nail": {"at": Vector3(0.0, 0.0, 0.16), "lamp": "omni", "e": 2.1, "r": 6.5, "shadow": true, "glow": 0.42},
	"lantern": {"at": Vector3(0.0, 0.19, 0.0), "lamp": "omni", "e": 1.9, "r": 5.5, "shadow": true, "glow": 0.42, "up": 0.22},
	"candles": {"at": Vector3(0.0, 0.2, 0.0), "lamp": "omni", "e": 1.3, "r": 4.2, "shadow": true, "glow": 0.3, "up": 0.25},
	"shrine": {"at": Vector3(0.0, 0.2, 0.34), "lamp": "omni", "e": 1.5, "r": 4.6, "shadow": true, "glow": 0.4, "up": 0.2},
	"wall": {"at": Vector3(0.0, 0.0, 0.16), "lamp": "spot", "dir": Vector3(0, -1, 0.75), "e": 6.0, "r": 7.5, "deg": 62.0, "shadow": false, "fill": 0.7, "glow": 0.5},
	"bulb": {"at": Vector3(0.0, 0.0, 0.0), "lamp": "omni", "e": 2.0, "r": 7.5, "shadow": true, "glow": 0.4},
	"tripod": {"at": Vector3(0.0, 1.86, 0.1), "lamp": "spot", "dir": Vector3(0, -0.34, 1), "e": 9.0, "r": 15.0, "deg": 32.0, "shadow": true, "fill": 0.6, "glow": 0.8},
	"beacon": {"at": Vector3(0.0, 0.24, 0.0), "lamp": "omni", "e": 2.6, "r": 5.0, "shadow": false, "glow": 0.5},
	"signal": {"at": Vector3(0.0, 0.66, 0.1), "lamp": "omni", "e": 1.2, "r": 3.4, "shadow": false, "glow": 0.34},
	"traffic": {"at": Vector3(0.0, 3.06, 0.2), "lamp": "omni", "e": 4.5, "r": 8.5, "shadow": false, "glow": 0.75},
	"drum": {"at": Vector3(0.0, 1.05, 0.0), "lamp": "omni", "e": 4.2, "r": 9.0, "shadow": true, "glow": 0.0, "up": 0.15},
}

var view: View3D
var map: MapData
var list: Array = []         # one Dictionary per lamp: d (its plan), k (KIND), at (its light, world), light, fill, node, power
var near: Array = []
var due := 0
var t := 0.0
var glows: Array = []        # [position, colour, size, strength, flame]: Fx3D draws them
var mist_e := 3.0:           # how strongly the lamps light the mist
	set(v):
		mist_e = v
		for e in list:
			if e.light:
				e.light.light_volumetric_fog_energy = v * (1.0 if e.k.lamp == "spot" else 0.6)


func setup(v: View3D) -> void:
	view = v
	map = v.raid.map


func build() -> void:
	var many := {}           # [kind, variant] -> transforms
	for d in map.lamps:
		_one(d, many)
	# the lights in rooms of the map makers hang on bulbs
	for l in map.lights:
		if not map.snowy() and map.in_room(map.cell_of(l.pos)) and not l.has("h") and (l.color as Color).b > 0.4:
			many.get_or_add(["bulb", 0], []).append(Transform3D(Basis.IDENTITY, View3D.to3(l.pos, 2.15)))
	for key in many:
		var mi := Mats.many(self, mesh(key[0], key[1]), many[key])
		mi.material_override = view.scenery.low_mat if key[0] != "bulb" else view.scenery.in_mat


func _one(d: Dictionary, many: Dictionary) -> void:
	var k: Dictionary = KIND[d.kind]
	var p := View3D.to3(d.pos, d.h)
	var xf := Transform3D(Basis(Vector3.UP, d.yaw), p)
	var e := {"d": d, "k": k, "at": xf * (k.at as Vector3), "light": null, "fill": null, "node": null, "v": 0.0}
	if d.kind == "drum":
		many.get_or_add(["drum", 0], [])
		many.erase(["drum", 0])
		var mi := Mats.put(self, Models3D.mesh("firebarrel"), view.scenery.low_mat, p, d.yaw)
		mi.name = "drum%d" % list.size()
		view.scenery.fires.append([p + Vector3(0, 0.72, 0), 0.62])
	elif d.has("cell"):      # it sinks with its wall
		e.node = Mats.put(self, mesh(d.kind, 0), view.scenery.low_mat, p, d.yaw)
	else:
		if not d.has("v"):
			d["v"] = absi(hash(d.pos)) % 3 if d.kind in ["post", "hook", "solar"] else 0
		many.get_or_add([d.kind, int(d.v)], []).append(xf)
	if d.on != LampPlan.DEAD:
		var col: Color = d.col
		var l: Light3D
		if k.lamp == "spot":
			var s := SpotLight3D.new()
			s.spot_range = k.r
			s.spot_angle = k.deg
			s.spot_attenuation = 0.9
			s.spot_angle_attenuation = 0.8
			l = s
		else:
			var o := OmniLight3D.new()
			o.omni_range = k.r
			o.omni_attenuation = 1.2
			l = o
		l.light_color = col
		l.light_size = 0.05
		l.light_volumetric_fog_energy = mist_e * (1.0 if k.lamp == "spot" else 0.6)
		l.shadow_enabled = k.shadow
		l.shadow_bias = 0.06
		l.position = e.at + Vector3(0, k.get("up", 0.0), 0)
		l.visible = false
		add_child(l)
		if k.lamp == "spot":
			var dir := (xf.basis * (k.dir as Vector3)).normalized()
			l.look_at(l.global_position + dir, Vector3.UP if absf(dir.y) < 0.95 else xf.basis.z)
		e.light = l
		if k.has("fill"):
			var f := OmniLight3D.new()
			f.light_color = col
			f.omni_range = 4.5
			f.omni_attenuation = 1.4
			f.light_specular = 0.0
			f.light_volumetric_fog_energy = 0.0
			f.position = e.at + Vector3(0, -0.25, 0) + xf.basis.z * 0.12
			f.visible = false
			add_child(f)
			e.fill = f
	list.append(e)


## How brightly a lamp burns at time s (0..1): steady, loose contact, flame, beacon.
static func burn(on: int, s: float, seed_: float) -> float:
	match on:
		LampPlan.STEADY:
			return 1.0
		LampPlan.LOOSE:      # fine for a while, then it stutters, sometimes it stays off for a second
			var part := floorf(s * 0.42 + seed_)
			var h := _h(part + seed_ * 3.1)
			if h < 0.5:
				return 0.97 + 0.03 * sin(s * 50.0)
			if h < 0.86:
				var q := _h(floorf(s * 17.0) + seed_ * 7.7)
				return (0.12 if q < 0.36 else 1.0) * (0.75 + 0.25 * _h(floorf(s * 29.0) + seed_))
			return 0.04
		LampPlan.FLAME:
			return 0.84 + 0.1 * _noise(s * 2.3 + seed_) + 0.09 * _noise(s * 7.1 + seed_ * 2.0)
		LampPlan.BLINK:
			var f := fposmod(s * 0.8 + seed_, 1.0)
			return smoothstep(0.0, 0.06, f) * smoothstep(0.42, 0.22, f)
	return 0.0


static func _h(x: float) -> float:
	return fposmod(sin(x * 127.1) * 43758.5453, 1.0)


static func _noise(x: float) -> float:
	var i := floorf(x)
	var f := x - i
	return lerpf(_h(i), _h(i + 1.0), f * f * (3.0 - 2.0 * f)) * 2.0 - 1.0


func update(dt: float) -> void:
	t += dt
	glows.clear()
	var f := Engine.get_process_frames()
	if f >= due:
		due = f + 20
		near.clear()
		for e in list:
			var p: Vector3 = e.at
			var off := Vector2(p.x - view.mid.x, p.z - view.mid.z).length()
			if off < FAR * view.step_back:
				near.append(e)
			elif e.light and e.light.visible:
				e.light.visible = false
				if e.fill:
					e.fill.visible = false
	var day: float = view.day.look.get("lamps", 1.0)
	for e in near:
		var d: Dictionary = e.d
		if e.node:
			e.node.visible = view.cut_height(map.cell_center(d.cell)) > 2.0
		if e.light == null:
			continue
		var v := burn(d.on, t, d.seed)
		if d.get("power", false):
			v *= view.power
		var on := v > 0.015
		e.light.visible = on
		if e.fill:
			e.fill.visible = on and Game.quality > 0
		if not on:
			continue
		var k: Dictionary = e.k
		e.light.light_energy = float(k.e) * v * day * float(d.get("e", 1.0))
		if e.fill:
			e.fill.light_energy = float(k.fill) * v * day
		if k.glow > 0.0:
			glows.append([e.at, d.col, k.glow, v, d.on == LampPlan.FLAME, d.seed])
	for lp in view.lamps_near:                       # the street lamps of the town
		if lp[1] is SpotLight3D and lp[1].visible:
			glows.append([lp[1].position, lp[1].light_color, 0.7, clampf(lp[1].light_energy / 9.0, 0.0, 1.2), false, 0.0])


# ------------------------------------------------------------------ the things
static var _c := {}


static func mesh(kind: String, v := 0) -> ArrayMesh:
	var key := "%s %d" % [kind, v]
	if not _c.has(key):
		_c[key] = ModelLib.find("lamps", key)
	if _c[key] == null:
		var b := MB.new()
		var g := RandomNumberGenerator.new()
		g.seed = hash(key)
		match kind:
			"post": _post(b, v)
			"solar": _solar(b, v)
			"hook": _hook(b, v)
			"nail": _nail(b)
			"lantern": storm(b, Vector3.ZERO)
			"candles": _candles(b, g, 6, 0.16)
			"shrine": _shrine(b, g)
			"wall": _wall(b)
			"bulb": _bulb(b)
			"tripod": _tripod(b)
			"beacon": _beacon(b)
			"signal": _signal(b)
			"traffic": _traffic(b)
		_c[key] = b.commit()
	return _c[key]


const ENAMEL := Color(0.2, 0.31, 0.26)
const CREAM := Color(0.72, 0.7, 0.6)
const GLASS := Color(0.75, 0.72, 0.6)


## Enamelled iron shade with the bulb under it, p: the bulb.
static func shade(b: MB, p: Vector3, r := 0.24, col := ENAMEL) -> void:
	b.m(MB.PAINT, 0.62)
	b.lathe(p, [Vector2(r, 0.0), Vector2(r * 0.86, r * 0.24), Vector2(r * 0.46, r * 0.5), Vector2(r * 0.22, r * 0.64), Vector2(r * 0.2, r * 1.0), Vector2(r * 0.08, r * 1.08)], col, 16)
	b.m(MB.CARD, 0.7)
	b.lathe(p, [Vector2(r * 0.2, r * 0.6), Vector2(r * 0.44, r * 0.46), Vector2(r * 0.84, r * 0.2), Vector2(r * 0.97, 0.004)], CREAM, 16)
	b.m(MB.CARD, 0.9)
	b.ball(p.x, p.y + r * 0.1, p.z, r * 0.2, GLASS, 1.2)


## Storm lantern: tank, glass in its wires, chimney, bail.
static func storm(b: MB, p: Vector3, col := Color(0.36, 0.16, 0.12)) -> void:
	b.m(MB.PAINT, 0.6)
	b.lathe(p, [Vector2(0.085, 0.0), Vector2(0.092, 0.02), Vector2(0.09, 0.055), Vector2(0.06, 0.075), Vector2(0.05, 0.1)], col, 14)
	b.lathe(p + Vector3(0, 0.245, 0), [Vector2(0.055, 0.0), Vector2(0.062, 0.015), Vector2(0.045, 0.05), Vector2(0.05, 0.07), Vector2(0.02, 0.09)], col, 14)
	for s in [-1.0, 1.0]:
		b.pipe([p + Vector3(s * 0.085, 0.04, 0), p + Vector3(s * 0.1, 0.1, 0), p + Vector3(s * 0.1, 0.24, 0), p + Vector3(s * 0.05, 0.28, 0)], 0.008, col, 5)
	b.pipe([p + Vector3(-0.098, 0.2, 0), p + Vector3(-0.07, 0.36, 0), p + Vector3(0.0, 0.41, 0), p + Vector3(0.07, 0.36, 0), p + Vector3(0.098, 0.2, 0)], 0.004, P.STEEL_D, 4)
	b.m(MB.CARD, 0.92)
	b.lathe(p + Vector3(0, 0.1, 0), [Vector2(0.04, 0.0), Vector2(0.062, 0.05), Vector2(0.055, 0.1), Vector2(0.04, 0.145)], Color(0.95, 0.62, 0.3, 0.72), 12)
	b.m(MB.PAINT, 0.6)
	for s in [0.4, 2.0, 3.5, 5.1]:
		b.pipe([p + Vector3(cos(s) * 0.05, 0.1, sin(s) * 0.05), p + Vector3(cos(s) * 0.07, 0.17, sin(s) * 0.07), p + Vector3(cos(s) * 0.05, 0.245, sin(s) * 0.05)], 0.004, P.STEEL_D, 4)


## Road lamp of the old days: a bent trunk lashed to a concrete stub, an iron arm, an enamel shade.
static func _post(b: MB, v: int) -> void:
	var lean: float = [0.02, 0.11, -0.07][v]
	b.m(MB.CONCRETE, 0.4)
	b.tbox(0.17, -0.1, -0.02, 0.17, 1.35, 0.2, 0.13, 0.15, Color(0.46, 0.45, 0.42), 0, 0, 0.025)
	b.m(MB.WOOD)
	b.tube(Vector3(0, -0.06, 0), Vector3(lean * 0.4, 2.2, 0.02), 0.1, 0.084, P.WOOD_D, 10)
	b.tube(Vector3(lean * 0.4, 2.16, 0.02), Vector3(lean, 4.55, 0.0), 0.084, 0.06, P.WOOD_D.lightened(0.04), 10, P.WOOD)
	b.m(MB.RUST)
	for y in [0.34, 0.92]:
		b.box(0.08 + lean * 0.06, y, -0.01, 0.4, 0.035, 0.27, Color(0.42, 0.3, 0.22), 0.004)
	# cross-arm with two insulators, one of them broken off
	b.m(MB.WOOD)
	b.rbox(lean, 4.2, 0.0, 0.84, 0.075, 0.07, 0.1 if v == 1 else 0.0, P.WOOD_D)
	b.m(MB.CARD, 0.8)
	for s in ([-1.0, 1.0] if v != 1 else [-1.0]):
		b.lathe(Vector3(lean + s * 0.34, 4.28, 0), [Vector2(0.02, 0), Vector2(0.045, 0.025), Vector2(0.03, 0.05), Vector2(0.042, 0.085), Vector2(0.0, 0.12)], Color(0.7, 0.71, 0.68), 9)
	b.m(MB.PAINT, 0.5)
	b.pipe([Vector3(lean * 0.9, 3.98, 0.05), Vector3(lean * 0.6, 4.2, 0.24), Vector3(lean * 0.3, 4.27, 0.56), Vector3(0, 4.2, 0.83), Vector3(0, 4.14, 0.86)], 0.019, P.STEEL_D, 7)
	b.rod(Vector3(lean * 0.85, 3.66, 0.06), Vector3(lean * 0.4, 4.22, 0.46), 0.017, P.STEEL_D)
	shade(b, Vector3(0, 3.9, 0.86))
	# the cable, stapled to the trunk, hanging out below
	b.m(MB.RUBBER, 0.5)
	b.pipe([Vector3(0, 4.1, 0.84), Vector3(lean * 0.4, 4.13, 0.5), Vector3(lean * 0.8, 3.86, 0.12), Vector3(lean * 0.7, 3.0, 0.085), Vector3(lean * 0.4, 1.9, 0.1), Vector3(0.05, 1.2, 0.12), Vector3(0.12, 0.95, 0.2), Vector3(0.05, 0.78, 0.16)], 0.011, P.BLACK, 5)
	b.m(MB.PAINT)
	b.box(0.02 + lean * 0.3, 1.52, 0.095, 0.13, 0.17, 0.012, Color(0.7, 0.66, 0.52), 0.0)
	b.box(0.02 + lean * 0.3, 1.6, 0.102, 0.09, 0.02, 0.006, P.BLACK, 0.0)
	b.box(0.02 + lean * 0.3, 1.555, 0.102, 0.07, 0.02, 0.006, P.BLACK, 0.0)
	b.m(-1)


## Newer: thin steel, a panel for the sun, a cold lamp.
static func _solar(b: MB, v: int) -> void:
	var lean: float = [0.0, 0.09, -0.12][v]
	b.m(MB.CONCRETE, 0.4)
	b.tbox(0, -0.04, 0, 0.36, 0.16, 0.36, 0.3, 0.3, Color(0.44, 0.43, 0.41), 0, 0, 0.02)
	b.m(MB.PAINT, 0.55)
	b.box(0, 0.11, 0, 0.22, 0.02, 0.22, P.STEEL_D)
	for q in [[-0.08, -0.08], [0.08, -0.08], [-0.08, 0.08], [0.08, 0.08]]:
		b.cyl(q[0], 0.13, q[1], 0.014, 0.012, 0.03, P.STEEL_D, 6)
	b.tube(Vector3(0, 0.12, 0), Vector3(lean, 4.35, 0), 0.052, 0.038, P.STEEL, 9)
	b.pipe([Vector3(lean, 3.9, 0.03), Vector3(lean * 0.6, 4.08, 0.3), Vector3(0, 4.1, 0.56)], 0.022, P.STEEL, 7)
	b.tbox(0, 4.04, 0.78, 0.17, 0.07, 0.44, 0.12, 0.36, P.STEEL_D, 0, 0, 0.015)
	b.m(MB.CARD, 0.9)
	b.box(0, 4.03, 0.79, 0.12, 0.012, 0.34, Color(0.8, 0.84, 0.86), 0.0)
	# the panel, askew on one of them
	b.at(lean, 4.46, -0.04, 0.0, 0.62, 0.16 if v == 2 else 0.0)
	b.m(MB.PAINT, 0.6)
	b.box(0, -0.02, 0, 0.98, 0.035, 0.66, P.STEEL, 0.006)
	b.m(MB.CARD, 0.88)
	for x in 4:
		for z in 3:
			b.box(-0.345 + x * 0.23, 0.016, -0.2 + z * 0.2, 0.215, 0.006, 0.185, Color(0.07, 0.1, 0.19) if (x * 3 + z + v) % 7 else Color(0.16, 0.17, 0.2), 0.0)
	b.home()
	b.m(MB.PAINT, 0.5)
	b.box(lean * 0.3 + 0.0, 1.15, 0.1, 0.24, 0.34, 0.14, Color(0.42, 0.45, 0.42), 0.015)
	b.box(lean * 0.3 + 0.0, 1.31, 0.172, 0.1, 0.07, 0.006, Color(0.72, 0.56, 0.18), 0.0)
	b.m(MB.RUBBER)
	b.pipe([Vector3(lean * 0.3 + 0.06, 1.5, 0.08), Vector3(lean * 0.5, 2.2, 0.06), Vector3(lean * 0.9, 3.8, 0.05)], 0.009, P.BLACK, 5)
	b.m(-1)


## A crooked stick in the ground with a lantern on it.
static func _hook(b: MB, v: int) -> void:
	var s: float = [1.0, -1.0, 1.0][v]
	var h: float = [1.0, 1.06, 0.95][v]
	b.m(MB.BARK)
	b.pipe([Vector3(0.03 * s, -0.05, -0.03), Vector3(-0.02 * s, 0.5, 0.0), Vector3(0.04 * s, 1.05, -0.03), Vector3(0.0, 1.52 * h, 0.02), Vector3(-0.03 * s, 1.72 * h, 0.14), Vector3(0.0, 1.76 * h, 0.3), Vector3(0.0, 1.7 * h, 0.4)], 0.026, Flora3D.BARK_C, 7)
	b.rod(Vector3(0.0, 1.46 * h, 0.0), Vector3(0.13 * s, 1.66 * h, -0.07), 0.02, Flora3D.BARK_C)
	b.m(MB.CONCRETE, 0.4)
	for k in 5:
		var a := TAU * k / 5.0 + v
		b.ellipsoid(Vector3(cos(a) * 0.13, 0.035, sin(a) * 0.12), Vector3(0.085, 0.06, 0.07), Color(0.34, 0.33, 0.31))
	b.m(MB.PAINT)
	b.rod(Vector3(0, 1.72 * h, 0.36), Vector3(0, 1.43, 0.36), 0.007, P.STEEL_D)
	storm(b, Vector3(0, 1.03, 0.36), [Color(0.36, 0.16, 0.12), Color(0.2, 0.29, 0.24), Color(0.2, 0.26, 0.36)][v])
	b.m(-1)


## A lantern on a nail in a trunk. The origin is the bark behind it.
static func _nail(b: MB) -> void:
	b.m(MB.RUST)
	b.rod(Vector3(0, 0.22, -0.08), Vector3(0, 0.25, 0.17), 0.014, Color(0.4, 0.3, 0.24))
	storm(b, Vector3(0, -0.17, 0.16), Color(0.2, 0.29, 0.24))
	b.m(-1)


static func _candles(b: MB, g: RandomNumberGenerator, n: int, r: float, at := Vector3.ZERO) -> void:
	b.m(MB.PAINT, 0.4)
	b.lathe(at, [Vector2(r * 1.15, 0.0), Vector2(r * 1.25, 0.012), Vector2(r * 1.15, 0.016), Vector2(0.0, 0.008)], P.STEEL_D, 16)
	b.m(MB.CARD, 0.6)
	for k in n:
		var a := TAU * k / n + g.randf() * 0.7
		var rr := r * (0.0 if k == 0 else g.randf_range(0.45, 0.95))
		var h := g.randf_range(0.05, 0.17)
		var p := at + Vector3(cos(a) * rr, 0.01, sin(a) * rr)
		b.lathe(p, [Vector2(0.034, 0.0), Vector2(0.026, 0.012), Vector2(0.021, 0.03), Vector2(0.02, h), Vector2(0.012, h + 0.004)], Color(0.82, 0.77, 0.63), 9)
		b.ellipsoid(p + Vector3(0, h + 0.022, 0), Vector3(0.007, 0.022, 0.007), Color(1.0, 0.72, 0.34, 0.72))
	b.m(-1)


## A wooden cross with a helmet on it, grave lights, what people have left there.
static func _shrine(b: MB, g: RandomNumberGenerator) -> void:
	b.m(MB.GRAVEL)
	b.ellipsoid(Vector3(0, -0.02, 0.1), Vector3(0.42, 0.13, 0.62), Color(0.4, 0.36, 0.31))
	b.m(MB.WOOD)
	b.obox(Vector3(0.0, 0.56, -0.28), Vector3(0.1, 1.3, 0.055), Vector3(-0.06, 0, 0.05), Color(0.42, 0.37, 0.31))
	b.obox(Vector3(-0.02, 0.86, -0.28), Vector3(0.62, 0.09, 0.05), Vector3(-0.06, 0, -0.04), Color(0.45, 0.4, 0.33))
	b.obox(Vector3(-0.01, 0.6, -0.245), Vector3(0.3, 0.13, 0.02), Vector3(-0.06, 0, 0.06), Color(0.5, 0.44, 0.35))
	b.m(MB.PAINT, 0.45)
	b.ellipsoid(Vector3(-0.04, 1.2, -0.3), Vector3(0.15, 0.13, 0.17), Color(0.3, 0.34, 0.25), 0.42, 1.0, Basis.from_euler(Vector3(0.25, 0.3, 0.18)))
	b.m(MB.FABRIC, 0.35, 0.0)
	b.quad(Vector3(0.2, 0.9, -0.25), Vector3(0.27, 0.88, -0.24), Vector3(0.31, 0.5, -0.2), Vector3(0.21, 0.47, -0.22), Color(0.5, 0.16, 0.13))
	# lights in red glasses
	b.m(MB.CARD, 0.9)
	for q in [[-0.17, 0.3, 0.13], [0.02, 0.42, 0.17], [0.2, 0.27, 0.11]]:
		b.lathe(Vector3(q[0], 0.06, q[1]), [Vector2(0.036, 0.0), Vector2(0.045, 0.02), Vector2(0.045, q[2]), Vector2(0.03, q[2] + 0.02)], Color(0.85, 0.2, 0.1, 0.72), 10)
		b.m(MB.PAINT, 0.6)
		b.cyl(q[0], 0.06 + q[2] + 0.02, q[1], 0.04, 0.018, 0.035, Color(0.6, 0.48, 0.2), 9)
		b.m(MB.CARD, 0.9)
	# flowers, a mug
	b.m(MB.FABRIC, 0.4, 0.0)
	for k in 7:
		var p := Vector3(g.randf_range(-0.12, 0.16), 0.1, g.randf_range(0.02, 0.2))
		b.rod(p, p + Vector3(g.randf_range(-0.05, 0.05), g.randf_range(0.05, 0.1), 0.04), 0.008, Color(0.2, 0.28, 0.16))
		b.ellipsoid(p + Vector3(0, 0.1, 0.03), Vector3(0.03, 0.018, 0.03), [Color(0.62, 0.18, 0.2), Color(0.7, 0.66, 0.55), Color(0.62, 0.5, 0.2)][k % 3])
	b.m(MB.PAINT, 0.6)
	b.cyl(-0.28, 0.02, 0.12, 0.04, 0.042, 0.085, Color(0.66, 0.67, 0.63), 10, P.BLACK)
	b.m(-1)


## Ship's lamp in its cage over a door; the origin is the wall.
static func _wall(b: MB) -> void:
	b.m(MB.PAINT, 0.55)
	var out := Basis(Vector3.RIGHT, PI * 0.5)        # y to +z
	b.lathe(Vector3.ZERO, [Vector2(0.11, 0.0), Vector2(0.11, 0.035), Vector2(0.085, 0.05), Vector2(0.0, 0.05)], Color(0.3, 0.33, 0.31), 14, out)
	b.m(MB.CARD, 0.9)
	b.ellipsoid(Vector3(0, 0, 0.06), Vector3(0.066, 0.066, 0.1), GLASS)
	b.m(MB.PAINT, 0.5)
	for k in 4:
		var a := PI * k / 4.0
		var s := Vector3(cos(a), sin(a), 0)
		b.pipe([s * 0.086 + Vector3(0, 0, 0.045), s * 0.084 + Vector3(0, 0, 0.11), Vector3(0, 0, 0.175), -s * 0.084 + Vector3(0, 0, 0.11), -s * 0.086 + Vector3(0, 0, 0.045)], 0.006, P.STEEL_D, 4)
	# a bent tin hood, the pipe with the cable
	b.obox(Vector3(0.01, 0.135, 0.07), Vector3(0.24, 0.01, 0.15), Vector3(0.3, 0, 0.06), Color(0.62, 0.6, 0.56), 0.0)
	b.tube(Vector3(0, 0.1, 0.02), Vector3(0.01, 0.46, 0.02), 0.013, 0.013, P.STEEL_D, 6)
	b.m(-1)


static func _bulb(b: MB) -> void:
	b.m(MB.RUBBER)
	b.rod(Vector3(0, 0.16, 0), Vector3(0.02, 0.42, 0.01), 0.011, P.BLACK)
	shade(b, Vector3(0, 0.02, 0), 0.17, Color(0.3, 0.36, 0.33))
	b.m(-1)


## Work light on a stand, with the battery it runs on.
static func _tripod(b: MB) -> void:
	b.m(MB.PAINT, 0.55)
	var y := Color(0.66, 0.48, 0.14)
	for k in 3:
		var a := TAU * k / 3.0 + 0.5
		b.tube(Vector3(0, 1.06, 0), Vector3(cos(a) * 0.46, 0.015, sin(a) * 0.46), 0.017, 0.017, y, 7)
		b.rod(Vector3(0, 0.42, 0), Vector3(cos(a) * 0.29, 0.4, sin(a) * 0.29), 0.013, P.STEEL_D)
	b.tube(Vector3(0, 0.4, 0), Vector3(0, 1.7, 0), 0.025, 0.02, P.STEEL_D, 8)
	b.cyl(0, 1.04, 0, 0.04, 0.04, 0.09, P.BLACK, 8)
	b.at(0, 1.86, 0.02, 0.0, 0.32)
	b.rod(Vector3(-0.23, -0.16, 0), Vector3(0.23, -0.16, 0), 0.022, y)
	for s in [-1.0, 1.0]:
		b.rod(Vector3(s * 0.23, -0.16, 0), Vector3(s * 0.23, 0.02, 0), 0.02, y)
	b.tbox(0, -0.13, -0.02, 0.4, 0.28, 0.1, 0.4, 0.1, y, 0, 0, 0.02)
	for k in 6:
		b.box(-0.15 + k * 0.06, -0.12, -0.09, 0.014, 0.26, 0.06, Color(0.34, 0.34, 0.35), 0.0)
	b.m(MB.CARD, 0.92)
	b.box(0, -0.1, 0.035, 0.33, 0.21, 0.012, Color(0.82, 0.82, 0.76), 0.0)
	b.m(MB.PAINT)
	for k in 5:
		b.rod(Vector3(-0.16 + k * 0.08, -0.11, 0.07), Vector3(-0.16 + k * 0.08, 0.12, 0.07), 0.006, P.STEEL_D)
	b.home()
	b.m(MB.CARD, 0.6)
	b.rbox(0.42, 0, -0.16, 0.3, 0.19, 0.17, 0.4, Color(0.12, 0.12, 0.13))
	b.rbox(0.42, 0.19, -0.16, 0.28, 0.02, 0.15, 0.4, Color(0.55, 0.16, 0.12), 0.0)
	b.m(MB.RUBBER, 0.5)
	b.pipe([Vector3(0, 1.74, -0.06), Vector3(0.04, 1.2, -0.07), Vector3(0.02, 0.4, -0.08), Vector3(0.12, 0.03, -0.2), Vector3(0.3, 0.03, -0.3), Vector3(0.4, 0.14, -0.26), Vector3(0.38, 0.22, -0.18)], 0.01, P.BLACK, 5)
	b.m(-1)


## Flashing lamp for road works: battery box, amber dome.
static func _beacon(b: MB) -> void:
	b.m(MB.CARD, 0.55)
	b.tbox(0, 0, 0, 0.2, 0.15, 0.11, 0.18, 0.1, Color(0.66, 0.47, 0.12), 0, 0, 0.015)
	b.m(MB.PAINT, 0.6)
	b.pipe([Vector3(-0.08, 0.14, 0), Vector3(-0.08, 0.19, 0.0), Vector3(-0.055, 0.2, 0)], 0.008, P.BLACK, 5)
	b.m(MB.CARD, 0.93)
	b.lathe(Vector3(0, 0.15, 0), [Vector2(0.07, 0.0), Vector2(0.078, 0.02), Vector2(0.074, 0.09), Vector2(0.05, 0.13), Vector2(0.0, 0.14)], Color(0.8, 0.36, 0.06), 14)
	b.m(MB.PAINT, 0.6)
	b.lathe(Vector3(0, 0.145, 0), [Vector2(0.085, 0.0), Vector2(0.085, 0.015), Vector2(0.07, 0.02)], P.BLACK, 14)
	b.m(-1)


## Traffic light on its post, one visor gone, the box knocked askew; the lamp in the middle is the amber one.
static func _traffic(b: MB) -> void:
	b.m(MB.CONCRETE, 0.4)
	b.tbox(0, -0.04, 0, 0.36, 0.1, 0.36, 0.32, 0.32, Color(0.44, 0.43, 0.41), 0, 0, 0.02)
	b.m(MB.PAINT, 0.5)
	b.cyl(0, 0.04, 0, 0.075, 0.07, 0.5, Color(0.28, 0.3, 0.3), 12)
	b.tube(Vector3(0, 0.5, 0), Vector3(0.03, 3.62, 0), 0.048, 0.044, Color(0.42, 0.43, 0.42), 11)
	for k in 5:                          # bands of paint, worn
		b.cyl(0.005 * k, 0.72 + k * 0.17, 0, 0.051, 0.051, 0.085, Color(0.66, 0.62, 0.52) if k % 2 == 0 else Color(0.16, 0.16, 0.16), 11)
	b.at(0.02, 2.66, 0.12, 0.0, 0.0, 0.07)
	b.box(0, 0, 0, 0.3, 0.86, 0.18, Color(0.15, 0.17, 0.15), 0.03)
	b.box(0, -0.02, -0.11, 0.06, 0.04, 0.12, P.STEEL_D)
	b.box(0, 0.8, -0.11, 0.06, 0.04, 0.12, P.STEEL_D)
	var out := Basis(Vector3.RIGHT, PI * 0.5)
	for k in 3:
		var y := 0.15 + k * 0.275
		b.m(MB.CARD, 0.93)
		b.lathe(Vector3(0, y, 0.088), [Vector2(0.1, 0.0), Vector2(0.07, 0.02), Vector2(0.0, 0.028)], [Color(0.1, 0.26, 0.2), Color(0.86, 0.46, 0.08), Color(0.34, 0.08, 0.07)][k], 14, out)
		b.m(MB.PAINT, 0.45)
		if k != 0:                       # the visor over the lens
			for s in 5:
				var a := PI * (0.08 + 0.21 * s)
				b.obox(Vector3(cos(a) * 0.112, y + sin(a) * 0.112, 0.15), Vector3(0.08, 0.008, 0.15), Vector3(0, 0, a - PI * 0.5), Color(0.13, 0.14, 0.13), 0.0)
	b.home()
	b.m(MB.RUBBER)
	b.pipe([Vector3(0.02, 2.7, 0.04), Vector3(0.09, 2.5, 0.06), Vector3(0.06, 2.2, 0.06), Vector3(0.05, 2.1, 0.03)], 0.011, P.BLACK, 5)
	b.m(MB.PAINT, 0.5)                   # what was the light for people on foot
	b.box(0.02, 2.06, 0.1, 0.19, 0.36, 0.12, Color(0.15, 0.17, 0.15), 0.02)
	b.m(MB.CARD, 0.6)
	b.box(0.02, 2.1, 0.162, 0.13, 0.12, 0.008, Color(0.08, 0.16, 0.12), 0.0)
	b.box(0.02, 2.25, 0.162, 0.13, 0.12, 0.008, Color(0.2, 0.06, 0.05), 0.0)
	b.m(-1)


## Dwarf signal at the end of a track.
static func _signal(b: MB) -> void:
	b.m(MB.CONCRETE, 0.4)
	b.tbox(0, -0.04, 0, 0.3, 0.14, 0.3, 0.24, 0.24, Color(0.45, 0.44, 0.42))
	b.m(MB.PAINT, 0.5)
	b.cyl(0, 0.1, 0, 0.04, 0.035, 0.34, P.STEEL_D, 9)
	b.box(0, 0.42, 0, 0.26, 0.46, 0.16, Color(0.13, 0.13, 0.14), 0.02)
	for q in [0.0, 0.2]:
		var out := Basis(Vector3.RIGHT, PI * 0.5)
		b.lathe(Vector3(0, 0.55 + q, 0.08), [Vector2(0.075, 0.0), Vector2(0.075, 0.07), Vector2(0.066, 0.07), Vector2(0.066, 0.0)], Color(0.13, 0.13, 0.14), 12, out)
		b.m(MB.CARD, 0.93)
		b.lathe(Vector3(0, 0.55 + q, 0.08), [Vector2(0.066, 0.005), Vector2(0.04, 0.02), Vector2(0.0, 0.025)], Color(0.4, 0.2, 0.18) if q < 0.1 else Color(0.3, 0.34, 0.4), 12, out)
		b.m(MB.PAINT, 0.5)
	b.m(-1)
