class_name IconStage
extends SubViewport
## A small studio: one thing in front of nothing, lit from the upper left, photographed so that it fills the frame.
## tools/gen_icons.py takes the pictures of all items with it (scenario "icons"); in the game it makes the pictures of
## guns with whatever is bolted onto them (Icons.gun).

var cam := Camera3D.new()
var root := Node3D.new()
var busy := false


func _init() -> void:
	own_world_3d = true
	transparent_bg = true
	msaa_3d = Viewport.MSAA_8X
	render_target_update_mode = SubViewport.UPDATE_DISABLED
	size = Vector2i(64, 64)
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.8, 0.84, 0.9)
	sky_mat.sky_horizon_color = Color(0.42, 0.44, 0.48)
	sky_mat.ground_horizon_color = Color(0.22, 0.21, 0.2)
	sky_mat.ground_bottom_color = Color(0.1, 0.09, 0.08)
	sky_mat.sun_angle_max = 0.0
	var sky := Sky.new()
	sky.sky_material = sky_mat
	sky.radiance_size = Sky.RADIANCE_SIZE_128
	var env := Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_sky_contribution = 1.0
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.background_energy_multiplier = 1.0
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = 1.75
	env.ssao_enabled = true
	env.ssao_radius = 0.25
	env.ssao_intensity = 1.6
	cam.environment = env
	add_child(root)
	add_child(cam)
	for q in [[Vector3(-42, -38, 0), Color(1.0, 0.95, 0.86), 2.1, true], [Vector3(-18, 148, 0), Color(0.75, 0.86, 1.0), 0.8, false]]:
		var l := DirectionalLight3D.new()
		l.rotation_degrees = q[0]
		l.light_color = q[1]
		l.light_energy = q[2]
		l.shadow_enabled = q[3]
		l.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
		l.directional_shadow_max_distance = 40.0
		l.shadow_bias = 0.03
		cam.add_child(l)


func clear() -> void:
	for c in root.get_children():
		root.remove_child(c)
		c.queue_free()


## Meshes -> picture. turn: pitch, yaw, roll of the camera in degrees; line: width of the ink outline.
func take(list: Array, turn: Vector3, px: Vector2i, line := 0.012, margin := 0.05) -> Image:
	while busy:
		await get_tree().process_frame
	busy = true
	clear()
	var mat := Mats.prop({"own": 1.0, "out": 0.0, "wear": 0.35, "grime": 0.6, "line": line})
	var bs := Basis.from_euler(turn * PI / 180.0)
	var a := Vector3.INF
	var b := -Vector3.INF
	for m: ArrayMesh in list:
		Mats.put(root, m, mat)
		for s in m.get_surface_count():
			for v: Vector3 in m.surface_get_arrays(s)[Mesh.ARRAY_VERTEX]:
				var q := v * bs            # in the camera's frame
				a = a.min(q)
				b = b.max(q)
	var ext := b - a
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.keep_aspect = Camera3D.KEEP_HEIGHT
	cam.size = maxf(ext.y, ext.x * px.y / px.x) / (1.0 - margin * 2.0)
	cam.near = 0.05
	cam.far = ext.z + 10.0
	cam.basis = bs
	cam.position = bs * Vector3((a.x + b.x) * 0.5, (a.y + b.y) * 0.5, b.z + 4.0)
	var img := await _shoot(px)
	busy = false
	return img


## Head and shoulders of a person.
func face(kind: String, px: Vector2i, gun := "") -> Image:
	while busy:
		await get_tree().process_frame
	busy = true
	clear()
	var r := Rig3D.new()
	root.add_child(r)
	r.setup(kind)
	r.set_gun(gun, {})
	r.face = 0.0
	r.mi.material_override = Hero3D.material(0.012, 0.0) if r.hero else Mats.prop({"own": 1.0, "out": 0.0, "wear": 0.4, "grime": 0.7, "line": 0.0045})
	for i in 40:
		r.update(1.0 / 30.0)
		r.paint(0.0)
	cam.projection = Camera3D.PROJECTION_PERSPECTIVE
	cam.fov = 17.0
	cam.near = 0.05
	cam.far = 20.0
	cam.basis = Basis.from_euler(Vector3(-0.06, 0.45, 0.0))
	cam.position = Vector3(r.head_w.x, r.head_w.y - 0.06, r.head_w.z) + cam.basis.z * 2.25
	var env := cam.environment               # clothes are lighter than most items: less light, so that cloth looks like cloth
	env.tonemap_exposure = 1.05
	env.background_energy_multiplier = 0.65
	var img := await _shoot(px)
	env.tonemap_exposure = 1.75
	env.background_energy_multiplier = 1.0
	busy = false
	return img


func _shoot(px: Vector2i) -> Image:
	size = px
	cam.make_current()
	render_target_update_mode = SubViewport.UPDATE_ALWAYS
	for i in 3:
		await RenderingServer.frame_post_draw
	var img := get_texture().get_image()
	render_target_update_mode = SubViewport.UPDATE_DISABLED
	return img
