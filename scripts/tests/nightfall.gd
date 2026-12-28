extends Node
## A dusk raid turns into night: sight range, head lamp, sun / ambient, HUD weather text, radio line.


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
	r.player.test_aim = r.player.global_position + Vector2(90, -40)
	for t in [300.0, 840.0, 1250.0]:
		r.raid_time = t
		await AutoTest.seconds(0.4)
		AutoTest.log_msg("t=%d k=%.2f cone=%.0f near=%.0f lamp=%.2f tod=%s sun=%.2f" % [int(t), r.night_k, r.cone_range, r.near_r,
			r.lantern.energy if r.lantern else -1.0, Game.raid_tod, r.view3d.sun.light_energy if r.view3d else -1.0])
		await AutoTest.shot("t%d" % int(t))
	AutoTest.log_msg("events log=%s" % str(r.events.log_lines.slice(-1)))
	AutoTest.finish(0 if Game.raid_tod == "night" and r.night_k > 0.99 else 1)
