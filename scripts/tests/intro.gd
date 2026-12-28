extends Node
## Raid start title card (fade from black, region / day / weather / threat).


func _scene_raid() -> Raid:
	for c in get_tree().current_scene.get_children():
		if c is Raid:
			return c
	return null


func run() -> void:
	Game.raid_tod = "dusk"
	Game.raid_rain = true
	Game.raid_seed = 77
	Game.world = {"threat": 2, "events": [], "day": Game.day}
	Main.next = "raid"
	Game.change_scene("res://scenes/main.tscn")
	await AutoTest.seconds(0.4)
	var r := _scene_raid()
	r.hud.intro_card = true
	r.raid_time = 0.0
	await AutoTest.seconds(0.35)
	await AutoTest.shot("fade")
	await AutoTest.seconds(1.4)
	await AutoTest.shot("card")
	await AutoTest.seconds(3.2)
	await AutoTest.shot("after")
	AutoTest.finish(0)
