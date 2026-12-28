class_name MapGen
extends RefCounted
## Procedural raid map: forest region with roads, ponds, POIs (ruins/outposts/cabins/camps).

const C := MapData.CELL

var rng := RandomNumberGenerator.new()
var m: MapData
var noise := FastNoiseLite.new()
var reserved: Array[Rect2i] = []  # POI rects (cells) - no trees
var road_pts: Array = []          # polyline points in px
var must: Array = []              # POI kinds the story needs on this map (placed first)
## For the level files (LevelBake): everything there can be is there, and all the places a raid can begin and end at
## (m.starts, m.exits); LevelLoad picks from them.
static var whole := false


func generate(seed_: int, must_ := [], w := 270, h := 190) -> MapData:
	must = must_
	rng.seed = seed_
	noise.seed = seed_
	noise.frequency = 0.035
	m = MapData.new()
	m.setup(w, h)
	_roads()
	_ponds()
	_pois()
	_road_cars()
	_extracts()
	_rad_zones()
	_trees()
	_scatter()
	_hounds()
	_map_border()
	m.roads = road_pts
	return m


## Fixed layout for the wardens' camp (safe hub).
func generate_hub() -> MapData:
	rng.seed = 1234
	noise.seed = 77
	noise.frequency = 0.035
	m = MapData.new()
	# Keep every original camp coordinate stable, but add an outer service road and a second yard.
	m.setup(72, 46)
	m.zone_name = "守林人营地"
	var yard := Rect2i(5, 4, 38, 25)
	# trodden ground: where people walk and sit, not a plain disc
	for q in [[24, 17, 92], [18.5, 14.5, 56], [30, 15, 64], [28.5, 21, 78], [24, 24, 62], [34, 25.5, 60], [12, 14.5, 34], [36, 14, 40], [17.5, 21, 34], [40, 20, 30]]:
		m.paint_disc(Vector2(q[0], q[1]) * C, q[2], MapData.T.DIRT)
	for q in [[[24, 17], [18, 14.8], [12.5, 13]], [[24, 17], [30, 15.5], [36.5, 13]], [[24, 19], [20, 21], [16, 22]], [[24, 22], [30, 25], [38, 25]], [[12, 14], [8, 15.5], [7, 17]]]:
		_road(q.map(func(v): return Vector2(v[0], v[1]) * C), 22.0, MapData.T.DIRT)
		road_pts.pop_back()          # foot paths: no wheel tracks
	_road([Vector2(37.5, 25.2) * C, Vector2(30.5, 24.2) * C, Vector2(25.5, 25.6) * C, Vector2(24, 29.5) * C, Vector2(23.4, 33) * C, Vector2(24, 36.5) * C], 32.0, MapData.T.DIRT)
	# palisade
	for x in range(yard.position.x, yard.end.x):
		m.set_wall(Vector2i(x, yard.position.y), 2)
		if x < 22 or x > 25:
			m.set_wall(Vector2i(x, yard.end.y - 1), 2)
	for y in range(yard.position.y, yard.end.y):
		m.set_wall(Vector2i(yard.position.x, y), 2)
		m.set_wall(Vector2i(yard.end.x - 1, y), 2)
	for y in range(yard.position.y, yard.end.y):
		for x in range(yard.position.x, yard.end.x):
			if m.wall_at(Vector2i(x, y)) >= 0:
				m.palisade[Vector2i(x, y)] = true
	reserved.append(yard)
	# stash house (brick) top-left
	var house := Rect2i(7, 6, 10, 7)
	_hub_building(house, 1, MapData.T.CONCRETE, Vector2i(11, 12))
	m.interacts.append({"kind": "stash", "pos": m.cell_center(Vector2i(9, 8)), "label": "仓库"})
	for q in [["shelf", 11, 7, 0], ["bunk", 8, 9, 0], ["locker", 8, 7, 0], ["rug", 10, 9, 0], ["camptable", 13, 10, 0], ["plankbench", 13, 11, 0]]:
		_deco(q[0], Vector2i(q[1], q[2]), q[3])
	m.props.append({"kind": "crate_static", "pos": m.cell_center(Vector2i(9, 8))})
	m.set_solid(Vector2i(9, 8))
	m.props.append({"kind": "crate_static", "pos": m.cell_center(Vector2i(10, 8))})
	m.set_solid(Vector2i(10, 8))
	m.props.append({"kind": "barrel", "pos": m.cell_center(Vector2i(15, 8)), "sprite": "barrel_blue"})
	m.set_solid(Vector2i(15, 8))
	m.lights.append({"pos": Vector2(13.3, 10.4) * C, "color": Color(1.0, 0.82, 0.56), "energy": 0.8, "radius": 110.0, "flicker": true, "h": 1.25})
	# trader stall (wood) top-right
	var stall := Rect2i(31, 6, 10, 7)
	_hub_building(stall, 2, MapData.T.WOOD, Vector2i(35, 12))
	m.npcs.append({"kind": "trader", "pos": m.cell_center(Vector2i(35, 8)), "face": 1, "name": "老葛"})
	m.interacts.append({"kind": "trader", "pos": m.cell_center(Vector2i(35, 8)) + Vector2(0, 10), "label": "老葛（商人）"})
	for c in [Vector2i(33, 8), Vector2i(38, 8), Vector2i(39, 9)]:
		m.props.append({"kind": "crate_static", "pos": m.cell_center(c)})
		m.set_solid(c)
	for q in [["shopshelf", 32, 7, 0], ["shopshelf", 36, 7, 0], ["toolrack", 39, 10, 3], ["rug", 34, 9, 0], ["spool", 33, 10, 0]]:
		_deco(q[0], Vector2i(q[1], q[2]), q[3])
	m.lights.append({"pos": Vector2(36.6, 9.2) * C, "color": Color(1.0, 0.8, 0.5), "energy": 0.9, "radius": 120.0, "flicker": true})
	# institute shed (metal) bottom-left
	var shed := Rect2i(7, 18, 9, 7)
	_hub_building(shed, 3, MapData.T.ASPHALT, Vector2i(15, 21))
	m.npcs.append({"kind": "scientist", "pos": m.cell_center(Vector2i(10, 21)), "face": 1, "name": "林博士"})
	m.interacts.append({"kind": "scientist", "pos": m.cell_center(Vector2i(10, 21)) + Vector2(0, 10), "label": "林博士（研究所）"})
	m.props.append({"kind": "barrel", "pos": m.cell_center(Vector2i(8, 19)), "sprite": "barrel_rust"})
	m.set_solid(Vector2i(8, 19))
	for q in [["labbench", 9, 19, 0], ["labcab", 11, 19, 0], ["console", 12, 19, 0], ["filecab", 8, 22, 1], ["desk", 11, 23, 2]]:
		_deco(q[0], Vector2i(q[1], q[2]), q[3])
	m.lights.append({"pos": m.cell_center(Vector2i(11, 21)), "color": Color(0.7, 0.9, 1.0), "energy": 0.8, "radius": 110.0, "flicker": false})
	# campfire + rest
	var fire := Vector2i(24, 17)
	m.props.append({"kind": "campfire", "pos": m.cell_center(fire)})
	m.set_solid(fire)
	m.interacts.append({"kind": "rest", "pos": m.cell_center(fire) + Vector2(0, 14), "label": "篝火（休息）"})
	m.lights.append({"pos": m.cell_center(fire) + Vector2(0, -4), "color": Color(1.0, 0.62, 0.3), "energy": 1.2, "radius": 200.0, "flicker": true})
	for i in 4:
		var a := TAU * i / 4.0 + 0.4
		m.props.append({"kind": "log", "pos": m.cell_center(fire) + Vector2(cos(a), sin(a) * 0.8) * 40, "rot": a + PI / 2})
	# guard + gate
	m.npcs.append({"kind": "guard", "pos": m.cell_center(Vector2i(21, 26)), "face": 1, "name": "哨兵"})
	m.interacts.append({"kind": "guard", "pos": m.cell_center(Vector2i(21, 26)) + Vector2(0, 10), "label": "哨兵老周"})
	m.interacts.append({"kind": "deploy", "pos": m.cell_center(Vector2i(24, 28)), "label": "出发（离开营地）"})
	m.lights.append({"pos": m.cell_center(Vector2i(24, 27)), "color": Color(1.0, 0.85, 0.6), "energy": 0.7, "radius": 100.0, "flicker": true})
	# building plots (facilities from Base.FAC; footprint is always solid: construction site or building)
	for fid in Base.FAC:
		var fd: Dictionary = Base.FAC[fid]
		var cell: Vector2i = fd.cell
		if cell.x < 0:
			continue
		var fr := Rect2i(cell, fd.size)
		for y in range(fr.position.y, fr.end.y):
			for x in range(fr.position.x, fr.end.x):
				m.set_solid(Vector2i(x, y))
		var center := (Vector2(fr.position) + Vector2(fr.size) * 0.5) * C
		m.props.append({"kind": "facility", "fac": fid, "rect": fr, "pos": center})
		m.interacts.append({"kind": "plot", "fac": fid, "pos": Vector2(center.x, fr.end.y * C + 8), "label": Base.label(fid)})
	m.player_spawn = m.cell_center(Vector2i(24, 21))
	_hub_yard()
	_hub_expansion()
	# trees outside
	_trees()
	_scatter()
	_map_border()
	m.roads = road_pts
	return m


## A large, enemy-free service area outside the palisade. It is a separate mode so
## the original camp layout and all existing raid maps remain unchanged. The long
## roads give the bicycle a real traversal job, while the remote NPCs keep their
## usual dialogue, quests and affinity rewards.
func generate_outskirts() -> MapData:
	rng.seed = 24681357
	noise.seed = 97531
	noise.frequency = 0.018
	m = MapData.new()
	m.setup(150, 100)
	m.zone_name = "营地外环"
	# One long service road, two spurs and a loop around the lake.
	_road([Vector2(12, 50) * C, Vector2(38, 50) * C, Vector2(68, 48) * C, Vector2(102, 50) * C, Vector2(138, 50) * C], 34.0, MapData.T.DIRT)
	_road([Vector2(44, 50) * C, Vector2(37, 26) * C, Vector2(31, 15) * C], 28.0, MapData.T.DIRT)
	_road([Vector2(102, 50) * C, Vector2(114, 29) * C, Vector2(126, 18) * C], 28.0, MapData.T.DIRT)
	_road([Vector2(102, 50) * C, Vector2(112, 68) * C, Vector2(130, 79) * C], 28.0, MapData.T.DIRT)
	_road([Vector2(68, 48) * C, Vector2(75, 35) * C, Vector2(95, 31) * C, Vector2(108, 40) * C], 24.0, MapData.T.DIRT)
	# A broad reservoir makes the north-south loop visibly worthwhile. Water is
	# solid to walkers and bikes, and the existing shore collider handles it.
	var lake := Vector2(90, 53) * C
	m.paint_disc(lake, 205.0, MapData.T.WATER)
	for y in range(20, 87):
		for x in range(73, 109):
			var c := Vector2i(x, y)
			if m.get_t(x * 2, y * 2) == MapData.T.WATER:
				m.set_solid(c)
	m.places["boathouse"] = lake + Vector2(-190, 0)
	m.places["outskirts_lake"] = lake
	# Camp-side return gate and three remote service points.
	var gate := Vector2i(12, 50)
	m.player_spawn = m.cell_center(gate)
	m.interacts.append({"kind": "return_camp", "pos": m.cell_center(gate) + Vector2(24, 0), "label": "回营地（外环入口）"})
	m.signs.append({"text": "营地外环", "pos": m.cell_center(Vector2i(16, 48)), "rot": 0, "col": Color(0.2, 0.27, 0.21), "high": true})
	# Mechanic garage
	var garage := Rect2i(111, 22, 13, 9)
	_hub_building(garage, 3, MapData.T.ASPHALT, Vector2i(116, 30))
	m.npcs.append({"id": "mechanic", "kind": "trader", "pos": m.cell_center(Vector2i(116, 26)), "face": 1, "name": "老秦"})
	m.interacts.append({"kind": "mechanic", "pos": m.cell_center(Vector2i(116, 26)) + Vector2(0, 12), "label": "老秦（外环车库）"})
	_deco("pickup", Vector2i(126, 29), 0)
	_deco("toolrack", Vector2i(112, 25), 0)
	m.containers.append({"kind": "garage", "pos": m.cell_center(Vector2i(119, 25)), "sprite": "ammo_box", "loot": Items.roll_loot("garage", 3, rng)})
	# Hunter lookout
	_deco("bivouac", Vector2i(126, 75), 0)
	m.npcs.append({"id": "hunter", "kind": "guard", "pos": m.cell_center(Vector2i(128, 77)), "face": -1, "name": "阿岚"})
	m.interacts.append({"kind": "hunter", "pos": m.cell_center(Vector2i(128, 77)) + Vector2(0, 10), "label": "阿岚（外环猎棚）"})
	# Medic tent on the south-west spur
	_deco("bivouac", Vector2i(28, 13), 0)
	m.npcs.append({"id": "medic", "kind": "scientist", "pos": m.cell_center(Vector2i(31, 15)), "face": 1, "name": "小满"})
	m.interacts.append({"kind": "medic", "pos": m.cell_center(Vector2i(31, 15)) + Vector2(0, 10), "label": "小满（外环医护站）"})
	for q in [[108, 28, "woodcrate"], [126, 72, "woodcrate"], [34, 18, "medcab"], [60, 47, "ammobox"], [137, 51, "woodcrate"]]:
		_deco(q[2], Vector2i(q[0], q[1]), 0)
	# A few visible landmarks and safe search points along the long route.
	for q in [[59, 47, "crate"], [79, 23, "crate"], [137, 51, "crate"], [42, 76, "car"]]:
		var kind: String = q[2]
		m.containers.append({"kind": kind, "pos": m.cell_center(Vector2i(q[0], q[1])), "sprite": "ammo_box", "loot": Items.roll_loot(kind, 2, rng)})
		m.set_solid(Vector2i(q[0], q[1]))
	for p in [Vector2i(45, 50), Vector2i(102, 50), Vector2i(126, 18)]:
		m.lights.append({"pos": m.cell_center(p), "color": Color(1.0, 0.8, 0.5), "energy": 0.7, "radius": 120.0, "flicker": true})
	_trees()
	_scatter()
	_map_border()
	m.roads = road_pts
	return m


## The original camp remains inside the old palisade. This outer strip is an optional safe area
## for the bike, new NPCs and future camp buildings.
func _hub_expansion() -> void:
	_road([Vector2(24, 29) * C, Vector2(24, 35) * C, Vector2(31, 39) * C, Vector2(45, 39) * C, Vector2(58, 35) * C], 30.0, MapData.T.DIRT)
	m.paint_disc(Vector2(56, 34) * C, 95.0, MapData.T.DIRT)
	# mechanic's garage
	var garage := Rect2i(48, 31, 10, 7)
	_hub_building(garage, 3, MapData.T.ASPHALT, Vector2i(52, 37))
	m.npcs.append({"id": "mechanic", "kind": "trader", "pos": m.cell_center(Vector2i(52, 33)), "face": 1, "name": "老秦"})
	m.interacts.append({"kind": "mechanic", "pos": m.cell_center(Vector2i(52, 33)) + Vector2(0, 10), "label": "老秦（修车）"})
	_deco("pickup", Vector2i(55, 34), 0)
	_deco("toolrack", Vector2i(49, 33), 0)
	# hunter's lean-to and a medic's field tent
	_deco("bivouac", Vector2i(61, 20), 0)
	m.npcs.append({"id": "hunter", "kind": "guard", "pos": m.cell_center(Vector2i(62, 22)), "face": -1, "name": "阿岚"})
	m.interacts.append({"kind": "hunter", "pos": m.cell_center(Vector2i(62, 22)) + Vector2(0, 10), "label": "阿岚（猎人）"})
	_deco("bivouac", Vector2i(48, 11), 0)
	m.npcs.append({"id": "medic", "kind": "scientist", "pos": m.cell_center(Vector2i(50, 13)), "face": 1, "name": "小满"})
	m.interacts.append({"kind": "medic", "pos": m.cell_center(Vector2i(50, 13)) + Vector2(0, 10), "label": "小满（医护）"})
	for q in [[45, 38, "woodcrate"], [47, 39, "woodcrate"], [58, 34, "firebarrel"], [63, 34, "tyres"], [59, 38, "ammobox"]]:
		_deco(q[2], Vector2i(q[0], q[1]), 0)
	m.lights.append({"pos": Vector2(52, 35) * C, "color": Color(1.0, 0.74, 0.42), "energy": 0.8, "radius": 150.0, "flicker": true})


## A model of Models3D.INFO with its top-left cell at c (nobody walks through what has a cover).
func _deco(model: String, c: Vector2i, rot := 0, yaw := NAN) -> void:
	var inf: Array = Models3D.INFO[model]
	var sz := Vector2i(inf[0], inf[1]) if rot % 2 == 0 else Vector2i(inf[1], inf[0])
	var pr := {"kind": "model", "m": model, "pos": (Vector2(c) + Vector2(sz) * 0.5) * C, "rot": rot, "size": sz}
	if not is_nan(yaw):
		pr["yaw"] = yaw
	if int(inf[2]) > 0:
		for y in sz.y:
			for x in sz.x:
				if m.is_solid(c + Vector2i(x, y)):
					push_warning("camp: %s stands on something at %s" % [model, c + Vector2i(x, y)])
				m.set_solid(c + Vector2i(x, y))
	m.props.append(pr)


## Boards laid over the mud from a to b (in cells).
func _planks(a: Vector2, b: Vector2) -> void:
	var d := (b - a).normalized()
	var n := int(a.distance_to(b) / 2.06)
	for i in n + 1:
		var p := a + d * 2.06 * (i + 0.5) + d.orthogonal() * rng.randf_range(-0.09, 0.09)
		if rng.randf() < 0.12:
			continue
		m.props.append({"kind": "model", "m": "duck", "pos": p * C, "rot": 0, "size": Vector2i(2, 1), "yaw": -d.angle() + rng.randf_range(-0.07, 0.07)})


## Where people live: tents, stores, fires, light, somebody at the fire and on the lookout.
func _hub_yard() -> void:
	for q in [
		# the wood yard between the stores and the institute
		["woodpile", 6, 13, 1], ["woodpile", 6, 15, 1], ["stump", 9, 16, 0], ["jerry", 8, 13, 0],
		# along the stores and the workbench
		["cargo", 17, 10, 1], ["board", 19, 14, 0], ["litpole", 17, 13, 0],
		# in front of the trader
		["woodcrate", 30, 11, 0], ["woodcrate", 30, 12, 1], ["firebarrel", 32, 14, 0], ["litpole", 30, 13, 0], ["spool", 28, 13, 0], ["pallet", 39, 13, 0], ["tyres", 41, 14, 0],
		# the table under the lights
		["plankbench", 29, 19, 0], ["camptable", 29, 20, 0], ["plankbench", 29, 21, 0], ["litpole", 31, 20, 0],
		# where the wardens sleep
		["bivouac", 38, 21, 0], ["bivouac", 40, 22, 0], ["laundry", 36, 20, 0], ["jerry", 37, 24, 0],
		# at the gate
		["lookout", 27, 25, 0], ["pickup", 32, 26, 2], ["tyres", 38, 27, 0], ["ammobox", 31, 27, 1], ["firebarrel", 19, 26, 0], ["sandbag", 18, 29, 0], ["sandbag", 27, 29, 0], ["hedgehog", 20, 31, 0], ["hedgehog", 28, 31, 0],
		# the range
		["dummy", 7, 26, 1], ["dummy", 7, 27, 1], ["sandbag", 13, 26, 1], ["ammobox", 14, 26, 0],
	]:
		_deco(q[0], Vector2i(q[1], q[2]), q[3])
	m.props.append({"kind": "hay", "pos": Vector2(6.5, 25.5) * C, "rot": 1.5})
	for q in [[7, 17, "barrel_rust"], [17, 8, "barrel_blue"], [40, 12, "barrel_rust"], [41, 12, "barrel_blue"], [39, 27, "barrel_rust"]]:
		m.props.append({"kind": "barrel", "pos": m.cell_center(Vector2i(q[0], q[1])), "sprite": q[2]})
		m.set_solid(Vector2i(q[0], q[1]))
	m.props.append({"kind": "model", "m": "kettle", "pos": m.cell_center(Vector2i(24, 17)), "rot": 0, "size": Vector2i(1, 1)})
	_planks(Vector2(24.3, 28.4), Vector2(24.2, 20.0))
	_planks(Vector2(12.3, 13.4), Vector2(16.4, 15.4))
	_planks(Vector2(16.4, 15.4), Vector2(21.0, 16.8))
	_planks(Vector2(36.2, 13.2), Vector2(27.2, 16.6))
	_planks(Vector2(16.4, 22.0), Vector2(21.6, 19.4))
	# fires in drums
	for q in [[32, 14], [19, 26]]:
		m.lights.append({"pos": m.cell_center(Vector2i(q[0], q[1])), "color": Color(1.0, 0.58, 0.28), "energy": 0.9, "radius": 120.0, "flicker": true, "h": 1.15})
	# strings of lights: [x, height, y] in metres
	for q in [
		[[16.7, 2.5, 12.7], [17.5, 3.2, 13.5], [23.6, 3.4, 13.4], [30.5, 3.2, 13.5], [31.3, 2.5, 12.7]],
		[[30.5, 3.2, 13.5], [31.5, 3.2, 20.5], [28.0, 3.9, 25.0], [26.0, 2.6, 28.4]],
		[[15.8, 2.5, 18.3], [17.5, 3.2, 13.5]],
	]:
		m.props.append({"kind": "strings", "pos": Vector2(q[0][0], q[0][2]) * C, "pts": q.map(func(v): return Vector3(v[0], v[1], v[2]))})
	m.props.append({"kind": "model", "m": "litpole", "pos": Vector2(23.6, 13.4) * C, "rot": 0, "size": Vector2i(1, 1)})
	m.set_solid(Vector2i(23, 13))
	m.props.append({"kind": "wires", "pos": Vector2(29, 9) * C, "pts": [
		[Vector2(29.4, 9.1), Vector2(30.3, 10.4), Vector2(31.2, 10.2)], [Vector2(28.4, 9.1), Vector2(26.2, 9.6), Vector2(25.2, 9.1)],
		[Vector2(28.6, 9.1), Vector2(25.0, 10.8), Vector2(20.4, 10.4), Vector2(20.6, 9.1)], [Vector2(20.4, 10.4), Vector2(18.7, 13.4), Vector2(16.9, 17.2), Vector2(15.7, 19.0)]]})
	# people: at the fire, at the table, by the truck, up on the lookout
	for q in [
		["deserter", 22.12, 16.68, 0.0, 1.235, "warm", "", {"hat": "cap", "hatc": Color(0.3, 0.34, 0.25), "coat": Color(0.36, 0.4, 0.3), "pack": ""}],
		["guard", 25.46, 15.62, 0.0, -0.47, "sit", "", {"hat": "winter", "hatc": Color(0.36, 0.33, 0.28), "pack": ""}],
		["guard", 30.35, 19.5, 0.0, 0.0, "sit", "", {"hat": "cap", "hatc": Color(0.26, 0.28, 0.22), "coat": Color(0.42, 0.36, 0.27), "pack": "", "vest": "belt"}],
		["guard", 28.35, 26.1, 3.05, 0.25, "watch", "mr3", {"pack": ""}],
	]:
		m.props.append({"kind": "person", "pos": Vector2(q[1], q[2]) * C, "who": q[0], "h": q[3], "yaw": q[4], "pose": q[5], "gun": q[6], "wear": q[7]})
	# leaning on the log; taken apart on the table (dir: where the muzzle points)
	m.props.append({"kind": "gun", "pos": Vector2(22.62, 15.86) * C, "id": "kr7", "h": 0.3, "dir": Vector3(-0.1, 1.0, 0.32)})
	m.props.append({"kind": "gun", "pos": Vector2(30.0, 20.6) * C, "id": "toz12", "h": 0.76, "dir": Vector3(0.95, 0.0, -0.3), "flat": true})
	m.props.append({"kind": "searchlight", "pos": Vector2(29.58, 27.08) * C, "h": 4.3})
	m.signs.append({"text": "守林人营地", "pos": Vector2(24, 28.5) * C, "rot": 0, "col": Color(0.2, 0.27, 0.21), "high": true})
	reserved.append(Rect2i(16, 28, 15, 6))


func _hub_building(r: Rect2i, mat: int, floor_t: int, door: Vector2i) -> void:
	m.paint_rect_cells(r, floor_t)
	m.rooms.append(r.grow(-1))
	for x in range(r.position.x, r.end.x):
		m.set_wall(Vector2i(x, r.position.y), mat)
		m.set_wall(Vector2i(x, r.end.y - 1), mat)
	for y in range(r.position.y, r.end.y):
		m.set_wall(Vector2i(r.position.x, y), mat)
		m.set_wall(Vector2i(r.end.x - 1, y), mat)
	m.set_wall(door, -1)
	if door.y == r.end.y - 1 or door.y == r.position.y:
		m.set_wall(door + Vector2i(1, 0), -1)
	else:
		m.set_wall(door + Vector2i(0, 1), -1)
	reserved.append(r)


# ------------------------------------------------------------------ roads
func _road(points: Array, width_px: float, t: int) -> void:
	for i in points.size() - 1:
		var a: Vector2 = points[i]
		var b: Vector2 = points[i + 1]
		var n := int(a.distance_to(b) / 4.0) + 1
		for k in n + 1:
			var p := a.lerp(b, float(k) / n)
			var wob := noise.get_noise_2d(p.x * 0.1, p.y * 0.1) * 6.0
			m.paint_disc(p, width_px * 0.5 + wob, t)
	road_pts.append(points)


func _meander(a: Vector2, b: Vector2, segs: int, amp: float) -> Array:
	var pts := [a]
	var dir := (b - a)
	var nrm := Vector2(-dir.y, dir.x).normalized()
	for i in range(1, segs):
		var t := float(i) / segs
		pts.append(a.lerp(b, t) + nrm * rng.randf_range(-amp, amp))
	pts.append(b)
	return pts


func _roads() -> void:
	var sz := m.px_size()
	var y0 := rng.randf_range(sz.y * 0.35, sz.y * 0.65)
	var y1 := rng.randf_range(sz.y * 0.3, sz.y * 0.7)
	var main := _meander(Vector2(-40, y0), Vector2(sz.x + 40, y1), 7, 120.0)
	_road(main, 40.0, MapData.T.DIRT)
	# branch north
	var bx := rng.randf_range(sz.x * 0.3, sz.x * 0.7)
	var mid := _closest_on(main, Vector2(bx, y0))
	_road(_meander(mid, Vector2(bx + rng.randf_range(-200, 200), -40), 4, 80.0), 28.0, MapData.T.DIRT)
	# branch south
	var bx2 := rng.randf_range(sz.x * 0.15, sz.x * 0.85)
	var mid2 := _closest_on(main, Vector2(bx2, y1))
	_road(_meander(mid2, Vector2(bx2 + rng.randf_range(-200, 200), sz.y + 40), 4, 80.0), 28.0, MapData.T.DIRT)
	# big maps: a forest track looping off the main road on the other half, and one that runs round the far corners
	if sz.x > 4000:
		for k in 2:
			var up := k == 0
			var ry := sz.y * (0.16 if up else 0.85)
			var a := _closest_on(main, Vector2(sz.x * (0.1 if up else 0.9), y0))
			var e := _closest_on(main, Vector2(sz.x * (0.9 if up else 0.12), y1))
			var pts := _meander(a, Vector2(lerpf(a.x, e.x, 0.25), ry), 4, 70.0)
			pts.append_array(_meander(Vector2(lerpf(a.x, e.x, 0.25), ry), Vector2(lerpf(a.x, e.x, 0.75), ry), 5, 90.0).slice(1))
			pts.append_array(_meander(Vector2(lerpf(a.x, e.x, 0.75), ry), e, 4, 70.0).slice(1))
			_road(pts, 22.0, MapData.T.DIRT)
	if sz.x > 2400:
		var bx3 := sz.x * (0.18 if bx > sz.x * 0.5 else 0.82) + rng.randf_range(-120, 120)
		var mid3 := _closest_on(main, Vector2(bx3, y0))
		var far := Vector2(bx3 + rng.randf_range(-260, 260), sz.y * (0.12 if rng.randf() < 0.5 else 0.88))
		_road(_meander(mid3, far, 4, 70.0), 22.0, MapData.T.DIRT)


func _closest_on(pts: Array, p: Vector2) -> Vector2:
	var best := Vector2.ZERO
	var bd := INF
	for i in pts.size() - 1:
		var q := Geometry2D.get_closest_point_to_segment(p, pts[i], pts[i + 1])
		var d := q.distance_to(p)
		if d < bd:
			bd = d
			best = q
	return best


## Random point on a road polyline (away from map edges) and the local road direction.
func _road_sample() -> Array:
	var pts: Array = road_pts[rng.randi() % road_pts.size()]
	for k in 20:
		var i := rng.randi_range(0, pts.size() - 2)
		var p: Vector2 = pts[i].lerp(pts[i + 1], rng.randf())
		if p.x > 200 and p.y > 200 and p.x < m.px_size().x - 200 and p.y < m.px_size().y - 200:
			return [p, (pts[i + 1] - pts[i]).normalized()]
	return [m.px_size() * 0.5, Vector2.RIGHT]


func dist_to_road(p: Vector2) -> float:
	var bd := INF
	for pts in road_pts:
		for i in pts.size() - 1:
			bd = min(bd, Geometry2D.get_closest_point_to_segment(p, pts[i], pts[i + 1]).distance_to(p))
	return bd


# ------------------------------------------------------------------ ponds
func _ponds() -> void:
	for i in rng.randi_range(1, 3) if m.cw < 200 else rng.randi_range(4, 6):
		for tries in 20:
			var c := Vector2(rng.randf_range(200, m.px_size().x - 200), rng.randf_range(200, m.px_size().y - 200))
			if dist_to_road(c) < 120:
				continue
			var r := rng.randf_range(40, 80)
			for k in 5:
				var o := Vector2(rng.randf_range(-r, r), rng.randf_range(-r * 0.6, r * 0.6)) * 0.6
				m.paint_disc(c + o, r * rng.randf_range(0.5, 0.8), MapData.T.WATER)
			reserved.append(Rect2i(m.cell_of(c - Vector2(r * 1.6, r * 1.4)), Vector2i(int(r * 3.2 / C), int(r * 2.8 / C))))
			break
	# water cells are solid
	for cy in m.ch:
		for cx in m.cw:
			var wcount := 0
			for k in 4:
				if m.get_t(cx * 2 + (k % 2), cy * 2 + (k / 2)) == MapData.T.WATER:
					wcount += 1
			if wcount >= 2:
				m.set_solid(Vector2i(cx, cy))


## Seeded shuffle (Array.shuffle() uses the global RNG and breaks seed determinism).
func _shuffle(a: Array) -> void:
	for i in range(a.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var t = a[i]
		a[i] = a[j]
		a[j] = t


# ------------------------------------------------------------------ POIs
func _free(r: Rect2i, margin := 3) -> bool:
	var rr := r.grow(margin)
	if rr.position.x < 2 or rr.position.y < 2 or rr.end.x > m.cw - 2 or rr.end.y > m.ch - 2:
		return false
	for o in reserved:
		if o.intersects(rr):
			return false
	return true


func _pois() -> void:
	var big := ["sawmill", "gas", "checkpoint", "farm", "relay", "railyard", "village", "quarry", "armory", "firewatch"]
	var rest := ["outpost", "cabin", "ruin", "camp", "shed", "cabin", "ruin", "outpost", "camp", "shed"]
	_shuffle(big)
	_shuffle(rest)
	for k in must:       # the story needs these: first pick of the free ground
		if k != "tunnel":
			big.erase(k)
			big.push_front(k)
	var kinds: Array = big + rest
	var cap := 19
	if whole:
		kinds = big + rest
		cap = kinds.size()
	var placed := 0
	for kind in kinds:
		for tries in 600 if kind in must or whole else 60:
			var sz := Vector2i(rng.randi_range(9, 15), rng.randi_range(7, 11))
			if kind == "camp":
				sz = Vector2i(10, 8)
			if kind == "outpost":
				sz = Vector2i(rng.randi_range(12, 17), rng.randi_range(9, 12))
			if kind == "sawmill":
				sz = Vector2i(22, 15)
			if kind == "gas":
				sz = Vector2i(16, 11)
			if kind == "checkpoint":
				sz = Vector2i(12, 10)
			if kind == "farm":
				sz = Vector2i(20, 14)
			if kind == "relay":
				sz = Vector2i(14, 12)
			if kind == "railyard":
				sz = Vector2i(28, 17)
			if kind == "village":
				sz = Vector2i(30, 20)
			if kind == "quarry":
				sz = Vector2i(26, 18)
			if kind == "armory":
				sz = Vector2i(26, 18)
			if kind == "firewatch":
				sz = Vector2i(16, 13)
			var pos := Vector2i(rng.randi_range(4, m.cw - sz.x - 4), rng.randi_range(4, m.ch - sz.y - 4))
			if kind == "checkpoint" or kind == "gas":
				var rs := _road_sample()
				var ctr: Vector2 = rs[0]
				if kind == "gas":
					var dir: Vector2 = rs[1]
					var nrm := Vector2(-dir.y, dir.x) * (1.0 if rng.randf() < 0.5 else -1.0)
					ctr += nrm * (sz.y * C * 0.5 + 14.0)
				pos = Vector2i((ctr / C).round()) - sz / 2
			var r := Rect2i(pos, sz)
			var cpx := Vector2((pos.x + sz.x * 0.5) * C, (pos.y + sz.y * 0.5) * C)
			var dr := dist_to_road(cpx)
			if kind != "checkpoint" and kind != "gas" and (dr > 260 or dr < sz.length() * C * 0.35):
				continue
			if not _free(r, 3 if tries > 300 else 9) or (tries < 400 and m.pois.any(func(q): return _apart(q.rect, r) < 26.0 - tries * 0.04)):
				continue
			reserved.append(r)
			call("_poi_" + kind, r)
			placed += 1
			break
		if placed >= cap:
			break


static func _apart(a: Rect2i, b: Rect2i) -> float:
	return (Vector2(a.position) + Vector2(a.size) * 0.5).distance_to(Vector2(b.position) + Vector2(b.size) * 0.5) - (a.size.length() + b.size.length()) * 0.25


func _building(r: Rect2i, mat: int, floor_t: int, broken: float, doors := 2) -> void:
	m.paint_rect_cells(r, floor_t)
	m.rooms.append(r.grow(-1))
	var perim: Array[Vector2i] = []
	for x in range(r.position.x, r.end.x):
		perim.append(Vector2i(x, r.position.y))
		perim.append(Vector2i(x, r.end.y - 1))
	for y in range(r.position.y + 1, r.end.y - 1):
		perim.append(Vector2i(r.position.x, y))
		perim.append(Vector2i(r.end.x - 1, y))
	for c in perim:
		m.set_wall(c, mat)
	# doors (2 cells wide)
	var sides := [0, 1, 2, 3]
	_shuffle(sides)
	for i in doors:
		var s: int = sides[i % 4]
		match s:
			0, 1:
				var x := rng.randi_range(r.position.x + 2, r.end.x - 4)
				var y := r.position.y if s == 0 else r.end.y - 1
				m.set_wall(Vector2i(x, y), -1)
				m.set_wall(Vector2i(x + 1, y), -1)
			_:
				var y := rng.randi_range(r.position.y + 2, r.end.y - 4)
				var x := r.position.x if s == 2 else r.end.x - 1
				m.set_wall(Vector2i(x, y), -1)
				m.set_wall(Vector2i(x, y + 1), -1)
	# breakage
	for c in perim:
		if rng.randf() < broken:
			m.set_wall(c, -1)
			if rng.randf() < 0.5:
				m.props.append({"kind": "rubble", "pos": m.cell_center(c) + Vector2(rng.randf_range(-6, 6), rng.randf_range(-4, 4))})


func _interior_wall(r: Rect2i, mat: int) -> void:
	if r.size.x >= 11:
		var x := r.position.x + rng.randi_range(4, r.size.x - 5)
		var gap := rng.randi_range(r.position.y + 1, r.end.y - 3)
		for y in range(r.position.y + 1, r.end.y - 1):
			if y != gap and y != gap + 1:
				m.set_wall(Vector2i(x, y), mat)


func _container(kind: String, c: Vector2i, sprite := "crate", n := -1) -> void:
	if n < 0:
		n = rng.randi_range(2, 4)
	m.containers.append({"kind": kind, "pos": m.cell_center(c), "sprite": sprite, "loot": Items.roll_loot(kind, n, rng)})
	m.set_solid(c)


func _rand_inside(r: Rect2i, margin := 1) -> Vector2i:
	return Vector2i(rng.randi_range(r.position.x + margin, r.end.x - 1 - margin), rng.randi_range(r.position.y + margin, r.end.y - 1 - margin))


func _free_inside(r: Rect2i) -> Vector2i:
	for i in 30:
		var c := _rand_inside(r, 1)
		if not m.is_solid(c):
			return c
	return _rand_inside(r, 1)


func _raiders(r: Rect2i, n: int, group: int) -> void:
	var guns := ["kr7", "pm9", "vsk", "toz12", "kr7", "bk41", "db12"]
	for i in n:
		var c := _free_inside(r)
		var kind: String = ["raider_a", "raider_b", "raider_c"][rng.randi() % 3]
		m.enemies.append({"kind": kind, "pos": m.cell_center(c), "group": group, "weapon": guns[rng.randi() % guns.size()]})


func _poi_outpost(r: Rect2i) -> void:
	m.pois.append({"name": "哨站", "rect": r})
	_building(r, 0, MapData.T.CONCRETE, 0.22, 3)
	for i in rng.randi_range(2, 4):
		var c := _free_inside(r)
		_container("crate" if i > 0 else "weapons", c, "crate")
	var bc := _free_inside(r)
	m.props.append({"kind": "barrel", "pos": m.cell_center(bc), "sprite": "barrel_rust" if rng.randf() < 0.5 else "barrel_blue"})
	m.set_solid(bc)
	m.lights.append({"pos": m.cell_center(_free_inside(r)), "color": Color(1.0, 0.8, 0.5), "energy": 0.7, "radius": 120.0, "flicker": true})
	_raiders(r, rng.randi_range(2, 4), m.pois.size())


func _poi_cabin(r: Rect2i) -> void:
	m.pois.append({"name": "木屋", "rect": r})
	_building(r, 2, MapData.T.WOOD, 0.08, 2)
	_interior_wall(r, 2)
	_container("cabinet", _free_inside(r), "crate", rng.randi_range(2, 3))
	if rng.randf() < 0.6:
		_container("medbox", _free_inside(r), "ammo_box", rng.randi_range(1, 3))
	if rng.randf() < 0.7:
		_raiders(r, rng.randi_range(1, 2), m.pois.size())


func _poi_ruin(r: Rect2i) -> void:
	m.pois.append({"name": "废墟", "rect": r})
	_building(r, 1, MapData.T.CONCRETE, 0.4, 2)
	_interior_wall(r, 1)
	for i in rng.randi_range(1, 3):
		_container("crate", _free_inside(r), "crate")
	if rng.randf() < 0.5:
		_raiders(r, rng.randi_range(1, 3), m.pois.size())


func _poi_shed(r: Rect2i) -> void:
	m.pois.append({"name": "铁皮棚", "rect": r})
	_building(r, 3, MapData.T.ASPHALT, 0.15, 2)
	_container("weapons", _free_inside(r), "ammo_box", rng.randi_range(2, 3))
	_container("crate", _free_inside(r), "crate")
	_raiders(r, rng.randi_range(1, 2), m.pois.size())


func _poi_camp(r: Rect2i) -> void:
	m.pois.append({"name": "营地", "rect": r})
	var c := r.get_center()
	m.paint_disc(m.cell_center(c), 56, MapData.T.DIRT)
	m.props.append({"kind": "campfire", "pos": m.cell_center(c)})
	m.set_solid(c)
	m.lights.append({"pos": m.cell_center(c) + Vector2(0, -4), "color": Color(1.0, 0.62, 0.3), "energy": 1.1, "radius": 170.0, "flicker": true})
	for i in 3:
		var a := TAU * i / 3.0 + rng.randf()
		var lc := m.cell_of(m.cell_center(c) + Vector2(cos(a), sin(a)) * 46)
		m.props.append({"kind": "log", "pos": m.cell_center(lc), "rot": a + PI / 2})
	_container("raider", c + Vector2i(3, -2), "crate", 3)
	_raiders(r, rng.randi_range(2, 3), m.pois.size())


func _static(sprite: String, c: Vector2i, col: Vector2, off := Vector2.ZERO) -> void:
	m.props.append({"kind": "static", "sprite": sprite, "pos": m.cell_center(c) + off, "col": col})
	m.set_solid(c)


func _elite(r: Rect2i, group: int, weapon := "kr7") -> void:
	m.enemies.append({"kind": "raider_elite", "pos": m.cell_center(_free_inside(r)), "group": group, "weapon": weapon})


## Freight yard: two tracks with boxcars (cover; open ones have a crate next to the door), a station hut,
## a water tower with a sniper at its foot.
func _poi_railyard(r: Rect2i) -> void:
	m.pois.append({"name": "货运站", "rect": r})
	m.paint_rect_cells(r, MapData.T.DIRT)
	var g := m.pois.size()
	var x0 := r.position.x
	var x1 := r.end.x
	var y0 := r.position.y
	var rows := [y0 + 7, y0 + 12]
	for ty in rows:
		m.props.append({"kind": "rails", "pos": Vector2(x0 * C, (ty + 1) * C), "len": float(x1 - x0) * C})
	var cols := [Color(0.5, 0.21, 0.15), Color(0.25, 0.33, 0.27), Color(0.3, 0.34, 0.42), Color(0.47, 0.35, 0.21)]
	for ti in rows.size():
		var ty: int = rows[ti]
		var x := x0 + rng.randi_range(1, 3)
		while x + 6 <= x1 - 1:
			if rng.randf() < 0.8:
				var ln := rng.randi_range(6, 7)
				if x + ln > x1 - 1:
					break
				var open := rng.randf() < 0.55
				m.props.append({"kind": "boxcar", "pos": Vector2((x + ln * 0.5) * C, (ty + 1) * C), "len": ln,
					"col": cols[rng.randi() % cols.size()], "open": open})
				for cx in range(x, x + ln):
					m.set_solid(Vector2i(cx, ty))
					m.set_solid(Vector2i(cx, ty + 1))
				if open:
					_container("freight", Vector2i(x + ln / 2, ty + 2 if ti == 0 else ty - 1), "crate", 3)
					if whole or rng.randf() < 0.6:
						m.containers[-1].loot.append({"id": "waybill", "n": 1})
				x += ln + rng.randi_range(2, 4)
			else:
				x += rng.randi_range(3, 5)
	# station hut, crates and barrels on the platform
	var hut := Rect2i(Vector2i(x0 + 1, y0 + 1), Vector2i(8, 5))
	_building(hut, 2, MapData.T.WOOD, 0.12, 2)
	_container("cabinet", _free_inside(hut), "crate", 2)
	_container("weapons", _free_inside(hut), "ammo_box", 2)
	for i in 3:
		var cc := Vector2i(x0 + 11 + i * 2, y0 + 3 + (i % 2))
		m.props.append({"kind": "crate_static", "pos": m.cell_center(cc)})
		m.set_solid(cc)
	var bc := Vector2i(x0 + 18, y0 + 2)
	m.props.append({"kind": "barrel", "pos": m.cell_center(bc), "sprite": "barrel_rust"})
	m.set_solid(bc)
	# water tower in the corner, a sniper keeping watch below it
	var tc := Vector2i(x1 - 4, y0 + 2)
	m.props.append({"kind": "watertower", "pos": m.cell_center(tc) + Vector2(8, 8)})
	for c in [tc, tc + Vector2i(1, 0), tc + Vector2i(0, 1), tc + Vector2i(1, 1)]:
		m.set_solid(c)
	m.lights.append({"pos": m.cell_center(hut.get_center() + Vector2i(0, 3)), "color": Color(1.0, 0.84, 0.6), "energy": 0.9, "radius": 130.0, "flicker": true})
	m.lights.append({"pos": m.cell_center(Vector2i(x0 + r.size.x / 2, y0 + 10)), "color": Color(1.0, 0.9, 0.7), "energy": 0.7, "radius": 110.0, "flicker": false})
	_raiders(r, rng.randi_range(3, 4), g)
	if rng.randf() < 0.5:
		_elite(r, g, "kr7")
	_sniper(Rect2i(tc + Vector2i(-3, 0), Vector2i(3, 4)), g)


func _sniper(r: Rect2i, group: int) -> void:
	m.enemies.append({"kind": "raider_sniper", "pos": m.cell_center(_free_inside(r)), "group": group, "weapon": "mr3"})


func _poi_sawmill(r: Rect2i) -> void:
	m.pois.append({"name": "锯木厂", "rect": r})
	# main hall (wood) on the left 2/3, yard with log piles on the right
	var hall := Rect2i(r.position, Vector2i(13, r.size.y))
	_building(hall, 2, MapData.T.WOOD, 0.1, 3)
	_interior_wall(hall, 2)
	# office (brick) in the hall corner with the safe
	var off := Rect2i(hall.position + Vector2i(1, 1), Vector2i(5, 5))
	for x in range(off.position.x, off.end.x):
		m.set_wall(Vector2i(x, off.end.y - 1), 1)
	for y in range(off.position.y, off.end.y):
		m.set_wall(Vector2i(off.end.x - 1, y), 1)
	m.set_wall(Vector2i(off.end.x - 1, off.position.y + 2), -1)
	m.containers.append({"kind": "safe", "pos": m.cell_center(off.position + Vector2i(1, 1)), "sprite": "safe",
		"loot": Items.roll_loot("safe", rng.randi_range(3, 5), rng), "key": "key_sawmill"})
	m.set_solid(off.position + Vector2i(1, 1))
	_container("cabinet", off.position + Vector2i(2, 3), "crate", 2)
	for i in 2:
		_container("crate", _free_inside(hall), "crate")
	var yard := Rect2i(hall.end.x, r.position.y, r.size.x - 13, r.size.y)
	m.paint_rect_cells(yard, MapData.T.DIRT)
	for i in 4:
		var c2 := _free_inside(yard)
		_static("logpile", c2, Vector2(40, 14), Vector2(8, 0))
		m.set_solid(c2 + Vector2i(1, 0))
	m.lights.append({"pos": m.cell_center(_free_inside(hall)), "color": Color(1.0, 0.8, 0.5), "energy": 0.8, "radius": 130.0, "flicker": true})
	var g := m.pois.size()
	_raiders(hall, rng.randi_range(3, 4), g)
	_raiders(yard, 1, g)
	_elite(hall, g)


func _poi_gas(r: Rect2i) -> void:
	m.pois.append({"name": "加油站", "rect": r})
	m.paint_rect_cells(r, MapData.T.ASPHALT)
	var shop := Rect2i(r.position + Vector2i(1, 1), Vector2i(8, 6))
	_building(shop, 0, MapData.T.CONCRETE, 0.15, 2)
	_container("cabinet", _free_inside(shop), "crate", 3)
	_container("medbox", _free_inside(shop), "ammo_box", 2)
	var lot := Rect2i(r.position + Vector2i(10, 1), Vector2i(r.size.x - 11, r.size.y - 2))
	for i in 2:
		_static("fuel_pump", Vector2i(lot.position.x + 1 + i * 3, lot.position.y + 2), Vector2(14, 8))
	var car := Vector2i(rng.randi_range(r.position.x + 2, r.end.x - 4), r.end.y - 2)
	_car(car)
	m.lights.append({"pos": m.cell_center(lot.position + Vector2i(2, 1)), "color": Color(0.9, 0.95, 1.0), "energy": 0.8, "radius": 140.0, "flicker": true})
	_raiders(r, rng.randi_range(2, 3), m.pois.size())


func _car(c: Vector2i) -> void:
	_static("car_wreck", c, Vector2(66, 18), Vector2(8, 0))
	m.set_solid(c + Vector2i(1, 0))
	m.set_solid(c + Vector2i(-1, 0))
	m.containers.append({"kind": "car", "pos": m.cell_center(c + Vector2i(0, 1)), "sprite": "", "loot": Items.roll_loot("car", rng.randi_range(1, 3), rng)})


func _poi_checkpoint(r: Rect2i) -> void:
	m.pois.append({"name": "检查站", "rect": r})
	var c := r.get_center()
	m.paint_rect_cells(r, MapData.T.ASPHALT)
	for dx in [-4, 3]:
		_static("sandbags", c + Vector2i(dx, -2), Vector2(44, 10), Vector2(8, 0))
		m.set_solid(c + Vector2i(dx + 1, -2))
		_static("sandbags", c + Vector2i(dx, 2), Vector2(44, 10), Vector2(8, 0))
		m.set_solid(c + Vector2i(dx + 1, 2))
	_car(c + Vector2i(0, -4))
	_container("weapons", c + Vector2i(-5, 0), "ammo_box", 3)
	m.props.append({"kind": "barrel", "pos": m.cell_center(c + Vector2i(5, 0)), "sprite": "barrel_rust"})
	m.set_solid(c + Vector2i(5, 0))
	m.lights.append({"pos": m.cell_center(c), "color": Color(1.0, 0.85, 0.6), "energy": 0.8, "radius": 120.0, "flicker": true})
	var g := m.pois.size()
	_raiders(r, rng.randi_range(2, 3), g)
	if rng.randf() < 0.6:
		_sniper(r, g)
	else:
		_elite(r, g, "kr7")


func _poi_farm(r: Rect2i) -> void:
	m.pois.append({"name": "农场", "rect": r})
	m.paint_rect_cells(r, MapData.T.DIRT)
	var house := Rect2i(r.position + Vector2i(1, 1), Vector2i(8, 6))
	_building(house, 2, MapData.T.WOOD, 0.06, 2)
	_interior_wall(house, 2)
	_container("cabinet", _free_inside(house), "crate", 3)
	_container("medbox", _free_inside(house), "ammo_box", 2)
	var barn := Rect2i(Vector2i(r.end.x - 9, r.position.y + 1), Vector2i(8, 9))
	_building(barn, 2, MapData.T.WOOD, 0.16, 3)
	for i in 2:
		_container("crate", _free_inside(barn), "crate")
	for i in 3:
		var hc := _free_inside(barn)
		m.props.append({"kind": "hay", "pos": m.cell_center(hc), "rot": rng.randf() * PI})
		m.set_solid(hc)
	# field with hay bales and an old tractor
	var field := Rect2i(Vector2i(r.position.x + 1, r.position.y + 8), Vector2i(9, r.size.y - 9))
	for i in 4:
		var hc := _free_inside(field)
		m.props.append({"kind": "hay", "pos": m.cell_center(hc), "rot": rng.randf() * PI})
		m.set_solid(hc)
	var tc := Vector2i(r.end.x - 5, r.end.y - 2)
	m.props.append({"kind": "tractor", "pos": m.cell_center(tc), "rot": rng.randf_range(-0.4, 0.4)})
	for dx in [-1, 0, 1]:
		m.set_solid(tc + Vector2i(dx, 0))
	m.containers.append({"kind": "car", "pos": m.cell_center(tc + Vector2i(0, -1)), "sprite": "", "loot": Items.roll_loot("car", 2, rng)})
	m.lights.append({"pos": m.cell_center(house.get_center()), "color": Color(1.0, 0.8, 0.5), "energy": 0.7, "radius": 110.0, "flicker": true})
	var g := m.pois.size()
	_raiders(r, rng.randi_range(2, 4), g)


func _poi_relay(r: Rect2i) -> void:
	m.pois.append({"name": "中继站", "rect": r})
	m.paint_rect_cells(r, MapData.T.CONCRETE)
	var hut := Rect2i(r.position + Vector2i(1, r.size.y - 7), Vector2i(7, 6))
	_building(hut, 0, MapData.T.CONCRETE, 0.1, 2)
	_container("tech", _free_inside(hut), "crate", 3)
	if whole or rng.randf() < 0.75:
		m.containers[-1].loot.append({"id": "relay_module", "n": 1})
	_container("tech", _free_inside(hut), "ammo_box", 2)
	# lattice mast on a 2x2 footing - a landmark visible from far away
	var mc := Vector2i(r.end.x - 4, r.position.y + 3)
	m.props.append({"kind": "mast", "pos": m.cell_center(mc) + Vector2(8, 8)})
	for c in [mc, mc + Vector2i(1, 0), mc + Vector2i(0, 1), mc + Vector2i(1, 1)]:
		m.set_solid(c)
	var rb := mc + Vector2i(-1, 2)        # its control cabinet (the first story step works here)
	m.props.append({"kind": "relaybox", "pos": m.cell_center(rb)})
	m.set_solid(rb)
	m.places["relay_tap"] = m.cell_center(rb)
	var gc := Vector2i(r.end.x - 4, r.end.y - 3)
	m.props.append({"kind": "barrel", "pos": m.cell_center(gc), "sprite": "barrel_blue"})
	m.set_solid(gc)
	_container("weapons", Vector2i(r.end.x - 6, r.end.y - 3), "ammo_box", 2)
	m.lights.append({"pos": m.cell_center(hut.get_center()), "color": Color(0.8, 0.9, 1.0), "energy": 0.8, "radius": 120.0, "flicker": true})
	var g := m.pois.size()
	_raiders(r, rng.randi_range(2, 3), g)
	_elite(r, g, "vsk" if rng.randf() < 0.5 else "kr7")
	# overwatch at the foot of the mast
	_sniper(Rect2i(mc + Vector2i(-3, -1), Vector2i(3, 4)), g)


## A thing of the model library that stands in the way (Town3D builds it; the first cell is c).
func _thing(model: String, c: Vector2i, rot := 0) -> bool:
	var inf: Array = Models3D.INFO[model]
	var sz := Vector2i(inf[0], inf[1]) if rot % 2 == 0 else Vector2i(inf[1], inf[0])
	for y in range(c.y, c.y + sz.y):
		for x in range(c.x, c.x + sz.x):
			if m.is_solid(Vector2i(x, y)):
				return false
	_deco(model, c, rot)
	return true


## A hamlet of forest workers: four houses round a well-trodden yard.
func _poi_village(r: Rect2i) -> void:
	m.pois.append({"name": "林场新村", "rect": r})
	m.paint_rect_cells(Rect2i(r.position + Vector2i(10, 5), r.size - Vector2i(20, 8)), MapData.T.DIRT)
	var g := m.pois.size()
	var o := r.position
	for q: Array in [[o, Vector2i(9, 7)], [Vector2i(r.end.x - 10, o.y), Vector2i(10, 7)], [Vector2i(o.x, r.end.y - 8), Vector2i(10, 8)], [Vector2i(r.end.x - 9, r.end.y - 7), Vector2i(9, 7)]]:
		var b := Rect2i(q[0], q[1])
		_building(b, 2, MapData.T.WOOD, 0.07, 2)
		_container("cabinet", _free_inside(b), "crate", rng.randi_range(2, 3))
		if rng.randf() < 0.5:
			_container("medbox", _free_inside(b), "ammo_box", 2)
		_raiders(b, 1, g)
	var c := r.get_center()
	m.props.append({"kind": "campfire", "pos": m.cell_center(c)})
	m.set_solid(c)
	m.lights.append({"pos": m.cell_center(c) + Vector2(0, -4), "color": Color(1.0, 0.62, 0.3), "energy": 1.1, "radius": 170.0, "flicker": true})
	for i in 3:
		var a := TAU * i / 3.0 + 0.4
		m.props.append({"kind": "log", "pos": m.cell_center(c) + Vector2(cos(a), sin(a)) * 42, "rot": a + PI / 2})
	_thing("laundry", c + Vector2i(4, -5))
	_thing("woodpile", c + Vector2i(-6, -5))
	_thing("woodpile", c + Vector2i(5, 4))
	_thing("pickup", c + Vector2i(-7, 4))
	_container("raider", c + Vector2i(3, 2), "crate", 3)
	_raiders(Rect2i(c - Vector2i(5, 5), Vector2i(11, 11)), rng.randi_range(2, 3), g)


## Gravel pit: heaps of stone, a shed, a wagon on a stub of rail.
func _poi_quarry(r: Rect2i) -> void:
	m.pois.append({"name": "采石场", "rect": r})
	m.paint_rect_cells(r, MapData.T.DIRT)
	var g := m.pois.size()
	m.paint_disc(m.cell_center(r.position + Vector2i(18, 12)), 70, MapData.T.CONCRETE)
	var hut := Rect2i(r.position + Vector2i(1, 1), Vector2i(8, 6))
	_building(hut, 3, MapData.T.CONCRETE, 0.1, 2)
	_container("crate", _free_inside(hut), "crate", 3)
	_container("weapons", _free_inside(hut), "ammo_box", 2)
	var ty := r.end.y - 4
	m.props.append({"kind": "rails", "pos": Vector2(r.position.x * C, (ty + 1) * C), "len": 15.0 * C})
	m.props.append({"kind": "boxcar", "pos": Vector2((r.position.x + 6) * C, (ty + 1) * C), "len": 6, "col": Color(0.47, 0.35, 0.21), "open": true})
	for x in range(r.position.x + 3, r.position.x + 9):
		m.set_solid(Vector2i(x, ty))
		m.set_solid(Vector2i(x, ty + 1))
	_container("freight", Vector2i(r.position.x + 6, ty - 1), "crate", 3)
	_thing("truck", Vector2i(r.end.x - 9, r.position.y + 2))
	_thing("cargo", Vector2i(r.position.x + 11, r.position.y + 2))
	for k in 26:
		var a := rng.randf() * TAU
		var p := m.cell_center(r.position + Vector2i(18, 12)) + Vector2.from_angle(a) * rng.randf_range(54.0, 84.0)
		if (r.grow(-1)).has_point(m.cell_of(p)) and not m.is_solid(m.cell_of(p)):
			m.props.append({"kind": "rubble", "pos": p})
	m.lights.append({"pos": m.cell_center(r.position + Vector2i(18, 8)), "color": Color(1.0, 0.85, 0.6), "energy": 0.8, "radius": 150.0, "flicker": true})
	_raiders(r, rng.randi_range(3, 4), g)
	_elite(r, g, "bk41")


## Army stores behind sandbags: the best guarded place in the woods.
func _poi_armory(r: Rect2i) -> void:
	m.pois.append({"name": "军需库", "rect": r})
	m.paint_rect_cells(r, MapData.T.CONCRETE)
	var g := m.pois.size()
	var a := Rect2i(r.position + Vector2i(2, 1), Vector2i(11, 8))
	var b := Rect2i(Vector2i(r.end.x - 11, r.position.y + 1), Vector2i(10, 8))
	_building(a, 3, MapData.T.CONCRETE, 0.05, 2)
	_building(b, 0, MapData.T.CONCRETE, 0.05, 2)
	_container("weapons", _free_inside(a), "ammo_box", 3)
	_container("weapons", _free_inside(a), "crate", 3)
	_container("freight", _free_inside(a), "crate", 3)
	_container("weapons", _free_inside(b), "ammo_box", 3)
	_container("tech", _free_inside(b), "crate", 2)
	for q: Array in [[4, 12], [10, 14], [16, 12], [20, 14]]:
		_static("sandbags", r.position + Vector2i(q[0], q[1]), Vector2(44, 10), Vector2(8, 0))
		m.set_solid(r.position + Vector2i(q[0] + 1, q[1]))
	_thing("truck", r.position + Vector2i(3, 14))
	_thing("genset", r.position + Vector2i(14, 4))
	for k in 3:
		var c := _free_inside(Rect2i(r.position + Vector2i(1, 10), r.size - Vector2i(2, 11)))
		m.props.append({"kind": "barrel", "pos": m.cell_center(c), "sprite": "barrel_rust" if k else "barrel_blue"})
		m.set_solid(c)
	m.lights.append({"pos": m.cell_center(r.position + Vector2i(13, 11)), "color": Color(1.0, 0.9, 0.7), "energy": 0.9, "radius": 170.0, "flicker": false})
	m.lights.append({"pos": m.cell_center(a.get_center()), "color": Color(1.0, 0.8, 0.5), "energy": 0.7, "radius": 110.0, "flicker": true})
	_raiders(r, rng.randi_range(4, 5), g)
	_elite(r, g, "rl75")
	_elite(a, g)
	_sniper(r, g)


## A ranger's lookout with a hut at its foot.
func _poi_firewatch(r: Rect2i) -> void:
	m.pois.append({"name": "瞭望塔", "rect": r})
	m.paint_disc(m.cell_center(r.get_center()), 90, MapData.T.DIRT)
	var g := m.pois.size()
	_thing("lookout", r.position + Vector2i(11, 2))
	var hut := Rect2i(r.position + Vector2i(1, 4), Vector2i(8, 7))
	_building(hut, 2, MapData.T.WOOD, 0.08, 2)
	_container("cabinet", _free_inside(hut), "crate", 3)
	_container("tech", _free_inside(hut), "ammo_box", 2)
	_thing("woodpile", r.position + Vector2i(11, 8))
	m.lights.append({"pos": m.cell_center(hut.get_center()), "color": Color(1.0, 0.8, 0.5), "energy": 0.7, "radius": 110.0, "flicker": true})
	_raiders(r, rng.randi_range(1, 2), g)
	_sniper(Rect2i(r.position + Vector2i(9, 6), Vector2i(5, 4)), g)


## Radiation hotspots in the woods: a dead clearing with yellowed ground, bare trees, rusty barrels, a green
## glow and a lead-sealed stash at the centre. Warning signs at the edge.
func _rad_zones() -> void:
	var n := (5 if m.cw >= 250 else rng.randi_range(2, 3)) if m.cw >= 160 else rng.randi_range(1, 2)
	for i in n:
		for tries in 80:
			var p := Vector2(rng.randf_range(300, m.px_size().x - 300), rng.randf_range(300, m.px_size().y - 300))
			var r := rng.randf_range(100.0, 135.0)
			if not _far_from_start(p, 700.0) or dist_to_road(p) < r * 0.7:
				continue
			var ok := true
			for z in m.rad_zones:
				if z.pos.distance_to(p) < 520.0:
					ok = false
			var c := m.cell_of(p)
			var k := int(r / MapData.CELL * 0.75)
			var rc := Rect2i(c - Vector2i(k, k), Vector2i(k * 2 + 1, k * 2 + 1))
			if not ok or not _free(rc, 1) or m.is_solid(c):
				continue
			for q in [p, p + Vector2(r, 0), p - Vector2(r, 0), p + Vector2(0, r), p - Vector2(0, r)]:
				if m.t_at_px(q) == MapData.T.WATER:
					ok = false
			if not ok:
				continue
			reserved.append(rc)
			m.rad_zones.append({"pos": p, "r": r, "power": rng.randf_range(3.0, 5.5), "seen": false})
			m.containers.append({"kind": "radstash", "pos": m.cell_center(c), "sprite": "",
				"loot": Items.roll_loot("radstash", rng.randi_range(2, 4), rng)})
			m.set_solid(c)
			for b in rng.randi_range(3, 5):
				var bc := c + Vector2i(rng.randi_range(-3, 3), rng.randi_range(-3, 3))
				if bc != c and not m.is_solid(bc):
					m.props.append({"kind": "barrel", "pos": m.cell_center(bc), "sprite": "barrel_rust"})
					m.set_solid(bc)
			for b in rng.randi_range(4, 6):
				var q: Vector2 = p + Vector2.from_angle(rng.randf() * TAU) * r * rng.randf_range(0.35, 0.95)
				var qc := m.cell_of(q)
				if m.in_bounds(qc) and not m.is_solid(qc) and m.t_at_px(q) == MapData.T.GRASS:
					m.props.append({"kind": "deadtree", "pos": q, "var": rng.randi() % 16})
					m.set_solid(qc)
			m.lights.append({"pos": p, "color": Color(0.55, 1.0, 0.35), "energy": 0.7, "radius": 150.0})
			var a0 := rng.randf() * TAU
			for b in 3:
				var a := a0 + b * TAU / 3.0 + rng.randf_range(-0.4, 0.4)
				var sc := m.cell_of(p + Vector2.from_angle(a) * (r + 10.0))
				if m.in_bounds(sc) and not m.is_solid(sc):
					m.props.append({"kind": "radsign", "pos": m.cell_center(sc), "rot": a})
			break


func _road_cars() -> void:
	# a few wrecks along the roads
	for i in 7:
		for tries in 60:
			var p := Vector2(rng.randf_range(100, m.px_size().x - 100), rng.randf_range(100, m.px_size().y - 100))
			if dist_to_road(p) > 12.0:
				continue
			var c := m.cell_of(p)
			if not _free(Rect2i(c - Vector2i(2, 1), Vector2i(4, 3)), 1):
				continue
			reserved.append(Rect2i(c - Vector2i(2, 1), Vector2i(4, 3)))
			_car(c)
			break


# ------------------------------------------------------------------ extracts / spawn
func _edge_point(side: int, g: RandomNumberGenerator = null) -> Vector2:
	if g == null:
		g = rng
	var sz := m.px_size()
	match side:
		0: return Vector2(g.randf_range(160, sz.x - 160), 40)
		1: return Vector2(sz.x - 40, g.randf_range(160, sz.y - 160))
		2: return Vector2(g.randf_range(160, sz.x - 160), sz.y - 40)
		_: return Vector2(40, g.randf_range(160, sz.y - 160))


func _clear_area(p: Vector2, r: float) -> void:
	reserved.append(Rect2i(m.cell_of(p - Vector2(r, r)), Vector2i(int(r * 2 / C), int(r * 2 / C))))


func _far_from_start(p: Vector2, d: float) -> bool:
	for s: Vector2 in m.starts if whole else [m.player_spawn]:
		if p.distance_to(s) < d:
			return false
	return true


## Level files: six places to begin at and eight to leave by, spread round the edge.
func _all_ways() -> void:
	var sz := m.px_size()
	var spots: Array = []
	var place := func(side: int, away: float) -> Vector2:
		for k in 400:
			var p := _edge_point(side)
			var ok := not m.is_solid(m.cell_of(p))
			for q: Vector2 in spots:
				ok = ok and q.distance_to(p) > away * (1.0 - k / 500.0)
			if ok:
				spots.append(p)
				_clear_area(p, 60)
				return p
		return Vector2(40, sz.y * 0.5)
	for q: Array in [[0, "信号烟"], [2, "林场小路"], [1, "旧铁路桥"], [3, "河滩渡口"], [0, "猎人小径"], [2, "伐木道口"], [1, "护林员哨卡"], [3, "铁路隧道"]]:
		var e := {"pos": place.call(q[0], 620.0), "name": q[1]}
		if q[1] == "护林员哨卡":
			e.merge({"need": "money", "cost": 2500})
		elif q[1] == "铁路隧道":
			e.merge({"need": "key", "key": "key_tunnel"})
		m.exits.append(e)
	for side in [0, 2, 1, 3, 0, 2]:
		m.starts.append(place.call(side, 420.0))
	m.player_spawn = m.starts[0]
	m.extracts = m.exits.slice(0, 3)


func _extracts() -> void:
	if whole:
		_all_ways()
		return
	var sides := [0, 1, 2, 3]
	_shuffle(sides)
	m.player_spawn = _edge_point(sides[0])
	# make sure spawn isn't in water
	for i in 20:
		if not m.is_solid(m.cell_of(m.player_spawn)):
			break
		m.player_spawn = _edge_point(sides[0])
	_clear_area(m.player_spawn, 60)
	var names := ["信号烟", "旧铁路桥", "林场小路"]
	for i in (3 if m.cw >= 160 else 2):
		var p := _edge_point(sides[i + 1])
		for k in 20:
			if not m.is_solid(m.cell_of(p)):
				break
			p = _edge_point(sides[i + 1])
		m.extracts.append({"pos": p, "name": names[i]})
		_clear_area(p, 50)
		m.lights.append({"pos": p + Vector2(0, -10), "color": Color(0.4, 1.0, 0.55), "energy": 0.9, "radius": 140.0, "flicker": false})
	# one special extract: a ranger post that wants money, or a locked railway tunnel that wants a key.
	# Its own rng, so the rest of the map stays the same for a given seed.
	var g := RandomNumberGenerator.new()
	g.seed = hash(str(rng.seed) + "/special_extract")
	var paid := g.randf() < 0.5
	var tunnel := "tunnel" in must
	if tunnel:
		paid = false
	for k in (400 if tunnel else 40):
		var sp := _edge_point(sides[1 + g.randi() % 3], g)
		if m.is_solid(m.cell_of(sp)) or sp.distance_to(m.player_spawn) < 700.0:
			continue
		var crowded := false
		for e in m.extracts:
			if sp.distance_to(e.pos) < 450.0:
				crowded = true
		if crowded and k < 200:
			continue
		if paid:
			m.extracts.append({"pos": sp, "name": "护林员哨卡", "need": "money", "cost": 2500})
		else:
			m.extracts.append({"pos": sp, "name": "铁路隧道", "need": "key", "key": "key_tunnel"})
		_clear_area(sp, 50)
		m.lights.append({"pos": sp + Vector2(0, -10), "color": Color(1.0, 0.72, 0.3) if paid else Color(0.5, 0.7, 1.0),
			"energy": 0.9, "radius": 140.0, "flicker": false})
		break


# ------------------------------------------------------------------ vegetation
func _blocked_for_tree(p: Vector2) -> bool:
	var c := m.cell_of(p)
	if m.is_solid(c):
		return true
	var t := m.t_at_px(p)
	if t != MapData.T.GRASS:
		return true
	for r in reserved:
		if r.grow(3).has_point(c):
			return true
	return false


func _trees() -> void:
	var step := 34.0
	var sz := m.px_size()
	var y := 0.0
	while y < sz.y:
		var x := 0.0
		while x < sz.x:
			var p := Vector2(x, y) + Vector2(rng.randf_range(-14, 14), rng.randf_range(-14, 14))
			var dens := noise.get_noise_2d(p.x * 0.25, p.y * 0.25) * 0.5 + 0.55
			if rng.randf() < dens * dens * 0.75 and not _blocked_for_tree(p) and dist_to_road(p) > 30:
				var size := clampi(int(dens * 3.2 + rng.randf_range(-1.2, 1.2)), 0, 3)
				m.props.append({"kind": "tree", "pos": p, "size": size, "var": rng.randi() % 2})
				m.set_solid(m.cell_of(p))
			x += step
		y += step


func _scatter() -> void:
	var sz := m.px_size()
	for i in int(sz.x * sz.y / 9000.0):
		var p := Vector2(rng.randf_range(0, sz.x), rng.randf_range(0, sz.y))
		if _blocked_for_tree(p):
			continue
		m.props.append({"kind": "bush", "pos": p, "var": rng.randi() % 2})
	# scattered loot stashes / dead stalkers
	for i in int(sz.x * sz.y / 800000.0):
		for k in 20:
			var p := Vector2(rng.randf_range(200, sz.x - 200), rng.randf_range(200, sz.y - 200))
			if _blocked_for_tree(p):
				continue
			var c := m.cell_of(p)
			_container("crate", c, "ammo_box", rng.randi_range(1, 2))
			break


func _hounds() -> void:
	var sz := m.px_size()
	var packs := rng.randi_range(2, 4) + (1 if m.cw >= 160 else 0) + (4 if m.cw >= 250 else 0)
	for i in packs:
		for k in 40:
			var p := Vector2(rng.randf_range(150, sz.x - 150), rng.randf_range(150, sz.y - 150))
			if not _far_from_start(p, 500.0) or m.is_solid(m.cell_of(p)):
				continue
			var n := rng.randi_range(2, 3)
			for j in n:
				var q := p + Vector2(rng.randf_range(-30, 30), rng.randf_range(-30, 30))
				if not m.is_solid(m.cell_of(q)):
					m.enemies.append({"kind": "hound", "pos": q, "group": 100 + i})
			break


func _map_border() -> void:
	# keep a solid border so actors can't leave the map
	for x in m.cw:
		m.set_solid(Vector2i(x, 0))
		m.set_solid(Vector2i(x, m.ch - 1))
	for y in m.ch:
		m.set_solid(Vector2i(0, y))
		m.set_solid(Vector2i(m.cw - 1, y))
