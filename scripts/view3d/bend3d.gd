class_name Bend3D
extends RefCounted
## How feet, bodies and things that came down bend the grass: a small map round the camera that the graphics card keeps up
## to date (shaders/hd/bend.glsl). Any number of people may walk about, and the grass gets up again by and by.

const RES := 10.0                       # texels per m
const W := 416
const H := 288
const MOST := 96                        # feet looked at in one frame

var tex: Texture2D
var gpu := Gpu.new()
var prog: Array = []
var binds: RID
var buf: RID
var was := Vector2(1e6, 1e6)


func _init() -> void:
	if not gpu.ok():
		var im := Image.create(1, 1, false, Image.FORMAT_RGBA8)
		im.fill(Color(0, 0, 0, 0))
		tex = ImageTexture.create_from_image(im)
		return
	Gpu.run(_make)
	RenderingServer.force_sync()


func _make() -> void:
	prog = gpu.program("bend")
	var t := gpu.texture(W, H, RenderingDevice.DATA_FORMAT_R16G16B16A16_SFLOAT)
	var zero := PackedByteArray()
	zero.resize(MOST * 16)
	buf = gpu.buffer(zero)
	binds = gpu.binds(prog[0], [t, [buf]])
	tex = gpu.show(t)


static func size_m() -> Vector2:
	return Vector2(W, H) / RES


## mid: the middle of the picture (m); feet: x, z, radius, strength.
func update(mid: Vector2, feet: Array, dt: float) -> void:
	if not gpu.ok():
		return
	# a little up the picture: the camera sees farther there
	var c := Vector2(mid.x - mid.y, mid.x + mid.y) * 0.70711 + Vector2(0, -2.6)
	var from := (c * RES - Vector2(W, H) * 0.5).floor()
	var l := PackedFloat32Array()
	for f: Vector4 in feet:
		if l.size() < MOST * 4:
			l.append_array([(f.x - f.y) * 0.70711, (f.x + f.y) * 0.70711, f.z, f.w])
	var n := l.size() / 4
	Gpu.run(_step.bind(l.to_byte_array(), PackedFloat32Array([from.x, from.y, was.x, was.y, RES, minf(dt, 0.1)]).to_byte_array(), n))
	was = from


func _step(feet: PackedByteArray, pc: PackedByteArray, n: int) -> void:
	var rd := gpu.rd
	if n > 0:
		rd.buffer_update(buf, 0, feet.size(), feet)
	pc.append_array(PackedInt32Array([n, 0]).to_byte_array())
	var cl := rd.compute_list_begin()
	rd.compute_list_bind_compute_pipeline(cl, prog[1])
	rd.compute_list_bind_uniform_set(cl, binds, 0)
	rd.compute_list_set_push_constant(cl, pc, pc.size())
	rd.compute_list_dispatch(cl, ceili(W / 8.0), ceili(H / 8.0), 1)
	rd.compute_list_end()
