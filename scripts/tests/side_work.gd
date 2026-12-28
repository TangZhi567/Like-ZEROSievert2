extends Node
## Side work that is more than "bring" and "kill": places to work at (caches, probes, homes, direction finder), knife work,
## night raids, a big haul, a raid without a shot. Every kind is played once; the objectives are checked in data too.

var raid: Raid
var bad := 0


func _check(ok: bool, what: String) -> void:
	AutoTest.log_msg(("ok   " if ok else "FAIL ") + what)
	if not ok:
		bad += 1


func _raid(region: String, seed_: int, tod := "morning") -> void:
	Game.raid_region = region
	Game.raid_seed = seed_
	Game.raid_tod = tod
	Game.raid_rain = false
	Game.raid_fog = false
	Main.next = "raid"
	Game.change_scene("res://scenes/main.tscn")
	await AutoTest.seconds(0.9)
	for c in get_tree().current_scene.get_children():
		if c is Raid:
			raid = c
	raid.events.set_process(false)
	for e in raid.enemies:
		e.process_mode = Node.PROCESS_MODE_DISABLED
		e.global_position = Vector2(30, 30)
	raid.player.max_hp = 90000.0
	raid.player.hp = 90000.0


func _spots(id: String) -> Array:
	return raid.interacts.filter(func(it): return str(it.get("quest", "")) == id and not it.get("off", false))


func _work(it: Dictionary, secs: float, shot := "") -> void:
	raid.player.global_position = it.pos
	raid.player.velocity = Vector2.ZERO
	raid.camera.global_position = it.pos
	await AutoTest.seconds(0.5)
	_check(raid.nearest_interact() == it, "in reach: %s" % it.label)
	raid.try_interact()
	await AutoTest.seconds(1.0)
	if shot != "":
		await AutoTest.shot(shot)
	await AutoTest.seconds(secs - 0.6)


func run() -> void:
	# --- the table itself
	var ids := {}
	for q in Quests.LIST + Quests.MAIN:
		var ok: bool = not ids.has(q.id) and q.desc != "" and Quests.goal_text(q) != "" and int(q.count) > 0
		ids[q.id] = true
		for it in q.items:
			ok = ok and not Items.get_def(it[0]).is_empty()
		if q.type == "fetch":
			ok = ok and not Items.get_def(q.item).is_empty()
		if q.type == "kill":
			for k in q.targets:
				ok = ok and Foes.LIST.has(k)
		if not ok:
			_check(false, "quest %s is well formed" % q.id)
	_check(ids.size() == Quests.LIST.size() + Quests.MAIN.size(), "%d quests, all well formed" % ids.size())
	Game.flags["town"] = true
	for i in 8:                   # the side work of all chapters is open
		Game.quests_done.append(Quests.MAIN[i].id)
	Game.rep.institute = 95
	Game.rep.wardens = 95
	for id in ["w_caches", "i_probes", "w_quiet", "i_counter", "w_night", "t_doors", "s_signal", "t_haul", "s_silent"]:
		_check(Game.quest_state(id) == "open", "%s can be taken" % id)
		Game.accept_quest(id)
	# --- forest: caches and probes
	await _raid("forest", 5123)
	var cs := _spots("w_caches")
	var ps := _spots("i_probes")
	_check(cs.size() >= 2 and ps.size() >= 2, "places on the map: %d caches, %d probes" % [cs.size(), ps.size()])
	_check(raid.markers.filter(func(m): return m.kind == "spot").size() == cs.size() + ps.size(), "each has its mark")
	for inv in Game.carried_invs():
		inv.take("canned_meat", 9)
		inv.take("bandage", 9)
	await _work(cs[0], 0.6)
	_check(raid.story.task.is_empty(), "no cache without goods")
	Game.pockets.add("canned_meat", 3)
	Game.pockets.add("bandage", 3)
	var n0 := Game.count_owned("canned_meat")
	for i in cs.size():
		await _work(cs[i], 4.2, "cache_work" if i == 0 else "")
		if i == 0:
			await AutoTest.shot("cache")
	_check(Game.quest_progress("w_caches") == "%d/3" % cs.size() and Game.count_owned("canned_meat") == n0 - cs.size(), "caches buried: %s" % Game.quest_progress("w_caches"))
	# letting go starts again
	raid.player.global_position = ps[0].pos
	await AutoTest.seconds(0.3)
	raid.try_interact()
	await AutoTest.seconds(1.0)
	raid.player.global_position = raid.free_pos_near(ps[0].pos + Vector2(90, 0))
	await AutoTest.seconds(1.2)
	_check(raid.story.task.is_empty() and not ps[0].get("off", false), "walking off breaks it off")
	for i in ps.size():
		await _work(ps[i], 5.2)
		if i == 0:
			await AutoTest.shot("probe")
	_check(Game.quest_progress("i_probes") == "%d/3" % ps.size(), "probes set: %s" % Game.quest_progress("i_probes"))
	# --- knife work
	var p: Player = raid.player
	for k in 3:
		var r := raid.spawn_ai("raider_a", raid.free_pos_near(p.global_position + Vector2(16, 0)), 70 + k, "pm9")
		r.process_mode = Node.PROCESS_MODE_DISABLED
		r.aim_dir = Vector2.RIGHT
		p.aim_dir = (r.global_position - p.global_position).normalized()
		p.melee_cd = 0.0
		r.aim_dir = p.aim_dir
		p.melee()
		await AutoTest.seconds(0.2)
	_check(Game.quest_ready("w_quiet"), "three quiet kills (%s)" % Game.quest_progress("w_quiet"))
	for k in 3:
		var h: Hound = raid.spawn_ai("hound", raid.free_pos_near(p.global_position + Vector2(18, 0)), 80 + k)
		h.process_mode = Node.PROCESS_MODE_DISABLED
		h._set_state(Hound.S.LUNGE)
		p.aim_dir = (h.global_position - p.global_position).normalized()
		p.melee_cd = 0.0
		p.melee()
		await AutoTest.seconds(0.2)
	_check(Game.quest_ready("i_counter"), "three counters (%s)" % Game.quest_progress("i_counter"))
	raid._finish_raid(true)
	_check(Game.quest_progress("w_night") == "0/2", "a morning raid is no night raid")
	# --- town: homes, direction finder, not a shot fired, a big haul
	await _raid("town", 7001, "night")
	var hs := _spots("t_doors")
	var fs := _spots("s_signal")
	_check(hs.size() == 4 and fs.size() == 3, "4 homes and 3 places for the aerial (%d, %d)" % [hs.size(), fs.size()])
	for i in hs.size():
		_check(raid.map.inside_at(raid.map.cell_of(hs[i].pos)) > 0, "home %d is a room" % i)
		await _work(hs[i], 3.2, "")
		if i == 2:
			await AutoTest.shot("home")
	_check(Game.quest_ready("t_doors"), "four homes looked at")
	await _work(fs[0], 2.0, "finder")
	raid.story.task.t = 13.5
	await AutoTest.seconds(0.8)
	_check(Game.quest_progress("s_signal") == "1/3", "one bearing taken")
	_check(raid.shots == 0, "not a shot so far")
	Game.quest_event("haul", "", 59999)
	_check(not Game.quest_ready("t_haul"), "59999 is not enough")
	Game.quest_event("haul", "", 60000)
	_check(Game.quest_ready("t_haul"), "60000 is")
	raid.story.on_end(true, 20000)
	_check(Game.quest_ready("s_silent"), "a raid without a shot counts")
	_check(Game.quest_progress("w_night") == "1/2", "and so does the night")
	p = raid.player
	p._on_fired()
	_check(raid.shots == 1, "shots are counted")
	raid._finish_raid(true)
	# --- the next raid offers only what is missing; saved and loaded
	var d: Dictionary = JSON.parse_string(JSON.stringify({"q": Game.quests}))
	Game.quests = d.q
	for q in Game.quests:
		q.progress = int(q.progress)
	await _raid("town", 7002)
	_check(_spots("s_signal").size() == 2 and _spots("t_doors").is_empty(), "two bearings left for the next raid")
	var names: Array = _spots("s_signal").map(func(it): return it.spot)
	_check(not str(Game.quests.filter(func(q): return q.id == "s_signal")[0].spots[0]) in names, "at other places (%s)" % [names])
	for id in ["w_quiet", "i_counter", "t_doors", "t_haul", "s_silent"]:
		_check(Game.complete_quest(id), "%s handed in" % id)
	AutoTest.log_msg("PASS" if bad == 0 else "FAILED: %d" % bad)
	AutoTest.finish(0 if bad == 0 else 1)
