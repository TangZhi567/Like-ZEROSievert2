extends Node
## Sniper at the relay / checkpoint: spots the player at long range, the scope glints while he aims,
## then a heavy single shot; repeats after the bolt cycles.


func _scene_raid() -> Raid:
	for c in get_tree().current_scene.get_children():
		if c is Raid:
			return c
	return null


func _clear_fire(r: Raid, a: Vector2, b: Vector2, sn: Raider) -> bool:
	var q := PhysicsRayQueryParameters2D.create(a, b, Actor.LAYER_BULLET)
	q.exclude = [sn.get_rid(), r.player.get_rid()]
	return r.get_world_2d().direct_space_state.intersect_ray(q).is_empty()


func run() -> void:
	Game.raid_tod = "dusk"
	Game.raid_rain = false
	Game.raid_seed = 4242
	Game.world = {"threat": 2, "events": [], "day": Game.day}
	Main.next = "raid"
	Game.change_scene("res://scenes/main.tscn")
	await AutoTest.seconds(0.6)
	var r := _scene_raid()
	var sn: Raider = null
	for e in r.enemies:
		if e is Raider and e.sniper and sn == null:
			sn = e
		else:
			e.process_mode = Node.PROCESS_MODE_DISABLED
			e.global_position += Vector2(0, 4000)
	AutoTest.log_msg("snipers in map=%d" % r.map.enemies.filter(func(d): return d.kind == "raider_sniper").size())
	if sn == null:
		AutoTest.finish(1)
		return
	# tree trunks block bullets but not sight; clear them so the test does not depend on
	# random prop placement around the sniper's compound.
	for c in r.get_children():
		if c is StaticBody2D and c.collision_layer == (Actor.LAYER_SOLID | Actor.LAYER_BULLET):
			c.collision_layer = Actor.LAYER_SOLID
	# stand in the open, in his line of sight and with no bullet blocker (e.g. tree trunk) between
	var spot := sn.global_position
	for rad in [240.0, 200.0, 160.0, 280.0]:
		for i in 36:
			# prefer standing west of him (he then shows on screen, right of the player)
			var ang := PI + (1.0 if i % 2 == 0 else -1.0) * float(i / 2) * TAU / 36.0
			var p: Vector2 = sn.global_position + Vector2.from_angle(ang) * rad
			if not r.map.is_solid(r.map.cell_of(p)) and r.line_of_sight(p + Vector2(0, -8), sn.global_position + Vector2(0, -8)) and _clear_fire(r, p + Vector2(0, -8), sn.global_position + Vector2(0, -8), sn):
				spot = p
				break
		if spot != sn.global_position:
			break
	r.player.global_position = spot
	r.player.hp = 99999.0
	r.player.test_aim = sn.global_position
	var to := (spot - sn.global_position).normalized()
	sn.aim_dir = to
	sn.look_angle = to.angle()
	var hp0: float = r.player.hp
	var max_g := 0.0
	var shot_taken := false
	var shots := 0
	var t := 0.0
	while t < 9.0:
		await get_tree().process_frame
		t += get_process_delta_time()
		max_g = maxf(max_g, sn.glint)
		if sn.glint > 0.7 and not shot_taken:
			shot_taken = true
			await AutoTest.shot("glint")
		if r.player.hp < hp0 - 1.0:
			if shots == 0:
				await AutoTest.shot("hit")
			shots += 1
			AutoTest.log_msg("hit at t=%.1f: -%.0f hp (state=%d)" % [t, hp0 - r.player.hp, sn.state])
			hp0 = r.player.hp
	AutoTest.log_msg("max glint=%.2f hits=%d dist=%.0f" % [max_g, shots, spot.distance_to(sn.global_position)])
	AutoTest.finish(0 if max_g > 0.9 and shots > 0 else 1)
