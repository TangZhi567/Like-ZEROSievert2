extends Node

var failures := 0

func verify(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		AutoTest.log_msg("FAIL " + label)

func run() -> void:
	for sd in [865238,491966,78511,573548,41538,264419]:
		Game.new_game()
		Game.quests_done = ["m_listen", "m_route"]
		Game.accept_quest("m_badger")
		Game.raid_region = "forest"
		for stage in 2:
			Game.raid_seed = sd + stage
			var initial := Game.route_key("forest")
			var r := Raid.new()
			add_child(r)
			var run_: Dictionary = r.story.runs.filter(func(t): return t.id == "m_badger").front()
			verify(run_.spots.size() == 2 - stage, "remaining posts")
			for post in run_.spots:
				verify(post.name in Story.targets("forest"), "unvisited target")
				verify(post.men.size() == 3 and post.men.all(func(e): return e.team == post.men.front().team), "garrison")
				verify(not r.map.enemies.any(func(e): return str(e.kind).begins_with("raider_") and not e.get("roams", false) and post.rect.grow(3).has_point(r.map.cell_of(e.pos))), "overlap")
			var c: Dictionary = run_.spots.front()
			r.player.global_position = c.pos + Vector2(220,0)
			for e in c.men:
				e.dead = true
			r.story._watch_parts()
			verify("靠近标点确认" in r.story.line(), "confirmation hint")
			verify(Game.route_key("forest") == initial and r.markers.any(func(m): return m.pos == c.pos), "remote deaths retain marker")
			r.player.global_position = c.pos
			r.story._watch_parts()
			Game.record_route("forest", initial, false)
			verify(Game.route_key("forest") != initial and Game.route_retries("forest") == 0, "progress across failure")
			verify(c.name not in Story.targets("forest"), "confirmed post")
			r.free()
			await AutoTest.frames(1)
		verify(Story.targets("forest") == ["检查站"], "boss route")
	AutoTest.log_msg("badger_pressure failures %d" % failures)
	AutoTest.finish(1 if failures else 0)
