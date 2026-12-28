class_name Dress3D
extends RefCounted
## What people pasted, wired and painted on everything in the town that is not a house: advertising columns, posters on
## kiosks, shelters and containers, boards and warnings on fences, leaflets the wind has laid on the ground.
## Made by Town3D. None of it exists in the rules of the game: columns stand where a bin stands in the map's data.

const CHUNK := 40
## Sides of models that bills stick to: [side (0 +z, 1 +x, 2 -z, 3 -x), distance from the middle, from, to, y from, y to]
const SIDES := {
	"kiosk": [[1, 1.35, -0.7, 0.7, 0.35, 1.95], [3, 1.35, -0.7, 0.7, 0.35, 1.95], [2, 0.85, -1.2, 1.2, 0.35, 1.95], [0, 0.852, -1.0, 0.65, 0.24, 0.8], [0, 0.852, 0.9, 1.25, 1.1, 1.9]],
	"busstop": [[0, -0.36, -1.25, 0.5, 1.0, 1.95], [1, 1.4, -0.3, 0.3, 0.36, 0.9], [2, 0.405, -1.2, 1.2, 0.36, 0.92], [3, 1.4, -0.3, 0.3, 0.36, 0.9]],
	"cont_a": [[0, 0.925, -2.6, 1.5, 0.4, 2.1], [2, 0.925, -2.6, 1.5, 0.4, 2.1], [3, 2.91, -0.7, 0.7, 0.4, 2.1]],
	"cont_b": [[0, 0.925, -2.6, 1.5, 0.4, 2.1], [2, 0.925, -2.6, 1.5, 0.4, 2.1], [3, 2.91, -0.7, 0.7, 0.4, 2.1]],
	"cont_c": [[0, 0.925, -2.6, 1.5, 0.4, 2.1], [2, 0.925, -2.6, 1.5, 0.4, 2.1], [3, 2.91, -0.7, 0.7, 0.4, 2.1]],
	"shedbox": [[1, 0.905, -0.75, 0.75, 0.3, 1.5], [3, 0.905, -0.75, 0.75, 0.3, 1.5]],
}
const SHOWN := {"kiosk": Houses3D.SHOPS, "busstop": Houses3D.ORDERS}

var town: Town3D
var map: MapData
var rng := RandomNumberGenerator.new()
var chunks := {}                       # Vector2i -> [MB, Paper3D, marks]
var on := -1                           # while a level is baked: the thing (number in map.props) the posters are stuck to


func build(t: Town3D) -> void:
	town = t
	map = t.raid.map
	if map.level:
		var wear := {"low": t.scenery.low_mat, "poster": Paper3D.poster_mat(t.scenery.walls.cut_tex), "mark": Paper3D.mark_mat(t.scenery.walls.cut_tex)}
		for n: MeshInstance3D in map.level.take("dress"):
			n.material_override = wear[n.get_meta("mat")]
			t.add_child(n)
		return
	rng.seed = hash(["dress", map.zone_name, int(Game.raid_seed)])
	for i in map.props.size():
		var pr: Dictionary = map.props[i]
		if pr.kind != "model":
			continue
		on = i if ModelLib.off else -1
		var xf := Transform3D(Basis(Vector3.UP, float(pr.get("yaw", int(pr.rot) * PI * 0.5))), View3D.to3(pr.pos))
		if pr.get("dress", "") == "column":
			_round_column(xf)
		elif SIDES.has(pr.m) and not map.in_room(map.cell_of(pr.pos)):
			_bills(pr.m, xf)
	on = -1
	for f in map.fences:
		_fence(f)
	_ground()
	var pm := Paper3D.poster_mat(town.scenery.walls.cut_tex)
	var mm := Paper3D.mark_mat(town.scenery.walls.cut_tex)
	for key in chunks:
		var q: Array = chunks[key]
		if not (q[0] as MB).v.is_empty():
			Mats.tag(Mats.put(town, q[0].commit(), town.scenery.low_mat), "dress", "low", -1000 - key.x)
		if not (q[1] as Paper3D).v.is_empty():
			Mats.tag(Paper3D.put(town, q[1].commit(), pm), "dress", "poster", -1000 - key.x)
		if not (q[2] as Paper3D).v.is_empty():
			Mats.tag(Paper3D.put(town, q[2].commit(), mm), "dress", "mark", -1000 - key.x)
	chunks.clear()


## Says which bins of the map are drawn as advertising columns: a few, far from each other and from the start.
static func choose(m: MapData) -> void:
	var g := RandomNumberGenerator.new()
	g.seed = hash(["columns", m.zone_name, int(Game.raid_seed)])
	var l: Array = m.props.filter(func(pr): return pr.kind == "model" and pr.m == "bin" and pr.pos.distance_to(m.player_spawn) > 260.0 and m.t_at_px(pr.pos) == MapData.T.CONCRETE)
	for i in l.size():
		var j := g.randi_range(i, l.size() - 1)
		var t: Dictionary = l[i]
		l[i] = l[j]
		l[j] = t
	var got: Array = []
	for pr in l:
		if got.size() >= 4:
			return
		if got.all(func(q): return q.distance_to(pr.pos) > 420.0):
			pr["dress"] = "column"
			got.append(pr.pos)


func _chunk(p: Vector3) -> Array:
	var key := Vector2i(floori(p.x / CHUNK), floori(p.z / CHUNK)) if on < 0 else Vector2i(-1000 - on, 0)
	if not chunks.has(key):
		chunks[key] = [MB.new(), Paper3D.new(), Paper3D.new()]
	return chunks[key]


# ------------------------------------------------------------------ advertising columns
## Drum of sheet metal on a stone foot, with a little roof: the model.
static func column(b: MB) -> void:
	var c := Color(0.2, 0.33, 0.4)
	b.m(MB.CONCRETE)
	b.lathe(Vector3.ZERO, [Vector2(0.46, 0.0), Vector2(0.46, 0.1), Vector2(0.4, 0.14), Vector2(0.4, 0.3), Vector2(0.36, 0.34)], Color(0.48, 0.47, 0.45), 20)
	b.m(MB.PAINT)
	b.lathe(Vector3(0, 0.34, 0), [Vector2(0.37, 0.0), Vector2(0.37, 0.06), Vector2(0.34, 0.07), Vector2(0.34, 1.74), Vector2(0.37, 1.75), Vector2(0.37, 1.82), Vector2(0.44, 1.86), Vector2(0.44, 1.92), Vector2(0.24, 2.08), Vector2(0.08, 2.2), Vector2(0.04, 2.36), Vector2(0.001, 2.37)], c, 22)
	for i in 8:
		var a := i * TAU / 8.0
		b.box(sin(a) * 0.4, 2.1, cos(a) * 0.4, 0.05, 0.1, 0.05, Color(0.56, 0.5, 0.3), 0.0)
	b.m(-1)


func _round_column(xf: Transform3D) -> void:
	var p: Paper3D = _chunk(xf.origin)[1]
	var at := Transform3D(Basis.IDENTITY, xf.origin)
	var r := 0.345
	for layer in 3:
		for row in 2:
			var a := rng.randf() * 0.6
			while a < TAU - 0.4:
				var h := rng.randf_range(0.66, 0.86)
				if rng.randf() < [1.0, 0.8, 0.45][layer]:
					p.poster(at, rng.randi() % 39, Vector3(0, 0.46 + row * 0.78 + rng.randf_range(-0.03, 0.05), 0), h, -1, rng.randf_range(0.3, 0.8) if layer == 0 else rng.randf_range(0.0, 0.4), [0.8, 0.4, 0.1][layer] + rng.randf_range(-0.1, 0.2), 0.0, 0.0, r + layer * 0.003 + (0.0015 if int(a * 2.0) % 2 else 0.0), a)
				a += h / 1.5 / r * rng.randf_range(0.95, 1.25)


# ------------------------------------------------------------------ kiosks, shelters, containers
func _bills(m: String, xf: Transform3D) -> void:
	var q := _chunk(xf.origin)
	var p: Paper3D = q[1]
	var set_: Array = SHOWN.get(m, Houses3D.ORDERS + Houses3D.SLOGANS + Houses3D.SHOPS)
	for s: Array in SIDES[m]:
		var yaw: float = s[0] * PI * 0.5
		var f := xf * Transform3D(Basis(Vector3.UP, yaw), Vector3(0, 0, s[1]).rotated(Vector3.UP, yaw))
		if (f.basis * Vector3(0, 0, 1)).dot(Vector3(1, 0, 1)) < 0.2:
			continue                                              # nobody will ever see it
		var w: float = s[3] - s[2]
		var h: float = s[5] - s[4]
		var z := 0.004
		if w > 3.0 and rng.randf() < 0.7:                        # somebody's brush
			var wh := rng.randf_range(0.9, 1.4)
			(q[2] as Paper3D).mark(f, Facade3D.pick(rng, Paper3D.WORDS), rng.randf_range(s[2], s[3] - wh), s[4] + 0.1, wh, wh, 0.002, Facade3D.pick(rng, [Color(0.62, 0.6, 0.54, 0.9), Color(0.07, 0.07, 0.07, 0.85), Color(0.5, 0.08, 0.05, 0.9)]), -1)
		for i in int(w * h * rng.randf_range(0.9, 2.1)) + 1:
			var hh := minf(h, rng.randf_range(0.5, 0.95))
			var small := hh < 0.56 or rng.randf() < 0.25
			if small:
				hh = minf(hh, rng.randf_range(0.22, 0.34))
			var ww := hh if small else hh / 1.5
			if ww > w:
				continue
			z += 0.0012
			p.poster(f, (40 + rng.randi() % 14) if small else (Facade3D.pick(rng, set_) if rng.randf() < 0.75 else rng.randi() % 39), Vector3(rng.randf_range(s[2] + ww * 0.5, s[3] - ww * 0.5), rng.randf_range(s[4], s[5] - hh), z), hh, -1,
				rng.randf_range(0.0, 0.6), rng.randf_range(0.0, 0.8), rng.randf_range(-0.08, 0.08), rng.randf_range(0.05, 0.12) if rng.randf() < 0.2 else 0.0)


# ------------------------------------------------------------------ fences
## Boards and warnings wired to a fence, on the side that one sees.
func _fence(f: Dictionary) -> void:
	var cells: Array = f.cells
	if cells.size() < 4 or f.kind == "picket" and rng.randf() < 0.6:
		return
	var along: bool = cells[0].y == cells[1].y
	var i := rng.randi_range(1, 3)
	while i < cells.size() - 1:
		var m: Vector2 = (map.cell_center(cells[i]) + map.cell_center(cells[i + 1])) * 0.5
		var xf := Transform3D(Basis(Vector3.UP, 0.0 if along else PI * 0.5), View3D.to3(m))
		xf.origin += xf.basis * Vector3(0, 0, 0.05)
		var q := _chunk(xf.origin)
		var b: MB = q[0]
		var p: Paper3D = q[1]
		b.xf = xf
		match rng.randi() % 4 if f.kind != "picket" else 3:
			0, 1:
				Facade3D.plate(b, rng, Facade3D.pick(rng, ["危险", "高压危险", "禁止入内", "停", "禁区"]), 0.0, rng.randf_range(0.95, 1.2), 0.32, rng.randf() < 0.65, 0.02)
			2:                                                     # a sheet of plywood full of paper
				var w := rng.randf_range(1.1, 1.7)
				var h := rng.randf_range(0.95, 1.2)
				var a := rng.randf_range(-0.05, 0.05)
				b.m(MB.PLANKS)
				b.obox(Vector3(0, 0.62 + h * 0.5, 0.02), Vector3(w, h, 0.025), Vector3(0, 0, a), Facade3D.vary(Color(0.46, 0.4, 0.32), rng))
				Facade3D.nails(b, [Vector3(-w * 0.44, 0.7, 0.035), Vector3(w * 0.44, 0.7, 0.035), Vector3(-w * 0.44, 0.55 + h, 0.035), Vector3(w * 0.44, 0.55 + h, 0.035)])
				var z := 0.036
				for k in 4 + rng.randi() % 4:
					z += 0.0012
					var hh := rng.randf_range(0.5, 0.8) if rng.randf() < 0.65 else rng.randf_range(0.2, 0.32)
					var ww := hh / 1.5 if hh > 0.4 else hh
					p.poster(xf, rng.randi() % 39 if hh > 0.4 else 40 + rng.randi() % 16, Vector3(rng.randf_range(-w * 0.5 + ww * 0.5, w * 0.5 - ww * 0.5), rng.randf_range(0.66, 0.6 + h - hh), z), hh, -1, rng.randf_range(0.0, 0.6), rng.randf_range(0.0, 0.7), a + rng.randf_range(-0.05, 0.05))
			_:
				var hh := rng.randf_range(0.3, 0.6)
				p.poster(xf, rng.randi() % 39 if hh > 0.42 else 40 + rng.randi() % 16, Vector3(rng.randf_range(-0.3, 0.3), 0.25 if f.kind == "picket" else 0.9, 0.01), hh, -1, rng.randf_range(0.0, 0.5), rng.randf_range(0.1, 0.8), rng.randf_range(-0.1, 0.1), 0.08)
		b.home()
		i += rng.randi_range(5, 10)


# ------------------------------------------------------------------ the ground
## Leaflets and torn off posters on the pavement, most of them where walls are near.
func _ground() -> void:
	var n := 0
	for t in 1500:
		if n >= 130:
			return
		var c := Vector2i(rng.randi() % map.cw, rng.randi() % map.ch)
		var p := map.cell_center(c) + Vector2(rng.randf_range(-7, 7), rng.randf_range(-7, 7))
		if map.is_solid(c) or map.in_room(c) or not map.t_at_px(p) in [MapData.T.CONCRETE, MapData.T.ASPHALT]:
			continue
		var wall := false
		for d: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1), Vector2i(2, 0), Vector2i(0, -2)]:
			wall = wall or map.wall_at(c + d) >= 0
		if not wall and rng.randf() < 0.75:
			continue
		n += 1
		var big := rng.randf() < 0.3
		var xf := Transform3D(Basis(Vector3.UP, rng.randf() * TAU) * Basis(Vector3.RIGHT, -PI * 0.5), View3D.to3(p) + Vector3(0, 0.014, 0))
		(_chunk(xf.origin)[1] as Paper3D).poster(xf, rng.randi() % 39 if big else 40 + rng.randi() % 14, Vector3.ZERO, rng.randf_range(0.5, 0.8) if big else rng.randf_range(0.18, 0.3), -1, rng.randf_range(0.1, 0.7), rng.randf_range(0.3, 1.0), 0.0, rng.randf_range(0.02, 0.06) if rng.randf() < 0.5 else 0.0)
