@tool
class_name Level
extends Node3D
## A map as a scene. Open it in the editor to look at it and to arrange things: every LevelItem (tree, crate, lamp, enemy,
## way out ...) and every LevelHouse can be moved, copied and deleted. tools/bake.ps1 writes the scene from the map makers
## and the mesh builders. The game takes the same nodes (LevelLoad, Scenery3D), so what stands here stands there.

@export var 地区 := "forest"
@export var 名称 := ""
@export var 网格: LevelGrid
@export_group("在编辑器里看")
@export var 显示屋顶 := true:
	set(v):
		显示屋顶 = v
		for h in houses():
			for n: Node in h.get_children():
				if n.get_meta("kind", "") == "roofs":
					n.visible = v
@export var 显示树木 := true:
	set(v):
		显示树木 = v
		for g in ["树木", "边界树林"]:
			if has_node(g):
				get_node(g).visible = v
@export var 显示标记 := true:
	set(v):
		显示标记 = v
		for it: LevelItem in items():
			if it.类别 in MARKS:
				it.visible = v

const MARKS := ["enemies", "npcs", "starts", "exits", "pois", "places", "lights", "rad_zones", "interacts"]

var built: Array = []             # for the 3D view, one per house: {rect, cover, lamps} (LevelLoad)
var ground: ShaderMaterial        # of the preview
var late := false


## The ground and some daylight: only here in the editor, the game makes its own (LevelBake._preview).
func _ready() -> void:
	if not Engine.is_editor_hint() or 网格 == null:
		return
	var p := 网格.resource_path.get_base_dir() + "/preview/preview.scn"
	if not ResourceLoader.exists(p):
		return
	var pv := (load(p) as PackedScene).instantiate()
	var g: GeometryInstance3D = pv.get_node("地面")
	ground = g.material_override.duplicate()
	g.material_override = ground
	add_child(pv, false, Node.INTERNAL_MODE_BACK)
	if has_node("房屋"):
		$"房屋".child_order_changed.connect(_watch)
		_watch()


func _watch() -> void:
	if not is_inside_tree():
		return
	for h in houses():
		if not h.moved.is_connected(_floors):
			h.moved.connect(_floors)
	_floors()


## A house was moved: its floor goes with it.
func _floors() -> void:
	if late or ground == null:
		return
	late = true
	await get_tree().create_timer(0.15).timeout
	late = false
	var m := cells()
	ground.set_shader_parameter("terrain", ImageTexture.create_from_image(Image.create_from_data(m.cw * 2, m.ch * 2, false, Image.FORMAT_R8, m.ground_ids(true))))


func houses() -> Array:
	return get_node("房屋").get_children().filter(func(n): return n is LevelHouse) if has_node("房屋") else []


## Ground, walls and floors with all houses where they stand now.
func cells() -> MapData:
	var m := MapData.new()
	m.cw = 网格.cw
	m.ch = 网格.ch
	m.region = 地区
	m.zone_name = 名称
	m.terrain = 网格.terrain.duplicate()
	m.walls = 网格.walls.duplicate()
	m.inside = 网格.inside.duplicate()
	m.solid = 网格.solid.duplicate()
	for k: String in 网格.rest:
		var v: Variant = 网格.rest[k]
		m.set(k, v.duplicate(true) if v is Array or v is Dictionary else v)
	for h: LevelHouse in houses():
		h.stamp(m)
	return m


## The baked nodes of one kind; they leave the level and go to whoever asked, with their place in the world as transform.
## Meta "at": number of the house they belong to.
func take(kind: String) -> Array:
	var out: Array = []
	var hs := houses()
	for g in get_children():
		for n in g.get_children():
			if n is LevelHouse:
				var s: Vector2i = n.shift()
				for c in n.get_children():
					if c.get_meta("kind", "") == kind:
						c.set_meta("at", hs.find(n))
						_home(c, n, s)
						out.append(c)
			elif n.get_meta("kind", "") == kind:
				out.append(n)
	for n: Node in out:
		n.get_parent().remove_child(n)
		n.owner = null
	return out


## Walls know their cells and are built at their place in the world: if the house was moved, so are they.
func _home(n: Node3D, h: LevelHouse, s: Vector2i) -> void:
	var was: Transform3D = Transform3D(Basis.IDENTITY, h.数据.origin) * n.transform
	var off := Vector3(s.x, 0, s.y)
	if s != Vector2i.ZERO and n is MeshInstance3D and was.is_equal_approx(Transform3D.IDENTITY):
		n.mesh = shifted(n.mesh, off, s.y * 网格.cw + s.x)
		n.transform = was
	else:
		n.transform = Transform3D(Basis.IDENTITY, off) * was
	if n.get_meta("kind") == "signs":
		n.set_meta("k", (n.get_meta("k") as Vector2) + Vector2(s) * 16.0)


## A copy of a mesh, moved by off; cell: how much further the wall cells are that it names in UV2.y (MB.cell).
static func shifted(mesh: ArrayMesh, off: Vector3, cell: int) -> ArrayMesh:
	var out := ArrayMesh.new()
	for i in mesh.get_surface_count():
		var a := mesh.surface_get_arrays(i)
		var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		for k in v.size():
			v[k] += off
		a[Mesh.ARRAY_VERTEX] = v
		if a[Mesh.ARRAY_TEX_UV2] is PackedVector2Array:
			var u: PackedVector2Array = a[Mesh.ARRAY_TEX_UV2]
			for k in u.size():
				if u[k].y < -1.5:
					u[k].y -= cell
			a[Mesh.ARRAY_TEX_UV2] = u
		out.add_surface_from_arrays(mesh.surface_get_primitive_type(i), a, [], {}, mesh.surface_get_format(i) & CUSTOM)
		out.surface_set_material(i, mesh.surface_get_material(i))
	return out


const CUSTOM := (Mesh.ARRAY_FORMAT_CUSTOM_MASK << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT) | (Mesh.ARRAY_FORMAT_CUSTOM_MASK << Mesh.ARRAY_FORMAT_CUSTOM1_SHIFT) | (Mesh.ARRAY_FORMAT_CUSTOM_MASK << Mesh.ARRAY_FORMAT_CUSTOM2_SHIFT) | (Mesh.ARRAY_FORMAT_CUSTOM_MASK << Mesh.ARRAY_FORMAT_CUSTOM3_SHIFT)


## All LevelItems, those in houses too.
func items() -> Array:
	var out: Array = []
	for g in get_children():
		for n in g.get_children():
			if n is LevelItem:
				out.append(n)
			elif n is LevelHouse:
				out.append_array(n.get_children().filter(func(c): return c is LevelItem))
	return out
