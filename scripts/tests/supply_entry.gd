extends Node

var fails := 0

func check(ok: bool, label: String) -> void:
	if not ok:
		fails += 1
		AutoTest.log_msg("FAIL " + label)


func run() -> void:
	Game.new_game()
	Game.quests_done = ["m_listen", "m_route"]
	Game.accept_quest("m_badger")
	Game.record_route("forest", Game.route_key("forest"), false)
	for sd in [244406,813175,8356,9173,865238,491966]:
		Game.supply_entry = true
		Game.raid_seed = sd
		var r := Raid.new()
		add_child(r)
		var m := r.map
		check(m.supply_entry and not Game.supply_entry and m.player_spawn in m.starts, "one deployment")
		check(r.markers.filter(func(p): return p.kind == "supply").size() == 2, "both trail markers")
		check(r.markers.filter(func(p): return p.kind == "story").size() == 2, "story posts remain")
		check(r.extracts.size() == 4 and r.extracts.filter(func(e): return r.extract_ok(e) and not e.has("need")).size() == 3, "exit count")
		var smoke := r.extracts.filter(func(e):return e.name == "信号烟")
		check(smoke.size() == 1 and r.extract_ok(smoke.front()), "smoke open")
		var at := m.player_spawn
		var length := 0.0
		for target in [m.places.trail_ruins,m.places.trail_shed,smoke.front().pos]:
			var path := r.find_path(at, target)
			check(not path.is_empty() and path[-1].distance_to(target) < 45, "walkable trail")
			for j in range(1, path.size()):
				length += path[j].distance_to(path[j-1])
			at = target
		AutoTest.log_msg("trail %d %.1f m" % [sd,length/16])
		r._finish_raid(sd%2 == 0)
		check(Game.route_retries("forest") == 1,"keep main retry count")
		r.free()
		await AutoTest.frames(1)
	var original := LevelLoad.raid("forest", 244406, Story.must())
	check(not original.supply_entry and not original.places.has("trail_ruins"), "default route restored")
	original.level.free()
	AutoTest.log_msg("supply failures %d" % fails)
	AutoTest.finish(1 if fails else 0)
