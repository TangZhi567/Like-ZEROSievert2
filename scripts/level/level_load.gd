class_name LevelLoad
extends RefCounted
## From a level scene (Level) to the MapData of one raid. Houses, trees and things stand where the scene has them;
## what lies in the boxes, who walks about and which of the ways in and out are open today is rolled with the raid's seed.

const DIR := "res://levels/"
const PX := 16.0


static var swap := {}               # tests: name -> another file


static func path(name_: String) -> String:
	return swap.get(name_, DIR + name_ + ".scn")


static func has(name_: String) -> bool:
	return ResourceLoader.exists(path(name_))


## must: what the work in hand needs (Story.must).
static func raid(name_: String, seed_: int, must := []) -> MapData:
	var m := read(name_)
	_roll(m, seed_, must)
	return m


## The level as it lies in its file. m.level keeps what is baked for the 3D view (Scenery3D, Walls3D ... take it from there).
static func read(name_: String) -> MapData:
	var lv: Level = (load(path(name_)) as PackedScene).instantiate()
	var m := lv.cells()
	m.level = lv
	for h: LevelHouse in lv.houses():
		lv.built.append({"rect": h.rect(), "cover": h.cover(), "lamps": h.lamps()})
	var free := Node3D.new()
	lv.add_child(free)
	for it: LevelItem in lv.items():
		var up := it.get_parent()
		if up is LevelHouse:
			var s: Vector2i = up.shift()
			it.transform = Transform3D(Basis.IDENTITY, up.数据.origin + Vector3(s.x, 0, s.y)) * it.transform
		up.remove_child(it)
		for c in it.get_children():
			if c.has_meta("kind"):             # posters on it
				it.remove_child(c)
				c.owner = null
				c.transform = it.transform * c.transform
				free.add_child(c)
		_item(m, it)
		it.free()
	return m


static func _item(m: MapData, it: LevelItem) -> void:
	var d: Dictionary = it.数据.duplicate(true)
	var p := Vector2(it.position.x, it.position.z) * PX
	var turn := wrapf(it.rotation.y - it.原朝向, -PI, PI)
	d["pos"] = p
	if it.类别 == "props":
		if absf(turn) > 0.02:
			_turn(d, turn)
	if d.has("look"):
		d["look"] = [d.look[0], d.look[1], it.transform]
	if it.类别 == "lamps":
		d["yaw"] = it.rotation.y
	var c := m.cell_of(p)
	var q := posmod(roundi(turn / (PI * 0.5)), 4)
	for b: Vector2i in it.占地:
		for k in q:
			b = Vector2i(b.y, -b.x)
		m.set_solid(c + b)
	if d.has("box"):               # something to search: the cupboard itself, the boot of a car
		var b: Dictionary = d.box
		d.erase("box")
		b["pos"] = p + (b.off as Vector2).rotated(-turn)
		m.containers.append(b)
	if d.has("post"):              # a lamp on a post
		m.props.append({"kind": "post", "pos": p, "r": d.post})
	match it.类别:
		"places":
			m.places[d.name] = p
		"starts":
			m.starts.append(p)
		"exits":
			m.exits.append(d)
		"pois":
			var s := Vector2(d.size)
			m.pois.append({"name": d.name, "rect": Rect2i(Vector2i((p / PX - s * 0.5).round()), d.size)})
		_:
			(m.get(it.类别) as Array).append(d)


## Somebody turned it in the editor.
static func _turn(d: Dictionary, a: float) -> void:
	match str(d.kind):
		"model":
			var yaw: float = float(d.get("yaw", int(d.rot) * PI * 0.5)) + a
			var r := posmod(roundi(yaw / (PI * 0.5)), 4)
			if r % 2 != int(d.rot) % 2:
				d["size"] = Vector2i(d.size.y, d.size.x)
			d["rot"] = r
			if absf(wrapf(yaw - r * PI * 0.5, -PI, PI)) > 0.02:
				d["yaw"] = yaw
			else:
				d.erase("yaw")
		"log", "radsign":
			d["rot"] = float(d.get("rot", 0.0)) - a
		"hay", "tractor":
			d["rot"] = float(d.get("rot", 0.0)) + a


# ================================================================== what is different every time
static func _roll(m: MapData, seed_: int, must: Array) -> void:
	var g := RandomNumberGenerator.new()
	g.seed = hash([seed_, m.zone_name])
	_ways(m, g, must)
	_boxes(m, g)
	_foes(m, g)


static func shuffle(a: Array, g: RandomNumberGenerator) -> void:
	for i in range(a.size() - 1, 0, -1):
		var j := g.randi_range(0, i)
		var t: Variant = a[i]
		a[i] = a[j]
		a[j] = t


## Where the raid begins, and four ways out: three free ones and one that asks for something, none of them next door.
static func _ways(m: MapData, g: RandomNumberGenerator, must: Array) -> void:
	m.player_spawn = _start(m, g)
	# The northern trail joins the ruins, tin shed and smoke exit. Use only
	# existing starts and POIs, without inspecting rolled loot or patrols.
	if m.region == "forest" and Game.supply_entry:
		var ruins := m.pois.filter(func(q): return q.name == "废墟")
		var sheds := m.pois.filter(func(q): return q.name == "铁皮棚")
		var north := func(a,b): return a.rect.position.y < b.rect.position.y
		ruins.sort_custom(north)
		sheds.sort_custom(north)
		if not ruins.is_empty() and not sheds.is_empty():
			var origin := m.cell_center(ruins.front().rect.get_center())
			var starts := m.starts.duplicate()
			starts.sort_custom(func(a,b): return a.distance_to(origin) < b.distance_to(origin))
			var smoke := m.exits.filter(func(e): return e.name == "信号烟" and not e.has("need") and e.pos.distance_to(starts.front()) > 40.0 * PX)
			if not smoke.is_empty():
				m.player_spawn = starts.front()
				m.supply_entry = true
				m.places["trail_ruins"] = origin
				m.places["trail_shed"] = m.cell_center(sheds.front().rect.get_center())
	var far := m.exits.filter(func(e): return e.pos.distance_to(m.player_spawn) > 40.0 * PX)
	shuffle(far, g)
	var want: Array = far.filter(func(e): return e.has("need") and ("tunnel" not in must or e.name == "铁路隧道"))
	if want.is_empty():
		want = m.exits.filter(func(e): return "tunnel" in must and e.name == "铁路隧道")
	var toll: Dictionary = want[0] if not want.is_empty() else {}
	far = far.filter(func(e): return not e.has("need") and (toll.is_empty() or e.pos.distance_to(toll.pos) > 20.0 * PX))
	far.sort_custom(func(a, b): return a.pos.distance_to(m.player_spawn) > b.pos.distance_to(m.player_spawn))
	var free: Array = far.slice(0, maxi(3, far.size() - 1))      # the nearest one is closed
	shuffle(free, g)
	m.extracts = free.slice(0, 3)
	if m.supply_entry and not m.extracts.any(func(e): return e.name == "信号烟"):
		var smoke := m.exits.filter(func(e): return e.name == "信号烟").front() as Dictionary
		if m.extracts.size() >= 3:
			m.extracts.pop_back()
		m.extracts.append(smoke)
	if not toll.is_empty():
		m.extracts.append(toll)
	for e in m.extracts:
		var col := Color(0.4, 1.0, 0.55)
		if e.has("need"):
			col = Color(1.0, 0.72, 0.3) if e.need == "money" else Color(0.5, 0.7, 1.0)
		m.lights.append({"pos": e.pos + Vector2(0, -10), "color": col, "energy": 0.9, "radius": 140.0, "flicker": false})


## Start near the first assignment, farther away for later chapters.
static func _start(m: MapData, g: RandomNumberGenerator) -> Vector2:
	var to: Array = []
	for a: String in Story.targets(m.region):
		if a.begins_with("#"):
			if m.places.has(a.substr(1)):
				to.append(m.places[a.substr(1)])
		elif a.begins_with("@"):
			to.append_array(m.exits.filter(func(e): return e.name == a.substr(1)).map(func(e): return e.pos))
		else:
			to.append_array(m.pois.filter(func(q): return q.name == a).map(func(q): return (Vector2(q.rect.position) + Vector2(q.rect.size) * 0.5) * PX))
	if to.is_empty():
		return m.starts[g.randi() % m.starts.size()]
	var near := func(p: Vector2) -> float: return to.reduce(func(d, q): return minf(d, p.distance_to(q)), INF)
	var l := m.starts.duplicate()
	if m.region == "forest" and Story.active().get("id") == "m_listen":
		var cost := func(p: Vector2) -> float:
			var distance: float = near.call(p) / PX
			return absf(distance - 55.0) + maxf(40.0 - distance, 0.0) * 3.0
		l.sort_custom(func(a, b): return cost.call(a) < cost.call(b))
		return l[0]
	# Keep some travel before contact, but don't force a crossing of the entire map.
	var retry := Game.route_retries(m.region)
	var aim := 85.0 if m.region == "forest" else 105.0
	aim = maxf(60.0, aim - retry * 20.0)
	var score := func(p: Vector2) -> float:
		var d: float = near.call(p) / PX
		return absf(d - aim) + maxf(40.0 - d, 0.0) * 4.0
	l.sort_custom(func(a, b): return score.call(a) < score.call(b))
	return l[g.randi() % mini(l.size(), 3 - retry)]


static func _boxes(m: MapData, g: RandomNumberGenerator) -> void:
	var out: Array = []
	for c: Dictionary in m.containers:
		if g.randf() < float(c.get("maybe", 0.0)):          # somebody has carried it off
			m.set_solid(m.cell_of(c.pos), false)
			continue
		var n := int(c.n) + (g.randi_range(-1, 1) if int(c.n) > 1 else 0)
		c["loot"] = Items.roll_loot(c.kind, n, g)
		for x: Array in c.get("extra", []):
			if g.randf() < float(x[1]):
				c.loot.append({"id": x[0], "n": 1})
		out.append(c)
	m.containers = out


static func _foes(m: MapData, g: RandomNumberGenerator) -> void:
	var groups := {}
	for e: Dictionary in m.enemies:
		groups.get_or_add(int(e.group), []).append(e)
	var out: Array = []
	for id: int in groups:
		var l: Array = groups[id]
		shuffle(l, g)
		var keep: Array = l.filter(func(e): return e.get("always", false))
		var rest: Array = l.filter(func(e): return not e.get("always", false))
		# a place is as full as it was baked, or up to a third emptier; packs in the open are there or not
		if l.any(func(e): return e.get("roams", false)):
			if g.randf() < 0.4:
				rest.clear()
		else:
			rest = rest.slice(0, ceili(rest.size() * g.randf_range(0.6, 1.0)))
		var guns: Array = rest.map(func(e): return [e.kind, e.get("weapon", "")])
		shuffle(guns, g)
		for i in rest.size():
			rest[i].kind = guns[i][0]
			if guns[i][1] != "":
				rest[i]["weapon"] = guns[i][1]
		for e: Dictionary in keep + rest:
			if not e.get("always", false):
				e.pos = _near(m, e.pos, g, 7 if e.get("roams", false) else 4)
			if e.pos.distance_to(m.player_spawn) > 30.0 * PX or id >= 900:
				out.append(e)
	m.enemies = out


## Some free spot that can be walked to from p without going far.
static func _near(m: MapData, p: Vector2, g: RandomNumberGenerator, r: int) -> Vector2:
	var c := m.cell_of(p)
	var seen := {c: true}
	var todo: Array[Vector2i] = [c]
	var at := 0
	while at < todo.size():
		var q := todo[at]
		at += 1
		for d: Vector2i in [Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0), Vector2i(0, -1)]:
			var f := q + d
			if not seen.has(f) and not m.is_solid(f) and maxi(absi(f.x - c.x), absi(f.y - c.y)) <= r:
				seen[f] = true
				todo.append(f)
	return m.cell_center(todo[g.randi() % todo.size()])
