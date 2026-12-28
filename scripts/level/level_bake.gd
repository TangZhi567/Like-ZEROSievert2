class_name LevelBake
extends RefCounted
## Turns a map that has just been built by the map makers and the builders of the 3D view into files: the models into
## res://models, the map into a level scene (Level) in res://levels. Run by scripts/tests/bake.gd (tools/bake.ps1).

const FIELDS := ["windows", "doors", "fences", "marks", "signs", "palisade", "rooms", "roads"]
const FIXED := ["strings", "wires", "person", "gun", "searchlight", "facility"]      # things the game builds itself each time
const THICK := ["tree", "baretree", "deadtree", "barrel", "crate_static", "hay", "campfire", "log", "relaybox"]
const FLAGS := ResourceSaver.FLAG_COMPRESS

var raid: Raid
var view: View3D
var map: MapData
var lv: Level
var dir := ""
var groups := {}                 # name -> Node3D
var mats := {}                   # material of the running game -> the one in the file
var taken := PackedByteArray()   # cells that belong to a thing (the rest of map.solid stays with the grid)
var told := {}                   # what was written, for the log
var names := {}                  # name of a node -> how many there are
var homes: Array = []           # LevelHouse, in the order of Houses3D.list
var stuck: Array = []            # baked parts that belong to a thing: [node, number in map.props]
var of_prop := {}                # number in map.props -> LevelItem
var fresh: MapData               # the map as its maker left it: the raid adds things of its own to some lists


static func _mk(p: String) -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(p))


static func _save(r: Resource, p: String) -> Resource:
	_mk(p.get_base_dir())
	var e := ResourceSaver.save(r, p, FLAGS if p.ends_with(".res") else 0)
	if e != OK:
		push_error("cannot save %s: %s" % [p, error_string(e)])
	r.take_over_path(p)
	return r


# ================================================================== models
## Everything the builders have made so far that has no file yet. Returns how many files were written.
static func models() -> int:
	var n := 0
	var d := ModelLib.DIR + "材质/"
	var m := {}
	for q: Array in [["things", Mats.prop()], ["things_snow", Mats.prop({"snow": 1.0})], ["people", Mats.prop({"own": 1.0, "out": 0.0, "fill": 0.5})],
			["bark", Flora3D.bark_mat(0.55)], ["bark_snow", Flora3D.bark_mat(0.0, 1.0)], ["leaf", Flora3D.leaf_mat()], ["leaf_snow", Flora3D.leaf_mat(1.0)], ["shade", Flora3D.shade_mat()]]:
		var p: String = d + q[0] + ".tres"
		m[q[0]] = load(p) if ResourceLoader.exists(p) else _save(_plain(q[1]), p)
	for key: String in Flora3D._c:
		var am: ArrayMesh = Flora3D._c[key]
		if am.resource_path != "":
			continue
		var cold := "_snow" if key.begins_with("snow") else ""
		for i in am.get_surface_count():
			am.surface_set_material(i, m.shade if key.ends_with("/%d" % Flora3D.SHADE) else (m["bark" + cold] if am.surface_get_name(i) == "wood" else m["leaf" + cold]))
		_save(am, ModelLib.path("flora", key))
		n += 1
	for q: Array in [["things", Models3D.cache, "things"], ["props", Props3D._c, "things"], ["lamps", Lamps3D._c, "things"], ["people", People3D._c, "people"]]:
		for key: String in q[1]:
			var am: ArrayMesh = q[1][key]
			if am == null or am.resource_path != "" or am.get_surface_count() == 0:
				continue
			for i in am.get_surface_count():
				am.surface_set_material(i, m[q[2]])
			_save(am, ModelLib.path(q[0], key))
			n += 1
	return n


## A copy of a material without anything that only exists while the game runs.
static func _plain(m: ShaderMaterial) -> ShaderMaterial:
	var d := ShaderMaterial.new()
	d.shader = m.shader
	d.render_priority = m.render_priority
	for u: Dictionary in m.shader.get_shader_uniform_list():
		var v: Variant = m.get_shader_parameter(u.name)
		if v == null or (v is Texture and (v as Texture).resource_path == ""):
			continue
		d.set_shader_parameter(u.name, v)
	return d


func _mat(m: ShaderMaterial, name_: String) -> ShaderMaterial:
	if not mats.has(m):
		var n := int(names.get("#mat " + name_, 0))
		names["#mat " + name_] = n + 1
		mats[m] = _save(_plain(m), dir + "材质/" + name_ + ("" if n == 0 else str(n + 1)) + ".tres")
	return mats[m]


# ================================================================== the level
func save(r: Raid, file: String, title: String) -> String:
	raid = r
	view = r.view3d
	map = r.map
	fresh = MapGen.new().generate_hub() if r.is_hub() else Regions.generate(map.region, Game.raid_seed)
	map.interacts = fresh.interacts
	dir = LevelLoad.DIR + file + "/"
	var sc := view.scenery
	told["models"] = models()
	lv = Level.new()
	lv.name = title
	lv.地区 = map.region
	lv.名称 = map.zone_name
	for g in ["地面", "墙体", "房屋", "招牌海报", "电线", "围栏窗框", "门", "地被", "边界树林", "树木", "灌木", "家具", "道具", "箱柜", "灯", "敌人", "人物", "出入口", "地点", "光源", "辐射区", "交互点"]:
		var n := Node3D.new()
		n.name = g
		lv.add_child(n)
		groups[g] = n
	taken.resize(map.cw * map.ch)
	for q: Array in [[sc.low_mat, "low"], [sc.tall_mat, "tall"], [sc.in_mat, "in"], [sc.house_mat, "house"], [sc.open_mat, "open"]]:
		_mat(q[0], q[1])
	_houses()
	_baked(view)
	_things()
	for q: Array in stuck:
		var it: LevelItem = of_prop[q[1]]
		q[0].transform = it.get_meta("at").affine_inverse()
		names["贴"] = int(names.get("贴", 0)) + 1
		q[0].name = "贴上去的 %d" % names["贴"]
		it.add_child(q[0])
	for it in of_prop.values():
		it.remove_meta("at")
	_grid()
	_own(lv)
	var ps := PackedScene.new()
	var e := ps.pack(lv)
	if e == OK:
		e = ResourceSaver.save(ps, LevelLoad.path(file), ResourceSaver.FLAG_COMPRESS)
	_preview()
	told["nodes"] = _count(lv)
	lv.free()
	var lost := _compare(LevelLoad.read(file))
	return "%s: %s%s" % [error_string(e) if lost == "" else "LOST", told, lost]


## Read back what was written: the same ground to walk on, the same things?
func _compare(b: MapData) -> String:
	var out := ""
	var diff := 0
	var first := Vector2i(-1, -1)
	for i in map.solid.size():
		if map.solid[i] != b.solid[i]:
			diff += 1
			if first.x < 0:
				first = Vector2i(i % map.cw, i / map.cw)
	if diff > 0:
		out += " | %d cells differ, first %s" % [diff, first]
	for k in ["terrain", "walls", "inside"]:
		if map.get(k) != b.get(k):
			out += " | %s differs" % k
	for k in ["props", "containers", "enemies", "lights", "lamps", "pois", "places", "interacts", "rad_zones", "npcs", "doors", "signs", "windows", "rooms", "marks", "fences"]:
		var n: int = map.get(k).size()
		if b.get(k).size() != n:
			out += " | %s %d -> %d" % [k, n, b.get(k).size()]
	return out


func _count(n: Node) -> int:
	var k := 1
	for c in n.get_children():
		k += _count(c)
	return k


func _own(n: Node) -> void:
	for c in n.get_children():
		c.owner = lv
		_own(c)


func _add(group: String, n: Node3D, name_: String, house := 0) -> Node3D:
	names[name_] = int(names.get(name_, 0)) + 1
	n.name = "%s %d" % [name_, names[name_]]
	if house > 0:
		var h: LevelHouse = homes[house - 1]
		n.transform = Transform3D(Basis.IDENTITY, h.数据.origin).affine_inverse() * n.transform
		h.add_child(n)
	else:
		groups[group].add_child(n)
	told[group] = int(told.get(group, 0)) + 1
	return n


# ------------------------------------------------------------------ houses
func _houses() -> void:
	for h: Houses3D.House in view.scenery.walls.houses.list:
		var n := LevelHouse.new()
		var c: Vector2 = Vector2(h.rect.position) + Vector2(h.rect.size) * 0.5 if h.rect.has_area() else h.cover.get_center()
		n.数据 = {"rect": h.rect, "origin": Vector3(c.x, 0, c.y), "cover": h.cover, "mask": PackedByteArray(), "lamps": []}
		n.position = n.数据.origin
		homes.append(n)
		_add("房屋", n, "加油站雨棚" if not h.rect.has_area() else (h.name_ if h.name_ != "" else "房子"))


## The house (+ 1) something at p (px) belongs to; near: things fixed to the outside of its walls count too.
func _home(p: Vector2, near := false) -> int:
	var c := map.cell_of(p)
	var at: PackedInt32Array = view.scenery.walls.houses.at
	for d: Vector2i in ([Vector2i.ZERO, Vector2i(0, -1), Vector2i(-1, 0), Vector2i(1, 0), Vector2i(0, 1)] if near else [Vector2i.ZERO]):
		if map.in_bounds(c + d) and at[(c.y + d.y) * map.cw + c.x + d.x] > 0:
			return at[(c.y + d.y) * map.cw + c.x + d.x]
	return 0


## Takes the houses out of the grid: each carries its own cells, what is left below it is the ground around it.
func _cut(g: LevelGrid) -> void:
	var at: PackedInt32Array = view.scenery.walls.houses.at
	for i in homes.size():
		var d: Dictionary = homes[i].数据
		var r: Rect2i = d.rect
		for k in ["walls", "inside", "solid", "terrain"]:
			d[k] = PackedInt32Array() if k == "walls" else PackedByteArray()
		var round_ := {}
		for y in range(r.position.y - 2, r.end.y + 2):
			for x in range(r.position.x - 2, r.end.x + 2):
				var c := Vector2i(x, y)
				if map.in_bounds(c) and _home(Vector2(c) * 16.0) == 0 and map.wall_at(c) < 0:
					var t := map.get_t(x * 2, y * 2)
					round_[t] = int(round_.get(t, 0)) + 1
		var below: int = MapData.T.SNOW if map.snowy() else MapData.T.GRASS
		for t in round_:
			if round_[t] > round_.get(below, 0):
				below = t
		for y in range(r.position.y, r.end.y):
			for x in range(r.position.x, r.end.x):
				var k := y * map.cw + x
				var mine := at[k] == i + 1
				d.mask.append(int(mine))
				d.walls.append(g.walls[k])
				d.inside.append(g.inside[k])
				d.solid.append(g.solid[k])
				for q in 4:
					var tk := (y * 2 + q / 2) * map.cw * 2 + x * 2 + q % 2
					d.terrain.append(g.terrain[tk])
					if mine:
						g.terrain[tk] = below
				if mine:
					g.walls[k] = -1
					g.inside[k] = 0
					g.solid[k] = 0
		for k in ["windows", "rooms", "doors", "signs", "marks"]:
			d[k] = {} if k == "windows" else []
	for c: Vector2i in map.windows:
		var h := _home(Vector2(c) * 16.0)
		if h > 0:
			homes[h - 1].数据.windows[c] = map.windows[c]
	var of := {"rooms": func(q): return _home(Vector2(q.get_center()) * 16.0), "doors": func(q): return _home(q.pos, true),
		"signs": func(q): return 0 if q.get("high", false) else _home(q.pos, true), "marks": func(q): return _home(q[0].get_center())}
	g.rest["windows"] = map.windows.duplicate()
	for c in g.rest.windows.keys():
		if _home(Vector2(c) * 16.0) > 0:
			g.rest.windows.erase(c)
	for k: String in of:
		var stay: Array = []
		for q in map.get(k):
			var h: int = of[k].call(q)
			if h > 0:
				homes[h - 1].数据[k].append(q)
			else:
				stay.append(q)
		g.rest[k] = stay


# ------------------------------------------------------------------ what the builders have put together
const PLACE := {"walls": ["墙体", "墙"], "fronts": ["房屋", "墙面"], "roofs": ["房屋", "屋顶"], "wires": ["电线", "电线"], "dress": ["招牌海报", "海报"],
	"signs": ["招牌海报", "招牌"], "fences": ["围栏窗框", "围栏"], "doors": ["门", "门"], "cover": ["地被", "地被"]}


func _baked(n: Node) -> void:
	for c in n.get_children():
		if c.has_meta("kind"):
			_take(c)
		_baked(c)


func _take(n: GeometryInstance3D) -> void:
	var kind: String = n.get_meta("kind")
	var at: Array = PLACE[kind]
	var house := int(n.get_meta("h", 0))
	if kind in ["doors", "signs"]:
		var p := Vector2(n.global_position.x, n.global_position.z) * 16.0
		house = 0 if kind == "signs" and _high(p) else _home(p, true)
	var d: GeometryInstance3D
	var nm: String = at[1]
	if n is MultiMeshInstance3D:
		d = MultiMeshInstance3D.new()
		var mm: MultiMesh = n.multimesh
		if kind == "cover":
			var k: Array = n.get_meta("k")
			nm = "地被影子" if k[2] == Flora3D.SHADE else "地被"
			mm = mm.duplicate()
			mm.mesh = Flora3D.mesh(k[0], k[1], k[2])
		(d as MultiMeshInstance3D).multimesh = mm
	else:
		d = MeshInstance3D.new()
		d.mesh = n.mesh
		if kind == "roofs":
			nm = {"up": "屋顶", "poster": "海报", "mark": "字迹"}[n.get_meta("mat")]
		if kind != "doors":
			_save(n.mesh, dir + "%s_%03d.res" % [kind, int(names.get("#" + kind, 0))])
			names["#" + kind] = int(names.get("#" + kind, 0)) + 1
	d.cast_shadow = n.cast_shadow
	if n.material_override:
		d.material_override = _mat(n.material_override, {"up": "roof", "low": "front" if kind == "fronts" else "low"}.get(n.get_meta("mat"), n.get_meta("mat")))
	for k in ["kind", "mat", "k"]:
		if n.has_meta(k):
			d.set_meta(k, n.get_meta(k))
	d.transform = n.global_transform
	if kind == "dress" and int(n.get_meta("k")) >= 0:
		stuck.append([d, int(n.get_meta("k"))])
	else:
		_add(at[0], d, nm, house)


func _high(p: Vector2) -> bool:
	return map.signs.any(func(s): return s.get("high", false) and s.pos.distance_to(p) < 4.0)


# ------------------------------------------------------------------ what can be moved
func _cells(pr: Dictionary) -> Array:
	var c := map.cell_of(pr.pos)
	var p: Vector2 = pr.pos
	var r := Rect2i(c, Vector2i.ONE)
	match str(pr.kind):
		"model":
			if int(Models3D.INFO[pr.m][2]) == 0:
				return []
			r = Rect2i(((p / 16.0) - Vector2(pr.size) * 0.5).round(), pr.size)
		"static":
			var a := map.cell_of(p - Vector2(pr.col.x * 0.5 - 4.0, 0))
			r = Rect2i(a, Vector2i(map.cell_of(p + Vector2(pr.col.x * 0.5 - 4.0, 0)).x - a.x + 1, 1))
		"tractor":
			r = Rect2i(c - Vector2i(1, 0), Vector2i(3, 1))
		"mast", "watertower":
			r = Rect2i(map.cell_of(p - Vector2(8, 8)), Vector2i(2, 2))
		"boxcar":
			r = Rect2i(map.cell_of(p - Vector2(float(pr.len) * 8.0 - 4.0, 12.0)), Vector2i(int(pr.len), 2))
		_:
			if not pr.kind in THICK:
				return []
	var out: Array = []
	for y in range(r.position.y, r.end.y):
		for x in range(r.position.x, r.end.x):
			out.append(Vector2i(x, y))
	return out


## The cells a thing blocks, counted from its own; they are no longer the grid's.
func _block(p: Vector2, cells: Array) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for c: Vector2i in cells:
		if map.in_bounds(c) and map.is_solid(c) and map.wall_at(c) < 0 and c.x > 0 and c.y > 0 and c.x < map.cw - 1 and c.y < map.ch - 1:
			out.append(c - map.cell_of(p))
			taken[c.y * map.cw + c.x] = 1
	return out


func _item(list: String, group: String, name_: String, d: Dictionary, mesh: Mesh, mat: Material, xf: Variant = null, cells := []) -> LevelItem:
	var it := LevelItem.new()
	it.类别 = list
	it.数据 = d.duplicate(true)
	it.数据.erase("pos")
	it.mesh = mesh
	it.material_override = mat
	if xf is Transform3D:
		it.transform = xf
	it.position.x = d.pos.x / 16.0
	it.position.z = d.pos.y / 16.0
	it.原朝向 = it.rotation.y
	it.占地 = _block(d.pos, cells)
	if it.数据.has("look"):
		it.数据.look = it.数据.look.slice(0, 2)      # (where and how it stands is said by the node)
	var house := 0
	if list in ["pois", "starts", "exits", "rad_zones"] or group == "边界树林":
		if list == "pois":
			for i in homes.size():
				if homes[i].数据.rect.encloses(Rect2i(((d.pos / 16.0) - Vector2(d.size) * 0.5).round(), d.size)):
					house = i + 1
	else:
		house = _home(d.pos, list == "lamps")
	it.set_meta("at", it.transform)
	_add(group, it, name_, house)
	return it


const NAMES := {"tree": "树", "baretree": "秃树", "deadtree": "枯树", "bush": "灌木", "barrel": "油桶", "crate_static": "木箱(空)", "campfire": "篝火", "log": "坐木", "hay": "草垛",
	"tractor": "拖拉机", "radsign": "辐射牌", "mast": "铁塔", "relaybox": "机柜", "rails": "铁轨", "boxcar": "车厢", "watertower": "水塔", "rubble": "碎石",
	"car_wreck": "汽车残骸", "sandbags": "沙袋", "logpile": "原木堆", "fuel_pump": "油泵"}


const THINGS := {"barrel": "油桶", "rug": "地毯", "sofa": "沙发", "armchair": "扶手椅", "table": "桌子", "chair": "椅子", "bed": "床", "bunk": "双层床", "wardrobe": "衣柜", "fridge": "冰箱", "stove": "炉子", "kitchen": "灶台", "tv": "电视", "cabinet": "柜子", "bookshelf": "书架", "desk": "办公桌", "toybox": "玩具箱", "filecab": "文件柜", "hbed": "病床", "medcab": "药柜", "screen": "屏风", "counter": "柜台", "benchin": "长椅", "optable": "手术台", "labbench": "实验台", "shelf": "货架", "pallet": "托盘", "locker": "更衣柜", "toolrack": "工具架", "tyres": "轮胎堆", "labcab": "仪器柜", "tank": "储罐", "console": "控制台", "blackboard": "黑板", "sdesk": "课桌", "shopshelf": "商店货架", "safe3": "保险柜", "rack": "机柜架", "leadbox": "铅箱", "statue": "雕像", "bench": "公园长椅", "tent3": "帐篷", "luggage": "行李", "barrier": "路障", "bus": "公交车", "flagpole": "旗杆", "lamp": "路灯", "hoop": "篮球架", "swing": "秋千", "slide": "滑梯", "seesaw": "跷跷板", "climber": "攀爬架", "sandbox": "沙坑", "snowman": "雪人", "ambul": "救护车", "kiosk": "报刊亭", "bin": "垃圾桶", "car_a": "轿车甲", "car_b": "轿车乙", "car_c": "轿车丙", "pcar": "警车", "dumpster": "垃圾箱", "truck": "卡车", "cont_a": "集装箱甲", "cont_b": "集装箱乙", "cont_c": "集装箱丙", "woodpile": "柴堆", "shedbox": "小棚子", "breaker": "电闸箱", "transformer": "变压器", "pole": "电线杆", "fountain": "喷泉", "whitetower": "发射塔", "txconsole": "发射控制台", "sandbag": "沙袋墙", "genset": "发电机", "flood": "探照灯架", "watchtower": "岗楼", "hedgehog": "拒马", "busstop": "公交站", "woodcrate": "木箱", "ammobox": "弹药箱", "firebarrel": "火桶", "bivouac": "露营棚", "spool": "电缆盘", "stump": "树桩", "cargo": "货堆", "laundry": "晾衣绳", "board": "告示牌", "duck": "木栈板", "litpole": "带灯木杆", "jerry": "汽油罐", "kettle": "吊锅", "pickup": "皮卡", "camptable": "折叠桌", "dummy": "靶子", "lookout": "瞭望台", "plankbench": "木板凳"}
const SPOTS := {"relay_tap": "接监听器的机柜", "clinic": "诊所", "breaker_0": "电闸一", "breaker_1": "电闸二", "breaker_2": "电闸三", "station": "火车站", "gate": "大门", "substation": "变电站", "square": "镇广场", "institute": "研究所", "lab": "研究楼", "server": "机房", "vault": "样本库", "cold": "样本冷库", "admin": "行政楼", "plant": "配电房", "breach": "围墙缺口", "tower": "发射塔", "transmitter": "发射控制台", "yard": "塔下院子", "outpost": "外岗"}


func _things() -> void:
	var sc := view.scenery
	var rest: Array = []
	var boxes := {}                  # index of a thing -> container that belongs to it
	var alone: Array = []
	for i in map.containers.size():
		var c: Dictionary = _box(map.containers[i])
		var best := -1
		var bd := 44.0
		for k in map.props.size():
			var pr: Dictionary = map.props[k]
			if c.has("model") and pr.kind == "model" and pr.pos == c.pos or c.sprite == "" and not c.has("model") and c.kind == "car" and (pr.kind == "tractor" or str(pr.get("sprite", "")) == "car_wreck") and pr.pos.distance_to(c.pos) < bd:
				best = k
				bd = pr.pos.distance_to(c.pos)
		if best >= 0:
			c["off"] = c.pos - map.props[best].pos
			c.erase("pos")
			boxes[best] = c
		else:
			alone.append([i, c])
	for i in map.props.size():
		var pr: Dictionary = map.props[i].duplicate(true)
		pr.erase("node2d")
		if pr.kind in FIXED or pr.get("util", false) or pr.get("kind") == "post":
			if pr.kind != "post":
				rest.append(pr)
			continue
		if boxes.has(i):
			pr["box"] = boxes[i]
		var in_ := map.in_room(map.cell_of(pr.pos))
		var mesh: Mesh
		var mat: Material = null
		var xf := Transform3D.IDENTITY
		var nm: String = NAMES.get(str(pr.get("sprite", pr.kind)), NAMES.get(pr.kind, pr.kind))
		var group := "家具" if in_ else "道具"
		if pr.kind in ["tree", "baretree", "deadtree", "bush"]:
			mesh = Flora3D.mesh(pr.look[0], pr.look[1], Flora3D.FULL)
			xf = pr.look[2]
			group = "灌木" if pr.kind == "bush" else ("边界树林" if pr.get("outside", false) else "树木")
		elif pr.kind == "model":
			mesh = Models3D.mesh(pr.state)
			xf.basis = Basis(Vector3.UP, float(pr.get("yaw", int(pr.rot) * PI * 0.5)))
			mat = _mat(view.town._mat(not in_, str(pr.state).get_slice("#", 0) in Town3D.TALL), "x")
			nm = THINGS.get(pr.m, pr.m)
		elif pr.kind == "rails":
			mesh = Props3D.rails(float(pr.len) / 16.0)
			mat = _mat(sc.low_mat, "low")
		elif pr.kind == "boxcar":
			mesh = Props3D.boxcar(float(pr.len), pr.col, bool(pr.open), int(pr.sd))
			mat = _mat(sc.tall_mat, "tall")
		else:
			mesh = Props3D.mesh(pr.look[0], pr.look[1])
			xf = pr.look[2]
			mat = _mat(sc._mat_at(pr.pos, pr.kind in ["tractor", "mast", "watertower"] or str(pr.get("sprite", "")) == "fuel_pump"), "x")
		of_prop[i] = _item("props", group, nm, pr, mesh, mat, xf, _cells(pr))
	for q: Array in alone:
		var lb: LootBox = raid.boxes[q[0]]
		for bn: Array in sc.box_nodes:
			if bn[0] == lb:
				var mi: MeshInstance3D = bn[1]
				q[1]["look"] = _look_of(mi.mesh)
				_item("containers", "箱柜", lb.title, q[1], mi.mesh, _mat(mi.material_override, "x"), mi.transform, [map.cell_of(q[1].pos)])
	var posts := {}
	for pr in map.props:
		if pr.kind == "post":
			posts[pr.pos] = pr.r
	for l: Dictionary in map.lamps:
		var d := l.duplicate(true)
		if posts.has(d.pos):
			d["post"] = posts[d.pos]
		var mesh: Mesh = Models3D.mesh("firebarrel") if d.kind == "drum" else Lamps3D.mesh(d.kind, int(d.get("v", 0)))
		var xf := Transform3D(Basis(Vector3.UP, d.yaw), Vector3(0, d.h, 0))
		_item("lamps", "灯", {"post": "路灯", "solar": "太阳能灯", "hook": "挂灯", "nail": "壁挂马灯", "lantern": "马灯", "candles": "蜡烛", "shrine": "神龛", "wall": "壁灯", "bulb": "灯泡",
			"tripod": "三脚灯", "beacon": "警示灯", "signal": "信号灯", "traffic": "红绿灯", "drum": "火桶"}.get(d.kind, d.kind), d, mesh, _mat(sc.low_mat, "low"), xf, [map.cell_of(d.pos)] if d.has("post") else [])
	_marks()
	names["#rest"] = rest


func _look_of(mesh: Mesh) -> Array:
	for key: String in Props3D._c:
		if Props3D._c[key] == mesh:
			return [key.get_slice(" ", 0), int(key.get_slice(" ", 1)), null]
	return ["cabinet", 0, null]


## A container without what lies in it: how many things, and which of them somebody put there on purpose.
func _box(c: Dictionary) -> Dictionary:
	var d := c.duplicate(true)
	var n := 0
	var extra: Array = []
	for l: Dictionary in d.loot:
		if l.id in ["waybill", "relay_module", "med_records"]:
			extra.append([l.id, {"waybill": 0.7, "relay_module": 0.8, "med_records": 1.0}[l.id]])
		else:
			n += 1
	d.erase("loot")
	d["n"] = maxi(1, n)
	if not extra.is_empty():
		d["extra"] = extra
	if not c.has("model") and c.kind == "crate" and c.sprite != "":
		d["maybe"] = 0.2
	return d


# ------------------------------------------------------------------ what only the game sees
static func _glass(col: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = col
	return m


func _label(it: Node3D, text: String, y: float, col := Color(1, 0.9, 0.55), px := 0.012) -> void:
	var l := Label3D.new()
	l.name = "字"
	l.text = text
	l.position.y = y
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.no_depth_test = true
	l.modulate = col
	l.font_size = 64
	l.outline_size = 16
	l.pixel_size = px
	it.add_child(l)


func _marks() -> void:
	var ball := SphereMesh.new()
	ball.radius = 0.22
	ball.height = 0.44
	var pole := CylinderMesh.new()
	pole.top_radius = 0.6
	pole.bottom_radius = 0.6
	pole.height = 3.0
	var post := func(y: float) -> Transform3D: return Transform3D(Basis.IDENTITY, Vector3(0, y, 0))
	for e: Dictionary in map.enemies:
		var d := e.duplicate(true)
		if d.get("card", false) or str(d.kind) in ["raider_sniper", "tower_sniper", "tower_officer"]:
			d["always"] = true
		if int(d.group) >= 100 and int(d.group) < 900:
			d["roams"] = true
		var mesh: Mesh = ball
		if e.kind == "hound":
			mesh = _beast()
		elif People3D.LOOKS.has(e.kind) or e.kind in ["screamer", "brute"]:
			mesh = People3D.mesh(e.kind)
		elif e.kind == "mutant":
			mesh = People3D.mesh("mutant_0")
		if mesh.resource_path == "" and mesh != ball:
			models()
		var it := _item("enemies", "敌人", str(Foes.of(e.kind).get("name", e.kind)), d, mesh, null)
		_label(it, str(Foes.of(e.kind).get("name", e.kind)), 2.1, Color(1.0, 0.55, 0.45), 0.006)
	var green := _glass(Color(0.4, 1.0, 0.55, 0.35))
	var amber := _glass(Color(1.0, 0.75, 0.3, 0.35))
	var blue := _glass(Color(0.4, 0.7, 1.0, 0.35))
	for i in maxi(1, map.starts.size()):
		var p: Vector2 = map.starts[i] if i < map.starts.size() else map.player_spawn
		_label(_item("starts", "出入口", "出生点", {"pos": p}, pole, blue, post.call(1.5)), "出生点", 2.4, Color(0.6, 0.85, 1.0), 0.02)
	for e: Dictionary in map.exits:
		_label(_item("exits", "出入口", e.name, e, pole, amber if e.has("need") else green, post.call(1.5)), "撤离点：" + e.name, 2.4, Color(0.6, 1.0, 0.7), 0.02)
	var sheet := _glass(Color(1.0, 0.85, 0.4, 0.1))
	for q: Dictionary in map.pois:
		var r: Rect2i = q.rect
		var bm := BoxMesh.new()
		bm.size = Vector3(r.size.x, 0.1, r.size.y)
		var it := _item("pois", "地点", q.name, {"name": q.name, "size": r.size, "pos": (Vector2(r.position) + Vector2(r.size) * 0.5) * 16.0}, bm, sheet, post.call(0.06))
		_label(it, q.name, 6.0, Color(1, 0.9, 0.55), 0.03)
	for k: String in map.places:
		_label(_item("places", "地点", "剧情点：" + SPOTS.get(k, k), {"name": k, "pos": map.places[k]}, ball, amber, post.call(0.3)), SPOTS.get(k, k), 0.6, Color(1, 0.8, 0.4), 0.006)
	for q: Dictionary in map.npcs:
		var mesh: Mesh = People3D.mesh(q.kind)
		if mesh.resource_path == "":
			models()
		_label(_item("npcs", "人物", q.name, q, mesh, null), q.name, 2.2, Color(0.7, 1.0, 0.7), 0.006)
	for q: Dictionary in map.interacts:
		_label(_item("interacts", "交互点", str(q.label).get_slice("（", 0), q, ball, blue, post.call(0.8)), str(q.label), 0.5, Color(0.7, 0.9, 1.0), 0.004)
	var glow := _glass(Color(1.0, 0.8, 0.4, 0.8))
	for l: Dictionary in map.lights:
		_item("lights", "光源", "光", l, ball, glow, post.call(float(view.scenery.lamp_h.get(Vector2i(l.pos), 1.9))))
	var sick := _glass(Color(0.6, 1.0, 0.3, 0.14))
	for z: Dictionary in map.rad_zones:
		var cm := CylinderMesh.new()
		cm.top_radius = z.r / 16.0
		cm.bottom_radius = cm.top_radius
		cm.height = 0.5
		_label(_item("rad_zones", "辐射区", "辐射区", z, cm, sick, post.call(0.25)), "辐射区", 2.0, Color(0.7, 1.0, 0.4), 0.02)


static func _beast() -> Mesh:
	People3D._c["hound"] = Beast3D.body_mesh()
	return People3D._c["hound"]


# ------------------------------------------------------------------ the rest
func _grid() -> void:
	var g := LevelGrid.new()
	g.cw = map.cw
	g.ch = map.ch
	g.terrain = map.terrain.duplicate()
	g.walls = map.walls.duplicate()
	g.inside = map.inside.duplicate()
	var s := map.solid.duplicate()
	for i in s.size():
		if taken[i]:
			s[i] = 0
	g.solid = s
	for k: String in FIELDS:
		g.rest[k] = map.get(k)
	g.rest["props"] = names["#rest"]
	var ho := view.scenery.walls.houses
	var lamps: Array = []
	for l: Array in ho.lamps:
		var h := _home(Vector2(l[0].position.x, l[0].position.z) * 16.0, true)
		lamps.append([l[0].position, l[0].light_color, l[0].omni_range, l[1], l[2], l[3]])
		homes[maxi(h, 1) - 1].数据.lamps.append(lamps[-1])
	var hot: Array = []
	for c in view.scenery.get_children():
		if c is Wires3D:
			hot = c.hot
	g.view = {"hot": hot}
	_cut(g)
	_save(g, dir + "grid.res")
	lv.网格 = g


## Only for the editor (Level loads it there): the ground as the graphics card has worked it out, and some daylight.
func _preview() -> void:
	var root := Node3D.new()
	root.name = "预览"
	var sc := view.scenery
	var m := _plain(sc.ground_mat)
	m.set_shader_parameter("terrain", _tex(sc.terrain_tex.get_image(), "terrain"))
	m.set_shader_parameter("cover", _tex(sc.cover_tex.get_image(), "cover"))
	var got := [null, null, null]
	if sc.land.gpu.ok():
		Gpu.run(func() -> void:
			for i in 3:
				got[i] = sc.land.gpu.rd.texture_get_data(sc.land.raw[i], 0))
		RenderingServer.force_sync()
		for i in 3:
			var im := Image.create_from_data(sc.land.w, sc.land.h, false, Image.FORMAT_RGBAH if i == 0 else Image.FORMAT_RGBA8, got[i])
			im.resize(sc.land.w / 2, sc.land.h / 2, Image.INTERPOLATE_BILINEAR)
			m.set_shader_parameter(["land", "stuff", "veg"][i], _tex(im, ["land", "stuff", "veg"][i]))
	var mk: Texture2D = sc.ground_mat.get_shader_parameter("marks")
	if mk:
		m.set_shader_parameter("marks", _tex(mk.get_image(), "marks"))
	_save(m, dir + "preview/ground.tres")
	var pm := PlaneMesh.new()
	pm.size = sc.size + Vector2(90, 90)
	var mi := Mats.put(root, pm, m, Vector3(sc.size.x * 0.5, 0, sc.size.y * 0.5), 0.0, false)
	mi.name = "地面"
	mi.set_instance_shader_parameter("relief", 0.0)
	var sun := DirectionalLight3D.new()
	sun.name = "太阳"
	sun.rotation_degrees = Vector3(-48, -58, 0)
	sun.light_color = Color(1.0, 0.92, 0.8)
	sun.light_energy = 2.2
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 160.0
	root.add_child(sun)
	var we := WorldEnvironment.new()
	we.name = "天空"
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.35, 0.4, 0.46)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.72, 0.8, 0.92)
	env.ambient_light_energy = 0.9
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = 1.2
	we.environment = env
	root.add_child(we)
	for c in root.get_children():
		c.owner = root
	var ps := PackedScene.new()
	ps.pack(root)
	ResourceSaver.save(ps, dir + "preview/preview.scn", ResourceSaver.FLAG_COMPRESS)
	root.free()


func _tex(im: Image, name_: String) -> ImageTexture:
	return _save(ImageTexture.create_from_image(im), dir + "preview/%s.res" % name_) as ImageTexture
