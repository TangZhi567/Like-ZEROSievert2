class_name Town3D
extends Node3D
## The town's part of the 3D view: model props (Models3D), fences, window frames, doors, the signs over gates, the lamps
## that come on with the mains, and the status lamps on devices. Made by View3D for maps that have any of it.
## (Signs of houses: Houses3D; poles and wires: Wires3D; posters on everything else: Dress3D.)

const CHUNK := 32            # m: models of a kind are drawn together in squares of this size, what is out of sight costs nothing

## Models higher than a man get the see-through hole when they stand in front of the player.
const TALL := ["wardrobe", "fridge", "kitchen", "bookshelf", "medcab", "screen", "shelf", "locker", "toolrack", "labcab", "tank", "rack",
	"shopshelf", "statue", "tent3", "bus", "ambul", "kiosk", "truck", "cont_a", "cont_b", "cont_c", "shedbox", "transformer", "genset",
	"watchtower", "whitetower", "busstop", "column", "slide", "swing", "breaker", "lookout", "pickup", "laundry", "litpole", "board", "bivouac", "cargo"]

var view: View3D
var raid: Raid
var scenery: Scenery3D
var door_nodes := {}        # door id -> Node3D
var sign_nodes: Array = []  # [Node3D, position px]
var lamps := {}             # device id -> [MeshInstance3D, colour]
var power := 0.0            # 0..1, follows Game.flags.power


func setup(v: View3D, sc: Scenery3D) -> void:
	view = v
	scenery = sc
	raid = v.raid


func build() -> void:
	power = 1.0 if Game.flags.get("power", false) else 0.0
	var map: MapData = raid.map
	if map.snowy() and map.level == null:
		Dress3D.choose(map)
	var groups := {}
	for pr in map.props:
		if pr.kind == "model" and not pr.get("util", false):
			var under := map.in_room(map.cell_of(pr.pos))
			var nm: String = pr.get("dress", pr.m)
			if pr.has("state"):                  # baked: which of its looks it has
				nm = pr.state
			elif nm == pr.m and not (under and not map.palisade.is_empty()):      # the camp's rooms are kept
				nm = Models3D.variant(nm, View3D.to3(pr.pos))
			pr["state"] = nm
			var key := [nm, under, int(pr.pos.x) / 16 / CHUNK, int(pr.pos.y) / 16 / CHUNK]    # no snow under a roof
			groups.get_or_add(key, []).append(Transform3D(Basis(Vector3.UP, float(pr.get("yaw", int(pr.rot) * PI * 0.5))), View3D.to3(pr.pos)))
	for key: Array in groups:
		_multi(key[0], groups[key], _mat(not key[1], str(key[0]).get_slice("#", 0) in TALL))
	if map.level:
		for n: MultiMeshInstance3D in map.level.take("fences"):
			n.material_override = _mat(true, false) if n.get_meta("mat") == "low" else scenery.house_mat
			add_child(n)
		for n: MeshInstance3D in map.level.take("signs"):
			n.material_override = scenery.low_mat
			add_child(n)
			sign_nodes.append([n, n.get_meta("k")])
	else:
		_fences()
		_frames()
		_signs()
	_doors()
	_device_lamps()
	if map.snowy():
		Dress3D.new().build(self)
	set_power(power)


## cut: sinks with the walls (doors, window frames).
func _mat(outdoor: bool, tall: bool, cut := false) -> ShaderMaterial:
	if cut:
		return scenery.house_mat
	if not outdoor:
		return scenery.in_mat
	return scenery.tall_mat if tall else scenery.low_mat


func _multi(nm: String, xf: Array, mat: Material, shadow := true) -> MultiMeshInstance3D:
	var mi := Mats.many(self, Models3D.mesh(nm), xf, shadow)
	mi.material_override = mat
	return mi


## One metre of fence between each pair of neighbouring cells.
func _fences() -> void:
	var groups := {}
	for f in raid.map.fences:
		var cells: Array = f.cells
		for i in cells.size() - 1:
			var a: Vector2 = raid.map.cell_center(cells[i])
			var b: Vector2 = raid.map.cell_center(cells[i + 1])
			var ang := 0.0 if absf(b.x - a.x) > absf(b.y - a.y) else -PI * 0.5
			var at := View3D.to3((a + b) * 0.5)
			var lean := (0.07 * sin(at.x * 0.37 + at.z * 0.29) + 0.05 * sin(at.x * 0.11 - at.z * 0.9 + 1.0)) * (0.35 if f.kind == "iron" else 1.0)      # they have been leaning for years, neighbours alike
			groups.get_or_add([Models3D.variant("f_" + f.kind, at), cells[i].x / CHUNK, cells[i].y / CHUNK], []).append(Transform3D(Basis(Vector3.UP, ang) * Basis(Vector3.RIGHT, lean), at))
	for k: Array in groups:
		Mats.tag(_multi(k[0], groups[k], _mat(true, false)), "fences", "low")


func _frames() -> void:
	var groups := {}
	var map: MapData = raid.map
	for c: Vector2i in map.windows:
		var along_x := map.wall_at(c + Vector2i(1, 0)) >= 0 or map.wall_at(c - Vector2i(1, 0)) >= 0
		var h: int = scenery.walls.houses.part_of(c)
		groups.get_or_add([c / CHUNK, 0] if h == 0 else [Vector2i.ZERO, h], []).append(Transform3D(Basis(Vector3.UP, 0.0 if along_x else PI * 0.5), View3D.to3(map.cell_center(c))))
	for k in groups:
		Mats.tag(_multi("w_frame", groups[k], _mat(false, false, true)), "fences", "house", null, k[1])


func _doors() -> void:
	for d in raid.map.doors:
		var n := Node3D.new()
		n.position = View3D.to3(d.pos)
		n.rotation.y = int(d.rot) * PI * 0.5
		add_child(n)
		Mats.tag(Mats.put(n, Models3D.mesh("gate" if d.cells.size() > 4 else "door2"), _mat(false, false, true)), "doors", "house")
		door_nodes[d.id] = n


## The leaf slides aside into the wall.
func open_door(id: String, at_once := false) -> void:
	if not door_nodes.has(id):
		return
	var leaf: Node3D = door_nodes[id].get_child(0)
	var w := 6.9 if leaf.mesh == Models3D.mesh("gate") else 1.92
	if at_once:
		leaf.position = Vector3(w, 0, -0.1)
		return
	var tw := create_tween()
	tw.tween_property(leaf, "position", Vector3(w, 0, -0.1), w * 0.42).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)


## Names over gates and on houses that have no front of their own: letters cut from sheet metal on a painted board.
func _signs() -> void:
	for s in raid.map.signs:
		var high: bool = s.get("high", false)
		if s.get("house", false) and not high:
			continue
		var n := Node3D.new()
		n.position = View3D.to3(s.pos)
		n.rotation.y = int(s.rot) * PI * 0.5
		add_child(n)
		var txt := str(s.text)
		var b := MB.new()
		var g := RandomNumberGenerator.new()
		g.seed = hash(txt)
		if high and not raid.map.palisade.is_empty():      # planks over the camp's gate, the letters are painted on them
			Yard3D.gate_sign(b, txt, txt.length() * 0.8 + 0.55, 2.75, s.col)
		elif high:                                   # on posts beside the gate, above the heads
			var lh := 0.86
			var w := Glyphs3D.width(txt) * lh + 0.9
			b.m(MB.PAINT)
			for k: float in [-1.0, 1.0]:
				b.tube(Vector3(k * (w * 0.5 + 0.1), 0, -0.02), Vector3(k * (w * 0.5 + 0.1), 4.35, -0.02), 0.085, 0.07, Models3D.STEEL_D, 10)
				b.rod(Vector3(k * (w * 0.5 + 0.1), 2.1, -0.02), Vector3(k * (w * 0.5 - 0.7), 2.86, -0.02), 0.05, Models3D.STEEL_D)
			for y: float in [2.82, 4.2]:
				b.box(0, y, -0.02, w + 0.2, 0.09, 0.09, Models3D.STEEL_D, 0.0)
			b.m(MB.CORR)
			b.box(0, 2.91, -0.03, w, 1.28, 0.03, (s.col as Color).lightened(0.12), 0.0)
			Facade3D.letters(b, g, txt, 0.0, 3.12, lh, Color(0.8, 0.78, 0.7), 0.06, -1, txt.length() - 2, 0, false)
			for k in 3:
				Facade3D.goose(b, w * (k - 1) * 0.34, 4.26, Color(0.3, 0.36, 0.34), [1, 3, 0][k])
		else:
			var w := Glyphs3D.width(txt) * 0.66 + 0.5
			Facade3D.board(b, g, txt, -w * 0.5, w * 0.5, 2.45, 0.86, [s.col, (s.col as Color).darkened(0.45), Color(0.8, 0.78, 0.7)])
		var foot: Vector2 = s.pos + Vector2.from_angle(PI * 0.5 - int(s.rot) * PI * 0.5) * -8.0
		Mats.tag(Mats.put(n, b.commit(), scenery.low_mat), "signs", "low", foot)
		sign_nodes.append([n, foot])


# ------------------------------------------------------------------ devices
func _device_lamps() -> void:
	for it in raid.map.interacts:
		if it.kind != "device" or not str(it.id).begins_with("breaker"):
			continue
		set_lamp(str(it.id), Color(1.0, 0.28, 0.2), View3D.to3(it.pos - Vector2(0, 12)) + Vector3(0.3, 1.36, 0.14))


## Small status lamp on a device: red off, green on.
func set_lamp(id: String, col: Color, at := Vector3.INF) -> void:
	if not lamps.has(id):
		if at == Vector3.INF:
			return
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.09, 0.09, 0.05)
		mi.mesh = bm
		mi.position = at
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)
		lamps[id] = mi
	(lamps[id] as MeshInstance3D).material_override = view._glow(col, 2.2)


## k 0..1: how brightly everything that hangs on the town's mains glows (View3D hands it to the shaders).
func set_power(k: float) -> void:
	power = k
	view.power = k


func update(_dt: float) -> void:
	for s in sign_nodes:
		s[0].visible = view.cut_height(s[1]) > 2.0
