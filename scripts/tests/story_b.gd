extends Node
## The story's seven steps in the town, the last broadcast with both choices, the ending screen and the way back to camp.

var raid: Raid
var bad := 0


func _check(ok: bool, what: String) -> void:
	AutoTest.log_msg(("ok   " if ok else "FAIL ") + what)
	if not ok:
		bad += 1


func _find_raid() -> void:
	raid = null
	for c in get_tree().current_scene.get_children():
		if c is Raid:
			raid = c


func _raid(seed_: int, tod := "morning", region := "town") -> void:
	Game.raid_region = region
	Game.raid_seed = seed_
	Game.raid_tod = tod
	Game.raid_rain = false
	Game.raid_fog = false
	Main.next = "raid"
	Game.change_scene("res://scenes/main.tscn")
	await AutoTest.seconds(0.9)
	_find_raid()
	raid.events.set_process(false)
	_quiet()


## Nobody disturbs the test except captains.
func _quiet() -> void:
	for e in raid.enemies:
		if is_instance_valid(e) and not e.dead and e.title == "":
			e.process_mode = Node.PROCESS_MODE_DISABLED
	raid.player.max_hp = 90000.0
	raid.player.hp = 90000.0


func _go(p: Vector2) -> void:
	raid.player.global_position = raid.free_pos_near(p)
	raid.player.velocity = Vector2.ZERO
	raid.player.knock = Vector2.ZERO
	await AutoTest.seconds(0.5)


func _accept(id: String) -> void:
	_check(Game.quest_state(id) == "open", "%s is on offer (%s)" % [id, Game.quest_state(id)])
	Game.accept_quest(id)
	AutoTest.to_core(id)


func _deliver(id: String) -> void:
	AutoTest.past(id)
	_check(Game.quest_ready(id), "%s can be handed in" % id)
	Game.complete_quest(id)


func _device(id: String) -> Dictionary:
	for it in raid.interacts:
		if str(it.get("id", "")) == id:
			return it
	return {}


func _beasts() -> int:
	var n := 0
	for e in raid.enemies:
		if is_instance_valid(e) and e is Hound and not e.dead:
			n += 1
	return n


func run() -> void:
	Game.flags["town"] = true
	Game.quests_done = ["m_listen", "m_route", "m_badger"]
	Game.rep.institute = 95
	Game.rep.wardens = 95
	# --- 4: the square; only those who come back can tell
	_accept("m_town")
	await _raid(7001)
	await _go(raid.map.places["square"])
	_check(raid.story.visited.has("square"), "the square has been seen")
	_check(raid.story.line() == "活着回到营地", "the line under the clock says: go home")
	await AutoTest.shot("square")
	raid._finish_raid(false)
	_check(not Game.quest_ready("m_town"), "the dead tell nothing")
	await _raid(7002)
	await _go(raid.map.places["square"])
	raid._finish_raid(true)
	_deliver("m_town")
	# --- 5: three records in the clinic
	_accept("m_records")
	for sd in [7003, 7004]:
		await _raid(sd)
		var n := 0
		for c in raid.map.containers:
			if RaidStory._poi(raid.map, "诊所").has_point(raid.map.cell_of(c.pos)):
				for l in c.loot:
					if l.id == "med_records":
						n += int(l.n)
		_check(n >= 3, "seed %d: %d records in the clinic" % [sd, n])
	Game.stash.add("med_records", 3)
	_deliver("m_records")
	# --- 6: lights
	_accept("m_power")
	await _raid(7005, "night")
	_check(raid.markers.filter(func(m): return m.kind == "story").size() == 3, "three breakers are marked")
	for i in 3:
		var bp: Vector2 = _device("breaker_%d" % i).pos
		await _go(bp)
		raid.player.global_position = bp
		await AutoTest.frames(2)
		raid.try_interact()
		if i == 0:
			_check(not Game.flags.get("power", false), "one breaker is not enough")
	_check(Game.flags.get("power", false), "the town has light")
	await AutoTest.seconds(2.4)
	await AutoTest.shot("power")
	raid._finish_raid(true)
	_deliver("m_power")
	# --- 7: the pass card; the gate wants it
	_accept("m_card")
	await _raid(7006)
	await _go(raid.map.places["gate"] + Vector2(0, 22))
	_check(_device("gate").is_empty(), "the way north is shut for good")
	var off: Raider = null
	for e in raid.enemies:
		for dr in e.get_meta("drops", []):
			if dr[0] == "lab_card":
				off = e
	off.take_hit(9000.0, Vector2.DOWN, raid.player, 3, off.global_position)
	await AutoTest.frames(3)
	_check(raid.boxes[-1].inv.count("lab_card") >= 1, "the officer carried one")
	raid.boxes[-1].inv.take("lab_card", 1)
	Game.pockets.add("lab_card", 1)
	await AutoTest.shot("gatehouse")
	raid._finish_raid(true)
	_check(not Game.flags.get("institute", false), "nobody goes to the institute yet")
	_deliver("m_card")
	_check(Game.stash.count("lab_card") == 2, "two copies")
	_check(Game.flags.get("institute", false), "now there is a way to the institute")
	# --- 8: the server room
	_accept("m_server")
	Game.pockets.add("lab_card", 1)
	await _raid(7007, "morning", "institute")
	var door: Dictionary = _device("gate")
	await _go(raid.map.places["gate"] + Vector2(0, 22))
	raid.ops.use(door)
	_check(raid.ops.opened.has("gate") and Game.pockets.count("lab_card") == 1, "the gate opens and leaves the card")
	await AutoTest.seconds(2.6)
	await AutoTest.shot("gate_open")
	var srv: Dictionary = _device("server")
	raid.ops.use(_device("server_door"))
	_check(raid.ops.opened.has("server_door") and Game.pockets.count("lab_card") == 0, "the inner door keeps the card")
	await _go(srv.pos)
	raid.player.global_position = srv.pos
	await AutoTest.frames(2)
	raid.ops.use(srv)
	_check(raid.story.task.get("kind", "") == "copy", "copying")
	var n0 := raid.enemies.size()
	# The first terminal-defense wave is scheduled at t=4.0 seconds and contains
	# one tower guard. The second wave arrives at t=17.0 seconds.
	await AutoTest.seconds(4.6)
	_check(raid.enemies.size() >= n0 + 1, "guards come for the terminal")
	await AutoTest.shot("copy")
	raid.story.task.t = 27.0
	await AutoTest.seconds(1.4)
	_check(Game.count_owned("lab_data") == 1 or raid.boxes[-1].inv.count("lab_data") == 1, "the disk is in hand")
	if Game.count_owned("lab_data") == 0:
		Game.stash.add("lab_data", 1)
	raid._finish_raid(true)
	_deliver("m_server")
	# --- 9: 白鸦
	_accept("m_crow")
	await _raid(7008, "morning", "institute")
	var crow: Raider = null
	for e in raid.enemies:
		if e.kind == "boss_crow":
			crow = e
	_check(crow != null and crow.global_position.distance_to(raid.map.places["transmitter"]) < 160.0, "白鸦 stands under the tower")
	await _go(crow.global_position + Vector2(-40, 60))
	await AutoTest.seconds(0.8)
	await AutoTest.shot("crow")
	crow.take_hit(9000.0, Vector2.DOWN, raid.player, 3, crow.global_position)
	await AutoTest.frames(3)
	_check(raid.boxes[-1].inv.count("tower_core") == 1, "the main board is on him")
	Game.stash.add("tower_core", 1)
	raid._finish_raid(true)
	_deliver("m_crow")
	# --- 10: the last broadcast, both ways
	_accept("m_final")
	for kind in ["truth", "silence"]:
		await _raid(7009 if kind == "truth" else 7010, "dusk", "institute")
		var tx: Dictionary = _device("transmitter")
		await _go(tx.pos)
		raid.player.global_position = tx.pos
		await AutoTest.frames(2)
		raid.ops.use(tx)
		_check(raid.story.task.get("kind", "") == "broadcast", "%s: warming up" % kind)
		var wave_n0 := raid.enemies.size()
		var wave_b0 := _beasts()
		await AutoTest.seconds(2.6)
		await AutoTest.shot(kind + "_warm")
		_check(_beasts() > wave_b0 or raid.enemies.size() > wave_n0, "they come")
		raid.story.task.t = 88.9
		raid.story.waves.clear()
		await AutoTest.seconds(1.6)
		var d: Dialog = raid.hud.inv_ui
		_check(d != null and d.locked and get_tree().paused, "the choice waits")
		await AutoTest.shot(kind + "_choice")
		d.choose(0 if kind == "truth" else 1)
		await AutoTest.seconds(0.5)
		_check(Story.ending() == kind and "m_final" in Game.quests_done, "ending: %s" % Story.ending())
		_check(not get_tree().paused, "the world goes on")
		if kind == "silence":     # the wardens come in for him
			# the garrison may move again (a frozen man cannot be shot either); those at the tower would have had to
			# fall before anybody could have held out here
			for e in raid.enemies.duplicate():
				if is_instance_valid(e) and not e.dead:
					e.process_mode = Node.PROCESS_MODE_INHERIT
					if e.team == 3 and e.global_position.distance_to(raid.player.global_position) < 330.0:
						e.die(null)
			var near := 9999.0
			for i in 40:
				await AutoTest.seconds(0.4)
				near = 9999.0
				for w in raid.story.escort:
					if is_instance_valid(w) and not w.dead:
						near = minf(near, w.global_position.distance_to(raid.player.global_position))
				if near < 80.0:
					break
			for w in raid.story.escort:
				if is_instance_valid(w):
					var tg = w.target
					AutoTest.log_msg("escort: hp %d of %d, state %d, %d px from the player, %d from the truck, fights %s" % [w.hp, w.max_hp, w.state,
						w.global_position.distance_to(raid.player.global_position), w.global_position.distance_to(raid.extracts[-1].pos),
						"%s %d px away, %d from the player" % [tg.kind, tg.global_position.distance_to(w.global_position), tg.global_position.distance_to(raid.player.global_position)] if is_instance_valid(tg) else "nobody"])
			_check(near < 80.0, "wardens have come for the player (%d px)" % int(near))
			await AutoTest.seconds(0.8)
			await AutoTest.shot("escort")
		var out := false
		for e in raid.extracts:
			if e.name == "老葛的卡车":
				out = true
				await _go(e.pos + Vector2(-70, 0))
		_check(out, "a lift home")
		await AutoTest.seconds(1.4)
		await AutoTest.shot(kind + "_after")
		await AutoTest.seconds(3.0)
		if kind == "silence":
			_check(_beasts() == 0, "nothing walks any more (%d)" % _beasts())
		await AutoTest.shot(kind + "_truck")
		raid._finish_raid(true)
		Game.flags.erase("ending_seen")
		Main.next = "hub"
		Game.change_scene("res://scenes/main.tscn")
		await AutoTest.seconds(1.0)
		var el: Control = null
		for c in get_tree().current_scene.get_children():
			if c is CanvasLayer and c.get_child_count() > 0 and c.get_child(0).has_method("advance"):
				el = c.get_child(0)
		_check(el != null and el.kind == kind, "the ending plays")
		el.t = 40.0
		await AutoTest.frames(3)
		await AutoTest.shot(kind + "_text")
		el.advance()
		await AutoTest.seconds(0.2)
		el.t = 5.0
		await AutoTest.frames(3)
		await AutoTest.shot(kind + "_stats")
		if kind == "truth":       # once more for the other choice
			Game.flags.erase("ending")
			Game.quests_done.erase("m_final")
			Game.accept_quest("m_final")
			AutoTest.to_core("m_final")
		else:
			el.advance()
			await AutoTest.seconds(1.0)
			_find_raid()
			_check(raid != null and raid.is_hub() and not raid.title_mode and Game.flags.get("ending_seen", false), "back in camp, free to go on")
			await AutoTest.shot("after")
	AutoTest.log_msg("PASS" if bad == 0 else "FAILED: %d" % bad)
	AutoTest.finish(0 if bad == 0 else 1)
