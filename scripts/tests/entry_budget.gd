extends Node
## Fixed starting layouts, varied patrol rolls. Distances are straight-line, not walk times.
func run() -> void:
	var done := []
	for q in Quests.MAIN:
		Game.new_game()
		Game.quests_done = done.duplicate()
		Game.raid_region = q.region
		Game.accept_quest(q.id)
		var m := LevelLoad.read(q.region)
		var targets := []
		for a in Story.targets(q.region):
			if a.begins_with("#") and m.places.has(a.substr(1)):
				targets.append(m.places[a.substr(1)])
			for p in m.pois:
				if a == p.name:
					targets.append(m.cell_center(p.rect.get_center()))
		var starts := {}
		var distances := []
		var rng := RandomNumberGenerator.new()
		rng.seed = 6192
		for i in 120:
			var pos := LevelLoad._start(m,rng)
			var d := INF
			for t in targets:
				d = minf(d, pos.distance_to(t)/16.0)
			starts[pos] = roundi(d) if d < INF else -1
			distances.append(starts[pos])
		distances.sort()
		AutoTest.log_msg("%s starts %d/%d p10 %s p50 %s p90 %s" % [q.id,starts.size(),m.starts.size(),distances[12],distances[60],distances[108]])
		var key := Game.route_key(q.region)
		for j in 2:
			Game.record_route(q.region, key, false)
		if Game.route_retries(q.region) != 2 or Game.route_retries("other") != 0:
			AutoTest.finish(1)
			return
		var close := LevelLoad._start(m,rng)
		if q.id == "m_route" and close.distance_to(targets[0]) > 80 * 16:
			AutoTest.finish(1)
			return
		Game.record_route(q.region, key, true)
		if Game.route_retries(q.region) != 0:
			AutoTest.finish(1)
			return
		m.level.free()
		done.append(q.id)
		await AutoTest.frames(1)
	AutoTest.log_msg("ok all 10 retry and reset cases")
	AutoTest.finish()
