extends Node
## Every quest that is done in several parts (Quests: pre, post), each on its own map: all places can be found and reached,
## squads stand there, the parts follow one another, and in the end the quest can be handed in. --only=m_badger,t_tags

var raid: Raid
var bad := 0


func _check(ok: bool, what: String) -> void:
	if not ok:
		bad += 1
	AutoTest.log_msg(("ok   " if ok else "FAIL ") + what)


func _raid(region: String, seed_: int) -> void:
	Game.raid_region = region
	Game.raid_seed = seed_
	Game.raid_tod = "morning"
	Game.raid_rain = false
	Game.raid_fog = false
	Main.next = "raid"
	Game.change_scene("res://scenes/main.tscn")
	raid = null
	for k in 400:
		await get_tree().process_frame
		if k > 4 and get_tree().current_scene:
			for c in get_tree().current_scene.get_children():
				if c is Raid and c.view3d:
					raid = c
		if raid:
			break
	await AutoTest.seconds(0.3)
	raid.events.set_process(false)
	_still()


func _still() -> void:
	raid.player.max_hp = 90000.0
	raid.player.hp = 90000.0
	for e in raid.enemies:
		if is_instance_valid(e) and not e.dead:
			e.process_mode = Node.PROCESS_MODE_DISABLED


func run() -> void:
	var only := []
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--only="):
			only = Array(a.get_slice("=", 1).split(","))
	var mi := 0
	var seed_ := 6100
	for d: Dictionary in Quests.MAIN + Quests.LIST:
		var main := Quests.is_main(d.id)
		if main:
			mi += 1
		if Quests.parts(d) < 2 or (not only.is_empty() and not d.id in only):
			continue
		seed_ += 1
		Game.new_game()
		Game.quests_done.clear()
		for i in (mi - 1 if main else 3):
			Game.quests_done.append(Quests.MAIN[i].id)
		Game.flags["town"] = true
		Game.flags["institute"] = true
		Game.flags["power"] = main and mi > 6
		Game.quests.clear()
		Game.accept_quest(d.id)
		_check(not Game.quest_ready(d.id), "%s: not done before it is begun" % d.name)
		await _raid(Quests.region_of(d), seed_)
		var log_ := []
		for guard in 12:
			if Game.quest_ready(d.id) or (Game.quest_part(d.id) == Quests.core(d) and not d.has("post") and d.type in ["kill", "visit"]):
				break
			var at := Game.quest_part(d.id)
			if at == Quests.core(d):
				await _core(d)
			else:
				await _part(d, log_)
			if Game.quest_part(d.id) == at and Game.quest_entry(d.id).get("n", 0) == 0 and not Game.quest_ready(d.id):
				_check(false, "%s: stuck at part %d (%s)" % [d.name, at, Game.quest_goal(d.id)])
				break
		for k in (int(d.count) if d.type == "kill" else 0):
			Game.quest_event("kill", d.targets[0])
		if d.type == "visit":
			_check(raid.story.line() == str(d.goal), "the own goal comes last: %s" % raid.story.line())
			Game.quest_event("visit", d.what)
		_check(Game.quest_ready(d.id), "%s: %d parts, ready (%s)" % [d.name, Quests.parts(d), ", ".join(log_)])
		if main and mi in [1, 3]:
			await AutoTest.shot(d.id)
	AutoTest.log_msg("PASS" if bad == 0 else "FAILED %d" % bad)
	AutoTest.finish(0 if bad == 0 else 1)


func _core(d: Dictionary) -> void:
	match str(d.type):
		"fetch":
			Game.pockets.add(d.item, int(d.count))
			if Game.count_owned(d.item) < int(d.count):
				Game.stash.add(d.item, int(d.count))
		"flag":
			if d.flag == "power":
				raid.ops.switch_power()
			else:
				Game.flags[d.flag] = "silence"
		"do":
			await _work(raid.map.places["relay_tap"] + Vector2(0, 12), "relay_tap", null)
	await AutoTest.seconds(0.7)


func _part(d: Dictionary, log_: Array) -> void:
	var run_: Dictionary = {}
	for r in raid.story.runs:
		if r.id == d.id:
			run_ = r
	if run_.is_empty() or run_.spots.is_empty():
		_check(false, "%s: part %d is not on the map" % [d.name, Game.quest_part(d.id)])
		return
	var c: Dictionary = run_.spots[0]
	var p: Dictionary = run_.p
	log_.append(str(c.name))
	_check(raid.markers.any(func(m): return m.pos == c.pos), "%s: marked %s at %s" % [d.name, p.mark, c.name])
	var path := raid.find_path(raid.map.player_spawn, c.pos)
	if not str(c.name) in ["#lab", "#yard", "营房"]:          # behind the institute's gate
		_check(path.size() > 1 and path[path.size() - 1].distance_to(c.pos) < 40.0, "%s: a way leads to %s" % [d.name, c.name])
	match str(p["do"]):
		"use":
			await _work(c.pos, "part", c)
		"clear":
			_check(c.men.size() == p.squad.size() and c.men.all(func(m): return m.global_position.distance_to(c.pos) < 260.0), "%s: %d hold %s" % [d.name, c.men.size(), c.name])
			_check(c.men.all(func(m): return not m.hostile_to(c.men.front())), "%s: squad shares one faction" % d.name)
			if d.id == "m_badger":
				raid.player.global_position = raid.free_pos_near(c.pos)
			for m in c.men:
				m.take_hit(9000.0, Vector2.LEFT, raid.player, 3, m.global_position)
			await AutoTest.seconds(0.8)
		"reach":
			raid.player.global_position = raid.free_pos_near(c.pos)
			await AutoTest.seconds(0.8)


func _work(at: Vector2, id: String, c: Variant) -> void:
	raid.player.global_position = raid.free_pos_near(at)
	await AutoTest.frames(3)
	var it := raid.nearest_interact(40.0)
	if it.get("id", "") != id:
		_check(false, "nothing to work at %s (%s)" % [at, it.get("id", "-")])
		return
	raid.story.use_device(it)
	await AutoTest.frames(3)
	if raid.story.task.is_empty():
		_check(false, "E does nothing at %s" % [at])
		return
	var waves: int = raid.story.waves.size()
	var n: int = raid.enemies.size()
	for k in waves + 1:
		raid.story.task.t = float(raid.story.waves[0][0]) if not raid.story.waves.is_empty() else float(raid.story.task.need)
		await AutoTest.frames(4)
		_still()
	if waves > 0:
		_check(raid.enemies.size() > n, "%d waves bring %d" % [waves, raid.enemies.size() - n])
	await AutoTest.frames(4)
