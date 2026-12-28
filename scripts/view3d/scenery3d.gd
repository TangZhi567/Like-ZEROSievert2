class_name Scenery3D
extends Node3D
## Everything on a map that stands still: ground, grass, trees, walls, props, crates, the camp's facilities, and the
## marks the years have left on the ground. Built once by View3D from MapData; boxes and facilities change later.

const CHUNK := 32            # m: trees and stones are grouped like this, so what is out of sight costs nothing
const NET := Rect2(-19.4, -15.4, 38.8, 25.8)     # m round the middle of the picture, to its right and down: where the ground has real heights

var view: View3D
var raid: Raid
var map: MapData
var snow := 0.0
var size := Vector2.ZERO     # of the map, m
var ground_mat: ShaderMaterial
var flat_node: MeshInstance3D    # the whole land, flat,
var net_node: MeshInstance3D     # and what the camera sees of it, with its ups and downs
var net_step := 0.125
var rough_land := false          # people stand on the heights of the land
var grass_mat: ShaderMaterial
var grass_node: MultiMeshInstance3D
var grass_step := 0.19               # m from tuft to tuft
var pressed: Array = []              # grass held down for good: x, z, radius, how much
var steps: Array = []                # who bends the plants just now, the same way (see _soft)
var ways: Array = []                 # and which way he goes (length 0..1: standing .. walking)
var terrain_tex: ImageTexture
var cover_tex: ImageTexture      # r crowns overhead, g walls near by, b trodden, a under a roof
var land := Land3D.new()         # heights of the ground, what it is made of, what grows there
var bend := Bend3D.new()         # what feet do to the grass
var trail: Snow3D = null         # and to the snow of the town
var wood_mat: ShaderMaterial
var leaf_mat: ShaderMaterial
var low_mat: ShaderMaterial      # things one looks over
var tall_mat: ShaderMaterial     # things that hide the player: they open in front of him
var in_mat: ShaderMaterial       # under a roof: no snow, no mud
var house_mat: ShaderMaterial
var walls: Walls3D
var open_mat: ShaderMaterial
var box_nodes: Array = []        # [LootBox, MeshInstance3D]
var fac := {}                    # facility id -> Node3D
var fires: Array = []            # [position, size]: Fx3D draws the flames
var lamp_h := {}                 # place of a 2D light -> height of its 3D twin (m)
var groups := {}                 # [mesh, variant, chunk x, chunk z] -> transforms
var bush_leaf: ShaderMaterial    # bushes, ferns, saplings: these give way when somebody walks through
var bush_wood: ShaderMaterial
var floor_wood: ShaderMaterial   # stones, sticks, stumps
var shade_hard: ShaderMaterial   # what only throws shadows
var shade_soft: ShaderMaterial
var plants: Array = []           # [node, mesh, variant]: simpler ones for weak graphics cards (set_quality)
var _plant_detail := -1
var stems := {}                  # 4 m cell -> where the trees of the map stand in it (m)
var kinds := {}                  # 2 m cell -> variant of the tree there, so that neighbours differ
var rng := RandomNumberGenerator.new()
var rng_flora := RandomNumberGenerator.new()      # for what was added later: the old dice keep falling as they did
var zones := PackedVector4Array()
var zone_n := 0


func setup(v: View3D) -> void:
	view = v
	raid = v.raid
	map = raid.map
	snow = 1.0 if map.snowy() else 0.0
	size = map.px_size() / 16.0
	rng.seed = hash(map.zone_name) + int(Game.raid_seed)


func build() -> void:
	for z in map.rad_zones:
		if zones.size() < 4:
			zones.append(Vector4(z.pos.x / 16.0, z.pos.y / 16.0, z.r / 16.0, 0.0))
	zone_n = zones.size()
	while zones.size() < 4:
		zones.append(Vector4.ZERO)
	var ms := 0.0 if snow > 0.0 else 0.55
	wood_mat = Flora3D.bark_mat(ms, snow)
	leaf_mat = Flora3D.leaf_mat(snow, 1.0, 0.0, zones, zone_n)
	bush_wood = Flora3D.bark_mat(0.0, snow, 1.0, 1.0)
	floor_wood = Flora3D.bark_mat(ms, snow, 0.0, 0.0, 0.0)
	shade_hard = Flora3D.shade_mat()
	shade_soft = Flora3D.shade_mat(1.0)
	bush_leaf = Flora3D.leaf_mat(snow, 1.0, 1.0, zones, zone_n)
	low_mat = Mats.prop({"moss": ms * 0.4, "snow": snow})
	tall_mat = Mats.prop({"moss": ms * 0.5, "snow": snow, "hole": 1.0})
	in_mat = Mats.prop({"out": 0.25})
	house_mat = Mats.prop({"cut": 1.0, "hole": 2.0, "snow": snow * 0.8, "moss": ms * 0.5, "out": 0.8})
	open_mat = Mats.prop({"hole": 2.0, "snow": snow, "moss": ms * 0.8})
	for l in map.lights:
		var h := 1.9
		if l.get("lamp", false):
			h = 4.5
		elif (l.color as Color).b < 0.36:              # fires, flares, fallout
			h = 0.75
		elif map.in_room(map.cell_of(l.pos)):
			h = 2.15
		h = l.get("h", h)
		lamp_h[Vector2i(l.pos)] = h
	_maps()
	_ground()
	_grass()
	walls = Walls3D.new()
	walls.build(self, map, house_mat, open_mat)
	house_mat.set_shader_parameter("cut_tex", walls.cut_tex)
	_props()
	_plants()
	if not walls.houses.poles.is_empty() or map.level:
		var w := Wires3D.new()
		w.setup(view, map, walls.houses.poles)
		add_child(w)
		w.build()
	_boxes()
	_flush()
	prepare_quality_switch()


## Populate both mesh caches during construction, before the first playable frame.
func prepare_quality_switch() -> void:
	if ModelLib.off or DisplayServer.get_name() == "headless":
		return
	var det := Flora3D.FULL if Game.quality == 0 else Flora3D.LEAN
	for p in plants:
		Flora3D.mesh(p[1], p[2], det)


# ------------------------------------------------------------------ what the ground knows
func _maps() -> void:
	var w := map.cw * 2
	var h := map.ch * 2
	var ids := Image.create_from_data(w, h, false, Image.FORMAT_R8, map.ground_ids(true))
	terrain_tex = ImageTexture.create_from_image(ids)
	var r := PackedFloat32Array()
	var g := PackedFloat32Array()
	var b := PackedFloat32Array()
	r.resize(w * h)
	g.resize(w * h)
	b.resize(w * h)
	for pr in map.props:
		match pr.kind:
			"tree":
				_blob(r, w, h, pr.pos / 8.0, [2.6, 3.8, 5.2, 5.6][clampi(pr.size, 0, 3)], 1.0)
			"bush":
				_blob(r, w, h, pr.pos / 8.0, 2.0, 0.6)
			"campfire":
				_blob(b, w, h, pr.pos / 8.0, 7.0, 1.0)
			"facility", "mast", "relaybox", "watertower", "tractor", "crate_static":
				_blob(b, w, h, pr.pos / 8.0, 5.0, 0.8)
	for c in map.containers:
		_blob(b, w, h, c.pos / 8.0, 3.5, 0.8)
	for e in map.extracts:
		_blob(b, w, h, e.pos / 8.0, 6.0, 0.9)
	for n in map.npcs:
		_blob(b, w, h, n.pos / 8.0, 5.0, 1.0)
	for cy in map.ch:
		for cx in map.cw:
			if map.walls[cy * map.cw + cx] < 0:
				continue
			for dy in range(-2, 4):
				for dx in range(-2, 4):
					var x := cx * 2 + dx
					var y := cy * 2 + dy
					if x < 0 or y < 0 or x >= w or y >= h:
						continue
					var d := maxf(maxf(-dx, dx - 1), maxf(-dy, dy - 1))
					var k := [1.0, 0.62, 0.22][clampi(int(d), 0, 2)] as float
					if k > g[y * w + x]:
						g[y * w + x] = k
	var roofs := {}
	for rm: Rect2i in map.rooms:
		for y in range(rm.position.y, rm.end.y):
			for x in range(rm.position.x, rm.end.x):
				roofs[Vector2i(x, y)] = true
	var data := PackedByteArray()
	data.resize(w * h * 4)
	for y in h:
		for x in w:
			var i := y * w + x
			data[i * 4] = int(minf(r[i], 1.0) * 255.0)
			data[i * 4 + 1] = int(g[i] * 255.0)
			data[i * 4 + 2] = int(minf(b[i], 1.0) * 255.0)
			data[i * 4 + 3] = 255 if map.inside[(y / 2) * map.cw + x / 2] > 0 or roofs.has(Vector2i(x / 2, y / 2)) else 0
	var cov := Image.create_from_data(w, h, false, Image.FORMAT_RGBA8, data)
	cover_tex = ImageTexture.create_from_image(cov)
	land.setup(map, ids, cov)


## Walls are thinner than their cells: each quarter of a wall cell shows the ground of the side it lies on, so the floor
## of a house ends under its walls and whatever is outside reaches up to them. + 8 marks floors under a roof.
static func _blob(a: PackedFloat32Array, w: int, h: int, p: Vector2, rad: float, k: float) -> void:
	for y in range(maxi(0, int(p.y - rad)), mini(h, int(p.y + rad) + 2)):
		for x in range(maxi(0, int(p.x - rad)), mini(w, int(p.x + rad) + 2)):
			var d := (Vector2(x + 0.5, y + 0.5) - p).length() / rad
			if d < 1.0:
				a[y * w + x] += k * (1.0 - d * d)


func _ground() -> void:
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/hd/%s.gdshader" % ("snow" if snow > 0.0 else "ground"))
	for t in ["mat_a", "mat_n"]:
		m.set_shader_parameter(t, Mats.tex(t))
	m.set_shader_parameter("gnd_a", Mats.tex("ground_a"))
	m.set_shader_parameter("gnd_n", Mats.tex("ground_n"))
	m.set_shader_parameter("noise_tex", Mats.tex("noise"))
	m.set_shader_parameter("terrain", terrain_tex)
	m.set_shader_parameter("cover", cover_tex)
	m.set_shader_parameter("land", land.land)
	m.set_shader_parameter("stuff", land.mats)
	m.set_shader_parameter("veg", land.veg)
	m.set_shader_parameter("land_rim", Land3D.RIM)
	m.set_shader_parameter("map_m", size)
	m.set_shader_parameter("rad_zones", zones)
	m.set_shader_parameter("rad_n", zone_n)
	if not map.marks.is_empty():
		var mk := Image.create(int(map.px_size().x), int(map.px_size().y), false, Image.FORMAT_R8)
		for q in map.marks:
			var white: bool = (q[1] as Color).b > 0.55
			mk.fill_rect(Rect2i(q[0]), Color(1.0 if white else 0.6, 0, 0))
		mk.generate_mipmaps()
		m.set_shader_parameter("marks", ImageTexture.create_from_image(mk))
	ground_mat = m
	# the whole land in one flat piece, and a net of small triangles that goes with the camera and has real heights
	var pm := PlaneMesh.new()
	pm.size = size + Vector2(90, 90)
	flat_node = Mats.put(self, pm, m, Vector3(size.x * 0.5, 0, size.y * 0.5), 0.0, false)
	flat_node.set_instance_shader_parameter("relief", 0.0)
	net_node = Mats.put(self, null, m, Vector3.ZERO, 0.0, false)
	if snow > 0.0:
		trail = Snow3D.new()
		trail.setup(self)


## The two meshes contain no map-specific data. Heights and materials come
## from the instance, so changing maps or quality can reuse the same buffers.
static var _nets := {}


## The net: turned like the camera, its knots `step` m apart and always at the same spots of the land.
static func _net(step: float) -> ArrayMesh:
	if _nets.has(step):
		return _nets[step]
	var nu := int(NET.size.x / step) + 1
	var nv := int(NET.size.y / step) + 1
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var ix := PackedInt32Array()
	v.resize(nu * nv)
	n.resize(nu * nv)
	n.fill(Vector3.UP)
	ix.resize((nu - 1) * (nv - 1) * 6)
	var a := ceilf(NET.position.x / step)
	var b := ceilf(NET.position.y / step)
	var k := 0
	for j in nv:
		for i in nu:
			var x := (a + i) * step
			var y := (b + j) * step
			v[j * nu + i] = Vector3(x + y, 0, y - x) * 0.70711
			if i < nu - 1 and j < nv - 1:
				var q := j * nu + i
				ix[k] = q
				ix[k + 1] = q + 1
				ix[k + 2] = q + nu
				ix[k + 3] = q + 1
				ix[k + 4] = q + nu + 1
				ix[k + 5] = q + nu
				k += 6
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_NORMAL] = n
	arr[Mesh.ARRAY_INDEX] = ix
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	am.custom_aabb = AABB(Vector3(-40, -1, -40), Vector3(80, 3, 80))
	_nets[step] = am
	return am


## The grass mesh: two cards per tuft, all of them in one MultiMesh that the shader lays around the camera.
func _grass() -> void:
	var am := ArrayMesh.new()
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var uv := PackedVector2Array()
	var ix := PackedInt32Array()
	for k in 2:
		var a := 0.45 if k == 0 else -0.45
		var d := Vector3(cos(a), 0, sin(a)) * 0.5
		var o := Vector3(0, 0, 0.1 - 0.2 * k)
		var i := v.size()
		v.append_array([o - d, o + d, o + d + Vector3.UP, o - d + Vector3.UP])
		uv.append_array([Vector2(0, 1), Vector2(1, 1), Vector2(1, 0), Vector2(0, 0)])
		for j in 4:
			n.append(Vector3.UP)
		ix.append_array([i, i + 1, i + 2, i, i + 2, i + 3])
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_NORMAL] = n
	arr[Mesh.ARRAY_TEX_UV] = uv
	arr[Mesh.ARRAY_INDEX] = ix
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	var grid := Vector2(210, 140)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = am
	mm.instance_count = int(grid.x * grid.y)
	for i in mm.instance_count:
		mm.set_instance_transform(i, Transform3D.IDENTITY)
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/hd/grass.gdshader")
	m.render_priority = -41
	m.set_shader_parameter("tufts", Mats.tex("grass_a"))
	m.set_shader_parameter("noise_tex", Mats.tex("noise"))
	m.set_shader_parameter("land", land.land)
	m.set_shader_parameter("stuff", land.mats)
	m.set_shader_parameter("veg", land.veg)
	m.set_shader_parameter("land_rim", Land3D.RIM)
	m.set_shader_parameter("bend", bend.tex)
	m.set_shader_parameter("bend_m", Bend3D.size_m())
	m.set_shader_parameter("map_m", size)
	m.set_shader_parameter("grid", grid)
	m.set_shader_parameter("step_m", 0.19)
	m.set_shader_parameter("snow", snow)
	m.set_shader_parameter("rad_zones", zones)
	m.set_shader_parameter("rad_n", zone_n)
	grass_mat = m
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.custom_aabb = AABB(Vector3(-60, -1, -60), Vector3(size.x + 120, 3, size.y + 120))
	grass_node = mi
	add_child(mi)


## Fewer and wider tufts for weak graphics cards (Game.quality), a coarser ground or (low) a flat one.
func set_quality(q: int) -> void:
	rough_land = q > 0 and not land.hgt.is_empty()
	net_node.visible = rough_land
	if rough_land:
		net_step = [0.0, 0.16, 0.125][q]
		net_node.mesh = _net(net_step)
	flat_node.position.y = -0.14 if rough_land else 0.0
	if trail:
		trail.set_quality(q)
	grass_step = [0.28, 0.22, 0.19][q]
	var grid := Vector2([Vector2(144, 96), Vector2(182, 122), Vector2(210, 140)][q])
	grass_node.multimesh.visible_instance_count = int(grid.x * grid.y)
	grass_mat.set_shader_parameter("grid", grid)
	grass_mat.set_shader_parameter("step_m", grass_step)
	grass_mat.set_shader_parameter("wide", [1.3, 1.08, 1.0][q])
	var det := Flora3D.LEAN if q == 0 else Flora3D.FULL
	if _plant_detail != det:
		for p in plants:
			p[0].multimesh.mesh = _plant(p[1], p[2], det)
		_plant_detail = det
	grass_mat.set_shader_parameter("relief", 1.0 if rough_land else 0.0)


## at: the point of the ground in the middle of the picture (m).
func follow(at: Vector3, feet: Array) -> void:
	feet = _soft(feet)
	var p := Vector2(at.x, at.z)
	if rough_land:
		var k := (Vector2(p.x - p.y, p.x + p.y) * 0.70711 / net_step).floor() * net_step
		net_node.position = Vector3(k.x + k.y, 0, k.y - k.x) * 0.70711
	# a little up the picture: the camera sees farther there
	var up := Vector2(-0.70711, -0.70711)
	p += up * 1.6
	grass_mat.set_shader_parameter("centre", Vector2(p.dot(Vector2(0.70711, -0.70711)), p.dot(Vector2(0.70711, 0.70711))) / grass_step)
	var dt := view.get_process_delta_time()
	bend.update(Vector2(at.x, at.z), pressed + feet, dt)
	if trail:
		trail.walk(view, dt)
		trail.follow(Vector2(at.x, at.z))
	# bushes bend away from people too (the nearest to the middle of the picture)
	var b := PackedVector4Array()
	var go := PackedVector2Array(ways.slice(0, 8))
	for f: Vector4 in feet.slice(0, 8):
		b.append(Vector4(f.x, f.y, f.z + 0.5, f.w))
	var n := b.size()
	b.resize(8)
	go.resize(8)
	for m: ShaderMaterial in [bush_leaf, bush_wood, shade_soft]:
		m.set_shader_parameter("push_n", n)
		m.set_shader_parameter("push", b)
		m.set_shader_parameter("push_go", go)


## Who bends the plants, like `feet` (x, z, radius, strength), only that nobody comes, goes, falls down or jumps from one
## frame to the next: the plants would twitch.
func _soft(feet: Array) -> Array:
	var dt := maxf(get_process_delta_time(), 0.001)
	var old := steps
	var was := ways
	steps = []
	ways = []
	for f: Vector4 in feet:
		var best := -1
		for i in old.size():
			if absf(old[i].x - f.x) + absf(old[i].y - f.y) < 2.0 and (best < 0 or _gap(old[i], f) < _gap(old[best], f)):
				best = i
		if best < 0:
			steps.append(Vector4(f.x, f.y, f.z, 0.0))
			ways.append(Vector2.ZERO)
			continue
		var s: Vector4 = old.pop_at(best)
		var w: Vector2 = was.pop_at(best)
		var p := Vector2(s.x, s.y).move_toward(Vector2(f.x, f.y), dt * 9.0)
		ways.append(w.lerp(((p - Vector2(s.x, s.y)) / dt).limit_length(1.0), 1.0 - exp(-dt * 7.0)))
		steps.append(Vector4(p.x, p.y, move_toward(s.z, f.z, dt * 0.8), move_toward(s.w, f.w, dt * 2.5)))
	for i in old.size():
		if old[i].w > dt * 2.5:
			steps.append(old[i] - Vector4(0, 0, 0, dt * 2.5))
			ways.append(was[i])
	return steps


func _gap(a: Vector4, b: Vector4) -> float:
	return Vector2(a.x, a.y).distance_squared_to(Vector2(b.x, b.y))



## How high the soles of somebody at p (m) are: boots sink into snow, and stand in the ruts of a road.
func stand(p: Vector2) -> float:
	if not rough_land:
		return 0.0
	return land.level(p) * (1.0 - Snow3D.PRESS if snow > 0.0 else 1.0)


## How high the ground lies at p (m).
func top(p: Vector2) -> float:
	return land.height(p) if rough_land else 0.0


## How high something small lies that fell down at p (m): it sinks into snow a little.
func rest(p: Vector2) -> float:
	if not rough_land:
		return 0.0
	return land.level(p) * (0.86 if snow > 0.0 else 1.0)


# ------------------------------------------------------------------ plants
## pr: the thing of the map it is (it remembers how it looks); without one it is ground cover, or the wood beyond the border.
func _add(nm: String, v: int, p: Vector3, yaw: float, s := Vector3.ONE, pr := {}) -> void:
	if snow <= 0.0 and nm in ["twigs", "stone"]:          # in the town they lie under the snow
		p.y += land.level(Vector2(p.x, p.z))
	var xf := Transform3D(Basis(Vector3.UP, yaw) * Basis().scaled(s), p)
	var key := [nm, v, floori(p.x / CHUNK), floori(p.z / CHUNK), not pr.is_empty()]
	if not pr.is_empty():
		pr["look"] = [nm, v, xf]
	groups.get_or_add(key, []).append(xf)


## Stands of pine and stands of spruce that run into each other.
func _is_pine(p: Vector3) -> bool:
	var o := float(rng_flora.seed % 1000)
	var n := sin(p.x * 0.083 + o) + sin(p.z * 0.071 + o * 1.7) + 0.8 * sin((p.x + p.z) * 0.137 + o * 0.6)
	return n * 0.22 + 0.56 > Flora3D.dice(p)


## One of n shapes, but none that a neighbour has.
func _shape(nm: String, p: Vector3, n: int) -> int:
	var c := Vector2i(floori(p.x / 2.1), floori(p.z / 2.1))
	var free := range(n)
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			var q: Array = kinds.get(c + Vector2i(dx, dy), [])
			if free.size() > 1 and not q.is_empty() and q[0] == nm:
				free.erase(q[1])
	var v: int = free[int(Flora3D.dice(p, 3.0) * free.size()) % free.size()]
	kinds[c] = [nm, v]
	return v


func _tree(p: Vector3, sz: int, birch: bool, pr := {}) -> void:
	var s := rng.randf_range(0.9, 1.1)
	var h := rng.randf_range(0.93, 1.08)
	rng.randi()
	var yaw := rng.randf() * TAU
	if birch:
		_add("birch", _shape("birch", p, Flora3D.shapes("birch")), p, yaw, Vector3(s, s * h, s) * (0.85 + 0.12 * sz), pr)
		return
	if sz > 2:
		s *= 1.1
	if Flora3D.dice(p, 7.0) < (0.035 if sz > 0 else 0.0):          # died standing
		_add("dead", _shape("dead", p, Flora3D.shapes("dead")), p, yaw, Vector3(s, s * h, s) * (0.95 + 0.12 * sz), pr)
		return
	var kind := "pine" if _is_pine(p) else "spruce"
	var nm := ("snow" if snow > 0.0 else "") + kind + str(clampi(sz, 0, 2))
	# in a closed wood most trees are thin masts with a tuft on top: one still sees the ground between them
	if sz > 0 and Flora3D.dice(p, 11.0) < smoothstep(2.5, 6.0, float(_crowd(p))) * 0.68:
		nm = ("snow" if snow > 0.0 else "") + "pole" + kind
		h *= 0.94 + 0.06 * sz
	_add(nm, _shape(nm, p, Flora3D.shapes(nm)), p, yaw, Vector3(s, s * h, s), pr)


## Trees within 3.4 m of a spot.
func _crowd(p: Vector3) -> int:
	var c := Vector2i(floori(p.x / 4.0), floori(p.z / 4.0))
	var n := 0
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			for q: Vector2 in stems.get(c + Vector2i(dx, dy), []):
				if q.distance_squared_to(Vector2(p.x, p.z)) < 11.6:
					n += 1
	return n - 1


## A birch stands here instead of a small conifer (a few per forest; litter() asks too).
func _is_birch(pr: Dictionary) -> bool:
	if pr.has("look"):
		return pr.look[0] == "birch"
	return snow <= 0.0 and pr.size <= 1 and int(pr.pos.x * 7.0 + pr.pos.y) % 13 == 0


func _plants() -> void:
	if map.level:
		for pr in map.props:
			if pr.has("look") and pr.kind in ["tree", "baretree", "deadtree", "bush"]:
				var xf: Transform3D = pr.look[2]
				groups.get_or_add([pr.look[0], pr.look[1], floori(xf.origin.x / CHUNK), floori(xf.origin.z / CHUNK), true], []).append(xf)
		for n: MultiMeshInstance3D in map.level.take("cover"):
			if map.places.has("boathouse"):
				preload("res://scripts/world/reservoir.gd").trim_cover(n)
				if n.multimesh.instance_count == 0:
					n.free()
					continue
			var k: Array = n.get_meta("k")
			if k[2] == Flora3D.SHADE:
				n.multimesh.mesh = _plant(k[0], k[1], Flora3D.SHADE)
			else:
				plants.append([n, k[0], k[1]])
			add_child(n)
		return
	rng_flora.seed = hash(map.zone_name) + int(Game.raid_seed) * 3 + 11
	var cold := snow > 0.0
	for pr in map.props:
		if pr.kind == "tree" and not pr.get("util", false):
			var q: Vector2 = pr.pos / 16.0
			stems.get_or_add(Vector2i(floori(q.x / 4.0), floori(q.y / 4.0)), []).append(q)
	for pr in map.props:
		if pr.get("util", false):                      # a pole of the power line (Wires3D)
			continue
		var p := View3D.to3(pr.pos)
		match pr.kind:
			"tree":
				_tree(p, pr.size, _is_birch(pr), pr)
				if rng.randf() < 0.3:
					_add("twigs", rng.randi() % 4, p + _off(0.6, 1.8), rng.randf() * TAU)
				if rng.randf() < 0.16:
					_add("stone", rng.randi() % 5, p + _off(0.7, 2.2), rng.randf() * TAU, Vector3.ONE * rng.randf_range(0.35, 0.8))
			"baretree":
				var s := rng.randf_range(0.9, 1.15)
				_add("snowbare" if cold else "bare", rng.randi() % 4, p, rng.randf() * TAU, Vector3(s, s, s), pr)
			"deadtree":
				var s := rng.randf_range(0.95, 1.2)
				_add("dead", int(pr["var"]) % 4, p, rng.randf() * TAU, Vector3(s, s, s), pr)
			"bush":
				var s := rng.randf_range(0.85, 1.15)
				_add("snowbush" if cold else "bush", rng.randi() % (3 if cold else 4), p, rng.randf() * TAU, Vector3(s, s, s), pr)
	# loose stones and sticks in the open
	var n := int(size.x * size.y / (60.0 if not cold else 160.0))
	for i in n:
		var q := Vector2(rng.randf() * size.x, rng.randf() * size.y) * 16.0
		var t := map.t_at_px(q)
		if t in [MapData.T.CONCRETE, MapData.T.WOOD, MapData.T.TILE, MapData.T.WATER, MapData.T.ASPHALT] or map.wall_at(map.cell_of(q)) >= 0:
			continue
		if rng.randf() < 0.45:
			_add("twigs", rng.randi() % 4, View3D.to3(q), rng.randf() * TAU, Vector3.ONE * rng.randf_range(0.7, 1.1))
		else:
			_add("stone", rng.randi() % 5, View3D.to3(q), rng.randf() * TAU, Vector3.ONE * rng.randf_range(0.16, 0.5))
	# the forest goes on beyond the border: closed rows first, then looser; roads run out through it
	for side in 4:
		var ln: float = size.x if side < 2 else size.y
		for row in 2:
			var x := -3.0
			while x < ln + 3.0:
				x += rng.randf_range(0.75, 1.35) * (2.3 if not cold else 3.2) * (1.0 + 0.25 * row)
				var o := rng.randf_range(1.0, 2.6) + row * 2.7
				var q: Vector2 = [Vector2(x, -o), Vector2(x, size.y + o), Vector2(-o, x), Vector2(size.x + o, x)][side]
				if _paved(q):
					continue
				_tree(Vector3(q.x, 0, q.y), 1 + rng.randi() % 2, not cold and rng.randf() < 0.035)
				if row == 0 and rng.randf() < 0.4:
					var bq := q + Vector2(rng.randf_range(-1.2, 1.2), rng.randf_range(-0.5, 0.5))
					_add("snowbush" if cold else "bush", rng.randi() % (3 if cold else 4), Vector3(bq.x, 0, bq.y), rng.randf() * TAU, Vector3.ONE * rng.randf_range(0.8, 1.15))
	var rim := 15.0
	var cnt := int((size.x + size.y) * 2.0 * rim / 13.0)
	if map.snowy():
		cnt = int(cnt * 0.35)
	for i in cnt:
		var q := Vector2(rng.randf_range(-rim, size.x + rim), rng.randf_range(-rim, size.y + rim))
		var inside := Rect2(Vector2.ZERO, size).has_point(q)
		if inside:
			# push it out through the nearest side
			var d := [q.x, size.x - q.x, q.y, size.y - q.y]
			var k := d.find(d.min())
			var o := rng.randf_range(0.6, rim)
			match k:
				0: q.x = -o
				1: q.x = size.x + o
				2: q.y = -o
				_: q.y = size.y + o
		if _paved(q):
			continue
		_tree(Vector3(q.x, 0, q.y), 1 + rng.randi() % 2, not cold and rng.randf() < 0.05)
	if not cold:
		_under()


## What grows and lies under the trees: patches of fern and bilberry, young trees, stumps, cones. All of it is low and soft:
## nobody can take it for something to hide in or to walk around. Has its own dice.
func _under() -> void:
	var g := rng_flora
	var trees: Array = map.props.filter(func(q: Dictionary) -> bool: return q.kind == "tree")
	var o := g.randf() * 100.0
	for pr: Dictionary in trees:
		var p := View3D.to3(pr.pos)
		var wet := sin(p.x * 0.19 + o) + sin(p.z * 0.16 - o) + 0.7 * sin((p.x - p.z) * 0.11 + o * 2.0)      # ferns keep together
		var pine := _is_pine(p)
		for k in 2:
			var r := g.randf()
			var d := _around(g, 0.7, 2.0)
			var yaw := g.randf() * TAU
			var s := g.randf_range(0.8, 1.2)
			if not _wild(p + d):
				continue
			if wet > 0.55 and r < 0.6:
				_add("fern", g.randi() % 3, p + d, yaw, Vector3.ONE * s)
			elif wet <= 0.55 and r < (0.34 if pine else 0.16):
				_add("berry", g.randi() % 3, p + d, yaw, Vector3(s * 1.15, s * 0.9, s * 1.15))
			elif pine and r > 0.9:
				_add("heath", g.randi() % 2, p + d, yaw, Vector3.ONE * s)
			elif r > 0.86:
				_add("cones", g.randi() % 2 if pine else 2, p + d, yaw)
		var q := g.randf()
		var d := _around(g, 0.45, 0.9)
		if q < 0.045 and _wild(p + d):
			_add("sapling", g.randi() % 3, p + d, g.randf() * TAU, Vector3.ONE * g.randf_range(0.75, 1.15))
		elif q < 0.075:
			_add("stump", g.randi() % 4, p + d.normalized() * 0.62, g.randf() * TAU, Vector3.ONE * g.randf_range(0.8, 1.05))
	# fallen trees lie where nobody walks: outside the border
	for side in 4:
		var ln: float = size.x if side < 2 else size.y
		var x := g.randf_range(2.0, 8.0)
		while x < ln:
			var r := g.randf_range(0.9, 2.2)
			var q: Vector2 = [Vector2(x, -r), Vector2(x, size.y + r), Vector2(-r, x), Vector2(size.x + r, x)][side]
			if not _paved(q):
				_add("trunk", g.randi() % 3, Vector3(q.x, 0, q.y), (0.0 if side < 2 else PI * 0.5) + g.randf_range(-0.4, 0.4))
				if g.randf() < 0.7:
					_add("fern", g.randi() % 3, Vector3(q.x, 0, q.y) + _around(g, 0.5, 1.2), g.randf() * TAU)
			x += g.randf_range(6.0, 17.0)


static func _around(g: RandomNumberGenerator, a: float, b: float) -> Vector3:
	var w := g.randf() * TAU
	var r := g.randf_range(a, b)
	return Vector3(cos(w) * r, 0, sin(w) * r)


## Open soil where something can grow: no road, floor, wall or thing.
func _wild(p: Vector3) -> bool:
	var q := Vector2(p.x, p.z) * 16.0
	var c := map.cell_of(q)
	return map.in_bounds(c) and map.t_at_px(q) == MapData.T.GRASS and map.wall_at(c) < 0 and map.inside_at(c) <= 0


## A road, yard or river leaves the map here (q: metres, at or beyond the border).
func _paved(q: Vector2) -> bool:
	for d in [Vector2.ZERO, Vector2(1.3, 0), Vector2(-1.3, 0), Vector2(0, 1.3), Vector2(0, -1.3)]:
		if not map.t_at_px((q + d).clamp(Vector2.ONE * 0.3, size - Vector2.ONE * 0.3) * 16.0) in [MapData.T.GRASS, MapData.T.SNOW]:
			return true
	return false


func _off(a: float, b: float) -> Vector3:
	var w := rng.randf() * TAU
	var r := rng.randf_range(a, b)
	return Vector3(cos(w) * r, 0, sin(w) * r)


## Plant mesh with the materials of this map.
func _plant(nm: String, v: int, det: int) -> ArrayMesh:
	var am := Flora3D.mesh(nm, v, det)
	if det == Flora3D.SHADE:
		am.surface_set_material(0, shade_soft if _gives(nm) else shade_hard)
	elif _gives(nm):
		Flora3D.dress(am, bush_wood, bush_leaf)
	else:
		Flora3D.dress(am, wood_mat if nm.trim_prefix("snow") in Flora3D.TREES else floor_wood, leaf_mat)
	return am


static func _gives(nm: String) -> bool:
	return nm in ["bush", "snowbush", "fern", "berry", "heath", "sapling"]


## Draws what _add() has collected. The nearest of a group come first, so that what they hide is not painted; what is seen
## throws no shadow itself, a simpler twin does that.
func _flush() -> void:
	var detail := Flora3D.LEAN if Game.quality == 0 else Flora3D.FULL
	var need := {}
	for key in groups:
		need[[key[0], key[1], detail]] = true
		if Flora3D.shade(key[0]) != "":
			need[[Flora3D.shade(key[0]), key[1], Flora3D.SHADE]] = true
	Flora3D.warm(need.keys())
	for key in groups:
		var nm: String = key[0]
		var xf: Array = groups[key]
		xf.sort_custom(func(a: Transform3D, b: Transform3D) -> bool: return a.origin.x + a.origin.z > b.origin.x + b.origin.z)
		var mi := Mats.many(self, _plant(nm, key[1], detail), xf, false)
		plants.append([mi, nm, key[1]])
		if not key[4]:
			Mats.tag(mi, "cover", "", [nm, key[1], Flora3D.FULL])
		var sh := Flora3D.shade(nm)
		if sh != "":
			mi = Mats.many(self, _plant(sh, key[1], Flora3D.SHADE), xf)
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
			if not key[4]:
				Mats.tag(mi, "cover", "", [sh, key[1], Flora3D.SHADE])
	groups.clear()


# ------------------------------------------------------------------ props
## Which way a thing standing at cell c should look: away from the wall behind it. NAN: it stands free.
func front(c: Vector2i) -> float:
	for q in [[Vector2i(0, -1), 0.0], [Vector2i(-1, 0), PI * 0.5], [Vector2i(0, 1), PI], [Vector2i(1, 0), -PI * 0.5]]:
		if map.wall_at(c + q[0]) >= 0 and not map.windows.has(c + q[0]):
			return q[1]
	return NAN


func _mat_at(p: Vector2, tall := false) -> ShaderMaterial:
	if map.in_room(map.cell_of(p)):
		return in_mat
	return tall_mat if tall else low_mat


func _put(nm: String, v: int, p: Vector3, yaw: float, tall := false) -> MeshInstance3D:
	return Mats.put(self, Props3D.mesh(nm, Props3D.variant(nm, v, p)), _mat_at(Vector2(p.x, p.z) * 16.0, tall), p, yaw)


## A thing of the map: the first time dice say how it stands there, then it remembers (pr.look; levels keep it).
func _thing(pr: Dictionary, nm: String, v: int, p: Vector3, yaw: float, tall := false) -> MeshInstance3D:
	if not pr.has("look"):
		pr["look"] = [nm, Props3D.variant(nm, v, p), Transform3D(Basis(Vector3.UP, yaw), p)]
	var xf: Transform3D = pr.look[2]
	var mi := Mats.put(self, Props3D.mesh(pr.look[0], pr.look[1]), _mat_at(Vector2(xf.origin.x, xf.origin.z) * 16.0, tall))
	mi.transform = xf
	return mi


func _props() -> void:
	var has_models := map.snowy()
	for pr in map.props:
		var p := View3D.to3(pr.pos)
		match pr.kind:
			"barrel":
				_thing(pr, "barrel", 1 if pr.sprite == "barrel_rust" else (0 if rng.randf() < 0.6 else 2), p, rng.randf() * TAU)
			"crate_static":
				_thing(pr, "crate", rng.randi() % 3, p, rng.randf_range(-0.12, 0.12))
			"static":
				var nm: String = pr.sprite
				var yaw := 0.0
				if nm == "car_wreck":
					yaw = rng.randf_range(-0.12, 0.12)
				elif nm == "fuel_pump":
					yaw = rng.randf_range(-0.05, 0.05)
				_thing(pr, nm, rng.randi() % 3, p, yaw, nm == "fuel_pump")
			"campfire":
				_thing(pr, "campfire", 0, p, rng.randf() * TAU)
				fires.append([p + Vector3(0, 0.1, 0), 1.0])
			"log":
				_thing(pr, "log", 0, p, -float(pr.rot))
			"facility":
				facility(pr)
			"hay":
				_thing(pr, "hay", 0, p, float(pr.rot))
			"tractor":
				_thing(pr, "tractor", 0, p, float(pr.rot), true)
			"radsign":
				_thing(pr, "radsign", 0, p, -float(pr.rot) + PI / 2)
			"mast":
				_thing(pr, "mast", 0, p, 0.0, true)
				_lamp(p + Vector3(0, 16.4, 0), Color(1.0, 0.25, 0.2), 7.0, 2.0, 1.8)
			"relaybox":
				_thing(pr, "relaybox", 0, p, 0.0)
			"rails":
				Mats.put(self, Props3D.rails(float(pr.len) / 16.0), low_mat, p)
			"boxcar":
				Mats.put(self, Props3D.boxcar(float(pr.len), pr.col, bool(pr.open), absi(hash(Vector2i(pr.pos))) % 5 if not pr.has("sd") else int(pr.sd)), tall_mat, p)
				pr["sd"] = pr.get("sd", absi(hash(Vector2i(pr.pos))) % 5)
			"watertower":
				_thing(pr, "watertower", 0, p, 0.0, true)
			"rubble":
				_thing(pr, "rubble", rng.randi() % 3, p, rng.randf() * TAU)
			"model":
				has_models = true
				if pr.m == "firebarrel":
					fires.append([p + Vector3(0, 0.72, 0), 0.62])
			"strings":
				_yard().strings(pr.pts)
			"wires":
				_yard().wires(pr.pts)
			"person":
				_yard().person(pr.who, p + Vector3(0, pr.h, 0), pr.yaw, pr.pose, pr.gun, pr.wear)
			"gun":
				_yard().gun(pr.id, p + Vector3(0, pr.h, 0), pr.dir, pr.get("flat", false))
			"searchlight":
				_yard().searchlight(p + Vector3(0, pr.h, 0))
	if has_models:
		view.town = Town3D.new()
		view.town.setup(view, self)
		add_child(view.town)
		view.town.build()


func _yard() -> Yard3D:
	if view.yard == null:
		view.yard = Yard3D.new()
		view.yard.setup(view)
		view.add_child(view.yard)
	return view.yard


func _lamp(p: Vector3, col: Color, rg: float, e: float, period := 0.0, parent: Node3D = null) -> OmniLight3D:
	var l := OmniLight3D.new()
	l.light_color = col
	l.omni_range = rg
	l.omni_attenuation = 1.3
	l.light_energy = e
	l.position = p
	(parent if parent else self).add_child(l)
	if period > 0.0:
		view.blinkers.append([l, period, 0.3])
	return l


func facility(pr: Dictionary) -> void:
	var fid: String = pr.fac
	if fac.has(fid) and is_instance_valid(fac[fid]):
		fac[fid].queue_free()
	var root := Node3D.new()
	root.position = View3D.to3(pr.pos)
	add_child(root)
	fac[fid] = root
	var fr: Rect2i = pr.rect
	var lamps: Array = []
	var am := Camp3D.build(fid, Base.level(fid), float(fr.size.x), float(fr.size.y), Base.level("generator") >= 1, lamps)
	Mats.put(root, am, tall_mat)
	for l in lamps:
		_lamp(l[0], l[1], l[2], l[3], 0.0, root)


func _boxes() -> void:
	for b in raid.boxes:
		add_box(b)
	for e in raid.extracts:
		_put("flare", 0, View3D.to3(e.pos), rng.randf() * TAU)


## Crates, cases, cabinets, safes. Corpses and cars have no model of their own here.
func add_box(lb: LootBox) -> void:
	var p := View3D.to3(lb.global_position)
	var c := map.cell_of(lb.global_position)
	var yaw := front(c)
	var back := not is_nan(yaw)
	if not back:
		yaw = rng.randf_range(-0.3, 0.3)
	var mi: MeshInstance3D
	if lb.has_meta("look"):            # (level) as it stood when the level was baked, or as somebody has put it since
		var l: Array = lb.get_meta("look")
		var xf: Transform3D = l[2]
		mi = Mats.put(self, Models3D.mesh("cabinet") if l[0] == "cabinet" else Props3D.mesh(l[0], l[1]), _mat_at(lb.global_position))
		mi.transform = xf
		if lb.kind == "radstash":
			_lamp(p + Vector3(0, 1.4, 0), Color(0.6, 1.0, 0.4), 2.6, 0.35)
	elif lb.kind == "radstash":
		mi = _put("leadbox", 0, p, 0.35)
		_lamp(p + Vector3(0, 1.4, 0), Color(0.6, 1.0, 0.4), 2.6, 0.35)
	elif lb.tex_name == "":
		return
	elif lb.kind == "cabinet":
		mi = Mats.put(self, Models3D.mesh("cabinet"), _mat_at(lb.global_position), p, yaw)
	else:
		match lb.tex_name:
			"ammo_box":
				mi = _put("ammo_box", {"weapons": 0, "medbox": 1, "tech": 2}.get(lb.kind, 3), p, yaw + (rng.randf_range(-0.15, 0.15)))
			"safe":
				mi = _put("safe", 0, p, yaw)
			_:
				mi = _put("crate", rng.randi() % 3, p, yaw + rng.randf_range(-0.2, 0.2))
	box_nodes.append([lb, mi])


# ------------------------------------------------------------------ marks on the ground
func litter(fx: Fx3D) -> void:
	for pr in map.props:
		var p := View3D.to3(pr.pos)
		match pr.kind:
			"tree":
				if snow <= 0.0:
					if _is_birch(pr):
						fx.still(8, p + _off(0.2, 0.9), rng.randf() * TAU, rng.randf_range(1.8, 2.8), Color(0.5, 0.52, 0.5, 0.8))
					elif rng.randf() < 0.5:
						fx.still(9, p + _off(0.1, 0.8), rng.randf() * TAU, rng.randf_range(2.0, 3.4), Color(0.58, 0.6, 0.6, 0.7))
			"campfire":
				fx.still(5, p, rng.randf() * TAU, 3.2, Color(1, 1, 1, 0.85))
				if raid.is_hub():
					for k in 5:
						fx.still(5, p + _off(0.6, 2.0), rng.randf() * TAU, rng.randf_range(1.0, 2.2), Color(1, 1, 1, 0.4))
			"tractor", "static", "model":
				var nm := str(pr.get("sprite", pr.get("m", "tractor")))
				if nm in ["tractor", "car_wreck", "fuel_pump", "car_a", "car_b", "car_c", "pcar", "truck", "bus", "ambul", "genset", "pickup"]:
					fx.still(6, p + _off(0.2, 1.3), rng.randf() * TAU, rng.randf_range(0.9, 1.9), Color(1, 1, 1, 0.8), 0.25)
				elif nm == "firebarrel":
					fx.still(5, p, rng.randf() * TAU, 1.7, Color(1, 1, 1, 0.7))
				elif nm in ["stump", "woodpile", "bivouac", "cargo"]:
					for k in 3:
						fx.still(9 if nm == "bivouac" else 8, p + _off(0.3, 1.4), rng.randf() * TAU, rng.randf_range(0.8, 1.7), Color(0.8, 0.8, 0.8, 0.7))
			"mast", "watertower", "boxcar":
				fx.still(6, p + _off(0.8, 2.0), rng.randf() * TAU, rng.randf_range(0.8, 1.5), Color(1, 1, 1, 0.5), 0.3)
	# cracked slabs, oil, waste paper, leaves blown into houses
	for cy in map.ch:
		for cx in map.cw:
			var c := Vector2i(cx, cy)
			if map.wall_at(c) >= 0:
				continue
			var ins := map.inside_at(c) > 0
			if snow > 0.0 and not ins and land.height(Vector2(c) + Vector2(0.5, 0.5)) > 0.02:
				continue              # it lies under the snow
			var t := map.t_at_px(map.cell_center(c))
			var hard := t in [MapData.T.CONCRETE, MapData.T.ASPHALT, MapData.T.TILE]
			if not hard and t != MapData.T.WOOD:
				continue
			var q := Vector3(cx + rng.randf(), 0, cy + rng.randf())
			var r := rng.randf()
			if hard and r < 0.028:
				fx.still(7, q, rng.randf() * TAU, rng.randf_range(0.9, 2.2), Color(1, 1, 1, 0.7))
			elif r < 0.045:
				fx.still(6, q, rng.randf() * TAU, rng.randf_range(0.4, 1.3), Color(1, 1, 1, 0.45), 0.35)
			elif r < 0.07 and (ins or snow <= 0.0):
				fx.still(14, q, rng.randf() * TAU, rng.randf_range(0.26, 0.34), Color(0.85, 0.82, 0.75, 1.0))
			elif r < 0.085 and snow <= 0.0:
				fx.still(8, q, rng.randf() * TAU, rng.randf_range(0.6, 1.4), Color(0.8, 0.8, 0.8, 0.9))
			elif r < 0.1 and ins:
				fx.still(5, q, rng.randf() * TAU, rng.randf_range(0.7, 1.8), Color(1, 1, 1, 0.35))
