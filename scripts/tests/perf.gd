extends Node
## Measures frame rate in a raid without screenshots, under different conditions.


func _measure(n: int) -> String:
	var t0 := Time.get_ticks_usec()
	var worst := 0.0
	var last := t0
	for i in n:
		await get_tree().process_frame
		var now := Time.get_ticks_usec()
		worst = max(worst, (now - last) / 1000.0)
		last = now
	var dt := (Time.get_ticks_usec() - t0) / 1e6
	return "fps=%.1f worst=%.1fms proc=%.2fms phys=%.2fms" % [n / dt, worst,
		Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0, Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0]


func run() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--region="):
			Game.raid_region = a.get_slice("=", 1)
			Game.raid_seed = 1037
			Main.next = "raid"
			Game.change_scene("res://scenes/main.tscn")
	await AutoTest.seconds(1.5)
	var r: Raid = null
	for c in get_tree().current_scene.get_children():
		if c is Raid:
			r = c
	if r.map.places.has("square"):
		r.player.max_hp = 1e6
		r.player.hp = 1e6
		r.player.global_position = r.free_pos_near(r.map.places["square"])
		await AutoTest.seconds(1.0)
	AutoTest.log_msg("%s: %d actors" % [r.map.region, r.enemies.size()])
	AutoTest.log_msg("idle: " + await _measure(30))
	r.player.test_move = Vector2(1, 0.3)
	AutoTest.log_msg("move: " + await _measure(30))
	r.player.test_move = Vector2.ZERO
	r.player.test_fire = true
	AutoTest.log_msg("fire: " + await _measure(30))
	r.player.test_fire = false
	AutoTest.log_msg("after: " + await _measure(30))
	if r.map.region == "town":
		r.make_noise(r.player.global_position, 1400.0, r.player)
		AutoTest.log_msg("noise: " + await _measure(120))
		for e in r.enemies:
			if e is Mutant:
				e._aggro(r.player)
		AutoTest.log_msg("hunted: " + await _measure(120))
		var st := {}
		for e in r.enemies:
			st[e.state] = int(st.get(e.state, 0)) + 1
		AutoTest.log_msg("states %s" % [st])
	for e in r.enemies:
		e.queue_free()
	r.enemies.clear()
	AutoTest.log_msg("noenemies: " + await _measure(30))
	AutoTest.log_msg("raid prof(us): " + str(r.prof))
	AutoTest.finish(0)
