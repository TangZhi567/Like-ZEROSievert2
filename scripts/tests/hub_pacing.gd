extends Node
## --autotest=hub_pacing --caps=0,120,100,90 --start=hub|raid|outskirts


func run() -> void:
	var caps := "default"
	var sec := 8.0
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--caps="):
			caps = a.get_slice("=", 1)
		elif a.begins_with("--duration="):
			sec = float(a.get_slice("=", 1))
	await AutoTest.seconds(1.5)
	var r: Raid
	for child in get_tree().current_scene.get_children():
		if child is Raid:
			r = child
	var p := r.player
	var start := Engine.get_physics_frames()
	var route := [Vector2.RIGHT, Vector2.DOWN, Vector2.LEFT, Vector2.UP]
	var walk := func():
		var tick := Engine.get_physics_frames() - start
		p.test_move = route[(tick / 60) % route.size()]
		p.test_aim = p.global_position + Vector2(120, -30)
	get_tree().physics_frame.connect(walk)
	await preload("res://scripts/tests/frame_window.gd").compare(r.mode, caps, sec)
	get_tree().physics_frame.disconnect(walk)
	p.test_move = Vector2.ZERO
	AutoTest.log_msg("dead=%s" % p.dead)
	AutoTest.finish(1 if p.dead else 0)
