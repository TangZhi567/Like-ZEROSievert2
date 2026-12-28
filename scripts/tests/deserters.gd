extends Node
## Institute deserters: spawn around radiation zones, own faction (fight raiders too), loot table, XP.


func _scene_raid() -> Raid:
	for c in get_tree().current_scene.get_children():
		if c is Raid:
			return c
	return null


func run() -> void:
	Game.raid_tod = "morning"
	Game.raid_rain = false
	Game.raid_seed = 562
	Game.world = {"threat": 3, "events": [], "day": Game.day}
	Main.next = "raid"
	Game.change_scene("res://scenes/main.tscn")
	await AutoTest.seconds(0.6)
	var r := _scene_raid()
	r.player.hp = 99999.0
	var ds: Array = r.enemies.filter(func(e): return e.kind == "deserter")
	AutoTest.log_msg("deserters=%d teams=%s weapons=%s" % [ds.size(), str(ds.map(func(e): return e.team)), str(ds.map(func(e): return [e.weapon.id, e.weapon.def.get("mods", {}).size()]))])
	AutoTest.log_msg("events: %s" % str(r.events.log_lines))
	if ds.is_empty():
		AutoTest.finish(1)
		return
	var d0: Actor = ds[0]
	# look at them from a distance (no shooting: freeze the deserters for the shot)
	for e in ds:
		e.process_mode = Node.PROCESS_MODE_DISABLED
	r.player.global_position = r.free_pos_near(d0.global_position + Vector2(-60, 50))
	r.player.test_aim = d0.global_position
	await AutoTest.seconds(0.8)
	await AutoTest.shot("near")
	for e in ds:
		e.process_mode = Node.PROCESS_MODE_INHERIT
	# skirmish: two raiders walk into them
	r.player.global_position = r.free_pos_near(d0.global_position + Vector2(-420, 0))
	var raiders: Array = r.enemies.filter(func(e): return e is Raider and e.team == 1 and not e.dead)
	var sent := 0
	for e in raiders.slice(0, 2):
		e.global_position = r.free_pos_near(d0.global_position + Vector2(120 + sent * 20, -40))
		e.process_mode = Node.PROCESS_MODE_INHERIT
		sent += 1
	var dead_before := r.enemies.filter(func(e): return e.dead).size()
	await AutoTest.seconds(8.0)
	var dead_after: Array = r.enemies.filter(func(e): return e.dead)
	AutoTest.log_msg("skirmish: deaths=%d kinds=%s" % [dead_after.size() - dead_before, str(dead_after.map(func(e): return e.kind))])
	# player kills one deserter and checks the corpse
	var alive: Array = ds.filter(func(e): return not e.dead)
	if not alive.is_empty():
		var tgt: Actor = alive[0]
		for e in r.enemies:
			if e != tgt:
				e.process_mode = Node.PROCESS_MODE_DISABLED
		tgt.hp = 1.0
		tgt.armor = {}
		var xp0 := Game.xp
		var k0: int = r.kills
		var best := r.free_pos_near(tgt.global_position + Vector2(-70, 0))
		for k in 16:
			var q := r.free_pos_near(tgt.global_position + Vector2.from_angle(k * TAU / 16.0) * (60.0 + (k % 2) * 30.0))
			if r.line_of_fire(q + Vector2(0, -8), tgt.global_position + Vector2(0, -6)):
				best = q
				break
		r.player.global_position = best
		for k in 30:
			if tgt.dead:
				break
			r.player.test_aim = tgt.global_position + Vector2(0, -6)
			r.player.test_fire = true
			await AutoTest.seconds(0.1)
		r.player.test_fire = false
		await AutoTest.seconds(0.3)
		var corpse: Array = r.boxes.filter(func(b): return b.actor == tgt)
		AutoTest.log_msg("player kill: dead=%s kills+%d xp+%d corpse=%s" % [str(tgt.dead), r.kills - k0, Game.xp - xp0,
			str(corpse[0].inv.items.map(func(it): return it.id)) if not corpse.is_empty() else "none"])
	AutoTest.finish(0)
