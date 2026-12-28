class_name Items3D
extends RefCounted
## Every item as a small model, for its picture in the inventory (IconStage takes it). A grid cell is about one unit;
## the camera fits itself to what is built. Upright things face +z, flat ones lie in the xz plane with their top at -z.

const STEEL := Color(0.46, 0.47, 0.48)
const IRON := Color(0.27, 0.275, 0.28)
const DARK := Color(0.11, 0.11, 0.12)
const BRASS := Color(0.74, 0.55, 0.24)
const COPPER := Color(0.66, 0.37, 0.2)
const LACQ := Color(0.36, 0.38, 0.28)
const WHITE := Color(0.84, 0.83, 0.79)
const PAPER := Color(0.82, 0.79, 0.69)
const CARDB := Color(0.62, 0.48, 0.3)
const RED := Color(0.68, 0.13, 0.1)
const YELLOW := Color(0.86, 0.64, 0.14)
const OLIVE := Color(0.31, 0.34, 0.22)
const GOLD := Color(0.96, 0.7, 0.24)
const SILVER := Color(0.76, 0.77, 0.78)
const TAN := Color(0.56, 0.48, 0.34)
const PCB := Color(0.12, 0.36, 0.24)
const FLESH := Color(0.5, 0.13, 0.12)

## case radius, case length, neck radius, bullet length, colour of the case, of the bullet, how many
const ROUNDS := {
	"a_9x18": [0.135, 0.5, 0.135, 0.22, BRASS, COPPER, 4],
	"a_9x19": [0.128, 0.56, 0.128, 0.3, Color(0.66, 0.6, 0.44), Color(0.5, 0.3, 0.2), 4],
	"a_762x39": [0.135, 0.78, 0.092, 0.36, LACQ, COPPER, 3],
	"a_545x39": [0.112, 0.8, 0.066, 0.42, LACQ, Color(0.6, 0.45, 0.32), 4],
	"a_762x54": [0.14, 1.0, 0.09, 0.42, BRASS, SILVER, 3],
	"a_9x39": [0.135, 0.74, 0.112, 0.5, LACQ, Color(0.2, 0.2, 0.22), 3],
	"a_11mm": [0.175, 0.62, 0.172, 0.26, BRASS, Color(0.5, 0.5, 0.52), 3],
}
const FLAT := ["waybill", "drop_manifest", "documents", "route_map", "tools", "silver_fork", "dog_tag", "key_sawmill", "key_tunnel",
	"gate_key", "town_key", "lab_card", "chocolate", "radio_parts", "tower_core", "gold_chain"]


## Pitch, yaw, roll of the camera in degrees.
static func view(id: String) -> Vector3:
	var t: String = Items.get_def(id).get("type", "")
	if t == "weapon" or t == "mod":
		match id:
			"load_rv":
				return Vector3(-38, -20, 0)
			"mag_vsk50", "mag_bk71":
				return Vector3(-14, -38, 0)
			"opt_rd":
				return Vector3(-18, -42, 0)
		return Vector3(-11, -75, 0)
	if id in FLAT:
		return Vector3(-66, 0, {"tools": 0.0, "silver_fork": 24.0, "dog_tag": 14.0, "key_sawmill": 38.0, "key_tunnel": 38.0, "gate_key": 38.0,
			"town_key": 38.0, "lab_card": 8.0, "chocolate": 14.0}.get(id, -5.0))
	if t in ["armor", "backpack"]:
		return Vector3(-8, 20, 0)
	match id:
		"medkit", "icon_frame":
			return Vector3(-14, 18, 0)
		"splint":
			return Vector3(-10, 16, 8)
		"antirad", "signal_flare":
			return Vector3(-15, 25, -42)
		"fuse", "hound_fang":
			return Vector3(-15, 25, -24)
		"grenade":
			return Vector3(-14, 30, -8)
		"old_watch":
			return Vector3(-8, 12, 0)
		"lab_data", "med_records", "relay_module", "cloth":
			return Vector3(-38, 28, 0)
		"wires":
			return Vector3(-48, 20, 0)
	return Vector3(-18, 26, 0)


## Gun models are three meshes; everything else is one.
static func meshes(id: String, mods := {}) -> Array:
	var d := Items.get_def(id)
	if d.get("type", "") == "weapon":
		var g := Guns3D.make(id, mods)
		var out := []
		for m in [g.mesh, g.mag_mesh, g.slide_mesh]:
			if m:
				out.append(m)
		return out
	var b := MB.new()
	b.bevel = 0.02
	_build(id, b)
	return [] if b.v.is_empty() else [b.commit()]


static func _build(id: String, b: MB) -> void:
	if ROUNDS.has(id):
		var q: Array = ROUNDS[id]
		var n: int = q[6]
		for k in n:
			_round(b, Vector3((k - (n - 1) * 0.5) * q[0] * 2.3, 0, (k % 2) * q[0] * 0.8), q[0], q[1], q[2], q[3], q[4], q[5])
		return
	match id:
		"a_12ga": _shells(b)
		"bandage": _bandage(b)
		"medkit": _medkit(b)
		"splint": _splint(b)
		"antirad": _injector(b)
		"painkiller": _pills(b)
		"serum": _serum(b)
		"canned_meat": _tin(b)
		"crackers": _crackers(b)
		"water": _bottle(b, Color(0.42, 0.66, 0.82), Color(0.9, 0.92, 0.94), Color(0.16, 0.4, 0.7), false)
		"kvass": _bottle(b, Color(0.3, 0.15, 0.06), Color(0.87, 0.66, 0.2), Color(0.82, 0.68, 0.24), true)
		"vodka": _bottle(b, Color(0.7, 0.78, 0.8), Color(0.9, 0.9, 0.88), RED, true)
		"chocolate": _chocolate(b)
		"coffee": _coffee(b)
		"scrap": _scrap(b)
		"wires": _coil(b)
		"battery": _cells(b)
		"radio_parts": _board(b, PCB, false)
		"tower_core": _board(b, Color(0.1, 0.2, 0.36), true)
		"gold_chain": _chain(b)
		"old_watch": _watch(b)
		"rad_sample": _jar(b)
		"grenade": _grenade(b)
		"signal_flare": _flare(b)
		"cigarettes": _cigarettes(b)
		"gas_filter": _filter(b)
		"waybill": _papers(b, Color(0.3, 0.42, 0.6))
		"drop_manifest": _papers(b, Color(0.88, 0.45, 0.12))
		"documents": _folder(b)
		"gunpowder": _powder(b)
		"cloth": _cloth(b)
		"tools": _tools(b)
		"relay_module": _relay(b)
		"hound_fang": _fang(b)
		"silver_fork": _cutlery(b)
		"icon_frame": _portrait(b)
		"microscope": _microscope(b)
		"med_records": _records(b)
		"fuse": _fuse(b)
		"power_cell": _power_cell(b)
		"dog_tag": _tags(b)
		"mut_tissue": _tissue(b)
		"mut_gland": _gland(b)
		"brute_heart": _heart(b)
		"route_map": _map(b)
		"lab_data": _disk(b)
		"key_sawmill": _key(b, Color(0.62, 0.42, 0.16), STEEL, 1.0)
		"key_tunnel": _key(b, Color(0.2, 0.36, 0.56), STEEL, 1.0)
		"gate_key": _key(b, Color(0.5, 0.14, 0.1), Color(0.4, 0.36, 0.3), 1.35)
		"town_key": _key(b, Color(0.22, 0.42, 0.26), BRASS, 1.1)
		"lab_card": _card(b)
		"vest_light": _vest(b, Color(0.27, 0.3, 0.27), 0)
		"vest_heavy": _vest(b, Color(0.22, 0.27, 0.17), 1)
		"vest_plate": _vest(b, Color(0.47, 0.41, 0.29), 2)
		"suit_haz": _hazmat(b)
		"bag_small": _bag(b, Color(0.46, 0.37, 0.24), false)
		"bag_large": _bag(b, Color(0.25, 0.33, 0.28), true)
		_: _mod(b, id)


# ------------------------------------------------------------------ helpers
static func _paint(b: MB, gloss := 0.6, metal := 0.0) -> MB:
	return b.m(MB.PAINT, gloss, metal)


## Smooth: glass, plastic, polished metal (painted sheet metal is chipped and rusty).
static func _clean(b: MB, gloss := 0.6, metal := 0.0) -> MB:
	return b.m(MB.CARD, gloss, metal)


static func _ring(b: MB, o: Vector3, r: float, th: float, col: Color, u := Vector3.RIGHT, v := Vector3.UP, steps := 24, from := 0.0, to := TAU) -> void:
	var pts: Array = []
	for k in steps + 1:
		var a := lerpf(from, to, float(k) / steps)
		pts.append(o + (u * cos(a) + v * sin(a)) * r)
	b.pipe(pts, th, col, 8)


## Sheet of paper in the xz plane with printed lines.
static func _sheet(b: MB, o: Vector3, w: float, h: float, ang: float, col: Color, lines := 6, head := Color(0, 0, 0, 0)) -> void:
	b.m(MB.CARD, 0.3)
	b.rbox(o.x, o.y, o.z, w, 0.018, h, ang, col, 0.0)
	var u := Vector3(cos(ang), 0, -sin(ang))
	var d := Vector3(sin(ang), 0, cos(ang))
	var y := o.y + 0.0185
	if head.a > 0.0:
		var p := o - d * (h * 0.41)
		b.rbox(p.x, y, p.z, w * 0.86, 0.004, h * 0.09, ang, head, 0.0)
	for k in lines:
		var ln: float = w * [0.78, 0.7, 0.8, 0.52, 0.74, 0.62, 0.8, 0.4][k % 8]
		var p := o + d * (h * (-0.26 + k * 0.62 / maxi(1, lines - 1))) - u * ((w * 0.82 - ln) * 0.5)
		b.rbox(p.x, y, p.z, ln, 0.004, h * 0.026, ang, Color(0.22, 0.22, 0.24), 0.0)


static func _cross(b: MB, o: Vector3, s: float, col: Color) -> void:
	b.m(MB.CARD, 0.4)
	b.obox(o, Vector3(s, s * 0.32, 0.014), Vector3.ZERO, col, 0.0)
	b.obox(o, Vector3(s * 0.32, s, 0.0145), Vector3.ZERO, col, 0.0)


# ------------------------------------------------------------------ ammunition
static func _round(b: MB, p: Vector3, r: float, l: float, nr: float, bl: float, cc: Color, tc: Color, bs := Basis.IDENTITY) -> void:
	_clean(b, 0.78, 0.55)
	var pts := [Vector2(0.001, 0), Vector2(r * 1.04, 0.0), Vector2(r * 1.04, 0.03), Vector2(r * 0.86, 0.045), Vector2(r * 0.86, 0.07), Vector2(r, 0.09)]
	if nr < r * 0.95:
		pts.append_array([Vector2(r * 0.96, l * 0.74), Vector2(nr, l * 0.86), Vector2(nr, l)])
	else:
		pts.append(Vector2(r, l))
	b.lathe(p, pts, cc, 18, bs)
	var q := nr * 0.95
	b.lathe(p, [Vector2(q, l), Vector2(q, l + bl * 0.3), Vector2(q * 0.88, l + bl * 0.58), Vector2(q * 0.6, l + bl * 0.84), Vector2(q * 0.28, l + bl * 0.97), Vector2(0.001, l + bl)], tc, 18, bs)


static func _shells(b: MB) -> void:
	for k in 3:
		var p := Vector3((k - 1) * 0.43, 0, (k % 2) * 0.16)
		_clean(b, 0.78, 0.55)
		b.lathe(p, [Vector2(0.001, 0), Vector2(0.2, 0), Vector2(0.2, 0.03), Vector2(0.178, 0.045), Vector2(0.178, 0.28)], BRASS, 20)
		_clean(b, 0.6)
		b.lathe(p, [Vector2(0.172, 0.27), Vector2(0.172, 0.86), Vector2(0.155, 0.9), Vector2(0.07, 0.87), Vector2(0.001, 0.86)], RED, 20)


# ------------------------------------------------------------------ first aid, food, drink
static func _bandage(b: MB) -> void:
	b.m(MB.FABRIC, 0.2)
	b.tube(Vector3(-0.36, 0.36, 0), Vector3(0.36, 0.36, 0), 0.36, 0.36, WHITE, 24, Color(0.72, 0.7, 0.65))
	for r in [0.27, 0.18, 0.09]:
		_ring(b, Vector3(0.362, 0.36, 0), r, 0.012, Color(0.55, 0.53, 0.48), Vector3(0, 1, 0), Vector3(0, 0, 1), 20)
	b.m(MB.FABRIC, 0.2)
	b.hexa([Vector3(-0.36, 0.0, 0.3), Vector3(0.36, 0.0, 0.3), Vector3(0.36, 0.0, 0.62), Vector3(-0.36, 0.0, 0.62),
		Vector3(-0.36, 0.36, 0.33), Vector3(0.36, 0.36, 0.33), Vector3(0.36, 0.03, 0.62), Vector3(-0.36, 0.03, 0.62)], WHITE, 0.0)
	_cross(b, Vector3(0, 0.5, 0.36), 0.3, RED)


static func _medkit(b: MB) -> void:
	_paint(b, 0.55)
	b.box(0, 0, 0, 1.75, 0.98, 0.52, Color(0.72, 0.15, 0.12), 0.06)
	b.box(0, 0.6, 0, 1.77, 0.03, 0.54, Color(0.34, 0.07, 0.06), 0.0)
	b.m(MB.CARD, 0.5)
	b.obox(Vector3(0, 0.42, 0.262), Vector3(0.56, 0.56, 0.01), Vector3.ZERO, WHITE, 0.0)
	_cross(b, Vector3(0, 0.42, 0.272), 0.42, RED)
	_paint(b, 0.7, 0.5)
	for s in [-0.6, 0.6]:
		b.box(s, 0.54, 0.27, 0.14, 0.16, 0.03, SILVER)
	b.m(MB.RUBBER)
	b.pipe([Vector3(-0.28, 0.98, 0), Vector3(-0.25, 1.12, 0), Vector3(0.25, 1.12, 0), Vector3(0.28, 0.98, 0)], 0.035, DARK, 8)


static func _splint(b: MB) -> void:
	b.m(MB.WOOD)
	b.box(-0.19, 0, 0.02, 0.24, 1.9, 0.07, Color(0.74, 0.56, 0.36), 0.02)
	b.box(0.17, 0.06, -0.02, 0.24, 1.84, 0.07, Color(0.66, 0.48, 0.3), 0.02)
	b.m(MB.FABRIC, 0.2)
	for y in [0.28, 0.88, 1.48]:
		b.box(-0.01, y, 0, 0.66, 0.15, 0.16, WHITE if y != 0.88 else Color(0.72, 0.7, 0.62), 0.02)
	_paint(b, 0.7, 0.5)
	b.box(0.1, 0.9, 0.085, 0.12, 0.11, 0.02, SILVER)


static func _injector(b: MB) -> void:
	_clean(b, 0.6)
	b.lathe(Vector3.ZERO, [Vector2(0.001, 0.0), Vector2(0.13, 0.0), Vector2(0.13, 0.2), Vector2(0.15, 0.22), Vector2(0.15, 0.95), Vector2(0.1, 1.02)], YELLOW, 20)
	b.lathe(Vector3.ZERO, [Vector2(0.1, 1.02), Vector2(0.08, 1.2), Vector2(0.05, 1.24), Vector2(0.001, 1.25)], Color(0.85, 0.35, 0.1), 16)
	b.m(MB.CARD, 0.4)
	b.lathe(Vector3.ZERO, [Vector2(0.153, 0.38), Vector2(0.153, 0.78)], WHITE, 20)
	b.obox(Vector3(0.0, 0.58, 0.153), Vector3(0.14, 0.14, 0.012), Vector3(0, 0, 0.785), Color(0.12, 0.12, 0.12), 0.0)
	_clean(b, 0.6)
	b.lathe(Vector3.ZERO, [Vector2(0.001, -0.12), Vector2(0.07, -0.12), Vector2(0.07, 0.0)], Color(0.3, 0.3, 0.32), 14)


static func _pills(b: MB) -> void:
	_clean(b, 0.9)
	b.lathe(Vector3.ZERO, [Vector2(0.001, 0), Vector2(0.28, 0), Vector2(0.31, 0.03), Vector2(0.31, 0.55), Vector2(0.27, 0.62)], Color(0.82, 0.38, 0.08), 22)
	b.m(MB.CARD, 0.4)
	b.lathe(Vector3.ZERO, [Vector2(0.315, 0.12), Vector2(0.315, 0.46)], WHITE, 22)
	b.obox(Vector3(0.0, 0.36, 0.316), Vector3(0.26, 0.05, 0.02), Vector3.ZERO, RED, 0.0)
	b.obox(Vector3(0.0, 0.25, 0.316), Vector3(0.22, 0.025, 0.02), Vector3.ZERO, IRON, 0.0)
	_clean(b, 0.5)
	b.lathe(Vector3.ZERO, [Vector2(0.3, 0.62), Vector2(0.3, 0.8), Vector2(0.27, 0.83), Vector2(0.001, 0.83)], WHITE, 22)
	for k in 14:
		var a := TAU * k / 14.0
		b.box(cos(a) * 0.3, 0.64, sin(a) * 0.3, 0.03, 0.15, 0.03, Color(0.7, 0.69, 0.66), 0.0)
	for q in [Vector3(0.42, 0.0, 0.34), Vector3(0.22, 0.0, 0.5)]:
		b.lathe(q, [Vector2(0.001, 0), Vector2(0.09, 0.0), Vector2(0.1, 0.03), Vector2(0.09, 0.06), Vector2(0.001, 0.065)], Color(0.9, 0.9, 0.88), 14)


static func _serum(b: MB) -> void:
	_clean(b, 0.95)
	b.lathe(Vector3.ZERO, [Vector2(0.001, 0), Vector2(0.2, 0), Vector2(0.22, 0.03), Vector2(0.22, 0.7), Vector2(0.13, 0.8), Vector2(0.13, 0.86)], Color(0.35, 0.78, 1.0, 0.72), 20)
	b.m(MB.CARD, 0.5)
	b.lathe(Vector3.ZERO, [Vector2(0.226, 0.2), Vector2(0.226, 0.46)], WHITE, 20)
	b.obox(Vector3(0, 0.33, 0.226), Vector3(0.18, 0.05, 0.02), Vector3.ZERO, Color(0.1, 0.35, 0.55), 0.0)
	_clean(b, 0.8, 0.6)
	b.lathe(Vector3.ZERO, [Vector2(0.17, 0.84), Vector2(0.17, 1.0), Vector2(0.1, 1.02), Vector2(0.001, 1.02)], SILVER, 18)


static func _tin(b: MB) -> void:
	_clean(b, 0.75, 0.55)
	b.lathe(Vector3.ZERO, [Vector2(0.001, 0), Vector2(0.43, 0), Vector2(0.45, 0.03), Vector2(0.42, 0.06), Vector2(0.42, 0.56), Vector2(0.45, 0.59), Vector2(0.44, 0.62), Vector2(0.4, 0.6), Vector2(0.001, 0.6)], SILVER, 26)
	b.m(MB.CARD, 0.5)
	b.lathe(Vector3.ZERO, [Vector2(0.426, 0.08), Vector2(0.426, 0.54)], Color(0.6, 0.16, 0.1), 26)
	b.lathe(Vector3.ZERO, [Vector2(0.43, 0.24), Vector2(0.43, 0.38)], Color(0.86, 0.68, 0.3), 26)
	_clean(b, 0.8, 0.6)
	_ring(b, Vector3(0.14, 0.62, 0.0), 0.1, 0.02, SILVER, Vector3.RIGHT, Vector3.BACK, 16)
	b.box(-0.06, 0.6, 0.0, 0.2, 0.02, 0.08, SILVER)


static func _crackers(b: MB) -> void:
	b.m(MB.CARD, 0.3)
	b.box(-0.06, 0, 0, 0.82, 0.62, 0.36, Color(0.57, 0.46, 0.3), 0.03)
	b.obox(Vector3(-0.1, 0.36, 0.184), Vector3(0.5, 0.26, 0.008), Vector3.ZERO, Color(0.78, 0.72, 0.56), 0.0)
	for k in 3:
		b.obox(Vector3(-0.12, 0.43 - k * 0.07, 0.19), Vector3([0.36, 0.28, 0.4][k], 0.022, 0.008), Vector3.ZERO, Color(0.2, 0.18, 0.15), 0.0)
	for k in 4:
		b.box(0.42, 0.05 + k * 0.13, 0.0, 0.2, 0.1, 0.3, Color(0.84, 0.64, 0.36).darkened(0.08 * (k % 2)), 0.03)
	for q in [[0.34, 0.36], [0.02, 0.44]]:
		b.box(q[0], 0.0, q[1], 0.3, 0.07, 0.26, Color(0.82, 0.62, 0.34), 0.025)


static func _bottle(b: MB, glass: Color, label: Color, cap: Color, slim: bool) -> void:
	_clean(b, 0.97)
	var r := 0.28 if slim else 0.33
	var body := [Vector2(0.001, 0), Vector2(r - 0.03, 0), Vector2(r, 0.04), Vector2(r, 0.92), Vector2(r * 0.93, 1.04)]
	if slim:
		body.append_array([Vector2(r * 0.5, 1.24), Vector2(0.105, 1.36), Vector2(0.1, 1.64)])
	else:
		body.append_array([Vector2(r * 0.66, 1.3), Vector2(0.15, 1.48), Vector2(0.145, 1.6)])
	b.lathe(Vector3.ZERO, body, glass, 26)
	if not slim:                          # ribs of the plastic
		for y in [0.16, 0.26]:
			b.lathe(Vector3.ZERO, [Vector2(r, y), Vector2(r + 0.014, y + 0.02), Vector2(r, y + 0.04)], glass.darkened(0.12), 26)
	b.m(MB.CARD, 0.45)
	b.lathe(Vector3.ZERO, [Vector2(r + 0.006, 0.36), Vector2(r + 0.006, 0.82)], label, 26)
	b.lathe(Vector3.ZERO, [Vector2(r + 0.009, 0.7), Vector2(r + 0.009, 0.78)], cap, 26)
	b.obox(Vector3(0, 0.55, r + 0.004), Vector3(r * 0.95, 0.12, 0.03), Vector3.ZERO, cap.darkened(0.15), 0.0)
	_clean(b, 0.6, 0.3 if slim else 0.0)
	var y0 := 1.6 if slim else 1.56
	b.lathe(Vector3.ZERO, [Vector2(0.125 if slim else 0.165, y0), Vector2(0.125 if slim else 0.165, y0 + 0.15), Vector2(0.1, y0 + 0.17), Vector2(0.001, y0 + 0.17)], cap, 18)


static func _chocolate(b: MB) -> void:
	_clean(b, 0.6)
	var c := Color(0.27, 0.13, 0.07)
	b.box(0, 0, 0, 0.66, 0.09, 1.1, c, 0.02)
	for i in 2:
		for k in 3:
			b.tbox(-0.16 + i * 0.32, 0.09, -0.42 + k * 0.27, 0.28, 0.06, 0.23, 0.22, 0.17, c.lightened(0.04), 0.0, 0.0, 0.015)
	_clean(b, 0.9, 0.7)
	b.box(0, -0.01, 0.3, 0.7, 0.12, 0.62, SILVER, 0.02)
	b.m(MB.CARD, 0.55)
	b.box(0, -0.015, 0.36, 0.72, 0.135, 0.54, Color(0.55, 0.1, 0.12), 0.02)
	b.box(0, 0.12, 0.36, 0.5, 0.004, 0.16, Color(0.9, 0.72, 0.3), 0.0)


static func _coffee(b: MB) -> void:
	_clean(b, 0.95)
	b.lathe(Vector3.ZERO, [Vector2(0.001, 0), Vector2(0.34, 0), Vector2(0.37, 0.04), Vector2(0.37, 0.58), Vector2(0.29, 0.68)], Color(0.25, 0.12, 0.06), 24)
	b.m(MB.CARD, 0.5)
	b.lathe(Vector3.ZERO, [Vector2(0.376, 0.12), Vector2(0.376, 0.5)], Color(0.84, 0.76, 0.58), 24)
	b.obox(Vector3(0, 0.34, 0.374), Vector3(0.34, 0.14, 0.03), Vector3.ZERO, Color(0.45, 0.2, 0.1), 0.0)
	_clean(b, 0.5)
	b.lathe(Vector3.ZERO, [Vector2(0.33, 0.67), Vector2(0.33, 0.86), Vector2(0.3, 0.89), Vector2(0.001, 0.89)], Color(0.16, 0.36, 0.2), 24)


# ------------------------------------------------------------------ what is worth carrying home
static func _scrap(b: MB) -> void:
	b.m(MB.RUST, 0.5, 0.5)
	b.obox(Vector3(-0.1, 0.12, -0.12), Vector3(0.9, 0.05, 0.6), Vector3(0.25, 0.4, 0.12), Color(0.5, 0.42, 0.38), 0.01)
	_paint(b, 0.7, 0.6)
	b.obox(Vector3(0.12, 0.26, 0.05), Vector3(0.6, 0.04, 0.44), Vector3(-0.2, -0.5, -0.3), STEEL, 0.01)
	b.tube(Vector3(-0.5, 0.1, 0.34), Vector3(0.34, 0.16, 0.42), 0.07, 0.07, IRON.lightened(0.1), 12, DARK)
	# a gear
	var o := Vector3(0.2, 0.42, 0.28)
	var ax := Vector3(0.25, 0.5, 0.85).normalized()
	b.tube(o - ax * 0.05, o + ax * 0.05, 0.25, 0.25, Color(0.55, 0.5, 0.42), 20)
	var u := ax.cross(Vector3.UP).normalized()
	var w := ax.cross(u)
	for k in 10:
		var d := (u * cos(TAU * k / 10.0) + w * sin(TAU * k / 10.0))
		b.rod(o + d * 0.22, o + d * 0.33, 0.085, Color(0.55, 0.5, 0.42))
	b.tube(o + ax * 0.05, o + ax * 0.056, 0.1, 0.1, DARK, 14)


static func _coil(b: MB) -> void:
	_clean(b, 0.85, 0.6)
	for k in 5:
		_ring(b, Vector3(0.012 * (k % 2), 0.06 + k * 0.075, 0.01 * k), 0.4 - 0.02 * (k % 3), 0.046, Color(0.78, 0.42, 0.2).darkened(0.1 * (k % 2)), Vector3.RIGHT, Vector3(0, 0.05, 1).normalized(), 28)
	b.pipe([Vector3(0.38, 0.36, 0.1), Vector3(0.52, 0.3, 0.3), Vector3(0.5, 0.12, 0.5), Vector3(0.62, 0.05, 0.62)], 0.045, Color(0.78, 0.42, 0.2), 8)
	b.m(MB.RUBBER)
	b.box(-0.39, -0.01, 0.0, 0.16, 0.46, 0.1, Color(0.2, 0.2, 0.22))


static func _cells(b: MB) -> void:
	for q in [[-0.24, 0.0, 0.0], [0.24, 0.0, 0.1]]:
		var p := Vector3(q[0], 0, q[2])
		_clean(b, 0.75, 0.2)
		b.lathe(p, [Vector2(0.001, 0), Vector2(0.2, 0), Vector2(0.21, 0.02), Vector2(0.21, 0.66)], Color(0.13, 0.13, 0.15), 22)
		b.lathe(p, [Vector2(0.21, 0.66), Vector2(0.21, 0.98), Vector2(0.19, 1.0), Vector2(0.001, 1.0)], Color(0.85, 0.5, 0.2), 22)
		b.lathe(p, [Vector2(0.075, 1.0), Vector2(0.075, 1.08), Vector2(0.001, 1.08)], SILVER, 12)
		b.m(MB.CARD)
		b.obox(p + Vector3(0, 0.36, 0.208), Vector3(0.14, 0.04, 0.02), Vector3.ZERO, WHITE, 0.0)
		b.obox(p + Vector3(0, 0.36, 0.208), Vector3(0.04, 0.14, 0.02), Vector3.ZERO, WHITE, 0.0)


static func _board(b: MB, col: Color, big: bool) -> void:
	_paint(b, 0.6)
	b.box(0, 0, 0, 1.75, 0.05, 0.9, col, 0.01)
	_paint(b, 0.8, 0.6)
	for k in 12:
		b.box(-0.5 + k * 0.075, 0.05, 0.42, 0.045, 0.006, 0.08, GOLD, 0.0)
	for q in [[-0.6, -0.26, 0.02, 0.5], [0.2, 0.1, 0.5, 0.02], [0.0, -0.3, 0.6, 0.015], [0.62, 0.2, 0.015, 0.4], [-0.35, 0.22, 0.4, 0.015]]:
		b.box(q[0], 0.05, q[1], q[2], 0.004, q[3], col.lightened(0.35), 0.0)
	_paint(b, 0.35)
	b.box(-0.28, 0.05, -0.04, 0.34, 0.08, 0.34, DARK, 0.015)
	b.box(0.6, 0.05, -0.2, 0.22, 0.06, 0.14, DARK, 0.01)
	b.box(0.6, 0.05, 0.02, 0.22, 0.06, 0.14, DARK, 0.01)
	if big:
		_paint(b, 0.7, 0.5)
		b.box(-0.28, 0.13, -0.04, 0.32, 0.03, 0.32, STEEL, 0.0)
		for k in 6:
			b.box(-0.42 + k * 0.056, 0.15, -0.04, 0.022, 0.16, 0.32, STEEL, 0.0)
		b.box(0.16, 0.05, -0.18, 0.18, 0.2, 0.36, Color(0.2, 0.45, 0.7), 0.02)
		_paint(b, 0.6)
		b.box(0.66, 0.11, 0.25, 0.07, 0.05, 0.07, Color(1.0, 0.25, 0.15, 0.72), 0.0)
		b.box(0.5, 0.11, 0.25, 0.07, 0.05, 0.07, Color(0.3, 1.0, 0.45, 0.72), 0.0)
	else:
		_paint(b, 0.75)
		for q in [[0.1, -0.22, RED], [0.26, -0.22, Color(0.16, 0.28, 0.55)], [0.18, 0.02, Color(0.16, 0.28, 0.55)]]:
			b.cyl(q[0], 0.05, q[1], 0.07, 0.07, 0.24, q[2], 14, SILVER)
		b.cyl(-0.68, 0.05, 0.1, 0.1, 0.09, 0.34, Color(0.9, 0.72, 0.45), 16, SILVER)
		_paint(b, 0.8, 0.5)
		for k in 5:
			_ring(b, Vector3(0.62, 0.1, 0.16 + k * 0.035), 0.06, 0.014, COPPER, Vector3.RIGHT, Vector3.UP, 12)


static func _chain(b: MB) -> void:
	_clean(b, 0.9, 0.75)
	var n := 34
	for k in n:
		var a := TAU * k / n
		var p := Vector3(sin(a) * (0.42 + 0.06 * cos(a)), 0.05, -cos(a) * 0.46 - 0.06)
		var d := Vector3(cos(a), 0, sin(a)).normalized()
		if k % 2 == 0:
			b.ellipsoid(p, Vector3(0.062, 0.03, 0.062), GOLD, 0.0, 1.0, Basis(d, Vector3.UP, d.cross(Vector3.UP)))
		else:
			b.ellipsoid(p, Vector3(0.052, 0.055, 0.03), GOLD.darkened(0.12), 0.0, 1.0, Basis(d, Vector3.UP, d.cross(Vector3.UP)))
	b.tbox(0, 0.01, 0.54, 0.2, 0.07, 0.26, 0.15, 0.2, GOLD, 0.0, 0.0, 0.02)
	b.ball(0, 0.09, 0.54, 0.05, Color(0.65, 0.08, 0.1), 0.6)


static func _watch(b: MB) -> void:
	_clean(b, 0.9, 0.75)
	var bs := Basis(Vector3(1, 0, 0), Vector3(0, 0, 1), Vector3(0, -1, 0))        # the axis of the case points at the viewer
	var o := Vector3(0, 0.45, 0)
	b.lathe(o - Vector3(0, 0, 0.09), [Vector2(0.001, 0), Vector2(0.36, 0), Vector2(0.44, 0.05), Vector2(0.45, 0.11), Vector2(0.42, 0.17), Vector2(0.37, 0.18), Vector2(0.36, 0.15)], BRASS, 28, bs)
	b.m(MB.CARD, 0.6)
	b.lathe(o, [Vector2(0.37, 0.055), Vector2(0.001, 0.056)], Color(0.88, 0.85, 0.75), 28, bs)
	b.m(MB.CARD, 0.4)
	for k in 12:
		var a := TAU * k / 12.0
		b.obox(o + Vector3(sin(a) * 0.3, cos(a) * 0.3, 0.062), Vector3(0.022, 0.07 if k % 3 == 0 else 0.04, 0.008), Vector3(0, 0, -a), DARK, 0.0)
	b.obox(o + Vector3(0.05, 0.08, 0.07), Vector3(0.032, 0.2, 0.01), Vector3(0, 0, -0.6), DARK, 0.0)
	b.obox(o + Vector3(-0.07, 0.1, 0.07), Vector3(0.022, 0.28, 0.01), Vector3(0, 0, 0.7), DARK, 0.0)
	_clean(b, 0.9, 0.75)
	b.cyl(0, 0.9, 0, 0.06, 0.07, 0.1, BRASS, 12)
	_ring(b, Vector3(0, 1.08, 0), 0.1, 0.022, BRASS, Vector3.RIGHT, Vector3.UP, 18)
	for k in 7:
		b.ball(0.1 + k * 0.07, 1.16 - k * k * 0.012, 0.02 * (k % 2), 0.034, BRASS)


static func _trefoil(b: MB, o: Vector3, r: float) -> void:
	b.m(MB.CARD, 0.4)
	var bs := Basis(Vector3(1, 0, 0), Vector3(0, 0, 1), Vector3(0, -1, 0))
	b.lathe(o, [Vector2(r, 0.0), Vector2(r, 0.006), Vector2(0.001, 0.006)], YELLOW, 22, bs)
	for k in 3:
		var a := TAU * k / 3.0 + PI
		var d := Vector3(sin(a), cos(a), 0)
		var e := Vector3(cos(a), -sin(a), 0)
		var z := Vector3(0, 0, 0.012)
		b.quad(o + z + d * r * 0.26 - e * r * 0.13, o + z + d * r * 0.26 + e * r * 0.13, o + z + d * r * 0.8 + e * r * 0.42, o + z + d * r * 0.8 - e * r * 0.42, Color(0.1, 0.1, 0.1))
	b.lathe(o, [Vector2(r * 0.16, 0.011), Vector2(0.001, 0.012)], Color(0.1, 0.1, 0.1), 14, bs)


static func _jar(b: MB) -> void:
	_clean(b, 0.95)
	b.lathe(Vector3.ZERO, [Vector2(0.001, 0), Vector2(0.33, 0), Vector2(0.36, 0.04), Vector2(0.36, 0.36)], Color(0.33, 0.28, 0.13), 24)
	b.lathe(Vector3.ZERO, [Vector2(0.36, 0.36), Vector2(0.36, 0.58), Vector2(0.3, 0.66)], Color(0.62, 0.7, 0.62), 24)
	_clean(b, 0.5)
	b.lathe(Vector3.ZERO, [Vector2(0.33, 0.64), Vector2(0.33, 0.8), Vector2(0.3, 0.83), Vector2(0.001, 0.83)], YELLOW, 24)
	_trefoil(b, Vector3(0, 0.33, 0.36), 0.2)


static func _grenade(b: MB) -> void:
	_paint(b, 0.5, 0.1)
	var g := Color(0.26, 0.32, 0.19)
	var pts: Array = [Vector2(0.001, 0.0), Vector2(0.17, 0.02)]
	for k in 5:
		var t0 := 0.1 + k * 0.155
		var r0 := 0.355 * sqrt(maxf(0.0, 1.0 - pow((t0 - 0.45) / 0.52, 2.0)))
		var r1 := 0.355 * sqrt(maxf(0.0, 1.0 - pow((t0 + 0.12 - 0.45) / 0.52, 2.0)))
		pts.append_array([Vector2(r0 - 0.04, t0 - 0.025), Vector2(r0, t0), Vector2(r1, t0 + 0.115), Vector2(r1 - 0.04, t0 + 0.13)])
	pts.append_array([Vector2(0.13, 0.9), Vector2(0.001, 0.92)])
	b.lathe(Vector3.ZERO, pts, g, 26)
	for k in 8:              # grooves from pole to pole
		var a := TAU * k / 8.0
		var d := Vector3(cos(a), 0, sin(a))
		var row: Array = []
		for j in 9:
			var y := 0.08 + j * 0.098
			row.append(d * (0.357 * sqrt(maxf(0.02, 1.0 - pow((y - 0.45) / 0.52, 2.0)))) + Vector3(0, y, 0))
		b.pipe(row, 0.016, g.darkened(0.45), 5)
	_paint(b, 0.7, 0.5)
	b.cyl(0, 0.88, 0, 0.11, 0.1, 0.16, IRON.lightened(0.15), 14)
	b.cyl(0, 1.02, 0, 0.065, 0.065, 0.12, STEEL, 12)
	b.pipe([Vector3(0, 1.12, 0), Vector3(0.16, 1.14, 0.02), Vector3(0.33, 1.0, 0.03), Vector3(0.43, 0.7, 0.04), Vector3(0.43, 0.44, 0.04)], 0.04, STEEL, 6)
	_ring(b, Vector3(-0.2, 1.06, 0.06), 0.12, 0.018, SILVER, Vector3(1, 0, 0.3).normalized(), Vector3.UP, 18)


static func _flare(b: MB) -> void:
	_clean(b, 0.5)
	b.lathe(Vector3.ZERO, [Vector2(0.001, 0), Vector2(0.13, 0), Vector2(0.13, 1.0)], Color(0.76, 0.14, 0.1), 20)
	b.m(MB.CARD, 0.4)
	b.lathe(Vector3.ZERO, [Vector2(0.134, 0.32), Vector2(0.134, 0.62)], WHITE, 20)
	b.obox(Vector3(0, 0.47, 0.134), Vector3(0.12, 0.2, 0.01), Vector3.ZERO, Color(0.2, 0.2, 0.2), 0.0)
	_clean(b, 0.5)
	b.lathe(Vector3.ZERO, [Vector2(0.15, 0.98), Vector2(0.15, 1.22), Vector2(0.12, 1.25), Vector2(0.001, 1.25)], Color(0.16, 0.16, 0.17), 20)
	_ring(b, Vector3(0, 1.31, 0), 0.07, 0.016, SILVER, Vector3.RIGHT, Vector3.UP, 14)


static func _cigarettes(b: MB) -> void:
	b.m(MB.CARD, 0.5)
	b.box(0, 0, 0, 0.62, 0.86, 0.24, WHITE, 0.02)
	b.box(0, 0.0, 0, 0.625, 0.5, 0.245, Color(0.62, 0.12, 0.12), 0.02)
	b.obox(Vector3(0, 0.6, 0.124), Vector3(0.34, 0.1, 0.006), Vector3.ZERO, Color(0.15, 0.15, 0.18), 0.0)
	b.obox(Vector3(0, 0.26, 0.126), Vector3(0.24, 0.24, 0.006), Vector3(0, 0, 0.785), GOLD.darkened(0.15), 0.0)
	for q in [[-0.17, 0.26, 0.0], [0.0, 0.16, 0.02], [0.14, 0.34, -0.02]]:
		b.tube(Vector3(q[0], 0.8, q[2]), Vector3(q[0] + 0.02, 0.86 + q[1] * 0.5, q[2]), 0.042, 0.042, WHITE, 12)
		b.tube(Vector3(q[0] + 0.02, 0.86 + q[1] * 0.5, q[2]), Vector3(q[0] + 0.03, 0.96 + q[1], q[2]), 0.043, 0.043, Color(0.8, 0.5, 0.22), 12)


static func _filter(b: MB) -> void:
	_clean(b, 0.45)
	b.xf = Transform3D(Basis.from_euler(Vector3(0.95, 0.35, 0)), Vector3.ZERO)
	b.lathe(Vector3.ZERO, [Vector2(0.001, 0), Vector2(0.4, 0), Vector2(0.44, 0.04), Vector2(0.44, 0.14), Vector2(0.41, 0.16), Vector2(0.44, 0.2), Vector2(0.44, 0.32), Vector2(0.41, 0.34), Vector2(0.44, 0.38), Vector2(0.44, 0.46), Vector2(0.36, 0.52), Vector2(0.2, 0.54)], OLIVE, 26)
	_clean(b, 0.7, 0.5)
	b.lathe(Vector3.ZERO, [Vector2(0.2, 0.53), Vector2(0.2, 0.56), Vector2(0.18, 0.58), Vector2(0.2, 0.6), Vector2(0.18, 0.63), Vector2(0.2, 0.65), Vector2(0.14, 0.66), Vector2(0.13, 0.6), Vector2(0.001, 0.6)], STEEL, 20)
	b.m(MB.CARD, 0.4)
	for k in 5:
		var a := TAU * k / 5.0
		b.cyl(cos(a) * 0.28, 0.505, sin(a) * 0.28, 0.035, 0.035, 0.03, YELLOW, 8)
	b.home()


static func _papers(b: MB, head: Color) -> void:
	_sheet(b, Vector3(0.07, 0.0, 0.04), 0.78, 1.0, -0.16, PAPER.darkened(0.2), 0)
	_sheet(b, Vector3(0.0, 0.022, 0.0), 0.78, 1.0, 0.06, PAPER, 6, head)
	b.m(MB.CARD, 0.3)
	_ring(b, Vector3(0.18, 0.045, 0.3), 0.1, 0.012, Color(0.62, 0.14, 0.2), Vector3.RIGHT, Vector3.BACK, 18)


static func _folder(b: MB) -> void:
	b.m(MB.CARD, 0.35)
	b.rbox(0, 0, 0, 1.5, 0.03, 1.0, 0.0, Color(0.7, 0.55, 0.32), 0.0)
	b.rbox(0.45, 0, -0.54, 0.5, 0.03, 0.12, 0.0, Color(0.7, 0.55, 0.32), 0.0)
	_sheet(b, Vector3(0.05, 0.032, -0.03), 1.36, 0.96, -0.03, PAPER, 0)
	_sheet(b, Vector3(-0.02, 0.052, 0.0), 1.36, 0.94, 0.02, WHITE, 0)
	b.m(MB.CARD, 0.35)
	b.rbox(-0.03, 0.075, 0.05, 1.5, 0.03, 0.94, 0.0, Color(0.76, 0.6, 0.36), 0.0)
	b.rbox(-0.2, 0.106, -0.1, 0.72, 0.004, 0.2, 0.12, Color(0.68, 0.1, 0.1), 0.0)
	b.rbox(-0.2, 0.1065, -0.1, 0.66, 0.0045, 0.14, 0.12, Color(0.76, 0.6, 0.36), 0.0)
	b.rbox(-0.2, 0.107, -0.1, 0.52, 0.005, 0.07, 0.12, Color(0.68, 0.1, 0.1), 0.0)
	for k in 3:
		b.rbox(-0.24, 0.106, 0.18 + k * 0.08, [0.8, 0.66, 0.74][k], 0.004, 0.022, 0.0, Color(0.3, 0.24, 0.16), 0.0)
	b.m(MB.FABRIC)
	b.box(0.52, 0.104, 0.05, 0.035, 0.012, 0.96, Color(0.8, 0.78, 0.7), 0.0)


static func _powder(b: MB) -> void:
	b.m(MB.FABRIC, 0.2)
	b.ellipsoid(Vector3(0, 0.32, 0), Vector3(0.4, 0.36, 0.34), Color(0.6, 0.5, 0.34))
	b.lathe(Vector3(0, 0.56, 0), [Vector2(0.24, 0.0), Vector2(0.11, 0.09), Vector2(0.1, 0.13), Vector2(0.17, 0.24), Vector2(0.19, 0.3)], Color(0.6, 0.5, 0.34), 16)
	_ring(b, Vector3(0, 0.67, 0), 0.115, 0.026, Color(0.36, 0.26, 0.16), Vector3.RIGHT, Vector3.BACK, 16)
	b.m(MB.CARD, 0.3)
	b.obox(Vector3(0, 0.33, 0.345), Vector3(0.3, 0.3, 0.02), Vector3(0, 0, 0.785), Color(0.85, 0.42, 0.1), 0.0)
	b.obox(Vector3(0, 0.33, 0.357), Vector3(0.12, 0.16, 0.012), Vector3.ZERO, Color(0.12, 0.1, 0.1), 0.0)
	b.m(MB.DIRT, 0.4)
	b.ellipsoid(Vector3(0.4, 0.0, 0.34), Vector3(0.27, 0.15, 0.2), Color(0.11, 0.11, 0.12), 0.5, 1.0)


static func _cloth(b: MB) -> void:
	b.m(MB.FABRIC, 0.15)
	var cs := [Color(0.35, 0.38, 0.28), Color(0.55, 0.5, 0.4), Color(0.4, 0.42, 0.48)]
	for k in 3:
		var y := k * 0.22
		b.rbox(0.02 * k, y, 0.0, 1.0 - 0.05 * k, 0.2, 0.74 - 0.03 * k, 0.05 * (k - 1), cs[k], 0.08)
		b.rbox(0.02 * k, y + 0.095, 0.02, 1.005 - 0.05 * k, 0.012, 0.745 - 0.03 * k, 0.05 * (k - 1), cs[k].darkened(0.4), 0.0)


static func _tools(b: MB) -> void:
	# spanner
	_paint(b, 0.8, 0.6)
	b.xf = Transform3D(Basis(Vector3.UP, 0.38), Vector3(-0.1, 0, -0.16))
	b.box(0, 0, 0, 1.2, 0.07, 0.13, SILVER.darkened(0.15), 0.02)
	b.box(0.0, 0.07, 0, 0.8, 0.006, 0.05, STEEL, 0.0)
	_ring(b, Vector3(-0.68, 0.035, 0), 0.13, 0.05, SILVER.darkened(0.15), Vector3.RIGHT, Vector3.BACK, 20)
	_ring(b, Vector3(0.7, 0.035, 0), 0.13, 0.055, SILVER.darkened(0.15), Vector3.RIGHT, Vector3.BACK, 16, 0.75, TAU - 0.75)
	# screwdriver
	b.xf = Transform3D(Basis(Vector3.UP, -0.2), Vector3(0.02, 0.06, 0.18))
	_paint(b, 0.6)
	b.tube(Vector3(-0.78, 0.05, 0), Vector3(-0.3, 0.05, 0), 0.095, 0.08, Color(0.86, 0.62, 0.1), 14)
	for k in 4:
		b.box(-0.54, 0.05 + 0.07 * cos(k * 1.57 + 0.78), 0.085 * sin(k * 1.57 + 0.78), 0.4, 0.02, 0.02, DARK, 0.0)
	_paint(b, 0.85, 0.6)
	b.tube(Vector3(-0.3, 0.05, 0), Vector3(0.66, 0.05, 0), 0.032, 0.032, SILVER, 10)
	b.box(0.7, 0.035, 0, 0.12, 0.03, 0.09, SILVER, 0.0)
	# pliers
	b.xf = Transform3D(Basis(Vector3.UP, 0.1), Vector3(0.42, 0.02, 0.36))
	_paint(b, 0.5)
	b.pipe([Vector3(-0.02, 0.05, 0.0), Vector3(-0.25, 0.05, 0.13), Vector3(-0.6, 0.05, 0.13)], 0.045, RED, 8)
	b.pipe([Vector3(-0.02, 0.05, 0.0), Vector3(-0.25, 0.05, -0.1), Vector3(-0.6, 0.05, -0.08)], 0.045, RED, 8)
	_paint(b, 0.8, 0.6)
	b.cyl(0, 0.0, 0, 0.09, 0.09, 0.1, STEEL, 14)
	b.tbox(0.18, 0.015, 0.0, 0.32, 0.075, 0.15, 0.3, 0.12, STEEL, 0.0, 0.0, 0.01)
	b.home()


static func _relay(b: MB) -> void:
	_paint(b, 0.5, 0.2)
	b.box(0, 0, 0, 0.9, 0.4, 0.68, Color(0.34, 0.38, 0.4), 0.03)
	b.m(MB.CARD, 0.4)
	b.box(-0.14, 0.4, 0.0, 0.5, 0.006, 0.42, Color(0.8, 0.78, 0.7), 0.0)
	b.box(-0.14, 0.406, -0.08, 0.36, 0.004, 0.05, RED, 0.0)
	b.box(-0.14, 0.406, 0.05, 0.4, 0.004, 0.025, IRON, 0.0)
	b.box(-0.14, 0.406, 0.12, 0.3, 0.004, 0.025, IRON, 0.0)
	_paint(b, 0.7, 0.5)
	for k in 5:
		b.box(0.2 + k * 0.055, 0.4, 0.0, 0.025, 0.1, 0.56, STEEL, 0.0)
	for k in 3:
		b.tube(Vector3(-0.28 + k * 0.2, 0.2, 0.34), Vector3(-0.28 + k * 0.2, 0.2, 0.42), 0.06, 0.055, BRASS, 12, DARK)
	_paint(b, 0.6)
	b.ball(0.34, 0.28, 0.345, 0.035, Color(0.3, 1.0, 0.4, 0.72))
	b.ball(0.34, 0.14, 0.345, 0.035, Color(1.0, 0.5, 0.15, 0.72))


static func _fang(b: MB) -> void:
	_clean(b, 0.75)
	var rings: Array = []
	var cols: Array = []
	for i in 12:
		var t := i / 11.0
		var a := t * 1.15
		var o := Vector3(sin(a) * 0.75 - 0.25, 1.25 - cos(a) * 0.95 - t * 0.0, 0)
		o = Vector3(0.45 * (1.0 - cos(a * 1.2)), t * 1.25, 0)
		var r := 0.2 * pow(1.0 - t, 0.62) + 0.006
		var ring: Array = []
		var d := Vector3(0.54 * sin(a * 1.2) * 1.2, 1.25, 0).normalized()
		var s := Vector3(d.y, -d.x, 0)
		for k in 16:
			var e := TAU * k / 16.0
			ring.append(o + (s * cos(e) * 1.0 + Vector3(0, 0, -1) * sin(e) * 0.8) * r)
		rings.append(ring)
	b.loft(rings, Color(0.86, 0.8, 0.64))
	cols.append(0)
	b.m(MB.FABRIC, 0.6)
	b.ellipsoid(Vector3(0.0, 0.03, 0), Vector3(0.24, 0.14, 0.2), Color(0.45, 0.2, 0.15))


static func _cutlery(b: MB) -> void:
	_clean(b, 0.92, 0.8)
	b.xf = Transform3D(Basis(Vector3.UP, 0.32), Vector3(-0.12, 0.0, 0))
	b.tbox(0, 0, 0.36, 0.1, 0.035, 0.7, 0.07, 0.68, SILVER, 0.0, 0.0, 0.012)
	b.tbox(0, 0.0, -0.08, 0.24, 0.035, 0.26, 0.2, 0.24, SILVER, 0.0, 0.0, 0.012)
	for k in 4:
		b.box(-0.09 + k * 0.06, 0.0, -0.36, 0.032, 0.032, 0.36, SILVER, 0.008)
	b.xf = Transform3D(Basis(Vector3.UP, -0.32), Vector3(0.12, 0.04, 0))
	b.tbox(0, 0, 0.3, 0.1, 0.035, 0.8, 0.07, 0.78, SILVER, 0.0, 0.0, 0.012)
	b.ellipsoid(Vector3(0, 0.02, -0.3), Vector3(0.16, 0.05, 0.25), SILVER)
	b.ellipsoid(Vector3(0, 0.055, -0.3), Vector3(0.12, 0.02, 0.2), STEEL)
	b.home()


static func _portrait(b: MB) -> void:
	b.m(MB.CARD, 0.5)
	b.obox(Vector3(0, 1.05, -0.03), Vector3(1.4, 1.74, 0.04), Vector3.ZERO, Color(0.2, 0.15, 0.1), 0.0)
	var bs := Basis(Vector3(1, 0, 0), Vector3(0, 0, 1), Vector3(0, -1, 0))
	b.m(MB.CARD, 0.7)
	b.lathe(Vector3(0, 1.28, 0.0), [Vector2(0.44, 0.0), Vector2(0.44, 0.012), Vector2(0.001, 0.012)], GOLD, 28, bs)
	b.ellipsoid(Vector3(0, 0.52, 0.0), Vector3(0.56, 0.5, 0.05), Color(0.46, 0.1, 0.1))
	b.ellipsoid(Vector3(0, 1.24, 0.03), Vector3(0.21, 0.28, 0.05), Color(0.72, 0.5, 0.34))
	b.ellipsoid(Vector3(0, 1.36, 0.015), Vector3(0.27, 0.27, 0.045), Color(0.2, 0.12, 0.08))
	for s in [-1, 1]:
		b.obox(Vector3(s * 0.08, 1.27, 0.08), Vector3(0.06, 0.02, 0.01), Vector3.ZERO, DARK, 0.0)
	b.obox(Vector3(0, 1.2, 0.082), Vector3(0.025, 0.12, 0.01), Vector3.ZERO, Color(0.5, 0.32, 0.22), 0.0)
	_paint(b, 0.85, 0.7)
	for s in [-1, 1]:
		b.obox(Vector3(s * 0.74, 1.05, 0.02), Vector3(0.2, 2.1, 0.14), Vector3.ZERO, GOLD, 0.04)
		b.obox(Vector3(0, 1.05 + s * 0.95, 0.02), Vector3(1.66, 0.2, 0.15), Vector3.ZERO, GOLD, 0.04)
		b.obox(Vector3(s * 0.625, 1.05, 0.09), Vector3(0.035, 1.72, 0.03), Vector3.ZERO, GOLD.darkened(0.3), 0.0)
		for t in [-1, 1]:
			b.ball(s * 0.74, 1.05 + t * 0.95, 0.1, 0.13, GOLD, 1.0, 0.5)


static func _microscope(b: MB) -> void:
	_paint(b, 0.7, 0.15)
	var c := Color(0.2, 0.22, 0.24)
	b.box(0.0, 0, 0.12, 0.95, 0.14, 1.1, c, 0.05)
	b.box(0.0, 0.14, -0.28, 0.26, 0.5, 0.26, c, 0.04)
	b.pipe([Vector3(0, 0.5, -0.3), Vector3(0, 1.0, -0.42), Vector3(0, 1.42, -0.2), Vector3(0, 1.52, 0.02)], 0.11, c, 12)
	_paint(b, 0.6, 0.3)
	b.box(0, 0.68, 0.16, 0.7, 0.06, 0.6, IRON, 0.02)
	b.m(MB.CARD, 0.9)
	b.box(0, 0.742, 0.2, 0.36, 0.015, 0.16, Color(0.7, 0.85, 0.9), 0.0)
	_paint(b, 0.85, 0.6)
	b.tube(Vector3(0, 1.05, 0.2), Vector3(0, 1.95, -0.12), 0.12, 0.13, SILVER, 16)
	b.tube(Vector3(0, 1.92, -0.11), Vector3(0, 2.14, -0.19), 0.1, 0.115, DARK, 16, Color(0.2, 0.35, 0.45))
	b.tube(Vector3(0, 0.84, 0.275), Vector3(0, 1.06, 0.197), 0.05, 0.1, BRASS, 14)
	b.tube(Vector3(0.1, 0.92, 0.3), Vector3(0.05, 1.08, 0.2), 0.04, 0.07, BRASS, 12)
	for s in [-1, 1]:
		b.tube(Vector3(s * 0.1, 0.5, -0.28), Vector3(s * 0.27, 0.5, -0.28), 0.12, 0.12, STEEL, 18)
	b.m(MB.CARD, 0.95)
	b.ellipsoid(Vector3(0, 0.34, 0.2), Vector3(0.16, 0.16, 0.05), Color(0.8, 0.9, 1.0), 0.0, 1.0, Basis(Vector3(1, 0, 0), -0.6))


static func _records(b: MB) -> void:
	var cs := [Color(0.72, 0.58, 0.36), Color(0.5, 0.6, 0.52), Color(0.76, 0.62, 0.42)]
	for k in 3:
		var y := k * 0.17
		b.m(MB.CARD, 0.3)
		b.rbox(0.03 * (k - 1), y, 0, 1.5, 0.025, 1.0, 0.05 * (k - 1), cs[k], 0.0)
		b.rbox(0.03 * (k - 1), y + 0.025, 0.01, 1.42, 0.1, 0.94, 0.05 * (k - 1), PAPER, 0.0)
		b.rbox(0.03 * (k - 1), y + 0.125, 0, 1.5, 0.025, 1.0, 0.05 * (k - 1), cs[k], 0.0)
	b.box(0.1, 0.492, -0.05, 0.44, 0.005, 0.14, Color(0.16, 0.45, 0.28), 0.0)
	b.box(0.1, 0.492, -0.05, 0.14, 0.0055, 0.44, Color(0.16, 0.45, 0.28), 0.0)
	b.m(MB.FABRIC)
	b.box(-0.45, -0.01, 0.0, 0.05, 0.51, 1.06, Color(0.75, 0.72, 0.62), 0.0)


static func _fuse(b: MB) -> void:
	_clean(b, 0.85)
	b.lathe(Vector3.ZERO, [Vector2(0.2, 0.2), Vector2(0.21, 0.26), Vector2(0.19, 0.5), Vector2(0.21, 0.74), Vector2(0.2, 0.8)], Color(0.82, 0.78, 0.7), 22)
	b.m(MB.CARD, 0.4)
	b.obox(Vector3(0, 0.5, 0.2), Vector3(0.2, 0.22, 0.02), Vector3.ZERO, Color(0.7, 0.12, 0.1), 0.0)
	_clean(b, 0.85, 0.65)
	for s in [0, 1]:
		var y := 0.04 if s == 0 else 0.78
		b.cyl(0, y, 0, 0.235, 0.235, 0.18, BRASS, 22)
	b.box(0, -0.22, 0, 0.2, 0.28, 0.05, COPPER)
	b.box(0, 0.94, 0, 0.2, 0.28, 0.05, COPPER)


static func _power_cell(b: MB) -> void:
	_paint(b, 0.55, 0.15)
	b.box(0, 0, 0, 0.8, 1.62, 0.6, Color(0.24, 0.26, 0.28), 0.05)
	b.box(0, 0.0, 0, 0.84, 0.16, 0.64, DARK, 0.03)
	b.box(0, 1.46, 0, 0.84, 0.16, 0.64, DARK, 0.03)
	for k in 5:
		var y := 0.22 + k * 0.07
		b.obox(Vector3(0, y, 0.302), Vector3(0.7, 0.035, 0.01), Vector3.ZERO, YELLOW if k % 2 == 0 else DARK, 0.0)
	_paint(b, 0.7)
	for k in 4:
		b.obox(Vector3(0, 0.74 + k * 0.17, 0.302), Vector3(0.5, 0.09, 0.02), Vector3.ZERO, Color(0.3, 0.8, 1.0, 0.72) if k < 3 else Color(0.14, 0.25, 0.3), 0.0)
	_paint(b, 0.8, 0.6)
	for s in [-1, 1]:
		b.cyl(s * 0.22, 1.62, 0, 0.09, 0.08, 0.13, BRASS if s < 0 else SILVER, 14)


static func _tags(b: MB) -> void:
	_clean(b, 0.8, 0.6)
	for q in [[0.1, 0.0, 0.06, -0.3], [-0.08, 0.035, 0.16, 0.16]]:
		var t := Transform3D(Basis(Vector3.UP, q[3]), Vector3(q[0], q[1], q[2]))
		b.xf = t
		b.box(0, 0, 0, 0.44, 0.03, 0.56, SILVER, 0.012)
		b.cyl(0, 0, -0.28, 0.22, 0.22, 0.03, SILVER, 22)
		b.cyl(0, 0, 0.28, 0.22, 0.22, 0.03, SILVER, 22)
		for k in 4:
			b.box(0, 0.03, -0.12 + k * 0.13, [0.3, 0.24, 0.32, 0.18][k], 0.006, 0.04, IRON, 0.0)
		b.cyl(0, 0.028, -0.4, 0.04, 0.04, 0.006, DARK, 10)
	b.home()
	for k in 22:
		var a := PI * k / 21.0
		b.ball(-0.02 + cos(a) * 0.3, 0.06, -0.3 - sin(a) * 0.52, 0.03, SILVER)


static func _tissue(b: MB) -> void:
	_clean(b, 0.85)
	b.ellipsoid(Vector3(0, 0.26, 0), Vector3(0.46, 0.27, 0.36), FLESH)
	b.ellipsoid(Vector3(0.22, 0.4, 0.08), Vector3(0.26, 0.2, 0.22), FLESH.lightened(0.1))
	b.ellipsoid(Vector3(-0.24, 0.38, -0.04), Vector3(0.24, 0.2, 0.24), FLESH.darkened(0.2))
	b.ellipsoid(Vector3(0.0, 0.2, 0.28), Vector3(0.3, 0.16, 0.16), Color(0.62, 0.3, 0.24))
	for q in [[0.1, 0.55, 0.16, 0.07], [-0.1, 0.52, 0.14, 0.05], [0.3, 0.46, 0.24, 0.05], [-0.3, 0.5, 0.12, 0.06], [0.05, 0.36, 0.4, 0.05], [-0.18, 0.32, 0.36, 0.04]]:
		b.ball(q[0], q[1], q[2], q[3], Color(0.78, 0.68, 0.4))
	b.pipe([Vector3(-0.4, 0.2, 0.2), Vector3(-0.5, 0.1, 0.34), Vector3(-0.42, 0.04, 0.5)], 0.04, FLESH.darkened(0.3), 7)


static func _gland(b: MB) -> void:
	_clean(b, 0.9)
	var c := Color(0.46, 0.2, 0.42)
	b.ellipsoid(Vector3(0, 0.34, 0), Vector3(0.36, 0.36, 0.32), c)
	b.ellipsoid(Vector3(0.1, 0.66, 0), Vector3(0.2, 0.24, 0.18), c.lightened(0.08))
	b.pipe([Vector3(0.12, 0.82, 0), Vector3(0.18, 1.0, 0), Vector3(0.36, 1.08, 0.04)], 0.06, c.darkened(0.25), 9)
	b.pipe([Vector3(0.04, 0.82, 0), Vector3(-0.08, 0.98, 0.02), Vector3(-0.26, 0.98, 0.04)], 0.05, c.darkened(0.25), 9)
	for q in [[0.1, 0.4, 0.31, 0.07], [-0.16, 0.3, 0.28, 0.055], [0.0, 0.18, 0.28, 0.05], [0.24, 0.24, 0.22, 0.045]]:
		b.ball(q[0], q[1], q[2], q[3], Color(0.85, 0.5, 1.0, 0.72))


static func _heart(b: MB) -> void:
	_clean(b, 0.85)
	var c := Color(0.48, 0.09, 0.09)
	b.ellipsoid(Vector3(0.0, 0.72, 0), Vector3(0.66, 0.78, 0.52), c, 0.0, 1.0, Basis(Vector3(0, 0, 1), 0.35))
	b.ellipsoid(Vector3(-0.34, 1.08, 0.02), Vector3(0.42, 0.42, 0.4), c.darkened(0.15))
	b.ellipsoid(Vector3(0.34, 1.16, 0.0), Vector3(0.4, 0.38, 0.38), c.lightened(0.06))
	b.pipe([Vector3(0.0, 1.2, 0), Vector3(0.02, 1.6, 0), Vector3(0.26, 1.86, 0), Vector3(0.56, 1.74, 0)], 0.15, Color(0.62, 0.2, 0.16), 12)
	b.pipe([Vector3(-0.3, 1.3, 0.05), Vector3(-0.36, 1.66, 0.05), Vector3(-0.56, 1.8, 0.06)], 0.12, Color(0.26, 0.16, 0.3), 12)
	b.pipe([Vector3(0.16, 1.2, -0.1), Vector3(0.1, 1.7, -0.1), Vector3(-0.12, 2.0, -0.08)], 0.1, Color(0.55, 0.16, 0.14), 10)
	for q in [[Vector3(-0.3, 1.1, 0.4), Vector3(-0.14, 0.8, 0.53), Vector3(0.0, 0.46, 0.5), Vector3(0.1, 0.2, 0.36)], [Vector3(-0.14, 0.8, 0.53), Vector3(-0.36, 0.6, 0.45), Vector3(-0.42, 0.44, 0.36)], [Vector3(0.3, 1.1, 0.36), Vector3(0.3, 0.8, 0.46), Vector3(0.36, 0.6, 0.38)]]:
		b.pipe(q, 0.028, Color(0.24, 0.1, 0.2), 6)
	b.ellipsoid(Vector3(0.16, 1.02, 0.3), Vector3(0.3, 0.14, 0.16), Color(0.82, 0.64, 0.34))


static func _map(b: MB) -> void:
	b.m(MB.CARD, 0.35)
	for k in 4:
		var x0 := -0.8 + k * 0.4
		var y0 := 0.16 * (k % 2)
		var y1 := 0.16 * ((k + 1) % 2)
		var c := Color(0.72, 0.74, 0.58) if k % 2 == 0 else Color(0.66, 0.68, 0.53)
		b.hexa([Vector3(x0, y0, -0.5), Vector3(x0 + 0.4, y1, -0.5), Vector3(x0 + 0.4, y1, 0.5), Vector3(x0, y0, 0.5),
			Vector3(x0, y0 + 0.015, -0.5), Vector3(x0 + 0.4, y1 + 0.015, -0.5), Vector3(x0 + 0.4, y1 + 0.015, 0.5), Vector3(x0, y0 + 0.015, 0.5)], c, 0.0)
	var h := func(x: float) -> float:
		var t := (x + 0.8) / 0.4
		return 0.02 + 0.16 * absf(fmod(t + 1.0, 2.0) - 1.0)
	for q in [[RED, 0.03, [[-0.78, 0.3], [-0.5, 0.1], [-0.2, 0.16], [0.1, -0.1], [0.4, -0.06], [0.78, -0.34]]],
		[Color(0.2, 0.4, 0.62), 0.035, [[-0.78, -0.3], [-0.4, -0.2], [0.0, -0.36], [0.3, -0.2], [0.5, 0.2], [0.78, 0.3]]],
		[Color(0.25, 0.25, 0.25), 0.016, [[-0.3, 0.48], [-0.2, 0.16], [-0.1, -0.1], [0.1, -0.48]]]]:
		var pts: Array = q[2]
		for i in pts.size() - 1:
			for j in 4:
				var a := Vector2(pts[i][0], pts[i][1]).lerp(Vector2(pts[i + 1][0], pts[i + 1][1]), j / 4.0)
				var e := Vector2(pts[i][0], pts[i][1]).lerp(Vector2(pts[i + 1][0], pts[i + 1][1]), (j + 1) / 4.0)
				b.rod(Vector3(a.x, h.call(a.x), a.y), Vector3(e.x, h.call(e.x), e.y), q[1], q[0], 0.008)
	for q in [[-0.5, 0.1], [0.1, -0.1], [0.4, -0.06]]:
		b.cyl(q[0], h.call(q[0]) - 0.01, q[1], 0.05, 0.05, 0.03, DARK, 12)


static func _disk(b: MB) -> void:
	_paint(b, 0.7, 0.4)
	b.box(0, 0, 0, 0.82, 0.2, 1.1, Color(0.36, 0.38, 0.41), 0.03)
	b.m(MB.CARD, 0.5)
	b.box(0, 0.2, 0.08, 0.66, 0.006, 0.6, WHITE, 0.0)
	b.box(0, 0.207, -0.12, 0.66, 0.004, 0.14, Color(0.1, 0.3, 0.52), 0.0)
	for k in 3:
		b.box(-0.06, 0.207, 0.06 + k * 0.1, [0.5, 0.38, 0.44][k], 0.004, 0.028, IRON, 0.0)
	_paint(b, 0.8, 0.6)
	for q in [[-0.34, -0.47], [0.34, -0.47], [-0.34, 0.47], [0.34, 0.47]]:
		b.cyl(q[0], 0.2, q[1], 0.035, 0.035, 0.015, SILVER, 10)
	_paint(b, 0.4)
	b.box(0, 0.05, 0.55, 0.5, 0.1, 0.06, DARK, 0.01)
	b.ball(0.32, 0.1, 0.555, 0.03, Color(0.3, 0.7, 1.0, 0.72))


static func _key(b: MB, tag: Color, metal: Color, s: float) -> void:
	_paint(b, 0.8, 0.6)
	_ring(b, Vector3(0, 0.05, -0.46), 0.17 * s, 0.045 * s, metal, Vector3.RIGHT, Vector3.BACK, 22)
	b.tube(Vector3(0, 0.05, -0.3), Vector3(0, 0.05, 0.62), 0.045 * s, 0.04 * s, metal, 12)
	b.lathe(Vector3(0, 0.05, -0.2), [Vector2(0.075 * s, -0.03), Vector2(0.075 * s, 0.03)], metal, 14, Basis(Vector3(1, 0, 0), PI * 0.5))
	for q in [[0.36, 0.17], [0.47, 0.12], [0.57, 0.19]]:
		b.box(q[1] * 0.5 * s, 0.025, q[0], q[1] * s, 0.05, 0.06, metal, 0.008)
	# paper tag on a wire ring
	_ring(b, Vector3(-0.15, 0.04, -0.62), 0.13, 0.014, SILVER, Vector3.RIGHT, Vector3.BACK, 18)
	b.m(MB.CARD, 0.45)
	b.rbox(-0.42, 0.0, -0.42, 0.34, 0.04, 0.5, -0.5, tag, 0.015)
	b.rbox(-0.43, 0.04, -0.39, 0.24, 0.006, 0.22, -0.5, WHITE, 0.0)


static func _card(b: MB) -> void:
	b.m(MB.CARD, 0.7)
	b.box(0, 0, 0, 0.72, 0.03, 1.06, WHITE, 0.01)
	b.box(0, 0.03, -0.42, 0.72, 0.004, 0.2, Color(0.1, 0.3, 0.52), 0.0)
	b.box(-0.14, 0.03, -0.12, 0.32, 0.004, 0.34, Color(0.55, 0.62, 0.68), 0.0)
	b.cyl(-0.14, 0.033, -0.17, 0.08, 0.08, 0.006, Color(0.75, 0.55, 0.42), 16)
	b.box(-0.14, 0.034, -0.01, 0.24, 0.006, 0.12, Color(0.85, 0.85, 0.85), 0.0)
	for k in 3:
		b.box(0.2, 0.03, -0.22 + k * 0.09, 0.2, 0.004, 0.03, IRON, 0.0)
	b.box(0, 0.03, 0.28, 0.72, 0.004, 0.13, DARK, 0.0)
	b.box(-0.06, 0.03, 0.43, 0.5, 0.004, 0.04, IRON, 0.0)
	_paint(b, 0.8, 0.6)
	b.box(0, 0.02, -0.58, 0.16, 0.03, 0.16, SILVER)
	b.m(MB.FABRIC)
	b.pipe([Vector3(-0.02, 0.04, -0.64), Vector3(-0.2, 0.05, -0.78), Vector3(0.1, 0.05, -0.9), Vector3(0.42, 0.05, -0.72), Vector3(0.6, 0.04, -0.4)], 0.035, Color(0.16, 0.35, 0.6), 6)


# ------------------------------------------------------------------ worn gear
static func _strap(b: MB, pts: Array, w: float, th: float, col: Color) -> void:
	for i in pts.size() - 1:
		b.rod(pts[i], pts[i + 1], w, col, th)


## kind 0: thin cover vest, 1: heavy with collar and shoulder guards, 2: plate carrier.
static func _vest(b: MB, c: Color, kind: int) -> void:
	b.m(MB.FABRIC, 0.2)
	b.bevel = 0.06
	var fat := [0.2, 0.34, 0.28][kind] as float
	# back first, then the front panel
	b.hexa([Vector3(-0.86, 0, -0.5), Vector3(0.86, 0, -0.5), Vector3(0.86, 0, -0.5 + fat), Vector3(-0.86, 0, -0.5 + fat),
		Vector3(-0.72, 2.05, -0.5), Vector3(0.72, 2.05, -0.5), Vector3(0.72, 2.05, -0.5 + fat), Vector3(-0.72, 2.05, -0.5 + fat)], c.darkened(0.35))
	for s in [-1, 1]:
		b.hexa([Vector3(s * 0.98, 0.12, -0.45), Vector3(s * 0.8, 0.12, -0.45), Vector3(s * 0.8, 0.12, 0.4), Vector3(s * 0.98, 0.12, 0.4),
			Vector3(s * 0.94, 1.02, -0.45), Vector3(s * 0.76, 1.02, -0.45), Vector3(s * 0.76, 1.02, 0.4), Vector3(s * 0.94, 1.02, 0.4)], c.darkened(0.18))
		# shoulders
		_strap(b, [Vector3(s * 0.5, 1.8, 0.36), Vector3(s * 0.5, 2.22, 0.16), Vector3(s * 0.5, 2.26, -0.16), Vector3(s * 0.5, 2.0, -0.4)], 0.34 if kind != 2 else 0.26, 0.12 + fat * 0.2, c.darkened(0.06))
	b.hexa([Vector3(-0.84, 0.0, 0.3), Vector3(0.84, 0.0, 0.3), Vector3(0.84, 0.0, 0.3 + fat), Vector3(-0.84, 0.0, 0.3 + fat),
		Vector3(-0.8, 1.3, 0.3), Vector3(0.8, 1.3, 0.3), Vector3(0.8, 1.3, 0.3 + fat), Vector3(-0.8, 1.3, 0.3 + fat)], c)
	b.hexa([Vector3(-0.8, 1.28, 0.3), Vector3(0.8, 1.28, 0.3), Vector3(0.8, 1.28, 0.3 + fat), Vector3(-0.8, 1.28, 0.3 + fat),
		Vector3(-0.62, 1.94, 0.26), Vector3(0.62, 1.94, 0.26), Vector3(0.62, 1.94, 0.22 + fat), Vector3(-0.62, 1.94, 0.22 + fat)], c.lightened(0.02))
	b.bevel = 0.035
	var z := 0.3 + fat
	if kind == 0:
		b.box(0, 0.1, z - 0.02, 0.05, 1.75, 0.04, DARK, 0.0)
		b.box(-0.42, 1.2, z - 0.02, 0.4, 0.34, 0.1, c.darkened(0.12))
		for s in [-1, 1]:
			b.box(s * 0.44, 0.18, z - 0.02, 0.56, 0.5, 0.12, c.darkened(0.08))
			b.box(s * 0.44, 0.58, z - 0.02, 0.58, 0.14, 0.15, c.darkened(0.16))
	elif kind == 1:
		# collar, shoulder guards, groin plate, big pouches
		for s in [-1, 1]:
			_strap(b, [Vector3(s * 0.12, 1.96, 0.42), Vector3(s * 0.42, 2.12, 0.22), Vector3(s * 0.44, 2.2, -0.2)], 0.12, 0.34, c.darkened(0.1))
			b.hexa([Vector3(s * 1.26, 1.22, -0.24), Vector3(s * 1.1, 1.22, -0.24), Vector3(s * 1.1, 1.22, 0.36), Vector3(s * 1.26, 1.22, 0.36),
				Vector3(s * 1.0, 2.1, -0.24), Vector3(s * 0.7, 2.14, -0.24), Vector3(s * 0.7, 2.14, 0.36), Vector3(s * 1.0, 2.1, 0.36)], c.darkened(0.06), 0.05)
		b.hexa([Vector3(-0.3, -0.62, z - 0.22), Vector3(0.3, -0.62, z - 0.22), Vector3(0.3, -0.62, z - 0.08), Vector3(-0.3, -0.62, z - 0.08),
			Vector3(-0.46, 0.04, z - 0.2), Vector3(0.46, 0.04, z - 0.2), Vector3(0.46, 0.04, z - 0.02), Vector3(-0.46, 0.04, z - 0.02)], c.darkened(0.08), 0.05)
		for k in 3:
			b.box(-0.52 + k * 0.52, 0.2, z - 0.02, 0.44, 0.62, 0.2, c.darkened(0.12))
			b.box(-0.52 + k * 0.52, 0.7, z - 0.02, 0.46, 0.18, 0.23, c.darkened(0.22))
		b.box(0.0, 1.24, z - 0.02, 1.1, 0.36, 0.08, c.darkened(0.1))
	else:
		for k in 4:
			b.box(0, 1.1 + k * 0.17, z - 0.02, 1.2 - k * 0.06, 0.08, 0.05, c.darkened(0.2), 0.01)
		for k in 3:
			b.box(-0.5 + k * 0.5, 0.14, z - 0.02, 0.42, 0.78, 0.2, c.darkened(0.06))
			b.box(-0.5 + k * 0.5, 0.2, z + 0.175, 0.3, 0.06, 0.02, c.darkened(0.3), 0.0)
			_paint(b, 0.5, 0.3)
			b.box(-0.5 + k * 0.5, 0.86, z + 0.02, 0.3, 0.18, 0.12, IRON)
			b.m(MB.FABRIC, 0.2)
		b.box(0.52, 1.5, z, 0.2, 0.36, 0.14, DARK)
		b.tube(Vector3(0.58, 1.84, z + 0.06), Vector3(0.58, 2.3, z + 0.02), 0.02, 0.012, DARK, 6)
	_paint(b, 0.7, 0.4)
	for s in [-1, 1]:
		b.box(s * 0.5, 1.72, z - 0.02, 0.2, 0.12, 0.07, IRON, 0.02)
	b.bevel = 0.02


static func _hazmat(b: MB) -> void:
	b.m(MB.FABRIC, 0.35)
	b.bevel = 0.06
	var c := Color(0.8, 0.78, 0.66)
	b.hexa([Vector3(-0.62, 0, -0.3), Vector3(0.62, 0, -0.3), Vector3(0.62, 0, 0.3), Vector3(-0.62, 0, 0.3),
		Vector3(-0.7, 1.5, -0.3), Vector3(0.7, 1.5, -0.3), Vector3(0.7, 1.5, 0.3), Vector3(-0.7, 1.5, 0.3)], c)
	for s in [-1, 1]:
		b.tube(Vector3(s * 0.62, 1.36, 0.0), Vector3(s * 1.06, 0.6, 0.12), 0.23, 0.2, c.darkened(0.04), 14)
		b.tube(Vector3(s * 1.06, 0.6, 0.12), Vector3(s * 0.96, 0.04, 0.3), 0.2, 0.17, c.darkened(0.04), 14)
		b.m(MB.RUBBER, 0.6)
		b.ellipsoid(Vector3(s * 0.95, -0.1, 0.34), Vector3(0.17, 0.2, 0.15), Color(0.16, 0.17, 0.18))
		b.m(MB.FABRIC, 0.35)
	b.ellipsoid(Vector3(0, 1.94, 0.02), Vector3(0.48, 0.54, 0.46), c.lightened(0.03))
	b.m(MB.RUBBER, 0.6)
	b.ellipsoid(Vector3(0, 1.94, 0.26), Vector3(0.34, 0.38, 0.28), Color(0.15, 0.16, 0.17))
	_paint(b, 0.98)
	for s in [-1, 1]:
		b.ellipsoid(Vector3(s * 0.14, 2.02, 0.46), Vector3(0.12, 0.12, 0.08), Color(0.3, 0.5, 0.55))
	_paint(b, 0.5)
	b.tube(Vector3(0, 1.72, 0.48), Vector3(0, 1.64, 0.66), 0.13, 0.13, OLIVE, 16)
	b.m(MB.CARD, 0.5)
	b.box(0, 0.1, 0.29, 0.05, 1.34, 0.03, Color(0.5, 0.48, 0.4), 0.0)
	for s in [-1, 1]:
		b.box(s * 0.36, 0.0, 0.29, 0.12, 1.5, 0.03, Color(0.85, 0.5, 0.1), 0.0)
	_trefoil(b, Vector3(-0.3, 1.1, 0.325), 0.19)
	b.m(MB.FABRIC, 0.3)
	b.box(0, 0.3, 0, 1.3, 0.14, 0.66, Color(0.3, 0.31, 0.28), 0.03)
	b.bevel = 0.02


static func _bag(b: MB, c: Color, big: bool) -> void:
	b.m(MB.FABRIC, 0.2)
	b.bevel = 0.14
	if not big:
		b.hexa([Vector3(-0.82, 0, -0.42), Vector3(0.82, 0, -0.42), Vector3(0.82, 0, 0.42), Vector3(-0.82, 0, 0.42),
			Vector3(-0.7, 1.66, -0.4), Vector3(0.7, 1.66, -0.4), Vector3(0.7, 1.66, 0.3), Vector3(-0.7, 1.66, 0.3)], c, 0.14)
		b.hexa([Vector3(-0.76, 1.16, -0.36), Vector3(0.76, 1.16, -0.36), Vector3(0.8, 1.02, 0.5), Vector3(-0.8, 1.02, 0.5),
			Vector3(-0.68, 1.8, -0.36), Vector3(0.68, 1.8, -0.36), Vector3(0.7, 1.68, 0.4), Vector3(-0.7, 1.68, 0.4)], c.darkened(0.12), 0.1)
		b.box(0, 0.14, 0.4, 1.0, 0.72, 0.26, c.darkened(0.08), 0.08)
		for s in [-1, 1]:
			b.box(s * 0.9, 0.2, 0.0, 0.22, 0.7, 0.5, c.darkened(0.16), 0.07)
	else:
		b.hexa([Vector3(-0.92, 0.3, -0.5), Vector3(0.92, 0.3, -0.5), Vector3(0.92, 0.3, 0.5), Vector3(-0.92, 0.3, 0.5),
			Vector3(-0.84, 2.6, -0.48), Vector3(0.84, 2.6, -0.48), Vector3(0.84, 2.6, 0.4), Vector3(-0.84, 2.6, 0.4)], c, 0.16)
		b.box(0, 2.5, -0.02, 1.86, 0.5, 1.16, c.darkened(0.14), 0.14)
		b.box(0, 0.62, 0.48, 1.24, 1.2, 0.34, c.darkened(0.07), 0.1)
		b.box(0, 1.34, 0.8, 1.1, 0.06, 0.03, DARK, 0.0)
		for s in [-1, 1]:
			b.box(s * 1.04, 0.5, 0.0, 0.3, 1.2, 0.62, c.darkened(0.16), 0.1)
			b.m(MB.PAINT, 0.6, 0.3)
			if s > 0:
				b.cyl(1.06, 1.6, 0.0, 0.14, 0.14, 0.5, Color(0.5, 0.55, 0.5), 14, STEEL)
			b.m(MB.FABRIC, 0.2)
		# rolled mat underneath
		b.tube(Vector3(-1.1, 0.16, 0.12), Vector3(1.1, 0.16, 0.12), 0.27, 0.27, Color(0.5, 0.42, 0.28), 18, Color(0.36, 0.3, 0.2))
	b.bevel = 0.02
	b.m(MB.FABRIC, 0.2)
	var st := Color(0.2, 0.17, 0.12) if not big else Color(0.14, 0.15, 0.15)
	var top := 1.1 if not big else 2.56
	for s in [-1, 1]:
		var x: float = s * (0.44 if not big else 0.52)
		b.box(x, 0.1 if not big else 0.3, 0.53 if not big else 0.68, 0.1, top - (0.0 if not big else 0.3), 0.03 if not big else 0.18, st, 0.0)
		_paint(b, 0.75, 0.5)
		b.box(x, 0.94 if not big else 1.98, 0.555 if not big else 0.84, 0.17, 0.14, 0.04, BRASS if not big else STEEL)
		b.m(MB.FABRIC, 0.2)
		if big:
			b.box(s * 0.5, -0.12, 0.3, 0.1, 0.56, 0.16, st, 0.0)
	_ring(b, Vector3(0, 1.82 if not big else 3.02, -0.3), 0.17, 0.04, st, Vector3.RIGHT, Vector3.UP, 14, 0.0, PI)


# ------------------------------------------------------------------ what goes onto a gun
static func _mod(b: MB, id: String) -> void:
	var d := Items.get_def(id)
	if d.get("type", "") != "mod":
		return
	var g := Guns3D.Gun.new()
	g.sight = Vector3.ZERO
	g.rail = Vector3.ZERO
	g.muz = Vector3.ZERO
	var m := g.main
	match id:
		"stock_tac":
			Guns3D._tac_stock(g)
		"mag_kr45":
			Guns3D._curved(m, Vector3.ZERO, 8, Guns3D.ST.lightened(0.08), 0.1)
		"mag_kr5_45":
			Guns3D._curved(m, Vector3.ZERO, 8, Guns3D.PLUM.lightened(0.05), 0.07, 0.1, 0.024, 0.05)
		"mag_vk30":
			Guns3D._curved(m, Vector3.ZERO, 5, Guns3D.BLK.lightened(0.1), 0.06, 0.1, 0.028, 0.058)
		"mag_dr20":
			Guns3D._curved(m, Vector3.ZERO, 4, Guns3D.ST.lightened(0.1), 0.03, 0.05, 0.03, 0.074)
		"mag_mr10":
			Guns3D._curved(m, Vector3.ZERO, 3, Guns3D.ST.lightened(0.1), 0.04, 0.08, 0.028, 0.078)
		"mag_pm12":
			Guns3D._curved(m, Vector3.ZERO, 4, Guns3D.ST.lightened(0.12), 0.0, 0.2, 0.022, 0.034)
		"mag_vsk50":
			Guns3D._drum(m, Vector3.ZERO, 0.06, 0.05, Guns3D.BLK.lightened(0.1))
		"mag_bk71":
			Guns3D._drum(m, Vector3.ZERO, 0.075, 0.045, Guns3D.ST.lightened(0.06))
		"mag_tube":
			Guns3D._steel(m)
			m.tube(Vector3(0, 0, -0.14), Vector3(0, 0, 0.14), 0.016, 0.016, Guns3D.ST.lightened(0.1), 16, DARK)
			m.tube(Vector3(0, 0, 0.1), Vector3(0, 0, 0.16), 0.0185, 0.0185, Guns3D.STL, 16)
			for k in 4:
				m.tube(Vector3(0, 0, -0.1 + k * 0.05), Vector3(0, 0, -0.094 + k * 0.05), 0.0172, 0.0172, Guns3D.ST, 16)
		"load_rv":
			Guns3D._steel(m, 0.6)
			m.cyl(0, 0.0, 0, 0.03, 0.03, 0.012, DARK.lightened(0.06), 22)
			m.cyl(0, 0.012, 0, 0.011, 0.009, 0.02, STEEL, 12)
			var q := MB.new()
			for k in 6:
				_round(q, Vector3(cos(TAU * k / 6.0), 0, sin(TAU * k / 6.0)) * 0.42, 0.175, 0.62, 0.172, 0.26, BRASS, Color(0.5, 0.5, 0.52))
			m.add(q, Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * 0.05), Vector3(0, 0.012, 0)))
		_:
			Guns3D._fit(g, "toz12" if id == "muz_choke" else "kr7", {d.get("slot", ""): id})
	b.add(m, Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * 6.0), Vector3.ZERO))
