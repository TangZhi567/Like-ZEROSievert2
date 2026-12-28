extends Node
## What people leave in the snow (Snow3D): walks, runs, turns, falls; pictures, numbers, and the picture of the prints
## itself (test_shots/trail_map.bin). Not part of run_all.
## --what=walk,run,fall,pack,blast --tod=morning|dusk|night --seed= --dump=1 --fov=8 (a closer look) --q=0..2 (quality)

var r: Raid


func _clear(c: Vector2i, n: int) -> bool:
	for y in range(-n, n + 1):
		for x in range(-n, n + 1):
			var q := c + Vector2i(x, y)
			if not r.map.in_bounds(q) or r.map.is_solid(q) or r.map.wall_at(q) >= 0 or r.map.t_at_px(r.map.cell_center(q)) != MapData.T.SNOW:
				return false
	return true


func _spot(n: int) -> Vector2:
	var c0 := Vector2(r.map.cw, r.map.ch) * 0.5
	var best := Vector2.ZERO
	var bd := INF
	for y in range(n + 2, r.map.ch - n - 2):
		for x in range(n + 2, r.map.cw - n - 2):
			var d := Vector2(x, y).distance_to(c0)
			if d < bd and _clear(Vector2i(x, y), n):
				bd = d
				best = r.map.cell_center(Vector2i(x, y))
	return best


func _dump() -> void:
	var t := r.view3d.scenery.trail
	var d := {}
	Gpu.run(func(): d.a = t.gpu.rd.texture_get_data(t.pics[0], 0))
	RenderingServer.force_sync()
	var f := FileAccess.open("user://trail_map.bin", FileAccess.WRITE)
	f.store_buffer(d.a)
	AutoTest.log_msg("trace %d bytes, steps %d, marks %d in %d squares, res %d, from %s" % [d.a.size(), t.steps_n, t.total, t.squares.size(), int(t.res), t.from])


func run() -> void:
	var arg := {"what": "walk,run,fall", "tod": "morning", "seed": "1037", "dump": "", "rain": "", "fov": "", "q": ""}
	for a in OS.get_cmdline_user_args():
		for k: String in arg:
			if a.begins_with("--%s=" % k):
				arg[k] = a.get_slice("=", 1)
	var what: PackedStringArray = arg.what.split(",")
	Game.flags["town"] = true
	if arg.q != "":
		Game.quality = int(arg.q)
	Game.raid_region = "town"
	Game.raid_seed = int(arg.seed)
	Game.raid_tod = arg.tod
	Game.raid_rain = arg.rain != ""
	Game.raid_fog = false
	load("res://scripts/main.gd").next = "raid"
	Game.change_scene("res://scenes/main.tscn")
	await AutoTest.seconds(1.0)
	for c in get_tree().current_scene.get_children():
		if c is Raid:
			r = c
	r.events.set_process(false)
	r.ui_layer.visible = false
	r.fog_enabled = false
	if arg.fov != "":
		r.view3d.cam.fov = float(arg.fov)
		r.view3d.cam.attributes = null
	for e in r.enemies:
		e.set_physics_process(false)
		e.velocity = Vector2.ZERO
		e.global_position = Vector2(40, 40)
	var p := r.player
	var t := r.view3d.scenery.trail
	var at := Vector2.ZERO
	for n in [8, 7, 6, 5, 4, 3]:
		at = _spot(n)
		if at != Vector2.ZERO:
			AutoTest.log_msg("open snow %d m round %s" % [n, at / 16.0])
			break
	p.global_position = at + Vector2(-70, 40)
	p.test_aim = at + Vector2(300, 0)
	await AutoTest.seconds(0.8)
	var n0 := t.steps_n
	if "walk" in what:
		for q: Array in [[Vector2(1, -0.5), 1.6], [Vector2(0.6, 0.8), 1.3], [Vector2(-1, 0.3), 1.6], [Vector2(0, -1), 1.0]]:
			p.test_move = q[0]
			p.test_aim = p.global_position + (q[0] as Vector2) * 300.0
			await AutoTest.seconds(q[1])
		p.test_move = Vector2.ZERO
		await AutoTest.seconds(0.6)
		AutoTest.log_msg("walked: %d steps" % (t.steps_n - n0))
		await AutoTest.shot("trail_walk")
	if "run" in what:
		p.global_position = at + Vector2(-90, 60)
		p.test_aim = at + Vector2(300, -200)
		Input.action_press("sprint")
		p.test_move = Vector2(1, -0.7)
		await AutoTest.seconds(1.1)
		for k in 3:
			var n1 := t.steps_n
			while t.steps_n == n1:
				await get_tree().process_frame
			await AutoTest.frames(8)
			await AutoTest.shot("trail_run%d" % k)
		p.test_move = Vector2.ZERO
		Input.action_release("sprint")
		await AutoTest.seconds(0.4)
	if "pack" in what:
		# a hound, a brute and a man go past: paws, heavy boots and their sounds
		p.global_position = at + Vector2(0, 46)
		p.test_aim = at + Vector2(300, -100)
		var l: Array = []
		for k: Array in [["hound", Vector2(-70, -34), 92.0], ["brute", Vector2(-62, 0), 46.0], ["raider_a", Vector2(-66, -64), 62.0]]:
			var a := r.spawn_ai(k[0], at + k[1], 90, "kr7")
			a.set_physics_process(false)
			a.aim_dir = Vector2.RIGHT
			l.append([a, k[2]])
		await AutoTest.seconds(0.4)
		var t0 := Game.ms()
		var last := t0
		var shot := false
		while Game.ms() - t0 < 2300:
			await get_tree().process_frame
			var dt := (Game.ms() - last) / 1000.0
			last = Game.ms()
			for q: Array in l:
				var a: Actor = q[0]
				var w := Vector2(1.0, 0.35 * sin((last - t0) / 420.0))
				a.velocity = w * float(q[1])
				a.aim_dir = w.normalized()
				a.global_position += a.velocity * dt
			if not shot and last - t0 > 1300:
				shot = true
				await AutoTest.shot("trail_pack0")
				last = Game.ms()
		for q: Array in l:
			(q[0] as Actor).velocity = Vector2.ZERO
		await AutoTest.seconds(0.5)
		await AutoTest.shot("trail_pack1")
		for q: Array in l:
			(q[0] as Actor).queue_free()
	if "blast" in what:
		p.global_position = at + Vector2(-60, 60)
		p.test_aim = at + Vector2(300, 0)
		await AutoTest.seconds(0.4)
		p.max_hp = 9000.0
		p.hp = 9000.0
		r.grenades.explode(at + Vector2(16, -6), p)
		await AutoTest.seconds(0.25)
		await AutoTest.shot("trail_blast0")
		await AutoTest.seconds(9.0)
		await AutoTest.shot("trail_blast1")
	if "fall" in what:
		p.global_position = at + Vector2(0, 20)
		p.test_aim = at + Vector2(200, -200)
		await AutoTest.seconds(0.7)
		var l: Array = []
		for k: Array in [["raider_a", Vector2(46, -40)], ["hound", Vector2(0, -60)], ["raider_b", Vector2(70, 10)], ["brute", Vector2(-50, -50)]]:
			if not Foes.LIST.has(k[0]):
				continue
			var a := r.spawn_ai(k[0], p.global_position + k[1], 90, "kr7")
			a.aim_dir = -(k[1] as Vector2).normalized()
			l.append(a)
			a.set_physics_process(false)
		await AutoTest.seconds(0.6)
		for a: Actor in l:
			a.set_physics_process(true)
			var d := (a.global_position - p.global_position).normalized()
			a.take_hit(9000.0, d, p, 9, a.global_position + Vector2(0, -8))
		await AutoTest.seconds(0.2)
		await AutoTest.shot("trail_fall")
		await AutoTest.seconds(3.6)
		await AutoTest.shot("trail_lie")
	if arg.dump != "":
		_dump()
	var heard := []
	for k: String in Sfx._variants:
		if "snow" in k or k.begins_with("step_"):
			heard.append("%s x%d" % [k, Sfx._variants[k].size()])
	AutoTest.log_msg("sounds: %s; marks %d in %d squares" % [", ".join(heard), t.total, t.squares.size()])
	p.test_move = Vector2.INF
	AutoTest.finish(0)
