extends Node
var fails := 0

func check(ok: bool, label: String) -> void:
	if not ok:
		fails += 1
		AutoTest.log_msg("FAIL " + label)

func run() -> void:
	for sd in [100701,152013,833316,856850,423647,244406]:
		Game.new_game()
		Game.quests_done = ["m_listen", "m_route"]
		Game.accept_quest("m_badger")
		Game.raid_seed = sd
		Game.flags.field_forest = 5
		var r := Raid.new()
		add_child(r)
		var st := r.story
		var posts: Array = st.runs.front().spots.duplicate()
		check(posts.size() == 2 and "切断" in Game.quest_goal("m_badger"), "two posts")
		for c in posts:
			check(c.has("radio"), "radio placed")
			if not c.has("radio"):
				continue
			var it: Dictionary = c.radio
			var n := int(Game.quest_entry("m_badger").get("n",0))
			r.player.global_position = c.pos
			st.use_device(it)
			check(st.task.is_empty(), "cannot operate remotely")
			r.player.global_position = it.pos
			r.try_interact()
			check(st.task.get("kind") == "post_radio", "normal interaction")
			if st.task.is_empty():
				continue
			st._run(4.0)
			r.player.global_position = c.pos
			st._run(2.0)
			check(st.task.is_empty() and not it.off, "leaving resets")
			r.player.global_position = it.pos
			r.try_interact()
			st._run(11.9)
			check(not st.task.is_empty() and int(Game.quest_entry("m_badger").get("n",0)) == n, "wait for full hold")
			st._run(0.2)
			st.use_device(it)
			check(st.task.is_empty() and it not in r.interacts and not r.markers.any(func(m):return m.pos in [c.pos,it.pos]), "single credit and cleanup")
			check(c.men.all(func(e):return not e.dead), "guards remain")
		check(st.at_core() and Story.targets("forest")==["检查站"],"boss still required")
		r.free()
		await AutoTest.frames(1)
	AutoTest.log_msg("post radio failures %d" % fails)
	AutoTest.finish(1 if fails else 0)
