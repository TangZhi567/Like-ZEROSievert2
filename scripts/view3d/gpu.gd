class_name Gpu
extends RefCounted
## Compute shaders (shaders/hd/*.glsl) on the card that draws the picture: the ground's maps are made by them (Land3D,
## Snow3D). Whatever is made here is freed together with this object. Without a card (headless) ok() is false and
## nobody calls anything else.

var rd: RenderingDevice
var made: Array[RID] = []                  # in the order they were made; freed backwards
var shown: Array[Texture2DRD] = []         # what materials look at


func _init() -> void:
	rd = RenderingServer.get_rendering_device()


func ok() -> bool:
	return rd != null


func _keep(r: RID) -> RID:
	made.append(r)
	return r


## Everything that touches the card goes through here: Godot may draw on a thread of its own.
static func run(c: Callable) -> void:
	RenderingServer.call_on_render_thread(c)


## [shader, pipeline]
func program(name_: String) -> Array:
	var f: RDShaderFile = load("res://shaders/hd/%s.glsl" % name_)
	var sh := _keep(rd.shader_create_from_spirv(f.get_spirv(), name_))
	return [sh, _keep(rd.compute_pipeline_create(sh))]


## fmt: RenderingDevice.DATA_FORMAT_*; data: what it starts with (empty: zeros).
func texture(w: int, h: int, fmt: int, data := PackedByteArray()) -> RID:
	var f := RDTextureFormat.new()
	f.width = w
	f.height = h
	f.format = fmt
	f.usage_bits = RenderingDevice.TEXTURE_USAGE_SAMPLING_BIT | RenderingDevice.TEXTURE_USAGE_STORAGE_BIT | RenderingDevice.TEXTURE_USAGE_CAN_UPDATE_BIT \
		| RenderingDevice.TEXTURE_USAGE_CAN_COPY_FROM_BIT | RenderingDevice.TEXTURE_USAGE_CAN_COPY_TO_BIT
	var t := _keep(rd.texture_create(f, RDTextureView.new(), [] if data.is_empty() else [data]))
	if data.is_empty():
		rd.texture_clear(t, Color(0, 0, 0, 0), 0, 1, 0, 1)
	return t


## The same texture for the materials of the 3D view.
func show(t: RID) -> Texture2DRD:
	var x := Texture2DRD.new()
	x.texture_rd_rid = t
	shown.append(x)
	return x


func buffer(data: PackedByteArray) -> RID:
	if data.is_empty():
		data.resize(16)
	return _keep(rd.storage_buffer_create(data.size(), data))


func sampler(linear: bool, repeat: bool) -> RID:
	var s := RDSamplerState.new()
	s.min_filter = RenderingDevice.SAMPLER_FILTER_LINEAR if linear else RenderingDevice.SAMPLER_FILTER_NEAREST
	s.mag_filter = s.min_filter
	s.repeat_u = RenderingDevice.SAMPLER_REPEAT_MODE_REPEAT if repeat else RenderingDevice.SAMPLER_REPEAT_MODE_CLAMP_TO_EDGE
	s.repeat_v = s.repeat_u
	return _keep(rd.sampler_create(s))


## binds: in the order of the bindings. RID: an image to write; [sampler, texture]: one to read; [buffer]: a buffer.
func binds(shader: RID, list: Array) -> RID:
	var us: Array[RDUniform] = []
	for i in list.size():
		var u := RDUniform.new()
		u.binding = i
		if list[i] is RID:
			u.uniform_type = RenderingDevice.UNIFORM_TYPE_IMAGE
			u.add_id(list[i])
		elif list[i].size() == 2:
			u.uniform_type = RenderingDevice.UNIFORM_TYPE_SAMPLER_WITH_TEXTURE
			u.add_id(list[i][0])
			u.add_id(list[i][1])
		else:
			u.uniform_type = RenderingDevice.UNIFORM_TYPE_STORAGE_BUFFER
			u.add_id(list[i][0])
		us.append(u)
	return _keep(rd.uniform_set_create(us, shader, 0))


func _notification(what: int) -> void:
	if what != NOTIFICATION_PREDELETE or rd == null or made.is_empty():
		return
	for t in shown:
		t.texture_rd_rid = RID()
	run(_free_all.bind(rd, made))


static func _free_all(dev: RenderingDevice, l: Array[RID]) -> void:
	for i in range(l.size() - 1, -1, -1):
		if l[i].is_valid():
			dev.free_rid(l[i])
