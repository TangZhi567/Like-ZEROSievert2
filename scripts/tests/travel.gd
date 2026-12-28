extends Node
## Hitches: the camera runs across the land at a sprint while a dozen people walk round it; how long the frames take, the
## usual ones and the worst.  --tod=morning|dusk|night  --region=forest|town  --q=0..2. Not part of run_all.

var r: Raid


func _say(nm: String, l: PackedFloat32Array) -> void:
	var s := l.duplicate()
	s.sort()
	var sum := 0.0
	for x in s:
		sum += x
	var n := s.size()
	AutoTest.log_msg("%-8s mean %5.2f  p50 %5.2f  p95 %5.2f  p99 %5.2f  worst %5.2f ms" % [nm, sum / n, s[n / 2], s[n * 95 / 100], s[n * 99 / 100], s[n - 1]])


func run() -> void:
	var arg := {"tod": "morning", "region": "town", "q": ""}
	for a in OS.get_cmdline_user_args():
		for k: String in arg:
			if a.begins_with("--%s=" % k):
				arg[k] = a.get_slice("=", 1)
	if arg.q != "":
		Game.quality = int(arg.q)
	Game.flags["town"] = true
	Game.raid_region = arg.region
	Game.raid_seed = 1037
	Game.raid_tod = arg.tod
	Game.raid_rain = false
	Game.raid_fog = false
	load("res://scripts/main.gd").next = "raid"
	Game.change_scene("res://scenes/main.tscn")
	await AutoTest.seconds(1.5)
	for c in get_tree().current_scene.get_children():
		if c is Raid:
			r = c
	r.events.set_process(false)
	for e in r.enemies:
		e.process_mode = Node.PROCESS_MODE_DISABLED
	var p := r.player
	p.set_physics_process(false)
	var from := Vector2(r.map.cw * 0.22, r.map.ch * 0.40) * 16.0
	var way := Vector2(1.0, 0.16).normalized()
	p.global_position = from
	var l: Array = []
	for i in 12:
		var a := r.spawn_ai("raider_a", from + Vector2(-90 + (i % 4) * 44, -70 + (i / 4) * 54), 90, "kr7")
		a.process_mode = Node.PROCESS_MODE_DISABLED
		a.aim_dir = way
		l.append(a)
	var vp := get_viewport().get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(vp, true)
	await AutoTest.seconds(1.5)
	var dts := PackedFloat32Array()
	var gpu := PackedFloat32Array()
	var view := PackedFloat32Array()
	var was := Time.get_ticks_usec()
	var t0 := was
	while was - t0 < 12000000:
		await get_tree().process_frame
		var now := Time.get_ticks_usec()
		var dt := (now - was) / 1e6
		was = now
		dts.append(dt * 1000.0)
		gpu.append(RenderingServer.viewport_get_measured_render_time_gpu(vp))
		view.append(r.view3d.ms)
		p.velocity = way * 115.0
		p.aim_dir = way
		p.global_position += p.velocity * dt
		for a: Actor in l:
			a.velocity = p.velocity
			a.global_position += a.velocity * dt
	AutoTest.log_msg("%s %s q%d: %d frames, %.0f a second" % [arg.region, arg.tod, Game.quality, dts.size(), dts.size() / 12.0])
	_say("frame", dts)
	_say("gpu", gpu)
	_say("view", view)
	AutoTest.finish(0)
