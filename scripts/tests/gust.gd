extends Node
## Is the wind in the grass smooth? A film of the meadow, frame by frame: first nobody moves, then the camera follows the
## player, then a crowd walks through it. Run with: --write-movie <dir>/f.png --fixed-fps 60 (the frames of each part are
## in the log). --long=1: a picture every half second instead. Not part of run_all.  --at=x,y (cells) --region= --tod=

const PART := 100          # frames

var r: Raid


func run() -> void:
	var arg := {"at": "69,64", "region": "forest", "tod": "morning", "rain": "", "long": ""}
	for a in OS.get_cmdline_user_args():
		for k: String in arg:
			if a.begins_with("--%s=" % k):
				arg[k] = a.get_slice("=", 1)
	Game.flags["town"] = true
	Game.raid_region = arg.region
	Game.raid_seed = 1037
	Game.raid_tod = arg.tod
	Game.raid_rain = arg.rain != ""
	Game.raid_fog = false
	load("res://scripts/main.gd").next = "raid"
	Game.change_scene("res://scenes/main.tscn")
	await AutoTest.seconds(0.6)
	for c in get_tree().current_scene.get_children():
		if c is Raid:
			r = c
	r.events.set_process(false)
	r.ui_layer.visible = false
	r.fog_enabled = false
	for e in r.enemies:
		e.set_physics_process(false)
		e.velocity = Vector2.ZERO
	var p := r.player
	var at := Vector2(float(arg.at.get_slice(",", 0)), float(arg.at.get_slice(",", 1))) * 16.0
	p.global_position = at
	p.test_aim = at + Vector2(300, -100)
	await AutoTest.frames(40)
	if arg.long != "":
		for i in 14:
			await AutoTest.shot("gust_%02d" % i)
			await AutoTest.seconds(0.5)
		AutoTest.finish(0)
		return
	AutoTest.log_msg("part still from frame %d" % Engine.get_process_frames())
	await AutoTest.frames(PART)
	p.test_move = Vector2(1, -1).normalized()
	p.test_aim = at + Vector2(3000, -3000)
	AutoTest.log_msg("part walk from frame %d" % Engine.get_process_frames())
	await AutoTest.frames(PART)
	p.test_move = Vector2.ZERO
	p.global_position = at
	var l: Array = []
	for i in 18:
		var a := r.spawn_ai("raider_a", at + Vector2.from_angle(i * 2.4) * (30.0 + i * 8.0), 0.0, "kr7")
		a.set_physics_process(false)
		a.velocity = Vector2.from_angle(i * 1.7) * 62.0
		l.append(a)
	await AutoTest.frames(30)
	AutoTest.log_msg("part crowd from frame %d" % Engine.get_process_frames())
	for k in PART:
		for a: Actor in l:
			a.hp = 100.0
			a.aim_dir = a.velocity.normalized()
			a.global_position += a.velocity / 60.0
			if a.global_position.distance_to(at) > 170.0:
				a.velocity = (at - a.global_position).normalized().rotated(randf_range(-0.6, 0.6)) * 62.0
		p.hp = 100.0
		await get_tree().process_frame
	AutoTest.finish(0)
