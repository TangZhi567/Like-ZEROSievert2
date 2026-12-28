extends Node
## Raid end screen: death cause, kills by type, XP gained this raid.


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
	# the player "kills" two raiders and a hound
	var raiders: Array = r.enemies.filter(func(e): return e is Raider and e.team == 1)
	var hounds: Array = r.enemies.filter(func(e): return e.kind == "hound")
	for v in [raiders[0], raiders[1]] + hounds.slice(0, 1):
		v.armor = {}
		v.take_hit(9999.0, Vector2.RIGHT, r.player, 3, v.global_position)
	await AutoTest.seconds(0.3)
	AutoTest.log_msg("kills=%d xp_raid=%d" % [r.kills, r.xp_raid])
	# shot by an elite / raider
	var shooter: Actor = raiders[2]
	r.player.take_hit(99999.0, Vector2.LEFT, shooter, 3, r.player.global_position)
	await AutoTest.seconds(2.2)
	AutoTest.log_msg("state=%s result=%s" % [r.state, str(Game.last_result)])
	AutoTest.log_msg("death fx: hurt_k=%.2f lowpass=%s cutoff=%.0f" % [r.view3d.hurt_k,
		str(AudioServer.is_bus_effect_enabled(AudioServer.get_bus_index("World"), 1)), Sfx.world_lp.cutoff_hz if Sfx.world_lp else -1.0])
	await AutoTest.shot("dead")
	AutoTest.finish(0 if r.state == "dead" and str(Game.last_result.get("cause", "")) != "" else 1)
