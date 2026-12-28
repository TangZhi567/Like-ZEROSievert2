class_name Houses3D
extends RefCounted
## The houses of a map as houses: every one gets a front, signs, posters and a roof. Made by Walls3D, which knows what
## stands where; nothing here changes a wall, a door or a window of the game.
##
## Two kinds of things:
##   what is fixed to a wall below its top goes down with that wall (UV2.y names the cell, as in Walls3D);
##   what stands above the walls (roof, upper storeys, signs) belongs to the house and fades in FADE seconds while the
##   player is inside, or looks at somebody inside.
## How high a house may be: Roof3D.RISE. What can be tuned per kind of house: _town(), _forest() and _camp().

const FADE := 0.25
const RENDER := Facade3D.RENDER
const THAW := 0.42                      # how much snow has slid off the roofs, 0..1
const SHOPS := [0, 1, 7, 13, 8, 12, 21, 22, 30, 26, 13, 7]         # numbers of posters, see tools/gen_posters.py
const FUN := [2, 9, 15, 23, 29, 39, 2, 9]
const ORDERS := [3, 4, 5, 6, 17, 18, 19, 24, 31, 36, 37, 34, 4, 3, 28]
const SLOGANS := [10, 11, 25, 32, 33, 16, 27, 20, 28]
const PLASTERS := [Color(0.62, 0.52, 0.34), Color(0.58, 0.44, 0.38), Color(0.5, 0.54, 0.44), Color(0.46, 0.52, 0.55), Color(0.62, 0.6, 0.55), Color(0.56, 0.5, 0.42)]


class Front:
	var xf := Transform3D.IDENTITY      # x along the wall from its left corner, y up, z out of it
	var n := 0                          # cells
	var at: Array[Vector2i] = []        # the wall cell of each metre
	var what := PackedByteArray()       # 0 wall, 1 window, 2 doorway, 3 hole
	var taken: Array = []               # [from, to] along the wall: somebody has put something there
	var high: Array = []                # the same above the wall: signs, canopies

	func runs(kind: int) -> Array:
		var out: Array = []
		var i := 0
		while i < n:
			if what[i] != kind:
				i += 1
				continue
			var j := i
			while j < n and what[j] == kind:
				j += 1
			out.append([i, j])
			i = j
		return out

	func clear(a: float, b: float) -> bool:
		if a < 0.22 or b > n - 0.22:
			return false
		for i in range(floori(a), mini(n, ceili(b))):
			if what[i] != 0:
				return false
		for t: Array in taken:
			if a < t[1] and b > t[0]:
				return false
		return true

	func take(a: float, b: float) -> void:
		taken.append([a, b])

	## The place nearest to x where no sign and no canopy stands out over the wall.
	func free_above(x: float) -> float:
		for i in 40:
			var q := x + (i / 2) * 0.35 * (1.0 if i % 2 else -1.0)
			if q < 0.7 or q > n - 0.7:
				continue
			var ok := true
			for t: Array in high:
				if q > t[0] - 0.2 and q < t[1] + 0.2:
					ok = false
			if ok:
				return q
		return x

	## A free stretch of w metres, its middle; -1: there is none.
	func room(rng: RandomNumberGenerator, w: float, near := -1.0) -> float:
		for t in 24:
			var m := rng.randf_range(0.3 + w * 0.5, maxf(0.4 + w * 0.5, n - 0.3 - w * 0.5)) if near < 0.0 else near + rng.randf_range(-1.0, 1.0) * (0.4 + t * 0.16)
			if clear(m - w * 0.5, m + w * 0.5):
				take(m - w * 0.5, m + w * 0.5)
				return m
		return -1.0


class House:
	var rect: Rect2i
	var name_ := ""
	var kind := 0
	var ruin := 0.0                     # share of its outer wall that is missing
	var rooms := {}                     # numbers of its rooms in Walls3D
	var signs: Array = []
	var south: Front
	var east: Front
	var skin: Array = []                # outside of its walls: layer, colour, height of the lower band, its layer, its colour
	var skin2: Array = []               # the same for the part east of split
	var split := 0
	var rng := RandomNumberGenerator.new()
	var up := MB.new()
	var sheets := Paper3D.new()         # posters and marks that fade with the roof
	var ink := Paper3D.new()
	var nodes: Array = []
	var k := 1.0                        # 1: the roof is on
	var close_at := 0.0
	var b: Rect2                        # outside of the walls (m)
	var hooks: Array = []               # where wires can be fastened (m)
	var used := {}                      # poster -> how often it has been pasted up here
	var cover := Rect2()                # a roof without walls: it fades when somebody stands under it

	func has(c: Vector2i) -> bool:
		return rect.has_point(c)


var map: MapData
var region := ""                         # see region_of
var walls: Walls3D                      # only while the map is built
var view: View3D
var list: Array = []
var at := PackedInt32Array()            # cell -> number of the house + 1
var chunks := {}                        # Vector2i -> [MB, Paper3D posters, Paper3D marks]
var up_mat: ShaderMaterial
var low_mat: ShaderMaterial
var snow := 0.0
var lamps: Array = []                   # [OmniLight3D, energy, kind]: 0 burns, 1 only with power, 2 flickers with power
var roofs: ImageTexture
var posted := false
var poles: Array = []                   # Wires3D.Pole
var t := 0.0
var _b: MB
var _from := 0
var _own := -1


# ================================================================== finding them
## The region of a map; the camp, which counts as forest in the rules, is "hub" here: it alone has a palisade.
static func region_of(m: MapData) -> String:
	return ("town" if m.snowy() else m.region) if m.palisade.is_empty() else "hub"


func find(w: Walls3D, parent: Node3D) -> void:
	walls = w
	map = w.map
	region = region_of(map)
	view = parent.get("view")
	snow = 1.0 if region == "town" else 0.0
	at.resize(map.cw * map.ch)
	if map.level:
		for q: Dictionary in map.level.built:
			var h := House.new()
			h.rect = q.rect
			h.cover = q.cover
			h.b = Rect2(h.cover.position + Vector2(2.6, 2.6), h.cover.size - Vector2(2.6, 2.6))      # a roof on posts (_over_pumps)
			list.append(h)
			if h.rect.has_area():
				h.b = Rect2(Vector2(h.rect.position) + Vector2(0.2, 0.2), Vector2(h.rect.size) - Vector2(0.4, 0.4))
				_look_at(h)
				_claim(h)
				_skin(h)
		return
	var rects: Array[Rect2i] = []
	if region == "town":
		var seen := {}
		for y in map.ch:
			for x in map.cw:
				if map.inside[y * map.cw + x] == 0 or seen.has(Vector2i(x, y)):
					continue
				var r := Rect2i(x, y, 1, 1)
				var todo: Array[Vector2i] = [Vector2i(x, y)]
				seen[Vector2i(x, y)] = true
				while not todo.is_empty():
					var c: Vector2i = todo.pop_back()
					r = r.expand(c).expand(c + Vector2i.ONE)
					for d: Vector2i in [Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0), Vector2i(0, -1)]:
						if map.inside_at(c + d) > 0 and not seen.has(c + d):
							seen[c + d] = true
							todo.append(c + d)
				rects.append(r)
	else:
		for rm: Rect2i in map.rooms:
			rects.append(rm.grow(1))
	for r in rects:
		var inner := false
		for q in rects:
			if q != r and q.encloses(r):
				inner = true
		if inner or r.size.x < 4 or r.size.y < 4:
			continue
		var h := House.new()
		h.rect = r
		h.b = Rect2(Vector2(r.position) + Vector2(0.2, 0.2), Vector2(r.size) - Vector2(0.4, 0.4))
		h.rng.seed = hash([region, map.zone_name, 0 if region == "hub" else int(Game.raid_seed), r.position, r.size])
		list.append(h)
		_look_at(h)
		_claim(h)
		_skin(h)


func _claim(h: House) -> void:
	for y in range(maxi(0, h.rect.position.y), mini(map.ch, h.rect.end.y)):
		for x in range(maxi(0, h.rect.position.x), mini(map.cw, h.rect.end.x)):
			at[y * map.cw + x] = list.size()


## While a level is baked everything is kept apart house by house: the number of the one that cell c belongs to (+ 1), or 0.
func part_of(c: Vector2i) -> int:
	return at[c.y * map.cw + c.x] if ModelLib.off and map.in_bounds(c) else 0


func _look_at(h: House) -> void:
	var r := h.rect
	var best := 1 << 30
	for p in map.pois:
		if (p.rect as Rect2i).has_point(r.get_center()) and p.rect.get_area() < best:
			best = p.rect.get_area()
			h.name_ = p.name
	var kinds := {}
	var gone := 0
	var all := 0
	for y in range(r.position.y, r.end.y):
		for x in range(r.position.x, r.end.x):
			var c := Vector2i(x, y)
			var id := walls.room_at(c)
			if id > 0:
				h.rooms[id] = true
			if x > r.position.x and x < r.end.x - 1 and y > r.position.y and y < r.end.y - 1:
				continue
			all += 1
			var k := map.wall_at(c)
			if k >= 0:
				kinds[k] = kinds.get(k, 0) + 1
			else:
				gone += 1
	for k in kinds:
		if kinds[k] > kinds.get(h.kind, 0):
			h.kind = k
	h.ruin = maxf(0.0, gone - 6.0) / all
	for s in map.signs:
		if not s.get("high", false) and Rect2(r.grow(1)).has_point(Vector2(s.pos) / 16.0):
			h.signs.append(s)
			s["house"] = true
	h.south = _front(h, false)
	h.east = _front(h, true)


func _front(h: House, east: bool) -> Front:
	var f := Front.new()
	var r := h.rect
	f.n = r.size.y if east else r.size.x
	f.xf = Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(h.b.end.x, 0, r.end.y)) if east else Transform3D(Basis.IDENTITY, Vector3(r.position.x, 0, h.b.end.y))
	for i in f.n:
		f.at.append(Vector2i(r.end.x - 1, r.end.y - 1 - i) if east else Vector2i(r.position.x + i, r.end.y - 1))
	f.what.resize(f.n)
	var i := 0
	while i < f.n:
		if map.wall_at(f.at[i]) >= 0:
			f.what[i] = 1 if map.windows.has(f.at[i]) else 0
			i += 1
			continue
		var j := i
		while j < f.n and map.wall_at(f.at[j]) < 0:
			j += 1
		for k in range(i, j):
			f.what[k] = 2 if j - i in [2, 4, 7] else 3
		i = j
	return f


## What the house is plastered or painted with outside.
func _skin(h: House) -> void:
	var g := h.rng
	var st: Array = Walls3D.STYLE.get(h.kind, Walls3D.STYLE[0])
	h.skin = [st[0], st[1], st[2], st[3], st[4]]
	match h.name_:
		"镇公所":
			h.skin = [RENDER, Color(0.64, 0.5, 0.29), 0.46, MB.CONCRETE, Color(0.42, 0.4, 0.38)]
		"诊所":
			h.skin = [RENDER, Color(0.5, 0.57, 0.5), 0.42, MB.CONCRETE, Color(0.4, 0.4, 0.4)]
		"学校":
			h.skin = [RENDER, Color(0.6, 0.58, 0.53), 0.5, MB.PAINT, Color(0.24, 0.38, 0.44)]
		"警察局":
			h.skin = [RENDER, Color(0.57, 0.57, 0.56), 0.62, MB.PAINT, Color(0.17, 0.25, 0.4)]
		"公寓楼":
			h.skin[1] = Facade3D.pick(g, [Color(0.54, 0.53, 0.5), Color(0.58, 0.52, 0.44), Color(0.5, 0.54, 0.55)])
		"商店街":
			h.skin = [RENDER, Facade3D.pick(g, PLASTERS), 0.4, MB.CONCRETE, Color(0.42, 0.42, 0.41)]
			h.split = h.rect.get_center().x
			h.skin2 = [MB.BRICK, Color(0.55, 0.52, 0.49), 0.0, -1, Color()] if g.randf() < 0.5 else [MB.PLASTER if g.randf() < 0.4 else RENDER, Facade3D.pick(g, PLASTERS), 0.5, MB.WALLTILE, Color(0.36, 0.46, 0.48)]
		"营房":
			h.skin = [RENDER, Color(0.44, 0.49, 0.38), 0.5, MB.PAINT, Color(0.22, 0.28, 0.22)]
		"汽修厂":
			h.skin = [MB.CORR, Color(0.42, 0.5, 0.55), 0.6, MB.CONCRETE, Color(0.44, 0.44, 0.43)]
		"汽水厂":
			h.skin = [MB.CORR, Color(0.5, 0.47, 0.4), 0.6, MB.BRICK, Color(0.5, 0.47, 0.44)]
		"仓库", "物资库":
			h.skin = [MB.CORR, Color(0.36, 0.42, 0.36), 0.6, MB.CONCRETE, Color(0.42, 0.42, 0.41)]
		"消防队":
			h.skin = [RENDER, Color(0.55, 0.24, 0.19), 0.5, MB.CONCRETE, Color(0.42, 0.4, 0.38)]
		"文化宫":
			h.skin = [RENDER, Color(0.6, 0.42, 0.36), 0.48, MB.CONCRETE, Color(0.42, 0.4, 0.38)]
		"火车站":
			h.skin = [RENDER, Color(0.46, 0.54, 0.58), 0.48, MB.CONCRETE, Color(0.4, 0.4, 0.4)]
		"酒店":
			h.skin = [RENDER, Color(0.6, 0.53, 0.42), 0.46, MB.CONCRETE, Color(0.42, 0.4, 0.38)]
		"行政楼":
			h.skin = [RENDER, Color(0.56, 0.56, 0.53), 0.5, MB.CONCRETE, Color(0.36, 0.38, 0.4)]
		"民房":
			h.skin[1] = Facade3D.pick(g, [Color(0.5, 0.48, 0.46), Color(0.44, 0.4, 0.36), Color(0.54, 0.46, 0.36), Color(0.42, 0.46, 0.44)])
		"加油站":
			h.skin = [RENDER, Color(0.6, 0.58, 0.52), 0.55, MB.PAINT, Color(0.5, 0.17, 0.13)]
		"哨站":
			if g.randf() < 0.5:
				h.skin = [RENDER, Color(0.5, 0.52, 0.44), 0.5, MB.PAINT, Color(0.24, 0.3, 0.22)]
	if region == "hub" and h.kind == 1:
		h.skin = [MB.BRICK, Color(0.56, 0.53, 0.5), 0.0, -1, Color()]


## The outside of the wall at cell c, or nothing: then it is as its kind is (Walls3D.STYLE).
func skin_of(c: Vector2i) -> Array:
	var i := at[c.y * map.cw + c.x] if map.in_bounds(c) else 0
	if i == 0:
		return []
	var h: House = list[i - 1]
	return h.skin2 if h.split > 0 and c.x >= h.split else h.skin


# ================================================================== building
func _mats() -> void:
	up_mat = Mats.prop({"hole": 2.0, "snow": snow * 0.85, "moss": 0.0 if snow > 0.0 else 0.5, "out": 0.9})
	up_mat.set_shader_parameter("thaw", THAW)
	low_mat = Mats.prop({"cut": 2.0, "hole": 2.0, "snow": snow * 0.7, "moss": 0.0 if snow > 0.0 else 0.3, "out": 0.8})
	low_mat.set_shader_parameter("cut_tex", walls.cut_tex)


## What build() made when the level was baked. list is in the order of map.level.built.
func restore(parent: Node3D) -> void:
	_mats()
	var wear := {"up": up_mat, "low": low_mat, "poster": Paper3D.poster_mat(walls.cut_tex), "mark": Paper3D.mark_mat(walls.cut_tex)}
	for n: MeshInstance3D in map.level.take("fronts") + map.level.take("roofs"):
		n.material_override = wear[n.get_meta("mat")]
		parent.add_child(n)
		if n.get_meta("kind") == "roofs":
			list[int(n.get_meta("at"))].nodes.append(n)
	for i in list.size():
		list[i].up = null
		list[i].sheets = null
		list[i].ink = null
	var burn: Array = []
	for q: Dictionary in map.level.built:
		burn.append_array(q.lamps)
	for q: Array in burn:
		var l := OmniLight3D.new()
		l.position = q[0]
		l.light_color = q[1]
		l.omni_range = q[2]
		l.light_energy = 0.0
		l.omni_attenuation = 1.3
		l.shadow_enabled = false
		parent.add_child(l)
		lamps.append([l, q[3], q[4], q[5]])
	_roofs()


func build(parent: Node3D) -> void:
	_mats()
	for h: House in list.duplicate():
		match region:
			"town": _town(h)
			"hub": _camp(h)
			_: _forest(h)
		_drops(h)
		_seal()
		h.up.home()
	_loose()
	_seal()
	_flush(parent)
	_roofs()


func _roofs() -> void:
	# which spots have a roof: the dark outside the player's sight does not fall on roofs (post.gdshader)
	var by := PackedByteArray()
	by.resize(map.cw * map.ch)
	for h: House in list:
		for q: Rect2i in [h.rect.grow(1), Rect2i(h.cover)]:
			for y in range(maxi(0, q.position.y), mini(map.ch, q.end.y)):
				for x in range(maxi(0, q.position.x), mini(map.cw, q.end.x)):
					by[y * map.cw + x] = 255
	roofs = ImageTexture.create_from_image(Image.create_from_data(map.cw, map.ch, false, Image.FORMAT_R8, by))
	walls = null


func _flush(parent: Node3D) -> void:
	var pm := Paper3D.poster_mat(walls.cut_tex)
	var mm := Paper3D.mark_mat(walls.cut_tex)
	for key: Vector2i in chunks:
		var q: Array = chunks[key]
		if not (q[0] as MB).v.is_empty():
			Mats.tag(Mats.put(parent, q[0].commit(), low_mat), "fronts", "low", null, -1000 - key.x)
		if not (q[1] as Paper3D).v.is_empty():
			Mats.tag(Paper3D.put(parent, q[1].commit(), pm), "fronts", "poster", null, -1000 - key.x)
		if not (q[2] as Paper3D).v.is_empty():
			Mats.tag(Paper3D.put(parent, q[2].commit(), mm), "fronts", "mark", null, -1000 - key.x)
	for i in list.size():
		var h: House = list[i]
		if not h.up.v.is_empty():
			h.nodes.append(Mats.tag(Mats.put(parent, h.up.commit(), up_mat), "roofs", "up", i, i + 1))
		if not h.sheets.v.is_empty():
			h.nodes.append(Mats.tag(Paper3D.put(parent, h.sheets.commit(), pm), "roofs", "poster", i, i + 1))
		if not h.ink.v.is_empty():
			h.nodes.append(Mats.tag(Paper3D.put(parent, h.ink.commit(), mm), "roofs", "mark", i, i + 1))
		h.up = null
		h.sheets = null
		h.ink = null
	for l: Array in lamps:
		parent.add_child(l[0])


func _chunk(c: Vector2i) -> Array:
	var key := Vector2i(-1000 - part_of(c), 0) if part_of(c) > 0 else c / Walls3D.CHUNK
	if not chunks.has(key):
		chunks[key] = [MB.new(), Paper3D.new(), Paper3D.new()]
	return chunks[key]


## What is built from now on is fixed to the wall of metre i of the front and goes down with it.
func _on(f: Front, i: float) -> MB:
	_seal()
	var c := f.at[clampi(int(i), 0, f.n - 1)]
	_b = _chunk(c)[0]
	_b.xf = f.xf
	_from = _b.uv2.size()
	_own = walls._i(c)
	return _b


func _seal() -> void:
	if _b:
		var a := _b.uv2
		var s := -2.0 - _own
		for k in range(_from, a.size()):
			a[k] = Vector2(a[k].x, s)
		_b.uv2 = a
		_b.home()
	_b = null


## Upper part of the house, in the frame of a front.
func _up(h: House, f: Front) -> MB:
	_seal()
	h.up.xf = f.xf
	return h.up


func _mark(f: Front, cell: Rect2, x: float, y: float, w: float, h: float, col: Color, z := 0.006, layer := -1, flip := false) -> void:
	for i in range(maxi(0, floori(x)), mini(f.n, ceili(x + w))):
		var a := maxf(x, i)
		var e := minf(x + w, i + 1.0)
		if i == 0:
			a = maxf(a, 0.2)
		if i == f.n - 1:
			e = minf(e, f.n - 0.2)
		if f.what[i] == 2 or f.what[i] == 3 or e - a < 0.01:
			continue
		var p := Vector2((a - x) / w, (e - x) / w)
		if f.what[i] == 1:            # above and below the window
			continue
		(_chunk(f.at[i])[2] as Paper3D).mark(f.xf, cell, x, y, w, h, z, col, walls._i(f.at[i]), layer, flip, p)


func _poster(f: Front, id: int, x: float, y: float, h: float, tear: float, age: float, roll := 0.0, loose := 0.0, z := 0.012) -> void:
	var c := f.at[clampi(int(x), 0, f.n - 1)]
	(_chunk(c)[1] as Paper3D).poster(f.xf, id, Vector3(x, y, z), h, walls._i(c), tear, age, roll, loose)


# ================================================================== pieces that many houses share
## Posters over a stretch of wall, two rows high: what is left of old ones below, newer ones on top, now and then the same
## sheet two or three times side by side.
func _paste(h: House, f: Front, x0: float, x1: float, set_: Array, k := 1.0) -> void:
	var g := h.rng
	var w := x1 - x0
	if w < 0.5:
		return
	var z := 0.009
	for layer in 2:
		for row in 2:
			var x := x0 + g.randf_range(0.26, 0.46)
			var again := 0
			var id := 0
			var hh := 0.9
			var skip := false
			while x < x1 - 0.22:
				if again <= 0:
					for tries in 4:
						id = Facade3D.pick(g, set_) if g.randf() < 0.8 and tries < 3 else Facade3D.pick(g, FUN + ORDERS + SLOGANS)
						if h.used.get(id, 0) < 2:
							break
					h.used[id] = h.used.get(id, 0) + 1
					if layer == 0 and g.randf() < 0.3:
						id = Facade3D.pick(g, [35, 36, 38])
					hh = g.randf_range(0.74, 1.04)
					again = 1 if g.randf() < 0.72 else 2 + g.randi() % 2
					skip = g.randf() > (0.8 if layer == 0 else 0.66) * k
				again -= 1
				var ww := hh / 1.5
				if x + ww * 0.44 > x1:
					break
				if not skip:
					z += 0.0012
					var y := minf((0.34 if row == 0 else 1.32) + g.randf_range(-0.06, 0.1), 2.35 - hh)
					if layer == 0:
						_poster(f, id, x, y, hh, g.randf_range(0.3, 0.85), g.randf_range(0.45, 1.0), g.randf_range(-0.05, 0.05), 0.0, z)
					else:
						_poster(f, id, x, y, hh, g.randf_range(0.0, 0.4), g.randf_range(0.0, 0.4), g.randf_range(-0.045, 0.045), g.randf_range(0.06, 0.16) if g.randf() < 0.3 else 0.0, z)
				x += ww * (g.randf_range(0.98, 1.06) if again > 0 else g.randf_range(0.9, 1.3))
	for i in int(w * 1.3 * k):
		if g.randf() < 0.6:
			z += 0.0012
			_poster(f, 40 + g.randi() % 12, g.randf_range(x0 + 0.16, x1 - 0.16), g.randf_range(0.6, 1.8), g.randf_range(0.2, 0.34), g.randf_range(0.0, 0.3), g.randf_range(0.0, 0.6), g.randf_range(-0.12, 0.12), 0.0, z)
	f.take(x0, x1)


## Slips of paper around the doors, at the height of the eyes.
func _slips(h: House, f: Front) -> void:
	var g := h.rng
	for r: Array in f.runs(2):
		for s in 2:
			for i in g.randi() % 4:
				var x: float = r[0] - g.randf_range(0.3, 0.75) if s == 0 else r[1] + g.randf_range(0.3, 0.75)
				if x < 0.35 or x > f.n - 0.35 or f.what[int(x)] != 0:
					continue
				_poster(f, 40 + g.randi() % 16, x, g.randf_range(1.15, 1.9), g.randf_range(0.18, 0.3), g.randf_range(0.0, 0.3), g.randf_range(0.0, 0.6), g.randf_range(-0.1, 0.1), 0.0, 0.03 + i * 0.0012)


## What years leave on a wall: damp at its foot, dirt below sills and under the eaves, plaster that fell off, cracks.
func _age(h: House, f: Front, k := 1.0, sills := true) -> void:
	var g := h.rng
	var sk := h.skin
	var plaster: bool = sk[0] in [RENDER, MB.PLASTER]
	var x := 0.2
	while x < f.n - 0.3:
		var w := minf(g.randf_range(2.6, 4.6), f.n - 0.2 - x)
		if w < 0.5:
			break
		_mark(f, Facade3D.pick(g, Paper3D.DAMP), x, 0.0, w, g.randf_range(0.7, 1.25), Color(0.13, 0.125, 0.09, g.randf_range(0.5, 0.85) * k), 0.004, -1, g.randf() < 0.5)
		x += w
	if sk[0] == MB.LOGS:
		return
	for i in int(f.n * 0.36 * k) + 1:
		var w := g.randf_range(0.8, 1.8)
		var m := g.randf_range(0.4, maxf(0.5, f.n - 0.4 - w))
		var rust := g.randf() < 0.35
		_mark(f, Facade3D.pick(g, Paper3D.RUSTY if rust else Paper3D.STREAKS), m, 2.4 - g.randf_range(0.9, 1.9), w, 0.0 + g.randf_range(0.9, 1.9) * 1.0, Color(0.34, 0.15, 0.06, 0.7 * k) if rust else Color(0.1, 0.1, 0.09, g.randf_range(0.45, 0.8) * k), 0.005, -1, g.randf() < 0.5)
	var lay := MB.BRICK if plaster else -1
	if plaster:                                              # it goes first where the wall is wet: at the foot and at the top
		var bare := Color(0.5, 0.47, 0.45, 1.0)
		for i in int(f.n * 0.19 * k) + 1:
			var s := g.randf_range(1.5, 3.4)
			var m := g.randf_range(-0.2, maxf(0.0, f.n - s + 0.2))
			var q := g.randf()
			if q < 0.45:
				_mark(f, Paper3D.OFF_FOOT, m, 0.0, s, g.randf_range(0.8, 1.5), bare, 0.0035, lay, g.randf() < 0.5)
			elif q < 0.62:
				var hh := g.randf_range(0.7, 1.2)
				_mark(f, Paper3D.OFF_TOP, m, 2.4 - hh, s, hh, bare, 0.0035, lay, g.randf() < 0.5)
			else:
				var hh := minf(s * g.randf_range(0.5, 0.75), 1.7)
				_mark(f, Facade3D.pick(g, Paper3D.OFF), m, g.randf_range(0.15, 2.35 - hh), s, hh, bare, 0.0035, lay, g.randf() < 0.5)
	for i in int(f.n * 0.16 * k) + 1:
		var s := g.randf_range(0.7, 1.6)
		_mark(f, Facade3D.pick(g, Paper3D.CRACKS), g.randf_range(0.3, maxf(0.4, f.n - 0.3 - s)), g.randf_range(0.3, 1.2), s, s, Color(0.08, 0.075, 0.07, 0.8 * k), 0.0045, -1, g.randf() < 0.5)
	if sills:
		for r: Array in f.runs(1):
			_below(f, r[0], r[1], g, k)


## Dirt below a window (the cells there are windows: only the part under the sill is wall).
func _below(f: Front, i0: int, i1: int, g: RandomNumberGenerator, k := 1.0) -> void:
	for i in range(i0, i1):
		var c := f.at[i]
		(_chunk(c)[2] as Paper3D).mark(f.xf, Facade3D.pick(g, Paper3D.STREAKS), i, 0.0, 1.0, 0.45, 0.005, Color(0.1, 0.1, 0.09, g.randf_range(0.5, 0.9) * k), walls._i(c), -1, g.randf() < 0.5)


func _scrawl(h: House, f: Front, x: float, y: float, s: float, cell: Rect2, col: Color) -> void:
	_mark(f, cell, x - s * cell.size.x / cell.size.y * 0.5, y, s * cell.size.x / cell.size.y, s, col, 0.008)


## The doorways of a front. o: canopy (-1 none), leaf, col, lintel skin, step, y (height of the canopy)
func _doors(h: House, f: Front, o: Dictionary) -> void:
	var g := h.rng
	for r: Array in f.runs(2):
		var i0: int = r[0]
		var i1: int = r[1]
		if i1 - i0 > 4:
			continue
		var big := i1 - i0 == 4
		var sk := h.skin2 if h.split > 0 and f == h.south and f.at[i0].x >= h.split else h.skin
		var b := _on(f, i0)
		Facade3D.lintel(b, i0, i1, sk[0], sk[1], o.get("trim", Facade3D.WHITE), 2.16 if big else 2.06)
		b = _on(f, i0 - 1)
		Facade3D.jambs(b, i0, i1, o.get("trim", Facade3D.WHITE), 2.16 if big else 2.06)
		if o.get("step", true) and not big:
			b = _on(f, i0)
			Facade3D.step(b, g, i0, i1)
		if not big and o.get("leaf", -1) >= 0:
			for d: float in ([1.0, -1.0] if g.randf() < 0.5 else [-1.0, 1.0]):
				var hx := i1 + 0.12 if d > 0.0 else i0 - 0.12
				var a := minf(hx, hx + d * 1.0)
				if f.clear(a, a + 1.0) and g.randf() < 0.85:
					b = _on(f, hx + d * 0.5)
					Facade3D.leaf(b, g, hx, d, o.leaf, Facade3D.vary(o.get("col", Color(0.36, 0.42, 0.46)), g))
					f.take(a, a + 1.02)
					break
		if o.get("canopy", -1) >= 0:
			f.high.append([i0 - 0.4, i1 + 0.4])
			b = _up(h, f)
			Facade3D.canopy(b, g, i0, i1, 2.42, o.canopy, o.get("roof", Color(0.5, 0.5, 0.5)), o.get("deep", 0.8))
		if o.get("lamp", 0) > 0:
			b = _up(h, f)
			Facade3D.goose(b, i0 - 0.35, 2.45, Color(0.3, 0.36, 0.34), o.lamp)


## Pipes, meters, cables. k: how many of them.
func _pipes(h: House, f: Front, o: Dictionary) -> void:
	var g := h.rng
	var dc: Color = o.get("drain", Facade3D.ZINC)
	for s in [0.45, f.n - 0.45]:
		if f.clear(s - 0.12, s + 0.12) and g.randf() < o.get("drains", 0.8):
			var top: float = o.get("top", 2.4)
			var b := _on(f, s)
			Facade3D.drain(b, g, s, 0.34 if g.randf() < 0.75 else g.randf_range(0.8, 1.6), 2.4, dc)
			Facade3D.drain_foot(b, s, dc)
			b = _up(h, f)
			if top > 2.5:
				Facade3D.drain(b, g, s, 2.4, top - 0.2, dc)
			Facade3D.funnel(b, s, top - 0.2, dc)
			f.take(s - 0.16, s + 0.16)
	for i in int(o.get("meters", 1)):
		var x := f.room(g, 0.6)
		if x > 0.0:
			Facade3D.meter(_on(f, x), g, x, g.randf_range(0.95, 1.3))
			_poster(f, 40, x + 0.0, 1.0, 0.2, 0.0, 0.2, 0.0, 0.0, 0.2)
			h.hooks.append(f.xf * Vector3(x, 2.5, 0.3))
	for i in int(o.get("cables", 1)):
		var y := g.randf_range(2.02, 2.3)
		for r in f.n / 4 + 1:
			var a := maxf(0.25, r * 4.0)
			var e := minf(f.n - 0.25, r * 4.0 + 4.0)
			if e - a < 0.6:
				continue
			var ok := true
			for c in range(int(a), mini(f.n, int(e))):
				if f.what[c] > 1:
					ok = false
			if ok:
				# every metre goes down with its own cell
				for c in range(int(a), ceili(e)):
					Facade3D.cables(_on(f, c), g, maxf(a, c), minf(e, c + 1.0), y, 1 + g.randi() % 3)


## Gas comes to a house in yellow pipes: along the wall over the windows, a bow around every door.
func _gas(f: Front, y := 2.2) -> void:
	for i in f.n:
		var a := maxf(0.25, i)
		var e := minf(f.n - 0.25, i + 1.0)
		if f.what[i] < 2:
			Facade3D.gas(_on(f, i), [Vector2(a, y), Vector2(e, y)])


## Windows of the ground floor: frame, sill, what was done to them since.
func _windows(h: House, f: Front, o: Dictionary) -> void:
	var g := h.rng
	for r: Array in f.runs(1):
		var i0: float = r[0]
		var i1: float = r[1]
		var b := _on(f, i0)
		match o.get("casing", "sill"):
			"wood":
				Facade3D.casing(b, g, i0, i1, o.get("col", Facade3D.WHITE), o.get("trim", Color(0.3, 0.44, 0.52)))
				if g.randf() < o.get("shutters", 0.6):
					var s := 0
					if f.clear(i0 - 0.7, i0 - 0.18):
						s |= 1
					if f.clear(i1 + 0.18, i1 + 0.7):
						s |= 2
					Facade3D.shutters(b, g, i0, i1, o.get("trim", Color(0.3, 0.44, 0.52)), s)
					if s & 1:
						f.take(i0 - 0.7, i0)
					if s & 2:
						f.take(i1, i1 + 0.7)
			"trim":
				b.m(RENDER)
				Facade3D.bars(b, i0, i1, 0.5, 1.9, 0.12, 0.05, o.get("col", Facade3D.WHITE), 0.0, false)
				b.box((i0 + i1) * 0.5, 2.02, 0.07, i1 - i0 + 0.44, 0.09, 0.15, o.get("col", Facade3D.WHITE))
				Facade3D.sill(b, i0, i1, Facade3D.ZINC)
			"lintel":
				Facade3D.sill(b, i0, i1, Color(0.5, 0.5, 0.48), false)
			"shop":
				Facade3D.sill(b, i0, i1, Facade3D.ZINC)
				b.m(MB.PAINT)
				Facade3D.bars(b, i0, i1, 0.5, 1.9, 0.07, 0.05, o.get("col", Color(0.3, 0.34, 0.36)), 0.0, false)
			_:
				Facade3D.sill(b, i0, i1, o.get("col", Facade3D.ZINC))
		if g.randf() < o.get("goods", 0.0):
			Facade3D.goods(b, g, i0, i1)
			if g.randf() < o.get("neon", 0.0):                    # behind the glass: one of them still has its battery
				Facade3D.neon(b, Facade3D.pick(g, ["请进", "酒", "面包", "修表", "饭"]), (i0 + i1) * 0.5, 1.36, 0.36, Facade3D.pick(g, [Color(1.0, 0.2, 0.16), Color(1.0, 0.42, 0.14), Color(0.25, 0.8, 0.95), Color(0.95, 0.3, 0.6)]), [1, 1, 3, 2][g.randi() % 4], -0.05)
		var q := g.randf()
		if q < o.get("roller", 0.0):
			Facade3D.roller(b, g, i0, i1, g.randf_range(0.0, 0.55), Facade3D.vary(o.get("roll_col", Color(0.4, 0.46, 0.44)), g))
		elif q < o.get("roller", 0.0) + o.get("grille", 0.0):
			Facade3D.grille(b, g, i0, i1, o.get("bar_col", Facade3D.IRON), g.randf() < 0.4)
		elif q < o.get("roller", 0.0) + o.get("grille", 0.0) + o.get("planks", 0.15):
			Facade3D.planks(b, g, i0, i1)


## Places a window might have been: bricked up, boarded, or with a blind frame. Breaks long dull walls.
func _blinds(h: House, f: Front, k := 0.4) -> void:
	var g := h.rng
	for r: Array in f.runs(0):
		var i0: float = maxf(0.6, r[0] + 0.6)
		var i1: float = minf(f.n - 0.6, r[1] - 0.6)
		while i1 - i0 > 3.4:
			if g.randf() < k:
				var a := i0 + 0.5
				if f.clear(a - 0.1, a + 1.4):
					var b := _on(f, a + 0.6)
					var y0 := 0.55
					if g.randf() < 0.5:
						Facade3D.walled(b, g, a, a + 1.25, y0, 1.85, Color(0.5, 0.49, 0.46))
					else:
						Facade3D.blind(b, g, a, a + 1.25, y0, 1.85, Facade3D.vary(Color(0.5, 0.49, 0.46), g))
						if g.randf() < 0.6:
							Facade3D.planks(b, g, a, a + 1.25, y0, 1.85, g.randf() < 0.5)
					f.take(a - 0.1, a + 1.4)
			i0 += 2.6


func _fill(h: House, f: Front, set_: Array, k: float) -> void:
	for r: Array in f.runs(0):
		var a := maxf(0.3, r[0] + 0.12)
		var e := minf(f.n - 0.3, r[1] - 0.12)
		# what is free between the things that hang there already
		var cuts: Array = [a]
		var tk := f.taken.filter(func(q): return q[1] > a and q[0] < e)
		tk.sort_custom(func(p, q): return p[0] < q[0])
		for q: Array in tk:
			cuts.append(q[0])
			cuts.append(q[1])
		cuts.append(e)
		for i in range(0, cuts.size() - 1, 2):
			if cuts[i + 1] - cuts[i] > 0.75 and h.rng.randf() < k:
				var w: float = minf(cuts[i + 1] - cuts[i], h.rng.randf_range(1.2, 4.5))
				var o: float = h.rng.randf_range(0.0, cuts[i + 1] - cuts[i] - w)
				_paste(h, f, cuts[i] + o, cuts[i] + o + w, set_)


func _lamp(h: House, f: Front, p: Vector3, col: Color, e: float, rg: float, kind: int) -> void:
	var l := OmniLight3D.new()
	l.position = f.xf * p
	l.light_color = col
	l.light_energy = 0.0
	l.omni_range = rg
	l.omni_attenuation = 1.3
	l.shadow_enabled = false
	lamps.append([l, e, kind, h.rng.randf() * 10.0])


## Upper storeys on part of the house: r (m), n of them. Returns the roof on top of them.
func _raise(h: House, r: Rect2, y0: float, n: int, o: Dictionary) -> Roof3D.Deck:
	_seal()
	var g := h.rng
	var b := h.up
	var sh: float = o.get("height", 2.6)
	var lay: int = o.get("lay", h.skin[0])
	var col: Color = o.get("col", h.skin[1])
	var frame: Color = o.get("frame", Color(0.56, 0.55, 0.5))
	var y1 := y0 + sh * n
	for side in 2:
		var L := r.size.x if side == 0 else r.size.y
		b.xf = Transform3D(Basis.IDENTITY, Vector3(r.position.x, 0, r.end.y)) if side == 0 else Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(r.end.x, 0, r.end.y))
		var blank: bool = side == 1 and o.get("blank", false)
		for s in n:
			var y := y0 + s * sh
			var wins: Array = []
			if not blank:
				var ww: float = o.get("win", 1.3)
				var step: float = o.get("every", 2.4)
				var k := int((L - 0.8) / step)
				for i in k:
					var m := L * 0.5 + (i - (k - 1) * 0.5) * step
					wins.append([m - ww * 0.5, m + ww * 0.5])
			var w0 := y + float(o.get("sill_y", 0.85))
			var w1 := y + float(o.get("head_y", 2.1))
			Facade3D.storey(b, g, 0.0, L, y, y + sh, w0, w1, wins, lay, col, frame, o)
			for i in wins.size():
				var m: float = (wins[i][0] + wins[i][1]) * 0.5
				if g.randf() < o.get("balconies", 0.0):
					Facade3D.balcony(b, g, wins[i][0] - 0.35, wins[i][1] + 0.35, y + 0.05)
				elif g.randf() < o.get("coolers", 0.0) and w0 - y > 0.7:
					if o.has("cool_y"):                               # between two windows, high enough over a sign below
						var cx: float = m + float(o.get("every", 2.4)) * 0.5
						if cx < L - 0.5:
							Facade3D.cooler(b, g, cx, y + float(o.cool_y), 0.02)
					else:
						Facade3D.cooler(b, g, m + g.randf_range(-0.2, 0.2), w0 - 0.72, 0.02)
			if o.get("band", false):
				b.m(MB.CONCRETE)
				b.box(L * 0.5, y - 0.06, 0.02, L + 0.06, 0.12, 0.06, Color(0.46, 0.46, 0.45), 0.0)
			_wear(h, b.xf, L, y, y + sh, w0, w1, wins, lay in [RENDER, MB.PLASTER], o.get("old", 1.0))
	# the sides nobody sees: only their shade
	b.home()
	b.m(lay)
	var mid := Vector3(r.get_center().x, y0, r.get_center().y)
	b.quad(Vector3(r.position.x, y0, r.position.y), Vector3(r.end.x, y0, r.position.y), Vector3(r.end.x, y1, r.position.y), Vector3(r.position.x, y1, r.position.y), col, mid)
	b.quad(Vector3(r.position.x, y0, r.position.y), Vector3(r.position.x, y0, r.end.y), Vector3(r.position.x, y1, r.end.y), Vector3(r.position.x, y1, r.position.y), col, mid)
	if o.get("deck", true):
		return _flat(h, r, y1, o)
	return Roof3D.Deck.new(r.grow(-0.4), y1, h.b.position)


## Marks of the years on an upper storey: L wide, from y0 to y1; they keep clear of the windows (w0 .. w1 high), which lie
## deeper than the wall.
func _wear(h: House, fx: Transform3D, L: float, y0: float, y1: float, w0: float, w1: float, wins: Array, plaster: bool, k := 1.0) -> void:
	var g := h.rng
	var dirt := Color(0.1, 0.1, 0.09, 0.75)
	for w: Array in wins:
		if g.randf() < 0.75 * k:
			h.ink.mark(fx, Facade3D.pick(g, Paper3D.STREAKS), w[0] - 0.1, y0 + 0.02, w[1] - w[0] + 0.2, w0 - y0 - 0.05, 0.005, Color(dirt, g.randf_range(0.45, 0.85)), -1, -1, g.randf() < 0.5)
		if g.randf() < 0.2 * k:
			h.ink.mark(fx, Facade3D.pick(g, Paper3D.RUSTY), w[0], y0 + 0.02, w[1] - w[0], w0 - y0 - 0.05, 0.0055, Color(0.34, 0.15, 0.06, 0.8), -1, -1, g.randf() < 0.5)
	# the free stretches: the pillars between the windows, or all of it
	var gaps: Array = []
	var x := 0.0
	for w: Array in wins:
		gaps.append([x, w[0]])
		x = w[1]
	gaps.append([x, L])
	for q: Array in gaps:
		var wd: float = q[1] - q[0]
		if wd < 0.5:
			continue
		for i in maxi(1, int(wd / 3.0)):
			if plaster and g.randf() < 0.34 * k:
				var s := minf(wd - 0.06, g.randf_range(1.0, 2.6))
				var hh := s * g.randf_range(0.65, 1.0) if wd > 1.5 else g.randf_range(0.9, 1.7)
				var at_x := g.randf_range(q[0] + 0.03, q[1] - s - 0.03)
				var bare := Color(0.5, 0.47, 0.45, 1.0)
				if g.randf() < 0.45:
					h.ink.mark(fx, Paper3D.OFF_TOP, at_x, y1 - hh * 0.8, s, hh * 0.8, 0.0035, bare, -1, MB.BRICK, g.randf() < 0.5)
				else:
					h.ink.mark(fx, Facade3D.pick(g, Paper3D.OFF), at_x, g.randf_range(y0, maxf(y0 + 0.1, y1 - hh)), s, minf(hh, y1 - y0 - 0.1), 0.0035, bare, -1, MB.BRICK, g.randf() < 0.5)
			if g.randf() < 0.5 * k:
				var s := minf(wd - 0.1, g.randf_range(0.8, 1.7))
				h.ink.mark(fx, Facade3D.pick(g, Paper3D.STREAKS if g.randf() < 0.7 else Paper3D.CRACKS), g.randf_range(q[0] + 0.04, q[1] - s - 0.04), y1 - g.randf_range(1.2, y1 - y0), s, 1.2, 0.0045, dirt, -1, -1, g.randf() < 0.5)


## A picture as high as the house, painted on a wall without windows long ago. fx: frame of the wall, L x H its size.
func _mural(h: House, fx: Transform3D, L: float, y: float, hh: float, what: int) -> void:
	var g := h.rng
	var ink := h.ink
	var ground: Color = [Color(0.17, 0.34, 0.27, 0.92), Color(0.5, 0.16, 0.12, 0.92), Color(0.16, 0.28, 0.42, 0.92)][what]
	var light: Color = [Color(0.78, 0.7, 0.46, 0.95), Color(0.8, 0.72, 0.5, 0.95), Color(0.8, 0.77, 0.66, 0.95)][what]
	var words: Array = [[0, 2], [1, 4], [3, 2]][what]
	ink.mark(fx, Paper3D.PAINTED, 0.35, y + 0.12, L - 0.7, hh - 0.24, 0.006, ground, -1)
	if L > hh * 1.7:                                         # the picture on the left, the words beside it
		var s := hh - 0.6
		ink.mark(fx, Paper3D.BOTTLE if what != 1 else Paper3D.TOWER, 0.6, y + 0.3, s, s, 0.008, light, -1)
		var w := minf(L - s - 1.3, hh * 1.7)
		ink.mark(fx, Paper3D.ADS[words[0]], s + 0.7, y + hh * 0.5, w, w * 0.25, 0.008, light, -1)
		ink.mark(fx, Paper3D.ADS[words[1]], s + 0.7, y + hh * 0.16, w * 0.8, w * 0.2, 0.0085, Color(light, 0.8), -1)
	else:                                                    # above each other
		var w := minf(L - 1.2, hh * 1.5)
		var s := minf(hh - w * 0.25 - 0.8, L - 1.2)
		ink.mark(fx, Paper3D.BOTTLE if what != 1 else Paper3D.TOWER, (L - s) * 0.5, y + w * 0.25 + 0.45, s, s, 0.008, light, -1)
		ink.mark(fx, Paper3D.ADS[words[0]], (L - w) * 0.5, y + 0.3, w, w * 0.25, 0.0085, light, -1)
	for i in int(L / 2.2):
		ink.mark(fx, Facade3D.pick(g, Paper3D.STREAKS), g.randf_range(0.0, L - 1.6), y + hh - 2.2, 1.6, 2.2, 0.0095, Color(0.1, 0.1, 0.09, 0.6), -1, -1, g.randf() < 0.5)
	for i in 3:
		var s := g.randf_range(0.9, 1.9)
		ink.mark(fx, Facade3D.pick(g, Paper3D.OFF), g.randf_range(0.1, L - s - 0.1), g.randf_range(y, y + hh - s * 0.8), s, s * 0.8, 0.0105, Color(0.5, 0.47, 0.45, 1.0), -1, MB.BRICK, g.randf() < 0.5)


## Flat roof with a low wall around it. o: front (height of the wall on the south and the east), back, cap, cover
func _flat(h: House, r: Rect2, y: float, o: Dictionary) -> Roof3D.Deck:
	_seal()
	h.up.home()
	var g := h.rng
	var b := h.up
	var lay: int = o.get("lay", h.skin[0])
	var col: Color = o.get("col", h.skin[1])
	var cap: Color = o.get("cap", Facade3D.pick(g, [Color(0.46, 0.47, 0.47), Color(0.42, 0.25, 0.2), Color(0.34, 0.4, 0.36)]))
	var fh: float = o.get("front", 0.42)
	var eh: float = o.get("side", fh)
	var bh: float = o.get("back", 0.28)
	var hurt: float = o.get("hurt", 0.07)
	Roof3D.deck(b, h.ink, g, r, y, o.get("cover", "tar"))
	var p := r.position
	var e := r.end
	var metal: bool = o.get("metal", g.randf() < 0.7)
	Roof3D.parapet(b, g, Vector2(p.x, e.y), Vector2(e.x, e.y), Vector2(0, 1), y, fh, lay, col, cap, hurt, metal)
	Roof3D.parapet(b, g, Vector2(e.x, e.y), Vector2(e.x, p.y), Vector2(1, 0), y, eh, lay, col, cap, hurt, metal)
	Roof3D.parapet(b, g, Vector2(p.x, p.y), Vector2(e.x, p.y), Vector2(0, -1), y, bh, lay, col, cap, hurt, metal)
	Roof3D.parapet(b, g, Vector2(p.x, p.y), Vector2(p.x, e.y), Vector2(-1, 0), y, bh, lay, col, cap, hurt, metal)
	if snow > 0.0:                                              # the wind heaps it up behind the walls
		for i in int(r.size.x / 3.5):
			Roof3D.drift(b, g, g.randf_range(p.x + 2.0, maxf(p.x + 2.1, e.x - 2.2)), y + 0.02, e.y - 0.66, g.randf_range(1.8, 3.0), 0.8, g.randf_range(0.12, 0.24))
		for i in int(r.size.y / 4.5):
			Roof3D.drift(b, g, e.x - 0.66, y + 0.02, g.randf_range(p.y + 2.0, maxf(p.y + 2.1, e.y - 2.2)), 0.8, g.randf_range(1.6, 2.8), g.randf_range(0.12, 0.22))
	var d := Roof3D.Deck.new(r.grow(-0.45), y + 0.03, h.b.position)
	return d


## Things people left on a flat roof. list_: how many of each.
func _litter(h: House, d: Roof3D.Deck, n: Dictionary) -> void:
	_seal()
	h.up.home()
	var g := h.rng
	var b := h.up
	for key: String in n:
		for i in int(n[key]):
			match key:
				"chimney":
					var hh := g.randf_range(0.7, 1.2)
					var p := d.spot(g, 0.8, 0.8, hh + 0.5)
					if p != Vector3.INF:
						Roof3D.chimney(b, g, p.x, p.y, p.z, hh, 0.6, g.randf_range(0.55, 1.1), g.randf() < 0.35)
				"vent":
					var p := d.spot(g, 0.5, 0.5, 0.7)
					if p != Vector3.INF:
						Roof3D.vent(b, g, p.x, p.y, p.z, g.randf_range(0.35, 0.75), g.randf_range(0.07, 0.13))
				"blower":
					var p := d.spot(g, 1.0, 1.0, 0.7)
					if p != Vector3.INF:
						Roof3D.blower(b, g, p.x, p.y, p.z, g.randf_range(0.8, 1.15))
				"airbox":
					var p := d.spot(g, 2.0, 1.3, 1.1)
					if p != Vector3.INF:
						Roof3D.airbox(b, g, p.x, p.y, p.z, g.randf_range(1.5, 1.9), 1.1, g.randf_range(0.7, 0.95))
				"hatch":
					var p := d.spot(g, 1.9, 1.1, 1.0)
					if p != Vector3.INF:
						Roof3D.hatch(b, g, p.x + 0.4, p.y, p.z, g.randf() < 0.6)
				"skylight":
					var w := g.randf_range(2.2, 4.0)
					var p := d.spot(g, w + 0.2, 1.5, 0.8)
					if p != Vector3.INF:
						Roof3D.skylight(b, g, p.x, p.y, p.z, w, 1.3, g.randf() < 0.35)
				"tank":
					var p := d.spot(g, 1.6, 1.6, 1.5)
					if p != Vector3.INF:
						Roof3D.tank(b, g, p.x, p.y, p.z, g.randf_range(0.55, 0.75))
				"dish":
					var p := d.spot(g, 1.1, 1.1, 1.0)
					if p != Vector3.INF:
						Roof3D.dish(b, g, p.x, p.y, p.z, g.randf_range(0.38, 0.6))
				"aerial":
					var p := d.spot(g, 0.4, 0.4, 0.0)
					if p != Vector3.INF:
						Roof3D.aerial(b, g, p.x, p.y, p.z, g.randf_range(1.3, 2.4), g.randi() % 2)
				"tarp":
					var p := d.spot(g, 2.8, 2.2, 0.1)
					if p != Vector3.INF:
						var a := g.randf_range(-0.25, 0.25)
						Roof3D.tarp(b, g, p + Vector3(-1.2, 0.02, 0.9), Vector3(cos(a), 0, sin(a)), Vector3(sin(a), 0, -cos(a)), Vector3.UP, g.randf_range(2.0, 2.7), g.randf_range(1.6, 2.1), Facade3D.vary(Facade3D.pick(g, [Color(0.24, 0.36, 0.5), Color(0.32, 0.4, 0.28), Color(0.56, 0.5, 0.36), Color(0.5, 0.26, 0.2)]), g))
				"coop":
					var p := d.spot(g, 2.0, 1.4, 1.4)
					if p != Vector3.INF:
						Roof3D.coop(b, g, p.x, p.y, p.z)
				"washing":
					var p := d.spot(g, 4.0, 0.8, 1.7)
					if p != Vector3.INF:
						Roof3D.washing(b, g, p - Vector3(1.8, 0, 0), p + Vector3(1.8, 0, g.randf_range(-0.3, 0.3)))
				"junk":
					var p := d.spot(g, 1.6, 0.9, 0.4)
					if p != Vector3.INF:
						Roof3D.junk(b, g, p.x, p.y, p.z, g.randi() % 7)
				"duct":
					var p := d.spot(g, 3.6, 2.2, 0.5)
					if p != Vector3.INF:
						Roof3D.ducts(b, g, [Vector2(p.x - 1.5, p.z - 0.8), Vector2(p.x + 1.4, p.z - 0.8), Vector2(p.x + 1.4, p.z + 0.8)], p.y, g.randf_range(0.34, 0.46))
				"drift":
					var p := d.spot(g, 2.6, 1.6, 0.0, 0.0)
					if p != Vector3.INF and snow > 0.0:
						Roof3D.drift(b, g, p.x, p.y, p.z, g.randf_range(1.8, 3.2), g.randf_range(1.2, 2.0), g.randf_range(0.08, 0.18))


## Frame for a roof with a ridge: along x, or along z (then x and z change places, which the mesh builder allows).
func _ridge(h: House, r: Rect2, along_x: bool) -> Vector2:
	_seal()
	if along_x:
		h.up.xf = Transform3D(Basis.IDENTITY, Vector3(r.position.x, 0, r.position.y))
		return r.size
	h.up.xf = Transform3D(Basis(Vector3(0, 0, 1), Vector3(0, 1, 0), Vector3(1, 0, 0)), Vector3(r.position.x, 0, r.position.y))
	return Vector2(r.size.y, r.size.x)


## The sign a house has in the rules: where it goes on the front.
func _place(h: House, s: Dictionary) -> Array:
	var rot := int(s.rot)
	if rot == 1:
		return [h.east, h.rect.end.y - float(s.pos.y) / 16.0]
	if rot == 0:
		return [h.south, float(s.pos.x) / 16.0 - h.rect.position.x]
	return [h.south, h.south.n * 0.5]


# ================================================================== the town
func _town(h: House) -> void:
	match h.name_:
		"镇公所", "火车站": _hall(h)
		"学校", "文化宫": _school(h)
		"诊所", "林区卫生所", "酒店", "行政楼": _clinic(h)
		"商店街": _shops(h)
		"警察局": _police(h)
		"公寓楼": _flats(h)
		"汽修厂", "汽水厂", "消防队", "仓库", "物资库": _garage(h)
		"民房", "猎人小屋": _cottage(h)
		"变电站", "配电房": _substation(h)
		"研究楼", "样本冷库": _lab(h)
		"营房": _barracks(h)
		_: _plain(h)


func _plain(h: House) -> void:
	for f: Front in [h.south, h.east]:
		_windows(h, f, {"casing": "lintel", "planks": 0.2})
		_doors(h, f, {"canopy": 1, "leaf": 0})
		_pipes(h, f, {})
		_fill(h, f, ORDERS, 0.5)
		_slips(h, f)
		_age(h, f)
	var d := _flat(h, h.b, 2.4, {})
	_litter(h, d, {"chimney": 1, "vent": 2, "aerial": 1, "junk": 2})


## Town hall: ochre plaster, white pilasters, an upper storey with a pediment and a clock that has stopped.
func _hall(h: House) -> void:
	var g := h.rng
	var wht := Color(0.64, 0.62, 0.56)
	for f: Front in [h.south, h.east]:
		_windows(h, f, {"casing": "trim", "col": wht, "planks": 0.22})
		_doors(h, f, {"canopy": -1 if f == h.south else 0, "leaf": 3, "col": Color(0.4, 0.24, 0.16), "trim": wht, "lamp": 1})
		for i in range(1, f.n):                                # pilasters between the windows
			if f.clear(i - 0.2, i + 0.2) and (f.what[i - 1] == 0 and f.what[i] == 0) and (i % 4 == 0 or i == 1 or i == f.n - 1):
				var b := _on(f, i)
				b.m(RENDER)
				b.box(i, 0.46, 0.05, 0.36, 1.94, 0.1, wht, 0.01)
				b.box(i, 0.0, 0.07, 0.46, 0.46, 0.14, Color(0.46, 0.45, 0.43), 0.01)
				f.take(i - 0.24, i + 0.24)
		_pipes(h, f, {"drains": 0.9, "meters": 0, "cables": 0})
		_fill(h, f, SLOGANS + ORDERS, 0.5)
		_slips(h, f)
		_age(h, f, 1.0)
		var u := _up(h, f)
		u.m(RENDER)                                         # cornice with teeth
		u.box(f.n * 0.5, 2.4, 0.08, f.n - 0.1, 0.1, 0.2, wht, 0.01)
		u.box(f.n * 0.5, 2.5, 0.12, f.n, 0.08, 0.3, wht, 0.01)
		for i in int(f.n / 0.5):
			if g.randf() < 0.93:
				u.box(0.4 + i * 0.5, 2.3, 0.09, 0.2, 0.12, 0.16, wht, 0.0)
	var r := h.b
	var o := {"front": 0.5, "back": 0.3, "cap": Color(0.46, 0.46, 0.45), "lay": RENDER, "col": wht, "metal": false, "hurt": 0.12}
	var low := _flat(h, r, 2.4, o)
	var up := Rect2(r.position + Vector2(2.6, 2.4), r.size - Vector2(5.2, 2.4))
	low.taken.append(up.grow(0.2))
	_raise(h, up, 2.4, 1, {"height": 2.9, "win": 1.1, "every": 2.05, "sill_y": 0.9, "head_y": 2.35, "trim": wht, "frame": Color(0.5, 0.36, 0.26), "lit": 0.2, "board": 0.06, "deck": false})
	_litter(h, low, {"drift": 3, "vent": 1, "junk": 2})
	# tin roof with hips at both ends
	var y := 5.3
	var sz := _ridge(h, up, true)
	Roof3D.gabled(h.up, g, sz.x, sz.y, y, {"kind": "tin", "rise": 1.7, "over": 0.35, "hip": 3.0, "hip2": 3.0, "trim": wht, "sag": 0.04, "mend": 2})
	var b := h.up
	Roof3D.chimney(b, g, 5.0, y + 0.9, sz.y * 0.36, 1.3, 0.6, 0.9, true)
	Roof3D.chimney(b, g, sz.x - 4.6, y + 0.9, sz.y * 0.38, 1.2, 0.6, 0.6, true)
	# the middle of the front: a slab over the door, the name, the pediment with its clock
	b = _up(h, h.south)
	var m := h.south.n * 0.5
	for q: Array in h.south.runs(2):
		m = (q[0] + q[1]) * 0.5
	Facade3D.canopy(b, g, m - 2.2, m + 2.2, 2.62, 0, wht, 0.95)
	for s in 2:
		Roof3D.rail(b, g, Vector3(m + (s * 2 - 1) * 2.4, 2.78, 0.1), Vector3(m + (s * 2 - 1) * 2.4, 2.78, 0.95), 0.75, Color(0.2, 0.2, 0.2))
	Roof3D.rail(b, g, Vector3(m - 2.4, 2.78, 0.95), Vector3(m + 2.4, 2.78, 0.95), 0.75, Color(0.2, 0.2, 0.2))
	b.m(RENDER)
	b.box(m, y - 0.1, 0.14, 8.4, 0.12, 0.42, wht, 0.01)
	b.box(m, y + 0.02, -0.02, 8.0, 1.02, 0.3, h.skin[1], 0.01)
	b.box(m, y + 1.04, 0.1, 8.5, 0.13, 0.5, wht, 0.01)
	var top := y + 1.17
	b.m(RENDER)
	b.hexa([Vector3(m - 4.1, top, -0.17), Vector3(m + 4.1, top, -0.17), Vector3(m + 4.1, top, 0.1), Vector3(m - 4.1, top, 0.1),
		Vector3(m - 0.1, top + 1.75, -0.17), Vector3(m + 0.1, top + 1.75, -0.17), Vector3(m + 0.1, top + 1.75, 0.1), Vector3(m - 0.1, top + 1.75, 0.1)], h.skin[1], 0.0)
	for s: float in [-1.0, 1.0]:
		b.rod(Vector3(m + s * 4.3, top + 0.02, 0.1), Vector3(m, top + 1.84, 0.1), 0.2, wht, 0.14)
	b.m(MB.PAINT)
	var cb := Basis(Vector3.RIGHT, PI * 0.5)
	b.lathe(Vector3(m, top + 0.72, 0.1), [Vector2(0.001, 0.06), Vector2(0.5, 0.06), Vector2(0.5, 0.1), Vector2(0.6, 0.1), Vector2(0.62, 0.0)], Color(0.66, 0.64, 0.56), 26, cb)
	for i in 12:
		var a := i * TAU / 12.0
		b.box(m + sin(a) * 0.42, top + 0.72 + cos(a) * 0.42 - 0.03, 0.165, 0.05, 0.06, 0.02, Facade3D.DARK, 0.0)
	b.rod(Vector3(m, top + 0.72, 0.18), Vector3(m + 0.3, top + 0.64, 0.18), 0.05, Facade3D.DARK, 0.02)
	b.rod(Vector3(m, top + 0.72, 0.19), Vector3(m + 0.08, top + 1.1, 0.19), 0.04, Facade3D.DARK, 0.02)
	var txt: String = str(h.signs[0].text) if not h.signs.is_empty() else "镇公所"
	Facade3D.letters(b, g, txt, m, y + 0.16, 0.72, Color(0.46, 0.11, 0.09), 0.16, -1, 1, 0, false)
	# flag pole with what the wind has left of the flag
	b.m(MB.PAINT)
	b.rod(Vector3(m, top + 1.8, -0.05), Vector3(m + 0.06, top + 4.6, -0.05), 0.07, Color(0.56, 0.55, 0.52))
	b.m(MB.FABRIC)
	for i in 4:
		var x := m + 0.06 + i * 0.36
		b.quad(Vector3(x, top + 3.5 + 0.07 * sin(i * 1.7), -0.05 + 0.1 * sin(i * 1.3)), Vector3(x + 0.36, top + 3.5 + 0.07 * sin(i * 1.7 + 1.7) + (0.2 if i == 3 else 0.0), -0.05 + 0.1 * sin(i * 1.3 + 1.3)),
			Vector3(x + 0.36, top + 4.5 - 0.04 * i - (0.25 if i == 3 else 0.0), -0.05 + 0.1 * sin(i * 1.3 + 1.3)), Vector3(x, top + 4.5 - 0.04 * i, -0.05 + 0.1 * sin(i * 1.3)), Color(0.46, 0.12, 0.1).darkened(0.08 * (i % 2)))
	_lamp(h, h.south, Vector3(m - 1.4, 2.2, 1.0), Color(1.0, 0.82, 0.55), 1.1, 6.0, 1)


## School: long rows of windows with blue panels, its name in letters on the roof.
func _school(h: House) -> void:
	var g := h.rng
	var blu := Color(0.28, 0.44, 0.5)
	for f: Front in [h.south, h.east]:
		_windows(h, f, {"casing": "sill", "col": blu, "planks": 0.25})
		_doors(h, f, {"canopy": 0, "leaf": 3, "col": Color(0.3, 0.42, 0.5), "roof": blu, "deep": 1.0, "lamp": 1})
		_blinds(h, f, 0.3)
		_pipes(h, f, {"drains": 0.7, "meters": 1, "cables": 1, "top": 2.8})
		_fill(h, f, SLOGANS + FUN + [23, 28, 33], 0.7)
		_slips(h, f)
		_age(h, f)
	var r := h.b
	var low := _flat(h, r, 2.4, {"front": 0.4, "back": 0.26, "cap": Color(0.36, 0.44, 0.48)})
	var up := Rect2(r.position + Vector2(2.3, 2.3), r.size - Vector2(2.3, 5.6))
	low.taken.append(up.grow(0.2))
	var d := _raise(h, up, 2.4, 1, {"height": 2.9, "win": 1.9, "every": 2.5, "sill_y": 0.95, "head_y": 2.35, "lay2": MB.PAINT, "col2": blu, "frame": Color(0.6, 0.6, 0.57), "lit": 0.12, "board": 0.12, "band": true, "front": 0.5})
	_litter(h, low, {"skylight": 2, "vent": 3, "drift": 2, "junk": 2, "tarp": 1})
	_litter(h, d, {"chimney": 1, "airbox": 1, "hatch": 1, "vent": 3, "dish": 1, "aerial": 2, "tarp": 1, "junk": 2, "drift": 3})
	var txt: String = str(h.signs[0].text) if not h.signs.is_empty() else "学校"
	h.up.xf = Transform3D(Basis.IDENTITY, Vector3(up.position.x, 0, up.end.y))
	Facade3D.banner(h.up, g, Facade3D.pick(g, ["研究为了明天", "劳动光荣", "安全生产"]), 0.6, minf(6.6, up.size.x * 0.5), 2.62, 0.6)
	h.up.home()
	Roof3D.roof_sign(h.up, g, txt, up.get_center().x, 5.3 + 0.1, up.end.y - 0.35, 1.0, Color(0.6, 0.16, 0.12), 3 if txt.length() > 3 else -1, 1)
	var b := h.up
	Facade3D.horn(b, Vector3(up.end.x - 0.6, 6.4, up.end.y - 0.4), 0.5)
	Facade3D.horn(b, Vector3(up.end.x - 0.6, 6.4, up.end.y - 0.4), 1.6)
	b.m(MB.PAINT)
	b.rod(Vector3(up.end.x - 0.6, 5.3, up.end.y - 0.4), Vector3(up.end.x - 0.6, 6.7, up.end.y - 0.4), 0.07, Facade3D.IRON)
	for f: Front in [h.south]:
		var x := f.room(g, 1.4)
		if x > 0.0:
			_scrawl(h, f, x, 0.7, 1.1, Paper3D.CHAI, Color(0.5, 0.07, 0.05, 0.95))


func _clinic(h: House) -> void:
	var g := h.rng
	var wht := Color(0.62, 0.63, 0.6)
	for f: Front in [h.south, h.east]:
		_windows(h, f, {"casing": "trim", "col": wht, "planks": 0.12, "grille": 0.3, "bar_col": Color(0.56, 0.57, 0.54)})
		_doors(h, f, {"canopy": 0, "leaf": 3, "col": Color(0.58, 0.6, 0.57), "roof": Color(0.2, 0.42, 0.34), "deep": 1.1, "lamp": 1})
		_blinds(h, f, 0.3)
		_pipes(h, f, {"drains": 0.8, "meters": 1, "cables": 1})
		_fill(h, f, [16, 28, 19, 3, 36, 4, 11, 16, 28], 0.7)
		_slips(h, f)
		_age(h, f)
	var r := h.b
	var low := _flat(h, r, 2.4, {"front": 0.5, "back": 0.28, "cap": Color(0.5, 0.5, 0.48)})
	var up := Rect2(r.position + Vector2(r.size.x * 0.46, 2.4), Vector2(r.size.x * 0.54, r.size.y - 4.8))
	low.taken.append(up.grow(0.2))
	var d := _raise(h, up, 2.4, 1, {"height": 2.7, "win": 1.3, "every": 2.2, "trim": wht, "frame": wht, "lit": 0.25, "board": 0.08, "front": 0.4})
	_litter(h, low, {"skylight": 3, "airbox": 1, "vent": 4, "duct": 1, "tank": 1, "drift": 4, "tarp": 1, "junk": 2})
	_litter(h, d, {"hatch": 1, "vent": 3, "aerial": 2, "tank": 1, "drift": 2, "dish": 1})
	for s in h.signs:
		var q := _place(h, s)
		var f: Front = q[0]
		var b := _up(h, f)
		var m: float = q[1]
		Facade3D.lightbox(b, g, str(s.text), m - 1.15, m + 1.15, 2.95, 1.0, [Color(0.78, 0.82, 0.74), Color(), Color(0.12, 0.36, 0.26)], -1)
		_lamp(h, f, Vector3(m, 3.1, 1.0), Color(0.82, 1.0, 0.9), 1.5, 6.5, 1)
		b = h.up
		b.xf = f.xf
		# green cross on a bracket, seen from both sides
		b.m(MB.PAINT)
		var x := m + 2.2
		b.rod(Vector3(x, 3.5, 0.0), Vector3(x, 3.5, 0.5), 0.06, Facade3D.IRON)
		b.box(x, 3.2, 0.95, 0.16, 0.32, 1.0, Facade3D.mains(Color(0.2, 0.75, 0.42)))
		b.box(x, 2.86, 0.95, 0.16, 1.0, 0.32, Facade3D.mains(Color(0.2, 0.75, 0.42)))


## Shops: each half of the house with its own colours, sign, shutters; flats above.
func _shops(h: House) -> void:
	var g := h.rng
	var f := h.south
	var half := h.split - h.rect.position.x
	var cs: Array = Facade3D.SIGNS.duplicate()
	for s in 2:
		var x0: float = 0.25 if s == 0 else half + 0.15
		var x1: float = half - 0.15 if s == 0 else f.n - 0.25
		var roll: Color = Facade3D.pick(g, [Color(0.3, 0.44, 0.36), Color(0.34, 0.42, 0.5), Color(0.5, 0.5, 0.47), Color(0.48, 0.36, 0.24)])
		var part := Front.new()                                 # only this half
		part.xf = f.xf
		part.n = f.n
		part.at = f.at
		part.what = f.what.duplicate()
		for i in f.n:
			if i < x0 - 0.5 or i > x1:
				part.what[i] = 0
		part.taken = f.taken
		_windows(h, part, {"casing": "shop", "col": roll.darkened(0.35), "roller": 0.62, "roll_col": roll, "grille": 0.1, "planks": 0.14, "goods": 0.9, "neon": 0.45})
		_doors(h, part, {"leaf": 3 if s == 0 else 1, "col": roll, "trim": roll.darkened(0.25), "step": true})
		f.taken = part.taken
	_pipes(h, f, {"drains": 1.0, "meters": 2, "cables": 2, "top": 3.4})
	if f.clear(half - 0.15, half + 0.15):
		var b := _on(f, half)
		Facade3D.drain(b, g, half, 0.34, 2.4, Facade3D.ZINC)
		f.take(half - 0.2, half + 0.2)
	_fill(h, f, SHOPS, 1.15)
	_slips(h, f)
	_age(h, f)
	var e := h.east
	_windows(h, e, {"casing": "lintel", "planks": 0.2, "grille": 0.3})
	_doors(h, e, {"canopy": 1, "leaf": 1})
	_pipes(h, e, {"meters": 1, "cables": 1, "top": 3.4})
	var ad := e.room(g, 4.4)
	if ad > 0.0:
		_mark(e, Paper3D.PAINTED, ad - 2.3, 0.35, 4.6, 2.0, Facade3D.pick(g, [Color(0.5, 0.16, 0.12, 0.8), Color(0.16, 0.3, 0.42, 0.8), Color(0.6, 0.58, 0.5, 0.8)]), 0.005)
		_scrawl(h, e, ad, 0.75, 1.1, Paper3D.ADS[[0, 2][g.randi() % 2]], Color(0.8, 0.77, 0.66, 0.95))
	_blinds(h, e, 0.5)
	_fill(h, e, SHOPS + FUN, 1.0)
	_slips(h, e)
	_age(h, e)
	# ---- above
	var r := h.b
	var low := _flat(h, r, 2.4, {"front": 0.95, "side": 0.5, "back": 0.28, "lay": h.skin[0], "col": h.skin[1]})
	var part_w := r.size.x * g.randf_range(0.46, 0.62)
	var west := g.randf() < 0.5
	var up := Rect2(r.position + Vector2(2.2, 2.2), Vector2(part_w - 2.2, r.size.y - 2.2)) if west else Rect2(Vector2(r.end.x - part_w, r.position.y + 2.2), Vector2(part_w, r.size.y - 2.2))
	low.taken.append(up.grow(0.25))
	low.taken.append(Rect2(r.position.x, r.end.y - 1.2, r.size.x, 1.2))
	var ucol: Color = h.skin2[1] if not west else h.skin[1]
	var d := _raise(h, up, 2.4, 1, {"height": 2.95, "win": 1.25, "every": 2.3, "sill_y": 1.35, "head_y": 2.5, "lay": h.skin2[0] if not west else h.skin[0], "col": ucol, "frame": Facade3D.pick(g, [Color(0.6, 0.58, 0.52), Color(0.34, 0.42, 0.46), Color(0.46, 0.34, 0.24)]),
		"lit": 0.3, "board": 0.1, "front": 0.45, "coolers": 0.45, "cool_y": 1.72, "blank": true})
	_mural(h, Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(up.end.x, 0, up.end.y)), up.size.y, 2.4, 2.95, g.randi() % 3)
	_litter(h, low, {"skylight": 1, "chimney": 1, "airbox": 1, "vent": 3, "tank": 1, "tarp": 1, "washing": 1, "junk": 3, "drift": 3, "aerial": 1})
	d.taken.append(Rect2(up.position.x, up.end.y - 1.7, up.size.x, 1.7))
	_bill(h, up, 5.35 + 0.03, [0, 1, 2])
	_litter(h, d, {"hatch": 1, "chimney": 1, "tank": 1, "dish": 2, "aerial": 3, "vent": 2, "washing": 1, "coop": 1, "junk": 2, "drift": 2})
	var i := 0
	var b := h.up
	for s in h.signs:
		var q := _place(h, s)
		if q[0] != f:
			continue
		var m: float = q[1]
		var x0: float = 0.4 if m < half else half + 0.3
		var x1: float = half - 0.3 if m < half else f.n - 0.4
		b = _up(h, f)
		# a narrow sign at the right end, where it does not stand in front of the wide one
		Facade3D.blade(b, g, Facade3D.pick(g, ["汽水", "修表", "理发", "面包", "饭店", "收旧书", "卖酒", "修鞋"]), x1 - 0.12, 2.5, Facade3D.pick(g, [[Color(0.5, 0.12, 0.1), Color(0.2, 0.2, 0.2), Color(0.84, 0.72, 0.36)], [Color(0.14, 0.26, 0.46), Color(0.2, 0.2, 0.2), Color(0.82, 0.8, 0.74)], [Color(0.62, 0.6, 0.52), Color(0.3, 0.3, 0.3), Color(0.46, 0.1, 0.08)]]), 0.42, [0, 1, 3][g.randi() % 3])
		f.high.append([x0, x1])
		x1 -= 1.0
		m = clampf(m, (x0 + x1) * 0.5 - 0.6, (x0 + x1) * 0.5 + 0.6)
		var txt := str(s.text)
		var c: Array = cs.pop_at(g.randi() % cs.size())
		match (i + g.randi() % 2) % 3:
			0:
				Facade3D.board(b, g, txt, x0, x1, 2.46, 0.84, c, [g.randi() % txt.length()] if g.randf() < 0.35 else [], 3)
				_lamp(h, f, Vector3((x0 + x1) * 0.5, 2.9, 1.1), Color(1.0, 0.8, 0.52), 1.3, 6.0, 1)
			1:
				var w := minf(x1 - x0, txt.length() * 1.5)
				Facade3D.lightbox(b, g, txt, (x0 + x1 - w) * 0.5, (x0 + x1 + w) * 0.5, 2.46, 0.86, [Facade3D.pick(g, [Color(0.82, 0.76, 0.56), Color(0.78, 0.3, 0.2), Color(0.5, 0.7, 0.72)]), Color(), Color(0.3, 0.07, 0.06)], g.randi() % txt.length() if g.randf() < 0.5 else -1)
				_lamp(h, f, Vector3((x0 + x1) * 0.5, 2.9, 1.0), Color(1.0, 0.86, 0.62), 1.6, 6.5, 2)
			_:
				b.m(MB.PAINT)
				b.box((x0 + x1) * 0.5, 2.44, 0.05, x1 - x0, 0.88, 0.06, Facade3D.vary(c[0], g, 0.03))
				Facade3D.letters(b, g, txt, (x0 + x1) * 0.5, 2.52, 0.74, c[2], 0.14, -1, g.randi() % txt.length() if g.randf() < 0.6 else -1, 0)
				_lamp(h, f, Vector3((x0 + x1) * 0.5, 2.9, 1.1), Color(1.0, 0.8, 0.52), 1.0, 5.0, 2)
		i += 1
	# awnings over the windows, neon under the eaves of the upper floor
	b = _up(h, f)
	for w: Array in f.runs(1):
		if g.randf() < 0.4:
			Facade3D.awning(b, g, w[0] - 0.15, w[1] + 0.15, 2.42, 0.6, Facade3D.pick(g, [Color(0.5, 0.15, 0.12), Color(0.2, 0.36, 0.3), Color(0.2, 0.32, 0.46)]), Color(0.62, 0.6, 0.54))


## A hoarding on top of an upper storey; up: its roof, which lies at y. It keeps far enough from the western edge of the
## house to hide nothing on the ground (see Roof3D).
func _bill(h: House, up: Rect2, y: float, kinds: Array) -> void:
	_seal()
	var g := h.rng
	var hh := 2.2
	var x1 := up.end.x - 0.4
	var x0 := maxf(maxf(up.position.x + 0.4, x1 - 6.8), h.b.position.x + (y + 0.7 + hh - Roof3D.BASE) / Roof3D.RISE)
	if x1 - x0 < 3.6:
		return
	h.up.home()
	var z := up.end.y - 0.42
	var kind: int = Facade3D.pick(g, kinds)
	var col: Color = [Color(0.2, 0.4, 0.34), Color(0.62, 0.59, 0.5), Color(0.5, 0.15, 0.12), Color(0.18, 0.31, 0.46), Color(0.64, 0.48, 0.16)][kind]
	var k := maxi(3, int(round((x1 - x0) / 1.25)))
	Facade3D.hoarding(h.up, g, x0, x1, y + 0.7, hh, z, y, col, g.randi_range(1, k - 2) if g.randf() < 0.4 else -1)
	var fx := Transform3D(Basis.IDENTITY, Vector3(0, 0, z))
	var txt: String = ["白桦酒", "欢迎来到白塔镇", "劳动光荣", "白塔电台", "汽水2元"][kind]
	var ink: Color = [Color(0.8, 0.74, 0.54), Color(0.46, 0.12, 0.1), Color(0.82, 0.74, 0.52), Color(0.8, 0.78, 0.68), Color(0.4, 0.12, 0.09)][kind]
	h.ink.mark(fx, [Paper3D.BOTTLE, Paper3D.TOWER, Paper3D.TOWER, Paper3D.TOWER, Paper3D.BOTTLE][kind], x0 + 0.1, y + 0.8, 2.0, 2.0, 0.004, Color(ink, 0.95), -1)
	var w := x1 - x0 - 2.3
	if txt.length() > 4:
		var lh := minf(0.72, w / Glyphs3D.width("来到白塔镇"))
		Facade3D.letters(h.up, g, "欢迎", x0 + 2.2 + w * 0.5, y + 1.95, lh, ink, z + 0.02, -1, -1, 0, false)
		Facade3D.letters(h.up, g, "来到白塔镇", x0 + 2.2 + w * 0.5, y + 0.95, lh, ink, z + 0.02, -1, g.randi() % 5 if g.randf() < 0.5 else -1, 0, false)
	else:
		var lh := minf(1.15, w / Glyphs3D.width(txt))
		Facade3D.letters(h.up, g, txt, x0 + 2.2 + w * 0.5, y + 0.7 + (hh - lh) * 0.5, lh, ink, z + 0.02, -1, g.randi() % txt.length() if g.randf() < 0.5 else -1, 0, false)
	for i in int((x1 - x0) / 1.6):
		h.ink.mark(fx, Facade3D.pick(g, Paper3D.RUSTY if g.randf() < 0.5 else Paper3D.STREAKS), g.randf_range(x0, x1 - 1.2), y + 0.9 + g.randf_range(0.0, 0.5), 1.2, 1.5, 0.007, Color(0.2, 0.12, 0.07, 0.7), -1)


func _police(h: House) -> void:
	var g := h.rng
	for f: Front in [h.south, h.east]:
		_windows(h, f, {"casing": "lintel", "grille": 0.8, "bar_col": Color(0.2, 0.22, 0.26), "planks": 0.1})
		_doors(h, f, {"canopy": 0, "leaf": 1, "col": Color(0.2, 0.28, 0.42), "roof": Color(0.16, 0.24, 0.42), "lamp": 1})
		_blinds(h, f, 0.3)
		_pipes(h, f, {"drains": 0.8, "meters": 1, "cables": 1})
		_fill(h, f, ORDERS + [24, 24, 31], 0.8)
		_slips(h, f)
		_age(h, f)
	var r := h.b
	var low := _flat(h, r, 2.4, {"front": 0.95, "side": 0.6, "back": 0.28, "lay": MB.PAINT, "col": Color(0.2, 0.28, 0.42), "cap": Color(0.5, 0.5, 0.5)})
	var b := h.up
	Roof3D.sandbags(b, g, Vector3(r.end.x - 4.2, 2.43, r.end.y - 0.75), Vector3(r.end.x - 0.6, 2.43, r.end.y - 0.75), 4)
	Roof3D.sandbags(b, g, Vector3(r.end.x - 0.75, 2.43, r.end.y - 0.8), Vector3(r.end.x - 0.75, 2.43, r.end.y - 3.6), 4)
	low.taken.append(Rect2(r.end.x - 4.4, r.end.y - 3.8, 4.4, 3.8))
	Roof3D.junk(b, g, r.end.x - 2.2, 2.45, r.end.y - 2.2, 2)
	Roof3D.junk(b, g, r.end.x - 2.8, 2.45, r.end.y - 1.5, 4)
	var up := Rect2(r.position + Vector2(2.4, 2.4), Vector2(6.4, 5.4))
	low.taken.append(up.grow(0.2))
	var d := _raise(h, up, 2.4, 1, {"height": 2.6, "win": 1.2, "every": 2.0, "frame": Color(0.36, 0.4, 0.46), "lit": 0.3, "front": 0.4})
	_litter(h, low, {"airbox": 1, "hatch": 1, "vent": 4, "chimney": 1, "tarp": 1, "drift": 3, "junk": 2, "skylight": 1})
	_litter(h, d, {"drift": 1, "vent": 1})
	b.home()
	Roof3D.aerial(b, g, up.get_center().x, 5.0, up.get_center().y, 4.6, 2)
	b.m(MB.PAINT)
	b.ball(up.get_center().x, 9.7, up.get_center().y, 0.09, Facade3D.blink(Color(1.0, 0.12, 0.08)))
	for k in 2:
		Facade3D.horn(b, Vector3(up.end.x - 0.4, 5.9, up.end.y - 0.4), 0.2 + k * 1.2)
	b.m(MB.PAINT)
	b.rod(Vector3(up.end.x - 0.4, 5.0, up.end.y - 0.4), Vector3(up.end.x - 0.4, 6.1, up.end.y - 0.4), 0.06, Facade3D.IRON)
	for s in h.signs:
		var q := _place(h, s)
		b = _up(h, q[0])
		Facade3D.lightbox(b, g, str(s.text), q[1] - 1.8, q[1] + 1.8, 2.48, 0.86, [Color(0.1, 0.19, 0.4), Color(), Color(0.74, 0.74, 0.7)], 1)
		_lamp(h, q[0], Vector3(q[1], 2.9, 1.1), Color(0.6, 0.76, 1.0), 1.5, 6.5, 2)


## Block of flats: three storeys of concrete panels, balconies, gas pipes, a wood of aerials.
func _flats(h: House) -> void:
	var g := h.rng
	var fc := Color(0.58, 0.57, 0.53)
	for f: Front in [h.south, h.east]:
		_windows(h, f, {"casing": "sill", "col": Facade3D.ZINC, "planks": 0.16, "grille": 0.4, "bar_col": Facade3D.vary(Color(0.4, 0.4, 0.38), g)})
		_doors(h, f, {"canopy": 0, "leaf": [1, 2, 0][g.randi() % 3], "col": Facade3D.pick(g, [Color(0.4, 0.22, 0.17), Color(0.26, 0.36, 0.32), Color(0.3, 0.2, 0.16)]), "roof": Color(0.46, 0.46, 0.45), "lamp": 1})
		for r: Array in f.runs(2):                              # number and notice beside the entrance
			_poster(f, 52 + g.randi() % 2, r[0] - 0.5, 1.75, 0.3, 0.0, 0.1, 0.0, 0.0, 0.02)
		_blinds(h, f, 0.35)
		_gas(f)
		_pipes(h, f, {"drains": 0.9, "meters": 2, "cables": 1, "top": 7.6 if f == h.south else 2.8})
		_fill(h, f, ORDERS + [14, 3, 35, 14, 8], 0.75)
		_slips(h, f)
		_age(h, f)
	var r := h.b
	var back := 3.45
	var low := _flat(h, r, 2.4, {"front": 0.3, "back": 0.26})
	var up := Rect2(r.position + Vector2(back, back), r.size - Vector2(back, back))
	low.taken.append(up.grow(0.1))
	var d := _raise(h, up, 2.4, 2, {"height": 2.6, "win": 1.3, "every": 2.55, "frame": fc, "lit": 0.16, "board": 0.07, "balconies": 0.36, "coolers": 0.16, "band": true, "front": 0.32, "blank": true, "cap": Color(0.5, 0.5, 0.49)})
	_mural(h, Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(up.end.x, 0, up.end.y)), up.size.y, 2.4, 5.2, g.randi() % 3)
	if g.randf() < 0.45:
		d.taken.append(Rect2(up.position.x, up.end.y - 1.7, up.size.x, 1.7))
		_bill(h, up, 7.6 + 0.03, [3, 4, 3, 2])
	_litter(h, low, {"drift": 2, "vent": 2, "junk": 1})
	_litter(h, d, {"hatch": 1, "chimney": 2, "aerial": 6, "dish": 2, "vent": 4, "washing": 1, "coop": 1, "junk": 2, "tarp": 1, "drift": 3})


func _garage(h: House) -> void:
	var g := h.rng
	var f := h.south
	for q: Front in [f, h.east]:
		_windows(h, q, {"casing": "shop", "planks": 0.3, "grille": 0.3})
		_doors(h, q, {"canopy": -1, "leaf": 1, "col": Color(0.46, 0.3, 0.2), "trim": Color(0.56, 0.46, 0.16)})
		for r: Array in q.runs(2):
			if r[1] - r[0] == 4:
				var b := _on(q, r[0])
				Facade3D.roller(b, g, r[0], r[1], g.randf_range(0.1, 0.3), Color(0.46, 0.42, 0.34), 2.12, 0.2)
				for s: float in [r[0] - 0.14, r[1] + 0.14]:       # black and yellow posts
					b.m(MB.PAINT)
					for k in 7:
						b.box(s, k * 0.3, 0.06, 0.2, 0.3, 0.1, Color(0.66, 0.52, 0.12) if k % 2 == 0 else Color(0.14, 0.14, 0.14), 0.0)
		_pipes(h, q, {"drains": 0.6, "meters": 1, "cables": 2})
		_fill(h, q, [8, 20, 32, 30, 1, 0], 0.8)
		_slips(h, q)
		_age(h, q, 0.8)
	for q: Front in [f, h.east]:
		var x := q.room(g, 1.6)
		if x > 0.0:
			var b := _on(q, x)
			for k in 3:                                         # tyres on the wall: a sign everybody understands
				Roof3D.tyre(b, Vector3(x - 0.5 + k * 0.5, 1.2 + 0.35 * (k % 2), 0.02), Vector3(0, 0, 1), 0.3)
	_seal()
	var r := h.b
	var sz := _ridge(h, r, true)
	Roof3D.shed(h.up, g, sz.x, sz.y, 2.42, {"kind": "corr", "rise": 1.25, "odd": 0.3, "mend": 4, "gable": [MB.CORR, Color(0.42, 0.5, 0.55)], "trim": Color(0.4, 0.4, 0.4)})
	var b := h.up
	b.home()
	for i in 2:
		var x := r.position.x + r.size.x * (0.3 + 0.42 * i)
		Roof3D.skylight(b, g, x, 2.42 + 1.25 * 0.5, r.get_center().y, 3.4, 1.5, true)
	for i in 4:
		Roof3D.vent(b, g, r.position.x + r.size.x * (0.12 + 0.22 * i), 2.42 + 1.25 * 0.3, r.position.y + r.size.y * 0.32, 0.8, 0.14)
	Roof3D.tyre(b, Vector3(r.end.x - 2.0, 3.4, r.end.y - 1.6), Vector3(0, 1, -0.12).normalized())
	Roof3D.tyre(b, Vector3(r.end.x - 2.7, 3.36, r.end.y - 1.9), Vector3(0, 1, -0.12).normalized())
	b = _up(h, f)
	for s in h.signs:
		var q := _place(h, s)
		var ff: Front = q[0]
		b = _up(h, ff)
		var m: float = clampf(q[1], 3.2, ff.n - 3.2)
		Facade3D.board(b, g, str(s.text), m - 2.6, m + 2.6, 2.56, 0.95, [Color(0.66, 0.5, 0.16), Color(0.2, 0.2, 0.2), Color(0.14, 0.13, 0.13)], [], 2)
		_lamp(h, ff, Vector3(m, 2.9, 1.1), Color(1.0, 0.8, 0.5), 1.3, 6.0, 1)


## Wooden house: carved casings, painted gable, chimney.
func _cottage(h: House) -> void:
	var g := h.rng
	var pal: Array = Facade3D.pick(g, [[Color(0.62, 0.61, 0.56), Color(0.26, 0.42, 0.54)], [Color(0.62, 0.61, 0.56), Color(0.28, 0.44, 0.34)], [Color(0.6, 0.5, 0.26), Color(0.4, 0.2, 0.14)], [Color(0.36, 0.5, 0.58), Color(0.64, 0.62, 0.56)], [Color(0.62, 0.61, 0.56), Color(0.5, 0.2, 0.15)]])
	for f: Front in [h.south, h.east]:
		_windows(h, f, {"casing": "wood", "col": pal[0], "trim": pal[1], "shutters": 0.65, "planks": 0.2})
		_doors(h, f, {"canopy": 2, "leaf": 0, "col": pal[1], "trim": pal[0], "roof": pal[1], "deep": 0.9, "lamp": 1 if g.randf() < 0.5 else 0})
		_pipes(h, f, {"drains": 0.5, "meters": 1, "cables": 1})
		if g.randf() < 0.5:
			_gas(f, 2.28)
		_fill(h, f, [14, 3, 12, 26, 24, 4, 36], 0.22)
		_slips(h, f)
		_age(h, f)
		# plank corners
		for s: float in [0.3, f.n - 0.3]:
			var b := _on(f, s)
			b.m(MB.WOOD)
			b.box(s, 0.0, 0.02, 0.22, 2.38, 0.06, pal[0] if g.randf() < 0.6 else Facade3D.OLD_WOOD)
	var r := h.b
	var along_x := r.size.x >= r.size.y
	var sz := _ridge(h, r, along_x)
	var kind: String = Facade3D.pick(g, ["slate", "slate", "corr", "red", "green", "tin"])
	var rise := sz.y * g.randf_range(0.27, 0.33)
	Roof3D.gabled(h.up, g, sz.x, sz.y, 2.42, {"kind": kind, "rise": rise, "over": 0.34, "mend": 1 + g.randi() % 3, "sag": g.randf_range(0.05, 0.2), "holes": 0.0 if g.randf() < 0.7 else 0.12,
		"gable": [MB.PLANKS if g.randf() < 0.6 else MB.SIDING, Facade3D.pick(g, [Color(0.5, 0.46, 0.4), pal[1], Color(0.56, 0.5, 0.36)])], "trim": pal[0], "lit": 1 if g.randf() < 0.4 else 0})
	Roof3D.chimney(h.up, g, sz.x * g.randf_range(0.45, 0.75), 2.4 + rise * 0.55, sz.y * 0.4, rise * 0.45 + 0.75, 0.55, 0.7, g.randf() < 0.6)
	if g.randf() < 0.75:
		Roof3D.aerial(h.up, g, sz.x - 0.8, 2.4 + rise * 0.6, sz.y * 0.35, 2.4, g.randi() % 2)
	if g.randf() < 0.4:
		Roof3D.dish(h.up, g, sz.x * 0.3, 2.4 + rise * 0.6, sz.y * 0.72, 0.42)
	h.up.home()


func _substation(h: House) -> void:
	var g := h.rng
	for f: Front in [h.south, h.east]:
		_windows(h, f, {"casing": "sill", "grille": 0.9, "planks": 0.0})
		_doors(h, f, {"canopy": 0, "leaf": 1, "col": Color(0.4, 0.42, 0.4), "roof": Color(0.6, 0.48, 0.14), "lamp": 1})
		for i in 2:
			var x := f.room(g, 0.8)
			if x > 0.0:
				_poster(f, [40, 48, 6, 5][g.randi() % 4], x, 1.1, 0.5 if i == 0 else 0.8, 0.0, 0.1, 0.0, 0.0, 0.015)
		_pipes(h, f, {"drains": 0.5, "meters": 3, "cables": 3})
		_fill(h, f, ORDERS, 0.4)
		_slips(h, f)
		_age(h, f)
	var r := h.b
	var d := _flat(h, r, 2.4, {"front": 0.4, "back": 0.26, "cover": "slab"})
	_litter(h, d, {"blower": 1, "hatch": 1, "vent": 2, "drift": 1, "junk": 1})
	var b := _up(h, h.south)
	for x in [2.0, h.south.n - 2.0]:
		h.hooks.append(h.south.xf * Facade3D.bracket(b, x, 2.75))
	for s in h.signs:
		var q := _place(h, s)
		b = _up(h, q[0])
		Facade3D.board(b, g, str(s.text), q[1] - 1.7, q[1] + 1.7, 2.5, 0.8, [Color(0.64, 0.5, 0.14), Color(0.16, 0.16, 0.16), Color(0.12, 0.12, 0.12)])


func _lab(h: House) -> void:
	var g := h.rng
	var teal := Color(0.24, 0.46, 0.48)
	for f: Front in [h.south, h.east]:
		_windows(h, f, {"casing": "sill", "col": Color(0.5, 0.52, 0.53), "roller": 0.3, "roll_col": Color(0.56, 0.58, 0.58), "planks": 0.05})
		_doors(h, f, {"canopy": 0, "leaf": 1, "col": Color(0.5, 0.52, 0.53), "trim": teal, "roof": teal, "deep": 1.1, "lamp": 2})
		_pipes(h, f, {"drains": 0.7, "meters": 1, "cables": 1, "drain": Color(0.56, 0.57, 0.57)})
		_fill(h, f, [33, 5, 6, 19, 33, 36, 34], 0.45)
		_age(h, f, 0.7)
	var r := h.b
	var low := _flat(h, r, 2.4, {"front": 0.85, "side": 0.6, "back": 0.28, "lay": MB.PAINT, "col": Color(0.6, 0.62, 0.62), "cap": teal, "metal": true, "cover": "gravel", "hurt": 0.03})
	var up := Rect2(r.position + Vector2(r.size.x * 0.3, 2.6), Vector2(r.size.x * 0.44, r.size.y - 7.0))
	low.taken.append(up.grow(0.3))
	var d := _raise(h, up, 2.4, 1, {"height": 3.0, "win": 2.2, "every": 2.35, "sill_y": 1.0, "head_y": 2.2, "lay": MB.PAINT, "col": Color(0.62, 0.64, 0.64), "lay2": MB.PAINT, "col2": teal, "frame": Color(0.4, 0.44, 0.45), "lit": 0.3, "board": 0.03, "front": 0.4, "cap": teal, "cover": "gravel"})
	_litter(h, low, {"airbox": 5, "blower": 6, "duct": 4, "skylight": 2, "vent": 8, "hatch": 2, "tank": 2, "drift": 6, "tarp": 2, "junk": 3})
	_litter(h, d, {"airbox": 1, "dish": 2, "vent": 3, "hatch": 1, "drift": 2})
	# the white dome
	_seal()
	var b := h.up
	b.home()
	var c := Vector3(up.position.x + up.size.x * 0.76, 5.4, up.get_center().y + 0.4)
	b.m(MB.PAINT)
	b.cyl(c.x, c.y, c.z, 1.5, 1.5, 0.35, Color(0.46, 0.48, 0.48), 20)
	b.ellipsoid(c + Vector3(0, 1.3, 0), Vector3(1.6, 1.6, 1.6), Color(0.68, 0.69, 0.67), 0.16, 1.0)
	for i in 4:
		b.ellipsoid(c + Vector3(0, 1.3, 0), Vector3(1.612, 1.612, 0.03), Color(0.5, 0.52, 0.52), 0.16, 1.0, Basis(Vector3.UP, i * PI / 4.0))
	Roof3D.aerial(b, g, up.position.x + 1.2, 5.4, up.position.y + 1.2, 4.4, 2)
	b.m(MB.PAINT)
	b.ball(up.position.x + 1.25, 10.0, up.position.y + 1.2, 0.1, Facade3D.blink(Color(1.0, 0.12, 0.08)))
	for s in h.signs:
		var q := _place(h, s)
		b = _up(h, q[0])
		Facade3D.letters(b, g, str(s.text), q[1], 2.52, 0.74, teal.darkened(0.2), 0.1, -1, -1, 1, false)
		_lamp(h, q[0], Vector3(q[1], 2.9, 1.2), Color(0.7, 1.0, 0.95), 1.5, 7.0, 2)


func _barracks(h: House) -> void:
	var g := h.rng
	for f: Front in [h.south, h.east]:
		_windows(h, f, {"casing": "lintel", "planks": 0.35, "grille": 0.2})
		_doors(h, f, {"canopy": 1, "leaf": 0, "col": Color(0.3, 0.36, 0.28), "roof": Color(0.34, 0.42, 0.34), "lamp": 1})
		_pipes(h, f, {"drains": 0.5, "meters": 1, "cables": 1})
		_fill(h, f, ORDERS + SLOGANS, 0.6)
		_slips(h, f)
		_age(h, f)
	var sz := _ridge(h, h.b, true)
	Roof3D.gabled(h.up, g, sz.x, sz.y, 2.42, {"kind": "green", "rise": 1.5, "over": 0.35, "mend": 3, "gable": [MB.PLANKS, Color(0.4, 0.44, 0.36)], "trim": Color(0.34, 0.38, 0.3), "odd": 0.2})
	for i in 4:
		Roof3D.vent(h.up, g, sz.x * (0.2 + 0.2 * i), 2.42 + 0.9, sz.y * 0.64, 0.7, 0.12)
	Roof3D.chimney(h.up, g, sz.x * 0.35, 3.0, sz.y * 0.4, 1.5)
	h.up.home()
	var bx := h.south.room(g, 4.6)
	if bx > 0.0:
		Facade3D.banner(_on(h.south, bx), g, Facade3D.pick(g, ["守住家园", "劳动光荣"]), bx - 2.1, bx + 2.1, 1.5, 0.66)
	for s in h.signs:
		var q := _place(h, s)
		var b := _up(h, q[0])
		Facade3D.board(b, g, str(s.text), q[1] - 1.2, q[1] + 1.2, 2.95 if q[0] == h.east else 2.5, 0.72, Facade3D.SIGNS[2])


# ================================================================== the forest
func _forest(h: House) -> void:
	match h.name_:
		"木屋", "农场", "林场新村", "瞭望塔": _cabin(h)
		"废墟": _ruin(h)
		"铁皮棚", "货运站", "军需库", "采石场": _tin(h)
		"锯木厂": _sawmill(h)
		"加油站": _station(h)
		_: _post(h)


## Concrete hut: the army's old posts, the relay.
func _post(h: House) -> void:
	var g := h.rng
	var relay := h.name_ == "中继站"
	for f: Front in [h.south, h.east]:
		_windows(h, f, {"casing": "lintel", "planks": 0.4, "grille": 0.2})
		_doors(h, f, {"canopy": 1 if g.randf() < 0.6 else -1, "leaf": 1, "col": Color(0.34, 0.38, 0.3), "roof": Color(0.4, 0.44, 0.36)})
		_blinds(h, f, 0.35)
		_pipes(h, f, {"drains": 0.4, "meters": 1, "cables": 1 if not relay else 2})
		_fill(h, f, ORDERS + SLOGANS, 0.75)
		var x := f.room(g, 1.3)
		if x > 0.0:
			_scrawl(h, f, x, 0.8, 1.0, Facade3D.pick(g, Paper3D.WORDS), Facade3D.pick(g, [Color(0.5, 0.08, 0.05, 0.9), Color(0.07, 0.07, 0.07, 0.85), Color(0.62, 0.6, 0.54, 0.9)]))
		_age(h, f, 1.1)
	var r := h.b
	var d := _flat(h, r, 2.4, {"front": 0.42, "back": 0.26, "hurt": 0.2})
	if relay:
		_litter(h, d, {"airbox": 1, "dish": 2, "aerial": 2, "vent": 2, "junk": 1, "hatch": 1})
	else:
		var b := h.up
		Roof3D.sandbags(b, g, Vector3(r.end.x - 3.6, 2.43, r.end.y - 0.7), Vector3(r.end.x - 0.6, 2.43, r.end.y - 0.7), 3)
		Roof3D.sandbags(b, g, Vector3(r.end.x - 0.7, 2.43, r.end.y - 0.8), Vector3(r.end.x - 0.7, 2.43, r.end.y - 3.0), 3)
		d.taken.append(Rect2(r.end.x - 3.8, r.end.y - 3.2, 3.8, 3.2))
		_litter(h, d, {"tarp": 2, "hatch": 1, "chimney": 1, "vent": 2, "aerial": 1, "junk": 4, "tank": 1})
	var b := h.up
	b.home()
	Facade3D.horn(b, Vector3(r.end.x - 0.5, 4.0, r.position.y + r.size.y * 0.4), 1.0)
	b.m(MB.PAINT)
	b.rod(Vector3(r.end.x - 0.5, 2.4, r.position.y + r.size.y * 0.4), Vector3(r.end.x - 0.5, 4.3, r.position.y + r.size.y * 0.4), 0.06, Facade3D.IRON)
	var f: Front = h.south
	b = _up(h, f)
	var txt := "中继站" if relay else ("哨站" if h.name_ == "哨站" else h.name_)
	if Array(txt.split("")).all(func(c): return Glyphs3D.G.has(c)) and not txt.is_empty():
		var w := txt.length() * 0.72 + 0.5
		Facade3D.board(b, g, txt, f.n * 0.42 - w * 0.5, f.n * 0.42 + w * 0.5, 2.5, 0.78, Facade3D.SIGNS[2], [g.randi() % txt.length()] if g.randf() < 0.3 else [])


func _cabin(h: House) -> void:
	var g := h.rng
	var barn := h.name_ == "农场" and h.rect.size.y >= 9
	var pal: Array = Facade3D.pick(g, [[Color(0.5, 0.48, 0.43), Color(0.3, 0.38, 0.4)], [Color(0.44, 0.38, 0.31), Color(0.34, 0.42, 0.34)], [Color(0.56, 0.54, 0.48), Color(0.4, 0.22, 0.17)]])
	for f: Front in [h.south, h.east]:
		_windows(h, f, {"casing": "wood" if not barn else "sill", "col": pal[0], "trim": pal[1], "shutters": 0.5, "planks": 0.35})
		_doors(h, f, {"canopy": 2 if not barn else -1, "leaf": 0, "col": Facade3D.OLD_WOOD, "trim": pal[0], "roof": Facade3D.OLD_WOOD, "deep": 0.8})
		_fill(h, f, [3, 12, 24, 4, 36, 34], 0.25)
		_slips(h, f)
		_age(h, f)
		for s: float in [0.3, f.n - 0.3]:
			if f.what[int(s)] == 0:
				var b := _on(f, s)
				b.m(MB.WOOD)
				b.box(s, 0.0, 0.02, 0.22, 2.38, 0.06, Facade3D.OLD_WOOD)
		var x := f.room(g, 1.5)
		if x > 0.0:                                             # firewood, antlers, a saw
			var b := _on(f, x)
			if g.randf() < 0.6:
				b.m(MB.WOOD)
				for j in 6:
					for i in 8:
						b.tube(Vector3(x - 0.62 + i * 0.17 + (0.08 if j % 2 else 0.0), 0.1 + j * 0.15, 0.0), Vector3(x - 0.62 + i * 0.17 + (0.08 if j % 2 else 0.0), 0.1 + j * 0.15, 0.2 - g.randf() * 0.04), 0.078, 0.078, Color(0.3, 0.25, 0.2), 7, Facade3D.vary(Color(0.6, 0.5, 0.36), g, 0.05))
			else:
				b.m(MB.WOOD)
				b.rod(Vector3(x - 0.5, 1.2, 0.04), Vector3(x + 0.5, 1.5, 0.04), 0.06, Facade3D.OLD_WOOD)
				b.m(MB.RUST)
				b.lathe(Vector3(x, 1.65, 0.03), [Vector2(0.28, 0.0), Vector2(0.28, 0.015), Vector2(0.03, 0.015)], Color(0.5, 0.5, 0.5), 18, Basis(Vector3.RIGHT, PI * 0.5))
	var r := h.b
	var sz := _ridge(h, r, r.size.x >= r.size.y)
	var kind: String = Facade3D.pick(g, ["board", "board", "slate", "corr"]) if not barn else Facade3D.pick(g, ["red", "corr", "board"])
	var rise := sz.y * (0.33 if not barn else 0.4)
	Roof3D.gabled(h.up, g, sz.x, sz.y, 2.42, {"kind": kind, "rise": rise, "over": 0.36, "mend": 2 + g.randi() % 2, "sag": g.randf_range(0.1, 0.28), "holes": 0.0 if g.randf() < 0.5 else 0.14,
		"gable": [MB.PLANKS, Color(0.46, 0.42, 0.36)], "trim": pal[0] if not barn else Facade3D.OLD_WOOD})
	if not barn:
		Roof3D.chimney(h.up, g, sz.x * g.randf_range(0.45, 0.7), 2.4 + rise * 0.55, sz.y * 0.4, rise * 0.45 + 0.7, 0.55, 0.6, g.randf() < 0.3)
		if g.randf() < 0.5:
			Roof3D.aerial(h.up, g, sz.x - 0.7, 2.4 + rise * 0.6, sz.y * 0.36, 2.0, 0)
	h.up.home()


## Roof fallen in: rafters, a few sheets, the chimney still stands.
func _ruin(h: House) -> void:
	var g := h.rng
	for f: Front in [h.south, h.east]:
		_windows(h, f, {"casing": "lintel", "planks": 0.3})
		_doors(h, f, {"canopy": -1, "leaf": 0 if g.randf() < 0.5 else -1, "col": Facade3D.OLD_WOOD, "step": true})
		_blinds(h, f, 0.35)
		_fill(h, f, ORDERS + [38, 38, 35], 0.5)
		var x := f.room(g, 1.4)
		if x > 0.0:
			_scrawl(h, f, x, 0.7, 1.1, Facade3D.pick(g, Paper3D.WORDS), Facade3D.pick(g, [Color(0.5, 0.08, 0.05, 0.9), Color(0.62, 0.6, 0.54, 0.9)]))
		_age(h, f, 1.3)
		for r: Array in f.runs(1):                              # fire came out of the windows once
			if g.randf() < 0.5:
				for c in range(r[0], r[1]):
					(_chunk(f.at[c])[2] as Paper3D).mark(f.xf, Paper3D.SOOT[g.randi() % 2], r[0] - 0.2, 1.75, r[1] - r[0] + 0.4, 0.65, 0.007, Color(0.04, 0.04, 0.04, 0.9), walls._i(f.at[c]), -1, false, Vector2((c - r[0] + 0.2) / (r[1] - r[0] + 0.4), (c + 1 - r[0] + 0.2) / (r[1] - r[0] + 0.4)))
	var r := h.b
	var sz := _ridge(h, r, r.size.x >= r.size.y)
	var rise := sz.y * 0.27
	Roof3D.gabled(h.up, g, sz.x, sz.y, 2.42, {"kind": Facade3D.pick(g, ["slate", "corr", "red"]), "rise": rise, "over": 0.3, "sag": 0.5, "holes": 0.55, "gable": [MB.BRICK, Color(0.52, 0.49, 0.46)], "odd": 0.2})
	Roof3D.chimney(h.up, g, sz.x * 0.6, 2.4 + rise * 0.3, sz.y * 0.36, rise * 0.7 + 0.8, 0.6, 0.9)
	h.up.home()


func _tin(h: House) -> void:
	var g := h.rng
	for f: Front in [h.south, h.east]:
		_windows(h, f, {"casing": "shop", "planks": 0.4, "grille": 0.2})
		_doors(h, f, {"canopy": -1, "leaf": 1, "col": Color(0.44, 0.3, 0.22), "trim": Facade3D.OLD_WOOD})
		_fill(h, f, ORDERS + SHOPS, 0.4)
		var x := f.room(g, 1.4)
		if x > 0.0:
			_scrawl(h, f, x, 0.8, 1.0, Facade3D.pick(g, Paper3D.WORDS + [Paper3D.CHAI]), Color(0.62, 0.6, 0.54, 0.9))
		_age(h, f, 0.9)
		for i in 2:                                             # sheets riveted over holes
			var q := f.room(g, 1.1)
			if q > 0.0:
				var b := _on(f, q)
				b.m(Facade3D.pick(g, [MB.RUST, MB.PAINT, MB.CORR]))
				b.obox(Vector3(q, g.randf_range(0.7, 1.6), 0.02), Vector3(1.0, g.randf_range(0.6, 0.95), 0.02), Vector3(0, 0, g.randf_range(-0.1, 0.1)), Facade3D.vary(Color(0.5, 0.46, 0.4), g, 0.1), 0.0)
	var sz := _ridge(h, h.b, h.b.size.x >= h.b.size.y)
	Roof3D.shed(h.up, g, sz.x, sz.y, 2.42, {"kind": Facade3D.pick(g, ["corr", "blue", "red"]), "rise": sz.y * 0.1, "odd": 0.42, "mend": 4, "holes": 0.1 if g.randf() < 0.5 else 0.0, "sag": 0.12, "gable": [MB.CORR, h.skin[1]]})
	for i in 3:
		var x := g.randf_range(0.12, 0.88)
		Roof3D.tyre(h.up, Vector3(sz.x * x, 2.5 + sz.y * 0.1 * 0.7, sz.y * 0.68), Vector3(0, 1, -0.1).normalized())
	Roof3D.vent(h.up, g, sz.x * 0.2, 2.5, sz.y * 0.4, 0.9, 0.12)
	h.up.home()


func _sawmill(h: House) -> void:
	var g := h.rng
	for f: Front in [h.south, h.east]:
		_windows(h, f, {"casing": "sill", "planks": 0.45, "grille": 0.0})
		_doors(h, f, {"canopy": -1, "leaf": 0, "col": Facade3D.OLD_WOOD, "trim": Facade3D.OLD_WOOD, "step": false})
		_fill(h, f, [32, 25, 20, 31, 36, 4], 0.4)
		_slips(h, f)
		_age(h, f)
	var r := h.b
	var along := r.size.x >= r.size.y
	var sz := _ridge(h, r, along)
	var rise := sz.y * 0.24
	Roof3D.gabled(h.up, g, sz.x, sz.y, 2.42, {"kind": "corr", "rise": rise, "over": 0.45, "mend": 5, "sag": 0.22, "holes": 0.16, "odd": 0.32, "gable": [MB.PLANKS, Color(0.5, 0.45, 0.38)], "trim": Facade3D.OLD_WOOD})
	h.up.home()
	# its name over the eaves of the side with the gable
	var f: Front = h.east if along else h.south
	var b := _up(h, f)
	Facade3D.board(b, g, "锯木厂", f.n * 0.5 - 2.1, f.n * 0.5 + 2.1, 2.42, 1.0, [Color(0.5, 0.42, 0.32), Facade3D.OLD_WOOD, Color(0.62, 0.6, 0.54)], [], 0)


## Filling station: shop with a sign all around, and a roof over the pumps.
func _station(h: House) -> void:
	var g := h.rng
	var red := Color(0.5, 0.15, 0.12)
	for f: Front in [h.south, h.east]:
		_windows(h, f, {"casing": "shop", "col": Color(0.5, 0.5, 0.48), "roller": 0.4, "roll_col": Color(0.5, 0.48, 0.42), "planks": 0.3})
		_doors(h, f, {"canopy": -1, "leaf": 3, "col": red, "trim": red})
		_pipes(h, f, {"drains": 0.3, "meters": 1, "cables": 1})
		_fill(h, f, SHOPS + [4, 5], 0.9)
		_slips(h, f)
		_age(h, f)
	var r := h.b
	var d := _flat(h, r, 2.4, {"front": 0.9, "side": 0.9, "back": 0.28, "lay": MB.PAINT, "col": Color(0.6, 0.58, 0.52), "cap": red})
	_litter(h, d, {"airbox": 1, "vent": 2, "hatch": 1, "junk": 2, "tarp": 1, "aerial": 1})
	for f: Front in [h.south, h.east]:
		var b := _up(h, f)
		b.m(MB.PAINT)
		b.box(f.n * 0.5, 2.42, 0.03, f.n - 0.3, 0.14, 0.05, red)
		Facade3D.letters(b, g, "加油站", f.n * 0.5, 2.62, 0.66, red, 0.1, -1, 2 if f == h.south else -1, 0, false)
	for p in map.pois:
		if p.name == "加油站" and (p.rect as Rect2i).encloses(h.rect):
			_over_pumps(Rect2(p.rect.position + Vector2i(10, 1), p.rect.size - Vector2i(11, 2)), red, g)


## Steel roof on four posts; it is a house of its own, without walls: it fades when anybody is under or behind it.
func _over_pumps(lot: Rect2, red: Color, g: RandomNumberGenerator) -> void:
	_seal()
	var c := House.new()
	c.rng = g
	c.name_ = "pumps"
	var r := Rect2(lot.position + Vector2(-0.1, 0.6), Vector2(minf(6.6, lot.size.x + 0.2), minf(4.0, lot.size.y)))
	c.b = r
	c.cover = Rect2(r.position - Vector2(2.6, 2.6), r.size + Vector2(2.6, 2.6))
	var b := c.up
	var y := 3.55
	b.m(MB.PAINT)
	for x: float in [r.position.x + 1.4, r.end.x - 1.4]:
		b.box(x, 0, r.get_center().y, 0.2, y, 0.2, Facade3D.vary(Color(0.6, 0.58, 0.52), g))
		b.box(x, 0, r.get_center().y, 0.34, 0.5, 0.34, red)
		for s: float in [-1.0, 1.0]:
			b.rod(Vector3(x, y - 0.6, r.get_center().y), Vector3(x, y, r.get_center().y + s * 1.2), 0.09, Color(0.5, 0.48, 0.44))
	b.xf = Transform3D(Basis.IDENTITY, Vector3(r.position.x, 0, r.position.y))
	Roof3D.sheets(b, g, Vector3(0, y + 0.12, r.size.y), Vector3(1, 0, 0), Vector3(0, 0, -1), Vector3.UP, r.size.x, r.size.y, "corr", Vector2.ZERO, 0.12, 0.12, 0.3)
	b.m(MB.PAINT)
	for x: float in [0.1, r.size.x * 0.5, r.size.x - 0.1]:
		b.rod(Vector3(x, y + 0.02, 0), Vector3(x, y + 0.02, r.size.y), 0.1, Facade3D.IRON)
	# the band around it, bent by a lorry
	for q: Array in [[Vector3(0, y, r.size.y + 0.04), 0.0, r.size.x], [Vector3(r.size.x + 0.04, y, r.size.y), PI * 0.5, r.size.y]]:
		b.xf = Transform3D(Basis(Vector3.UP, q[1]), Vector3(r.position.x, 0, r.position.y) + (q[0] as Vector3))
		var k := int(q[2] / 1.3)
		for i in k:
			if g.randf() < 0.08:
				continue
			b.m(MB.PAINT)
			b.obox(Vector3(q[2] * (i + 0.5) / k, 0.24, 0), Vector3(q[2] / k - 0.02, 0.5, 0.04), Vector3(g.randf_range(-0.05, 0.05), 0, g.randf_range(-0.03, 0.03) if g.randf() < 0.8 else 0.16), Facade3D.vary(red if i % 2 else Color(0.6, 0.58, 0.52), g))
	b.xf = Transform3D(Basis.IDENTITY, Vector3(r.position.x, 0, r.end.y + 0.08))
	Facade3D.letters(b, g, "加油", r.size.x * 0.5, y + 0.06, 0.44, Color(0.8, 0.78, 0.7), 0.02, -1, 1, 0, false)
	b.home()
	list.append(c)


# ================================================================== walls without a house
## Walls around a yard: posters, slogans, stains, warnings, barbed wire around the institute.
func _loose() -> void:
	var h := House.new()
	h.rng.seed = hash([region, map.zone_name, 0 if region == "hub" else int(Game.raid_seed), "yard walls"])
	h.name_ = "yard"
	var g := h.rng
	for east in [false, true]:
		var seen := {}
		for y in map.ch:
			for x in map.cw:
				var c := Vector2i(x, y)
				if not _bare(c, east) or seen.has(c):
					continue
				var d := Vector2i(0, 1) if east else Vector2i(1, 0)
				var run: Array[Vector2i] = []
				while _bare(c, east) and map.wall_at(c) == map.wall_at(Vector2i(x, y)):
					seen[c] = true
					run.append(c)
					c += d
				if run.size() < 3:
					continue
				var f := Front.new()
				f.n = run.size()
				if east:
					run.reverse()
					f.xf = Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(x + 0.8, 0, run[0].y + 1.0))
				else:
					f.xf = Transform3D(Basis.IDENTITY, Vector3(x, 0, y + 0.8))
				f.at = run
				f.what.resize(f.n)
				for i in f.n:
					f.what[i] = 1 if map.windows.has(run[i]) else 0
				h.skin = Walls3D.STYLE.get(map.wall_at(run[0]), Walls3D.STYLE[0]).slice(0, 5)
				_yard_wall(h, f, g)


## A cell of wall that belongs to no house and whose southern (eastern) side is open.
func _bare(c: Vector2i, east: bool) -> bool:
	return map.in_bounds(c) and map.wall_at(c) >= 0 and at[c.y * map.cw + c.x] == 0 and not map.palisade.has(c) and map.wall_at(c + (Vector2i(1, 0) if east else Vector2i(0, 1))) < 0 and not map.palisade.has(c + (Vector2i(1, 0) if east else Vector2i(0, 1)))


func _yard_wall(h: House, f: Front, g: RandomNumberGenerator) -> void:
	var town := region == "town"
	var big := town and f.n > 12
	if big:
		for i in int(f.n / 13.0):                               # slogans painted on the wall, as long as a lorry
			var x := f.room(g, 6.2)
			if x > 0.0:
				_mark(f, Paper3D.PAINTED, x - 3.2, 0.4, 6.4, 1.75, Facade3D.pick(g, [Color(0.5, 0.16, 0.12, 0.75), Color(0.62, 0.6, 0.53, 0.8), Color(0.18, 0.28, 0.38, 0.75)]), 0.005)
				_scrawl(h, f, x, 0.62, 1.35, Paper3D.ADS[[1, 3, 1, 4][g.randi() % 4]], Color(0.78, 0.74, 0.62, 0.95) if i % 2 == 0 else Color(0.44, 0.1, 0.08, 0.95))
		for i in int(f.n / 11.0):
			var x := f.room(g, 1.5)
			if x > 0.0:
				Facade3D.plate(_on(f, x), g, Facade3D.pick(g, ["禁止入内", "危险", "高压危险", "禁区危险"]), x, g.randf_range(1.35, 1.7), 0.32, g.randf() < 0.6)
	for i in int(f.n / 9.0) + (1 if g.randf() < 0.5 else 0):
		var x := f.room(g, 1.4)
		if x > 0.0:
			_scrawl(h, f, x, g.randf_range(0.5, 0.9), g.randf_range(0.8, 1.2), Facade3D.pick(g, Paper3D.WORDS), Facade3D.pick(g, [Color(0.5, 0.08, 0.05, 0.9), Color(0.07, 0.07, 0.07, 0.85), Color(0.62, 0.6, 0.54, 0.9)]))
	_fill(h, f, ORDERS + SLOGANS + [33, 5, 6, 33, 36], 0.75 if town else 0.45)
	if f.n > 8:
		_fill(h, f, ORDERS + SHOPS, 0.4)
	_age(h, f, 1.1)
	for i in f.n / 2:                                           # rust runs down from the hooks
		if g.randf() < 0.16:
			_mark(f, Facade3D.pick(g, Paper3D.RUSTY), g.randf_range(0.2, f.n - 0.9), g.randf_range(1.0, 1.5), 0.7, 1.0, Color(0.34, 0.15, 0.06, 0.8), 0.0055)
	if big:
		for i in f.n:                                            # three strands of barbed wire on brackets
			var b := _on(f, i)
			b.m(MB.RUST)
			var p := func(x: float, k: int) -> Vector3:
				return Vector3(x, 2.5 + k * 0.12 - 0.06 * sin(x * 2.1 + k), -0.2 + k * 0.1)
			if i % 3 == 0:
				b.rod(Vector3(i + 0.1, 2.36, -0.24), Vector3(i + 0.1, 2.82, 0.06), 0.045, Facade3D.RUSTY)
			if g.randf() < 0.05:
				continue
			for k in 3:
				b.rod(p.call(i + 0.1 if i == 0 else i, k), p.call(i + 1.0, k), 0.02, Facade3D.RUSTY)
				b.obox(p.call(i + 0.35 + 0.1 * k, k), Vector3(0.012, 0.11, 0.012), Vector3(g.randf() * 3.0, 0, 0.6), Facade3D.RUSTY, 0.0)


# ================================================================== wires from the street
## A house gets its power from the nearest pole: to the front it can see, or to a pipe on the roof.
func _drops(h: House) -> void:
	if h.b.size.x < 2.0 or h.ruin > 0.5 or h.name_ == "pumps":
		return
	var g := h.rng
	if h.name_ != "商店街":
		for s in h.signs:
			var q := _place(h, s)
			(q[0] as Front).high.append([q[1] - 2.0, q[1] + 2.0])
	var l: Array = []
	for p: Wires3D.Pole in poles:
		var q := Vector2(p.foot().x, p.foot().z)
		var d := q.distance_to(q.clamp(h.b.position, h.b.end))
		if d < 26.0:
			l.append([d + p.drops * 5.0, p])
	l.sort_custom(func(a, b): return a[0] < b[0])
	_seal()
	for i in mini(l.size(), 2 if h.b.get_area() > 90.0 else 1):
		var p: Wires3D.Pole = l[i][1]
		var q := Vector2(p.foot().x, p.foot().z)
		var hook := Vector3.ZERO
		if q.y > h.b.end.y + 1.0 or q.x > h.b.end.x + 1.0:
			var east: bool = q.x - h.b.end.x > q.y - h.b.end.y
			var f := h.east if east else h.south
			var want := clampf((f.xf.affine_inverse() * Vector3(q.x, 0.0, q.y)).x, 1.0, f.n - 1.0)
			h.up.xf = f.xf
			hook = f.xf * Facade3D.mast(h.up, f.free_above(want), 2.3, 3.75, 0.12, 0.34)
			h.up.home()
		else:                                                     # it stands behind the house: a pipe on the roof, as high as it may be
			var c := q.clamp(h.b.position + Vector2(1.2, 1.2), h.b.end - Vector2(1.0, 1.0))
			h.up.home()
			hook = Facade3D.mast(h.up, c.x, 2.4, 3.95, c.y)
		Wires3D.drop(h.up, g, p, hook)


# ================================================================== the camp
func _camp(h: House) -> void:
	var g := h.rng
	match h.kind:
		1:
			for f: Front in [h.south, h.east]:
				_windows(h, f, {"casing": "lintel", "grille": 0.6, "planks": 0.2})
				_doors(h, f, {"canopy": 1, "leaf": 0, "col": Color(0.4, 0.34, 0.26), "trim": Facade3D.OLD_WOOD, "roof": Color(0.5, 0.4, 0.34), "lamp": 2})
				_pipes(h, f, {"drains": 0.6, "meters": 1, "cables": 1})
				_fill(h, f, [10, 36, 19, 27, 4], 0.8)
				_age(h, f, 0.9)
			var sz := _ridge(h, h.b, true)
			Roof3D.gabled(h.up, g, sz.x, sz.y, 2.42, {"kind": "corr", "rise": 1.9, "over": 0.4, "mend": 3, "odd": 0.3, "sag": 0.08, "gable": [MB.PLANKS, Color(0.5, 0.44, 0.36)], "trim": Facade3D.OLD_WOOD, "lit": 2})
			Roof3D.chimney(h.up, g, sz.x * 0.62, 3.3, sz.y * 0.4, 1.7)
			Roof3D.aerial(h.up, g, 1.4, 3.2, sz.y * 0.5, 2.6, 0)
			h.up.home()
			var b := _up(h, h.south)
			Facade3D.board(b, g, "仓库", h.south.n - 3.0, h.south.n - 0.9, 2.46, 0.74, Facade3D.SIGNS[2])
		2:
			for f: Front in [h.south, h.east]:
				_windows(h, f, {"casing": "wood", "col": Color(0.56, 0.54, 0.48), "trim": Color(0.4, 0.22, 0.17), "shutters": 0.8, "planks": 0.0})
				_doors(h, f, {"canopy": -1, "leaf": 0, "col": Color(0.4, 0.22, 0.17), "trim": Color(0.56, 0.54, 0.48), "lamp": 2})
				_fill(h, f, SHOPS, 1.0)
				_age(h, f, 0.8)
			var sz := _ridge(h, h.b, true)
			Roof3D.shed(h.up, g, sz.x, sz.y, 2.42, {"kind": "red", "rise": 0.95, "odd": 0.34, "mend": 4, "sag": 0.1, "gable": [MB.PLANKS, Color(0.48, 0.43, 0.36)]})
			Roof3D.chimney(h.up, g, sz.x * 0.25, 2.6, sz.y * 0.5, 1.5, 0.5, 0.5)
			Roof3D.junk(h.up, g, sz.x * 0.7, 2.95, sz.y * 0.6, 2)
			h.up.home()
			var b := _up(h, h.south)
			Facade3D.board(b, g, "杂货铺", h.south.n * 0.5 - 2.0, h.south.n * 0.5 + 2.0, 2.7, 0.9, Facade3D.SIGNS[1], [], 2)
			Facade3D.awning(b, g, 0.6, h.south.n - 0.6, 2.62, 0.75, Color(0.46, 0.15, 0.12), Color(0.6, 0.57, 0.5))
			_lamp(h, h.south, Vector3(h.south.n * 0.5, 2.5, 1.1), Color(1.0, 0.76, 0.46), 1.0, 5.5, 0)
		_:
			for f: Front in [h.south, h.east]:
				_windows(h, f, {"casing": "shop", "grille": 0.5, "planks": 0.0})
				_doors(h, f, {"canopy": 1, "leaf": 1, "col": Color(0.34, 0.46, 0.5), "trim": Color(0.3, 0.42, 0.46), "roof": Color(0.4, 0.5, 0.52), "lamp": 2})
				_pipes(h, f, {"drains": 0.6, "meters": 1, "cables": 2})
				_fill(h, f, [33, 6, 19, 36, 5], 0.9)
				_age(h, f, 0.8)
			var d := _flat(h, h.b, 2.4, {"front": 0.7, "side": 0.8, "back": 0.26, "lay": MB.CORR, "col": Color(0.5, 0.56, 0.58), "cap": Color(0.5, 0.5, 0.5)})
			_litter(h, d, {"airbox": 1, "dish": 2, "aerial": 1, "vent": 2, "tarp": 1, "junk": 1})
			var b := _up(h, h.east)
			Facade3D.lightbox(b, g, "研究所", h.east.n * 0.5 - 1.7, h.east.n * 0.5 + 1.7, 2.48, 0.78, [Color(0.6, 0.74, 0.74), Color(), Color(0.08, 0.26, 0.3)], -1, true)
			_lamp(h, h.east, Vector3(h.east.n * 0.5, 2.7, 1.0), Color(0.7, 1.0, 0.96), 0.9, 5.0, 0)


# ================================================================== once a frame
## Roofs go on and off, lamps of the signs follow the town's power.
func follow(here: Array, dt: float) -> void:
	if list.is_empty() or view == null:
		return
	t += dt
	if not posted and view.post_mat:
		posted = true
		view.post_mat.set_shader_parameter("roof_tex", roofs)
		view.post_mat.set_shader_parameter("map_m", Vector2(map.cw, map.ch))
	var p: Player = view.raid.player
	for h: House in list:
		var near: bool = absf(h.b.get_center().x - view.mid.x) < 60.0 and absf(h.b.get_center().y - view.mid.z) < 60.0
		if not near and h.k >= 1.0:
			continue
		var open := _open(h, p, here)
		if open:
			h.close_at = t + 0.35
		var to := 0.0 if open or t < h.close_at else 1.0
		if h.k == to:
			continue
		h.k = move_toward(h.k, to, dt / FADE)
		for n: Node3D in h.nodes:
			n.visible = h.k > 0.01
			(n as MeshInstance3D).set_instance_shader_parameter("body", Vector4(h.k, 0, 0, 0))
	for l: Array in lamps:
		var o: OmniLight3D = l[0]
		if o.position.distance_squared_to(view.mid) > 900.0:
			o.visible = false
			continue
		var e: float = l[1]
		if l[2] > 0:
			e *= view.power
		if l[2] == 2:
			var q := fmod(t * 0.9 + l[3], 7.0)
			e *= 0.15 if (q > 5.2 and q < 5.35) or (q > 5.5 and q < 5.95) or (q > 6.3 and q < 6.36) else 1.0
		o.light_energy = e
		o.visible = e > 0.02


func _open(h: House, p: Player, here: Array) -> bool:
	for id in here:
		if h.rooms.has(id):
			return true
	if is_instance_valid(p) and h.has(map.cell_of(p.global_position)):
		return true
	var roof := h.cover.size.x > 0.0
	if roof and is_instance_valid(p) and h.cover.grow(1.0).has_point(p.global_position / 16.0):
		return true
	for e in view.shown:
		if not is_instance_valid(e.a) or e.a == p or e.a.dead or e.a.modulate.a < 0.5:
			continue
		if h.has(map.cell_of(e.a.global_position)) or (roof and h.cover.has_point(e.a.global_position / 16.0)):
			if view.raid.is_hub() and e.a.global_position.distance_to(p.global_position) > 130.0:
				continue
			return true
	return false
