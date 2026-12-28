class_name Land3D
extends RefCounted
## What the land of a map looks like, worked out once by the graphics card (shaders/hd/land.glsl) from the terrain, the
## roads and the things that stand on it: heights (ruts, banks, snow), what the ground is made of, what grows there.
## Ground and grass only look it up. height() tells the rest of the view how high the ground lies.

const RES := 8.0             # points per metre
const RIM := 16.0            # m: the land goes on beyond the border
const SQUARE := 8.0          # m: roads and things are sorted into squares of this size

enum {BOX = 1, DOOR, FIRE, HULK, STAND, TREE, SMALL}       # as in land.glsl

var map: MapData
var size := Vector2.ZERO     # of the map, m
var w := 0
var h := 0
var land: Texture2D          # height m, slope to x, slope to z, water
var mats: Texture2D          # earth, mud, gravel, forest floor | town: grey snow, packed, wet, frozen earth
var veg: Texture2D           # moss, density of grass, its length, tone
var hgt := PackedByteArray() # heights as half floats; empty: everything is flat
var gpu := Gpu.new()
var raw: Array = []          # the same as they lie on the card (tests)


func setup(m: MapData, terrain: Image, cover: Image) -> void:
	map = m
	size = m.px_size() / 16.0
	w = int((size.x + RIM * 2.0) * RES)
	h = int((size.y + RIM * 2.0) * RES)
	if not gpu.ok():
		var im := Image.create(1, 1, false, Image.FORMAT_RGBA8)
		im.fill(Color(0, 0, 0, 0))
		land = ImageTexture.create_from_image(im)
		mats = land
		veg = land
		return
	var segs := _segments()
	var things := _things()
	var bins := _bins(segs, things)
	var fences := _fences()
	Gpu.run(_bake.bind(terrain, cover, fences, segs, things, bins))
	RenderingServer.force_sync()


func _bake(terrain: Image, cover: Image, fences: PackedByteArray, segs: PackedFloat32Array, things: PackedFloat32Array, bins: PackedInt32Array) -> void:
	var rd := gpu.rd
	var t := [gpu.texture(w, h, RenderingDevice.DATA_FORMAT_R16G16B16A16_SFLOAT), gpu.texture(w, h, RenderingDevice.DATA_FORMAT_R8G8B8A8_UNORM),
		gpu.texture(w, h, RenderingDevice.DATA_FORMAT_R8G8B8A8_UNORM), gpu.texture(w, h, RenderingDevice.DATA_FORMAT_R16_SFLOAT)]
	var near := gpu.sampler(false, false)
	var smooth := gpu.sampler(true, false)
	var pr := gpu.program("land")
	var binds := gpu.binds(pr[0], [t[0], t[1], t[2], t[3],
		[near, gpu.texture(terrain.get_width(), terrain.get_height(), RenderingDevice.DATA_FORMAT_R8_UNORM, terrain.get_data())],
		[smooth, gpu.texture(cover.get_width(), cover.get_height(), RenderingDevice.DATA_FORMAT_R8G8B8A8_UNORM, cover.get_data())],
		[near, gpu.texture(map.cw, map.ch, RenderingDevice.DATA_FORMAT_R8_UNORM, fences)],
		[gpu.buffer(segs.to_byte_array())], [gpu.buffer(things.to_byte_array())], [gpu.buffer(bins.to_byte_array())]])
	var cl := rd.compute_list_begin()
	rd.compute_list_bind_compute_pipeline(cl, pr[1])
	rd.compute_list_bind_uniform_set(cl, binds, 0)
	for stage in 2:
		var pc := PackedFloat32Array([size.x, size.y, RES, RIM]).to_byte_array()
		pc.append_array(PackedInt32Array([_squares().x, _squares().y, stage, 1 if map.snowy() else (2 if map.cw < 60 else 0)]).to_byte_array())
		rd.compute_list_set_push_constant(cl, pc, pc.size())
		rd.compute_list_dispatch(cl, ceili(w / 8.0), ceili(h / 8.0), 1)
		rd.compute_list_add_barrier(cl)
	rd.compute_list_end()
	hgt = rd.texture_get_data(t[3], 0)
	raw = t
	land = gpu.show(t[0])
	mats = gpu.show(t[1])
	veg = gpu.show(t[2])


func _squares() -> Vector2i:
	return Vector2i(ceili((size.x + RIM * 2.0) / SQUARE), ceili((size.y + RIM * 2.0) / SQUARE))


## Height of the ground at p (m), m.
func height(p: Vector2) -> float:
	if hgt.is_empty():
		return 0.0
	var q := ((p + Vector2(RIM, RIM)) * RES - Vector2(0.5, 0.5)).clamp(Vector2.ZERO, Vector2(w - 1.01, h - 1.01))
	var x := int(q.x)
	var y := int(q.y)
	var i := (y * w + x) * 2
	var j := i + w * 2
	return lerpf(lerpf(hgt.decode_half(i), hgt.decode_half(i + 2), q.x - x), lerpf(hgt.decode_half(j), hgt.decode_half(j + 2), q.x - x), q.y - y)


## Where a whole foot or a small thing comes to rest.
func level(p: Vector2, r := 0.16) -> float:
	if hgt.is_empty():
		return 0.0
	return (height(p) * 2.0 + height(p + Vector2(r, 0)) + height(p - Vector2(r, 0)) + height(p + Vector2(0, r)) + height(p - Vector2(0, r))) / 6.0


# ------------------------------------------------------------------ what the card is told
## Pieces of road: a, b (m) | half width, metres from its beginning, number of the road, half the gauge of the wheels.
func _segments() -> PackedFloat32Array:
	var out := PackedFloat32Array()
	var town := map.snowy()
	var ways: Array = []
	for r in map.roads.size():
		var pts := PackedVector2Array()
		for p: Vector2 in map.roads[r]:
			pts.append(p / 16.0)
		if pts.size() < 2:
			continue
		var half := _half_width(pts, MapData.T.ASPHALT if town else MapData.T.DIRT)
		# beyond the border they go on straight
		for e in [0, pts.size() - 1]:
			var d := (pts[e] - pts[1 if e == 0 else e - 1]).normalized()
			if not Rect2(Vector2.ZERO, size).grow(-2.0).has_point(pts[e]):
				pts[e] += d * 20.0
		if not town:
			pts = _round(_round(pts, 1.7), 0.8)
		var s := 0.0
		for i in pts.size() - 1:
			out.append_array([pts[i].x, pts[i].y, pts[i + 1].x, pts[i + 1].y, half, s, r, 0.76 if town else clampf(half * 0.6, 0.54, 0.74)])
			s += pts[i].distance_to(pts[i + 1])
			ways.append([pts[i], pts[i + 1]])
	if town:
		_footways(out, ways)
	return out


## People come out of the doors and go to the street by the shortest way, if there is one. The gauge of these is below 0:
## how trodden they are.
func _footways(out: PackedFloat32Array, ways: Array) -> void:
	var id := map.roads.size()
	var had := PackedVector2Array()
	for d in _doorways():
		var n := Vector2(d[1])
		var a := Vector2(d[0]) + Vector2(0.5, 0.5)
		var near := false
		for q in had:
			near = near or q.distance_to(a) < 1.6
		if near:
			continue
		had.append(a)
		var b := a + n * 2.2
		var to := Vector2.INF
		for w: Array in ways:
			var q := Geometry2D.get_closest_point_to_segment(b, w[0], w[1])
			if (q - b).dot(n) > -1.0 and q.distance_to(b) < minf(26.0, to.distance_to(b)):
				to = q
		if to == Vector2.INF or not _free(a, b) or not _free(b, to):
			continue
		var pts := _round(PackedVector2Array([a, b, to]), 1.4)
		var s := 0.0
		for i in pts.size() - 1:
			out.append_array([pts[i].x, pts[i].y, pts[i + 1].x, pts[i + 1].y, 0.5, s, id, -0.95])
			s += pts[i].distance_to(pts[i + 1])
		id += 1


func _free(a: Vector2, b: Vector2) -> bool:
	var n := ceili(a.distance_to(b) * 2.0)
	for i in n + 1:
		var c := Vector2i(a.lerp(b, float(i) / maxi(n, 1)).floor())
		if not map.in_bounds(c) or map.wall_at(c) >= 0 or map.inside_at(c) != 0:
			return false
	return true


## Half the width of a road as it was painted on the map (measured along it where it does not cross a yard).
func _half_width(pts: PackedVector2Array, t: int) -> float:
	var l: Array = []
	for i in pts.size() - 1:
		var d := (pts[i + 1] - pts[i]).normalized()
		for k in 6:
			var q := pts[i].lerp(pts[i + 1], (k + 0.5) / 6.0)
			if not Rect2(Vector2.ZERO, size).has_point(q) or map.t_at_px(q * 16.0) != t:
				continue
			var sum := 0.0
			for s in [-1.0, 1.0]:
				var x := 0.0
				while x < 4.0 and map.t_at_px((q + d.orthogonal() * s * x) * 16.0) == t:
					x += 0.125
				sum += x
			l.append(sum * 0.5)
	if l.is_empty():
		return 1.0
	l.sort()
	return clampf(l[l.size() / 4], 0.65, 4.0)


## Cuts the corners of a line, at most `cut` metres before and behind them.
static func _round(pts: PackedVector2Array, cut: float) -> PackedVector2Array:
	var out := PackedVector2Array([pts[0]])
	for i in range(1, pts.size() - 1):
		out.append(pts[i].move_toward(pts[i - 1], minf(cut, pts[i].distance_to(pts[i - 1]) * 0.3)))
		out.append(pts[i].move_toward(pts[i + 1], minf(cut, pts[i].distance_to(pts[i + 1]) * 0.3)))
	out.append(pts[-1])
	return out


## Things that leave their mark on the ground: x, z, half sizes | angle, kind, strength, how far it reaches (m).
func _things() -> PackedFloat32Array:
	var out := PackedFloat32Array()
	var town := map.snowy()
	var add := func(kind: int, p: Vector2, hs: Vector2, ang: float, k: float, reach: float) -> void:
		out.append_array([p.x, p.y, hs.x, hs.y, ang, kind, k, reach])
	for pr in map.props:
		var p: Vector2 = pr.pos / 16.0
		match pr.kind:
			"tree", "baretree":
				if town:
					add.call(TREE, p, Vector2.ZERO, 0.0, 1.0 if pr.kind == "tree" else 0.7, 0.9)
			"campfire":
				add.call(FIRE, p, Vector2.ZERO, 0.0, 1.0, 2.6)
			"facility":
				var r: Rect2i = pr.rect
				add.call(STAND, p, Vector2(r.size) * 0.5 - Vector2(0.4, 0.4), 0.0, 0.9, 1.3)
			"tractor", "mast", "relaybox", "watertower", "crate_static":
				add.call(STAND, p, Vector2(0.4, 0.4), 0.0, 0.7, 1.1)
			"static":
				if pr.sprite in ["car_wreck", "fuel_pump"]:
					add.call(HULK, p, Vector2(1.9, 0.8) if pr.sprite == "car_wreck" else Vector2(0.4, 0.4), 0.0, 1.0, 1.0)
			"model":
				if map.in_room(map.cell_of(pr.pos)):
					continue
				var nf: Array = Models3D.INFO.get(pr.m, [1, 1, 1, ""])
				var hs := Vector2(nf[0], nf[1]) * 0.5
				var ang: float = -float(pr.get("yaw", int(pr.get("rot", 0)) * PI * 0.5))
				if pr.m == "firebarrel":
					add.call(FIRE, p, Vector2.ZERO, 0.0, 1.0, 1.25)
				elif town and pr.m in ["pole", "lamp", "litpole", "flagpole"]:
					add.call(SMALL, p, Vector2(0.06, 0.06), 0.0, 0.8, 0.8)
				elif pr.m in ["duck", "rug", "kettle", "wires", "pole", "lamp", "litpole", "flagpole", "laundry"]:
					continue
				elif nf[0] * nf[1] >= 4:
					add.call(HULK, p, hs - Vector2(0.12, 0.12), ang, 1.0, 1.4)
				else:
					add.call(SMALL if town else STAND, p, hs - Vector2(0.2, 0.2), ang, 1.0 if town else 0.6, 1.0)
	for c in map.containers:
		if not map.in_room(map.cell_of(c.pos)) and c.kind != "car":
			add.call(BOX, c.pos / 16.0, Vector2(0.3, 0.3), 0.0, 1.0, 0.95)
	for e in map.extracts:
		add.call(STAND, e.pos / 16.0, Vector2.ZERO, 0.0, 0.9, 2.4)
	for n in map.npcs:
		if not map.in_room(map.cell_of(n.pos)):
			add.call(STAND, n.pos / 16.0, Vector2.ZERO, 0.0, 1.0, 1.5)
	for d in _doorways():       # a trodden way leads out of every door
		add.call(DOOR, Vector2(d[0]) + Vector2(0.5, 0.5) + Vector2(d[1]) * 1.1, Vector2(1.4, 0.25), Vector2(d[1]).angle(), 1.0, 1.4)
	return out


## [cell outside, direction it looks from the house]
func _doorways() -> Array:
	var out: Array = []
	const D4: Array[Vector2i] = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
	if map.snowy():
		for y in map.ch:
			for x in map.cw:
				var c := Vector2i(x, y)
				if map.inside[y * map.cw + x] == 0 or map.walls[y * map.cw + x] >= 0:
					continue
				for d in D4:
					if map.in_bounds(c + d) and map.inside_at(c + d) == 0 and map.wall_at(c + d) < 0:
						out.append([c + d, d])
		return out
	for rm: Rect2i in map.rooms:
		for y in range(rm.position.y - 1, rm.end.y + 1):
			for x in range(rm.position.x - 1, rm.end.x + 1):
				var c := Vector2i(x, y)
				if rm.has_point(c) or map.wall_at(c) >= 0:
					continue
				for d in D4:
					if rm.has_point(c - d):
						out.append([c + d, d])
	return out


func _fences() -> PackedByteArray:
	var out := PackedByteArray()
	out.resize(map.cw * map.ch)
	for i in map.walls.size():
		if map.walls[i] >= 0:
			out[i] = 255
	for c: Vector2i in map.palisade:
		out[c.y * map.cw + c.x] = 100
	for f in map.fences:
		for c: Vector2i in f.cells:
			if map.in_bounds(c) and out[c.y * map.cw + c.x] == 0:
				out[c.y * map.cw + c.x] = 100
	return out


## For every square: where its list starts, how many pieces of road, how many things; behind them the lists.
func _bins(segs: PackedFloat32Array, things: PackedFloat32Array) -> PackedInt32Array:
	var n := _squares()
	var roads: Array = []
	var stuff: Array = []
	for i in n.x * n.y:
		roads.append([])
		stuff.append([])
	var each := func(into: Array, i: int, a: Vector2, b: Vector2, r: float) -> void:
		var lo := ((a.min(b) - Vector2(r, r) + Vector2(RIM, RIM)) / SQUARE).floor()
		var hi := ((a.max(b) + Vector2(r, r) + Vector2(RIM, RIM)) / SQUARE).floor()
		for y in range(maxi(int(lo.y), 0), mini(int(hi.y), n.y - 1) + 1):
			for x in range(maxi(int(lo.x), 0), mini(int(hi.x), n.x - 1) + 1):
				into[y * n.x + x].append(i)
	for i in segs.size() / 8:
		each.call(roads, i, Vector2(segs[i * 8], segs[i * 8 + 1]), Vector2(segs[i * 8 + 2], segs[i * 8 + 3]), segs[i * 8 + 4] + 3.0)
	for i in things.size() / 8:
		var p := Vector2(things[i * 8], things[i * 8 + 1])
		each.call(stuff, i, p, p, Vector2(things[i * 8 + 2], things[i * 8 + 3]).length() + things[i * 8 + 7] + 1.2)
	var head := PackedInt32Array()
	var lists := PackedInt32Array()
	for i in n.x * n.y:
		head.append_array([n.x * n.y * 3 + lists.size(), roads[i].size(), stuff[i].size()])
		lists.append_array(PackedInt32Array(roads[i]))
		lists.append_array(PackedInt32Array(stuff[i]))
	head.append_array(lists)
	return head
