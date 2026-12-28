class_name Snow3D
extends RefCounted
## The snow remembers: every step of everybody, every body that fell, every blast is pressed into it and stays for the
## whole raid. What lies round the camera is kept as a picture on the graphics card (shaders/hd/prints.glsl) from which
## snow.gdshader makes hollows with depth, rims and shadow; everything is in a list too, sorted into squares of 2 m,
## from which the picture is drawn again when the camera comes back.
##
## Places in the lists and in the picture are turned by 45 degrees like the camera: turned().

const TILE := 2.0                # m
const TILES := Vector2i(20, 14)  # the picture: 40 x 28 m; the camera sees 36.5 x 23
const PRESS := 0.74              # share of the snow's height a boot goes down
const BOOT := 1.24               # the hole is wider than the sole: snow breaks off round it
const SOFT := 8.0                # texels per m of the picture the net of the ground looks at
const MOST := 160000             # marks in the lists; then the squares farthest away are forgotten (32 bytes each)
const MOST_HERE := 700           # marks in one square: a path trodden by so many does not change any more
const AT_ONCE := 5               # squares drawn in one frame
const STRIDE := 0.76             # m between the steps of somebody nobody sees
const EACH := 10                 # of those, how many are looked at in one frame

enum {LEFT, RIGHT, PAW, BODY, BLAST}        # as in prints.glsl

var scenery: Scenery3D
var land: Land3D
var map: MapData
var res := 64.0                  # texels per m
var trace: Texture2D
var soft: Texture2D
var gpu: Gpu
var prog: Array = []
var binds: RID
var buf: RID
var pics: Array = []             # the two pictures as they lie on the card
var cap := 0                     # marks the buffer holds
var squares := {}                # Vector2i -> PackedFloat32Array, 8 numbers a mark
var total := 0
var steps_n := 0                 # steps made so far (tests)
var from := Vector2i(1 << 20, 0) # first square in the picture
var todo: Array[Vector2i] = []   # squares that have to be drawn again
var jobs: Array = []             # [from, size, first, n, stage] for the card, this frame
var marks := PackedFloat32Array()
var kicked: Array = []           # snow thrown up by running feet: [place, direction m/s, how much] (Fx3D takes them)
var next := 0


static func turned(p: Vector2) -> Vector2:
	return Vector2(p.x - p.y, p.x + p.y) * 0.70711


func setup(s: Scenery3D) -> void:
	scenery = s
	land = s.land
	map = s.map
	if not land.hgt.is_empty():
		_old_trails()


static func size_m() -> Vector2:
	return Vector2(TILES) * TILE


## The picture is as sharp as the quality of the graphics allows.
func set_quality(q: int) -> void:
	if land.hgt.is_empty():
		return
	res = [32.0, 48.0, 64.0][q]
	gpu = Gpu.new()
	cap = 4096
	Gpu.run(_make)
	RenderingServer.force_sync()
	from = Vector2i(1 << 20, 0)
	todo.clear()
	jobs = []
	marks = PackedFloat32Array()
	var m := scenery.ground_mat
	m.set_shader_parameter("trace", trace)
	m.set_shader_parameter("trace_soft", soft)
	m.set_shader_parameter("trace_m", size_m())
	m.set_shader_parameter("trace_res", res)
	m.set_shader_parameter("press", PRESS)
	m.set_shader_parameter("steps", [0, 7, 11][q])


func _make() -> void:
	prog = gpu.program("prints")
	var n := Vector2i(size_m() * res)
	var s := Vector2i(size_m() * SOFT)
	pics = [gpu.texture(n.x, n.y, RenderingDevice.DATA_FORMAT_R8G8_UNORM), gpu.texture(s.x, s.y, RenderingDevice.DATA_FORMAT_R8_UNORM)]
	_room(cap)
	trace = gpu.show(pics[0])
	soft = gpu.show(pics[1])


func _room(n: int) -> void:
	cap = n
	var zero := PackedByteArray()
	zero.resize(cap * 32)
	buf = gpu.buffer(zero)
	binds = gpu.binds(prog[0], [pics[0], pics[1], [buf]])


# ------------------------------------------------------------------ marks
## a, b: two places (m, turned), or a place and an angle; size: m, or times the usual; k: how deep (0..1); reach: how far
## it goes from there. keep: it stays; otherwise only until the camera has been somewhere else.
func _mark(kind: int, a: Vector2, b: Vector2, size: float, k: float, reach: float, keep := true) -> void:
	var m := [a.x, a.y, b.x, b.y, kind, size, k, 0.0]
	var lo := (a.min(b) if kind == BODY else a) - Vector2(reach, reach)
	var hi := (a.max(b) if kind == BODY else a) + Vector2(reach, reach)
	if keep:
		var t0 := Vector2i((lo / TILE).floor())
		var t1 := Vector2i((hi / TILE).floor())
		for y in range(t0.y, t1.y + 1):
			for x in range(t0.x, t1.x + 1):
				var l: PackedFloat32Array = squares.get(Vector2i(x, y), PackedFloat32Array())
				if l.size() >= MOST_HERE * 8:
					l = l.slice(MOST_HERE * 2)
					total -= MOST_HERE / 4
				l.append_array(m)
				squares[Vector2i(x, y)] = l
				total += 1
		if total > MOST:
			_forget((lo + hi) * 0.5)
	if gpu and from.x < 1 << 19:
		# straight into the picture, as far as it reaches there
		var px := int(TILE * res)
		var r := Rect2i(Vector2i((lo * res).floor()), Vector2i(((hi - lo) * res).ceil()) + Vector2i.ONE).intersection(Rect2i(from * px, TILES * px))
		if r.size.x > 0 and r.size.y > 0:
			jobs.append([r.position, r.size, marks.size() / 8, 1, 0])
			marks.append_array(m)


## Too many: those farthest from here go first.
func _forget(here: Vector2) -> void:
	var c := here / TILE
	var l := squares.keys()
	l.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return c.distance_squared_to(a) > c.distance_squared_to(b))
	for t: Vector2i in l:
		total -= (squares[t] as PackedFloat32Array).size() / 8
		squares.erase(t)
		if total < MOST * 9 / 10:
			break


func on_snow(p: Vector2) -> bool:
	return map.inside_at(Vector2i(p.floor())) == 0 and land.height(p) > 0.006


## A boot (or a paw) comes down at p (m), its toes along `ang` (map angle).
func step(p: Vector2, ang: float, left: bool, paw := false, size := 1.0, k := 1.0) -> void:
	if not on_snow(p):
		return
	steps_n += 1
	_mark(PAW if paw else (LEFT if left else RIGHT), turned(p), Vector2(ang + PI * 0.25, 0), size * BOOT, k, (0.15 if paw else 0.43) * size * BOOT)


func body(a: Vector2, b: Vector2, r: float, k := 1.0, keep := true) -> void:
	if on_snow((a + b) * 0.5):
		_mark(BODY, turned(a), turned(b), r, k, r + 0.2, keep)


func blast(p: Vector2, r: float) -> void:
	if on_snow(p):
		_mark(BLAST, turned(p), Vector2.ZERO, r, 1.0, r * 1.5 + 0.4)


# ------------------------------------------------------------------ who leaves them
## Everybody's feet: as they are drawn, and where nobody looks from the way they went.
func walk(v: View3D, dt: float) -> void:
	for e in v.shown:
		var r: Node3D = e.rig
		if r == null or not is_instance_valid(e.a):
			continue
		if e.has("gun") and e.gun_t >= 2.0 and not e.has("gun_lain"):          # the gun that fell out of his hands
			e.gun_lain = true
			var g: Transform3D = e.gun_to
			var a3 := g * Vector3(0, 0, -0.24)
			var b3 := g * Vector3(0, 0, 0.50)
			body(Vector2(a3.x, a3.z), Vector2(b3.x, b3.z), 0.035, 0.55)
		if r.dead:
			_fallen(e, r, dt)
		elif r.visible:
			_feet(e, r)
	var n := v.actors.size()
	for i in mini(EACH, n):
		next = (next + 1) % n
		var e: Dictionary = v.actors[next]
		if e.rig == null or not is_instance_valid(e.a) or e.rig.visible or (e.a as Actor).dead:
			continue
		var p: Vector2 = (e.a as Actor).global_position / View3D.PXM
		var was: Vector2 = e.get("trod", p)
		var d := p - was
		if not e.has("trod") or d.length() > 4.0:          # (he has been put somewhere else)
			e.trod = p
		elif d.length() >= STRIDE:
			e.trod = p
			e.left = not e.get("left", false)
			var paw: bool = (e.a as Actor).paws()
			step(p + d.normalized().orthogonal() * (0.10 if e.left else -0.10) * (0.8 if paw else 1.0), d.angle(), e.left, paw, _size(e.a), 0.95)


func _size(a: Actor) -> float:
	return 1.5 if a is Mutant and a.kind == "brute" else 1.0


func _feet(e: Dictionary, r: Node3D) -> void:
	var a: Actor = e.a
	e.trod = a.global_position / View3D.PXM
	var paw: bool = r is Beast3D
	var size := _size(a)
	if r.stepped and r.foot_w != e.get("foot", Vector3.ZERO):      # (in a crowd a rig rests every other frame)
		e.foot = r.foot_w
		e.left = r.ph < 0.5
		var yaw: float = r.yaw if paw else r.leg_yaw
		var f := Vector2(sin(yaw), cos(yaw))
		var q := Vector2(r.foot_w.x, r.foot_w.z)
		step(q + f * (0.0 if paw else 0.045 * size), f.angle(), e.left, paw, size, 1.0 if r.spd > 1.2 else 0.9)
		a.foot_down(r.spd)
		if r.spd > 3.2 and on_snow(q):
			kicked.append([Vector3(q.x, land.height(q), q.y), a.velocity / View3D.PXM, clampf((r.spd - 2.6) / 3.4, 0.2, 1.2) * (0.6 if paw else size)])
		e.stood = null
	elif r.spd < 0.12 and not paw and not r._pose.is_empty() and r._pose[Rig3D.P.FOOT_L] != null and r.sit < 0.5:
		# standing, or turning on the spot: where the boots are now
		var l: Array = e.get("stood") if e.get("stood") else [Vector2.INF, Vector2.INF]
		for i in 2:
			var o: Vector3 = r._pose[Rig3D.P.FOOT_L if i == 0 else Rig3D.P.FOOT_R]
			if o.y > 0.08 * r.big + 0.025:
				continue
			var w: Vector3 = r.global_transform * o
			var q := Vector2(w.x, w.z)
			if q.distance_squared_to(l[i]) > 0.005:
				l[i] = q
				var f := Vector2(sin(r.leg_yaw), cos(r.leg_yaw))
				step(q + f * 0.045 * size, f.angle() - (0.14 if i == 0 else -0.14), i == 0, false, size, 0.9)
		e.stood = l


## Somebody falls: what is down already presses a hollow, and what stays when he lies still is kept.
const MAN := [[0, 1, 0.17], [1, 2, 0.13], [3, 4, 0.07], [4, 5, 0.06], [6, 7, 0.07], [7, 8, 0.06], [9, 10, 0.095], [10, 11, 0.08], [12, 13, 0.095], [13, 14, 0.08]]
const DOG := [[4, 5, 0.16], [5, 8, 0.09], [0, 2, 0.09], [1, 3, 0.09], [2, 9, 0.04], [9, 10, 0.035], [3, 11, 0.04], [11, 12, 0.035], [0, 13, 0.04], [13, 14, 0.035], [1, 15, 0.04], [15, 16, 0.035]]


func _fallen(e: Dictionary, r: Node3D, dt: float) -> void:
	if e.get("lain", 0) == 2 or r.rp.size() < 15:
		return
	e.lie_t = e.get("lie_t", 0.0) + dt
	var still: bool = r.still
	if not still and (e.lie_t < 0.12 or r.hurry > 0):
		return
	e.lie_t = 0.0
	if not e.has("lain"):
		e.lain = 1
		if not still and on_snow(Vector2(r.rp[0].x, r.rp[0].z)):
			kicked.append([Vector3(r.rp[1].x, land.height(Vector2(r.rp[1].x, r.rp[1].z)), r.rp[1].z), Vector2.ZERO, 2.2])
			Sfx.play("fall_snow", (e.a as Actor).global_position, -7.0 if r is Rig3D else -12.0, 0.1)
	var big: float = r.big if r is Rig3D else 1.0
	for q in (DOG if r is Beast3D else MAN):
		var a: Vector3 = r.rp[q[0]]
		var b: Vector3 = r.rp[q[1]]
		var rad: float = q[2] * big
		if still or minf(a.y, b.y) < rad + 0.08:
			body(Vector2(a.x, a.z), Vector2(b.x, b.z), rad, 1.0 if still else clampf(1.3 - maxf(a.y, b.y) * 1.6, 0.2, 0.9), still)
	if still:
		e.lain = 2


## Ways people have gone before the raid: half snowed in, from the doors to whatever they went to see.
func _old_trails() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(map.zone_name) + int(Game.raid_seed) * 7 + 5
	var ends := PackedVector2Array()           # what people went to see
	for c in map.containers:
		if map.inside_at(map.cell_of(c.pos)) == 0:
			ends.append(c.pos / 16.0)
	for d in land._doorways():
		ends.append(Vector2(d[0]) + Vector2(0.5, 0.5) + Vector2(d[1]) * 0.8)
	var made := 0
	for tries in 900:
		if made >= 64 or ends.size() < 2:
			break
		var a := ends[rng.randi() % ends.size()]
		var b := ends[rng.randi() % ends.size()]
		var ln := a.distance_to(b)
		if ln < 4.0 or ln > 40.0:
			continue
		var pts := PackedVector2Array([a, b])
		if tries % 3 > 0:                      # round a corner
			pts.insert(1, a.lerp(b, rng.randf_range(0.25, 0.75)) + (b - a).orthogonal() * rng.randf_range(0.15, 0.7) * (1.0 if rng.randf() < 0.5 else -1.0))
		pts = Land3D._round(Land3D._round(pts, 4.0), 2.0)
		if _tread(pts, rng, rng.randf_range(0.32, 0.72)):
			made += 1
	# and of the animals of the night, who went wherever they liked
	for i in 14:
		var p := Vector2(rng.randf() * map.cw, rng.randf() * map.ch)
		var w := rng.randf() * TAU
		var pts := PackedVector2Array()
		for k in 60:
			if not _free(p):
				break
			pts.append(p)
			w += rng.randf_range(-0.16, 0.16)
			p += Vector2.from_angle(w) * 0.8
		if pts.size() > 9:
			_tread(pts, rng, rng.randf_range(0.5, 0.8), true)


func _free(p: Vector2) -> bool:
	var c := Vector2i(p.floor())
	return map.in_bounds(c) and not map.is_solid(c) and map.wall_at(c) < 0 and map.inside_at(c) == 0


## Somebody went along this line, if nothing stood in his way.
func _tread(pts: PackedVector2Array, rng: RandomNumberGenerator, k: float, paw := false) -> bool:
	var each := 0.34 if paw else 0.72
	var l: Array = []
	var left := 0.0
	var bow := rng.randf() * TAU
	var s := 0.0
	for i in pts.size() - 1:
		var d := pts[i].distance_to(pts[i + 1])
		if d < 0.01:
			continue
		var f := (pts[i + 1] - pts[i]) / d
		while left < d:
			var q := pts[i] + f * left
			if not _free(q):
				return false
			l.append([q + f.orthogonal() * (0.0 if paw else 0.22 * sin(s * 0.8 + bow)), f.angle()])
			left += each
			s += each
		left -= d
	var big := rng.randf_range(0.8, 1.1) if paw else 1.0
	for i in l.size():
		var f := Vector2.from_angle(l[i][1])
		step(l[i][0] + f.orthogonal() * (0.10 if i % 2 == 0 else -0.10) * (0.55 if paw else 1.0) + Vector2(rng.randf_range(-0.04, 0.04), rng.randf_range(-0.04, 0.04)),
			l[i][1] + rng.randf_range(-0.12, 0.12), i % 2 == 0, paw, big, k * rng.randf_range(0.8, 1.1))
	return not l.is_empty()


# ------------------------------------------------------------------ the picture follows the camera
func follow(mid: Vector2) -> void:
	if gpu == null:
		return
	var c := turned(mid) + Vector2(0, -2.6)            # the camera sees farther up the picture
	var f := Vector2i((c / TILE - Vector2(TILES) * 0.5).round())
	if f != from:
		var was := Rect2i(from, TILES)
		for y in TILES.y:
			for x in TILES.x:
				if not was.has_point(f + Vector2i(x, y)):
					todo.append(f + Vector2i(x, y))
		from = f
	var now := Rect2i(from, TILES)
	var n := 0
	var most := AT_ONCE if todo.size() < 70 else 1000           # somewhere else all of a sudden: everything at once
	while not todo.is_empty() and n < most:
		var t: Vector2i = todo.pop_back()
		if not now.has_point(t):
			continue
		var l: PackedFloat32Array = squares.get(t, PackedFloat32Array())
		var px := int(TILE * res)
		jobs.append([t * px, Vector2i(px, px), marks.size() / 8, l.size() / 8, 2])
		marks.append_array(l)
		n += 1
	if not jobs.is_empty():
		Gpu.run(_draw.bind(jobs, marks.to_byte_array()))
		jobs = []
		marks = PackedFloat32Array()


func _draw(list: Array, data: PackedByteArray) -> void:
	var rd := gpu.rd
	if data.size() > cap * 32:
		_room(data.size() / 32 * 2)            # a place where very many have walked
	if not data.is_empty():
		rd.buffer_update(buf, 0, data.size(), data)
	var cl := rd.compute_list_begin()
	rd.compute_list_bind_compute_pipeline(cl, prog[1])
	rd.compute_list_bind_uniform_set(cl, binds, 0)
	var k := int(res / SOFT)
	for mean in [false, true]:
		for j in list:
			var a: Vector2i = j[0]
			var s: Vector2i = j[1]
			if mean:
				var e := Vector2i((Vector2(a + s) / k).ceil())
				a = Vector2i((Vector2(a) / k).floor())
				s = e - a
			var pc := PackedInt32Array([a.x, a.y, s.x, s.y, j[2], j[3], 1 if mean else j[4]]).to_byte_array()
			pc.append_array(PackedFloat32Array([res]).to_byte_array())
			rd.compute_list_set_push_constant(cl, pc, pc.size())
			rd.compute_list_dispatch(cl, ceili(s.x / 8.0), ceili(s.y / 8.0), 1)
			if not mean and j[4] == 0:
				rd.compute_list_add_barrier(cl)         # two of them may touch
		rd.compute_list_add_barrier(cl)
	rd.compute_list_end()
