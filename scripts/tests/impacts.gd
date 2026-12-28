extends Node
## Bullet impacts by material: a tree (wood chips), a wall (dust / chips by wall material), a car (sparks).

var bad := 0


func _check(ok: bool, what: String) -> void:
	if not ok:
		bad += 1
		AutoTest.log_msg("FAIL " + what)


func _scene_raid() -> Raid:
	for c in get_tree().current_scene.get_children():
		if c is Raid:
			return c
	return null


func _fire_at(r: Raid, target: Vector2, shot_name: String) -> void:
	r.player.global_position = r.free_pos_near(target + Vector2(-20, 70))
	r.player.test_aim = target + Vector2(0, -8)
	await AutoTest.seconds(0.3)
	r.player.test_fire = true
	await AutoTest.seconds(0.22)
	r.player.test_fire = false
	await AutoTest.seconds(0.04)
	await AutoTest.shot(shot_name)


func run() -> void:
	Game.raid_tod = "morning"
	Game.raid_rain = false
	Game.raid_seed = 4242
	Game.world = {"threat": 1, "events": [], "day": Game.day}
	Main.next = "raid"
	Game.change_scene("res://scenes/main.tscn")
	await AutoTest.seconds(0.6)
	var r := _scene_raid()
	r.player.hp = 99999.0
	for e in r.enemies:
		e.process_mode = Node.PROCESS_MODE_DISABLED
		e.global_position += Vector2(0, 5000)
	var pp := r.player.global_position
	var tree := Vector2.INF
	var car := Vector2.INF
	for pr in r.map.props:
		if pr.kind == "tree" and (pr.pos as Vector2).distance_to(pp) < tree.distance_to(pp):
			tree = pr.pos
		var metal: bool = pr.kind in ["barrel", "tractor"] or (pr.kind == "static" and str(pr.sprite) in ["car_wreck", "fuel_pump"])
		if metal and (pr.pos as Vector2).distance_to(pp) < car.distance_to(pp):
			car = pr.pos
	var wall := Vector2.INF
	var pc: Vector2i = r.map.cell_of(pp)
	for rad in range(2, 40):
		for dx in range(-rad, rad + 1):
			for dy in [-rad, rad]:
				var c := pc + Vector2i(dx, dy)
				if wall == Vector2.INF and r.map.wall_at(c) >= 0 and r.map.wall_at(c + Vector2i(0, 1)) < 0:
					wall = r.map.cell_center(c)
		if wall != Vector2.INF:
			break
	AutoTest.log_msg("tree=%s wall=%s (mat %d) car=%s" % [str(tree), str(wall), r.map.wall_at(r.map.cell_of(wall)) if wall != Vector2.INF else -1, str(car)])
	await _fire_at(r, tree, "wood")
	if wall != Vector2.INF:
		await _fire_at(r, wall, "wall")
	if car != Vector2.INF:
		await _fire_at(r, car, "metal")
	# indoor echo: step inside a building, then back out
	var inside := Vector2.INF
	if wall != Vector2.INF:
		var wc: Vector2i = r.map.cell_of(wall)
		for dy in range(-12, 13):
			for dx in range(-12, 13):
				var c := wc + Vector2i(dx, dy)
				if inside == Vector2.INF and not r.map.is_solid(c) and r.is_indoors(r.map.cell_center(c)):
					inside = r.map.cell_center(c)
	if inside != Vector2.INF:
		r.player.global_position = inside
		await AutoTest.seconds(1.4)
		AutoTest.log_msg("indoors: k=%.2f wet=%.2f" % [r.indoor_k, Sfx.world_reverb.wet if Sfx.world_reverb else -1.0])
		r.player.global_position = pp
		await AutoTest.seconds(1.4)
		AutoTest.log_msg("outdoors: k=%.2f wet=%.2f" % [r.indoor_k, Sfx.world_reverb.wet if Sfx.world_reverb else -1.0])
	else:
		AutoTest.log_msg("indoors: no indoor cell found")
	# sound occlusion: a wall between us and a sound muffles it
	if wall != Vector2.INF:
		var wc2: Vector2i = r.map.cell_of(wall)
		r.player.global_position = r.map.cell_center(wc2 + Vector2i(0, 2))
		var behind := r.map.cell_center(wc2 + Vector2i(0, -2))
		var open := r.player.global_position + Vector2(0, 40)
		AutoTest.log_msg("occlusion: behind wall=%s open=%s" % [str(Sfx._occluded(behind)), str(Sfx._occluded(open))])
	# hit marker: wake one raider in front of us and shoot him
	r.player.global_position = pp
	var e: Actor = null
	for x in r.enemies:
		if is_instance_valid(x) and x is Raider:
			e = x
			break
	if e:
		e.global_position = r.free_pos_near(pp + Vector2(10, -80))
		e.process_mode = Node.PROCESS_MODE_INHERIT
		r.player.test_aim = e.global_position + Vector2(0, -8)
		await AutoTest.seconds(0.2)
		var hit_hp0: float = e.hp
		var t0: int = r.player.hitmark_ms
		r.player.test_fire = true
		var waited := 0.0
		while r.player.hitmark_ms == t0 and waited < 2.0:
			await get_tree().process_frame
			waited += get_process_delta_time()
		r.player.test_fire = false
		var hit_dealt: float = hit_hp0 - e.hp
		var hit_hm: Dictionary = r.player.hit_fx.back() if not r.player.hit_fx.is_empty() else {}
		var hit_p3: Vector3 = hit_hm.get("p3", Vector3.INF)
		AutoTest.log_msg("hit marker: landed=%s kill=%s armour=%s | damage popup dmg=%.2f dealt=%.2f at3=%s" % [
			str(r.player.hitmark_ms != t0), str(r.player.hitmark_kill), str(r.player.hitmark_armor),
			float(hit_hm.get("dmg", 0.0)), hit_dealt, str(hit_p3)])
		_check(hit_dealt > 0.0 and absf(float(hit_hm.get("dmg", 0.0)) - hit_dealt) < 0.1 and hit_p3.is_finite(),
			"hit popup carries the damage dealt at the real hit point")
		await AutoTest.shot("hitmark")
		e.take_hit(9999.0, Vector2.UP, r.player, 5, e.global_position)
		await get_tree().process_frame
		AutoTest.log_msg("kill marker: kill=%s dead=%s" % [str(r.player.hitmark_kill), str(e.dead)])
		await AutoTest.shot("killmark")
		# after a while flies gather on the corpse
		e.died_ms -= 30000
		await AutoTest.seconds(0.2)
		AutoTest.log_msg("flies: corpses=%d" % r.view3d.flies_n)
	# bushes rustle and shed leaves when pushed through
	var bush := Vector2.INF
	for pr in r.map.props:
		if pr.kind == "bush" and (pr.pos as Vector2).distance_to(pp) < bush.distance_to(pp):
			bush = pr.pos
	if bush != Vector2.INF:
		r.player.global_position = bush + Vector2(2, 1)
		var n0: int = r.fx.p_pos.size()
		r.player._on_step()
		AutoTest.log_msg("bush: grid=%d near=%s leaves=%d (particles %d)" % [r.bush_grid.size(), str(r.bush_near(bush + Vector2(2, 1)) != Vector2.INF), r.fx.p_pos.size() - n0, n0])
		r.player.global_position = pp
	# suppression: rounds cracking past an unaware raider
	var e2: Actor = null
	for x in r.enemies:
		if is_instance_valid(x) and x is Raider and not x.dead and x != e:
			e2 = x
			break
	if e2:
		r.player.global_position = pp
		e2.global_position = r.free_pos_near(pp + Vector2(120, -60))
		e2.process_mode = Node.PROCESS_MODE_INHERIT
		await AutoTest.seconds(0.1)
		var side: Vector2 = (e2.global_position - pp).orthogonal().normalized() * 22.0
		r.player.test_aim = e2.global_position + Vector2(0, -8) + side
		r.player.test_fire = true
		await AutoTest.seconds(0.5)
		r.player.test_fire = false
		AutoTest.log_msg("suppression: supp=%.2f state=%d hp=%.0f" % [e2.supp, e2.state, e2.hp])
		e2.take_hit(9999.0, Vector2.UP, null, 5, e2.global_position)
	# a long burst: the barrel smokes once the shooting stops
	r.player.heat = 9.0
	r.player.since_shot = 1.0
	await AutoTest.seconds(0.5)
	var wisps := 0
	for i in r.fx.p_pos.size():
		if r.fx.p_flags[i] & Fx.F_RISE and r.fx.p_pos[i].distance_to(r.player.muzzle_world()) < 30.0:
			wisps += 1
	AutoTest.log_msg("barrel smoke: heat=%.1f wisps near muzzle=%d" % [r.player.heat, wisps])
	await AutoTest.shot("barrel")
	# master volume steps (pause menu) - a full cycle comes back to where it started
	var vols := []
	for k in 5:
		vols.append(Sfx.cycle_volume())
	AutoTest.log_msg("volume cycle: %s now %s db=%.1f" % [str(vols), Sfx.volume_name(), AudioServer.get_bus_volume_db(0)])
	# picture quality: three steps and back to where it was
	var qs: Array = []
	for k in 3:
		Game.cycle_quality()
		await AutoTest.frames(3)
		var vp := get_tree().root
		qs.append("%s %.2f msaa %d lamps %d" % [Game.quality_name(), vp.scaling_3d_scale, vp.msaa_3d,
			r.view3d.find_children("*", "Light3D", true, false).filter(func(l): return l.shadow_enabled).size()])
	AutoTest.log_msg("quality cycle: %s" % str(qs))
	if Game.quality != 2 or get_tree().root.scaling_3d_scale != 1.0:
		AutoTest.log_msg("FAIL the picture quality did not come back")
	r.hud._pause_menu()
	await AutoTest.seconds(0.3)
	await AutoTest.shot("pause")
	for dn in get_tree().root.find_children("*", "", true, false):
		if dn is Dialog:
			dn.close()
	get_tree().paused = false
	await AutoTest.seconds(0.1)
	# a gust of wind blows needles across the view
	r.player.global_position = pp
	r.view3d.gust()
	await AutoTest.seconds(1.8)
	AutoTest.log_msg("gust: blown=%d" % r.view3d.blown.size())
	await AutoTest.shot("gust")
	# low health: heartbeat + red edges
	r.player.hp = 12.0
	await AutoTest.seconds(1.6)
	AutoTest.log_msg("low hp: hurt_k=%.2f" % r.view3d.hurt_k)
	await AutoTest.shot("lowhp")
	r.player.hp = 99999.0
	# stealth readout: a raider making the player out shows "?" with a ring, then "!" when spotted
	var wt: Raider = null
	for x in r.enemies:
		if is_instance_valid(x) and x is Raider and not x.dead and x.team == 1:
			wt = x
			break
	if wt and not r.player.dead:
		wt.process_mode = Node.PROCESS_MODE_INHERIT
		wt.state = Raider.S.IDLE
		wt.target = null
		wt.spot = 0.0
		wt.global_position = r.free_pos_near(r.player.global_position + Vector2(90, 0))
		wt.aim_dir = (r.player.global_position - wt.global_position).normalized()
		r.player.test_aim = wt.global_position + Vector2(0, -8)
		var t0 := Time.get_ticks_msec()
		while wt.spot < 0.45 and Time.get_ticks_msec() - t0 < 3000:
			await AutoTest.seconds(0.05)
		AutoTest.log_msg("detect: noticing spot=%.2f state=%d" % [wt.spot, wt.state])
		await AutoTest.shot("detect_noticing")
		t0 = Time.get_ticks_msec()
		while wt.state != Raider.S.COMBAT and Time.get_ticks_msec() - t0 < 4000:
			await AutoTest.seconds(0.05)
		await AutoTest.seconds(0.15)
		AutoTest.log_msg("detect: spotted state=%d fresh=%s stinger=%s" % [wt.state, str(Time.get_ticks_msec() - wt.alert_ms < 1100), str(r.stinger_ms > 0)])
		await AutoTest.shot("detect_spotted")
	AutoTest.finish(bad)
