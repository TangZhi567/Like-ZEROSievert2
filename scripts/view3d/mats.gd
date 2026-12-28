class_name Mats
extends RefCounted
## Materials of the HD 3D view (shaders/hd), made once and shared. Textures come from tools/gen_textures.py.

const DIR := "res://assets/tex/"
const SH := "res://shaders/hd/"

static var _m := {}
static var power_k := 0.0
static var _gain := 1.0
const NPC_RIM := 1.8            # the others wear dark things in front of dark wood; the hero's hood is pale as it is
static var _rim := Vector3.ZERO


static func tex(name_: String) -> Texture:
	return load(DIR + name_ + ".png")


static func _new(shader: String) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load(SH + shader + ".gdshader")
	return m


## Everything built with MB. o: out (0..1 stands outdoors), snow, moss, cut (sinks with the walls), hole (1 opens in
## front of the player, 2 only while a wall hides him), wear, grime, line (ink outline, width in m), own (marks stay on
## the thing while it moves: people, guns), fill (light of its own, so that people stand out in rain and shade), old (how
## many years it has stood there: flaking paint, rust, grey wood, dirt; 1 for scenery, 0 for what is "own"; 0 turns it off).
static func prop(o := {}) -> ShaderMaterial:
	var key := "prop" + str(o)
	if _m.has(key):
		return _m[key]
	var m := _new("prop")
	m.set_shader_parameter("mat_a", tex("mat_a"))
	m.set_shader_parameter("mat_n", tex("mat_n"))
	m.set_shader_parameter("noise_tex", tex("noise"))
	m.set_shader_parameter("outdoors", o.get("out", 1.0))
	m.set_shader_parameter("snow", o.get("snow", 0.0))
	m.set_shader_parameter("moss", o.get("moss", 0.0))
	m.set_shader_parameter("cut_on", o.get("cut", 0.0))
	m.set_shader_parameter("hole_on", o.get("hole", 0.0))
	m.set_shader_parameter("wear", o.get("wear", 1.0))
	m.set_shader_parameter("grime", o.get("grime", 1.0))
	m.set_shader_parameter("own", o.get("own", 0.0))
	m.set_shader_parameter("fill", o.get("fill", 0.0))
	if o.get("fill", 0.0) > 0.0:
		m.set_shader_parameter("rim", _rim * NPC_RIM)
	m.set_shader_parameter("old", o.get("old", 0.0 if o.get("own", 0.0) > 0.5 else lerpf(0.7, 1.0, o.get("out", 1.0))))
	if o.get("line", 0.0) > 0.0:
		m.next_pass = outline(o.line)
	_m[key] = m
	return m


static func outline(w: float) -> ShaderMaterial:
	var key := "line%f" % w
	if not _m.has(key):
		var m := _new("outline")
		m.set_shader_parameter("width", w)
		_m[key] = m
	return _m[key]


## Silhouette behind walls and trees.
static func xray(col: Color) -> ShaderMaterial:
	var key := "xray" + col.to_html()
	if not _m.has(key):
		var m := _new("xray")
		m.set_shader_parameter("tint", col)
		m.set_shader_parameter("gain", _gain)
		m.render_priority = 5
		_m[key] = m
	return _m[key]


## The light behind people, as strong as the picture needs it.
static func rim(c: Color) -> void:
	_rim = Vector3(c.r, c.g, c.b)
	for key: String in _m:
		if key.begins_with("prop") and "\"fill\"" in key:
			_m[key].set_shader_parameter("rim", _rim * NPC_RIM)
	Hero3D.rim(_rim)


## Silhouettes look the same at noon and by night.
static func xray_gain(k: float) -> void:
	_gain = k
	for key: String in _m:
		if key.begins_with("xray"):
			_m[key].set_shader_parameter("gain", k)


static func leaf(snow := 0.0, hole := 1.0, sick := PackedVector4Array(), sick_n := 0) -> ShaderMaterial:
	var key := "leaf%f %f %d" % [snow, hole, sick_n]
	if sick_n == 0 and _m.has(key):
		return _m[key]
	var m := _new("leaf")
	m.render_priority = -40      # soft-edged cut-outs are drawn with the see-through things: before all of those
	m.set_shader_parameter("leaf_a", tex("leaf_a"))
	m.set_shader_parameter("leaf_n", tex("leaf_n"))
	m.set_shader_parameter("noise_tex", tex("noise"))
	m.set_shader_parameter("snow", snow)
	m.set_shader_parameter("hole_on", hole)
	if sick_n > 0:
		m.set_shader_parameter("sick", sick)
		m.set_shader_parameter("sick_n", sick_n)
	else:
		_m[key] = m
	return m


static func decal() -> ShaderMaterial:
	if not _m.has("decal"):
		var m := _new("decal")
		m.set_shader_parameter("decal_a", tex("decal"))
		_m["decal"] = m
	return _m["decal"]


## Puts a mesh into the scene.
static func put(parent: Node3D, mesh: Mesh, mat: Material, at := Vector3.ZERO, yaw := 0.0, shadow := true) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = at
	mi.rotation.y = yaw
	if not shadow:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


## Says what a node is, for the level it may be saved in (LevelBake) and for whoever takes it out of there again. mat: which
## of the maker's own materials it wears, k: whatever he wants to remember.
static func tag(n: Node3D, kind: String, mat := "", k: Variant = null, house := 0) -> Node3D:
	if house > 0:
		n.set_meta("h", house)
	n.set_meta("kind", kind)
	n.set_meta("mat", mat)
	if k != null:
		n.set_meta("k", k)
	return n


## Many copies of one mesh. One surface material per entry in mats (or one for all).
static func many(parent: Node3D, mesh: Mesh, xf: Array, shadow := true) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = xf.size()
	for i in xf.size():
		mm.set_instance_transform(i, xf[i])
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	if not shadow:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi
