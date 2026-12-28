extends Node
## Knife: silent takedown of an unaware raider from behind; a cut + shove on an alert one.


func _scene_raid() -> Raid:
	for c in get_tree().current_scene.get_children():
		if c is Raid:
			return c
	return null


func run() -> void:
	Game.raid_tod = "morning"
	Game.raid_rain = false
	Game.raid_seed = 4242
	Game.world = {"threat": 2, "events": [], "day": Game.day}
	Main.next = "raid"
	Game.change_scene("res://scenes/main.tscn")
	await AutoTest.seconds(0.6)
	var r := _scene_raid()
	for e in r.enemies:
		e.process_mode = Node.PROCESS_MODE_DISABLED
	r.player.hp = 99999.0
	var raiders: Array = r.enemies.filter(func(e): return e is Raider and e.team == 1)
	var pp := r.player.global_position
	# unaware raider, back turned
	var a: Raider = raiders[0]
	a.global_position = pp + Vector2(18, 0)
	a.state = Raider.S.IDLE
	a.target = null
	a.aim_dir = Vector2.RIGHT
	a.look_angle = 0.0
	r.player.test_aim = a.global_position + Vector2(0, -8)
	await AutoTest.seconds(0.2)
	a.aim_dir = Vector2.RIGHT
	var xp0 := Game.xp
	var hit := r.player.melee()
	await AutoTest.seconds(0.1)
	AutoTest.log_msg("takedown: hit=%s dead=%s xp+%d" % [str(hit == a), str(a.dead), Game.xp - xp0])
	await AutoTest.shot("takedown")
	# alert raider facing the player
	var b: Raider = raiders[1]
	b.global_position = pp + Vector2(-18, 4)
	b.target = r.player
	b.state = Raider.S.COMBAT
	b.aim_dir = Vector2.RIGHT
	r.player.test_aim = b.global_position + Vector2(0, -8)
	await AutoTest.seconds(1.0)
	var hp0: float = b.hp
	var hit2 := r.player.melee()
	await AutoTest.seconds(0.05)
	AutoTest.log_msg("cut: hit=%s dead=%s hp %.0f->%.0f" % [str(hit2 == b), str(b.dead), hp0, b.hp])
	# a hound leaping at us: V counters it with the knife
	var hounds: Array = r.enemies.filter(func(e): return e is Hound)
	var countered := true
	if not hounds.is_empty():
		var h: Hound = hounds[0]
		for other in hounds:
			if other != h:
				other.global_position = pp + Vector2(400, 400)
		h.global_position = pp + Vector2(0, -20)
		r.player.global_position = pp
		r.player.test_aim = h.global_position + Vector2(0, -6)
		r._sorted_f = -100
		await AutoTest.seconds(0.6)   # melee cooldown
		h.lunge_dir = Vector2.DOWN
		h._set_state(Hound.S.WINDUP)
		var php: float = r.player.hp
		AutoTest.log_msg("counter: prompt=%s" % str(r.player.melee_target() == h and r.player.can_counter(h)))
		r.player.melee_cd = 0.0
		var hit3 := r.player.melee()
		await AutoTest.seconds(0.05)
		countered = hit3 == h and h.dead
		AutoTest.log_msg("counter: hit=%s dead=%s player hp lost=%.0f" % [str(hit3 == h), str(h.dead), php - r.player.hp])
	else:
		AutoTest.log_msg("counter: no hound on this map")
	AutoTest.finish(0 if a.dead and not b.dead and b.hp < hp0 and countered else 1)
