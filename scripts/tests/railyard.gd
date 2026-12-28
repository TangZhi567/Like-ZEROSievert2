extends Node
## Freight yard POI: find a seed that has one, walk the aisle between the trains, check boxcars block
## sight and bullets, screenshot both ends and the water tower.


func _scene_raid() -> Raid:
	for c in get_tree().current_scene.get_children():
		if c is Raid:
			return c
	return null


func run() -> void:
	var found := 0
	var tries := 0
	for sd in range(5001, 5040):
		tries += 1
		var md: MapData = MapGen.new().generate(sd)
		if md.pois.any(func(p): return p.name == "货运站"):
			found = sd
			break
	AutoTest.log_msg("railyard seed=%d after %d maps" % [found, tries])
	if found == 0:
		AutoTest.finish(1)
		return
	Game.raid_tod = "morning"
	Game.raid_rain = false
	Game.raid_seed = found
	Game.world = {"threat": 2, "events": [], "day": Game.day}
	Main.next = "raid"
	Game.change_scene("res://scenes/main.tscn")
	await AutoTest.seconds(0.6)
	var r := _scene_raid()
	r.player.hp = 99999.0
	var yard: Rect2i
	for p in r.map.pois:
		if p.name == "货运站":
			yard = p.rect
	for e in r.enemies:
		e.process_mode = Node.PROCESS_MODE_DISABLED
		if Rect2(Vector2(yard.position) * 16.0, Vector2(yard.size) * 16.0).grow(160).has_point(e.global_position) and not (e is Raider and e.sniper):
			e.global_position += Vector2(0, 3000)
	var cars: Array = r.map.props.filter(func(p): return p.kind == "boxcar")
	var crates: Array = r.map.containers.filter(func(c): return c.kind == "freight")
	var wb := 0
	for c in crates:
		for l in c.loot:
			if l.id == "waybill":
				wb += int(l.n)
	AutoTest.log_msg("boxcars=%d freight crates=%d waybills=%d quest=%s" % [cars.size(), crates.size(), wb,
		str(Quests.LIST.any(func(q): return q.id == "w_waybills"))])
	var car: Dictionary = cars[0]
	var cp: Vector2 = car.pos
	var los := r.line_of_sight(cp + Vector2(0, -40), cp + Vector2(0, 40))
	var lof := r.line_of_fire(cp + Vector2(0, -40), cp + Vector2(0, 40))
	AutoTest.log_msg("through a boxcar: sight=%s fire=%s" % [str(los), str(lof)])
	# the aisle between the trains
	r.player.global_position = r.free_pos_near(Vector2((yard.position.x + 6) * 16.0, (yard.position.y + 10) * 16.0))
	r.player.test_aim = r.player.global_position + Vector2(200, -20)
	await AutoTest.seconds(0.8)
	await AutoTest.shot("aisle")
	r.player.global_position = r.free_pos_near(Vector2((yard.end.x - 8) * 16.0, (yard.position.y + 4) * 16.0))
	r.player.test_aim = r.player.global_position + Vector2(-200, 60)
	await AutoTest.seconds(0.8)
	await AutoTest.shot("tower")
	AutoTest.finish(0 if cars.size() > 0 and not los and not lof else 1)
