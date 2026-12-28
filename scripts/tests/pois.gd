extends Node
## Finds a seed with the new POI types, restarts the raid on it, screenshots each POI with fog off.

static var stage := 0


func _scene_raid() -> Raid:
	for c in get_tree().current_scene.get_children():
		if c is Raid:
			return c
	return null


func run() -> void:
	await AutoTest.frames(3)
	var want := ["农场", "中继站", "货运站"]
	var best_seed := 0
	var best := -1
	for s in 30:
		var m := MapGen.new().generate(500 + s * 31)
		var have := 0
		for p in m.pois:
			if p.name in want:
				have += 1
		if have > best:
			best = have
			best_seed = 500 + s * 31
	AutoTest.log_msg("seed %d has %d of new POIs" % [best_seed, best])
	Game.raid_seed = best_seed
	Main.next = "raid"
	Game.change_scene("res://scenes/main.tscn")
	await AutoTest.seconds(0.6)
	var r := _scene_raid()
	r.fog_enabled = false
	for e in r.enemies:
		e.process_mode = Node.PROCESS_MODE_DISABLED
	for p in r.map.pois:
		var rect: Rect2i = p.rect
		r.player.global_position = Vector2(rect.get_center()) * MapData.CELL + Vector2(0, 40)
		await AutoTest.seconds(0.4)
		await AutoTest.shot(p.name)
	AutoTest.finish(0)
