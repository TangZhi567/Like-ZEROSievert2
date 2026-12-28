class_name LampPlan
extends RefCounted
## Where light comes from on a map when the sun does not give it: posts along the roads, lanterns the wardens hang out,
## lamps at doors, bulbs and candles in rooms, fires in drums, beacons on road blocks. Worked out after the map is made and
## with dice of its own, so the maps stay what they are for every seed. Lamps3D builds the things and makes them burn.
##
## Fills map.lamps: {kind, pos (px), h (m above the floor), yaw (the thing looks along +Z turned by it), on, col, e, r}

enum { DEAD, STEADY, LOOSE, FLAME, BLINK }

const C := MapData.CELL
const WARM := Color(1.0, 0.76, 0.45)
const OIL := Color(1.0, 0.6, 0.27)
const COLD := Color(0.82, 0.93, 1.0)
const AMBER := Color(1.0, 0.56, 0.12)
const GRAVE := Color(1.0, 0.44, 0.2)

## Half the size (px) of things that are larger than the cells they block.
const BIG := {"car_wreck": Vector2(46, 26), "sandbags": Vector2(26, 13), "tractor": Vector2(36, 26), "boxcar": Vector2(62, 27), "watertower": Vector2(40, 40),
	"mast": Vector2(38, 38), "fuel_pump": Vector2(14, 14), "facility": Vector2(40, 34), "bus": Vector2(98, 34), "truck": Vector2(66, 30), "pickup": Vector2(50, 28)}

var m: MapData
var g := RandomNumberGenerator.new()
var hub := false


static func plan(map: MapData, seed_: int, hub_: bool) -> void:
	var q := LampPlan.new()
	q.m = map
	q.hub = hub_
	q.g.seed = hash([seed_, "lamps"])
	if hub_:
		q._camp()
	elif map.snowy():
		q._town()
	else:
		q._forest()


# ------------------------------------------------------------------ helpers
func _put(kind: String, p: Vector2, yaw := 0.0, on := STEADY, o := {}) -> Dictionary:
	var d := {"kind": kind, "pos": p, "h": 0.0, "yaw": yaw, "on": on, "col": WARM, "seed": g.randf() * 100.0}
	d.merge(o, true)
	m.lamps.append(d)
	return d


## A thing that stands in the way: nobody walks through it, and nobody is shut in by it.
func _stand(kind: String, p: Vector2, yaw := 0.0, on := STEADY, o := {}, r := 3.0) -> Dictionary:
	m.set_solid(m.cell_of(p))
	m.props.append({"kind": "post", "pos": p, "r": r})
	return _put(kind, p, yaw, on, o)


func _state(steady: float, loose: float) -> int:
	var r := g.randf()
	return STEADY if r < steady else (LOOSE if r < steady + loose else DEAD)


static func yaw_of(d: Vector2) -> float:
	return atan2(d.x, d.y)


## Is there room for a post at p: nothing solid in the cells around it, no place of people, no other lamp near.
func _room(p: Vector2, away := 6.0, pois := true) -> bool:
	var c := m.cell_of(p)
	if c.x < 3 or c.y < 3 or c.x > m.cw - 4 or c.y > m.ch - 4:
		return false
	for y in [-1, 0, 1]:
		for x in [-1, 0, 1]:
			if m.is_solid(c + Vector2i(x, y)):
				return false
	if m.in_room(c) or m.t_at_px(p) == MapData.T.WATER:
		return false
	if pois:
		for q in m.pois:
			if (q.rect as Rect2i).grow(1).has_point(c):
				return false
	return _alone(p, away)


func _alone(p: Vector2, away: float) -> bool:
	if p.distance_to(m.player_spawn) < 48.0:
		return false
	for e in m.extracts:
		if p.distance_to(e.pos) < 48.0:
			return false
	for l in m.lamps:
		if p.distance_to(l.pos) < away * C:
			return false
	for q in m.enemies:
		if p.distance_to(q.pos) < 14.0:
			return false
	for pr in m.props:
		if absf(pr.pos.x - p.x) > 110.0 or absf(pr.pos.y - p.y) > 60.0:
			continue
		var nm: String = str(pr.get("sprite", pr.get("m", pr.kind))) if not BIG.has(pr.kind) else pr.kind
		if BIG.has(nm):
			var h: Vector2 = BIG[nm]
			if int(pr.get("rot", 0)) % 2 == 1 and nm in ["bus", "truck", "pickup"]:
				h = Vector2(h.y, h.x)
			if absf(pr.pos.x - p.x) < h.x and absf(pr.pos.y - p.y) < h.y:
				return false
	return true


## A free cell near c (cells): nothing in it, people can still get round it.
func _near(c: Vector2, r: int, inside := false) -> Vector2:
	for k in 40:
		var q := Vector2i(int(c.x) + g.randi_range(-r, r), int(c.y) + g.randi_range(-r, r))
		if m.is_solid(q) or m.in_room(q) != inside:
			continue
		var n := 0
		for y in [-1, 0, 1]:
			for x in [-1, 0, 1]:
				n += 1 if m.is_solid(q + Vector2i(x, y)) else 0
		var p := m.cell_center(q)
		if n <= (3 if inside else 1) and _alone(p, 2.0):
			return p
	return Vector2.INF


## Doorways of a building (its outer walls are the border cells of r): [middle px, outwards, a wall cell beside it].
func _doorways(r: Rect2i) -> Array:
	var out: Array = []
	for s in 4:
		var n: Vector2i = [Vector2i(0, -1), Vector2i(0, 1), Vector2i(-1, 0), Vector2i(1, 0)][s]
		var ln := r.size.x if s < 2 else r.size.y
		var run := 0
		for k in ln:
			var c: Vector2i
			match s:
				0: c = Vector2i(r.position.x + k, r.position.y)
				1: c = Vector2i(r.position.x + k, r.end.y - 1)
				2: c = Vector2i(r.position.x, r.position.y + k)
				_: c = Vector2i(r.end.x - 1, r.position.y + k)
			if m.wall_at(c) < 0:
				run += 1
				continue
			if run in [2, 3]:
				var along := Vector2i(1, 0) if s < 2 else Vector2i(0, 1)
				var left := c - along * (run + 1)
				if m.wall_at(left) >= 0 and not m.is_solid(c + n):
					out.append([m.cell_center(c) - Vector2(along) * (run + 1) * 0.5 * C, Vector2(n), c if g.randf() < 0.5 else left])
			run = 0
	return out


## Lamps over the doors of a building.
func _doors(r: Rect2i, n: int, o := {}) -> int:
	var l := _doorways(r)
	var done := 0
	for k in l.size():
		if done >= n:
			break
		var q: Array = l[(k + 1) % l.size()] if l.size() > 1 else l[0]
		var nrm: Vector2 = q[1]
		var d := {"h": 2.02, "col": WARM if g.randf() < 0.7 else COLD, "cell": q[2]}
		d.merge(o, true)
		_put("wall", m.cell_center(q[2]) + nrm * 5.0, yaw_of(nrm), _state(0.6, 0.22) if done == 0 else _state(0.35, 0.25), d)
		done += 1
	return done


## Light in a room that has none yet: a bulb on its wire, a lantern, or the stumps of candles.
func _inside(rm: Rect2i, kinds: Array) -> void:
	for l in m.lights:
		if rm.has_point(m.cell_of(l.pos)):
			return
	var kind: String = kinds[g.randi() % kinds.size()]
	if kind == "bulb":
		for k in 20:
			var c := rm.get_center() + Vector2i(g.randi_range(-1, 1), g.randi_range(-1, 1)) * (1 if k < 10 else 2)
			if m.wall_at(c) < 0 and rm.has_point(c):
				_put("bulb", m.cell_center(c), g.randf() * TAU, _state(0.55, 0.3), {"h": 2.05})
				return
		return
	var p := _near(Vector2(rm.get_center()), maxi(2, mini(rm.size.x, rm.size.y) / 2 - 1), true)
	if p != Vector2.INF:
		_put(kind, p, g.randf() * TAU, FLAME, {"col": OIL})


# ------------------------------------------------------------------ the forest
func _forest() -> void:
	_places()
	_hang()
	for rd: Array in m.roads:
		_road(rd)
	_trees(5)
	_shrines(2)


## Lights the map makers have left in the air out of doors: a post goes up for each.
func _hang() -> void:
	for l in m.lights.duplicate():
		if l.has("h") or (l.color as Color).b < 0.5 or m.in_room(m.cell_of(l.pos)):
			continue
		if m.extracts.any(func(e): return e.pos.distance_to(l.pos) < 40.0):
			continue
		m.lights.erase(l)
		var p := _near(l.pos / C, 3)
		if p != Vector2.INF and _alone(p, 7.0):
			_stand("post", p, yaw_of(l.pos - p) if p.distance_to(l.pos) > 4.0 else yaw_of(Vector2(0.4, 1)), LOOSE if l.get("flicker", false) and g.randf() < 0.5 else STEADY, {"col": l.color})


func _road(rd: Array) -> void:
	var left := g.randf_range(5.0, 12.0) * C
	var side := 1.0 if g.randf() < 0.5 else -1.0
	for i in rd.size() - 1:
		var a: Vector2 = rd[i]
		var b: Vector2 = rd[i + 1]
		var ln := a.distance_to(b)
		var d := (b - a) / maxf(ln, 1.0)
		while left < ln:
			for t in 5:         # a little further on if there is no room
				if _roadside(a + d * (left + t * 22.0), d, side if t % 2 == 0 else -side):
					break
			left += g.randf_range(14.0, 22.0) * C
			if g.randf() < 0.75:
				side = -side
		left -= ln


func _roadside(p: Vector2, d: Vector2, side: float) -> bool:
	var n := d.orthogonal() * side
	var q := p
	for k in 18:
		q += n * 4.0
		if not (m.t_at_px(q) in [MapData.T.DIRT, MapData.T.ASPHALT, MapData.T.CONCRETE]):
			break
	q += n * 8.0
	if q.distance_to(p) > 72.0 or not _room(q, 8.0):
		return false
	var r := g.randf()
	if r < 0.4:
		_stand("post", q, yaw_of(-n), _state(0.6, 0.22))
	elif r < 0.55:
		_stand("solar", q, yaw_of(-n), _state(0.6, 0.15), {"col": COLD}, 2.0)
	else:
		_put("hook", q, yaw_of(-n) + g.randf_range(-0.5, 0.5), FLAME if g.randf() < 0.9 else DEAD, {"col": OIL})
	return true


## Lanterns on nails in trunks beside the road.
func _trees(n: int) -> void:
	var l: Array = []
	for pr in m.props:
		if pr.kind == "tree" and pr.size >= 1 and not pr.get("outside", false):
			var best := INF
			var to := Vector2.ZERO
			for rd: Array in m.roads:
				for i in rd.size() - 1:
					var q := Geometry2D.get_closest_point_to_segment(pr.pos, rd[i], rd[i + 1])
					if q.distance_to(pr.pos) < best:
						best = q.distance_to(pr.pos)
						to = q
			if best < 62.0:
				l.append([pr.pos, (to - pr.pos).normalized()])
	for k in n * 6:
		if l.is_empty() or n <= 0:
			return
		var q: Array = l.pop_at(g.randi() % l.size())
		if _alone(q[0], 9.0):
			_put("nail", q[0] + q[1] * 5.0, yaw_of(q[1]), FLAME, {"col": OIL, "h": 1.5})
			n -= 1


## Somebody fell here, and somebody still comes by to light a candle.
func _shrines(n: int) -> void:
	for k in 60:
		if n <= 0 or m.roads.is_empty():
			return
		var rd: Array = m.roads[g.randi() % m.roads.size()]
		var i := g.randi_range(0, rd.size() - 2)
		var d: Vector2 = (rd[i + 1] - rd[i]).normalized()
		var s := 1.0 if g.randf() < 0.5 else -1.0
		var p: Vector2 = (rd[i] as Vector2).lerp(rd[i + 1], g.randf()) + d.orthogonal() * s * g.randf_range(46.0, 60.0)
		if _room(p, 9.0):
			_stand("shrine", p, yaw_of(-d.orthogonal() * s), FLAME, {"col": GRAVE}, 3.0)
			n -= 1


func _places() -> void:
	for q in m.pois:
		var r: Rect2i = q.rect
		var c := Vector2(r.get_center())
		match q.name:
			"营地":
				_drum(c + Vector2(-3, 2))
				_lantern(c + Vector2(2, 2), 2)
			"检查站":
				# work lights behind the sandbags, beacons on them, a drum to warm the hands
				for s in [-1, 1]:
					var p := _near(c + Vector2(s * 4, s), 1)
					if p != Vector2.INF:
						_stand("tripod", p, yaw_of(Vector2(s, 0.2)), _state(0.8, 0.2), {"col": Color(1.0, 0.9, 0.72)}, 4.0)
				for pr in m.props:
					if pr.kind == "static" and pr.sprite == "sandbags" and r.has_point(m.cell_of(pr.pos)) and g.randf() < 0.6:
						_put("beacon", pr.pos + Vector2(g.randf_range(-9, 9), -1), g.randf() * TAU, BLINK, {"col": AMBER, "h": 0.6})
				_drum(c + Vector2(2, -2))
			"加油站":
				var p := _near(Vector2(r.position) + Vector2(12, 2), 2)
				if p != Vector2.INF:
					_stand("post", p, yaw_of(Vector2(0, 1)), LOOSE, {"col": COLD})
			"货运站":
				for x in [r.position.x + 5, r.position.x + 14, r.end.x - 5]:
					var p := _near(Vector2(x, r.position.y + 10), 1)
					if p != Vector2.INF:
						_stand("post", p, yaw_of(Vector2(1 if g.randf() < 0.5 else -1, 0)), _state(0.7, 0.3))
				for y in [7, 12]:
					var p := Vector2((r.end.x - 0.6) * C, (r.position.y + y - 0.5) * C)
					if not m.is_solid(m.cell_of(p)):
						_put("signal", p, yaw_of(Vector2(1, 0)), STEADY, {"col": Color(1.0, 0.16, 0.1) if y == 7 else Color(0.5, 0.7, 1.0)})
				_drum(Vector2(r.position) + Vector2(12, 4))
			"锯木厂":
				var p := _near(Vector2(r.position) + Vector2(17, r.size.y / 2), 3)
				if p != Vector2.INF:
					_stand("post", p, yaw_of(Vector2(-1, 0)), _state(0.7, 0.3))
				_lantern(Vector2(r.position) + Vector2(16, r.size.y - 4), 3)
			"农场":
				var p := _near(Vector2(r.position) + Vector2(10, 7), 2)
				if p != Vector2.INF:
					_stand("post", p, yaw_of(Vector2(-0.4, 1)), _state(0.7, 0.3))
				_lantern(Vector2(r.position) + Vector2(10, 11), 3)
			"中继站":
				var p := _near(Vector2(r.end.x - 7, r.position.y + 6), 2)
				if p != Vector2.INF:
					_stand("tripod", p, yaw_of(Vector2(r.end.x - 3.5, r.position.y + 3) * C - p), STEADY, {"col": COLD}, 4.0)
			"哨站":
				_drum(Vector2(r.position) + Vector2(r.size.x / 2, r.size.y + 1))
		for rm: Rect2i in m.rooms:
			if not r.encloses(rm):
				continue
			var b := rm.grow(1)
			if b.size.x < 5 or b.size.y < 5:
				continue
			match q.name:
				"废墟":
					_inside(rm, ["candles", "lantern"])
				"木屋":
					_doors(b, 1)
					_inside(rm, ["lantern", "candles", "bulb"])
				_:
					_doors(b, 2)
					_inside(rm, ["bulb", "bulb", "lantern"])


func _drum(c: Vector2) -> void:
	var p := _near(c, 2)
	if p != Vector2.INF:
		_stand("drum", p, g.randf() * TAU, FLAME, {"col": Color(1.0, 0.56, 0.24)}, 5.0)


func _lantern(c: Vector2, r: int) -> void:
	var p := _near(c, r)
	if p != Vector2.INF:
		_put("lantern", p, g.randf() * TAU, FLAME, {"col": OIL})


# ------------------------------------------------------------------ the town
## The mains are dead until the breakers are in; what burns before that runs on batteries, oil or wood.
func _town() -> void:
	# beacons on the road blocks, some of them still blink
	for pr in m.props.duplicate():
		if pr.kind == "model" and pr.m in ["barrier", "hedgehog"] and g.randf() < 0.45 and _alone(pr.pos, 3.0):
			_put("beacon", pr.pos, g.randf() * TAU, BLINK if g.randf() < 0.75 else DEAD, {"col": AMBER, "h": 0.94 if pr.m == "barrier" else 0.0})
	# traffic lights: without the mains they blink amber on their batteries, as long as those last
	for p: Vector2 in _crossings():
		for k in 2:                  # (the two corners whose lights look towards the camera)
			var d: Vector2 = [Vector2(-1, -1), Vector2(1, -1)][k]
			for far in [4.0, 5.0, 6.0]:
				var q: Vector2 = p + d * float(far) * C
				if _room(q, 3.0, false):
					_stand("traffic", q, yaw_of(Vector2(1, 0.25)) if k == 0 else yaw_of(Vector2(0.25, 1)), BLINK if g.randf() < 0.75 else DEAD, {"col": AMBER}, 3.0)
					break
	# lamps with a panel of their own between the dead ones: somebody has put them up since
	var n := 0
	var posts: Array = m.props.filter(func(pr): return pr.kind == "model" and pr.m == "lamp")
	for k in posts.size() * 3:
		if n >= 9 or posts.is_empty():
			break
		var pr: Dictionary = posts[g.randi() % posts.size()]
		var d: Vector2 = [Vector2(0, 1), Vector2(1, 0), Vector2(0, -1), Vector2(-1, 0)][int(pr.get("rot", 0)) % 4]
		var p: Vector2 = pr.pos + d.orthogonal() * (1.0 if g.randf() < 0.5 else -1.0) * g.randf_range(4.0, 6.0) * C
		if _room(p, 22.0, false):
			_stand("solar", p, yaw_of(d), _state(0.75, 0.25), {"col": COLD}, 2.0)
			n += 1
	# lamps over the doors: they wait for the mains too, only a few have a battery
	for q in m.pois:
		var r: Rect2i = q.rect
		if r.size.x > 60 or q.name in ["公园", "镇广场", "发射塔"]:
			continue
		for k in _doors(r, 3 if r.size.x > 24 else 2):
			var d: Dictionary = m.lamps[m.lamps.size() - 1 - k]
			if d.on == DEAD:
				d.on = LOOSE
			if g.randf() < 0.78:
				d["power"] = true
	# drums with fire where people hang about
	var groups := {}
	for e in m.enemies:
		groups.get_or_add(e.get("group", -1), []).append(e.pos)
	for k in groups:
		if groups[k].size() < 2 or g.randf() < 0.4:
			continue
		var mid := Vector2.ZERO
		for p in groups[k]:
			mid += p / groups[k].size()
		if not m.in_room(m.cell_of(mid)):
			_drum(mid / C)
	# somebody has been in the houses: candles and lanterns on the floor
	n = 0
	for k in 400:
		if n >= 16:
			break
		var c := Vector2i(g.randi_range(4, m.cw - 5), g.randi_range(42, m.ch - 5))
		if m.inside_at(c) != 1 or m.is_solid(c):
			continue
		var p := m.cell_center(c)
		var dark := _alone(p, 9.0)
		for l in m.lights:
			if not l.get("power", false) and p.distance_to(l.pos) < 110.0:
				dark = false
		if dark:
			_put("candles" if g.randf() < 0.6 else "lantern", p, g.randf() * TAU, FLAME, {"col": OIL})
			n += 1


## Where streets cross (px): streets run along the axes.
func _crossings() -> Array:
	var out: Array = []
	var flat_: Array = []
	var steep: Array = []
	for rd: Array in m.roads:
		for i in rd.size() - 1:
			var a: Vector2 = rd[i]
			var b: Vector2 = rd[i + 1]
			if absf(a.y - b.y) < 1.0:
				flat_.append([minf(a.x, b.x), maxf(a.x, b.x), a.y])
			elif absf(a.x - b.x) < 1.0:
				steep.append([minf(a.y, b.y), maxf(a.y, b.y), a.x])
	for f in flat_:
		for s in steep:
			if s[2] > f[0] - 8.0 and s[2] < f[1] + 8.0 and f[2] > s[0] - 8.0 and f[2] < s[1] + 8.0:
				var p := Vector2(s[2], f[2])
				if not out.any(func(q): return q.distance_to(p) < 40.0):
					out.append(p)
	return out


# ------------------------------------------------------------------ the wardens' camp
func _camp() -> void:
	for q in [["hook", 22.3, 27.0, 0.6], ["hook", 26.2, 22.6, -0.7], ["hook", 13.6, 15.4, 0.4], ["hook", 34.4, 18.4, -0.4], ["hook", 18.6, 22.3, 1.8],
		["lantern", 27.4, 17.6, 0.0], ["lantern", 38.6, 24.6, 0.0], ["lantern", 20.6, 13.0, 0.0]]:
		_put(q[0], Vector2(q[1], q[2]) * C, q[3], FLAME, {"col": OIL})
	for q in [[Vector2i(10, 12), Vector2(0, 1)], [Vector2i(34, 12), Vector2(0, 1)], [Vector2i(15, 20), Vector2(1, 0)]]:
		_put("wall", m.cell_center(q[0]) + (q[1] as Vector2) * 5.0, yaw_of(q[1]), STEADY, {"h": 2.02, "col": WARM, "cell": q[0]})
	for rm: Rect2i in m.rooms:
		_inside(rm, ["bulb"])
