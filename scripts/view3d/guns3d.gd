class_name Guns3D
extends RefCounted
## The weapons as models, with everything the gunsmith can bolt onto them.
## Frame of a gun: +Z muzzle, +Y up, +X its left side; the origin sits in the right hand's fist on the grip. Metres,
## drawn a tenth larger than life so they read from thirty metres up.

const SCALE := 1.12
const ST := Color(0.2, 0.205, 0.215)        # blued steel
const STL := Color(0.36, 0.37, 0.38)        # worn bare
const BLK := Color(0.125, 0.125, 0.13)      # polymer
const PLUM := Color(0.21, 0.14, 0.13)
const WD := Color(0.5, 0.29, 0.16)
const WD_D := Color(0.38, 0.24, 0.15)
const GLASS := Color(0.16, 0.3, 0.42)

static var _c := {}


class Gun:
	var main := MB.new()
	var mag := MB.new()
	var slide := MB.new()               # pump, bolt or slide of a pistol: runs back along z
	var muz := Vector3(0, 0.085, 0.6)
	var fore := Vector3(0, 0.05, 0.3)   # left hand
	var mag_at := Vector3(0, -0.03, 0.15)
	var sight := Vector3(0, 0.122, 0.06)
	var rail := Vector3(0, 0.05, 0.3)   # underside of the handguard
	var butt := -0.31
	var style := "long"                 # long, pistol, sawn
	var travel := 0.08
	var mesh: ArrayMesh
	var mag_mesh: ArrayMesh
	var slide_mesh: ArrayMesh

	func _init() -> void:
		for b: MB in [main, mag, slide]:
			b.bevel = 0.0055


static func prepare_equipment() -> void:
	# Include loadouts brought by later waves, not just initial spawns.
	for id in Items.db:
		if Items.is_firearm(id):
			make(id)
		elif Items.db[id].get("melee", false):
			item(id)
	for id in ["med", "syringe", "food", "drink", "torch"]:
		item(id)


static func make(id: String, mods := {}) -> Gun:
	var key := id + str(mods)
	if _c.has(key):
		return _c[key]
	var g := Gun.new()
	var tac: bool = mods.get("stock", "") == "stock_tac"
	var big: bool = str(mods.get("mag", "")) != ""
	match id:
		"pm9":
			_pm9(g, big)
		"rv44":
			_rv44(g)
		"vsk":
			_vsk(g, tac, big)
		"bk41":
			_bk41(g, big)
		"toz12":
			_pump(g, big)
		"db12":
			_sawn(g)
		"mr3":
			_bolt(g, big)
		"dr10":
			_dr10(g, big)
		"vk9":
			_vk9(g, big)
		"kr5":
			_ak(g, {"black": true, "barrel": 0.42, "mag": "long" if big else "", "tac": tac, "brake": true})
		"rl75":
			_ak(g, {"barrel": 0.74, "mag": "drum", "club": true, "bipod": true})
		_:
			_ak(g, {"barrel": 0.53, "mag": "long" if big else "", "tac": tac})
	_fit(g, id, mods)
	for q in [["main", "mesh"], ["mag", "mag_mesh"], ["slide", "slide_mesh"]]:
		var b: MB = g.get(q[0])
		if not b.v.is_empty():
			for i in b.v.size():
				b.v[i] *= SCALE
			g.set(q[1], b.commit())
	for f in ["muz", "fore", "mag_at", "sight", "rail"]:
		g.set(f, (g.get(f) as Vector3) * SCALE)
	g.butt *= SCALE
	g.travel *= SCALE
	_c[key] = g
	return g


static func _steel(b: MB, gloss := 0.66) -> MB:
	return b.m(MB.PAINT, gloss, 0.3)


static func _grip(b: MB, col: Color, lay: int, pitch := 0.34, ln := 0.112) -> void:
	b.m(lay, 0.5)
	b.obox(Vector3(0, -0.008, -0.006), Vector3(0.034, ln, 0.048), Vector3(pitch, 0, 0), col, 0.008)


static func _guard(b: MB, z0: float, z1: float, y: float) -> void:
	_steel(b)
	b.pipe([Vector3(0, y, z0), Vector3(0, y - 0.034, z0 + 0.01), Vector3(0, y - 0.036, z1 - 0.012), Vector3(0, y, z1)], 0.0045, ST, 5)
	b.rod(Vector3(0, y, lerpf(z0, z1, 0.45)), Vector3(0, y - 0.024, lerpf(z0, z1, 0.6)), 0.008, STL)


## Curved magazine: n pieces going down from p, each turned further forward.
static func _curved(b: MB, p: Vector3, n: int, col: Color, bend := 0.11, a0 := 0.12, w := 0.026, d := 0.056) -> void:
	_steel(b, 0.6)
	var a := a0
	var q := p
	for i in n:
		var dir := Vector3(0, -cos(a), sin(a))
		b.obox(q + dir * 0.018, Vector3(w, 0.044, d), Vector3(-a, 0, 0), col if i % 2 == 0 else col.lightened(0.06), 0.005)
		q += dir * 0.034
		a += bend
	b.obox(q + Vector3(0, -cos(a), sin(a)) * 0.004, Vector3(w + 0.006, 0.012, d + 0.006), Vector3(-a, 0, 0), col.darkened(0.2), 0.004)


static func _drum(b: MB, c: Vector3, r: float, th: float, col: Color) -> void:
	_steel(b, 0.6)
	b.tube(c - Vector3(0, 0, th * 0.5), c + Vector3(0, 0, th * 0.5), r, r, col, 18)
	b.tube(c + Vector3(0, 0, th * 0.5), c + Vector3(0, 0, th * 0.5 + 0.008), r * 0.62, r * 0.55, col.lightened(0.1), 14)
	b.tube(c + Vector3(0, 0, th * 0.5), c + Vector3(0, 0, th * 0.5 + 0.02), r * 0.16, r * 0.14, STL, 8)
	b.box(c.x, c.y + r * 0.8, c.z, 0.028, 0.06, th * 0.8, col)


static func _scope(b: MB, o: Vector3, ln: float, r: float) -> void:
	_steel(b, 0.6)
	var a := o + Vector3(0, r + 0.014, 0)
	b.tube(a - Vector3(0, 0, ln * 0.5), a + Vector3(0, 0, ln * 0.5), r * 0.72, r * 0.72, BLK.lightened(0.05), 12)
	b.tube(a + Vector3(0, 0, ln * 0.26), a + Vector3(0, 0, ln * 0.52), r * 0.8, r * 1.2, BLK.lightened(0.05), 14, GLASS)
	b.tube(a - Vector3(0, 0, ln * 0.52), a - Vector3(0, 0, ln * 0.32), r * 1.05, r * 0.85, BLK.lightened(0.05), 14, GLASS)
	b.tube(a, a + Vector3(0, r * 1.5, 0), r * 0.45, r * 0.42, BLK.lightened(0.12), 8)
	b.tube(a, a + Vector3(-r * 1.5, 0, 0), r * 0.45, r * 0.42, BLK.lightened(0.12), 8)
	for z in [-0.2, 0.2]:
		b.box(o.x, o.y - 0.004, o.z + ln * z, 0.024, 0.022, 0.02, BLK)


# ------------------------------------------------------------------ the rifles of the KR family
static func _ak(g: Gun, o: Dictionary) -> void:
	var b := g.main
	var black: bool = o.get("black", false)
	var fw := BLK if black else WD
	var fl := MB.RUBBER if black else MB.WOOD
	var bl: float = 0.2 + float(o.get("barrel", 0.36)) * 0.68
	_steel(b)
	b.box(0, 0.042, 0.075, 0.038, 0.056, 0.275, ST)
	b.tbox(0, 0.098, 0.055, 0.036, 0.026, 0.215, 0.02, 0.2, ST.lightened(0.05))
	for k in 5:
		b.box(0, 0.121, -0.02 + k * 0.034, 0.024, 0.005, 0.008, ST)
	b.tube(Vector3(0, 0.083, 0.2), Vector3(0, 0.083, bl), 0.0105, 0.0105, ST)
	b.box(0, 0.098, 0.222, 0.028, 0.024, 0.05, ST)               # rear sight
	var gz := 0.2 + 0.24 if black else 0.2 + 0.26
	b.tube(Vector3(0, 0.113, 0.22), Vector3(0, 0.113, gz), 0.012, 0.012, ST)
	b.box(0, 0.074, gz + 0.012, 0.024, 0.05, 0.034, ST)
	b.box(0, 0.072, bl - 0.04, 0.022, 0.05, 0.026, ST)           # front sight
	b.box(0, 0.12, bl - 0.04, 0.007, 0.034, 0.009, ST)
	for s in [-1, 1]:
		b.box(s * 0.011, 0.12, bl - 0.04, 0.005, 0.03, 0.014, ST)
	if o.get("brake", false):
		b.tube(Vector3(0, 0.083, bl - 0.005), Vector3(0, 0.083, bl + 0.065), 0.015, 0.015, ST.lightened(0.05), 9)
		g.muz = Vector3(0, 0.083, bl + 0.07)
	else:
		b.tube(Vector3(0, 0.083, bl - 0.005), Vector3(0, 0.083, bl + 0.025), 0.014, 0.013, ST.lightened(0.05), 9)
		g.muz = Vector3(0, 0.083, bl + 0.03)
	b.rod(Vector3(0, 0.06, gz + 0.02), Vector3(0, 0.062, bl - 0.05), 0.006, STL)         # cleaning rod
	b.tube(Vector3(-0.017, 0.098, 0.115), Vector3(-0.056, 0.1, 0.115), 0.007, 0.008, STL, 7)
	b.box(-0.021, 0.06, 0.02, 0.006, 0.014, 0.13, STL)
	_guard(b, 0.022, 0.1, 0.042)
	b.m(fl, 0.6)
	b.tbox(0, 0.052, 0.31, 0.05, 0.044, 0.18, 0.046, 0.175, fw, 0.0, 0.0, 0.01)
	b.tbox(0, 0.1, 0.305, 0.038, 0.032, 0.155, 0.024, 0.145, fw, 0.0, 0.0, 0.008)
	if black:
		for k in 4:
			b.box(0, 0.07, 0.25 + k * 0.038, 0.054, 0.012, 0.014, Color(0.05, 0.05, 0.05))
	_grip(b, PLUM.darkened(0.2) if not black else BLK, MB.RUBBER)
	if o.get("tac", false):
		_tac_stock(g)
	elif black:
		b.m(MB.RUBBER)
		b.hexa([Vector3(-0.017, 0.048, -0.06), Vector3(0.017, 0.048, -0.06), Vector3(0.02, -0.04, -0.29), Vector3(-0.02, -0.04, -0.29),
			Vector3(-0.017, 0.096, -0.06), Vector3(0.017, 0.096, -0.06), Vector3(0.02, 0.085, -0.29), Vector3(-0.02, 0.085, -0.29)], BLK)
		b.box(0, -0.042, -0.298, 0.044, 0.13, 0.018, BLK.lightened(0.04))
	else:
		b.m(MB.WOOD, 0.62)
		var low := -0.06 if o.get("club", false) else -0.045
		b.hexa([Vector3(-0.017, 0.045, -0.06), Vector3(0.017, 0.045, -0.06), Vector3(0.021, low, -0.3), Vector3(-0.021, low, -0.3),
			Vector3(-0.017, 0.097, -0.06), Vector3(0.017, 0.097, -0.06), Vector3(0.021, 0.08, -0.3), Vector3(-0.021, 0.08, -0.3)], WD, 0.01)
		_steel(b)
		b.box(0, low, -0.306, 0.044, 0.08 - low, 0.014, ST)
	match o.get("mag", ""):
		"drum":
			_drum(g.mag, Vector3(0, -0.05, 0.155), 0.082, 0.075, ST.lightened(0.04))
			g.mag_at = Vector3(0, -0.06, 0.16)
		"long":
			_curved(g.mag, Vector3(0, 0.05, 0.15), 7, PLUM if black else ST, 0.095)
		_:
			_curved(g.mag, Vector3(0, 0.05, 0.15), 5, PLUM if black else ST)
	if o.get("bipod", false):
		_bipod(b, Vector3(0, 0.07, bl - 0.09))
	g.fore = Vector3(0, 0.045, 0.31)
	g.rail = Vector3(0, 0.052, 0.31)


static func _tac_stock(g: Gun) -> void:
	var b := g.main
	_steel(b, 0.6)
	b.tube(Vector3(0, 0.075, -0.06), Vector3(0, 0.075, -0.24), 0.016, 0.016, BLK.lightened(0.04), 10)
	b.m(MB.RUBBER)
	b.hexa([Vector3(-0.018, 0.03, -0.15), Vector3(0.018, 0.03, -0.15), Vector3(0.02, -0.05, -0.28), Vector3(-0.02, -0.05, -0.28),
		Vector3(-0.018, 0.1, -0.15), Vector3(0.018, 0.1, -0.15), Vector3(0.02, 0.1, -0.28), Vector3(-0.02, 0.1, -0.28)], BLK.lightened(0.03), 0.008)
	b.box(0, -0.054, -0.29, 0.046, 0.158, 0.02, Color(0.07, 0.07, 0.07))


static func _bipod(b: MB, p: Vector3) -> void:
	_steel(b)
	b.box(p.x, p.y - 0.012, p.z, 0.034, 0.024, 0.03, ST)
	for s in [-1, 1]:
		b.rod(p + Vector3(s * 0.014, -0.01, 0), p + Vector3(s * 0.03, -0.03, -0.2), 0.009, STL)


# ------------------------------------------------------------------ the others
static func _vsk(g: Gun, tac: bool, big: bool) -> void:
	var b := g.main
	_steel(b)
	b.box(0, 0.04, 0.07, 0.04, 0.06, 0.27, ST)
	b.tbox(0, 0.098, 0.06, 0.036, 0.018, 0.25, 0.022, 0.24, ST.lightened(0.05))
	for k in 7:
		b.box(0, 0.115, -0.03 + k * 0.032, 0.024, 0.007, 0.012, BLK)
	b.tube(Vector3(0, 0.08, 0.3), Vector3(0, 0.08, 0.4), 0.0115, 0.0115, ST)
	b.tube(Vector3(0, 0.08, 0.385), Vector3(0, 0.08, 0.415), 0.016, 0.015, ST.lightened(0.06), 9)
	b.box(0, 0.09, 0.335, 0.01, 0.045, 0.012, ST)
	b.tube(Vector3(0.018, 0.098, 0.12), Vector3(0.05, 0.1, 0.12), 0.007, 0.008, STL, 7)
	_guard(b, 0.022, 0.095, 0.04)
	b.m(MB.RUBBER)
	b.tbox(0, 0.04, 0.262, 0.05, 0.066, 0.13, 0.042, 0.125, BLK, 0.0, 0.0, 0.009)
	for k in 3:
		b.box(0, 0.066, 0.222 + k * 0.036, 0.054, 0.012, 0.018, Color(0.05, 0.05, 0.05))
	_grip(b, BLK, MB.RUBBER)
	if tac:
		_tac_stock(g)
	else:
		_steel(b)
		for y in [0.05, 0.088]:
			b.rod(Vector3(0, y, -0.06), Vector3(0, y - 0.004 if y > 0.06 else 0.0, -0.26), 0.011, ST)
		b.rod(Vector3(0, -0.02, -0.265), Vector3(0, 0.1, -0.265), 0.016, ST)
		g.butt = -0.27
	if big:
		_drum(g.mag, Vector3(0, -0.05, 0.135), 0.07, 0.05, BLK.lightened(0.04))
	else:
		_steel(g.mag)
		g.mag.obox(Vector3(0, -0.035, 0.145), Vector3(0.026, 0.19, 0.04), Vector3(-0.12, 0, 0), ST)
		g.mag.obox(Vector3(0, -0.13, 0.157), Vector3(0.032, 0.014, 0.048), Vector3(-0.12, 0, 0), BLK)
	g.muz = Vector3(0, 0.08, 0.42)
	g.fore = Vector3(0, 0.035, 0.262)
	g.rail = Vector3(0, 0.04, 0.262)
	g.mag_at = Vector3(0, -0.05, 0.145)


static func _bk41(g: Gun, big: bool) -> void:
	var b := g.main
	_steel(b)
	b.tube(Vector3(0, 0.082, -0.06), Vector3(0, 0.082, 0.2), 0.022, 0.022, ST, 10)
	b.box(0, 0.045, 0.07, 0.036, 0.036, 0.25, ST)
	b.tube(Vector3(0, 0.082, 0.2), Vector3(0, 0.082, 0.45), 0.0215, 0.0215, ST.lightened(0.04), 10)
	for k in 5:         # vents of the barrel jacket
		for s in [-1, 1]:
			b.obox(Vector3(s * 0.0195, 0.088, 0.235 + k * 0.042), Vector3(0.008, 0.015, 0.026), Vector3(0.5, 0, 0), Color(0.05, 0.05, 0.05), 0.0)
		b.obox(Vector3(0, 0.1025, 0.235 + k * 0.042), Vector3(0.015, 0.006, 0.026), Vector3(0, 0, 0), Color(0.05, 0.05, 0.05), 0.0)
	b.obox(Vector3(0, 0.084, 0.458), Vector3(0.042, 0.05, 0.02), Vector3(-0.5, 0, 0), ST)
	b.box(0, 0.1, 0.425, 0.008, 0.03, 0.01, ST)
	b.tube(Vector3(-0.02, 0.085, 0.09), Vector3(-0.052, 0.09, 0.09), 0.007, 0.008, STL, 7)
	_guard(b, 0.02, 0.095, 0.045)
	b.m(MB.WOOD, 0.62)
	b.hexa([Vector3(-0.019, 0.0, 0.045), Vector3(0.019, 0.0, 0.045), Vector3(0.018, -0.03, -0.1), Vector3(-0.018, -0.03, -0.1),
		Vector3(-0.019, 0.06, 0.06), Vector3(0.019, 0.06, 0.06), Vector3(0.018, 0.055, -0.1), Vector3(-0.018, 0.055, -0.1)], WD_D, 0.009)
	b.hexa([Vector3(-0.018, -0.03, -0.09), Vector3(0.018, -0.03, -0.09), Vector3(0.022, -0.075, -0.31), Vector3(-0.022, -0.075, -0.31),
		Vector3(-0.018, 0.055, -0.09), Vector3(0.018, 0.055, -0.09), Vector3(0.022, 0.045, -0.31), Vector3(-0.022, 0.045, -0.31)], WD_D, 0.01)
	_steel(b)
	b.box(0, -0.077, -0.316, 0.046, 0.124, 0.013, ST)
	_drum(g.mag, Vector3(0, -0.045, 0.145), 0.092 if big else 0.072, 0.06 if big else 0.045, ST.lightened(0.05))
	g.muz = Vector3(0, 0.082, 0.475)
	g.fore = Vector3(0, 0.03, 0.235)
	g.rail = Vector3(0, 0.06, 0.28)
	g.mag_at = Vector3(0, -0.05, 0.145)
	g.sight = Vector3(0, 0.105, 0.05)


## Stock with a straight wrist, for pump gun and bolt rifle: the fist closes around the wood itself.
static func _hunting_stock(b: MB, col: Color) -> void:
	b.m(MB.WOOD, 0.62)
	b.hexa([Vector3(-0.018, -0.022, 0.06), Vector3(0.018, -0.022, 0.06), Vector3(0.016, -0.035, -0.07), Vector3(-0.016, -0.035, -0.07),
		Vector3(-0.018, 0.04, 0.06), Vector3(0.018, 0.04, 0.06), Vector3(0.016, 0.018, -0.07), Vector3(-0.016, 0.018, -0.07)], col, 0.01)
	b.hexa([Vector3(-0.016, -0.036, -0.06), Vector3(0.016, -0.036, -0.06), Vector3(0.022, -0.105, -0.33), Vector3(-0.022, -0.105, -0.33),
		Vector3(-0.016, 0.02, -0.06), Vector3(0.016, 0.02, -0.06), Vector3(0.022, 0.014, -0.33), Vector3(-0.022, 0.014, -0.33)], col, 0.01)
	b.m(MB.RUBBER)
	b.box(0, -0.107, -0.338, 0.046, 0.122, 0.018, BLK)


static func _pump(g: Gun, big: bool) -> void:
	var b := g.main
	_hunting_stock(b, WD)
	_steel(b, 0.72)
	b.box(0, 0.012, 0.15, 0.038, 0.07, 0.2, ST)
	b.tbox(0, 0.08, 0.15, 0.036, 0.016, 0.2, 0.02, 0.19, ST)
	b.box(-0.0195, 0.048, 0.16, 0.004, 0.026, 0.075, Color(0.06, 0.06, 0.06), 0.0)          # ejection port
	b.tube(Vector3(0, 0.072, 0.24), Vector3(0, 0.072, 0.76), 0.0135, 0.0135, ST, 10)
	b.tube(Vector3(0, 0.038, 0.24), Vector3(0, 0.038, 0.72 if big else 0.56), 0.0145, 0.0145, ST, 10)
	b.tube(Vector3(0, 0.038, 0.71 if big else 0.55), Vector3(0, 0.038, 0.735 if big else 0.575), 0.017, 0.017, ST.lightened(0.06), 10)
	b.ball(0, 0.089, 0.75, 0.005, Color(0.85, 0.7, 0.35))
	_guard(b, 0.05, 0.12, 0.012)
	var s := g.slide
	s.m(MB.WOOD, 0.62)
	s.tube(Vector3(0, 0.04, 0.36), Vector3(0, 0.04, 0.5), 0.026, 0.026, WD, 11)
	for k in 5:
		s.tube(Vector3(0, 0.04, 0.378 + k * 0.025), Vector3(0, 0.04, 0.386 + k * 0.025), 0.028, 0.028, WD_D, 11)
	g.muz = Vector3(0, 0.072, 0.77)
	g.fore = Vector3(0, 0.03, 0.43)
	g.mag_at = Vector3(0, 0.0, 0.2)
	g.sight = Vector3(0, 0.094, 0.14)
	g.butt = -0.34
	g.travel = 0.1


static func _sawn(g: Gun) -> void:
	var b := g.main
	g.style = "sawn"
	b.m(MB.WOOD, 0.62)
	b.hexa([Vector3(-0.018, -0.05, -0.035), Vector3(0.018, -0.05, -0.035), Vector3(0.016, -0.065, -0.085), Vector3(-0.016, -0.065, -0.085),
		Vector3(-0.02, 0.045, 0.045), Vector3(0.02, 0.045, 0.045), Vector3(0.02, 0.052, -0.02), Vector3(-0.02, 0.052, -0.02)], WD, 0.01)
	_steel(b, 0.7)
	b.box(0, 0.02, 0.07, 0.05, 0.06, 0.11, STL.darkened(0.15))
	for s in [-1, 1]:
		b.tube(Vector3(s * 0.0155, 0.064, 0.11), Vector3(s * 0.0155, 0.064, 0.38), 0.0155, 0.0155, ST, 10, Color(0.05, 0.05, 0.05))
		b.rod(Vector3(s * 0.013, 0.08, 0.025), Vector3(s * 0.016, 0.1, 0.005), 0.009, STL)
	b.box(0, 0.076, 0.24, 0.009, 0.008, 0.26, ST)
	_guard(b, 0.03, 0.1, 0.02)
	b.m(MB.WOOD, 0.62)
	b.tbox(0, 0.022, 0.2, 0.05, 0.036, 0.15, 0.056, 0.15, WD, 0.0, 0.0, 0.01)
	g.muz = Vector3(0, 0.064, 0.4)
	g.fore = Vector3(0, 0.02, 0.2)
	g.mag_at = Vector3(0, 0.05, 0.13)
	g.butt = -0.09


static func _bolt(g: Gun, big: bool) -> void:
	var b := g.main
	_hunting_stock(b, WD_D.lightened(0.06))
	b.m(MB.WOOD, 0.62)
	b.hexa([Vector3(-0.02, -0.02, 0.05), Vector3(0.02, -0.02, 0.05), Vector3(0.017, 0.018, 0.56), Vector3(-0.017, 0.018, 0.56),
		Vector3(-0.02, 0.045, 0.05), Vector3(0.02, 0.045, 0.05), Vector3(0.017, 0.056, 0.56), Vector3(-0.017, 0.056, 0.56)], WD_D.lightened(0.06), 0.009)
	_steel(b, 0.7)
	b.tube(Vector3(0, 0.06, -0.03), Vector3(0, 0.06, 0.24), 0.0175, 0.0175, ST, 10)
	b.tube(Vector3(0, 0.06, 0.24), Vector3(0, 0.06, 0.8), 0.0115, 0.0095, ST, 9)
	for z in [0.36, 0.53]:
		b.box(0, 0.014 + (z - 0.3) * 0.06, z, 0.042, 0.06, 0.014, ST)
	b.box(0, 0.07, 0.775, 0.007, 0.026, 0.012, ST)
	_guard(b, 0.045, 0.115, -0.018)
	_steel(g.mag)
	g.mag.box(0, -0.06 if big else -0.036, 0.17, 0.028, 0.07 if big else 0.04, 0.08, ST)
	_scope(b, Vector3(0, 0.078, 0.1), 0.26, 0.021)
	var s := g.slide
	_steel(s, 0.75)
	s.tube(Vector3(-0.012, 0.062, 0.035), Vector3(-0.056, 0.034, 0.025), 0.0065, 0.006, STL, 7)
	s.ball(-0.06, 0.031, 0.024, 0.0125, STL)
	s.tube(Vector3(0, 0.062, -0.06), Vector3(0, 0.062, 0.02), 0.0125, 0.0125, STL, 8)
	g.muz = Vector3(0, 0.06, 0.81)
	g.fore = Vector3(0, 0.015, 0.36)
	g.mag_at = Vector3(0, -0.03, 0.17)
	g.butt = -0.34
	g.travel = 0.09
	g.set_meta("bolt", true)


static func _dr10(g: Gun, big: bool) -> void:
	var b := g.main
	_steel(b, 0.7)
	b.box(0, 0.04, 0.09, 0.038, 0.058, 0.3, ST)
	b.tbox(0, 0.098, 0.07, 0.035, 0.02, 0.24, 0.022, 0.23, ST.lightened(0.04))
	b.tube(Vector3(0, 0.08, 0.24), Vector3(0, 0.08, 0.8), 0.0105, 0.0095, ST, 9)
	b.tube(Vector3(0, 0.08, 0.78), Vector3(0, 0.08, 0.85), 0.0135, 0.0135, ST.lightened(0.06), 9)
	b.tube(Vector3(0, 0.106, 0.45), Vector3(0, 0.106, 0.6), 0.008, 0.008, ST, 7)
	b.box(0, 0.072, 0.6, 0.02, 0.046, 0.028, ST)
	b.box(0, 0.09, 0.76, 0.009, 0.036, 0.016, ST)
	b.tube(Vector3(-0.017, 0.09, 0.12), Vector3(-0.054, 0.092, 0.12), 0.007, 0.008, STL, 7)
	_guard(b, 0.022, 0.1, 0.04)
	b.m(MB.WOOD, 0.62)
	b.tbox(0, 0.05, 0.36, 0.046, 0.066, 0.22, 0.034, 0.21, WD, 0.0, 0.0, 0.01)
	b.m(MB.RUBBER)
	for k in 4:
		b.box(0, 0.074, 0.29 + k * 0.045, 0.05, 0.015, 0.024, Color(0.05, 0.05, 0.05), 0.004)
	# skeleton stock: grip, comb, butt and a strut
	b.m(MB.WOOD, 0.62)
	b.obox(Vector3(0, -0.005, -0.01), Vector3(0.034, 0.12, 0.052), Vector3(0.4, 0, 0), WD, 0.01)
	b.hexa([Vector3(-0.016, 0.05, -0.05), Vector3(0.016, 0.05, -0.05), Vector3(0.02, 0.028, -0.31), Vector3(-0.02, 0.028, -0.31),
		Vector3(-0.016, 0.096, -0.05), Vector3(0.016, 0.096, -0.05), Vector3(0.02, 0.085, -0.31), Vector3(-0.02, 0.085, -0.31)], WD, 0.01)
	b.rod(Vector3(0, -0.05, -0.04), Vector3(0, -0.045, -0.3), 0.034, WD, 0.034)
	b.box(0, -0.065, -0.305, 0.04, 0.14, 0.036, WD)
	b.m(MB.RUBBER)
	b.box(0, -0.067, -0.33, 0.042, 0.154, 0.014, BLK)
	_scope(b, Vector3(0.008, 0.112, 0.06), 0.22, 0.022)
	_steel(g.mag)
	g.mag.obox(Vector3(0, -0.01 if not big else -0.035, 0.155), Vector3(0.028, 0.1 if not big else 0.15, 0.07), Vector3(-0.1, 0, 0), ST)
	g.muz = Vector3(0, 0.08, 0.86)
	g.fore = Vector3(0, 0.042, 0.36)
	g.rail = Vector3(0, 0.05, 0.42)
	g.butt = -0.33
	g.set_meta("scoped", true)


static func _vk9(g: Gun, big: bool) -> void:
	# short rifle with its action behind the grip and a silencer for a barrel
	var b := g.main
	_steel(b, 0.6)
	b.tbox(0, 0.03, -0.08, 0.044, 0.075, 0.34, 0.034, 0.33, BLK.lightened(0.05), 0.0, 0.0, 0.01)
	b.box(0, 0.04, 0.12, 0.042, 0.06, 0.1, BLK.lightened(0.05))
	b.tube(Vector3(0, 0.075, 0.15), Vector3(0, 0.075, 0.49), 0.0245, 0.0245, ST, 14)
	for k in 3:
		b.tube(Vector3(0, 0.075, 0.2 + k * 0.1), Vector3(0, 0.075, 0.206 + k * 0.1), 0.0262, 0.0262, ST.lightened(0.08), 14)
	b.box(0, 0.105, 0.02, 0.022, 0.014, 0.28, BLK)
	for z in [-0.09, 0.13]:
		b.box(0, 0.115, z, 0.012, 0.028, 0.016, BLK)
	b.tube(Vector3(0.018, 0.09, 0.07), Vector3(0.05, 0.092, 0.07), 0.007, 0.008, STL, 7)
	_guard(b, 0.022, 0.1, 0.035)
	_grip(b, BLK, MB.RUBBER)
	b.m(MB.RUBBER)
	b.tbox(0, 0.028, 0.2, 0.05, 0.03, 0.13, 0.05, 0.12, BLK, 0.0, 0.0, 0.009)
	b.box(0, -0.045, -0.262, 0.046, 0.155, 0.028, Color(0.08, 0.08, 0.08))
	_curved(g.mag, Vector3(0, 0.035, -0.12), 5 if big else 4, ST, 0.07, 0.05)
	g.muz = Vector3(0, 0.075, 0.5)
	g.fore = Vector3(0, 0.022, 0.21)
	g.rail = Vector3(0, 0.028, 0.21)
	g.mag_at = Vector3(0, -0.04, -0.11)
	g.sight = Vector3(0, 0.12, 0.02)
	g.butt = -0.28


static func _pm9(g: Gun, big: bool) -> void:
	var b := g.main
	g.style = "pistol"
	_steel(b)
	b.box(0, 0.03, 0.045, 0.03, 0.024, 0.15, ST)
	_grip(b, PLUM.darkened(0.1), MB.RUBBER, 0.22, 0.105)
	_guard(b, 0.028, 0.085, 0.03)
	var s := g.slide
	_steel(s, 0.72)
	s.tbox(0, 0.052, 0.045, 0.032, 0.034, 0.185, 0.026, 0.183, ST.lightened(0.06))
	for k in 4:
		s.box(0, 0.058, -0.036 + k * 0.009, 0.0335, 0.022, 0.004, Color(0.08, 0.08, 0.08), 0.0)
	s.box(0, 0.086, 0.125, 0.005, 0.009, 0.008, STL)
	s.box(0, 0.086, -0.035, 0.016, 0.008, 0.008, ST)
	_steel(b)
	b.tube(Vector3(0, 0.069, 0.12), Vector3(0, 0.069, 0.145), 0.0085, 0.0085, STL, 8, Color(0.05, 0.05, 0.05))
	_steel(g.mag)
	g.mag.obox(Vector3(0, -0.068 - (0.02 if big else 0.0), -0.022 - (0.004 if big else 0.0)), Vector3(0.028, 0.022 + (0.04 if big else 0.0), 0.046), Vector3(0.22, 0, 0), ST)
	g.muz = Vector3(0, 0.069, 0.15)
	g.fore = Vector3(0.028, -0.004, 0.014)
	g.mag_at = Vector3(0, -0.07, -0.02)
	g.sight = Vector3(0, 0.09, 0.03)
	g.butt = -0.05
	g.travel = 0.045


static func _rv44(g: Gun) -> void:
	var b := g.main
	g.style = "pistol"
	_steel(b, 0.75)
	b.box(0, 0.028, 0.04, 0.026, 0.075, 0.11, STL.darkened(0.2))
	b.tube(Vector3(0, 0.07, 0.015), Vector3(0, 0.07, 0.075), 0.0265, 0.0265, STL.darkened(0.1), 10)
	for k in 6:
		var a := k * TAU / 6.0
		b.tube(Vector3(cos(a) * 0.0225, 0.07 + sin(a) * 0.0225, 0.03), Vector3(cos(a) * 0.0225, 0.07 + sin(a) * 0.0225, 0.077), 0.007, 0.007, ST, 6, Color(0.05, 0.05, 0.05))
	b.tube(Vector3(0, 0.083, 0.08), Vector3(0, 0.083, 0.27), 0.0125, 0.0125, STL.darkened(0.15), 10, Color(0.05, 0.05, 0.05))
	b.box(0, 0.05, 0.16, 0.018, 0.03, 0.17, STL.darkened(0.2))
	b.box(0, 0.096, 0.17, 0.01, 0.008, 0.2, STL.darkened(0.2))
	b.box(0, 0.103, 0.262, 0.005, 0.012, 0.012, ST)
	b.rod(Vector3(0, 0.085, -0.02), Vector3(0, 0.112, -0.035), 0.012, STL)
	_guard(b, 0.026, 0.085, 0.028)
	b.m(MB.WOOD, 0.65)
	b.obox(Vector3(0, -0.012, -0.018), Vector3(0.036, 0.115, 0.046), Vector3(0.36, 0, 0), WD, 0.01)
	g.muz = Vector3(0, 0.083, 0.28)
	g.fore = Vector3(0.028, -0.004, 0.014)
	g.mag_at = Vector3(0.03, 0.06, 0.05)
	g.sight = Vector3(0, 0.1, 0.06)
	g.butt = -0.06
	g.travel = 0.0


# ------------------------------------------------------------------ what the gunsmith adds
static func _fit(g: Gun, id: String, mods: Dictionary) -> void:
	var b := g.main
	match mods.get("optic", ""):
		"opt_rd":
			_steel(b, 0.6)
			var o := g.sight
			b.box(o.x, o.y, o.z, 0.032, 0.012, 0.06, BLK)
			for s in [-1, 1]:
				b.box(o.x + s * 0.0165, o.y + 0.01, o.z + 0.012, 0.005, 0.038, 0.016, BLK)
			b.box(o.x, o.y + 0.046, o.z + 0.012, 0.038, 0.005, 0.018, BLK)
			b.m(MB.CARD, 0.95)
			b.box(o.x, o.y + 0.012, o.z + 0.012, 0.028, 0.034, 0.003, GLASS, 0.0)
			b.box(o.x, o.y + 0.026, o.z + 0.007, 0.005, 0.005, 0.003, Color(1.0, 0.16, 0.1, 0.72), 0.0)
		"opt_4x":
			if not g.has_meta("scoped"):
				_scope(b, g.sight, 0.17, 0.02)
		"opt_6x":
			if not g.has_meta("scoped"):
				_scope(b, g.sight, 0.24, 0.023)
	match mods.get("muzzle", ""):
		"muz_sup9", "muz_sup762", "muz_sup545":
			_steel(b, 0.55)
			var ln := 0.16 if mods.muzzle == "muz_sup9" else 0.2
			var a := g.muz - Vector3(0, 0, 0.02)
			b.tube(a, a + Vector3(0, 0, ln), 0.021, 0.021, BLK.lightened(0.07), 14, Color(0.05, 0.05, 0.05))
			for k in 2:
				b.tube(a + Vector3(0, 0, 0.02 + k * 0.012), a + Vector3(0, 0, 0.026 + k * 0.012), 0.0225, 0.0225, ST, 14)
			g.muz = a + Vector3(0, 0, ln + 0.005)
		"muz_brake":
			_steel(b)
			var a := g.muz - Vector3(0, 0, 0.012)
			b.tube(a, a + Vector3(0, 0, 0.075), 0.0165, 0.0165, ST.lightened(0.07), 10, Color(0.05, 0.05, 0.05))
			for k in 2:
				b.box(a.x, a.y - 0.008, a.z + 0.026 + k * 0.024, 0.036, 0.016, 0.009, Color(0.05, 0.05, 0.05), 0.0)
			g.muz = a + Vector3(0, 0, 0.08)
		"muz_choke":
			_steel(b)
			for s in ([-1, 1] if id == "db12" else [0]):
				var a := g.muz + Vector3(s * 0.0155, 0, -0.03)
				b.tube(a, a + Vector3(0, 0, 0.055), 0.0185, 0.0175, STL, 12, Color(0.05, 0.05, 0.05))
			g.muz += Vector3(0, 0, 0.03)
	match mods.get("grip", ""):
		"grip_v":
			b.m(MB.RUBBER)
			b.tube(g.rail, g.rail - Vector3(0, 0.085, 0.004), 0.016, 0.0145, BLK, 10)
			g.fore = g.rail - Vector3(0, 0.05, 0.0)
			g.set_meta("vgrip", true)
		"grip_a":
			b.m(MB.RUBBER)
			b.hexa([Vector3(-0.014, g.rail.y - 0.045, g.rail.z - 0.03), Vector3(0.014, g.rail.y - 0.045, g.rail.z - 0.03), Vector3(0.014, g.rail.y - 0.008, g.rail.z + 0.06), Vector3(-0.014, g.rail.y - 0.008, g.rail.z + 0.06),
				Vector3(-0.014, g.rail.y, g.rail.z - 0.05), Vector3(0.014, g.rail.y, g.rail.z - 0.05), Vector3(0.014, g.rail.y, g.rail.z + 0.07), Vector3(-0.014, g.rail.y, g.rail.z + 0.07)], BLK)
		"grip_bi":
			if id != "rl75":
				_bipod(b, g.rail + Vector3(0, 0.01, 0.1))


## Things held in the hands: melee tools, bandage, syringe, tin, bottle, torch.
static func item(name_: String) -> ArrayMesh:
	var key := "item " + name_
	if _c.has(key):
		return _c[key]
	var b := MB.new()
	b.bevel = 0.005
	match name_:
		"knife":
			_steel(b, 0.85)
			# The blade is deliberately broad enough to read at the game's camera
			# distance. A needle-thin mesh looked like a tracer in motion.
			b.hexa([Vector3(-0.012, -0.026, 0.05), Vector3(0.012, -0.026, 0.05), Vector3(0.009, 0.008, 0.31), Vector3(-0.009, 0.008, 0.31),
				Vector3(-0.012, 0.026, 0.05), Vector3(0.012, 0.026, 0.05), Vector3(0.009, 0.014, 0.31), Vector3(-0.009, 0.014, 0.31)], Color(0.72, 0.75, 0.8), 0.004)
			b.box(0, -0.028, 0.045, 0.048, 0.064, 0.016, ST)
			b.m(MB.RUBBER)
			b.tube(Vector3(0, 0, -0.12), Vector3(0, 0, 0.045), 0.022, 0.019, BLK, 9)
		"crowbar":
			_steel(b, 0.72)
			b.tube(Vector3(0, 0, -0.16), Vector3(0, 0, 0.42), 0.022, 0.018, Color(0.18, 0.2, 0.22), 9)
			b.tube(Vector3(0, 0.39, 0.0), Vector3(0, 0.42, 0.12), 0.018, 0.009, Color(0.28, 0.3, 0.32), 7)
			b.m(MB.RUBBER)
			b.tube(Vector3(0, 0, -0.18), Vector3(0, 0, -0.04), 0.027, 0.024, BLK, 9)
		"hatchet":
			b.m(MB.WOOD)
			b.tube(Vector3(0, 0, -0.2), Vector3(0, 0, 0.3), 0.018, 0.015, Color(0.43, 0.24, 0.12), 8)
			_steel(b, 0.82)
			b.box(0, 0.35, 0.03, 0.16, 0.12, 0.055, Color(0.54, 0.57, 0.59), 0.01)
			b.box(0, 0.35, 0.075, 0.11, 0.07, 0.025, Color(0.72, 0.74, 0.75), 0.006)
		"shovel":
			_steel(b, 0.6)
			b.tube(Vector3(0, 0, -0.2), Vector3(0, 0, 0.42), 0.017, 0.014, Color(0.3, 0.33, 0.34), 8)
			b.box(0, 0.49, 0.02, 0.13, 0.18, 0.035, Color(0.36, 0.4, 0.4), 0.012)
			b.box(0, 0.58, 0.02, 0.08, 0.07, 0.04, Color(0.48, 0.5, 0.5), 0.008)
		"med":
			b.m(MB.FABRIC)
			b.tube(Vector3(-0.045, 0, 0.02), Vector3(0.045, 0, 0.02), 0.042, 0.042, Color(0.76, 0.75, 0.7), 12)
			b.m(MB.CARD)
			b.box(0, 0.038, 0.02, 0.03, 0.008, 0.03, Color(0.62, 0.16, 0.12), 0.0)
		"syringe":
			b.m(MB.PAINT, 0.8)
			b.tube(Vector3(0, 0, -0.03), Vector3(0, 0, 0.07), 0.012, 0.012, Color(0.4, 0.7, 0.75), 9)
			b.tube(Vector3(0, 0, 0.07), Vector3(0, 0, 0.12), 0.003, 0.002, STL, 5)
		"food":
			_steel(b, 0.75)
			b.tube(Vector3(0, -0.04, 0.02), Vector3(0, 0.05, 0.02), 0.038, 0.038, Color(0.5, 0.51, 0.5), 14)
			b.m(MB.CARD)
			b.tube(Vector3(0, -0.028, 0.02), Vector3(0, 0.036, 0.02), 0.0388, 0.0388, Color(0.6, 0.3, 0.18), 14, Color(0, 0, 0, 0), false)
		"drink":
			b.m(MB.PAINT, 0.9)
			b.tube(Vector3(0, -0.06, 0.02), Vector3(0, 0.07, 0.02), 0.034, 0.034, Color(0.3, 0.5, 0.62), 12)
			b.tube(Vector3(0, 0.07, 0.02), Vector3(0, 0.11, 0.02), 0.032, 0.014, Color(0.3, 0.5, 0.62), 12)
			b.tube(Vector3(0, 0.11, 0.02), Vector3(0, 0.13, 0.02), 0.016, 0.016, Color(0.75, 0.75, 0.72), 9)
		"torch":
			_steel(b, 0.6)
			b.tube(Vector3(0, 0, -0.06), Vector3(0, 0, 0.05), 0.014, 0.014, BLK.lightened(0.05), 10)
			b.tube(Vector3(0, 0, 0.05), Vector3(0, 0, 0.08), 0.016, 0.021, BLK.lightened(0.05), 12, Color(1.0, 0.95, 0.82, 0.72))
	for i in b.v.size():
		b.v[i] *= SCALE
	_c[key] = b.commit()
	return _c[key]
