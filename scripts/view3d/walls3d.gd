class_name Walls3D
extends RefCounted
## Walls of a map as real masonry: 0.6 m thick, joined at corners, with window openings; the side that looks into a
## room is papered or painted, the outside shows what the house is built of. One mesh per 32 x 32 cells (per house when
## a level is baked).
## While the player is in a room, the walls between it and the camera go down to a kerb, each as a whole (follow()).

const H := 2.4
const LOW := 0.5             # window sill and lintel
const HIGH := 1.9
const KERB := 0.42           # what is left of a wall that went down (CUT_H in the shaders)
const CHUNK := 32
const EDGE := [0.0, 0.2, 0.8, 1.0]     # a wall cell is cut in three: rim, body, rim

## kind: [outside layer, colour, height of the lower band, its layer, its colour, inside layer, colour, band, band layer, band colour]
const STYLE := {
	0: [MB.PANEL, Color(0.5, 0.5, 0.49), 0.0, -1, Color(), MB.PLASTER, Color(0.44, 0.45, 0.43), 1.0, MB.PAINT, Color(0.36, 0.42, 0.38)],
	1: [MB.BRICK, Color(0.52, 0.5, 0.48), 0.0, -1, Color(), MB.PLASTER, Color(0.48, 0.45, 0.4), 0.0, -1, Color()],
	2: [MB.LOGS, Color(0.5, 0.48, 0.46), 0.0, -1, Color(), MB.PLANKS, Color(0.56, 0.52, 0.47), 0.0, -1, Color()],
	3: [MB.CORR, Color(0.5, 0.54, 0.56), 0.5, MB.CONCRETE, Color(0.46, 0.46, 0.45), MB.CORR, Color(0.44, 0.46, 0.47), 0.5, MB.CONCRETE, Color(0.44, 0.44, 0.43)],
	4: [MB.PLASTER, Color(0.53, 0.51, 0.48), 0.42, MB.CONCRETE, Color(0.4, 0.39, 0.38), MB.PLASTER, Color(0.5, 0.48, 0.43), 0.14, MB.WOOD, Color(0.36, 0.28, 0.2)],
	5: [MB.PANEL, Color(0.54, 0.55, 0.57), 0.42, MB.CONCRETE, Color(0.38, 0.38, 0.39), MB.PLASTER, Color(0.46, 0.49, 0.5), 0.14, MB.WOOD, Color(0.36, 0.28, 0.2)],
	6: [MB.PANEL, Color(0.6, 0.62, 0.64), 0.95, MB.WALLTILE, Color(0.45, 0.55, 0.57), MB.PLASTER, Color(0.56, 0.57, 0.56), 1.4, MB.WALLTILE, Color(0.5, 0.56, 0.56)],
	7: [MB.PLASTER, Color(0.55, 0.55, 0.52), 1.15, MB.PAINT, Color(0.33, 0.47, 0.39), MB.PLASTER, Color(0.55, 0.55, 0.52), 1.15, MB.PAINT, Color(0.33, 0.47, 0.39)],
}
const CUT_COL := Color(0.2, 0.19, 0.185)      # where the roof was lifted off
const END_COL := Color(0.5, 0.47, 0.44)       # the end of a wall that stays up beside one that went down (always in the shade)

var map: MapData
var room := PackedByteArray()      # cells with a roof (or where one was)
var fill := PackedByteArray()      # 3 x 3 per cell
var fw := 0
var fh := 0
var out := {}                      # chunk key -> MB
var town := false
# which walls go down for which room
var room_of := PackedInt32Array()  # number of the room a floor cell belongs to, 0: none
var gaps := {}                     # cell of a doorway -> numbers of the rooms it joins
var front := {}                    # room -> {index of a wall cell between it and the camera: true}
var alike := PackedInt32Array()    # wall cells with the same number always go down together
var want := {}                     # those that shall be down now
var down := {}                     # cell -> how far down it is, 0..1
var here: Array = []               # rooms that are open now: the one the player is in,
var seen := {}                     # and those where he saw somebody a moment ago -> until when (ms)
var moving := false
var bytes := PackedByteArray()     # the same as `down` for the shaders
var cut_img: Image
var cut_tex: ImageTexture
var houses := Houses3D.new()       # fronts, signs and roofs


func build(parent: Node3D, map_: MapData, house_mat: Material, open_mat: Material) -> void:
	map = map_
	town = map.snowy()
	room = map.inside.duplicate()
	for r: Rect2i in map.rooms:
		for y in range(r.position.y, r.end.y):
			for x in range(r.position.x, r.end.x):
				if map.in_bounds(Vector2i(x, y)):
					room[y * map.cw + x] = 1
	fw = map.cw * 3
	fh = map.ch * 3
	fill.resize(fw * fh)
	var doors := {}
	for d in map.doors:
		for c in d.cells:
			doors[Vector2i(c)] = true
	var cells: Array = []
	for y in map.ch:
		for x in map.cw:
			if map.walls[y * map.cw + x] >= 0 and not map.palisade.has(Vector2i(x, y)):
				cells.append(Vector2i(x, y))
	for c: Vector2i in cells:
		var con := func(dx: int, dy: int) -> bool:
			var q := c + Vector2i(dx, dy)
			return map.wall_at(q) >= 0 or not map.in_bounds(q)
		var w: bool = con.call(-1, 0) or doors.has(c + Vector2i(-1, 0))
		var e: bool = con.call(1, 0) or doors.has(c + Vector2i(1, 0))
		var n: bool = con.call(0, -1) or doors.has(c + Vector2i(0, -1))
		var s: bool = con.call(0, 1) or doors.has(c + Vector2i(0, 1))
		var f := [w and n and con.call(-1, -1), n, e and n and con.call(1, -1), w, true, e, w and s and con.call(-1, 1), s, e and s and con.call(1, 1)]
		for k in 9:
			if f[k]:
				fill[(c.y * 3 + k / 3) * fw + c.x * 3 + k % 3] = 1
	_rooms(cells, doors)
	if map.level:                # baked
		houses.find(self, parent)
		for n: MeshInstance3D in map.level.take("walls"):
			n.material_override = house_mat if n.get_meta("mat") == "house" else open_mat
			parent.add_child(n)
		houses.restore(parent)
		return
	houses.poles = Wires3D.plan(map)
	houses.find(self, parent)
	Palisade3D.build(parent, map, open_mat)
	_sides(cells)
	_tops(cells)
	_openings(cells)
	_ends(cells)
	Wear3D.build(self, cells)
	for key in out:
		var b: MB = out[key]
		var mi := MeshInstance3D.new()
		mi.mesh = b.commit()
		mi.material_override = house_mat if key[2] else open_mat
		parent.add_child(Mats.tag(mi, "walls", "house" if key[2] else "open", null, key[3]))
	houses.build(parent)


func _i(c: Vector2i) -> int:
	return c.y * map.cw + c.x


## Rooms are floors under a roof, parted by walls and doorways. Whoever is in one wants to see all of it, so the walls right
## in front of it (toward the camera) go down; whatever else there is stays up.
func _rooms(cells: Array, doors: Dictionary) -> void:
	var n := map.cw * map.ch
	room_of.resize(n)
	alike.resize(n)
	bytes.resize(n)
	var gap := doors.duplicate()
	for c: Vector2i in cells:
		for d: Vector2i in [Vector2i(1, 0), Vector2i(0, 1)]:
			var run: Array[Vector2i] = []
			var q := c + d
			while run.size() < 4 and map.in_bounds(q) and map.wall_at(q) < 0:
				run.append(q)
				q += d
			if run.size() in [1, 2, 3] and map.wall_at(q) >= 0 and (_wall_end(c, -d) or _wall_end(q, d)):
				for g in run:
					gap[g] = true
	var id := 0
	var by_cell := {}
	for y in map.ch:
		for x in map.cw:
			if room[y * map.cw + x] == 0 or room_of[y * map.cw + x] > 0 or map.walls[y * map.cw + x] >= 0 or gap.has(Vector2i(x, y)):
				continue
			id += 1
			front[id] = {}
			room_of[y * map.cw + x] = id
			var todo: Array[Vector2i] = [Vector2i(x, y)]
			while not todo.is_empty():
				var q: Vector2i = todo.pop_back()
				for d: Vector2i in [Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1)]:
					var f := q + d
					if map.in_bounds(f) and (map.wall_at(f) >= 0 or gap.has(f)) and not front[id].has(_i(f)):
						front[id][_i(f)] = true
						by_cell.get_or_add(_i(f), []).append(id)
				for d: Vector2i in [Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0), Vector2i(0, -1)]:
					var f := q + d
					if _in(f) and map.wall_at(f) < 0 and not gap.has(f) and room_of[_i(f)] == 0:
						room_of[_i(f)] = id
						todo.append(f)
	var kinds := {}
	for i in by_cell:
		alike[i] = kinds.get_or_add(by_cell[i], kinds.size() + 1)
	for c: Vector2i in gap:
		var l: Array = []
		for d: Vector2i in [Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0), Vector2i(0, -1)]:
			var r := room_at(c + d)
			if r > 0 and not l.has(r):
				l.append(r)
		gaps[c] = l
	cut_img = Image.create_from_data(map.cw, map.ch, false, Image.FORMAT_R8, bytes)
	cut_tex = ImageTexture.create_from_image(cut_img)


## The free end of a wall that comes from direction d.
func _wall_end(c: Vector2i, d: Vector2i) -> bool:
	var s := Vector2i(d.y, d.x)
	return map.wall_at(c + d) >= 0 and map.wall_at(c + s) < 0 and map.wall_at(c - s) < 0


func room_at(c: Vector2i) -> int:
	return room_of[_i(c)] if map.in_bounds(c) else 0


func rooms_at(c: Vector2i) -> Array:
	var r := room_at(c)
	return [r] if r > 0 else gaps.get(c, [])


## Once a frame: the cell the player stands in, and those of people he can see (what hides them goes down as well, as long
## as he is indoors himself: from outside the house stays a house).
func follow(c: Vector2i, others: Array, dt: float) -> void:
	var now: Array = rooms_at(c).duplicate()
	if now.is_empty():
		seen.clear()
	else:
		var t := Game.ms()
		for q: Vector2i in others:
			for id in rooms_at(q):
				seen[id] = t + 1500
		for id in seen.keys():
			if seen[id] < t:
				seen.erase(id)
			elif not now.has(id):
				now.append(id)
		now.sort()
	if now != here:
		here = now
		want = {}
		for id in here:
			want.merge(front[id])
		for i in want:
			down.get_or_add(i, 0.0)
		moving = true
	houses.follow(here, dt)
	if not moving:
		return
	moving = false
	for i: int in down.keys():
		var to := 1.0 if want.has(i) else 0.0
		var k := move_toward(down[i], to, dt * 4.0)
		bytes[i] = int(smoothstep(0.0, 1.0, k) * 255.0)
		down[i] = k
		if k != to:
			moving = true
		elif k == 0.0:
			down.erase(i)
	cut_img.set_data(map.cw, map.ch, false, Image.FORMAT_R8, bytes)
	cut_tex.update(cut_img)


## How high a wall stands right now, and how high it will stand in a moment.
func height(c: Vector2i) -> float:
	return lerpf(H, KERB, bytes[_i(c)] / 255.0) if map.in_bounds(c) else H


func stands(c: Vector2i) -> float:
	return KERB if want.has(_i(c)) else H


func _in(c: Vector2i) -> bool:
	return map.in_bounds(c) and room[c.y * map.cw + c.x] > 0


func _at(fx: int, fy: int) -> bool:
	return fx >= 0 and fy >= 0 and fx < fw and fy < fh and fill[fy * fw + fx] == 1


func _pos(f: int) -> float:      # metre of the fine grid line f
	return (f / 3) + EDGE[f % 3]


func _house(c: Vector2i) -> bool:
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			if _in(c + Vector2i(dx, dy)):
				return true
	return false


func _mb(c: Vector2i, house: bool, h := -1) -> MB:
	h = houses.part_of(c) if h < 0 else h
	var key := [0 if h > 0 else c.x / CHUNK, 0 if h > 0 else c.y / CHUNK, house, h]
	if not out.has(key):
		out[key] = MB.new()
	return out[key]


## Side faces: gathered along each line of the fine grid, joined into runs.
func _sides(cells: Array) -> void:
	var runs := {}         # [axis, line, sign, kind, inside, window, house, chunk] -> sorted fine positions
	for c: Vector2i in cells:
		var kind := map.wall_at(c)
		var win := map.windows.has(c)
		var hs := _house(c)
		for j in 3:
			for i in 3:
				var fx := c.x * 3 + i
				var fy := c.y * 3 + j
				if not _at(fx, fy):
					continue
				for d in [[1, 0], [-1, 0], [0, 1], [0, -1]]:
					if _at(fx + d[0], fy + d[1]):
						continue
					# what this face looks at: the cell in front of it
					var lookx: int = c.x + (d[0] if (d[0] == 1 and i == 2) or (d[0] == -1 and i == 0) else 0)
					var looky: int = c.y + (d[1] if (d[1] == 1 and j == 2) or (d[1] == -1 and j == 0) else 0)
					var q := Vector2i(lookx, looky)
					if map.wall_at(q) >= 0:
						q = c + Vector2i(d[0], d[1])
						if map.wall_at(q) >= 0:      # an inner corner: the diagonal cell
							q = c + (Vector2i(d[0], [-1, 0, 1][j]) if d[0] != 0 else Vector2i([-1, 0, 1][i], d[1]))
					var ins := _in(q)
					var axis := 0 if d[0] != 0 else 1
					var line := (fx + (1 if d[0] > 0 else 0)) if axis == 0 else (fy + (1 if d[1] > 0 else 0))
					var key := [axis, line, d[0] + d[1], kind, ins, win, hs, (fy if axis == 0 else fx) / (CHUNK * 3), (fx if axis == 0 else fy) / (CHUNK * 3), houses.part_of(c)]
					runs.get_or_add(key, []).append(fy if axis == 0 else fx)
	for key in runs:
		var l: Array = runs[key]
		l.sort()
		var a: int = l[0]
		var last := a
		for k in range(1, l.size() + 1):
			if k < l.size() and l[k] == last + 1:
				last = l[k]
				continue
			_run(key, a, last + 1)
			if k < l.size():
				a = l[k]
				last = a


func _run(key: Array, f0: int, f1: int) -> void:
	var line := _pos(key[1])
	var a := _pos(f0)
	var e := _pos(f1)
	var st: Array = STYLE.get(key[3], STYLE[0])
	var ins: bool = key[4]
	var o := 5 if ins else 0
	var cx := int(line) if key[0] == 0 else int(a)
	var cy := int(a) if key[0] == 0 else int(line)
	var chunk := Vector2i(key[8] * CHUNK, key[7] * CHUNK) if key[0] == 0 else Vector2i(key[7] * CHUNK, key[8] * CHUNK)
	var b := _mb(chunk, key[6], key[9])
	var tint: Color = st[o + 1]
	var o2: Array = st.slice(o, o + 5)
	if not ins:                                   # every house its own colour
		var sk := houses.skin_of(Vector2i((int(key[1]) - (1 if key[2] > 0 else 0)) / 3, f0 / 3) if key[0] == 0 else Vector2i(f0 / 3, (int(key[1]) - (1 if key[2] > 0 else 0)) / 3))
		if not sk.is_empty():
			o2 = sk
			tint = sk[1]
	if ins and town and key[3] in [4, 5]:         # every flat its own wall paper
		var r := hash(Vector2i(cx / 12, cy / 12)) % 5
		tint = [Color(0.5, 0.48, 0.42), Color(0.43, 0.5, 0.45), Color(0.45, 0.49, 0.54), Color(0.54, 0.46, 0.42), Color(0.52, 0.5, 0.5)][r]
	var parts: Array = [[0.0, H]]
	if key[5]:
		parts = [[0.0, LOW], [HIGH, H]]
	var band: float = o2[2]
	# pieces that do not go down together
	var across := (int(key[1]) - (1 if key[2] > 0 else 0)) / 3
	var g0 := f0
	while g0 < f1:
		var own := Vector2i(across, g0 / 3) if key[0] == 0 else Vector2i(g0 / 3, across)
		var g1 := g0 + 1
		while g1 < f1 and alike[_i(Vector2i(across, g1 / 3) if key[0] == 0 else Vector2i(g1 / 3, across))] == alike[_i(own)]:
			g1 += 1
		var of := Vector2(_pos(g0), _pos(g1))
		for p in parts:
			if band > p[0] and band < p[1]:
				_face(b, key, a, e, line, p[0], band, o2[3], o2[4], own, of)
				_face(b, key, a, e, line, band, p[1], o2[0], tint, own, of)
			elif band >= p[1]:
				_face(b, key, a, e, line, p[0], p[1], o2[3], o2[4], own, of)
			else:
				_face(b, key, a, e, line, p[0], p[1], o2[0], tint, own, of)
		g0 = g1


## One rectangle of a side that runs from a to e: u along the wall, v from the top down. own: the cell it goes down with
## (UV2.y tells the shader), of: only this part of it.
func _face(b: MB, key: Array, a: float, e: float, line: float, y0: float, y1: float, lay: int, col: Color, own: Vector2i, of := Vector2(-1, -1)) -> void:
	var x0 := a if of.x < 0.0 else of.x
	var x1 := e if of.x < 0.0 else of.y
	var sgn: int = key[2]
	var nn := Vector3(sgn, 0, 0) if key[0] == 0 else Vector3(0, 0, sgn)
	var ln := e - a
	var i := b.v.size()
	b.gloss = 0.5
	b.metal = -1.0
	var sd := 7 if lay in [MB.BRICK, MB.LOGS, MB.SIDING, MB.PLANKS] else (hash(Vector3i(int(line * 5.0), key[0], key[3])) & 127)
	for q in [[x0, y0], [x1, y0], [x1, y1], [x0, y1]]:
		var p := Vector3(line, q[1], q[0]) if key[0] == 0 else Vector3(q[0], q[1], line)
		b._put(p, nn, col, Vector2(q[0] - a, H - q[1]), Vector2(ln, -2.0 - _i(own)), lay, sd)
	# clockwise seen from outside
	var ccw := (sgn > 0) if key[0] == 1 else (sgn < 0)
	if ccw:
		b.ix.append_array([i, i + 2, i + 1, i, i + 3, i + 2])
	else:
		b.ix.append_array([i, i + 1, i + 2, i, i + 2, i + 3])


func _flat(b: MB, x0: float, z0: float, x1: float, z1: float, y: float, up: bool, lay: int, col: Color, own: Vector2i) -> void:
	var i := b.v.size()
	for q in [[x0, z0], [x1, z0], [x1, z1], [x0, z1]]:
		b._put(Vector3(q[0], y, q[1]), Vector3(0, 1 if up else -1, 0), col, Vector2(q[0], q[1]), Vector2(-1, -2.0 - _i(own)), lay, 3)
	if up:
		b.ix.append_array([i, i + 1, i + 2, i, i + 2, i + 3])
	else:
		b.ix.append_array([i, i + 2, i + 1, i, i + 3, i + 2])


## The upper side: strips along x, joined over neighbouring cells of the same kind.
func _tops(cells: Array) -> void:
	var done := {}
	for c: Vector2i in cells:
		var hs := _house(c)
		var kind := map.wall_at(c)
		for j in 3:
			var fy := c.y * 3 + j
			for i in 3:
				var fx := c.x * 3 + i
				var id := fy * fw + fx
				if done.has(id) or not _at(fx, fy):
					continue
				var x := fx
				while _at(x, fy) and not done.has(fy * fw + x) and x / 3 / CHUNK == fx / 3 / CHUNK:
					var cc := Vector2i(x / 3, c.y)
					if map.wall_at(cc) != kind or _house(cc) != hs or houses.part_of(cc) != houses.part_of(c) or alike[_i(cc)] != alike[_i(c)]:
						break
					done[fy * fw + x] = true
					x += 1
				var b := _mb(c, hs)
				var st: Array = STYLE.get(kind, STYLE[0])
				_flat(b, _pos(fx), _pos(fy), _pos(x), _pos(fy + 1), H, true, MB.CONCRETE if hs else st[0], CUT_COL if hs else (st[1] as Color).darkened(0.15), c)


## Sills, lintels and the jambs of windows.
func _openings(cells: Array) -> void:
	for c: Vector2i in cells:
		if not map.windows.has(c):
			continue
		var b := _mb(c, true)
		var along_x := map.wall_at(c + Vector2i(1, 0)) >= 0 or map.wall_at(c - Vector2i(1, 0)) >= 0
		var x0 := c.x + (0.0 if along_x else 0.2)
		var x1 := c.x + (1.0 if along_x else 0.8)
		var z0 := c.y + (0.2 if along_x else 0.0)
		var z1 := c.y + (0.8 if along_x else 1.0)
		_flat(b, x0, z0, x1, z1, LOW, true, MB.CONCRETE, Color(0.45, 0.45, 0.44), c)
		_flat(b, x0, z0, x1, z1, HIGH, false, MB.CONCRETE, Color(0.4, 0.4, 0.4), c)
		for s in [-1, 1]:
			var q := c + (Vector2i(s, 0) if along_x else Vector2i(0, s))
			if map.wall_at(q) < 0 or map.windows.has(q):
				continue
			var at := (c.x if along_x else c.y) + (1.0 if s > 0 else 0.0)
			var key := [0 if along_x else 1, 0, -s, map.wall_at(c), true, false, true, 0, 0]
			_face(b, key, (c.y if along_x else c.x) + 0.2, (c.y if along_x else c.x) + 0.8, at, LOW, HIGH, MB.PLASTER, Color(0.45, 0.44, 0.42), q)


## Where two pieces meet that do not go down together, both get an end: one of them shows when the other is down.
func _ends(cells: Array) -> void:
	for c: Vector2i in cells:
		for ax in 2:
			var q := c + (Vector2i(1, 0) if ax == 0 else Vector2i(0, 1))
			if map.wall_at(q) < 0 or map.palisade.has(q) or alike[_i(c)] == alike[_i(q)]:
				continue
			var touch: Array = []          # of the three strips of the border, those with wall on both sides
			for j in 3:
				touch.append(_at(c.x * 3 + 2, c.y * 3 + j) and _at(q.x * 3, q.y * 3 + j) if ax == 0
					else _at(c.x * 3 + j, c.y * 3 + 2) and _at(q.x * 3 + j, q.y * 3))
			var j0 := 0
			while j0 < 3:
				if not touch[j0]:
					j0 += 1
					continue
				var j1 := j0
				while j1 < 3 and touch[j1]:
					j1 += 1
				var o := c.y if ax == 0 else c.x
				for own: Vector2i in [c, q]:
					var parts := [[0.0, LOW], [HIGH, H]] if map.windows.has(c) or map.windows.has(q) else [[0.0, H]]
					for p in parts:
						_face(_mb(own, _house(own)), [ax, 0, 1 if own == c else -1, map.wall_at(own)], o + EDGE[j0], o + EDGE[j1],
							q.x if ax == 0 else q.y, p[0], p[1], MB.CONCRETE, END_COL, own)
				j0 = j1
