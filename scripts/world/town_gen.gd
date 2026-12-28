class_name TownGen
extends MapGen
## Region 2, 白塔镇: an evacuated town in the first snow. Two east-west and three north-south streets cut it into
## eight blocks; each block is a "lot" with its own content (town square, school, clinic and shops, police station,
## flats, garage, houses, park, substation). The walled White Tower institute fills the far side of the north street.
## Every place the story needs is on every map; where it lies, the rooms, the furniture, the loot and the enemies
## change with the seed.

var W := 264                # cells; the institute has a map of its own size
var H := 190
const T := MapData.T
const PLASTER := 4
const PANEL := 5
const LAB := 6
const PAINTED := 7     # inner walls: white over green oil paint
const LAMP_COL := Color(1.0, 0.82, 0.56)
const COLD := Color(0.78, 0.92, 1.0)

var v: Array[int] = []      # centres of the north-south streets (cells), west to east
var h: Array[int] = []      # centres of the east-west streets, north to south
var ave := 0                # centre of the avenue that leads to the gate of the institute
var v_top := 0              # where the north-south streets begin (the avenue goes on to the north)
var keep := {}              # cells that must stay walkable (doorways, paths)
var used := {}              # cells with something on them, solid or not
var out_doors: Array = []   # {c, d, n, r, w}: outer doors (cell, along, outwards, building rect, width)
var stores: Array = []      # footprints (cells) of furniture that can be searched: one side has to stay free
var own_side := false       # the piece being placed is such furniture itself


func generate_town(seed_: int) -> MapData:
	rng.seed = seed_
	noise.seed = seed_
	noise.frequency = 0.035
	m = MapData.new()
	m.setup(W, H)
	m.region = "town"
	m.zone_name = "白塔镇"
	m.terrain.fill(T.SNOW)
	v = [33 + rng.randi_range(-2, 2), 86 + rng.randi_range(-2, 2), 139, 192 + rng.randi_range(-2, 2), 231]
	h = [40, 82, 124, 166]
	ave = v[2]
	v_top = h[0]
	_town_streets()
	_exits()
	_gatehouse()
	_blocks()
	_street_life()
	_wild()
	_strays()
	_map_border()
	_settle()
	_outer_woods()
	m.roads = road_pts
	return m


# ================================================================== streets
func _town_streets() -> void:
	for i in v.size():
		var hw := _half(i)
		var y0 := 0 if v[i] == ave else v_top
		m.paint_rect_cells(Rect2i(v[i] - hw - 2, y0, hw * 2 + 5, H - y0), T.CONCRETE)
	for y in h:
		m.paint_rect_cells(Rect2i(0, y - 4, W, 9), T.CONCRETE)
	for i in v.size():
		var hw := _half(i)
		var y0 := 0 if v[i] == ave else v_top
		m.paint_rect_cells(Rect2i(v[i] - hw, y0, hw * 2 + 1, H - y0), T.ASPHALT)
	for y in h:
		m.paint_rect_cells(Rect2i(0, y - 2, W, 5), T.ASPHALT)
	# centre lines (worn, part of them under the snow) and zebra crossings
	var paint := Color(0.74, 0.74, 0.7)
	for y in h:
		for x in range(1, W - 1, 3):
			if _near_crossing(Vector2i(x, y), 5) or rng.randf() < 0.3:
				continue
			m.marks.append([Rect2(x * C, y * C + 7, 22, 2), paint])
	for i in v.size():
		var y0 := 0 if v[i] == ave else v_top
		for y in range(y0 + 5, H - 1, 3):
			if _near_crossing(Vector2i(v[i], y), 5) or rng.randf() < 0.3:
				continue
			m.marks.append([Rect2(v[i] * C + 7, y * C, 2, 22), paint])
		for y in h:
			var hw := _half(i)
			for k in range(-hw, hw + 1):
				for s in [-1, 1]:
					if y == y0 and s < 0:
						continue
					if rng.randf() < 0.8:
						m.marks.append([Rect2((v[i] + k) * C + 4, (y + s * 4) * C - 8, 8, 30), paint])
	for y in h:
		road_pts.append([Vector2(-40, y * C + 8), Vector2(W * C + 40, y * C + 8)])
	for i in v.size():
		var pts: Array = [Vector2(v[i] * C + 8, -40.0 if v[i] == ave else v_top * C + 8.0)]
		for y in h:
			if y > v_top or v[i] == ave:
				pts.append(Vector2(v[i] * C + 8, y * C + 8))
		pts.append(Vector2(v[i] * C + 8, H * C + 40))
		road_pts.append(pts)


func _half(i: int) -> int:
	return 3 if v[i] == ave else 2


func _near_crossing(c: Vector2i, d: int) -> bool:
	for x in v:
		for y in h:
			if absi(c.x - x) <= d and absi(c.y - y) <= d:
				return true
	return false


func _is_street(c: Vector2i) -> bool:
	var t := m.get_t(c.x * 2, c.y * 2)
	return t == T.ASPHALT or t == T.CONCRETE


# ================================================================== building blocks
func _perimeter(r: Rect2i, mat: int) -> void:
	for x in range(r.position.x, r.end.x):
		m.set_wall(Vector2i(x, r.position.y), mat)
		m.set_wall(Vector2i(x, r.end.y - 1), mat)
	for y in range(r.position.y, r.end.y):
		m.set_wall(Vector2i(r.position.x, y), mat)
		m.set_wall(Vector2i(r.end.x - 1, y), mat)


func _shell(r: Rect2i, mat: int, floor_t: int, roof := 1) -> void:
	m.paint_rect_cells(r, floor_t)
	m.paint_inside(r, roof)
	_perimeter(r, mat)
	reserved.append(r)


## A house of rooms joined by doorways. sides: outer doors, e.g. "SN". Returns the rooms (floor rects).
func _house(r: Rect2i, mat: int, floor_t: int, sides: String, limit := 40, mn := 4, win := true) -> Array:
	_shell(r, mat, floor_t)
	var rooms: Array = []
	_split(Rect2i(r.position + Vector2i.ONE, r.size - Vector2i(2, 2)), PAINTED, mn, limit, rooms)
	var made := 0
	for i in sides.length():
		if _door(r, sides[i]).x >= 0:
			made += 1
	if made == 0:
		for s in ["S", "E", "N", "W"]:
			if _door(r, s).x >= 0:
				break
	if win:
		_windows(r)
	return rooms


func _split(r: Rect2i, mat: int, mn: int, limit: int, out: Array) -> void:
	var can_v := r.size.x >= mn * 2 + 1
	var can_h := r.size.y >= mn * 2 + 1
	if (not can_v and not can_h) or r.size.x * r.size.y <= limit:
		out.append(r)
		return
	var vert := can_v and (not can_h or r.size.x > r.size.y or (r.size.x == r.size.y and rng.randf() < 0.5))
	for tries in 14:
		if vert:
			var x := r.position.x + rng.randi_range(mn, r.size.x - mn - 1)
			# a new wall never ends in a doorway
			if m.wall_at(Vector2i(x, r.position.y - 1)) < 0 or m.wall_at(Vector2i(x, r.end.y)) < 0:
				continue
			var g := rng.randi_range(r.position.y, r.end.y - 2)
			for y in range(r.position.y, r.end.y):
				if y != g and y != g + 1:
					m.set_wall(Vector2i(x, y), mat)
				else:
					for dx in range(-1, 2):
						keep[Vector2i(x + dx, y)] = true
			_split(Rect2i(r.position, Vector2i(x - r.position.x, r.size.y)), mat, mn, limit, out)
			_split(Rect2i(Vector2i(x + 1, r.position.y), Vector2i(r.end.x - x - 1, r.size.y)), mat, mn, limit, out)
		else:
			var y := r.position.y + rng.randi_range(mn, r.size.y - mn - 1)
			if m.wall_at(Vector2i(r.position.x - 1, y)) < 0 or m.wall_at(Vector2i(r.end.x, y)) < 0:
				continue
			var g := rng.randi_range(r.position.x, r.end.x - 2)
			for x in range(r.position.x, r.end.x):
				if x != g and x != g + 1:
					m.set_wall(Vector2i(x, y), mat)
				else:
					for dy in range(-1, 2):
						keep[Vector2i(x, y + dy)] = true
			_split(Rect2i(r.position, Vector2i(r.size.x, y - r.position.y)), mat, mn, limit, out)
			_split(Rect2i(Vector2i(r.position.x, y + 1), Vector2i(r.size.x, r.end.y - y - 1)), mat, mn, limit, out)
		return
	out.append(r)


## Rooms on both sides of a corridor that runs the length of the house (outer doors at both ends of it and one on
## the south side through the "hall"). Returns {n: [rooms], s: [rooms], hall: Rect2i, cor: Rect2i}.
func _corridor_house(r: Rect2i, mat: int, floor_t: int, wmin: int, wmax: int, cor_h := 2, roof := 1, win := true) -> Dictionary:
	_shell(r, mat, floor_t, roof)
	var inner := PAINTED if mat != LAB else LAB
	var y0 := r.position.y + (r.size.y - cor_h) / 2
	var cor := Rect2i(r.position.x + 1, y0, r.size.x - 2, cor_h)
	var out := {"n": [], "s": [], "cor": cor, "hall": Rect2i()}
	for side in ["n", "s"]:
		var wy := y0 - 1 if side == "n" else y0 + cor_h
		var ry := r.position.y + 1 if side == "n" else y0 + cor_h + 1
		var rh := (y0 - 1 - ry) if side == "n" else (r.end.y - 1 - ry)
		for x in range(r.position.x + 1, r.end.x - 1):
			m.set_wall(Vector2i(x, wy), inner)
		var rx := r.position.x + 1
		var end := r.end.x - 1
		while rx < end:
			var w := rng.randi_range(wmin, wmax)
			if end - (rx + w) < wmin + 1:
				w = end - rx
			var room := Rect2i(rx, ry, w, rh)
			out[side].append(room)
			var gx := rx + rng.randi_range(0, maxi(0, w - 2))
			for k in 2:
				m.set_wall(Vector2i(gx + k, wy), -1)
				for dy in range(-1, 2):
					keep[Vector2i(gx + k, wy + dy)] = true
			rx += w
			if rx < end:
				for yy in range(ry, ry + rh):
					m.set_wall(Vector2i(rx, yy), inner)
				rx += 1
	# the hall: the south room nearest the middle opens to the corridor and to the street
	var mid := r.position.x + r.size.x / 2
	var hall: Rect2i = out.s[0]
	for rm in out.s:
		if absi(rm.get_center().x - mid) < absi(hall.get_center().x - mid):
			hall = rm
	out.hall = hall
	out.s.erase(hall)
	for x in range(hall.position.x, hall.end.x):
		m.set_wall(Vector2i(x, y0 + cor_h), -1)
		keep[Vector2i(x, y0 + cor_h)] = true
	var dx := hall.position.x + (hall.size.x - 2) / 2
	_open_door(Vector2i(dx, r.end.y - 1), Vector2i(1, 0), Vector2i(0, 1), 2, r)
	_open_door(Vector2i(r.position.x, y0), Vector2i(0, 1), Vector2i(-1, 0), cor_h, r)
	_open_door(Vector2i(r.end.x - 1, y0), Vector2i(0, 1), Vector2i(1, 0), cor_h, r)
	for c in _cells(cor):
		keep[c] = true
	if win:
		_windows(r)
	return out


func _cells(r: Rect2i) -> Array:
	var out: Array = []
	for y in range(r.position.y, r.end.y):
		for x in range(r.position.x, r.end.x):
			out.append(Vector2i(x, y))
	return out


func _open_door(c: Vector2i, d: Vector2i, n: Vector2i, w: int, r: Rect2i) -> void:
	for k in w:
		m.set_wall(c + d * k, -1)
		for j in range(-2, 3):
			keep[c + d * k + n * j] = true
	out_doors.append({"c": c, "d": d, "n": n, "r": r, "w": w})


func _door(r: Rect2i, side: String, w := 2) -> Vector2i:
	for tries in 40:
		var c := Vector2i.ZERO
		var d := Vector2i(1, 0)
		var n := Vector2i(0, 1)
		match side:
			"N":
				c = Vector2i(rng.randi_range(r.position.x + 2, r.end.x - 2 - w), r.position.y)
				n = Vector2i(0, -1)
			"S":
				c = Vector2i(rng.randi_range(r.position.x + 2, r.end.x - 2 - w), r.end.y - 1)
			"W":
				c = Vector2i(r.position.x, rng.randi_range(r.position.y + 2, r.end.y - 2 - w))
				d = Vector2i(0, 1)
				n = Vector2i(-1, 0)
			_:
				c = Vector2i(r.end.x - 1, rng.randi_range(r.position.y + 2, r.end.y - 2 - w))
				d = Vector2i(0, 1)
				n = Vector2i(1, 0)
		var ok := true
		for k in w:
			if m.wall_at(c + d * k) < 0 or m.wall_at(c + d * k - n) >= 0 or m.is_solid(c + d * k + n):
				ok = false
		if ok:
			_open_door(c, d, n, w, r)
			return c
	return Vector2i(-1, -1)


## Pairs of window cells along the outer walls wherever a room lies behind them.
func _windows(r: Rect2i, every := 4) -> void:
	for side in 4:
		var n: Vector2i = [Vector2i(0, -1), Vector2i(0, 1), Vector2i(-1, 0), Vector2i(1, 0)][side]
		var d := Vector2i(1, 0) if side < 2 else Vector2i(0, 1)
		var o: Vector2i = [r.position, Vector2i(r.position.x, r.end.y - 1), r.position, Vector2i(r.end.x - 1, r.position.y)][side]
		var ln := r.size.x if side < 2 else r.size.y
		var i := 2
		while i < ln - 3:
			var ok := true
			for k in 2:
				var c := o + d * (i + k)
				if m.wall_at(c) < 0 or m.wall_at(c - n) >= 0 or m.wall_at(c + n) >= 0:
					ok = false
			if ok and m.wall_at(o + d * (i - 1)) >= 0 and m.wall_at(o + d * (i + 2)) >= 0:
				m.windows[o + d * i] = true
				m.windows[o + d * (i + 1)] = true
				i += every + rng.randi_range(0, 1)
			else:
				i += 1


func _sign(text: String, dr: Dictionary, col := Color(0.2, 0.34, 0.44)) -> void:
	if dr.is_empty():
		return
	var c: Vector2i = dr.c
	var d: Vector2i = dr.d
	var n: Vector2i = dr.n
	var p := (Vector2(c) + Vector2(0.5, 0.5) + Vector2(d) * (int(dr.w) - 1) * 0.5 + Vector2(n) * 0.5) * C
	m.signs.append({"text": text, "pos": p, "rot": {Vector2i(0, 1): 0, Vector2i(1, 0): 1, Vector2i(0, -1): 2, Vector2i(-1, 0): 3}[n], "col": col})


## The outer door of house r that faces n (or any).
func _door_of(r: Rect2i, n := Vector2i(0, 1)) -> Dictionary:
	var any := {}
	for dr in out_doors:
		if dr.r == r:
			any = dr
			if dr.n == n:
				return dr
	return any


# ================================================================== furniture
func _size_of(model: String, rot: int) -> Vector2i:
	var inf: Array = Models3D.INFO[model]
	return Vector2i(inf[0], inf[1]) if rot % 2 == 0 else Vector2i(inf[1], inf[0])


## Would making `cells` solid cut off any free cell of the area (doorways in its walls included)?
func _cuts(area: Rect2i, cells: Array) -> bool:
	var a := area.grow(1)
	var blocked := {}
	for c in cells:
		blocked[c] = true
	var free := 0
	var start := Vector2i(-1, -1)
	for y in range(a.position.y, a.end.y):
		for x in range(a.position.x, a.end.x):
			var c := Vector2i(x, y)
			if m.is_solid(c) or blocked.has(c):
				continue
			free += 1
			if start.x < 0:
				start = c
	if free == 0:
		return true
	var seen := {start: true}
	var q: Array = [start]
	while not q.is_empty():
		var c: Vector2i = q.pop_back()
		for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var n: Vector2i = c + d
			if seen.has(n) or not a.has_point(n) or m.is_solid(n) or blocked.has(n):
				continue
			seen[n] = true
			q.append(n)
	if seen.size() != free:
		return true
	for s in stores:
		if a.intersects(s) and not _side_free(s, seen):
			return true
	if own_side:
		var r := Rect2i(cells[0], Vector2i.ONE)
		for c in cells:
			r = r.expand(c).expand(c + Vector2i.ONE)
		return not _side_free(r, seen)
	return false


func _side_free(r: Rect2i, seen: Dictionary) -> bool:
	for x in range(r.position.x, r.end.x):
		if seen.has(Vector2i(x, r.position.y - 1)) or seen.has(Vector2i(x, r.end.y)):
			return true
	for y in range(r.position.y, r.end.y):
		if seen.has(Vector2i(r.position.x - 1, y)) or seen.has(Vector2i(r.end.x, y)):
			return true
	return false


## Put a model with its top-left cell at c. area: the room or yard that must stay connected (empty: not checked).
func _put(model: String, c: Vector2i, rot := 0, area := Rect2i()) -> bool:
	var sz := _size_of(model, rot)
	var cells: Array = []
	for y in sz.y:
		for x in sz.x:
			var q := c + Vector2i(x, y)
			if not m.in_bounds(q) or m.is_solid(q) or keep.has(q) or used.has(q):
				return false
			cells.append(q)
	var cover: int = Models3D.INFO[model][2]
	if cover > 0 and area.size.x > 0 and _cuts(area, cells):
		return false
	for q in cells:
		used[q] = true
		if cover > 0:
			m.set_solid(q)
	m.props.append({"kind": "model", "m": model, "pos": (Vector2(c) + Vector2(sz) * 0.5) * C, "rot": rot, "size": sz})
	return true


## Back to a wall of the room. sides: letters to draw from (north and west walls are the ones the camera sees).
func _against(room: Rect2i, model: String, sides := "NNNWWWES", tries := 26) -> bool:
	for t in tries:
		var s := sides[rng.randi() % sides.length()]
		var rot: int = {"N": 0, "W": 1, "S": 2, "E": 3}[s]
		var sz := _size_of(model, rot)
		if sz.x > room.size.x or sz.y > room.size.y:
			continue
		var c := Vector2i.ZERO
		match s:
			"N": c = Vector2i(rng.randi_range(room.position.x, room.end.x - sz.x), room.position.y)
			"S": c = Vector2i(rng.randi_range(room.position.x, room.end.x - sz.x), room.end.y - sz.y)
			"W": c = Vector2i(room.position.x, rng.randi_range(room.position.y, room.end.y - sz.y))
			_: c = Vector2i(room.end.x - sz.x, rng.randi_range(room.position.y, room.end.y - sz.y))
		if _put(model, c, rot, room):
			return true
	return false


func _middle(room: Rect2i, model: String, tries := 12, rot := -1) -> bool:
	for t in tries:
		var rr := rot if rot >= 0 else rng.randi() % 4
		var sz := _size_of(model, rr)
		var mg := 1 if room.size.x - sz.x >= 2 and room.size.y - sz.y >= 2 else 0
		if room.size.x - sz.x < mg * 2 or room.size.y - sz.y < mg * 2:
			continue
		var c := Vector2i(rng.randi_range(room.position.x + mg, room.end.x - sz.x - mg), rng.randi_range(room.position.y + mg, room.end.y - sz.y - mg))
		if _put(model, c, rr, room):
			return true
	return false


## A piece of furniture that can be searched.
func _store(room: Rect2i, model: String, kind: String, n := -1, sides := "NNNWWWES", key := "") -> bool:
	own_side = true
	var ok := _against(room, model, sides)
	own_side = false
	if not ok:
		return false
	var pr: Dictionary = m.props[-1]
	stores.append(Rect2i(Vector2i(((pr.pos as Vector2) / C - Vector2(pr.size) * 0.5).round()), pr.size))
	var d := {"kind": kind, "pos": pr.pos, "sprite": "", "model": model,
		"loot": Items.roll_loot(kind, n if n > 0 else rng.randi_range(1, 3), rng)}
	if key != "":
		d["key"] = key
	m.containers.append(d)
	return true


## A loose crate / box on the floor (sprite containers, as in the forest).
func _crate(room: Rect2i, kind: String, sprite := "crate", n := -1) -> bool:
	for t in 30:
		var c := _rand_inside(room, 0)
		if m.is_solid(c) or keep.has(c) or used.has(c) or _cuts(room, [c]):
			continue
		used[c] = true
		_container(kind, c, sprite, n)
		return true
	return false


## Crates and ammunition boxes are 3D models here.
func _container(kind: String, c: Vector2i, sprite := "crate", n := -1) -> void:
	super(kind, c, sprite, n)
	var d: Dictionary = m.containers[-1]
	d["sprite"] = ""
	d["model"] = {"ammo_box": "ammobox"}.get(sprite, "woodcrate")
	m.props.append({"kind": "model", "m": d.model, "pos": d.pos, "rot": rng.randi() % 4, "size": Vector2i(1, 1)})


func _light(p: Vector2, col: Color, e: float, r: float, opts := {}) -> void:
	var d := {"pos": p, "color": col, "energy": e, "radius": r, "flicker": false}
	d.merge(opts, true)
	m.lights.append(d)


func _furnish(room: Rect2i, type: String) -> void:
	var big := room.size.x * room.size.y >= 30
	match type:
		"living":
			_middle(room, "rug", 8)
			_against(room, "sofa", "NNWW")
			_against(room, "tv", "EESS")
			_store(room, "cabinet", "home")
			if big:
				_against(room, "bookshelf", "NNWW")
				_middle(room, "table", 6)
			if rng.randf() < 0.5:
				_against(room, "armchair")
		"kitchen":
			_store(room, "fridge", "home", rng.randi_range(1, 3), "NNWW")
			_against(room, "stove", "NNNW")
			_against(room, "kitchen", "NNNW")
			_middle(room, "table", 8)
			if big:
				_store(room, "cabinet", "home", 2)
		"bed":
			_against(room, "bed", "NNNW")
			if big:
				_against(room, "bed", "NNNW")
			_store(room, "wardrobe", "home")
			if rng.randf() < 0.5:
				_against(room, "desk")
		"kids":
			_against(room, "bunk", "NNWW")
			_middle(room, "rug", 6)
			_store(room, "wardrobe", "home")
			_against(room, "toybox")
		"office":
			_middle(room, "desk", 10)
			if big:
				_middle(room, "desk", 10)
			_store(room, "filecab", "office")
			if rng.randf() < 0.6:
				_store(room, "filecab", "office", 1)
			if rng.randf() < 0.6:
				_against(room, "bookshelf", "NNWW")
		"class":
			_classroom(room)
		"ward":
			for i in clampi(room.size.x / 3, 2, 4):
				_against(room, "hbed", "NNNS")
			_store(room, "medcab", "clinic", rng.randi_range(1, 2))
			if rng.randf() < 0.6:
				_against(room, "screen", "WE")
		"reception":
			_middle(room, "counter", 10, 0)
			_against(room, "benchin", "NNWWE")
			_store(room, "medcab", "clinic", 1)
		"surgery":
			_middle(room, "optable", 12)
			_store(room, "medcab", "clinic", rng.randi_range(2, 3))
			_store(room, "medcab", "clinic", 1)
			_against(room, "labbench", "NNWW")
		"shop":
			_shopfloor(room)
		"storage":
			_store(room, "shelf", "shop", 2, "NNWW")
			_crate(room, "shop")
			if big:
				_crate(room, "crate")
				_against(room, "pallet")
		"cells":
			_against(room, "bunk", "NNWW")
			if big:
				_against(room, "bunk", "NNWW")
			_middle(room, "chair", 6)
		"armory":
			_store(room, "locker", "police", rng.randi_range(2, 3), "NNWW")
			_store(room, "locker", "police", 2, "NNWW")
			_store(room, "locker", "weapons", 2, "NNWW")
			_crate(room, "weapons", "ammo_box", 3)
		"workshop":
			_store(room, "toolrack", "garage", rng.randi_range(2, 3), "NNWW")
			_store(room, "toolrack", "garage", 2, "NNWW")
			_against(room, "tyres")
			_crate(room, "crate")
		"bunks":
			for i in clampi(room.size.x / 3, 2, 6):
				_against(room, "bunk", "NNNS")
			_store(room, "locker", "raider", 2, "WWE")
			_store(room, "locker", "weapons", 1, "WWE")
			_middle(room, "table", 8)
		"lab":
			_middle(room, "labbench", 12)
			_against(room, "labbench", "NNWW")
			_store(room, "labcab", "lab", rng.randi_range(1, 2), "NNWW")
			if rng.randf() < 0.65:
				_against(room, "tank", "NNW")
			if big and rng.randf() < 0.5:
				_store(room, "labcab", "lab", 1)
		"tanks":
			for i in clampi(room.size.x / 3, 2, 5):
				_against(room, "tank", "NNNNWE")
			_middle(room, "console", 10)
			_store(room, "labcab", "lab", 2)


func _classroom(room: Rect2i) -> void:
	# blackboard on the north wall, desks in rows facing it
	var bx := room.position.x + (room.size.x - 3) / 2
	if room.size.x >= 5:
		m.props.append({"kind": "model", "m": "blackboard", "pos": Vector2((bx + 1.5) * C, room.position.y * C + 3), "rot": 0, "size": Vector2i(3, 1)})
	for y in range(room.position.y + 2, room.end.y - 1, 2):
		for x in range(room.position.x + 1, room.end.x - 1, 2):
			if rng.randf() < 0.82:
				_put("sdesk", Vector2i(x, y), 2, room)
	_store(room, "bookshelf", "office", 1, "WWE")


func _shopfloor(room: Rect2i) -> void:
	_put("counter", Vector2i(room.position.x + 1, room.end.y - 3), 0, room)
	for y in range(room.position.y + 1, room.end.y - 4, 3):
		for x in range(room.position.x + 1, room.end.x - 3, 4):
			if rng.randf() < 0.85 and _put("shopshelf", Vector2i(x, y), 0, room) and rng.randf() < 0.45:
				var pr: Dictionary = m.props[-1]
				m.containers.append({"kind": "shop", "pos": pr.pos, "sprite": "", "model": "shopshelf",
					"loot": Items.roll_loot("shop", rng.randi_range(1, 3), rng)})
	_store(room, "fridge", "shop", 2, "NNW")


# ================================================================== people
func _mob(kind: String, area: Rect2i, n: int, g := -1, wid := "") -> void:
	if g < 0:
		g = m.pois.size() + 20
	for i in n:
		for t in 30:
			var c := _rand_inside(area, 0)
			if m.is_solid(c):
				continue
			var d := {"kind": kind, "pos": m.cell_center(c), "group": g}
			if wid != "":
				d["weapon"] = wid
			m.enemies.append(d)
			break


func _guards(area: Rect2i, n: int, g: int, officer := false) -> void:
	var guns := ["kr5", "kr5", "kr7", "vk9", "toz12", "rl75"]
	for i in n:
		_mob("tower_guard", area, 1, g, guns[rng.randi() % guns.size()])
	if officer:
		_mob("tower_officer", area, 1, g, "vk9" if rng.randf() < 0.5 else "kr5")


# ================================================================== town blocks
## Six columns by three rows of lots between the streets, houses in the woods to the north, the railway in the south. What the
## story goes to lies in the north and in the middle, most raids begin in the south.
func _blocks() -> void:
	var xs: Array = []
	for i in v.size() + 1:
		var x0 := 3 if i == 0 else v[i - 1] + _half(i - 1) + 4
		var x1 := W - 4 if i == v.size() else v[i] - _half(i) - 4
		xs.append([x0, x1])
	var lots := [
		["substation", "clinic", "culture", "police", "houses", "park"],
		["flats", "school", "square", "factory", "garage", "houses"],
		["market", "estate", "hotel", "fire", "gasstation", "depot"]]
	for yi in lots.size():
		for xi in xs.size():
			call("_lot_" + lots[yi][xi], Rect2i(xs[xi][0], h[yi] + 6, xs[xi][1] - xs[xi][0] + 1, h[yi + 1] - h[yi] - 11))
	_sanatorium(Rect2i(xs[4][0] - 26, 8, 40, 24))
	_lot_houses(Rect2i(xs[1][0] + 4, 7, 30, 26))
	_railway(xs)


func _poi(name_: String, r: Rect2i) -> int:
	m.pois.append({"name": name_, "rect": r})
	return m.pois.size()


## Town square with the town hall: statue, benches, the evacuation point with its tents and a bus.
func _lot_square(r: Rect2i) -> void:
	var hall := Rect2i(r.position.x + (r.size.x - 25) / 2, r.position.y, 25, 12)
	var sq := Rect2i(r.position.x, hall.end.y + 1, r.size.x, r.end.y - hall.end.y - 1)
	m.paint_rect_cells(sq, T.CONCRETE)
	m.paint_rect_cells(Rect2i(hall.position.x, hall.end.y, hall.size.x, 1), T.CONCRETE)
	reserved.append(sq)
	var g := _poi("镇公所", hall)
	var ch := _corridor_house(hall, PLASTER, T.WOOD, 5, 7)
	_sign("镇公所", _door_of(hall), Color(0.5, 0.16, 0.13))
	_put("counter", ch.hall.position + Vector2i(1, 1), 0, ch.hall)
	var first := true
	for rm in ch.n + ch.s:
		_furnish(rm, "office")
		if first and _store(rm, "safe3", "townsafe", rng.randi_range(3, 4), "NNWWES", "town_key"):
			first = false
	_light(m.cell_center(ch.hall.get_center()), COLD, 0.8, 120.0, {"power": true, "flicker": true})
	_mob("mutant", hall.grow(-1), rng.randi_range(2, 4), g)
	var g2 := _poi("镇广场", sq)
	m.places["square"] = m.cell_center(sq.get_center())
	var sc := sq.get_center()
	_put("statue", sc - Vector2i(1, 1), 0, sq)
	var spots := [Vector2i(-6, -2), Vector2i(5, -2), Vector2i(-6, 3), Vector2i(5, 3)]
	for k in 4:
		_put("bench", sc + spots[k], [1, 3, 1, 3][k], sq)
	# evacuation point: tents, barriers, what people left behind, a bus that never drove off
	var left := rng.randf() < 0.5
	var ex := sq.position.x + 2 if left else sq.end.x - 8
	for k in 2:
		_put("tent3", Vector2i(ex, sq.position.y + 1 + k * 7), 1 if left else 3, sq)
	_crate(Rect2i(ex, sq.position.y + 1, 7, sq.size.y - 2), "medbox", "ammo_box", 3)
	_crate(Rect2i(ex, sq.position.y + 1, 7, sq.size.y - 2), "crate")
	for k in 7:
		_middle(Rect2i(sc.x - 12, sq.position.y + 1, 24, sq.size.y - 2), "luggage", 6)
	for k in 3:
		_middle(sq, "barrier", 8)
	_put("bus", Vector2i(sq.end.x - 14 if left else sq.position.x + 3, sq.end.y - 4), 0, sq)
	for k in 2:
		_put("flagpole", Vector2i(hall.position.x + 4 + k * 16, hall.end.y + 1), 0, sq)
	for c in [Vector2i(sq.position.x + 3, sq.position.y + 4), Vector2i(sq.end.x - 4, sq.position.y + 4), Vector2i(sc.x - 8, sq.end.y - 3), Vector2i(sc.x + 8, sq.end.y - 3)]:
		_lamp_post(c, sq)
	_mob("mutant", sq, rng.randi_range(3, 5), g2)
	_mob("screamer", sq, 1, g2)


func _lot_school(r: Rect2i) -> void:
	var b := Rect2i(r.position.x + 1, r.position.y, r.size.x - 3, 17)
	var g := _poi("学校", b)
	var ch := _corridor_house(b, PANEL, T.WOOD, 8, 10, 3)
	_sign("白塔镇学校", _door_of(b), Color(0.2, 0.36, 0.5))
	_against(ch.hall, "locker", "WE")
	_against(ch.hall, "benchin", "WE")
	var kinds := ["class", "class", "class", "class", "office", "kids", "storage", "class"]
	_shuffle(kinds)
	var i := 0
	for rm in ch.n + ch.s:
		_furnish(rm, kinds[i % kinds.size()])
		i += 1
		if rng.randf() < 0.5:
			_light(m.cell_center(rm.get_center()), Color(1.0, 0.95, 0.85), 0.6, 100.0, {"power": true, "flicker": rng.randf() < 0.3})
	# yard: ball court on one side, playground on the other
	var yard := Rect2i(r.position.x, b.end.y + 1, r.size.x, r.end.y - b.end.y - 1)
	reserved.append(yard)
	var court := Rect2i(yard.position.x + 1, yard.position.y + 2, 16, mini(10, yard.size.y - 3))
	m.paint_rect_cells(court, T.ASPHALT)
	var ln := Color(0.7, 0.6, 0.4)
	var pr := Rect2(Vector2(court.position) * C + Vector2(8, 8), Vector2(court.size) * C - Vector2(16, 16))
	m.marks.append([Rect2(pr.position, Vector2(pr.size.x, 2)), ln])
	m.marks.append([Rect2(pr.position + Vector2(0, pr.size.y - 2), Vector2(pr.size.x, 2)), ln])
	m.marks.append([Rect2(pr.position, Vector2(2, pr.size.y)), ln])
	m.marks.append([Rect2(pr.position + Vector2(pr.size.x - 2, 0), Vector2(2, pr.size.y)), ln])
	m.marks.append([Rect2(pr.position + Vector2(pr.size.x * 0.5 - 1, 0), Vector2(2, pr.size.y)), ln])
	_put("hoop", Vector2i(court.position.x, court.get_center().y), 1, yard)
	_put("hoop", Vector2i(court.end.x - 1, court.get_center().y), 3, yard)
	_playground(Rect2i(court.end.x + 2, yard.position.y + 1, yard.end.x - court.end.x - 3, yard.size.y - 2))
	_fence_ring(yard, "iron", "S")
	_mob("mutant", b.grow(-1), rng.randi_range(5, 7), g)
	_mob("screamer", b.grow(-1), 1, g)


func _playground(a: Rect2i) -> void:
	for k in ["swing", "slide", "seesaw", "climber", "sandbox"]:
		_middle(a, k, 14)
	_middle(a, "snowman", 10)
	_against(a, "bench", "NSWE")


func _lot_clinic(r: Rect2i) -> void:
	var b := Rect2i(r.position.x, r.position.y, 24, 16)
	var g := _poi("诊所", b)
	m.places["clinic"] = m.cell_center(b.get_center())
	var ch := _corridor_house(b, PLASTER, T.TILE, 6, 8, 2)
	_sign("诊所", _door_of(b), Color(0.62, 0.16, 0.14))
	_furnish(ch.hall, "reception")
	var kinds := ["ward", "surgery", "ward", "office", "ward", "storage"]
	var i := 0
	for rm in ch.n + ch.s:
		_furnish(rm, kinds[i % kinds.size()])
		i += 1
		if i <= 4:
			_light(m.cell_center(rm.get_center()), COLD, 0.6, 100.0, {"power": true, "flicker": rng.randf() < 0.4})
	# patient files in the clinic's cabinets (story)
	var rec := 0
	for c in m.containers:
		if rec < 4 and b.has_point(m.cell_of(c.pos)) and c.kind in ["clinic", "office"]:
			c.loot.append({"id": "med_records", "n": 1})
			rec += 1
	_mob("mutant", b.grow(-1), rng.randi_range(4, 6), g)
	_mob("screamer", b.grow(-1), 1, g)
	# shops along the other half
	var s := Rect2i(b.end.x + 3, r.position.y, r.end.x - b.end.x - 3, 12)
	var g2 := _poi("商店街", s)
	var names := ["杂货铺", "五金店", "小卖部", "旧书店", "裁缝铺"]
	_shuffle(names)
	_shell(s, 1, T.TILE)
	var half := s.size.x / 2
	for y in range(s.position.y + 1, s.end.y - 1):
		m.set_wall(Vector2i(s.position.x + half, y), PAINTED)
	for k in 2:
		var sr := Rect2i(s.position.x + 1 + k * half, s.position.y + 1, half - 1 if k == 0 else s.size.x - half - 2, s.size.y - 2)
		var dx := sr.position.x + (sr.size.x - 2) / 2
		_open_door(Vector2i(dx, s.end.y - 1), Vector2i(1, 0), Vector2i(0, 1), 2, s)
		_sign(names[k], out_doors[-1], [Color(0.24, 0.4, 0.3), Color(0.5, 0.36, 0.16)][k])
		_furnish(sr, "shop")
		_light(m.cell_center(sr.get_center()), LAMP_COL, 0.7, 110.0, {"power": true})
	_windows(s, 3)
	_mob("mutant", s.grow(-1), rng.randi_range(2, 3), g2)
	# forecourt: ambulance, kiosk, parked cars
	var yard := Rect2i(r.position.x, b.end.y + 1, r.size.x, r.end.y - b.end.y - 1)
	var shopyard := Rect2i(s.position.x - 1, s.end.y, s.size.x + 1, b.end.y - s.end.y + 1)
	m.paint_rect_cells(shopyard, T.CONCRETE)
	m.paint_rect_cells(yard, T.ASPHALT)
	reserved.append(yard)
	reserved.append(shopyard)
	_put("ambul", Vector2i(r.position.x + rng.randi_range(2, 8), yard.position.y + 2), 0, yard)
	_put("kiosk", Vector2i(s.position.x + 3, yard.position.y + 3), 0, yard)
	for k in 3:
		_car_at(yard, ["car_a", "car_b", "car_c"][rng.randi() % 3])
	_bays(yard)
	for k in 3:
		_middle(yard, "luggage", 6)
	_middle(yard, "bin", 6)
	_lamp_post(Vector2i(yard.get_center().x, yard.position.y + 1), yard)
	_mob("mutant", yard, rng.randi_range(1, 3), g2)


func _bays(yard: Rect2i) -> void:
	for x in range(yard.position.x + 2, yard.end.x - 2, 3):
		if rng.randf() < 0.7:
			m.marks.append([Rect2(x * C, (yard.end.y - 5) * C, 2, 60), Color(0.74, 0.74, 0.7)])


## Parked or crashed car with something in the boot.
func _car_at(area: Rect2i, model: String, rot := -1) -> bool:
	if not _middle(area, model, 16, rot if rot >= 0 else rng.randi() % 4):
		return false
	var pr: Dictionary = m.props[-1]
	if rng.randf() < 0.75:
		m.containers.append({"kind": "car", "pos": pr.pos, "sprite": "", "model": model, "loot": Items.roll_loot("car", rng.randi_range(1, 3), rng)})
	return true


func _lot_police(r: Rect2i) -> void:
	var b := Rect2i(r.position.x, r.position.y, 21, 15)
	var g := _poi("警察局", b)
	var ch := _corridor_house(b, 1, T.TILE, 5, 8, 2)
	_sign("警察局", _door_of(b), Color(0.16, 0.24, 0.44))
	_put("counter", ch.hall.position + Vector2i(1, 1), 0, ch.hall)
	var kinds := ["armory", "cells", "office", "cells", "office", "storage"]
	var i := 0
	for rm in ch.n + ch.s:
		_furnish(rm, kinds[i % kinds.size()])
		i += 1
	_light(m.cell_center(ch.hall.get_center()), COLD, 0.7, 110.0, {"power": true, "flicker": true})
	# raiders have dug in here on some days, on others only the dead are left
	if rng.randf() < 0.55:
		_raiders(b.grow(-1), rng.randi_range(3, 4), g)
		_elite(b.grow(-1), g, "kr5" if rng.randf() < 0.5 else "kr7")
		_light(m.cell_center(ch.cor.get_center()), Color(1.0, 0.7, 0.4), 0.8, 120.0, {"flicker": true})
	else:
		_mob("mutant", b.grow(-1), rng.randi_range(4, 6), g)
	var yard := Rect2i(b.position.x, b.end.y + 1, b.size.x, 7)
	m.paint_rect_cells(yard, T.ASPHALT)
	reserved.append(yard)
	for k in 2:
		_car_at(yard, "pcar", [0, 2][rng.randi() % 2])
	_middle(yard, "barrier", 8)
	# blocks of flats next door
	_flat_house(Rect2i(b.end.x + 4, r.position.y + 1, r.end.x - b.end.x - 4, 13), "SW")
	var rest := Rect2i(r.position.x, yard.end.y + 1, r.size.x, r.end.y - yard.end.y - 1)
	if rest.size.y >= 10:
		_flat_house(Rect2i(rest.position.x + 3, rest.end.y - 10, 22, 10), "NE")
	elif rest.size.y >= 4:
		# sheds, firewood and a forgotten car behind the houses
		reserved.append(rest)
		for x in range(rest.position.x + 2, rest.end.x - 3, 4):
			if rng.randf() < 0.5:
				_put("shedbox", Vector2i(x, rest.end.y - 3), [0, 2][rng.randi() % 2], rest)
		for k in 3:
			_middle(rest, "woodpile", 10)
		_car_at(rest, ["car_b", "car_c"][rng.randi() % 2])
		_middle(rest, "snowman", 10)
		_crate(rest, "crate")
		if rng.randf() < 0.5:
			_mob("mutant", rest, rng.randi_range(1, 2), 190)


func _flat_house(f: Rect2i, sides: String) -> int:
	var g := _poi("公寓楼", f)
	var rooms := _house(f, PANEL, T.WOOD, sides, 34)
	var kinds := ["living", "kitchen", "bed", "kids", "living", "kitchen", "bed"]
	_shuffle(kinds)
	for i in rooms.size():
		_furnish(rooms[i], kinds[i % kinds.size()])
		if rng.randf() < 0.3:
			_light(m.cell_center(rooms[i].get_center()), LAMP_COL, 0.6, 90.0, {"power": true, "flicker": rng.randf() < 0.3})
	_mob("mutant", f.grow(-1), rng.randi_range(3, 5), g)
	return g


func _lot_flats(r: Rect2i) -> void:
	var a := Rect2i(r.position.x, r.position.y, r.size.x, 10)
	var b := Rect2i(r.position.x, r.end.y - 10, r.size.x, 10)
	var g := _flat_house(a, "SW")
	_flat_house(b, "NE")
	var yard := Rect2i(r.position.x, a.end.y + 1, r.size.x, b.position.y - a.end.y - 2)
	reserved.append(yard)
	_playground(yard)
	_middle(yard, "dumpster", 8)
	_lamp_post(yard.get_center(), yard)
	if rng.randf() < 0.4:
		_mob("brute", yard, 1, g)


func _lot_garage(r: Rect2i) -> void:
	var b := Rect2i(r.position.x + 1, r.position.y, r.size.x - 2, 12)
	var g := _poi("汽修厂", b)
	_shell(b, 3, T.CONCRETE)
	var off := Rect2i(b.position.x + 1, b.position.y + 1, 6, b.size.y - 2)
	for y in range(b.position.y + 1, b.end.y - 1):
		m.set_wall(Vector2i(off.end.x, y), PAINTED)
	var gy := off.position.y + rng.randi_range(1, off.size.y - 3)
	for k in 2:
		m.set_wall(Vector2i(off.end.x, gy + k), -1)
		for dx in range(-1, 2):
			keep[Vector2i(off.end.x + dx, gy + k)] = true
	var hall := Rect2i(off.end.x + 1, b.position.y + 1, b.end.x - off.end.x - 2, b.size.y - 2)
	_open_door(Vector2i(hall.position.x + 4, b.end.y - 1), Vector2i(1, 0), Vector2i(0, 1), 4, b)
	_sign("汽修厂", out_doors[-1], Color(0.5, 0.3, 0.12))
	_open_door(Vector2i(off.position.x + 2, b.end.y - 1), Vector2i(1, 0), Vector2i(0, 1), 2, b)
	_furnish(off, "office")
	_car_at(hall, "car_b", 1)
	_furnish(hall, "workshop")
	_windows(b, 5)
	var yard := Rect2i(r.position.x, b.end.y + 1, r.size.x, r.end.y - b.end.y - 1)
	m.paint_rect_cells(yard, T.ASPHALT)
	reserved.append(yard)
	_put("truck", Vector2i(yard.position.x + 2, yard.end.y - 5), 0, yard)
	_put("cont_a", Vector2i(yard.end.x - 8, yard.position.y + 3), 0, yard)
	_put("cont_b", Vector2i(yard.end.x - 8, yard.end.y - 5), 0, yard)
	# the scavengers' foothold in town: a fire in the yard
	var fc := yard.get_center()
	if not m.is_solid(fc) and not used.has(fc):
		m.props.append({"kind": "campfire", "pos": m.cell_center(fc)})
		m.set_solid(fc)
		used[fc] = true
		_light(m.cell_center(fc) + Vector2(0, -4), Color(1.0, 0.62, 0.3), 1.1, 170.0, {"flicker": true})
	for k in 2:
		_car_at(yard, ["car_a", "car_c"][k])
	_middle(yard, "tyres", 8)
	_crate(yard, "garage")
	_crate(yard, "freight", "crate", 3)
	_fence_ring(yard, "chain", "SE")
	_raiders(yard, rng.randi_range(3, 4), g)
	_elite(hall, g, "kr7")


func _lot_houses(r: Rect2i) -> void:
	var ry := r.position.y
	var k := 0
	while ry + 10 <= r.end.y and k < 3:
		var w := rng.randi_range(13, 16)
		var left := k % 2 == 0
		var b := Rect2i(r.position.x + 1 if left else r.end.x - w - 1, ry, w, 9)
		var g := _poi("民房", b)
		var rooms := _house(b, 2, T.WOOD, "SE" if left else "SW", 32)
		var kinds := ["kitchen", "bed", "living"]
		_shuffle(kinds)
		for i in rooms.size():
			_furnish(rooms[i], kinds[i % 3])
		_light(m.cell_center(rooms[0].get_center()), LAMP_COL, 0.6, 90.0, {"power": true})
		_mob("mutant", b.grow(-1), rng.randi_range(1, 3), g)
		# garden with a picket fence beside the house
		var gx := b.end.x + 1 if left else r.position.x
		var gd := Rect2i(gx, ry, (r.end.x - gx) if left else (b.position.x - r.position.x - 1), 8)
		if gd.size.x >= 6:
			reserved.append(gd)
			_fence_ring(gd, "picket", "S" if rng.randf() < 0.5 else ("W" if left else "E"))
			_middle(gd.grow(-1), ["snowman", "woodpile", "shedbox"][rng.randi() % 3], 8)
			_middle(gd.grow(-1), "woodpile", 6)
		ry += 9 + rng.randi_range(2, 3)
		k += 1
	if rng.randf() < 0.6:
		_mob("hound", r, rng.randi_range(2, 3), 140)


func _lot_substation(r: Rect2i) -> void:
	var y := Rect2i(r.position.x + 1, r.position.y + 1, r.size.x - 2, r.size.y - 3)
	var g := _poi("变电站", y)
	m.paint_rect_cells(y, T.CONCRETE)
	reserved.append(y)
	m.places["substation"] = m.cell_center(y.get_center())
	var hut := Rect2i(y.position.x + 2, y.position.y + 2, 9, 7)
	_shell(hut, 0, T.TILE)
	_open_door(Vector2i(hut.position.x + 3, hut.end.y - 1), Vector2i(1, 0), Vector2i(0, 1), 2, hut)
	_sign("变电站", out_doors[-1], Color(0.62, 0.46, 0.1))
	_windows(hut)
	var inner := hut.grow(-1)
	# three breakers far from each other (story), rows of transformers between them
	var bk := [inner.position, Vector2i(y.end.x - 4, y.position.y + 3), Vector2i(y.position.x + y.size.x / 2, y.end.y - 4)]
	for i in 3:
		var c: Vector2i = bk[i]
		var area := inner if i == 0 else y
		var ok := _put("breaker", c, 0, area)
		for t in 60:
			if ok:
				break
			c = _rand_inside(area, 1)
			ok = _put("breaker", c, 0, area)
		if ok:
			m.interacts.append({"kind": "device", "id": "breaker_%d" % i, "pos": m.cell_center(c) + Vector2(0, 12), "label": "合上电闸"})
			m.places["breaker_%d" % i] = m.cell_center(c)
			keep[c + Vector2i(0, 1)] = true
	_store(inner, "locker", "garage", 2, "WWE")
	_crate(inner, "tech", "ammo_box", 2)
	for yy in range(y.position.y + 11, y.end.y - 5, 5):
		for xx in range(y.position.x + 3, y.end.x - 5, 6):
			_put("transformer", Vector2i(xx, yy), 0, y)
	for c in [Vector2i(y.end.x - 7, y.position.y + 7), Vector2i(y.position.x + 2, y.end.y - 3)]:
		_put("pole", c, 0, y)
	_fence_ring(y, "chain", "SE")
	_light(m.cell_center(Vector2i(y.get_center().x, y.position.y + 5)), COLD, 0.9, 170.0, {"power": true})
	_mob("mutant", y, rng.randi_range(3, 4), g)
	if rng.randf() < 0.45:
		_mob("brute", y, 1, g)


func _lot_park(r: Rect2i) -> void:
	var g := _poi("公园", r)
	reserved.append(r)
	# paths cross in the middle, a frozen pond in one quarter
	var c := r.get_center()
	m.paint_rect_cells(Rect2i(r.position.x, c.y - 1, r.size.x, 2), T.CONCRETE)
	m.paint_rect_cells(Rect2i(c.x - 1, r.position.y, 2, r.size.y), T.CONCRETE)
	var pc := m.cell_center(Vector2i(r.position.x + r.size.x / 4, r.position.y + r.size.y * 3 / 4))
	for k in 5:
		m.paint_disc(pc + Vector2(rng.randf_range(-22, 22), rng.randf_range(-16, 16)), rng.randf_range(22, 36), T.WATER)
	for q in _cells(r):
		var wc := 0
		for k in 4:
			if m.get_t(q.x * 2 + (k % 2), q.y * 2 + (k / 2)) == T.WATER:
				wc += 1
		if wc >= 2:
			m.set_solid(q)
	for a in _cells(Rect2i(r.position.x, c.y - 1, r.size.x, 2)) + _cells(Rect2i(c.x - 1, r.position.y, 2, r.size.y)):
		keep[a] = true
	for k in 5:
		_middle(r, "bench", 8)
	_middle(r, "bin", 8)
	_put("fountain", Vector2i(c.x + 4, r.position.y + 4), 0, r)
	_playground(Rect2i(c.x + 2, c.y + 3, r.end.x - c.x - 3, r.end.y - c.y - 5))
	for k in 16:
		for t in 10:
			var q := _rand_inside(r, 1)
			if m.is_solid(q) or keep.has(q) or used.has(q):
				continue
			_tree(m.cell_center(q))
			break
	for q in [Vector2i(c.x + 1, r.position.y + 2), Vector2i(c.x - 2, r.end.y - 4)]:
		_lamp_post(q, r)
	_crate(r, "crate", "ammo_box", 2)
	if rng.randf() < 0.6:
		_mob("brute", r, 1, g)
	else:
		_mob("hound", r, rng.randi_range(3, 4), 141)
	_mob("mutant", r, rng.randi_range(1, 3), g)


## Cinema and meeting hall: a foyer, rows of seats in front of a stage.
func _lot_culture(r: Rect2i) -> void:
	var b := Rect2i(r.position.x + 4, r.position.y, 32, 19)
	var g := _poi("文化宫", b)
	_shell(b, PLASTER, T.WOOD)
	var wy := b.end.y - 6
	for x in range(b.position.x + 1, b.end.x - 1):
		m.set_wall(Vector2i(x, wy), PAINTED)
	for dx: int in [5, b.size.x - 7]:
		for k in 2:
			_gap(Vector2i(b.position.x + dx + k, wy), Vector2i(0, 1))
	var foyer := Rect2i(b.position.x + 1, wy + 1, b.size.x - 2, 4)
	var hall := Rect2i(b.position + Vector2i.ONE, Vector2i(b.size.x - 2, wy - b.position.y - 1))
	_open_door(Vector2i(b.get_center().x - 2, b.end.y - 1), Vector2i(1, 0), Vector2i(0, 1), 3, b)
	_sign("白塔镇文化宫", out_doors[-1], Color(0.5, 0.16, 0.13))
	_open_door(Vector2i(b.position.x, hall.position.y + 2), Vector2i(0, 1), Vector2i(-1, 0), 2, b)
	m.props.append({"kind": "model", "m": "blackboard", "pos": Vector2(hall.get_center().x * C, hall.position.y * C + 3), "rot": 0, "size": Vector2i(3, 1)})
	for y in range(hall.position.y + 4, hall.end.y - 1, 2):
		for x in range(hall.position.x + 2, hall.end.x - 3, 3):
			if absi(x + 1 - hall.get_center().x) > 1 and rng.randf() < 0.86:
				_put("benchin", Vector2i(x, y), 2, hall)
	_store(hall, "cabinet", "office", 2, "WE")
	_crate(hall, "crate", "crate", 3)
	_put("counter", foyer.position + Vector2i(2, 1), 0, foyer)
	_against(foyer, "locker", "WE")
	_store(foyer, "cabinet", "shop", 2, "NWE")
	_store(foyer, "fridge", "shop", 2, "NWE")
	_windows(b, 5)
	_light(m.cell_center(hall.get_center()), Color(1.0, 0.95, 0.85), 0.7, 140.0, {"power": true, "flicker": true})
	_light(m.cell_center(foyer.get_center()), LAMP_COL, 0.7, 120.0, {"power": true})
	_mob("mutant", hall, rng.randi_range(6, 8), g)
	_mob("screamer", hall, 1, g)
	var sq := Rect2i(r.position.x, b.end.y + 1, r.size.x, r.end.y - b.end.y - 1)
	m.paint_rect_cells(sq, T.CONCRETE)
	reserved.append(sq)
	_put("fountain", Vector2i(sq.get_center().x - 2, sq.position.y + 3), 0, sq)
	for k in 4:
		_middle(sq, "bench", 8)
	for c in [Vector2i(sq.position.x + 3, sq.position.y + 2), Vector2i(sq.end.x - 4, sq.position.y + 2)]:
		_lamp_post(c, sq)
	_middle(sq, "luggage", 6)
	_middle(sq, "snowman", 6)
	_mob("mutant", sq, rng.randi_range(1, 3), g)


## A cell of an inner wall that people walk through.
func _gap(c: Vector2i, n: Vector2i) -> void:
	m.set_wall(c, -1)
	for j in range(-1, 2):
		keep[c + n * j] = true


## The lemonade works: one big hall with machines, a loading yard behind a chain fence.
func _lot_factory(r: Rect2i) -> void:
	var b := Rect2i(r.position.x + 1, r.position.y, r.size.x - 10, 17)
	var g := _poi("汽水厂", b)
	_shell(b, 3, T.CONCRETE)
	var off := Rect2i(b.end.x - 9, b.position.y + 1, 8, b.size.y - 2)
	for y in range(b.position.y + 1, b.end.y - 1):
		m.set_wall(Vector2i(off.position.x - 1, y), PAINTED)
	var my := b.position.y + 8
	for x in range(off.position.x, off.end.x):
		m.set_wall(Vector2i(x, my), PAINTED)
	for gy: int in [b.position.y + 3, b.position.y + 12]:
		for k in 2:
			_gap(Vector2i(off.position.x - 1, gy + k), Vector2i(1, 0))
	var hall := Rect2i(b.position + Vector2i.ONE, Vector2i(b.size.x - 11, b.size.y - 2))
	_open_door(Vector2i(hall.position.x + 3, b.end.y - 1), Vector2i(1, 0), Vector2i(0, 1), 4, b)
	_sign("白塔汽水厂", out_doors[-1], Color(0.5, 0.3, 0.12))
	_open_door(Vector2i(hall.end.x - 6, b.end.y - 1), Vector2i(1, 0), Vector2i(0, 1), 2, b)
	_open_door(Vector2i(b.position.x, hall.position.y + 3), Vector2i(0, 1), Vector2i(-1, 0), 2, b)
	for x in range(hall.position.x + 3, hall.end.x - 4, 5):
		for y: int in [hall.position.y + 3, hall.position.y + 8]:
			_put(["labbench", "counter", "shelf"][rng.randi() % 3], Vector2i(x, y), 0, hall)
	for k in 4:
		_against(hall, "tank", "NNNW")
	for k in 4:
		_middle(hall, "pallet", 10)
	_furnish(hall, "workshop")
	_store(hall, "shelf", "shop", 3, "NNWW")
	_crate(hall, "freight", "crate", 3)
	_furnish(Rect2i(off.position, Vector2i(off.size.x, my - off.position.y)), "office")
	_furnish(Rect2i(off.position.x, my + 1, off.size.x, off.end.y - my - 1), "storage")
	_windows(b, 5)
	_light(m.cell_center(hall.get_center()), COLD, 0.8, 170.0, {"power": true, "flicker": true})
	_mob("mutant", hall, rng.randi_range(4, 6), g)
	_mob("brute", hall, 1, g)
	var yard := Rect2i(r.position.x, b.end.y + 1, r.size.x, r.end.y - b.end.y - 1)
	m.paint_rect_cells(yard, T.ASPHALT)
	reserved.append(yard)
	_put("truck", Vector2i(yard.position.x + 4, yard.position.y + 4), 0, yard)
	_put("cont_c", Vector2i(yard.end.x - 9, yard.position.y + 2), 0, yard)
	_put("cont_a", Vector2i(yard.end.x - 9, yard.position.y + 6), 0, yard)
	for k in 3:
		_middle(yard, "pallet", 8)
	_crate(yard, "freight", "crate", 3)
	_fence_ring(yard, "chain", "SW")
	_mob("mutant", yard, rng.randi_range(1, 2), g)


## The guest house of the institute: rooms along a corridor.
func _lot_hotel(r: Rect2i) -> void:
	var b := Rect2i(r.position.x + 2, r.position.y, 36, 17)
	var g := _poi("酒店", b)
	var ch := _corridor_house(b, PLASTER, T.WOOD, 5, 7, 2)
	_sign("白塔酒店", _door_of(b), Color(0.3, 0.2, 0.36))
	_furnish(ch.hall, "reception")
	var kinds := ["bed", "bed", "living", "bed", "kitchen", "bed", "storage"]
	var i := 0
	for rm in ch.n + ch.s:
		_furnish(rm, kinds[i % kinds.size()])
		if i % 3 == 0:
			_light(m.cell_center(rm.get_center()), LAMP_COL, 0.6, 90.0, {"power": true, "flicker": rng.randf() < 0.3})
		i += 1
	_light(m.cell_center(ch.hall.get_center()), LAMP_COL, 0.8, 120.0, {"power": true})
	_mob("mutant", b.grow(-1), rng.randi_range(5, 7), g)
	var yard := Rect2i(r.position.x, b.end.y + 1, r.size.x, r.end.y - b.end.y - 1)
	m.paint_rect_cells(yard, T.ASPHALT)
	reserved.append(yard)
	_put("bus", Vector2i(yard.position.x + 4, yard.position.y + 3), 0, yard)
	for k in 3:
		_car_at(yard, ["car_a", "car_b", "car_c"][k])
	_bays(yard)
	for k in 4:
		_middle(yard, "luggage", 6)
	_lamp_post(Vector2i(yard.get_center().x, yard.position.y + 1), yard)
	_mob("mutant", yard, rng.randi_range(1, 2), g)


func _lot_fire(r: Rect2i) -> void:
	var b := Rect2i(r.position.x + 2, r.position.y, 30, 14)
	var g := _poi("消防队", b)
	_shell(b, 1, T.CONCRETE)
	var wx := b.end.x - 10
	for y in range(b.position.y + 1, b.end.y - 1):
		m.set_wall(Vector2i(wx, y), PAINTED)
	for k in 2:
		_gap(Vector2i(wx, b.position.y + 5 + k), Vector2i(1, 0))
	var hall := Rect2i(b.position + Vector2i.ONE, Vector2i(wx - b.position.x - 1, b.size.y - 2))
	var rest := Rect2i(wx + 1, b.position.y + 1, b.end.x - wx - 2, b.size.y - 2)
	for k in 2:
		_open_door(Vector2i(hall.position.x + 2 + k * 9, b.end.y - 1), Vector2i(1, 0), Vector2i(0, 1), 4, b)
	_sign("消防队", out_doors[-1], Color(0.6, 0.16, 0.12))
	_open_door(Vector2i(rest.position.x + 3, b.end.y - 1), Vector2i(1, 0), Vector2i(0, 1), 2, b)
	_put("truck", Vector2i(hall.position.x + 2, hall.position.y + 2), 1, hall)
	_furnish(hall, "workshop")
	_furnish(rest, "bunks")
	_windows(b, 4)
	_light(m.cell_center(hall.get_center()), COLD, 0.8, 150.0, {"power": true, "flicker": true})
	_raiders(b.grow(-1), rng.randi_range(3, 4), g)
	var yard := Rect2i(r.position.x, b.end.y + 1, r.size.x, r.end.y - b.end.y - 1)
	m.paint_rect_cells(yard, T.ASPHALT)
	reserved.append(yard)
	_put("watchtower", Vector2i(yard.end.x - 6, yard.end.y - 6), 0, yard)
	_put("ambul", Vector2i(yard.position.x + 6, yard.position.y + 6), 0, yard)
	_car_at(yard, "car_b")
	for k in 3:
		_middle(yard, "barrier", 8)
	_crate(yard, "garage")
	_elite(yard, g, "vsk")
	_mob("raider_sniper", Rect2i(yard.end.x - 8, yard.end.y - 9, 6, 2), 1, g, "mr3")


## Four blocks of flats round a yard.
func _lot_estate(r: Rect2i) -> void:
	var w := (r.size.x - 5) / 2
	_flat_house(Rect2i(r.position.x, r.position.y, w, 11), "SE")
	_flat_house(Rect2i(r.end.x - w, r.position.y, w, 11), "SW")
	_flat_house(Rect2i(r.position.x, r.end.y - 11, w, 11), "NE")
	_flat_house(Rect2i(r.end.x - w, r.end.y - 11, w, 11), "NW")
	var yard := Rect2i(r.position.x, r.position.y + 12, r.size.x, r.size.y - 24)
	reserved.append(yard)
	_playground(Rect2i(yard.position.x, yard.position.y, yard.size.x / 2, yard.size.y))
	_car_at(yard, "car_a")
	_middle(yard, "dumpster", 8)
	_middle(yard, "bench", 8)
	_lamp_post(yard.get_center(), yard)
	_mob("mutant", yard, rng.randi_range(2, 3), 191)


## Stalls in rows; what could not be sold still stands there.
func _lot_market(r: Rect2i) -> void:
	var g := _poi("集贸市场", r)
	m.paint_rect_cells(r, T.CONCRETE)
	reserved.append(r)
	for row in 3:
		var y := r.position.y + 4 + row * 9
		for k in 3:
			var model: String = ["kiosk", "shopshelf", "kiosk"][(row + k) % 3]
			if _put(model, Vector2i(r.position.x + 3 + k * 7, y), 0 if row < 2 else 2, r) and model == "shopshelf":
				m.containers.append({"kind": "shop", "pos": m.props[-1].pos, "sprite": "", "model": "shopshelf", "loot": Items.roll_loot("shop", 2, rng)})
	for k in 3:
		_put("tent3", Vector2i(r.position.x + 2 + k * 8, r.position.y + 7 + (k % 2) * 9), 0, r)
	for k in 3:
		_crate(r, "shop")
	_crate(r, "crate", "crate", 3)
	for k in 5:
		_middle(r, ["pallet", "luggage", "dumpster", "bin", "pallet"][k], 8)
	for c in [Vector2i(r.position.x + 12, r.position.y + 2), Vector2i(r.position.x + 12, r.end.y - 4)]:
		_lamp_post(c, r)
	_fence_ring(r, "chain", "SENW")
	_mob("mutant", r, rng.randi_range(4, 6), g)


func _lot_gasstation(r: Rect2i) -> void:
	var g := _poi("镇口加油站", r)
	m.paint_rect_cells(r, T.ASPHALT)
	reserved.append(r)
	var shop := Rect2i(r.position.x + 2, r.position.y + 1, 14, 9)
	_shell(shop, 0, T.TILE)
	_open_door(Vector2i(shop.position.x + 6, shop.end.y - 1), Vector2i(1, 0), Vector2i(0, 1), 2, shop)
	_sign("加油站", out_doors[-1], Color(0.62, 0.3, 0.1))
	_furnish(shop.grow(-1), "shop")
	_windows(shop, 3)
	_light(m.cell_center(shop.get_center()), COLD, 0.7, 110.0, {"power": true, "flicker": true})
	for k in 4:
		var c := Vector2i(r.position.x + 5 + (k % 2) * 7, r.position.y + 15 + (k / 2) * 6)
		_static("fuel_pump", c, Vector2(14, 8))
		used[c] = true
	for k in 4:
		_car_at(r, ["car_a", "car_c", "pcar", "car_b"][k])
	_put("truck", Vector2i(r.end.x - 9, r.end.y - 4), 0, r)
	_middle(r, "tyres", 8)
	_crate(r, "garage")
	_lamp_post(Vector2i(r.position.x + 8, r.position.y + 13), r)
	_mob("mutant", r, rng.randi_range(2, 4), g)


## Warehouse by the railway: the scavengers' second foothold.
func _lot_depot(r: Rect2i) -> void:
	var b := Rect2i(r.position.x + 1, r.position.y, r.size.x - 3, 15)
	var g := _poi("仓库", b)
	_shell(b, 3, T.CONCRETE)
	var hall := b.grow(-1)
	_open_door(Vector2i(hall.position.x + 3, b.end.y - 1), Vector2i(1, 0), Vector2i(0, 1), 4, b)
	_sign("一号仓库", out_doors[-1], Color(0.24, 0.3, 0.36))
	_open_door(Vector2i(b.position.x, hall.position.y + 4), Vector2i(0, 1), Vector2i(-1, 0), 2, b)
	for y in range(hall.position.y + 2, hall.end.y - 3, 4):
		for x in range(hall.position.x + 3, hall.end.x - 3, 4):
			_put("shelf", Vector2i(x, y), 0, hall)
	_store(hall, "shelf", "freight", 3, "NNWW")
	_store(hall, "locker", "weapons", 2, "NNWW")
	for k in 2:
		_crate(hall, "freight", "crate", 3)
	_crate(hall, "weapons", "ammo_box", 3)
	for k in 3:
		_middle(hall, "pallet", 8)
	_windows(b, 6)
	_light(m.cell_center(hall.get_center()), Color(1.0, 0.75, 0.45), 0.8, 140.0, {"flicker": true})
	_raiders(hall, rng.randi_range(3, 5), g)
	_elite(hall, g, "bk41")
	var yard := Rect2i(r.position.x, b.end.y + 1, r.size.x, r.end.y - b.end.y - 1)
	m.paint_rect_cells(yard, T.ASPHALT)
	reserved.append(yard)
	_put("cont_b", Vector2i(yard.position.x + 2, yard.position.y + 3), 0, yard)
	_put("cont_a", Vector2i(yard.position.x + 2, yard.position.y + 7), 0, yard)
	_put("truck", Vector2i(yard.end.x - 9, yard.end.y - 4), 0, yard)
	for k in 2:
		_middle(yard, "pallet", 8)
	_fence_ring(yard, "chain", "SW")
	_raiders(yard, 1, g)


## A long house in the woods with a view of the tower; nobody has come for the last patients.
func _sanatorium(r: Rect2i) -> void:
	var b := Rect2i(r.position.x + 2, r.position.y, 32, 16)
	var g := _poi("林区卫生所", b)
	var ch := _corridor_house(b, PLASTER, T.TILE, 6, 8, 2)
	_sign("林区卫生所", _door_of(b), Color(0.2, 0.4, 0.34))
	_furnish(ch.hall, "reception")
	var kinds := ["ward", "ward", "living", "surgery", "ward", "kitchen", "office"]
	var i := 0
	for rm in ch.n + ch.s:
		_furnish(rm, kinds[i % kinds.size()])
		i += 1
	_light(m.cell_center(ch.hall.get_center()), COLD, 0.7, 110.0, {"power": true, "flicker": true})
	_mob("mutant", b.grow(-1), rng.randi_range(5, 7), g)
	_mob("screamer", b.grow(-1), 1, g)
	var garden := Rect2i(r.position.x, b.end.y + 1, r.size.x, r.end.y - b.end.y - 1)
	reserved.append(garden)
	for k in 3:
		_middle(garden, "bench", 8)
	_put("ambul", Vector2i(garden.position.x + 5, garden.position.y + 2), 0, garden)
	_fence_ring(garden, "iron", "SS")


## The line along the southern edge: the station, goods wagons that never left.
func _railway(xs: Array) -> void:
	var ty := H - 9
	var strip := Rect2i(0, ty - 1, W, 5)
	for x in range(0, W, 24):
		m.props.append({"kind": "rails", "pos": Vector2(x * C, (ty + 1) * C), "len": float(mini(24, W - x)) * C})
	var b := Rect2i(xs[2][0] + 3, h[3] + 6, 34, 8)
	var g := _poi("火车站", b)
	m.places["station"] = m.cell_center(b.get_center())
	_shell(b, 1, T.TILE)
	var wx := b.end.x - 10
	for y in range(b.position.y + 1, b.end.y - 1):
		m.set_wall(Vector2i(wx, y), PAINTED)
	for k in 2:
		_gap(Vector2i(wx, b.position.y + 3 + k), Vector2i(1, 0))
	var hall := Rect2i(b.position + Vector2i.ONE, Vector2i(wx - b.position.x - 1, b.size.y - 2))
	_open_door(Vector2i(hall.position.x + 10, b.position.y), Vector2i(1, 0), Vector2i(0, -1), 3, b)
	_open_door(Vector2i(hall.position.x + 10, b.end.y - 1), Vector2i(1, 0), Vector2i(0, 1), 3, b)
	_sign("白塔站", out_doors[-1], Color(0.16, 0.3, 0.46))
	_put("counter", hall.position + Vector2i(2, 1), 0, hall)
	for k in 5:
		_put("benchin", Vector2i(hall.position.x + 1 + k * 4, hall.end.y - 2), 2, hall)
	for k in 5:
		_middle(hall, "luggage", 6)
	_store(hall, "filecab", "office", 2)
	_furnish(Rect2i(wx + 1, b.position.y + 1, b.end.x - wx - 2, b.size.y - 2), "office")
	_windows(b, 4)
	_light(m.cell_center(hall.get_center()), LAMP_COL, 0.8, 140.0, {"power": true, "flicker": true})
	_mob("mutant", hall, rng.randi_range(4, 6), g)
	# goods wagons wherever no street crosses and the platform stays clear
	var cols := [Color(0.5, 0.21, 0.15), Color(0.25, 0.33, 0.27), Color(0.3, 0.34, 0.42), Color(0.47, 0.35, 0.21)]
	var yard := Rect2i(xs[3][0], h[3] + 6, xs[3][1] - xs[3][0], 15)
	var g2 := _poi("货场", yard)
	var x := 5
	while x < W - 12:
		var ln := rng.randi_range(6, 7)
		var free: bool = x + ln < int(xs[2][0]) or x > int(xs[2][1])
		for i in v.size():
			free = free and (x + ln < v[i] - _half(i) - 3 or x > v[i] + _half(i) + 3)
		if not free or rng.randf() < 0.25:
			x += 3
			continue
		var open := rng.randf() < 0.5
		m.props.append({"kind": "boxcar", "pos": Vector2((x + ln * 0.5) * C, (ty + 1) * C), "len": ln, "col": cols[rng.randi() % cols.size()], "open": open})
		for cx in range(x, x + ln):
			for cy in 2:
				m.set_solid(Vector2i(cx, ty + cy))
		if open:
			_container("freight", Vector2i(x + ln / 2, ty + 2), "crate", 3)
		x += ln + rng.randi_range(1, 4)
	for c in _cells(strip):
		used[c] = true
	_raiders(yard, rng.randi_range(2, 3), g2)
	var dock := Rect2i(yard.position, Vector2i(yard.size.x, 7))
	m.paint_rect_cells(dock, T.CONCRETE)
	reserved.append(dock)
	_crate(dock, "freight", "crate", 3)
	for model in ["cont_a", "pallet", "cont_b", "pallet"]:
		_middle(dock, model, 10, 0)


## The northern end of the avenue: the shut gate of the institute's grounds and its guards.
func _gatehouse() -> void:
	var y := 7
	var r := Rect2i(ave - 24, 2, 49, 16)
	var g := _poi("研究所岗哨", r)
	reserved.append(r)
	var cells: Array = []
	for x in range(r.position.x, r.end.x):
		if absi(x - ave) <= 3:
			cells.append(Vector2i(x, y))
			for j in range(0, 10):
				keep[Vector2i(x, y + j)] = true
		else:
			m.set_wall(Vector2i(x, y), 0)
	for c in cells:
		m.set_solid(c)
	m.doors.append({"id": "outer_gate", "cells": cells, "pos": m.cell_center(Vector2i(ave, y)), "rot": 0, "label": "研究所外门", "key": "", "power": false})
	m.places["gate"] = m.cell_center(Vector2i(ave, y + 3))
	m.signs.append({"text": "白塔研究所", "pos": Vector2((ave + 0.5) * C, (y + 1) * C), "rot": 0, "col": Color(0.2, 0.26, 0.3), "high": true})
	for k in [-9, 8]:
		_put("sandbag", Vector2i(ave + k, y + 4), 0)
		_put("flood", Vector2i(ave + k + (2 if k < 0 else -1), y + 2), 0)
		_light(Vector2((ave + k) * C, (y + 3) * C), Color(0.9, 0.96, 1.0), 0.9, 150.0)
	for k in [-6, 5]:
		_put("barrier", Vector2i(ave + k, y + 8), 1)
	for q in [Vector2i(ave - 19, y + 2), Vector2i(ave + 18, y + 2)]:
		_put("watchtower", q, 0)
	var hut := Rect2i(ave + 8, y + 6, 9, 6)
	_shell(hut, 0, T.CONCRETE)
	_open_door(Vector2i(hut.position.x, hut.position.y + 2), Vector2i(0, 1), Vector2i(-1, 0), 2, hut)
	_windows(hut, 3)
	_store(hut.grow(-1), "locker", "tower", 2, "NNE")
	_against(hut.grow(-1), "desk", "NS")
	_light(m.cell_center(hut.get_center()), LAMP_COL, 0.7, 90.0)
	_crate(Rect2i(ave - 18, y + 5, 10, 6), "weapons", "ammo_box", 2)
	_guards(Rect2i(ave - 9, y + 1, 16, 8), 4, g, true)
	m.enemies[-1]["card"] = true    # the officer at the gate carries the pass card


# ================================================================== the institute
## Its own map: the walled core with laboratory and tower, round it the grounds behind a fence, woods and one road.
func generate_institute(seed_: int) -> MapData:
	rng.seed = seed_
	noise.seed = seed_
	noise.frequency = 0.035
	W = 180
	H = 140
	m = MapData.new()
	m.setup(W, H)
	m.region = "institute"
	m.zone_name = "白塔研究所"
	m.terrain.fill(T.SNOW)
	v = [90]
	h = [57, 108]
	ave = v[0]
	v_top = h[0]
	_town_streets()
	# the avenue ends at the steel gate, the inner road at the fence
	m.paint_rect_cells(Rect2i(0, 0, W, 49), T.SNOW)
	for x in [0, W - 20]:
		m.paint_rect_cells(Rect2i(x, 53, 20, 9), T.SNOW)
	m.marks = m.marks.filter(func(q): return q[0].position.y > 50 * C and (q[0].position.y > 70 * C or (q[0].position.x > 20 * C and q[0].position.x < (W - 20) * C)))
	road_pts = [[Vector2(20 * C, 57 * C + 8), Vector2((W - 20) * C, 57 * C + 8)], [Vector2(-40, 108 * C + 8), Vector2(W * C + 40, 108 * C + 8)],
		[Vector2(ave * C + 8, 50 * C), Vector2(ave * C + 8, H * C + 40)]]
	for x in range(ave - 3, ave + 4):
		for y in range(49, 56):
			keep[Vector2i(x, y)] = true
		for y in range(94, 106):
			keep[Vector2i(x, y)] = true
	_institute_ways()
	_institute(Rect2i(ave - 40, 14, 81, 35))
	_grounds()
	_street_life()
	_wild()
	_strays()
	_map_border()
	_settle()
	_outer_woods()
	m.roads = road_pts
	return m


func _institute_ways() -> void:
	var sz := m.px_size()
	m.exits = [{"pos": Vector2(ave * C + 8, sz.y - 44), "name": "南大道"}, {"pos": Vector2(44, 108 * C + 8), "name": "西防火道"}, {"pos": Vector2(sz.x - 44, 108 * C + 8), "name": "东防火道"},
		{"pos": Vector2(60, 60), "name": "后山小径"}, {"pos": Vector2(sz.x - 60, 60), "name": "排水渠"}, {"pos": Vector2(44, 64 * C), "name": "雪坡"},
		{"pos": Vector2(sz.x - 44, 126 * C), "name": "走私客的雪地车", "need": "money", "cost": 4000}, {"pos": Vector2(44, 128 * C), "name": "铁路隧道", "need": "key", "key": "key_tunnel"}]
	m.starts = [Vector2(ave * C + 8, sz.y - 44), Vector2(44, 108 * C + 8), Vector2(sz.x - 44, 108 * C + 8), Vector2(58 * C, sz.y - 50), Vector2(126 * C, sz.y - 50)]
	for q: Vector2 in m.starts + m.exits.map(func(e): return e.pos):
		_clear_area(q, 60)
		_keep_round(q)
	m.player_spawn = m.starts[0]
	m.extracts = [m.exits[1], m.exits[2], m.exits[4]]


## Between the wall of the core and the fence: offices, canteen, housing, the power house, stores.
func _grounds() -> void:
	var ring := Rect2i(18, 8, W - 36, 92)
	# west of the avenue: administration and canteen
	var adm := Rect2i(24, 64, 36, 17)
	var g := _poi("行政楼", adm)
	m.places["admin"] = m.cell_center(adm.get_center())
	var ch := _corridor_house(adm, PLASTER, T.WOOD, 6, 9, 2)
	_sign("一号楼", _door_of(adm), Color(0.2, 0.26, 0.4))
	_furnish(ch.hall, "reception")
	var i := 0
	for rm in ch.n + ch.s:
		_furnish(rm, ["office", "office", "class", "office", "storage"][i % 5])
		if i % 2 == 0:
			_light(m.cell_center(rm.get_center()), COLD, 0.6, 100.0, {"power": true, "flicker": rng.randf() < 0.3})
		i += 1
	_guards(adm.grow(-1), 4, g * 10 + 1000, true)
	var can := Rect2i(64, 64, 18, 13)
	g = _poi("食堂", can)
	_shell(can, 1, T.TILE)
	_open_door(Vector2i(can.position.x + 7, can.end.y - 1), Vector2i(1, 0), Vector2i(0, 1), 3, can)
	_sign("食堂", out_doors[-1], Color(0.5, 0.36, 0.16))
	_open_door(Vector2i(can.end.x - 1, can.position.y + 4), Vector2i(0, 1), Vector2i(1, 0), 2, can)
	for y in range(can.position.y + 4, can.end.y - 3, 3):
		for x in range(can.position.x + 2, can.end.x - 4, 4):
			_put("table", Vector2i(x, y), 0, can.grow(-1))
	_furnish(can.grow(-1), "kitchen")
	_store(can.grow(-1), "fridge", "shop", 3, "NNW")
	_windows(can, 3)
	_light(m.cell_center(can.get_center()), LAMP_COL, 0.7, 120.0, {"power": true})
	_mob("mutant", can.grow(-1), rng.randi_range(3, 5), g)
	var yard := Rect2i(24, 83, 58, 14)
	reserved.append(yard)
	for c in [Vector2i(34, 86), Vector2i(58, 86), Vector2i(76, 86)]:
		_lamp_post(c, yard)
	for k in 4:
		_middle(yard, "bench", 8)
	_put("bus", Vector2i(44, 90), 0, yard)
	for k in 3:
		_car_at(yard, ["car_a", "car_c", "pcar"][k])
	# east: housing, the power house, the motor pool
	_flat_house(Rect2i(98, 64, 24, 12), "SW")
	_flat_house(Rect2i(98, 84, 24, 12), "NE")
	_power_house(Rect2i(126, 63, 34, 18))
	var pool := Rect2i(126, 84, 30, 13)
	m.paint_rect_cells(pool, T.ASPHALT)
	reserved.append(pool)
	g = _poi("车队", pool)
	_put("truck", Vector2i(pool.position.x + 2, pool.position.y + 2), 0, pool)
	_put("truck", Vector2i(pool.position.x + 2, pool.position.y + 7), 0, pool)
	_put("cont_c", Vector2i(pool.end.x - 9, pool.position.y + 2), 0, pool)
	_car_at(pool, "pcar")
	_crate(pool, "garage")
	_crate(pool, "freight", "crate", 3)
	_fence_ring(pool, "chain", "NW")
	_guards(pool, 2, g * 10 + 1000)
	# beside the core: cold store in the west, supply store in the east
	var cold := Rect2i(23, 18, 20, 14)
	g = _poi("样本冷库", cold)
	m.places["cold"] = m.cell_center(cold.get_center())
	_shell(cold, 3, T.TILE)
	_open_door(Vector2i(cold.position.x + 8, cold.end.y - 1), Vector2i(1, 0), Vector2i(0, 1), 3, cold)
	_sign("冷库", out_doors[-1], Color(0.16, 0.4, 0.42))
	for k in 2:
		_furnish(cold.grow(-1), "tanks")
	_store(cold.grow(-1), "labcab", "vault", 2, "NNWE")
	_light(m.cell_center(cold.get_center()), Color(0.4, 0.8, 1.0), 0.8, 130.0, {"flicker": true})
	_mob("mutant", cold.grow(-1), rng.randi_range(3, 4), g)
	_mob("brute", cold.grow(-1), 1, g)
	var sto := Rect2i(138, 18, 20, 14)
	g = _poi("物资库", sto)
	_shell(sto, 3, T.CONCRETE)
	_open_door(Vector2i(sto.position.x + 8, sto.end.y - 1), Vector2i(1, 0), Vector2i(0, 1), 4, sto)
	_sign("二号仓库", out_doors[-1], Color(0.26, 0.3, 0.22))
	for y in range(sto.position.y + 3, sto.end.y - 4, 4):
		for x in range(sto.position.x + 3, sto.end.x - 4, 4):
			_put("shelf", Vector2i(x, y), 0, sto.grow(-1))
	_store(sto.grow(-1), "locker", "tower", 3, "NNWE")
	_crate(sto.grow(-1), "tower", "crate", 4)
	_crate(sto.grow(-1), "weapons", "ammo_box", 3)
	_light(m.cell_center(sto.get_center()), LAMP_COL, 0.7, 120.0)
	_guards(sto.grow(-1), 3, g * 10 + 1000)
	for k in 3:
		_crate(Rect2i(22, 36, 24, 12), "crate" if k else "tech")
		_crate(Rect2i(136, 36, 22, 12), "crate" if k else "medbox", "ammo_box")
	# the outer gate: barriers, towers, nobody has closed it
	g = _poi("外岗", Rect2i(ave - 12, 94, 25, 12))
	m.places["outpost"] = m.cell_center(Vector2i(ave, 100))
	for k in [-8, 6]:
		_put("sandbag", Vector2i(ave + k, 102), 0)
		_put("watchtower", Vector2i(ave + k + (-3 if k < 0 else 2), 95), 0)
	for k in [-5, 5]:
		_put("barrier", Vector2i(ave + k, 103), 1)
	for k in [-7, 7]:
		_put("flood", Vector2i(ave + k, 100), 0)
		_light(m.cell_center(Vector2i(ave + k, 101)), Color(0.9, 0.96, 1.0), 0.9, 150.0)
	_guards(Rect2i(ave - 8, 98, 17, 7), 3, g * 10 + 1000)
	_fence_ring(ring, "iron", "WE")
	# two hunters' huts in the woods outside, somebody has slept there
	for hx: int in [34, 138]:
		var hut := Rect2i(hx, 118, 11, 8)
		g = _poi("猎人小屋", hut)
		_shell(hut, 2, T.WOOD)
		_open_door(Vector2i(hut.position.x + 4, hut.end.y - 1), Vector2i(1, 0), Vector2i(0, 1), 2, hut)
		_windows(hut, 3)
		_furnish(hut.grow(-1), "bed")
		_store(hut.grow(-1), "cabinet", "home", 2)
		_light(m.cell_center(hut.get_center()), LAMP_COL, 0.7, 90.0, {"flicker": true})
		if hx < ave:
			_raiders(hut.grow(-1), 2, g)
		else:
			_mob("mutant", hut.grow(-1), 2, g)


func _power_house(r: Rect2i) -> void:
	var g := _poi("配电房", r)
	m.paint_rect_cells(r, T.CONCRETE)
	reserved.append(r)
	var hut := Rect2i(r.position.x + 2, r.position.y + 2, 12, 8)
	_shell(hut, 0, T.TILE)
	_open_door(Vector2i(hut.position.x + 5, hut.end.y - 1), Vector2i(1, 0), Vector2i(0, 1), 2, hut)
	_sign("变电站", out_doors[-1], Color(0.62, 0.46, 0.1))
	_windows(hut)
	var inner := hut.grow(-1)
	var c := inner.position + Vector2i(1, 0)
	_put("breaker", c, 0, inner)
	keep[c + Vector2i(0, 1)] = true
	m.places["plant"] = m.cell_center(c)
	_store(inner, "toolrack", "garage", 2, "NNE")
	_crate(inner, "tech", "ammo_box", 2)
	for k in 3:
		_put("transformer", Vector2i(r.position.x + 18 + (k % 2) * 7, r.position.y + 3 + (k / 2) * 6), 0, r)
	_put("genset", Vector2i(r.position.x + 18, r.position.y + 13), 0, r)
	_put("genset", Vector2i(r.position.x + 25, r.position.y + 9), 0, r)
	_fence_ring(r, "chain", "SW")
	_light(m.cell_center(hut.get_center()), COLD, 0.8, 110.0)
	_light(m.cell_center(r.get_center() + Vector2i(4, 2)), COLD, 0.9, 160.0, {"power": true})
	_mob("mutant", r, rng.randi_range(3, 4), g)


func _institute(r: Rect2i) -> void:
	var x0 := r.position.x
	var y0 := r.position.y
	m.paint_rect_cells(r, T.CONCRETE)
	reserved.append(r.grow(1))
	_perimeter(r, 0)
	var g := _poi("白塔研究所", r)
	m.places["institute"] = m.cell_center(r.get_center())
	# snow lies on the lawns between the buildings
	for yy in range(y0 + 1, r.end.y - 1):
		for xx in range(x0 + 1, r.end.x - 1):
			if (xx - x0 > 51 and xx - x0 < 80 and yy > y0 + 1 and yy < r.end.y - 4) or yy < y0 + 2 or xx < x0 + 3:
				for k in 4:
					m.set_t(xx * 2 + (k % 2), yy * 2 + (k / 2), T.SNOW)
	# --- gate on the avenue: a steel gate that wants the pass card
	var gx := ave - 3
	var cells: Array = []
	for k in 7:
		m.set_wall(Vector2i(gx + k, r.end.y - 1), -1)
		cells.append(Vector2i(gx + k, r.end.y - 1))
		for j in range(-3, 4):
			keep[Vector2i(gx + k, r.end.y - 1 + j)] = true
	_lock("gate", cells, 0, "研究所大门", "lab_card", false)
	m.places["gate"] = m.cell_center(Vector2i(ave, r.end.y))
	m.signs.append({"text": "白塔研究所", "pos": Vector2((ave + 0.5) * C, r.end.y * C), "rot": 0, "col": Color(0.2, 0.26, 0.3), "high": true})
	# --- breach in the west or east wall: the way in without a card leads through a hot zone
	var west := true
	var bx := x0 if west else r.end.x - 1
	var by := y0 + rng.randi_range(10, 22)
	for k in 3:
		m.set_wall(Vector2i(bx, by + k), -1)
		for j in range(-2, 3):
			keep[Vector2i(bx + j, by + k)] = true
		m.props.append({"kind": "rubble", "pos": m.cell_center(Vector2i(bx + rng.randi_range(-1, 1), by + k)) + Vector2(rng.randf_range(-6, 6), 0)})
	var zp := m.cell_center(Vector2i(bx + (-5 if west else 5), by + 1))
	m.places["breach"] = m.cell_center(Vector2i(bx, by + 1))
	m.rad_zones.append({"pos": zp, "r": 118.0, "power": rng.randf_range(6.0, 8.0), "seen": false})
	_light(zp, Color(0.55, 1.0, 0.35), 0.6, 150.0)
	for k in 3:
		var sc := m.cell_of(zp + Vector2.from_angle(k * TAU / 3.0 + 0.5) * 128.0)
		if m.in_bounds(sc) and not m.is_solid(sc) and not keep.has(sc):
			m.props.append({"kind": "radsign", "pos": m.cell_center(sc), "rot": k * TAU / 3.0})
			used[sc] = true
	# --- laboratory
	var lab := Rect2i(x0 + 4, y0 + 3, 46, 19)
	_poi("研究楼", lab)
	m.places["lab"] = m.cell_center(lab.get_center())
	var ch := _corridor_house(lab, LAB, T.TILE, 8, 11, 3, 2)
	_sign("研究楼", _door_of(lab), Color(0.16, 0.4, 0.42))
	_against(ch.hall, "counter", "W")
	_against(ch.hall, "benchin", "E")
	# the last room on the north side is the server room, the last one on the south side the sample vault
	var srv: Rect2i = ch.n[-1]
	var vault: Rect2i = ch.s[-1]
	_lock_room(srv, ch.cor, "server_door", "机房", "lab_card", true)
	_lock_room(vault, ch.cor, "vault_door", "样本库", "lab_card", true)
	var dc := Vector2i(srv.get_center().x - 1, srv.end.y - 3)
	var okc := _put("console", dc, 0, srv)
	for t in 60:
		if okc:
			break
		dc = _rand_inside(srv, 1)
		okc = _put("console", dc, 0, srv)
	keep[dc + Vector2i(0, 1)] = true
	for k in 5:
		_against(srv, "rack", "NNNWE")
	m.interacts.append({"kind": "device", "id": "server", "pos": m.cell_center(dc) + Vector2(8, 14), "label": "服务器终端"})
	m.places["server"] = m.cell_center(dc)
	_light(m.cell_center(srv.get_center()), Color(0.4, 0.8, 1.0), 0.9, 120.0)
	_store(vault, "leadbox", "vault", rng.randi_range(3, 4), "NNWE")
	_store(vault, "labcab", "vault", 2, "NNWE")
	_store(vault, "labcab", "lab", 2, "NNWE")
	_light(m.cell_center(vault.get_center()), Color(0.55, 1.0, 0.6), 0.7, 110.0)
	m.places["vault"] = m.cell_center(vault.get_center())
	var kinds := ["lab", "tanks", "lab", "office", "lab", "surgery", "lab"]
	var i := 0
	for rm in ch.n.slice(0, -1) + ch.s.slice(0, -1):
		_furnish(rm, kinds[i % kinds.size()])
		if i % 2 == 0:
			_light(m.cell_center(rm.get_center()), COLD, 0.7, 110.0, {"flicker": rng.randf() < 0.35})
		i += 1
	for k in 3:
		_light(m.cell_center(Vector2i(ch.cor.position.x + 6 + k * 16, ch.cor.get_center().y)), Color(1.0, 0.3, 0.22), 0.6, 90.0, {"flicker": true})
	var gl := g * 10 + 1000
	_guards(ch.cor, 2, gl)
	_guards(ch.hall, 2, gl, true)
	_mob("mutant", ch.n[0], 2, gl + 1)
	_mob("mutant", ch.n[1], 2, gl + 1)
	_mob("screamer", ch.n[1], 1, gl + 1)
	# --- barracks
	var bar := Rect2i(x0 + 4, y0 + 25, 21, 8)
	_poi("营房", bar)
	_shell(bar, 1, T.WOOD)
	_open_door(Vector2i(bar.end.x - 1, bar.position.y + 3), Vector2i(0, 1), Vector2i(1, 0), 2, bar)
	_sign("营房", out_doors[-1], Color(0.26, 0.3, 0.22))
	_open_door(Vector2i(bar.position.x + 9, bar.position.y), Vector2i(1, 0), Vector2i(0, -1), 2, bar)
	_furnish(bar.grow(-1), "bunks")
	_windows(bar)
	_light(m.cell_center(bar.get_center()), LAMP_COL, 0.8, 130.0)
	_guards(bar.grow(-1), 3, gl + 2)
	# --- vehicles behind the gate
	var pool := Rect2i(bar.end.x + 2, y0 + 24, ave - 5 - bar.end.x - 2, 10)
	if pool.size.x >= 7:
		_put("truck", Vector2i(pool.position.x + 1, pool.position.y + 1), 0, pool)
		_put("truck", Vector2i(pool.position.x + 1, pool.position.y + 6), 0, pool)
	# --- the tower and its yard
	var ty := Rect2i(x0 + 53, y0 + 3, 26, 29)
	_poi("发射塔", ty)
	var tc := Vector2i(x0 + 62, y0 + 8)
	_put("whitetower", tc, 0, ty)
	m.places["tower"] = m.cell_center(tc + Vector2i(3, 3))
	m.paint_rect_cells(Rect2i(tc - Vector2i(2, 2), Vector2i(10, 14)), T.CONCRETE)
	var cc := Vector2i(tc.x + 2, tc.y + 8)
	_put("txconsole", cc, 0, ty)
	for k in 2:
		keep[cc + Vector2i(k, 1)] = true
	m.interacts.append({"kind": "device", "id": "transmitter", "pos": m.cell_center(cc) + Vector2(8, 14), "label": "发射塔控制台"})
	m.places["transmitter"] = m.cell_center(cc) + Vector2(8, 12)
	for q in [Vector2i(-6, 1), Vector2i(8, 1), Vector2i(-6, 6), Vector2i(8, 6), Vector2i(-2, 9), Vector2i(5, 9)]:
		_put("sandbag" if rng.randf() < 0.6 else "barrier", cc + q, 0 if absi(q.x) < 6 else 1, ty)
	_put("cont_c", Vector2i(ty.position.x + 1, ty.end.y - 6), 0, ty)
	_put("genset", Vector2i(ty.end.x - 5, ty.position.y + 2), 0, ty)
	_put("genset", Vector2i(ty.end.x - 5, ty.position.y + 6), 0, ty)
	# helicopter pad: the last machine left weeks ago
	var pad := Rect2i(ty.position.x + 13, ty.end.y - 12, 11, 11)
	m.paint_rect_cells(pad, T.CONCRETE)
	for c in _cells(pad):
		keep[c] = true
	var pc := Vector2(pad.get_center()) * C + Vector2(8, 8)
	var wh := Color(0.74, 0.74, 0.7)
	for s in [-1, 1]:
		m.marks.append([Rect2(pc + Vector2(s * 20 - 4, -28), Vector2(8, 56)), wh])
	m.marks.append([Rect2(pc + Vector2(-16, -4), Vector2(32, 8)), wh])
	for k in 160:
		m.marks.append([Rect2(pc + (Vector2.from_angle(k * TAU / 160.0) * 70.0).round() - Vector2(2, 2), Vector2(5, 5)), wh])
	var stores := Rect2i(ty.position.x + 1, ty.position.y + 14, 24, 12)
	_crate(stores, "tower", "crate", 4)
	_crate(stores, "weapons", "ammo_box", 3)
	_crate(stores, "tech", "ammo_box", 3)
	for q in [Vector2i(ty.position.x + 1, ty.position.y + 1), Vector2i(ty.end.x - 2, ty.end.y - 2)]:
		if _put("flood", q, 0, ty):
			_light(m.cell_center(q), Color(0.9, 0.96, 1.0), 1.0, 190.0)
	_light(m.cell_center(tc + Vector2i(3, 7)), Color(1.0, 0.35, 0.28), 0.8, 150.0)
	_guards(Rect2i(tc - Vector2i(6, 2), Vector2i(18, 18)), 4, gl + 3)
	_mob("tower_sniper", Rect2i(tc.x - 2, tc.y + 6, 10, 3), 1, gl + 3, "dr10")
	# --- watch towers in the corners, checkpoint in front of the gate
	for q in [Vector2i(x0 + 2, r.end.y - 5), Vector2i(r.end.x - 5, r.end.y - 5)]:
		_put("watchtower", q, 0)
	for k in [-9, 8]:
		_put("sandbag", Vector2i(ave + k, r.end.y + 1), 0)
		_put("flood", Vector2i(ave + k + (2 if k < 0 else -1), r.end.y), 0)
		_light(Vector2((ave + k) * C, (r.end.y + 1) * C), Color(0.9, 0.96, 1.0), 0.9, 150.0)
	for k in [-6, 5]:
		_put("barrier", Vector2i(ave + k, r.end.y + 3), 1)
	_guards(Rect2i(ave - 9, r.end.y, 19, 4), 3, gl + 4, true)
	m.enemies[-1]["card"] = true    # the officer at the gate carries the pass card
	m.places["yard"] = m.cell_center(Vector2i(x0 + 52, y0 + 28))


## A locked doorway: the cells stay shut until the key (and the power) is there. Raid builds the body, View3D the leaf.
func _lock(id: String, cells: Array, rot: int, label: String, key: String, power: bool) -> void:
	var p := Vector2.ZERO
	for c in cells:
		m.set_solid(c)
		p += m.cell_center(c)
	p /= cells.size()
	m.doors.append({"id": id, "cells": cells, "pos": p, "rot": rot, "label": label, "key": key, "power": power})
	for s in [-1, 1]:
		m.interacts.append({"kind": "door", "id": id, "pos": p + (Vector2(0, s * 14) if rot == 0 else Vector2(s * 14, 0)), "label": label})


func _lock_room(room: Rect2i, cor: Rect2i, id: String, label: String, key: String, power: bool) -> void:
	var wy := cor.position.y - 1 if room.position.y < cor.position.y else cor.end.y
	var cells: Array = []
	for x in range(room.position.x, room.end.x):
		if m.wall_at(Vector2i(x, wy)) < 0:
			cells.append(Vector2i(x, wy))
	_lock(id, cells, 0, label, key, power)


# ================================================================== streets, exits, woods
## rot: the side the arm reaches out to (0 south, 1 east, 2 north, 3 west).
func _lamp_post(c: Vector2i, area := Rect2i(), rot := 0) -> bool:
	if not _put("lamp", c, rot, area):
		return false
	_light(m.cell_center(c) + [Vector2(0, 16), Vector2(16, 0), Vector2(0, -16), Vector2(-16, 0)][rot], LAMP_COL, 0.95, 170.0, {"power": true, "flicker": rng.randf() < 0.14, "lamp": true})
	return true


func _street_life() -> void:
	# lamps on alternating sides
	for y in h:
		var s := 1
		for x in range(6, W - 4, 11):
			if not _near_crossing(Vector2i(x, y), 4):
				_lamp_post(Vector2i(x, y + 3 * s), Rect2i(), 2 if s > 0 else 0)
			s = -s
	for i in v.size():
		var s := 1
		for y in range(v_top + 9, H - 10, 11):
			if not _near_crossing(Vector2i(v[i], y), 4):
				_lamp_post(Vector2i(v[i] + (_half(i) + 1) * s, y), Rect2i(), 3 if s > 0 else 1)
			s = -s
	# wrecks along the kerbs, one bus
	for k in W * H / 2200:
		for t in 20:
			var along_h := rng.randf() < 0.5
			var c := Vector2i.ZERO
			var rot := 0
			if along_h:
				c = Vector2i(rng.randi_range(6, W - 12), h[rng.randi() % h.size()] + [-2, 1][rng.randi() % 2])
				rot = [0, 2][rng.randi() % 2]
			else:
				var i := rng.randi() % v.size()
				c = Vector2i(v[i] + [-_half(i), _half(i) - 1][rng.randi() % 2], rng.randi_range(v_top + 6, H - 16))
				rot = [1, 3][rng.randi() % 2]
			if _near_crossing(c, 6):
				continue
			var model: String = ["car_a", "car_b", "car_c", "car_a", "pcar"][rng.randi() % 5]
			if k == 0:
				model = "bus"
				rot = 0
				c = Vector2i(rng.randi_range(8, W - 20), h[1] - 2)
				if _near_crossing(c + Vector2i(5, 0), 11):
					continue
			if _put(model, c, rot):
				var pr: Dictionary = m.props[-1]
				if rng.randf() < 0.7:
					m.containers.append({"kind": "car", "pos": pr.pos, "sprite": "", "model": model, "loot": Items.roll_loot("car", rng.randi_range(1, 3), rng)})
				break
	# road blocks: barriers and hedgehogs with a gap to slip through
	for k in v.size() + 1:
		var i := rng.randi() % v.size()
		var y := rng.randi_range(v_top + 8, H - 18)
		if h.any(func(q): return absi(y - q) < 9):
			continue
		for dx in range(-_half(i), _half(i) + 1, 2):
			if rng.randf() < 0.75:
				_put("barrier" if rng.randf() < 0.6 else "hedgehog", Vector2i(v[i] + dx, y + rng.randi_range(0, 1)), 0)
	# pavements: bins, benches, bus stops, things people dropped
	for k in W * H / 380:
		var along_h := rng.randf() < 0.5
		var c := Vector2i.ZERO
		var side := 1 if rng.randf() < 0.5 else -1
		if along_h:
			c = Vector2i(rng.randi_range(4, W - 8), h[rng.randi() % h.size()] + (3 if side > 0 else -4))
		else:
			var i := rng.randi() % v.size()
			c = Vector2i(v[i] + (_half(i) + 1 if side > 0 else -_half(i) - 2), rng.randi_range(v_top + 6, H - 14))
		var model: String = ["bin", "luggage", "luggage", "bench", "busstop", "bin", "dumpster", "luggage"][rng.randi() % 8]
		var rot := (0 if side < 0 else 2) if along_h else (1 if side < 0 else 3)
		if model == "busstop" and (not along_h or side > 0):
			model = "bin"
		_put(model, c, rot)
	# power poles behind the north street, on both sides of the avenue
	if m.region == "town":
		for x in range(8, W - 6, 20):
			if absi(x - ave) > 8:
				_put("pole", Vector2i(x, h[0] - 6), 0)


func _exits() -> void:
	var e: Array = []
	var west := ["西郊公路", "河西小路", "磨坊路", "砖厂路"]
	var east := ["东郊公路", "采石场公路", "电厂路", "水库路"]
	var south := ["南郊公路", "林场路", "车站大道", "纺织厂路", "铁路边"]
	for i in h.size():
		e.append({"p": Vector2(44, h[i] * C + 8), "n": west[i], "south": i >= 2})
		e.append({"p": Vector2(W * C - 44, h[i] * C + 8), "n": east[i], "south": i >= 2})
	for i in v.size():
		e.append({"p": Vector2(v[i] * C + 8, H * C - 44), "n": south[i], "south": true})
	if whole:
		for q in e:
			m.exits.append({"pos": q.p, "name": q.n})
			if q.south:
				m.starts.append(q.p)
		m.exits.append({"pos": e[1].p + Vector2(0, 48), "name": "走私客的雪地车", "need": "money", "cost": 4000})
		m.exits.append({"pos": e[-1].p + Vector2(48, 0), "name": "铁路隧道", "need": "key", "key": "key_tunnel"})
		for q in m.exits:
			_clear_area(q.pos, 60)
			_keep_round(q.pos)
		m.player_spawn = m.starts[-3]
		m.extracts = m.exits.slice(0, 3)
		return
	_shuffle(e)
	for q in e:
		if q.south:
			m.player_spawn = q.p
			e.erase(q)
			break
	_clear_area(m.player_spawn, 60)
	_keep_round(m.player_spawn)
	e.sort_custom(func(a, b): return a.p.distance_to(m.player_spawn) > b.p.distance_to(m.player_spawn))
	var far: Array = e.slice(0, 7)
	_shuffle(far)
	for i in 4:
		var q: Dictionary = far[i]
		var ex := {"pos": q.p, "name": q.n}
		var col := Color(0.4, 1.0, 0.55)
		if i == 3:
			if rng.randf() < 0.5:
				ex.merge({"need": "money", "cost": 4000, "name": "走私客的雪地车"}, true)
				col = Color(1.0, 0.72, 0.3)
			else:
				ex.merge({"need": "key", "key": "key_tunnel", "name": "铁路隧道"}, true)
				col = Color(0.5, 0.7, 1.0)
		m.extracts.append(ex)
		_clear_area(q.p, 50)
		_keep_round(q.p)
		_light(q.p + Vector2(0, -10), col, 0.9, 140.0)


func _keep_round(p: Vector2) -> void:
	var c := m.cell_of(p)
	for dy in range(-3, 4):
		for dx in range(-3, 4):
			keep[c + Vector2i(dx, dy)] = true


func _tree(p: Vector2) -> void:
	var c := m.cell_of(p)
	if rng.randf() < 0.62:
		m.props.append({"kind": "tree", "pos": p, "size": rng.randi_range(0, 3), "var": rng.randi() % 2, "snow": true})
	else:
		m.props.append({"kind": "baretree", "pos": p, "var": rng.randi() % 3})
	m.set_solid(c)
	used[c] = true


func _blocked_for_tree(p: Vector2) -> bool:
	var c := m.cell_of(p)
	if m.is_solid(c) or used.has(c) or keep.has(c) or m.inside_at(c) > 0:
		return true
	return m.t_at_px(p) != T.SNOW


## Trees: thick woods around the town and the institute, a few in the empty corners of the blocks.
func _wild() -> void:
	var sz := m.px_size()
	var y := 12.0
	while y < sz.y:
		var x := 12.0
		while x < sz.x:
			var p := Vector2(x, y) + Vector2(rng.randf_range(-14, 14), rng.randf_range(-14, 14))
			x += 34.0
			if _blocked_for_tree(p):
				continue
			var c := m.cell_of(p)
			var edge := mini(mini(c.x, W - c.x), mini(c.y, H - c.y))
			var dens := 0.1
			if _in_any(c):
				dens = 0.03
			elif c.y < h[0] - 5 and m.region == "town" or m.region == "institute" and (c.y > 100 or c.y < 10 or c.x < 18 or c.x > W - 19):
				dens = 0.34 + noise.get_noise_2d(p.x * 0.3, p.y * 0.3) * 0.5
			elif edge < 5:
				dens = 0.42
			if rng.randf() < dens:
				_tree(p)
		y += 34.0
	for i in int(sz.x * sz.y / 16000.0):
		var p := Vector2(rng.randf_range(0, sz.x), rng.randf_range(0, sz.y))
		if not _blocked_for_tree(p) and not _in_any(m.cell_of(p)):
			m.props.append({"kind": "bush", "pos": p, "var": rng.randi() % 2, "snow": true})
	# stashes in the woods beside the institute
	for k in 8:
		for t in 40:
			var c := Vector2i(rng.randi_range(4, W - 5), rng.randi_range(5, h[0] - 8) if m.region == "town" else rng.randi_range(112, H - 6))
			if m.is_solid(c) or used.has(c) or keep.has(c) or _in_any(c):
				continue
			_container("crate", c, "ammo_box" if k % 2 == 0 else "crate", rng.randi_range(2, 3))
			break


func _in_any(c: Vector2i) -> bool:
	for r in reserved:
		if r.has_point(c):
			return true
	return false


## Wanderers in the streets, hound packs in the woods.
func _strays() -> void:
	for k in rng.randi_range(9, 12) if m.region == "town" else 3:
		for t in 40:
			var c := Vector2i(rng.randi_range(6, W - 7), rng.randi_range(h[0] + 2, H - 12))
			if not _is_street(c) or m.is_solid(c) or m.inside_at(c) > 0:
				continue
			if not _far_from_start(m.cell_center(c), 480.0):
				continue
			_mob("mutant", Rect2i(c - Vector2i(2, 2), Vector2i(5, 5)), rng.randi_range(1, 3), 200 + k)
			break
	for k in 3:
		for t in 40:
			var c := Vector2i(rng.randi_range(6, W - 7), rng.randi_range(6, h[0] - 8) if m.region == "town" else rng.randi_range(112, H - 8))
			if m.is_solid(c) or _in_any(c):
				continue
			_mob("hound", Rect2i(c - Vector2i(2, 2), Vector2i(5, 5)), rng.randi_range(2, 3), 220 + k)
			break


## Fence around an area with an opening (3 cells) on each named side. Skips cells that are taken.
func _fence_ring(r: Rect2i, kind: String, gaps: String) -> void:
	var skip := {}
	for i in gaps.length():
		match gaps[i]:
			"N", "S":
				var x := rng.randi_range(r.position.x + 2, r.end.x - 5)
				for k in 3:
					skip[Vector2i(x + k, r.position.y if gaps[i] == "N" else r.end.y - 1)] = true
			_:
				var y := rng.randi_range(r.position.y + 2, r.end.y - 5)
				for k in 3:
					skip[Vector2i(r.position.x if gaps[i] == "W" else r.end.x - 1, y + k)] = true
	var runs: Array = []
	for side in 4:
		var d := Vector2i(1, 0) if side < 2 else Vector2i(0, 1)
		var o: Vector2i = [r.position, Vector2i(r.position.x, r.end.y - 1), r.position, Vector2i(r.end.x - 1, r.position.y)][side]
		var ln := r.size.x if side < 2 else r.size.y
		var run: Array = []
		for i in ln:
			var c := o + d * i
			var corner := side >= 2 and (i == 0 or i == ln - 1)
			if skip.has(c) or keep.has(c) or (m.is_solid(c) and not corner) or (used.has(c) and not corner) or rng.randf() < 0.03:
				if run.size() > 1:
					runs.append(run)
				run = []
				continue
			run.append(c)
		if run.size() > 1:
			runs.append(run)
	for run in runs:
		for c in run:
			m.set_solid(c)
			used[c] = true
		m.fences.append({"kind": kind, "cells": run})


## Enemies that ended up in a spot walled in by furniture move to the nearest open one.
func _settle() -> void:
	var seen := {}
	var queue: Array[Vector2i] = [m.cell_of(m.player_spawn)]
	seen[queue[0]] = true
	var i := 0
	while i < queue.size():
		var c := queue[i]
		i += 1
		for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var q: Vector2i = c + d
			if not seen.has(q) and m.in_bounds(q) and not m.is_solid(q):
				seen[q] = true
				queue.append(q)
	for e in m.enemies.duplicate():
		var c := m.cell_of(e.pos)
		if seen.has(c):
			continue
		var best := Vector2i(-1, -1)
		for r in range(1, 9):
			for dy in range(-r, r + 1):
				for dx in range(-r, r + 1):
					var q := c + Vector2i(dx, dy)
					if maxi(absi(dx), absi(dy)) == r and seen.has(q) and best.x < 0:
						best = q
			if best.x >= 0:
				break
		if best.x >= 0:
			e.pos = m.cell_center(best)
		else:
			m.enemies.erase(e)


## Woods beyond the edge of the map (nobody can go there): the town does not end in a bare field.
func _outer_woods() -> void:
	var sz := m.px_size()
	var out := 190.0
	var y := -out
	while y < sz.y + out:
		var x := -out
		while x < sz.x + out:
			var p := Vector2(x, y) + Vector2(rng.randf_range(-13, 13), rng.randf_range(-13, 13))
			x += 33.0
			if p.x > -6.0 and p.y > -6.0 and p.x < sz.x + 6.0 and p.y < sz.y + 6.0:
				continue
			var c := m.cell_of(p)
			var street := false
			for k in v.size():
				street = street or (absi(c.x - v[k]) <= _half(k) + 2 and (c.y > 0 or (v[k] == ave and m.region == "town")))
			for k in h.size():
				street = street or (absi(c.y - h[k]) <= 4 and (m.region == "town" or k > 0))
			if street or rng.randf() > 0.62:
				continue
			if rng.randf() < 0.72:
				m.props.append({"kind": "tree", "pos": p, "size": rng.randi_range(0, 3), "var": rng.randi() % 2, "snow": true, "outside": true})
			else:
				m.props.append({"kind": "baretree", "pos": p, "var": rng.randi() % 3, "outside": true})
		y += 33.0
