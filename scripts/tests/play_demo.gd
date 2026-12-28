extends "res://scripts/tests/hub_demo.gd"
## A five minute play video (tools/record_demo.py --long), not a regression test. The parts of hub_demo, each with
## free play around it: the player walks from place to place of the map and shoots whoever hostile comes into sight.
## Recorded in parts (--part=camp|morning|dusk|town|night): Movie Maker's AVI ends at 4 GB, about 80 s.
## The hero has endless ammunition and does not bleed (a video, not a fight).
## title -> camp -> forest morning -> forest dusk (a raider group) -> town in the snow (mutants) -> rainy night.


## Free play for max_t seconds: to the places of the map one after the other, fighting what turns up.
func _play(max_t: float, look_far := 140.0) -> void:
	var p := r.player
	var goals: Array = []
	for poi in r.map.pois:
		goals.append(r.map.cell_center((poi.rect as Rect2i).get_center()))
	goals.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.distance_to(p.global_position) < b.distance_to(p.global_position))
	var t := 0.0
	var gi := 0
	var path: Array = []
	var still := 0.0
	var last := p.global_position
	while t < max_t:
		var tg := _hostile(300.0)
		if tg:
			var to_e: Vector2 = tg.global_position - p.global_position
			p.test_aim = tg.global_position + Vector2(0, -10)
			aim_dir = to_e.normalized()
			p.test_fire = fmod(t, 0.6) < 0.4
			p.test_move = -to_e.normalized().rotated(0.6) if to_e.length() < 90.0 else Vector2.ZERO
			if p.weapon and p.weapon.ammo == 0 and not p.weapon.is_reloading():
				p.request_reload()
			path.clear()
		else:
			p.test_fire = false
			while path.is_empty() and gi < goals.size():
				if (goals[gi] as Vector2).distance_to(p.global_position) > look_far:
					path = _path(p.global_position, r.free_pos_near(goals[gi]))
				gi += 1
			if path.is_empty():
				path = _path(p.global_position, r.free_pos_near(p.global_position + Vector2.from_angle(randf() * TAU) * 260.0))
			while not path.is_empty() and (path[0] as Vector2).distance_to(p.global_position) < 6.0:
				path.pop_front()
			if not path.is_empty():
				var d: Vector2 = (path[0] as Vector2) - p.global_position
				p.test_move = d.normalized()
				_face(d)
				p.test_aim = p.global_position + aim_dir * 70.0
		# stuck on something: another way
		still = still + 1.0 / 60.0 if p.global_position.distance_to(last) < 0.3 and tg == null else 0.0
		last = p.global_position
		if still > 1.2:
			path.clear()
			still = 0.0
		p.hp = maxf(p.hp, HP_FLOOR)
		t += await _dt()
	p.test_fire = false
	p.test_move = Vector2.ZERO


var part: String = (func() -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--part="):
			return a.get_slice("=", 1)
	return "").call()


func _dt() -> float:
	var d := await super._dt()
	if r and r.player and not r.player.dead:
		var p := r.player
		p.hp = maxf(p.hp, 80.0)
		p.bleed = 0.0
		p.fracture = false
		if p.weapon and p.weapon.ammo <= 2 and not p.weapon.is_reloading():
			p.weapon.ammo = p.weapon.def.get("mag", 30)
	return d


func _hostile(max_d: float) -> Node2D:
	var mem: Array = []
	for e in r.enemies:
		if is_instance_valid(e) and e is Actor and r.player.hostile_to(e):
			mem.append(e)
	return _target(mem, max_d)


func _calm() -> void:
	for e in r.enemies:
		if is_instance_valid(e) and e.global_position.distance_to(r.player.global_position) < 500.0:
			e.global_position += Vector2(4000, 0)
			e.process_mode = Node.PROCESS_MODE_DISABLED


func run() -> void:
	await AutoTest.frames(5)
	r = _raid()
	match part:
		"camp":
			if r.title_mode:
				_mark("title_start")
				await AutoTest.seconds(4.5)
				_mark("title_end")
				await _goto("hub")
			await _camp()
			await _play(30.0, 60.0)
			_mark("camp2_end")
		"morning":
			await _morning()
		"dusk":
			await _raid_part()
			await _play(45.0)
			_mark("raid2_end")
		"town":
			await _town_part()
			await _play(55.0)
			_mark("town2_end")
		"night":
			await _night_part()
			await _play(36.0)
			await _idle(1.0)
			_mark("night2_end")
	AutoTest.finish(0)


func _morning() -> void:
	Game.raid_region = "forest"
	Game.raid_tod = "morning"
	Game.raid_rain = false
	Game.raid_fog = false
	Game.raid_seed = 562
	Game.world = {"threat": 1, "events": [], "day": Game.day}
	await _goto("raid")
	_calm()
	r.player.max_hp = 100.0
	r.player.hp = 100.0
	await AutoTest.seconds(1.2)
	_mark("morning_start")
	await _play(88.0)
	_mark("morning_end")
