extends Node
## Crow flocks: peck on the ground, take off when the player walks up (alerting a nearby raider),
## and take off at gunfire further away.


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
	r.player.hp = 99999.0
	for e in r.enemies:
		e.process_mode = Node.PROCESS_MODE_DISABLED
	AutoTest.log_msg("flocks=%d birds=%d spots=%d" % [r.crows.flocks.size(), r.crows.birds.size(), r.crows.spots.size()])
	var f: Dictionary = r.crows.flocks[0]
	var fp: Vector2 = f.pos
	# park every enemy far away except one raider next to the flock
	var rd: Raider = null
	for e in r.enemies:
		if rd == null and e is Raider and e.team == 1:
			rd = e
			rd.global_position = r.free_pos_near(fp + Vector2(130, -50))
			rd.state = Raider.S.IDLE
		elif (e.global_position as Vector2).distance_to(fp) < 400.0:
			e.global_position += Vector2(2000, 0)
	r.player.global_position = r.free_pos_near(fp + Vector2(-150, 40))
	r.player.test_aim = fp
	await AutoTest.seconds(0.6)
	AutoTest.log_msg("flock0 state=%s (player %.0f px away)" % [f.state, r.player.global_position.distance_to(fp)])
	await AutoTest.shot("ground")
	# walk up to them
	r.player.global_position = r.free_pos_near(fp + Vector2(-50, 10))
	await AutoTest.seconds(0.35)
	var flying := r.crows.birds.filter(func(b): return b.fly).size()
	AutoTest.log_msg("after approach: state=%s flying=%d raider state=%d last_known=%s" % [f.state, flying, rd.state, str(rd.last_known.round())])
	await AutoTest.shot("takeoff")
	await AutoTest.seconds(1.0)
	await AutoTest.shot("flying")
	var ok: bool = f.state == "gone" and flying > 0 and rd.state == Raider.S.INVESTIGATE
	# a gunshot 300 px from another flock scares it too
	var f2: Dictionary = {}
	for g in r.crows.flocks:
		if g.state == "ground":
			f2 = g
			break
	if not f2.is_empty():
		r.player.global_position = r.free_pos_near((f2.pos as Vector2) + Vector2(-300, 0))
		r.player.test_aim = f2.pos
		r.player.test_fire = true
		await AutoTest.seconds(0.3)
		r.player.test_fire = false
		await AutoTest.seconds(0.2)
		AutoTest.log_msg("gunshot: flock2 state=%s" % f2.state)
		ok = ok and f2.state == "gone"
	AutoTest.finish(0 if ok else 1)
