extends Node
## The institute's garrison and the two captains: they see, shoot, call for help below 2/3 and 1/3 of their health and
## drop what the story needs; mutants and guards fight each other.

var raid: Raid
var bad := 0


func _check(ok: bool, what: String) -> void:
	AutoTest.log_msg(("ok   " if ok else "FAIL ") + what)
	if not ok:
		bad += 1


func _open_spot(r: int) -> Vector2:
	var m: MapData = raid.map
	var rc := m.cell_of(m.places.get("square", m.places.get("yard")))
	for rad in 24:
		for dy in range(-rad, rad + 1):
			for dx in range(-rad, rad + 1):
				if maxi(absi(dx), absi(dy)) != rad:
					continue
				var ok := true
				for y in range(-3, 4):
					for x in range(-r, r + 1):
						if m.is_solid(rc + Vector2i(dx + x, dy + y)):
							ok = false
				if ok:
					return m.cell_center(rc + Vector2i(dx, dy))
	return m.places.get("square", m.places.get("yard"))


func _clear() -> void:
	for e in raid.enemies:
		if is_instance_valid(e):
			e.queue_free()
	raid.enemies.clear()
	raid.player.knock = Vector2.ZERO
	raid.player.velocity = Vector2.ZERO
	raid.player.hp = raid.player.max_hp
	raid.player.bleed = 0.0
	raid.player.fracture = false


func _has(inv: Inventory, id: String) -> bool:
	return inv.count(id) > 0


func run() -> void:
	Game.flags["town"] = true
	Game.flags["institute"] = true
	Game.raid_region = "institute"
	Game.raid_seed = 1037
	Game.raid_tod = "morning"
	Game.raid_rain = false
	Game.raid_fog = false
	Main.next = "raid"
	Game.change_scene("res://scenes/main.tscn")
	await AutoTest.seconds(1.0)
	for c in get_tree().current_scene.get_children():
		if c is Raid:
			raid = c
	raid.events.set_process(false)
	var p: Player = raid.player
	var m: MapData = raid.map
	# --- the garrison stands where it should
	var n := {}
	for e in raid.enemies:
		n[e.kind] = int(n.get(e.kind, 0)) + 1
	AutoTest.log_msg("enemies %s" % [n])
	_check(int(n.get("tower_guard", 0)) >= 8 and int(n.get("tower_officer", 0)) >= 1 and int(n.get("tower_sniper", 0)) >= 1, "guards, officer, sniper are there")
	var card := 0
	for e in raid.enemies:
		for d in e.get_meta("drops", []):
			if d[0] == "lab_card":
				card += 1
	_check(card >= 1, "someone carries the access card")
	# --- line-up for a look
	_clear()
	var open := _open_spot(6)
	p.global_position = open + Vector2(0, 34)
	p.set_physics_process(false)
	var i := 0
	for k in ["tower_guard", "tower_officer", "tower_sniper", "boss_badger", "boss_crow", "deserter"]:
		# a row across the screen (the camera looks along the diagonal)
		var a := raid.spawn_ai(k, open + Vector2(-60 + i * 24, 60 - i * 24) * 0.8 + Vector2(-12, -12), 60 + i, {"tower_officer": "vk9", "tower_sniper": "mr3", "boss_badger": "rl75", "boss_crow": "vk9"}.get(k, "kr5"))
		a.set_physics_process(false)
		a.aim_dir = Vector2(0.6, 0.8)
		i += 1
	await AutoTest.seconds(0.6)
	await AutoTest.shot("line_up")
	_clear()
	# --- captain: bar, smoke, help, drops
	p.set_physics_process(true)
	for k in ["boss_badger", "boss_crow"]:
		p.global_position = raid.free_pos_near(m.places["yard"])
		var b: Raider = raid.spawn_ai(k, raid.free_pos_near(p.global_position + Vector2(110, 20)), 70, "rl75" if k == "boss_badger" else "vk9")
		b.aim_dir = Vector2.LEFT
		var t := 0.0
		while b.target != p and t < 6.0:
			await AutoTest.frames(1)
			t += get_process_delta_time()
		_check(b.target == p, "%s finds the player (after %.1f s)" % [b.title, t])
		await AutoTest.seconds(0.7)
		await AutoTest.shot(k + "_bar")
		p.max_hp = 100000.0
		p.hp = p.max_hp
		b.armor = {}
		b.take_hit(b.max_hp * 0.36, Vector2.RIGHT, p, 3, b.global_position)
		await AutoTest.seconds(0.3)
		await AutoTest.shot(k + "_smoke")
		var n1 := raid.enemies.size()
		_check(n1 >= 3, "%s called for help once (%d on the field)" % [b.title, n1])
		b.take_hit(b.max_hp * 0.34, Vector2.RIGHT, p, 3, b.global_position)
		await AutoTest.seconds(0.2)
		_check(raid.enemies.size() > n1, "%s called for help twice (%d on the field)" % [b.title, raid.enemies.size()])
		_check(not p.can_takedown(b), "no knife kill on a captain")
		b.take_hit(5000.0, Vector2.RIGHT, p, 3, b.global_position)
		await AutoTest.seconds(0.2)
		var box: LootBox = raid.boxes[-1]
		_check(b.dead and _has(box.inv, "gate_key" if k == "boss_badger" else "tower_core"), "%s drops what the story needs" % b.title)
		_check("boss" in raid.kill_log[-1], "the kill is logged")
		await AutoTest.seconds(1.5)
		p.max_hp = 100.0
		_clear()
	# --- mutants against guards
	p.global_position = raid.free_pos_near(m.player_spawn)
	var at := raid.free_pos_near(m.places["yard"])
	var g := raid.spawn_ai("tower_guard", at, 80, "kr5")
	var mu := raid.spawn_ai("mutant", raid.free_pos_near(at + Vector2(60, 0)), 81)
	await AutoTest.seconds(6.0)
	_check(g.hp < g.max_hp or mu.dead or mu.hp < mu.max_hp, "guard and mutant fight (guard %.0f, mutant %.0f)" % [g.hp, mu.hp])
	AutoTest.log_msg("PASS" if bad == 0 else "FAILED: %d" % bad)
	AutoTest.finish(0 if bad == 0 else 1)
