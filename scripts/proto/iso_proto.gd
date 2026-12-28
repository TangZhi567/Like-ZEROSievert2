extends Node3D
## Visual prototype of the isometric 3D pixel-art direction (not gameplay).
## 3D world (ground, walls, props, lights, shadows) + pixel sprites as billboards (characters, trees).

const PX_PER_M := 23.0
const PIX := 1.0 / PX_PER_M
var light_dir := Vector3.ZERO
var flames: Array = []
var t := 0.0
var tod := "dusk"
var cam: Camera3D
var sun: DirectionalLight3D
var env: Environment
var atlas: Image
const SPRITE_SHADER := preload("res://shaders/iso_sprite.gdshader")


func _ready() -> void:
	tod = Game.get_meta("iso_tod", "dusk")
	RenderingServer.directional_soft_shadow_filter_set_quality(RenderingServer.SHADOW_QUALITY_HARD)
	RenderingServer.positional_soft_shadow_filter_set_quality(RenderingServer.SHADOW_QUALITY_HARD)
	get_viewport().msaa_3d = Viewport.MSAA_DISABLED
	get_viewport().screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
	atlas = Game.tex("walls").get_image()
	_env()
	_camera()
	_ground()
	_ruin(Vector3(-5, 0, -6), Vector2i(9, 6), 1, 0.25)
	_cabin(Vector3(5, 0, 1), Vector2i(6, 5))
	_campfire(Vector3(1.5, 0, 4.0))
	_car(Vector3(-6.5, 0, 4.5), 0.5)
	for p in [Vector3(-3.5, 0, -4.5), Vector3(-2.6, 0, -4.4), Vector3(1.8, 0, -3.0)]:
		_crate(p)
	_barrel(Vector3(-0.5, 0, -1.2), Color8(132, 66, 40))
	_barrel(Vector3(9.6, 0, 0.6), Color8(70, 86, 96))
	_sandbags(Vector3(-1.0, 0, 8.0))
	_trees()
	# characters
	_actor("body_player", "gun_kr7", Vector3(0.6, 0, 6.2), 1)
	_actor("body_raider_a", "gun_kr7", Vector3(-2.0, 0, -2.4), -1)
	_actor("body_raider_elite", "gun_mr3", Vector3(6.6, 0, 3.6), -1)
	_actor("body_raider_c", "gun_toz12", Vector3(-6.0, 0, 7.4), 1)
	_post()
	var cl := CanvasLayer.new()
	add_child(cl)
	var hud := Control.new()
	hud.size = Game.VIEW
	hud.draw.connect(_mock_hud.bind(hud))
	cl.add_child(hud)


# ------------------------------------------------------------------ environment
func _env() -> void:
	var we := WorldEnvironment.new()
	env = Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.06, 0.07, 0.09)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.glow_enabled = true
	env.glow_intensity = 0.6
	env.glow_hdr_threshold = 1.1
	env.ssao_enabled = true
	env.ssao_radius = 0.8
	env.ssao_intensity = 1.6
	env.fog_enabled = true
	env.fog_density = 0.006
	we.environment = env
	add_child(we)
	sun = DirectionalLight3D.new()
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	sun.directional_shadow_max_distance = 45.0
	sun.shadow_bias = 0.04
	match tod:
		"morning":
			sun.rotation_degrees = Vector3(-42, -25, 0)
			sun.light_color = Color(1.0, 0.95, 0.86)
			sun.light_energy = 1.25
			env.ambient_light_color = Color(0.55, 0.6, 0.7)
			env.ambient_light_energy = 0.75
			env.fog_light_color = Color(0.7, 0.75, 0.8)
		"night":
			sun.rotation_degrees = Vector3(-55, 30, 0)
			sun.light_color = Color(0.55, 0.65, 0.95)
			sun.light_energy = 0.35
			env.ambient_light_color = Color(0.25, 0.3, 0.48)
			env.ambient_light_energy = 0.5
			env.fog_light_color = Color(0.1, 0.12, 0.2)
		_:
			sun.rotation_degrees = Vector3(-24, -35, 0)
			sun.light_color = Color(1.0, 0.72, 0.5)
			sun.light_energy = 1.1
			env.ambient_light_color = Color(0.42, 0.42, 0.58)
			env.ambient_light_energy = 0.6
			env.fog_light_color = Color(0.5, 0.42, 0.42)
	add_child(sun)
	light_dir = -sun.global_transform.basis.z


func _camera() -> void:
	cam = Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = 360.0 / PX_PER_M  # vertical meters on screen -> 32 px per meter
	cam.near = 0.5
	cam.far = 120.0
	cam.rotation_degrees = Vector3(-35, 45, 0)
	var target := Vector3(0.5, 0, 1.5)
	cam.position = target + cam.basis.z * 40.0
	add_child(cam)
	cam.make_current()


func _post() -> void:
	var mi := MeshInstance3D.new()
	var q := QuadMesh.new()
	mi.mesh = q
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/iso_post.gdshader")
	mi.material_override = m
	mi.extra_cull_margin = 16384.0
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	cam.add_child(mi)
	mi.position = Vector3(0, 0, -1.0)


# ------------------------------------------------------------------ materials
func _toon(col: Color, tex: Texture2D = null, tri_scale := 1.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.diffuse_mode = BaseMaterial3D.DIFFUSE_TOON
	m.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	m.roughness = 1.0
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	if tex:
		m.albedo_texture = tex
		m.uv1_triplanar = true
		m.uv1_world_triplanar = true
		m.uv1_scale = Vector3.ONE * tri_scale
	return m


func _atlas_tex(col: int, row: int, front: bool) -> Texture2D:
	# walls atlas: 16px tiles, rows = material, cols 0-3 top, 4-7 front (12 px tall)
	var h := 12 if front else 16
	var x0 := (4 if front else 0) * 16
	var y0 := row * 16
	var img := Image.create(64, h * 2, false, Image.FORMAT_RGBA8)
	for k in 4:
		img.blit_rect(atlas, Rect2i(x0 + k * 16, y0, 16, h), Vector2i(k * 16, 0))
		img.blit_rect(atlas, Rect2i(x0 + ((k + 2) % 4) * 16, y0, 16, h), Vector2i(k * 16, h))
	return ImageTexture.create_from_image(img)


func _box(pos: Vector3, size: Vector3, mat: Material, cast := true) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = size
	mi.mesh = b
	mi.material_override = mat
	mi.position = pos + Vector3(0, size.y * 0.5, 0)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if cast else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	return mi


# ------------------------------------------------------------------ world
func _ground() -> void:
	var mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(80, 80)
	mi.mesh = pm
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/iso_ground.gdshader")
	var fn := FastNoiseLite.new()
	fn.seed = 3
	fn.frequency = 0.02
	fn.fractal_octaves = 3
	var nt := NoiseTexture2D.new()
	nt.noise = fn
	nt.seamless = true
	nt.width = 256
	nt.height = 256
	m.set_shader_parameter("noise_tex", nt)
	m.set_shader_parameter("texel", PX_PER_M / 2.0)
	mi.material_override = m
	add_child(mi)


func _ruin(origin: Vector3, sz: Vector2i, row: int, broken: float) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var side_tex := _atlas_tex(0, row, true)
	var wall_m := _toon(Color(1, 1, 1), side_tex, PX_PER_M / 64.0)
	var top_m := _toon(Color(0.62, 0.6, 0.58))
	var floor_m := _toon(Color(0.42, 0.41, 0.4), _atlas_tex(0, 0, false), PX_PER_M / 64.0)
	_box(origin + Vector3(sz.x * 0.5, -0.05, sz.y * 0.5), Vector3(sz.x, 0.12, sz.y), floor_m, false)
	for x in sz.x:
		for z in sz.y:
			var edge := x == 0 or z == 0 or x == sz.x - 1 or z == sz.y - 1
			if not edge:
				continue
			if (z == sz.y - 1 and (x == 3 or x == 4)) or (x == sz.x - 1 and z == 2):
				continue  # doors
			var h := 2.4
			if rng.randf() < broken:
				h = rng.randf_range(0.4, 1.4)
			var p := origin + Vector3(x + 0.5, 0, z + 0.5)
			_box(p, Vector3(1, h, 1), wall_m)
			_box(p + Vector3(0, h, 0), Vector3(1.02, 0.08, 1.02), top_m)
			if h < 1.5 and rng.randf() < 0.7:
				_box(p + Vector3(rng.randf_range(-0.6, 0.6), 0, rng.randf_range(0.6, 1.0)), Vector3(0.35, 0.2, 0.3), wall_m)
	var lamp := OmniLight3D.new()
	lamp.light_color = Color(1.0, 0.78, 0.5)
	lamp.light_energy = 1.4
	lamp.omni_range = 6.0
	lamp.shadow_enabled = true
	lamp.position = origin + Vector3(2.0, 1.6, 2.0)
	add_child(lamp)
	flames.append([lamp, 1.4])


func _cabin(origin: Vector3, sz: Vector2i) -> void:
	var wood_tex := _atlas_tex(0, 2, true)
	var wall_m := _toon(Color(1, 1, 1), wood_tex, PX_PER_M / 64.0)
	var roof_m := _toon(Color(0.36, 0.25, 0.2), _atlas_tex(0, 3, false), PX_PER_M / 64.0)
	var floor_m := _toon(Color(0.55, 0.42, 0.3), _atlas_tex(0, 2, false), PX_PER_M / 64.0)
	_box(origin + Vector3(sz.x * 0.5, -0.05, sz.y * 0.5), Vector3(sz.x, 0.12, sz.y), floor_m, false)
	for x in sz.x:
		for z in sz.y:
			if x != 0 and z != 0 and x != sz.x - 1 and z != sz.y - 1:
				continue
			if z == sz.y - 1 and x == 2:
				continue
			_box(origin + Vector3(x + 0.5, 0, z + 0.5), Vector3(1, 2.4, 1), wall_m)
	# gable roof: prism with the ridge running along X, plus gable ends
	var roof := MeshInstance3D.new()
	var pr := PrismMesh.new()
	pr.size = Vector3(sz.y + 0.8, 1.6, sz.x + 0.6)
	roof.mesh = pr
	roof.material_override = roof_m
	roof.rotation_degrees.y = 90
	roof.position = origin + Vector3(sz.x * 0.5, 2.4 + 0.8, sz.y * 0.5)
	add_child(roof)
	var win := OmniLight3D.new()
	win.light_color = Color(1.0, 0.8, 0.5)
	win.light_energy = 0.9
	win.omni_range = 4.0
	win.position = origin + Vector3(2.5, 1.0, sz.y + 0.8)
	add_child(win)


func _crate(p: Vector3) -> void:
	var tex: Texture2D = Game.tex("crate")
	var m := _toon(Color(0.72, 0.55, 0.36))
	var b := _box(p, Vector3(0.75, 0.6, 0.75), m)
	b.rotation_degrees.y = randf_range(-12, 12)
	_box(p + Vector3(0, 0.6, 0), Vector3(0.78, 0.06, 0.78), _toon(Color(0.58, 0.42, 0.26)))


func _barrel(p: Vector3, col: Color) -> void:
	var mi := MeshInstance3D.new()
	var cy := CylinderMesh.new()
	cy.top_radius = 0.32
	cy.bottom_radius = 0.32
	cy.height = 0.9
	cy.radial_segments = 12
	mi.mesh = cy
	mi.material_override = _toon(col)
	mi.position = p + Vector3(0, 0.45, 0)
	add_child(mi)


func _car(p: Vector3, rot: float) -> void:
	var root := Node3D.new()
	root.position = p
	root.rotation.y = rot
	add_child(root)
	var body := _toon(Color(0.36, 0.42, 0.4))
	var rust := _toon(Color(0.5, 0.3, 0.18))
	var glass := _toon(Color(0.16, 0.2, 0.24))
	for spec in [[Vector3(0, 0.3, 0), Vector3(4.0, 0.7, 1.8), body], [Vector3(-0.2, 1.0, 0), Vector3(2.0, 0.6, 1.6), glass],
			[Vector3(-0.2, 1.6, 0), Vector3(2.1, 0.08, 1.65), body], [Vector3(1.4, 1.0, 0.5), Vector3(0.6, 0.02, 0.6), rust]]:
		var mi := MeshInstance3D.new()
		var b := BoxMesh.new()
		b.size = spec[1]
		mi.mesh = b
		mi.material_override = spec[2]
		mi.position = spec[0] + Vector3(0, spec[1].y * 0.5, 0)
		root.add_child(mi)
	for w in [Vector3(-1.3, 0.3, 0.92), Vector3(1.3, 0.3, 0.92), Vector3(-1.3, 0.3, -0.92), Vector3(1.3, 0.3, -0.92)]:
		var mi := MeshInstance3D.new()
		var c := CylinderMesh.new()
		c.top_radius = 0.34
		c.bottom_radius = 0.34
		c.height = 0.25
		mi.mesh = c
		mi.rotation_degrees.x = 90
		mi.material_override = _toon(Color(0.08, 0.08, 0.08))
		mi.position = w
		root.add_child(mi)


func _sandbags(p: Vector3) -> void:
	var m := _toon(Color(0.6, 0.55, 0.4))
	for row in 2:
		for i in 5 - row:
			var mi := MeshInstance3D.new()
			var cap := CapsuleMesh.new()
			cap.radius = 0.2
			cap.height = 0.8
			mi.mesh = cap
			mi.rotation_degrees = Vector3(0, 0, 90)
			mi.material_override = m
			mi.position = p + Vector3(i * 0.72 + row * 0.36 - 1.4, 0.18 + row * 0.32, 0)
			add_child(mi)


func _campfire(p: Vector3) -> void:
	_billboard("campfire", p, false)
	var fl := Sprite3D.new()
	fl.texture = Game.tex("flame")
	fl.hframes = 4
	_setup_sprite(fl, "flame", p + Vector3(0, 0.05, 0.02))
	fl.shaded = false
	fl.modulate = Color(1.6, 1.3, 1.0)
	add_child(fl)
	flames.append([fl, 0.0])
	var l := OmniLight3D.new()
	l.light_color = Color(1.0, 0.6, 0.3)
	l.light_energy = 2.4
	l.omni_range = 9.0
	l.shadow_enabled = true
	l.position = p + Vector3(0, 0.6, 0)
	add_child(l)
	flames.append([l, 2.4])
	for i in 4:
		var a := TAU * i / 4.0 + 0.5
		var mi := MeshInstance3D.new()
		var c := CylinderMesh.new()
		c.top_radius = 0.16
		c.bottom_radius = 0.16
		c.height = 1.1
		c.radial_segments = 8
		mi.mesh = c
		mi.material_override = _toon(Color(0.42, 0.3, 0.2))
		mi.position = p + Vector3(cos(a) * 1.5, 0.16, sin(a) * 1.5)
		mi.rotation = Vector3(PI / 2, -a + PI / 2, 0)
		add_child(mi)


func _trees() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var placed: Array = []
	for i in 260:
		var p := Vector3(rng.randf_range(-26, 26), 0, rng.randf_range(-26, 26))
		if Rect2(-6.5, -7.5, 12, 9).has_point(Vector2(p.x, p.z)) or Rect2(3.5, -0.5, 9, 8).has_point(Vector2(p.x, p.z)):
			continue
		if Vector2(p.x - 1.0, p.z - 4.5).length() < 8.5:
			continue
		if Vector2(p.x + 6.0, p.z - 6.0).length() < 3.5:
			continue
		var road_y := sin(p.x * 0.18) * 2.6 + p.x * 0.25 + 3.0
		if abs(p.z - road_y) < 2.4:
			continue
		var ok := true
		for q in placed:
			if q.distance_to(p) < 2.2:
				ok = false
				break
		if not ok:
			continue
		placed.append(p)
		var name_ := "tree_side_%d_%d" % [rng.randi() % 4, rng.randi() % 2]
		if rng.randf() < 0.18:
			name_ = "birch_side_%d" % (rng.randi() % 2)
		_billboard(name_, p, true)
		if rng.randf() < 0.4:
			_billboard("bush_%d" % (rng.randi() % 2), p + Vector3(rng.randf_range(-1.2, 1.2), 0, rng.randf_range(0.5, 1.2)), false)


# ------------------------------------------------------------------ sprites
func _setup_sprite(s: Sprite3D, name_: String, p: Vector3) -> void:
	s.pixel_size = PIX
	s.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	s.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	s.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
	s.shaded = true
	s.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var meta: Dictionary = Game.meta(name_)
	var fw: float = meta.get("frame_w", s.texture.get_width() / max(1, s.hframes))
	var fh: float = meta.get("frame_h", s.texture.get_height())
	var o: Vector2 = Game.mv(name_, "origin", Vector2(fw * 0.5, fh))
	s.centered = true
	s.offset = Vector2(fw * 0.5 - o.x, o.y - fh * 0.5)
	s.position = p
	if s.billboard != BaseMaterial3D.BILLBOARD_DISABLED:
		var m := ShaderMaterial.new()
		m.shader = SPRITE_SHADER
		m.set_shader_parameter("tex", s.texture)
		s.material_override = m


## Billboard sprite + (optionally) a shadow-only copy facing the sun so it casts a proper shape.
func _billboard(name_: String, p: Vector3, shadow: bool, hframes := 1, flip := false) -> Sprite3D:
	var s := Sprite3D.new()
	s.texture = Game.tex(name_)
	s.hframes = hframes
	s.flip_h = flip
	_setup_sprite(s, name_, p)
	add_child(s)
	if shadow:
		var sh := Sprite3D.new()
		sh.texture = s.texture
		sh.hframes = hframes
		sh.flip_h = flip
		_setup_sprite(sh, name_, p)
		sh.billboard = BaseMaterial3D.BILLBOARD_DISABLED
		sh.material_override = null
		sh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
		var d := Vector3(light_dir.x, 0, light_dir.z).normalized()
		sh.rotation.y = atan2(d.x, d.z)
		add_child(sh)
	return s


func _actor(body: String, gun: String, p: Vector3, face: int) -> void:
	var s := _billboard(body, p, true, 8, face < 0)
	var g := Sprite3D.new()
	g.texture = Game.tex(gun)
	g.pixel_size = PIX
	g.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	g.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	g.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
	g.flip_h = face < 0
	var piv: Vector2 = Game.mv(gun, "pivot", Vector2.ZERO)
	var gp: Vector2 = Game.mv(body, "gun_pivot", Vector2(2, -10))
	var tw := g.texture.get_width()
	var th := g.texture.get_height()
	var px := piv.x if face > 0 else tw - piv.x
	g.offset = Vector2(tw * 0.5 - px + gp.x * face, piv.y - th * 0.5 - gp.y)
	g.position = p + Vector3(0, 0, 0)
	var gm := ShaderMaterial.new()
	gm.shader = SPRITE_SHADER
	gm.set_shader_parameter("tex", g.texture)
	gm.render_priority = 1
	g.material_override = gm
	g.no_depth_test = false
	add_child(g)
	# blob shadow under feet
	var d := MeshInstance3D.new()
	var cy := CylinderMesh.new()
	cy.top_radius = 0.32
	cy.bottom_radius = 0.32
	cy.height = 0.01
	d.mesh = cy
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0, 0, 0, 0.35)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	d.material_override = m
	d.position = p + Vector3(0, 0.02, 0)
	d.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(d)


func _process(delta: float) -> void:
	t += delta
	for f in flames:
		if f[0] is Sprite3D:
			f[0].frame = int(t * 10.0) % 4
		else:
			f[0].light_energy = f[1] * (0.85 + 0.15 * sin(t * 13.0) * sin(t * 7.3 + 1.0))


func _mock_hud(h: Control) -> void:
	var f := Game.font
	var txt := Color8(220, 214, 192)
	var dim := Color8(150, 146, 130)
	var bg := Color(0.04, 0.045, 0.05, 0.82)
	var line := Color8(76, 80, 70)
	var tods := {"morning": "清晨", "dusk": "黄昏", "night": "夜晚"}
	# zone
	h.draw_rect(Rect2(6, 6, 236, 40), bg)
	h.draw_rect(Rect2(6, 6, 236, 40), line, false, 1.0)
	h.draw_string(f, Vector2(12, 20), "第四林场 · 第3天 · " + tods.get(tod, ""), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, txt)
	h.draw_string(f, Vector2(200, 20), "24:17", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, txt)
	h.draw_string(f, Vector2(12, 38), "撤离：旧铁路桥 东北 214m", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color8(124, 214, 146))
	# vitals
	h.draw_rect(Rect2(6, 290, 196, 64), bg)
	h.draw_rect(Rect2(6, 290, 196, 64), line, false, 1.0)
	h.draw_string(f, Vector2(12, 304), "生命", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, txt)
	h.draw_rect(Rect2(44, 296, 140, 6), Color8(60, 30, 28))
	h.draw_rect(Rect2(44, 296, 112, 6), Color8(200, 60, 50))
	h.draw_string(f, Vector2(12, 320), "体力", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, txt)
	h.draw_rect(Rect2(44, 312, 140, 4), Color8(124, 214, 146))
	h.draw_string(f, Vector2(12, 336), "饱食 64   水分 58", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color8(236, 210, 140))
	h.draw_string(f, Vector2(12, 350), "负重 11.4kg", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, dim)
	# weapon
	h.draw_rect(Rect2(448, 290, 186, 64), bg)
	h.draw_rect(Rect2(448, 290, 186, 64), line, false, 1.0)
	h.draw_string(f, Vector2(456, 304), "KR-7 突击步枪", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, txt)
	h.draw_string(f, Vector2(456, 326), "27 /90", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, txt)
	h.draw_string(f, Vector2(560, 326), "全自动", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color8(226, 132, 58))
	h.draw_string(f, Vector2(456, 346), "7.62×39 FMJ", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, dim)
	# minimap
	h.draw_rect(Rect2(548, 6, 86, 70), bg)
	h.draw_rect(Rect2(548, 6, 86, 70), line, false, 1.0)
	h.draw_string(f, Vector2(552, 72), "M 地图", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, dim)
	# crosshair
	var cpos := Vector2(390, 150)
	for d in [Vector2(1, 0), Vector2(-1, 0), Vector2(0, 1), Vector2(0, -1)]:
		h.draw_line(cpos + d * 4, cpos + d * 8, Color(1, 1, 1, 0.9), 1.0)
