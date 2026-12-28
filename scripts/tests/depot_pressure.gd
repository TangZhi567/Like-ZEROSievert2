extends Node
## Snapshot of initial positions, not an estimate of live combat outcomes.
const SEEDS := [865238,491966,78511,573548,41538,264419,482578,58347,631843,75995,706135,720825]
func run() -> void:
	var failures := 0
	for sd in SEEDS:
		Game.new_game()
		Game.quests_done = ["m_listen"]
		Game.accept_quest("m_route")
		Game.next_part("m_route")
		Game.raid_seed = sd
		Game.world = {"day": 25, "threat": 2, "events": []}
		var r := Raid.new()
		add_child(r)
		var depot: Vector2 = r.map.places.route_map
		var gate: Vector2 = r.extracts.filter(func(e): return e.name == "铁路隧道").front().pos
		if sd == SEEDS.front():
			AutoTest.log_msg("depot %s rect %s tunnel %s" % [depot,RaidStory._poi(r.map,"货运站"),gate])
			for z in r.map.rad_zones:
				AutoTest.log_msg("rad %s radius %.0f m depot %.0f tunnel %.0f" % [z.pos,z.r/16,z.pos.distance_to(depot)/16,z.pos.distance_to(gate)/16])
			for e in r.enemies:
				if e.team != 0 and (e.position.distance_to(depot) < 600 or e.position.distance_to(gate) < 600):
					AutoTest.log_msg("%s %s grp %d" % [e.kind,e.position,e.group])
		if not r.boxes.any(func(b): return b.key_id == "" and b.inv.count("route_map") == 1):
			failures += 1
		if r.map.enemies.filter(func(e): return e.get("sentry", false)).size() != 2:
			failures += 1
		if not r.map.rad_zones.any(func(z): return z.get("rail_hazard",false) and z.seen):
			failures += 1
		var yard := {}
		var tunnel := {}
		for e in r.enemies:
			if e.team != 0:
				for pt in [depot,gate]:
					if e.position.distance_to(pt) < 440:
						var zone := yard if pt == depot else tunnel
						zone[e.kind] = int(zone.get(e.kind,0)) + 1
		AutoTest.log_msg("%s start %s yard %s gate %s" % [sd,r.map.player_spawn,yard,tunnel])
		if r.find_path(r.map.player_spawn,depot).is_empty() or r.find_path(depot,gate).is_empty():
			failures += 1
		r.free()
		await AutoTest.frames(1)
	Game.new_game()
	Game.quests_done = ["m_listen","m_route"]
	Game.accept_quest("m_badger")
	Game.next_part("m_badger")  # No active perimeter posts.
	var m := LevelLoad.raid("forest", SEEDS[0], Story.must())
	var rect := RaidStory._poi(m,"货运站").grow(3)
	var count := func(): return m.enemies.filter(func(e): return rect.has_point(m.cell_of(e.pos)) and str(e.kind).begins_with("raider_")).size()
	var before: int = count.call()
	RaidStory.prepare(m,RandomNumberGenerator.new())
	if before < 3 or before != count.call() or m.rad_zones.any(func(z): return z.get("rail_hazard", false)):
		failures += 1
	m.level.free()
	AutoTest.log_msg("failures %d" % failures)
	AutoTest.finish(1 if failures else 0)
