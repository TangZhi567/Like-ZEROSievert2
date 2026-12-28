extends Node
## Raid -> extract -> end screen -> back to camp.


func _scene_raid() -> Raid:
	for c in get_tree().current_scene.get_children():
		if c is Raid:
			return c
	return null


func run() -> void:
	await AutoTest.frames(5)
	var r := _scene_raid()
	for e in r.enemies:
		e.process_mode = Node.PROCESS_MODE_DISABLED
	var ex: Dictionary = r.extracts[0]
	r.player.global_position = ex.pos + Vector2(10, 10)
	await AutoTest.seconds(3.0)
	await AutoTest.shot("extracting")
	await AutoTest.seconds(4.0)
	AutoTest.log_msg("state=%s raids=%d day=%d" % [r.state, Game.raids, Game.day])
	await AutoTest.seconds(1.5)
	await AutoTest.shot("end_screen")
	r.hud._leave()
	await AutoTest.seconds(0.8)
	var h := _scene_raid()
	AutoTest.log_msg("after leave mode=%s w0=%s pockets=%d" % [h.mode if h else "none", Game.gear.w0.get("id", ""), Game.pockets.items.size()])
	await AutoTest.shot("back_in_camp")
	AutoTest.finish(0)
