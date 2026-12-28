extends Node
## Picture tuning: stands at a few places of a raid and takes shots with different settings of light and materials.
## <shots>/look.json: {tod, region, seed, rain, fog, hud, places: [{name, at: [cell x, y] | "spawn" | "poi<n>", aim: [x, y] px}],
##                   variants: [{name, set: [[target, property, value], ...]}], size: crop}
## or a list of such setups, done one after the other (the name of a setup, "tag", goes in front of its pictures).
## "wide": 2.2 takes pictures of whole places from further away, without the dark outside the field of view.
## Targets: look (Daylight3D.look), env, sun, cam, dof, view, and the shaders post, veil, ground, grass, leaf, wood, low,
## tall, house, in. Lists of three become colours or vectors.

var r: Raid
var was := {}


func _num(v: Variant, color: bool) -> Variant:
	if v is Array and v.size() == 3:
		return Color(v[0], v[1], v[2]) if color else Vector3(v[0], v[1], v[2])
	if v is Array and v.size() == 2:
		return Vector2(v[0], v[1])
	return v


func _target(n: String) -> Variant:
	var v: View3D = r.view3d
	match n:
		"env": return v.env
		"sun": return v.sun
		"cam": return v.cam
		"dof": return v.cam.attributes
		"view": return v
		"post": return v.post_mat
		"veil": return v.veil_mat
		"ground": return v.scenery.ground_mat
		"grass": return v.scenery.grass_mat
		"leaf": return v.scenery.leaf_mat
		"wood": return v.scenery.wood_mat
		"low": return v.scenery.low_mat
		"bank": return v.day.bank_mat
		"lamps": return v.lamps
		"tall": return v.scenery.tall_mat
		"house": return v.scenery.house_mat
		"in": return v.scenery.in_mat
		"man": return Mats.prop({"own": 1.0, "out": 0.0, "wear": 0.5, "line": 0.014, "fill": Rig3D.FILL})
		"gun": return Mats.prop({"own": 1.0, "out": 0.0, "wear": 0.22, "line": 0.011, "fill": Rig3D.FILL})
	return null


func _apply(list: Array) -> void:
	var day := r.view3d.day
	for q in list:
		if q[0] == "look":
			var key := "look " + str(q[1])
			if not was.has(key):
				was[key] = ["look", q[1], day.look[q[1]]]
			day.look[q[1]] = _num(q[2], day.look[q[1]] is Color)
	day.apply()
	for q in list:
		if q[0] == "look":
			continue
		if q[0] == "shadows":            # quality of the sun's soft shadows, 0 to 5
			RenderingServer.directional_soft_shadow_filter_set_quality(int(q[2]))
			continue
		var t = _target(q[0])
		var key := "%s %s" % [q[0], q[1]]
		if t is ShaderMaterial and q[1] == "render_priority":
			if not was.has(key):
				was[key] = [q[0], q[1], t.render_priority]
			t.render_priority = int(q[2])
		elif t is ShaderMaterial:
			if not was.has(key):
				was[key] = [q[0], q[1], t.get_shader_parameter(q[1])]
			t.set_shader_parameter(q[1], _num(q[2], false))
		else:
			if not was.has(key):
				was[key] = [q[0], q[1], t.get(q[1])]
			t.set(q[1], _num(q[2], t.get(q[1]) is Color))


func _restore() -> void:
	for key in was:
		var q: Array = was[key]
		if q[0] == "look":
			r.view3d.day.look[q[1]] = q[2]
		else:
			var t = _target(q[0])
			if t is ShaderMaterial and q[1] != "render_priority":
				t.set_shader_parameter(q[1], q[2])
			else:
				t.set(q[1], q[2])
	was.clear()
	r.view3d.day.apply()


func run() -> void:
	var all: Variant = JSON.parse_string(FileAccess.get_file_as_string(AutoTest.shot_dir + "/look.json"))
	for cfg: Dictionary in (all if all is Array else [all]):
		await _setup(cfg)
	AutoTest.log_msg("fps=%d draw_calls=%d prims=%d" % [Engine.get_frames_per_second(),
		Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)])
	AutoTest.finish(0)


func _setup(cfg: Dictionary) -> void:
	was.clear()
	Game.flags["town"] = true
	Game.flags["power"] = cfg.get("power", false)
	Game.raid_region = cfg.get("region", "forest")
	Game.raid_seed = int(cfg.get("seed", 1037))
	Game.raid_tod = cfg.get("tod", "dusk")
	Game.raid_rain = cfg.get("rain", false)
	Game.raid_fog = cfg.get("fog", false)
	var hub: bool = cfg.get("hub", false)
	if cfg.has("base"):
		for k in Base.FAC:
			Game.base[k] = mini(int(cfg.base), Base.max_level(k))
	load("res://scripts/main.gd").next = "hub" if hub else "raid"
	Game.change_scene("res://scenes/main.tscn")
	r = null
	for k in 600:
		await get_tree().process_frame
		if k < 5 or get_tree().current_scene == null:
			continue
		for c in get_tree().current_scene.get_children():
			if c is Raid and c.view3d:
				r = c
		if r:
			break
	await AutoTest.seconds(0.6)
	if r.events:
		r.events.set_process(false)
	if cfg.has("quality"):
		Game.quality = int(cfg.quality)
		Game.quality_changed.emit()
	if cfg.has("wide"):
		var v := r.view3d
		v.step_back = float(cfg.wide)
		v.cam.far *= v.step_back
		v.cam.attributes = null
		v.sun.directional_shadow_max_distance *= v.step_back
		v.env.volumetric_fog_length *= v.step_back
		v.see_through = false
		r.fog_enabled = false
	var p := r.player
	if not cfg.get("hud", false):
		r.ui_layer.visible = false
	for e in r.enemies:
		if is_instance_valid(e):
			e.set_physics_process(false)
	for pl in cfg.places:
		var at: Variant = pl.get("at", "spawn")
		var c := r.map.player_spawn
		if at is Array:
			c = r.map.cell_center(Vector2i(int(at[0]), int(at[1])))
		elif str(at).begins_with("lamp:"):              # lamp:post, lamp:hook:2 (the third of them)
			var q := str(at).split(":")
			var l: Array = r.map.lamps.filter(func(e): return e.kind == q[1] and e.on != 0)
			c = l[mini(int(q[2]) if q.size() > 2 else 0, l.size() - 1)].pos if not l.is_empty() else c
			c = r.free_pos_near(c + (Vector2(34, 30) if float(cfg.get("wide", 1.0)) > 0.7 else Vector2(14, 12)))
		elif str(at).begins_with("poi"):
			var rc: Rect2i = r.map.pois[int(str(at).trim_prefix("poi"))].rect
			c = Vector2(rc.position.x + rc.size.x * 0.5, rc.end.y + 2) * MapData.CELL
		if pl.has("off"):
			c += Vector2(pl.off[0], pl.off[1])
		p.global_position = c
		p.hp = 100.0
		p.test_aim = c + _num(pl.get("aim", [60, -90]), false)
		p.test_aim_hold = pl.get("ads", false)
		await AutoTest.seconds(1.2)
		for v in cfg.variants:
			_apply(v.get("set", []))
			p.hp = 100.0
			await AutoTest.frames(24 if r.view3d.env.volumetric_fog_enabled else 6)        # the mist takes its time
			await AutoTest.shot("%s%s_%s" % [cfg.get("tag", ""), pl.name, v.name])
			_restore()
