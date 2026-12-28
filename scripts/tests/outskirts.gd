extends Node
## Safe exterior map regression. It checks scale, NPC placement, water and a
## meaningful bicycle trip without touching a user's save.


func _raid() -> Raid:
	for c in get_tree().current_scene.get_children():
		if c is Raid:
			return c
	return null


func run() -> void:
	await AutoTest.seconds(1.0)
	var r := _raid()
	var large: bool = r.is_outskirts() and r.map.cw >= 140 and r.map.ch >= 90
	var safe: bool = r.enemies.is_empty()
	var water_cells := 0
	for t in r.map.terrain:
		if t == MapData.T.WATER:
			water_cells += 1
	var remote_npcs: int = r.map.npcs.size()
	var bike_ok: bool = r.transport != null and r.transport.fleet.any(func(v): return v.get("kind", "") == "bike")
	var travel_ok := false
	if bike_ok:
		var bike: Dictionary = r.transport.fleet[0]
		r.player.global_position = bike.pos
		r.transport.toggle()
		var start: Vector2 = r.player.global_position
		for i in 90:
			r.transport.drive(Vector2.RIGHT, 1.0 / 60.0)
		travel_ok = r.player.global_position.distance_to(start) > 70.0
		r.transport.toggle()
	await AutoTest.shot("outskirts")
	AutoTest.log_msg("size=%dx%d water_cells=%d safe=%s npcs=%d bike=%s travel=%s" % [r.map.cw, r.map.ch, water_cells, safe, remote_npcs, bike_ok, travel_ok])
	AutoTest.finish(0 if large and safe and water_cells > 1000 and remote_npcs >= 3 and bike_ok and travel_ok else 1)
