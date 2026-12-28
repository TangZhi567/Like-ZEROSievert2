extends Node
## Signal flare: red smoke + noise pulls raiders in, warden truck arrives at a road, temporary extraction.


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
	r.player.hp = 99999.0
	Game.pockets.add("signal_flare", 1)
	var it: Dictionary = {}
	for x in Game.pockets.items:
		if x.id == "signal_flare":
			it = x
	AutoTest.log_msg("flare item=%s def type=%s" % [str(not it.is_empty()), Items.get_def("signal_flare").type])
	# light it a bit off the spawn
	r.player.global_position = r.free_pos_near(r.player.global_position + Vector2(160, -60))
	r.player.test_aim = r.player.global_position + Vector2(60, 30)
	var near := 0
	for e in r.enemies:
		if e is Raider and e.team == 1 and e.global_position.distance_to(r.player.global_position) < 1000.0:
			near += 1
	r.events.use_flare(it, Game.pockets)
	AutoTest.log_msg("raiders within 1000=%d flare=%s pockets still has flare=%s" % [near, r.events.flare.state,
		str(Game.pockets.items.any(func(x): return x.id == "signal_flare"))])
	await AutoTest.seconds(2.5)
	await AutoTest.shot("burning")
	var coming := 0
	for e in r.enemies:
		if e is Raider and e.state == Raider.S.INVESTIGATE:
			coming += 1
	AutoTest.log_msg("investigating raiders=%d" % coming)
	# skip ahead to the truck
	r.events.flare.t = r.events.FLARE_WAIT - 0.5
	await AutoTest.seconds(1.5)
	AutoTest.log_msg("state=%s extracts=%d log=%s" % [r.events.flare.state, r.extracts.size(), str(r.events.log_lines.slice(-2))])
	var ext: Dictionary = r.events.flare.get("ext", {})
	if ext.is_empty():
		AutoTest.finish(1)
		return
	for e in r.enemies:
		e.process_mode = Node.PROCESS_MODE_DISABLED
	r.player.global_position = ext.pos + Vector2(70, 40)
	r.player.test_aim = ext.pos
	await AutoTest.seconds(0.6)
	await AutoTest.shot("truck")
	r.player.global_position = ext.pos + Vector2.from_angle(r.events.flare.ang + PI / 2) * 30.0      # beside the truck
	await AutoTest.seconds(r.extract_need + 1.0)
	AutoTest.log_msg("after waiting in truck zone: raid state=%s" % r.state)
	await AutoTest.shot("extracted")
	AutoTest.finish(0 if r.state == "extracted" else 1)
