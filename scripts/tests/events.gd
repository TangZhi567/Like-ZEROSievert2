extends Node
## World events: forces every event on one raid, fast-forwards their timers and checks they play out.


func _scene_raid() -> Raid:
	for c in get_tree().current_scene.get_children():
		if c is Raid:
			return c
	return null


func _count(r: Raid) -> Dictionary:
	var out := {}
	for e in r.enemies:
		if is_instance_valid(e) and not e.dead:
			out[e.kind] = out.get(e.kind, 0) + 1
	return out


func run() -> void:
	await AutoTest.frames(3)
	Game.world = {"threat": 2, "day": Game.day, "events": [{"kind": "airdrop"}, {"kind": "reinforce"}, {"kind": "hounds"},
		{"kind": "wardens"}, {"kind": "patrol"}, {"kind": "storm"}]}
	Game.base["radio"] = 2
	Game.raid_rain = false
	Game.raid_tod = "morning"
	Game.raid_seed = 562
	Main.next = "raid"
	Game.change_scene("res://scenes/main.tscn")
	await AutoTest.seconds(0.6)
	var r := _scene_raid()
	r.player.max_hp = 99999.0
	r.player.hp = 99999.0
	var kills := {}
	for e in r.enemies:
		e.died.connect(func(a, killer):
			var k: String = (killer.kind if killer is Actor else "?") + ">" + a.kind
			kills[k] = kills.get(k, 0) + 1)
	AutoTest.log_msg("map %dx%d pois=%d extracts=%d roads=%d" % [r.map.cw, r.map.ch, r.map.pois.size(), r.extracts.size(), r.map.roads.size()])
	AutoTest.log_msg("actors at start: %s markers=%d" % [str(_count(r)), r.markers.size()])
	var leaders := 0
	var followers := 0
	var wardens: Array = []
	for e in r.enemies:
		if e is Raider:
			if not e.route.is_empty() and e.leader == null:
				leaders += 1
			if e.leader != null:
				followers += 1
			if e.kind == "warden":
				wardens.append(e)
	AutoTest.log_msg("squad leaders=%d followers=%d wardens=%d" % [leaders, followers, wardens.size()])
	r.events.drop.at = 3.0
	r.events.storm_at = 9.0
	r.events.reinf.at = 12.0
	# watch the warden squad move
	var w0: Vector2 = wardens[0].global_position if not wardens.is_empty() else Vector2.ZERO
	r.player.global_position = r.free_pos_near(w0 + Vector2(-60, 40))
	await AutoTest.seconds(2.5)
	var pp := r.player.global_position
	r.view3d.plane_shadow(pp + Vector2(-500, -260), pp + Vector2(700, 380), 2.4)
	await AutoTest.seconds(0.95)
	await AutoTest.shot("wardens")
	var near := 0
	for w in wardens:
		if is_instance_valid(w) and w.global_position.distance_to(r.player.global_position) < 320.0:
			near += 1
	AutoTest.log_msg("wardens near=%d alpha=%s" % [near, str(wardens.map(func(w): return snappedf(w.modulate.a, 0.1)))])
	await AutoTest.seconds(1.0)
	# supply drop falling
	var tries := 0
	while r.events.drop.state == "wait" and tries < 100:
		await AutoTest.seconds(0.1)
		tries += 1
	var dp: Vector2 = r.events.drop.pos
	await AutoTest.seconds(1.1)
	await AutoTest.shot("plane_shadow")
	r.player.global_position = r.free_pos_near(dp + Vector2(-90, 60))
	await AutoTest.seconds(3.0)
	await AutoTest.shot("drop_falling")
	tries = 0
	while r.events.drop.state != "landed" and tries < 200:
		await AutoTest.seconds(0.1)
		tries += 1
	await AutoTest.seconds(2.0)
	await AutoTest.shot("drop_landed")
	AutoTest.log_msg("drop at %s state=%s boxes=%d" % [str(dp), r.events.drop.state, r.boxes.size()])
	r.hud.big_map = true
	await AutoTest.seconds(0.2)
	await AutoTest.shot("bigmap")
	r.hud.big_map = false
	await AutoTest.seconds(4.0)
	AutoTest.log_msg("rain=%s (storm turned it on)" % Game.raid_rain)
	await AutoTest.shot("storm")
	# let the world run: wardens vs raiders vs hounds
	var w_alive := 0
	for i in 3:
		await AutoTest.seconds(6.0)
		w_alive = 0
		for w in wardens:
			if is_instance_valid(w) and not w.dead:
				w_alive += 1
		AutoTest.log_msg("t=%.0f fps=%d actors=%s kills=%s wardens_alive=%d" % [r.events.t, Engine.get_frames_per_second(), str(_count(r)), str(kills), w_alive])
	# put the warden squad next to a raider camp to force a fight
	var target_poi: Dictionary = {}
	for e in r.enemies:
		if e is Raider and e.team == 1 and not e.dead and e.route.is_empty():
			target_poi = {"pos": e.global_position}
			break
	if not target_poi.is_empty():
		for w in wardens:
			if is_instance_valid(w) and not w.dead:
				w.global_position = r.free_pos_near(target_poi.pos + Vector2(randf_range(-80, -40), randf_range(-30, 30)))
				w.leader = null
				w.route = [target_poi.pos]
		r.player.global_position = r.free_pos_near(target_poi.pos + Vector2(-130, 70))
		await AutoTest.seconds(4.0)
		await AutoTest.shot("skirmish")
		await AutoTest.seconds(8.0)
		AutoTest.log_msg("after skirmish kills=%s" % str(kills))
	# radio calls as the clock runs out
	if r.state == "play":
		r.player.hp = 99999.0
		r.raid_time = r.time_limit - 299.0
		await AutoTest.seconds(0.2)
		r.raid_time = r.time_limit - 59.0
		await AutoTest.seconds(0.6)
		await AutoTest.shot("last_minute")
		var calls: Array = r.events.log_lines.filter(func(l): return "分钟" in str(l))
		AutoTest.log_msg("clock calls: %s" % str(calls))
		r.raid_time = 0.0
	# special extract: the tunnel will not let you out without its key; with it, the key stays in the lock
	if r.state == "play":
		var sx: Dictionary = {}
		for e in r.extracts:
			if e.has("need"):
				sx = e
		AutoTest.log_msg("special extract: %s" % ((str(sx.name) + " " + r.extract_tag(sx, true)) if not sx.is_empty() else "none"))
		if sx.is_empty():
			sx = {"pos": r.free_pos_near(r.player.global_position + Vector2(200, 0)), "name": "铁路隧道", "r": 44.0}
			r.extracts.append(sx)
		sx["need"] = "key"
		sx["key"] = "key_tunnel"
		for inv in Game.carried_invs():
			inv.take("key_tunnel", 99)
		r.player.global_position = sx.pos
		await AutoTest.seconds(2.0)
		AutoTest.log_msg("tunnel without key: progress=%.2f warned=%s" % [r.extract_progress, str(r.extract_warned)])
		await AutoTest.shot("extract_locked")
		Game.pockets.add("key_tunnel", 1)
		await AutoTest.seconds(r.extract_need + 0.8)
		AutoTest.log_msg("tunnel with key: state=%s keys left=%d" % [r.state, Game.pockets.count("key_tunnel")])
	AutoTest.log_msg("events log: %s" % str(r.events.log_lines))
	AutoTest.finish(0)
