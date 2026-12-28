extends Node
## Grenades: player throw (arc, bounce, explosion damage + XP), enemy throw at a hiding target (+ HUD warning).


func _scene_raid() -> Raid:
	for c in get_tree().current_scene.get_children():
		if c is Raid:
			return c
	return null


func run() -> void:
	Game.raid_tod = "dusk"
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
	for k in 3:
		Game.pockets.add("grenade", 1)
	AutoTest.log_msg("grenades carried=%d" % r.player.grenade_count())
	# a raider in the open, 130 px away
	var pp := r.player.global_position
	var raiders: Array = r.enemies.filter(func(e): return e is Raider and e.team == 1)
	var v: Raider = raiders[0]
	v.global_position = r.free_pos_near(pp + Vector2(130, 10))
	v.armor = {}
	r.player.test_aim = v.global_position
	await AutoTest.seconds(0.4)
	var xp0 := Game.xp
	r.player.throw_grenade()
	AutoTest.log_msg("thrown: list=%d carried=%d" % [r.grenades.list.size(), r.player.grenade_count()])
	await AutoTest.seconds(0.3)
	if not r.grenades.list.is_empty():
		AutoTest.log_msg("in flight: pos=%s z=%.1f" % [str(Vector2i(r.grenades.list[0].pos)), r.grenades.list[0].z])
	await AutoTest.shot("flight")
	while not r.grenades.list.is_empty():
		await get_tree().physics_frame
	await AutoTest.shot("boom")
	await AutoTest.seconds(0.5)
	await AutoTest.shot("smoke")
	await AutoTest.seconds(0.6)
	AutoTest.log_msg("victim dead=%s hp=%.0f xp+%d list=%d" % [str(v.dead), v.hp, Game.xp - xp0, r.grenades.list.size()])
	await AutoTest.shot("after")
	# an enemy throws at the player's last known position
	var t: Raider = raiders[1]
	for k in 16:
		t.global_position = r.free_pos_near(pp + Vector2.from_angle(PI + 0.25 + k * 0.39) * 155.0)
		if t._throw_clear(pp) and t.global_position.distance_to(pp) > 90.0:
			break
	t.target = r.player
	t.last_known = r.player.global_position
	t.lost_t = 2.0
	t.nades = 1
	t.nade_cd = 0.0
	t._maybe_grenade(1.0)
	var hp0: float = r.player.hp
	AutoTest.log_msg("enemy throw: list=%d thrower=%s nades left=%d" % [r.grenades.list.size(),
		r.grenades.list[0].thrower.kind if not r.grenades.list.is_empty() else "-", t.nades])
	for i in 12:
		await AutoTest.seconds(0.1)
		if not r.grenades.list.is_empty():
			var g: Dictionary = r.grenades.list[0]
			AutoTest.log_msg("  at %s from the player, vel %s z %.0f" % [str(Vector2i(g.pos - r.player.global_position)), str(Vector2i(g.vel)), g.z])
	await AutoTest.shot("incoming")
	await AutoTest.seconds(1.8)
	AutoTest.log_msg("player hp lost=%.0f" % (hp0 - r.player.hp))
	AutoTest.log_msg("deafen: lowpass=%s cutoff=%.0f" % [str(AudioServer.is_bus_effect_enabled(AudioServer.get_bus_index("World"), 1)),
		Sfx.world_lp.cutoff_hz if Sfx.world_lp else -1.0])
	AutoTest.finish(0 if v.dead and hp0 - r.player.hp > 0.0 else 1)
