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
		if e is Hound:
			target = e
			break
	AutoTest.log_msg("target=%s" % str(target))
	# find open spot ~170px away with line of sight
	var spot := target.global_position
	for i in 48:
		var a := TAU * i / 48.0
		var p := target.global_position + Vector2(cos(a), sin(a)) * 200.0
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
			AutoTest.log_msg("t=%.1f hp=%.0f bleed=%.1f" % [t, r.player.hp, r.player.bleed])
			await AutoTest.shot("t%d" % int(t))
	var dead := 0
	var states := []
	for e in r.enemies:
		if e.dead:
			dead += 1
		elif e is Hound:
			states.append(e.state)
	AutoTest.log_msg("player hp=%.0f kills=%d alive_states=%s fps=%d" % [r.player.hp, dead, str(states.slice(0, 8)), Engine.get_frames_per_second()])
	AutoTest.finish(0)
