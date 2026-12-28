class_name Wires3D
extends Node3D
## Overhead lines: poles with cross-arms and transformer drums, the tangle of wires between them, what hangs down loose,
## and the few damaged spots that throw sparks now and then (a burst of sparks, a bluish flash, a wisp of smoke, a
## crackle: Sfx.play, which nobody in the game listens to).
## Poles stand where something thin and solid stands in the rules already: the lamps of the streets' southern and eastern
## sides, the power poles of the town, some trees along the forest road, the poles with the camp's strings of lights.
## The wires to the houses belong to the houses (Houses3D._drops): they go away with the roof.

const TOP := 6.85                     # upper cross-arm (m)
const ARM2 := 6.25                    # lower one
const CORD := 5.62                    # the bundle of black cables
const CHUNK := 48
const SPOTS := {"town": 5, "hub": 3}  # damaged spots per map (others 4)
const REST := Vector2(4.0, 15.0)      # s between two bursts; half of it in rain, a little more while the mains are off
const DARK := Color(0.1, 0.1, 0.105)
const WOOD := Color(0.4, 0.35, 0.29)
const STEEL := Color(0.3, 0.31, 0.32)
const CHINA := Color(0.62, 0.61, 0.56)


class Pole:
	var xf := Transform3D.IDENTITY      # foot; +z looks to the street, the line runs along x
	var kind := "wood"                  # wood, conc, drum (with a transformer), old (forest), lit (camp: has its own model)
	var lamp := false
	var line := -1
	var drops := 0                      # wires to houses

	func at(x: float, y: float, z: float) -> Vector3:
		return xf * Vector3(x, y if kind != "lit" else minf(y, 3.3), z if kind != "lit" else z * 0.3)

	func foot() -> Vector3:
		return xf.origin


## A damaged place: sparks fly from p and fall to the height floor_.
class Spot:
	var p := Vector3.ZERO
	var floor_ := 0.02
	var wait := 3.0
	var pulses: Array = []              # moments (s from now) at which it flashes
	var smoke := 0.0


var view: View3D
var map: MapData
var rng := RandomNumberGenerator.new()
var poles: Array = []
var hot: Array = []                     # [place, height below it]: where it could spark
var spots: Array = []
var sparks: Array = []                  # [place, speed, age, life, floor, size]
var puffs: Array = []                   # [place, age, life, turn]
var glow: Fx3D.Sheet
var smoke: Fx3D.Sheet
var flash: Array = []                   # [OmniLight3D, strength]
var meshes := {}
var chunks := {}                        # Vector2i -> [MB, Paper3D]


# ================================================================== where the poles stand
## Reads the map and says which of its thin posts carry the lines. Marks them (pr.util), so that nobody else draws them.
static func plan(m: MapData) -> Array:
	var g := RandomNumberGenerator.new()
	g.seed = hash(["poles", Houses3D.region_of(m), m.zone_name, 0 if Houses3D.region_of(m) == "hub" else int(Game.raid_seed)])
	var out: Array = []
	match Houses3D.region_of(m):
		"town": _plan_town(m, g, out)
		"hub":
			for pr in m.props:
				if pr.kind == "model" and pr.m == "litpole":
					var p := Pole.new()
					p.kind = "lit"
					p.xf.origin = View3D.to3(pr.pos)
					out.append(p)
		_: _plan_road(m, g, out)
	return out


static func _plan_town(m: MapData, g: RandomNumberGenerator, out: Array) -> void:
	var rows := {}
	for pr in m.props:
		if pr.kind != "model":
			continue
		if pr.m == "lamp" and int(pr.rot) in [2, 3]:
			rows.get_or_add([int(pr.rot), int(pr.pos.y if pr.rot == 2 else pr.pos.x) / 16], []).append(pr)
		elif pr.m == "pole":
			rows.get_or_add([4, int(pr.pos.y) / 16], []).append(pr)
	var line := 0
	for key in rows:
		var l: Array = rows[key]
		if l.size() < 3 and key[0] != 4:
			continue
		l.sort_custom(func(a, b): return a.pos.x + a.pos.y < b.pos.x + b.pos.y)
		var main: bool = g.randf() < 0.5
		var n := g.randi() % 3
		for pr in l:
			var p := Pole.new()
			p.lamp = pr.m == "lamp"
			p.kind = "drum" if n % 4 == 1 else ("conc" if main != (g.randf() < 0.2) else "wood")
			p.line = line
			var lean := Basis(Vector3(g.randf_range(-1, 1), 0, g.randf_range(-1, 1)).normalized(), deg_to_rad(g.randf_range(0.0, 2.4)))
			p.xf = Transform3D(lean * Basis(Vector3.UP, int(pr.rot) * PI * 0.5), View3D.to3(pr.pos))
			pr["util"] = true
			out.append(p)
			n += 1
		line += 1


## Along the forest road: some of the trees that stand beside it are poles in truth.
static func _plan_road(m: MapData, g: RandomNumberGenerator, out: Array) -> void:
	if m.roads.is_empty():
		return
	var road: Array = m.roads[0]
	var near: Array = [[], []]
	for pr in m.props:
		if pr.kind != "tree":
			continue
		var s := 0.0
		var best: Array = [1e9, 0.0, 0, Vector2.RIGHT]
		for i in road.size() - 1:
			var q := Geometry2D.get_closest_point_to_segment(pr.pos, road[i], road[i + 1])
			var d: float = q.distance_to(pr.pos)
			if d < best[0]:
				var dir: Vector2 = (road[i + 1] - road[i]).normalized()
				best = [d, s + road[i].distance_to(q), 0 if dir.cross(pr.pos - q) > 0.0 else 1, dir]
			s += road[i].distance_to(road[i + 1])
		if best[0] < 100.0:
			near[best[2]].append([best[1], best[0], pr, best[3]])
	# the side that has more of them
	var side := 0 if near[0].size() >= near[1].size() else 1
	var l: Array = near[side]
	l.sort_custom(func(a, b): return a[0] < b[0])
	var last := -1e9
	for i in l.size():
		if l[i][0] - last < 15.0 * 16.0:
			continue
		# of those that follow, the one nearest to the road
		var k := i
		for j in range(i, l.size()):
			if l[j][0] - last > 25.0 * 16.0 and j > i:
				break
			if l[j][1] < l[k][1]:
				k = j
		if l[k][0] - last < 15.0 * 16.0:
			continue
		last = l[k][0]
		var pr: Dictionary = l[k][2]
		var dir: Vector2 = l[k][3]
		var to := dir.orthogonal() * (1.0 if side == 1 else -1.0)
		if to.dot(_to_road(road, pr.pos)) < 0.0:
			to = -to
		var p := Pole.new()
		p.kind = "old"
		p.line = 0
		var lean := Basis(Vector3(g.randf_range(-1, 1), 0, g.randf_range(-1, 1)).normalized(), deg_to_rad(g.randf_range(0.5, 5.0)))
		p.xf = Transform3D(lean * Basis(Vector3.UP, atan2(to.x, to.y)), View3D.to3(pr.pos))
		pr["util"] = true
		out.append(p)


static func _to_road(road: Array, p: Vector2) -> Vector2:
	var best := Vector2.ZERO
	var bd := INF
	for i in road.size() - 1:
		var q := Geometry2D.get_closest_point_to_segment(p, road[i], road[i + 1])
		if q.distance_to(p) < bd:
			bd = q.distance_to(p)
			best = q - p
	return best


# ================================================================== wires
## One wire from p to q that sags by s metres: a four-sided tube whose rings are shared.
static func wire(b: MB, p: Vector3, q: Vector3, s: float, r := 0.011, col := DARK) -> void:
	var d := q - p
	if d.length() < 0.05:
		return
	var n := clampi(int(d.length() / 1.7), 2, 14)
	var pts: Array = []
	for i in n + 1:
		var t := float(i) / n
		pts.append(p + d * t - Vector3(0, 4.0 * s * t * (1.0 - t), 0))
	line(b, pts, r, col)


static func line(b: MB, pts: Array, r := 0.011, col := DARK) -> void:
	var i0 := b.v.size()
	var n := pts.size()
	b.gloss = 0.5
	b.metal = 0.0
	var ln := 0.0
	for i in n:
		var dir: Vector3 = ((pts[mini(i + 1, n - 1)] as Vector3) - pts[maxi(i - 1, 0)]).normalized()
		var side := dir.cross(Vector3.UP)
		side = side.normalized() if side.length() > 0.05 else Vector3.RIGHT
		var up := side.cross(dir).normalized()
		if i > 0:
			ln += (pts[i] as Vector3).distance_to(pts[i - 1])
		for k in 4:
			var a := k * PI * 0.5 + PI * 0.25
			var nn := side * cos(a) + up * sin(a)
			b._put(pts[i] + nn * r, nn, col, Vector2(ln, k * r), Vector2(-1, -1), MB.RUBBER, 9)
	for i in n - 1:
		for k in 4:
			var a := i0 + i * 4 + k
			var e := i0 + i * 4 + (k + 1) % 4
			b.ix.append_array([a, e, a + 4, e, e + 4, a + 4])


## A wire that came off at one end: from p it reaches out along dir and hangs down to height y.
static func loose(b: MB, g: RandomNumberGenerator, p: Vector3, dir: Vector3, y: float, r := 0.012) -> Vector3:
	var d := Vector3(dir.x, 0, dir.z).normalized()
	var out := g.randf_range(0.5, 1.3)
	var pts: Array = [p, p + d * out * 0.45 - Vector3(0, 0.1, 0), p + d * out * 0.85 - Vector3(0, 0.5, 0), p + d * out - Vector3(0, 1.1, 0)]
	var side := d.cross(Vector3.UP)
	var h := p.y - 1.1
	var k := 0
	while h > y + 0.4:
		h -= 0.75
		k += 1
		pts.append(Vector3(p.x, maxf(h, y), p.z) + d * (out + 0.06 * sin(k * 1.9)) + side * 0.08 * sin(k * 1.3))
	var e: Vector3 = pts[pts.size() - 1]
	pts.append(e + d * 0.16 + Vector3(0, 0.1, 0))
	line(b, pts, r)
	return pts[pts.size() - 1]


## Wires from a pole to a house: hook is where they arrive.
static func drop(b: MB, g: RandomNumberGenerator, p: Pole, hook: Vector3) -> void:
	var z := signf((p.xf.affine_inverse() * hook).z) * 0.3
	var a := p.at(0, CORD + 0.35, z)
	var d := a.distance_to(hook)
	var side := (hook - a).cross(Vector3.UP).normalized()
	for s: float in [-0.3, 0.0, 0.3]:
		wire(b, a + side * s * 0.5, hook + side * s * 0.95, d * g.randf_range(0.03, 0.055) + 0.1, 0.012)
	if g.randf() < 0.6:
		wire(b, p.at(0, CORD, z * 0.5), hook + side * 0.12 - Vector3(0, 0.18, 0), d * 0.07 + 0.15, 0.028)
	p.drops += 1


# ================================================================== building
func setup(v: View3D, m: MapData, poles_: Array) -> void:
	view = v
	map = m
	poles = poles_
	rng.seed = hash(["wires", Houses3D.region_of(m), m.zone_name, 0 if Houses3D.region_of(m) == "hub" else int(Game.raid_seed)])


func _chunk(p: Vector3) -> Array:
	var key := Vector2i(floori(p.x / CHUNK), floori(p.z / CHUNK))
	if not chunks.has(key):
		chunks[key] = [MB.new(), Paper3D.new()]
	return chunks[key]


func build() -> void:
	if map.level:
		var wear := {"wire": Mats.prop({"hole": 0.0, "out": 0.3, "wear": 0.0}), "poster": Paper3D.poster_mat(view.scenery.walls.cut_tex)}
		for n: MeshInstance3D in map.level.take("wires"):
			n.material_override = wear[n.get_meta("mat")]
			add_child(n)
		hot = map.level.网格.view.hot.duplicate(true)
	else:
		_string_up()
	_pick_spots()
	_ready_to_spark()


func _string_up() -> void:
	var by_line := {}
	for p: Pole in poles:
		if p.line >= 0:
			by_line.get_or_add(p.line, []).append(p)
	for k in by_line:
		var l: Array = by_line[k]
		for i in l.size() - 1:
			if l[i].foot().distance_to(l[i + 1].foot()) < 52.0:
				_span(l[i], l[i + 1])
	_crossings(by_line)
	if Houses3D.region_of(map) == "town":
		_lamp_feeds()
	elif Houses3D.region_of(map) == "hub":
		_camp()
	for p: Pole in poles:
		_dress(p)
	_stand()
	var snow := 1.0 if Houses3D.region_of(map) == "town" else 0.0
	var mat := Mats.prop({"hole": 0.0, "out": 0.3, "wear": 0.0})
	var pm := Paper3D.poster_mat(view.scenery.walls.cut_tex if view.scenery.walls else null)
	for key in chunks:
		if not (chunks[key][0] as MB).v.is_empty():
			Mats.tag(Mats.put(self, chunks[key][0].commit(), mat), "wires", "wire")
		if not (chunks[key][1] as Paper3D).v.is_empty():
			Mats.tag(Paper3D.put(self, chunks[key][1].commit(), pm), "wires", "poster")
	chunks.clear()


func _ready_to_spark() -> void:
	glow = Fx3D.Sheet.new(view.fx._mat("fxadd", 10, {"fx_a": Mats.tex("fx")}), 260)
	smoke = Fx3D.Sheet.new(view.fx._mat("fx", -15, {"fx_a": Mats.tex("fx"), "soft": 0.3}), 40)
	add_child(glow)
	add_child(smoke)
	for i in 2:
		var o := OmniLight3D.new()
		o.light_color = Color(0.62, 0.78, 1.0)
		o.omni_range = 9.0
		o.omni_attenuation = 1.2
		o.light_energy = 0.0
		o.shadow_enabled = false
		o.visible = false
		add_child(o)
		flash.append([o, 0.0])


## Everything that runs between two neighbouring poles of a line.
func _span(p: Pole, q: Pole) -> void:
	var b: MB = _chunk(p.foot())[0]
	var d := p.foot().distance_to(q.foot())
	var dir := (q.foot() - p.foot()).normalized()
	var old := p.kind == "old" or q.kind == "old"
	var hurt := 0.24 if old else 0.09
	for a: Array in ([[TOP + 0.16, 0.62], [TOP + 0.16, -0.62]] if old else [[TOP + 0.16, 0.72], [TOP + 0.16, 0.32], [TOP + 0.16, -0.32], [TOP + 0.16, -0.72], [ARM2 + 0.16, 0.5], [ARM2 + 0.16, -0.5]]):
		var from := _arm(p, a[0], a[1])
		var to := _arm(q, a[0], a[1])
		if not old and a[0] < TOP and rng.randf() < 0.2:
			continue
		if rng.randf() < hurt:                               # torn: an end hangs from each pole, or only from one
			var y := rng.randf_range(1.9, 3.6)
			var e := loose(b, rng, from, dir, y)
			hot.append([e, 0.02])
			if rng.randf() < 0.6:
				loose(b, rng, to, -dir, rng.randf_range(1.6, 3.4))
			continue
		var sag := d * rng.randf_range(0.02, 0.034) + rng.randf_range(0.0, 0.22)
		wire(b, from, to, sag)
		if rng.randf() < 0.16:                               # a splice
			var t := rng.randf_range(0.2, 0.8)
			var m := from.lerp(to, t) - Vector3(0, 4.0 * sag * t * (1.0 - t), 0)
			b.m(MB.RUBBER)
			b.tube(m - dir * 0.18, m + dir * 0.18, 0.032, 0.032, DARK, 6)
			b.rod(m, m + Vector3(0.05, 0.16, 0.04), 0.014, DARK)
	if old:
		if rng.randf() < 0.75:
			wire(b, p.at(0, CORD, 0.12), q.at(0, CORD, 0.12), d * 0.05 + 0.2, 0.026)
		return
	# black bundle of cables with its lashings, and those that would not stay in it
	if rng.randf() < 0.85:
		var from := p.at(0, CORD, 0.2)
		var to := q.at(0, CORD, 0.2)
		var sag := d * 0.04 + rng.randf_range(0.1, 0.35)
		wire(b, from, to, sag, 0.038)
		for i in int(d / 1.9):
			var t := (i + 0.7) / (d / 1.9)
			var m := from.lerp(to, t) - Vector3(0, 4.0 * sag * t * (1.0 - t), 0)
			b.m(MB.RUBBER)
			b.tube(m - dir * 0.05, m + dir * 0.05, 0.05, 0.05, Color(0.3, 0.3, 0.3), 5, Color(0, 0, 0, 0), false)
		for i in 1 + rng.randi() % 3:
			wire(b, from + Vector3(0, rng.randf_range(-0.12, 0.1), 0), to + Vector3(0, rng.randf_range(-0.12, 0.1), 0), sag + rng.randf_range(-0.15, 0.5), 0.011)
	if rng.randf() < 0.6:
		wire(b, p.at(0, CORD - 0.5, -0.16), q.at(0, CORD - 0.5, -0.16), d * 0.035 + rng.randf_range(0.1, 0.5), 0.02)
	if rng.randf() < 0.3:                                    # somebody helped himself
		wire(b, p.at(0, ARM2 + 0.1, 0.5), q.at(0, CORD - 0.2, -0.1), d * 0.05, 0.012)


func _arm(p: Pole, y: float, z: float) -> Vector3:
	return p.at(0, y - (0.75 if p.kind == "old" else 0.0), z)


## Where two lines meet they are tied together.
func _crossings(by_line: Dictionary) -> void:
	var keys := by_line.keys()
	for i in keys.size():
		for j in range(i + 1, keys.size()):
			var best: Array = [31.0, null, null]
			for p: Pole in by_line[keys[i]]:
				for q: Pole in by_line[keys[j]]:
					var d := p.foot().distance_to(q.foot())
					if d < best[0] and d > 2.0:
						best = [d, p, q]
			if best[1] == null:
				continue
			var p: Pole = best[1]
			var q: Pole = best[2]
			var b: MB = _chunk(p.foot())[0]
			for z: float in [-0.3, 0.3]:
				wire(b, p.at(0, TOP + 0.16, z), q.at(0, TOP + 0.16, z), best[0] * 0.035 + 0.1)
			wire(b, p.at(0, CORD, 0.2), q.at(0, CORD, 0.2), best[0] * 0.05 + 0.2, 0.04)
			wire(b, p.at(0, CORD - 0.1, 0.2), q.at(0, CORD + 0.1, 0.2), best[0] * 0.07 + 0.3, 0.014)


## The plain lamps on the other side of the street get their power across it.
func _lamp_feeds() -> void:
	for pr in map.props:
		if pr.kind != "model" or pr.m != "lamp" or pr.get("util", false):
			continue
		var top := View3D.to3(pr.pos, 4.72)
		var l: Array = []
		for p: Pole in poles:
			var d := p.foot().distance_to(View3D.to3(pr.pos))
			if d < 21.0:
				l.append([d, p])
		l.sort_custom(func(a, b): return a[0] < b[0])
		var b: MB = _chunk(top)[0]
		for i in mini(l.size(), 1 + int(rng.randf() < 0.55)):
			var p: Pole = l[i][1]
			wire(b, p.at(0, CORD + 0.2, 0.15), top, l[i][0] * 0.045 + 0.1, 0.013 if i == 0 else 0.026)


## In the camp: from pole to pole, next to the strings of lights, and to the generator.
func _camp() -> void:
	for i in poles.size():
		for j in range(i + 1, poles.size()):
			var p: Pole = poles[i]
			var q: Pole = poles[j]
			var d := p.foot().distance_to(q.foot())
			if d < 11.0:
				var b: MB = _chunk(p.foot())[0]
				wire(b, p.at(0, 3.05, 0.2), q.at(0, 3.05, 0.2), d * 0.05 + 0.1, 0.02)
				wire(b, p.at(0, 2.9, -0.1), q.at(0, 2.95, 0.1), d * 0.07 + 0.2, 0.012)
	for p: Pole in poles:
		hot.append([p.at(0.0, 3.0, 0.2), 0.02])


## What hangs on a pole besides its model: loops of spare cable, loose ends, posters, plates.
func _dress(p: Pole) -> void:
	var b: MB = _chunk(p.foot())[0]
	var paper: Paper3D = _chunk(p.foot())[1]
	var low := p.kind == "lit"
	if p.kind == "drum":
		hot.append([p.at(0.0, 5.95, -0.5), 0.02])
	elif not low and rng.randf() < 0.3:
		hot.append([p.at(0.05, CORD + 0.1, 0.22), 0.02])
	if not low:
		for i in rng.randi() % 3:                           # spare cable in loops
			var y := rng.randf_range(4.9, 5.5) if p.kind != "old" else 4.6
			var a := rng.randf_range(-0.6, 0.9)
			var c := p.at(0, y, 0) + Vector3(sin(a), 0, cos(a)) * 0.17
			var pts: Array = []
			var r := rng.randf_range(0.16, 0.27)
			for k in 12:
				var t := k * TAU / 11.0
				pts.append(c + Vector3(cos(a), 0, -sin(a)) * sin(t) * r + Vector3(0, cos(t) * r - r, 0) + Vector3(sin(a), 0, cos(a)) * 0.02 * k / 11.0)
			line(b, pts, 0.014)
			line(b, pts.map(func(q): return q + Vector3(0.02, -0.04, 0.02)), 0.014)
		if rng.randf() < 0.35:
			loose(b, rng, p.at(0, CORD, 0.1), p.xf.basis * Vector3(rng.randf_range(-1, 1), 0, rng.randf_range(0.1, 0.8)), rng.randf_range(2.2, 3.8), 0.012)
	# bills, one over the other, all around it as far as an arm reaches
	var rad: float = {"conc": 0.15, "lit": 0.07, "old": 0.13}.get(p.kind, 0.135)
	var cnt := rng.randi_range(2, 5) if Houses3D.region_of(map) == "town" else rng.randi() % 3
	for i in cnt:
		var small := rng.randf() < 0.5
		var id := (40 + rng.randi() % 16) if small else rng.randi() % 39
		var h := rng.randf_range(0.2, 0.3) if small else rng.randf_range(0.5, 0.66)
		paper.poster(Transform3D(Basis.IDENTITY, p.foot()), id, Vector3(0, rng.randf_range(0.8, 1.75), 0), h, -1, rng.randf_range(0.05, 0.6), rng.randf_range(0.1, 0.8), 0.0, 0.0, rad + 0.006 + i * 0.002, rng.randf_range(-0.3, 1.9))


# ------------------------------------------------------------------ the poles themselves
func _stand() -> void:
	var groups := {}
	for p: Pole in poles:
		if p.kind == "lit":
			continue
		var nm := p.kind + (" lamp" if p.lamp else "")
		groups.get_or_add([nm, floori(p.foot().x / 96.0), floori(p.foot().z / 96.0)], []).append(p.xf)
	var snow := 1.0 if Houses3D.region_of(map) == "town" else 0.0
	var mat := Mats.prop({"moss": 0.0 if snow > 0.0 else 0.4, "snow": snow * 0.8, "hole": 1.0})
	for key in groups:
		if not meshes.has(key[0]):
			var b := MB.new()
			_pole(b, key[0])
			meshes[key[0]] = b.commit()
		Mats.many(self, meshes[key[0]], groups[key]).material_override = mat


static func _insulator(b: MB, x: float, y: float, z: float, s := 1.0) -> void:
	b.m(MB.CARD, 0.8)
	b.lathe(Vector3(x, y, z), [Vector2(0.022, 0), Vector2(0.062, 0.02) * s, Vector2(0.035, 0.05) * s, Vector2(0.055, 0.07) * s, Vector2(0.03, 0.1) * s, Vector2(0.04, 0.14) * s, Vector2(0.001, 0.17) * s], CHINA, 9)


func _pole(b: MB, nm: String) -> void:
	var kind := nm.get_slice(" ", 0)
	var lamp := nm.ends_with("lamp")
	var conc := kind == "conc" or kind == "drum"
	var drop_ := 0.75 if kind == "old" else 0.0
	if conc:
		b.m(MB.CONCRETE)
		b.tbox(0, 0, 0, 0.32, 7.25, 0.28, 0.18, 0.16, Color(0.56, 0.55, 0.52), 0, 0, 0.02)
		b.m(MB.RUBBER)
		for i in 5:                                           # holes cast into it
			b.box(0, 2.3 + i * 0.75, 0.0, 0.08, 0.16, 0.262 - i * 0.012, Color(0.12, 0.12, 0.12), 0.0)
		b.m(MB.RUST)
		for i in 7:                                           # rungs
			var y := 2.4 + i * 0.42
			b.rod(Vector3(0.12 if i % 2 else -0.12, y, 0), Vector3(0.28 if i % 2 else -0.28, y, 0), 0.025, Color(0.5, 0.5, 0.5))
	else:
		b.m(MB.WOOD)
		b.cyl(0, 0, 0, 0.13, 0.09, 7.2 - drop_, WOOD, 11)
		b.m(MB.CONCRETE)                                      # stands in a stub of concrete
		b.box(-0.2, 0, 0, 0.17, 1.35, 0.2, Color(0.5, 0.5, 0.48), 0.02)
		b.m(MB.RUST)
		for y: float in [0.45, 1.1]:
			b.lathe(Vector3(-0.08, y, 0), [Vector2(0.215, 0.0), Vector2(0.225, 0.02), Vector2(0.225, 0.04), Vector2(0.215, 0.06)], Color(0.5, 0.5, 0.5), 14)
	# cross-arms
	for k in (1 if kind == "old" else 2):
		var y: float = (TOP if k == 0 else ARM2) - drop_
		var l := 1.7 - k * 0.45
		if conc:
			b.m(MB.PAINT)
			b.box(0.1, y - 0.04, 0, 0.07, 0.09, l, STEEL, 0.0)
			b.rod(Vector3(0.1, y - 0.5, 0), Vector3(0.1, y, l * 0.36), 0.035, STEEL)
			b.rod(Vector3(0.1, y - 0.5, 0), Vector3(0.1, y, -l * 0.36), 0.035, STEEL)
		else:
			b.m(MB.WOOD)
			b.obox(Vector3(0.11, y, 0), Vector3(0.1, 0.11, l), Vector3(0.0 if kind != "old" else 0.05, 0, 0), WOOD.darkened(0.1))
			b.m(MB.PAINT)
			b.rod(Vector3(0.11, y - 0.5, 0.05), Vector3(0.11, y, l * 0.34), 0.03, STEEL)
			b.rod(Vector3(0.11, y - 0.5, -0.05), Vector3(0.11, y, -l * 0.34), 0.03, STEEL)
		for z: float in ([0.62, -0.62] if kind == "old" else ([0.72, 0.32, -0.32, -0.72] if k == 0 else [0.5, -0.5])):
			b.m(MB.PAINT)
			b.rod(Vector3(0.1, y, z), Vector3(0.1, y + 0.08, z), 0.02, STEEL)
			_insulator(b, 0.1, y + 0.05, z)
	if kind == "drum":
		# transformer on a bracket, its leads, the fuses on the arm
		b.m(MB.PAINT)
		var c := Color(0.42, 0.45, 0.43)
		b.box(0, 4.98, -0.42, 0.7, 0.07, 0.62, STEEL, 0.0)
		for s: float in [-0.3, 0.3]:
			b.rod(Vector3(s, 4.98, -0.66), Vector3(s * 0.4, 4.4, -0.1), 0.05, STEEL)
		b.lathe(Vector3(0, 5.04, -0.46), [Vector2(0.001, 0), Vector2(0.27, 0), Vector2(0.28, 0.02), Vector2(0.28, 0.78), Vector2(0.31, 0.79), Vector2(0.31, 0.84), Vector2(0.2, 0.9), Vector2(0.001, 0.92)], c, 18)
		for i in 9:
			var a := i * TAU / 9.0
			b.obox(Vector3(cos(a) * 0.33, 5.42, -0.46 + sin(a) * 0.33), Vector3(0.11, 0.6, 0.025), Vector3(0, -a, 0), c.darkened(0.12), 0.0)
		b.m(MB.RUST)
		b.box(0.0, 5.3, -0.17, 0.2, 0.16, 0.02, Color(0.5, 0.5, 0.5), 0.0)
		for s: float in [-0.14, 0.02, 0.17]:
			_insulator(b, s, 5.92, -0.5, 1.25)
			b.m(MB.RUBBER)
			b.pipe([Vector3(s, 6.1, -0.5), Vector3(s, 6.4, -0.62), Vector3(0.1, ARM2 + 0.5, -0.5 + s), Vector3(0.1, TOP + 0.2, -0.32)], 0.011, DARK, 4)
		b.pipe([Vector3(0.2, 5.3, -0.2), Vector3(0.24, 4.6, -0.1), Vector3(0.2, 3.2, 0.1), Vector3(0.16, 2.2, 0.14)], 0.03, DARK, 6)
		b.m(MB.PAINT)
		b.box(0.0, 1.55, 0.2, 0.42, 0.62, 0.2, Color(0.42, 0.46, 0.44))
		b.box(0.0, 1.6, 0.305, 0.36, 0.52, 0.012, Color(0.48, 0.52, 0.5), 0.0)
		b.box(0.0, 1.82, 0.315, 0.16, 0.14, 0.01, Color(0.7, 0.56, 0.12), 0.0)
	elif kind != "old":
		b.m(MB.PAINT)
		b.box(0.0, 3.0, 0.2, 0.28, 0.34, 0.15, Color(0.46, 0.47, 0.46))
		b.m(MB.RUBBER)
		b.pipe([Vector3(0.05, 3.34, 0.2), Vector3(0.08, 4.4, 0.16), Vector3(0.02, CORD, 0.18)], 0.018, DARK, 5)
		b.pipe([Vector3(-0.06, 3.0, 0.2), Vector3(-0.1, 2.4, 0.17), Vector3(-0.04, 1.4, 0.17)], 0.014, DARK, 5)
	if kind != "old":                                         # clamp of the bundle
		b.m(MB.PAINT)
		b.box(0, CORD - 0.08, 0.14, 0.12, 0.16, 0.16, STEEL, 0.0)
		for i in 3:
			b.m(MB.RUBBER)
			b.ellipsoid(Vector3(0.05 - i * 0.05, CORD - 0.12 - i * 0.1, 0.22), Vector3(0.06, 0.1, 0.06), DARK, 0.0, 1.0)
	if lamp:                                                  # the same lamp as on the plain posts (Street3D._lamp)
		b.m(MB.PAINT)
		b.pipe([Vector3(0, 4.5, 0.1), Vector3(0, 4.82, 0.18), Vector3(0, 4.95, 0.36), Vector3(0, 4.96, 0.66), Vector3(0, 4.92, 1.0)], 0.035, STEEL, 8)
		b.rod(Vector3(0, 4.3, 0.1), Vector3(0, 4.94, 0.62), 0.025, STEEL)
		b.tbox(0, 4.85, 1.17, 0.28, 0.14, 0.64, 0.16, 0.5, Color(0.44, 0.47, 0.48), 0, 0, 0.03)
		b.m(MB.CARD, 0.5)
		b.box(0, 4.8, 1.18, 0.22, 0.055, 0.5, Color(1.0, 0.88, 0.62, 0.47), 0.015)
	b.m(MB.PAINT)
	b.box(0.0, 2.25, 0.155 if conc else 0.135, 0.17, 0.24, 0.012, Color(0.7, 0.56, 0.12), 0.0)


# ================================================================== sparks
## A handful of the places where something is broken, far from each other.
func _pick_spots() -> void:
	if hot.is_empty():
		return
	var cnt: int = mini(hot.size(), SPOTS.get(Houses3D.region_of(map), 4))
	var left := hot.duplicate()
	var got: Array = []
	var start := View3D.to3(map.player_spawn)
	left.sort_custom(func(a, b): return (a[0] as Vector3).distance_squared_to(start) < (b[0] as Vector3).distance_squared_to(start))
	got.append(left.pop_at(mini(left.size() - 1, 1 + rng.randi() % 3)))
	while got.size() < cnt and not left.is_empty():
		var best := 0
		var bd := -1.0
		for i in left.size():
			var d := INF
			for q in got:
				d = minf(d, (left[i][0] as Vector3).distance_to(q[0]))
			d = minf(d, 70.0) * rng.randf_range(0.6, 1.0)
			if d > bd:
				bd = d
				best = i
		got.append(left.pop_at(best))
	for q in got:
		var s := Spot.new()
		s.p = q[0]
		s.floor_ = q[1]
		s.wait = rng.randf_range(1.0, REST.y)
		spots.append(s)


func _process(dt: float) -> void:
	dt = minf(dt, 0.05)
	glow.n = 0
	smoke.n = 0
	for s: Spot in spots:
		_tick(s, dt)
	_fly(dt)
	glow.done()
	smoke.done()
	for f in flash:
		f[1] = maxf(0.0, f[1] - dt * 11.0)
		f[0].light_energy = f[1] * 5.0 * (0.6 + 0.4 * randf())
		f[0].visible = f[1] > 0.01


func _tick(s: Spot, dt: float) -> void:
	var far := s.p.distance_to(view.mid) > 46.0
	if s.pulses.is_empty():
		s.wait -= dt
		if s.wait > 0.0:
			return
		s.wait = randf_range(REST.x, REST.y) * lerpf(1.0, 0.5, view.rain_k) * (1.0 if view.power > 0.5 or Houses3D.region_of(map) != "town" else 1.25)
		if far:
			return
		burst(s)
		return
	for i in range(s.pulses.size() - 1, -1, -1):
		s.pulses[i] -= dt
		if s.pulses[i] > 0.0:
			continue
		s.pulses.remove_at(i)
		_pulse(s)


## A fit of one to five flashes (the test scenarios start it themselves).
func burst(s: Spot) -> void:
	var t := 0.0
	for i in randi_range(1, 5):
		s.pulses.append(t)
		t += randf_range(0.05, 0.24)
	Sfx.play("spark", Vector2(s.p.x, s.p.z) * 16.0, -13.0, 0.14)
	for i in 4:
		puffs.append([s.p + Vector3(randf_range(-0.06, 0.06), 0.05, randf_range(-0.06, 0.06)), -0.1 - i * 0.22, randf_range(1.3, 2.1), randf() * TAU])


func _pulse(s: Spot) -> void:
	var f: Array = flash[0] if flash[0][1] <= flash[1][1] else flash[1]
	f[0].position = s.p + Vector3(0.1, 0.15, 0.25)
	f[1] = randf_range(0.55, 1.0)
	var main := Vector3(randf_range(-1, 1), randf_range(-0.2, 0.9), randf_range(-1, 1)).normalized()
	for i in randi_range(9, 22):
		if sparks.size() > 150:
			break
		var d := (main + Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * 0.75).normalized()
		sparks.append([s.p + d * 0.05, d * randf_range(0.8, 4.6), 0.0, randf_range(0.45, 1.5), s.floor_, randf_range(0.7, 1.25)])


func _fly(dt: float) -> void:
	var back: Vector3 = view.cam.global_basis.z
	var right: Vector3 = view.cam.global_basis.x
	var up: Vector3 = view.cam.global_basis.y
	for s: Spot in spots:                                     # the burning point itself
		if not s.pulses.is_empty():
			var k := randf_range(0.5, 1.0)
			glow.put(Basis(right, up, back) * Basis().scaled(Vector3.ONE * 1.5 * k), s.p + back * 0.12, 8, Color(0.55, 0.75, 1.0, 0.8), 1.6 * k)
			glow.put(Basis(right, up, back) * Basis().scaled(Vector3.ONE * 0.5 * k), s.p + back * 0.14, 11, Color(0.9, 0.96, 1.0, 1.0), 3.0)
	for i in range(sparks.size() - 1, -1, -1):
		var q: Array = sparks[i]
		q[2] += dt
		if q[2] > q[3]:
			sparks.remove_at(i)
			continue
		q[1].y -= 9.8 * dt
		q[1] *= 1.0 - 0.9 * dt
		q[0] += q[1] * dt
		if q[0].y < q[4] and q[1].y < 0.0:
			q[0].y = q[4]
			q[1] = Vector3(q[1].x * 0.55 + randf_range(-0.4, 0.4), -q[1].y * randf_range(0.25, 0.5), q[1].z * 0.55 + randf_range(-0.4, 0.4))
			q[3] -= 0.08
		var t: float = q[2] / q[3]
		var v: Vector3 = q[1]
		var sp := v.length()
		var dir := (v / maxf(sp, 0.01))
		var side := dir.cross(back).normalized()
		var ln: float = clampf(sp * 0.045, 0.03, 0.2) * q[5]
		var c := Color(1.0, 0.93, 0.72).lerp(Color(1.0, 0.45, 0.12), smoothstep(0.1, 0.7, t))
		glow.put(Basis(side * 0.03 * q[5], dir * ln, back), q[0], 9, Color(c.r, c.g, c.b, 1.0 - smoothstep(0.7, 1.0, t)), lerpf(4.2, 1.6, t))
	var day: Color = view.fx.smoke_light
	for i in range(puffs.size() - 1, -1, -1):
		var q: Array = puffs[i]
		q[1] += dt
		if q[1] < 0.0:
			continue
		var t: float = q[1] / q[2]
		if t >= 1.0:
			puffs.remove_at(i)
			continue
		q[0] += Vector3(0.12 * view.wind, 0.42 * (1.0 - t * 0.6), 0.04 * view.wind) * dt
		var sz := lerpf(0.12, 0.75, sqrt(t))
		var a: float = q[3] + t * 0.9
		smoke.put(Basis(right * cos(a) + up * sin(a), up * cos(a) - right * sin(a), back) * Basis().scaled(Vector3.ONE * sz), q[0], i % 4, Color(0.62 * day.r, 0.64 * day.g, 0.68 * day.b, 0.2 * sin(PI * minf(1.0, t * 1.15 + 0.1))), 1.0)
