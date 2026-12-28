extends Node
## Verify the opening route before AI starts roaming, with and without the assignment.
func run() -> void:
	var bad := 0
	for i in 6:
		Game.new_game()
		Game.raid_seed = 6191 + i
		Game.raid_region = "forest"
		if i > 0:
			Game.accept_quest("m_listen")
		var r := Raid.new()
		add_child(r)
		if r.map.display_name != "第四林场":
			bad += 1
		var origin := r.map.player_spawn
		var near := INF
		var extra := 0
		for a in r.enemies:
			if a.team != 0:
				near = minf(near, origin.distance_to(a.global_position))
			if a.group == 1801:
				extra += 1
				if origin.distance_to(a.global_position) < 30 * MapData.CELL:
					bad += 1
		var pins := r.markers.filter(func(m): return m.kind == "story")
		if i > 0 and (pins.is_empty() or pins[0].label != "值班簿"):
			bad += 1
		if near > 60 * MapData.CELL or extra > 1:
			bad += 1
		AutoTest.log_msg("seed %d: closest hostile %.1f m, added %d, main pins %d" % [Game.raid_seed, near / MapData.CELL, extra, pins.size()])
		r.hud.big_map = true
		await AutoTest.frames(2)
		r.queue_free()
		await AutoTest.frames(2)
	AutoTest.log_msg("PASS" if bad == 0 else "FAIL %d" % bad)
	AutoTest.finish(0 if bad == 0 else 1)
