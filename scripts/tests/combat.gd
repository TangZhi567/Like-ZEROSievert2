extends Node
## Put the player near a raider group; auto-aim & fire at nearest visible enemy; observe AI.


func _scene_raid() -> Raid:
	for c in get_tree().current_scene.get_children():
		if c is Raid:
			return c
	return null


func run() -> void:
	await AutoTest.frames(5)
	var r := _scene_raid()
	var target: Node2D = null
	for e in r.enemies:
		if e is Raider:
			target = e
			break
	AutoTest.log_msg("target=%s" % str(target))
	# find open spot ~170px away with line of sight
	var spot := target.global_position
	for i in 48:
		var a := TAU * i / 48.0
		var p := target.global_position + Vector2(cos(a), sin(a)) * 170.0
		if not r.map.is_solid(r.map.cell_of(p)) and r.line_of_sight(p + Vector2(0, -8), target.global_position + Vector2(0, -8)):
			spot = p
			break
	AutoTest.log_msg("spot=%s" % str(spot))
	r.player.global_position = spot
	r.player.hp = 400.0
	r.player.max_hp = 400.0
	await AutoTest.seconds(0.2)
	await AutoTest.shot("start")
	var t := 0.0
	var shots := 0
	while t < 14.0:
		var best: Node2D = null
		var bd := 300.0
		for e in r.enemies:
			if is_instance_valid(e) and not e.dead and r.visibility_at(e.global_position) > 0.5:
				var d: float = e.global_position.distance_to(r.player.global_position)
				if d < bd:
					bd = d
					best = e
		if best:
			r.player.test_aim = best.global_position + Vector2(0, -10)
			r.player.test_fire = true
		else:
			r.player.test_fire = false
		if r.player.weapon and r.player.weapon.ammo == 0 and not r.player.weapon.is_reloading():
			r.player.request_reload()
		await AutoTest.seconds(0.1)
		t += 0.1
		if int(t * 10) % 25 == 0:
			shots += 1
			AutoTest.log_msg("fps=%d fx=%d dc=%d proc=%.2fms prims=%d" % [Engine.get_frames_per_second(), r.fx.p_pos.size(), Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0, Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)])
			await AutoTest.shot("t%d" % int(t))
	var hist := {}
	for i in r.fx.p_pos.size():
		var k := "%d_%.1f_z%.0f" % [r.fx.p_flags[i], r.fx.p_max[i], r.fx.p_z[i]]
		hist[k] = hist.get(k, 0) + 1
	var keys := hist.keys()
	keys.sort_custom(func(a, b): return hist[a] > hist[b])
	for k in keys.slice(0, 6):
		AutoTest.log_msg("fx %s x%d" % [k, hist[k]])
	var dead := 0
	var states := []
	for e in r.enemies:
		if e.dead:
			dead += 1
		elif e is Raider:
			states.append(e.state)
	AutoTest.log_msg("player hp=%.0f kills=%d alive_states=%s fps=%d" % [r.player.hp, dead, str(states.slice(0, 8)), Engine.get_frames_per_second()])
	AutoTest.finish(0)
