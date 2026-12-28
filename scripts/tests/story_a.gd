extends Node
## The story's first three steps (forest) through the real screens: quest UI, relay tap, route map, captain 灰獾; the town
## opens and can be chosen at the gate. Plus the guard's notice board and a save / load round trip.

var raid: Raid
var bad := 0


func _check(ok: bool, what: String) -> void:
	AutoTest.log_msg(("ok   " if ok else "FAIL ") + what)
	if not ok:
		bad += 1


func _find_raid() -> void:
	for c in get_tree().current_scene.get_children():
		if c is Raid:
			raid = c


func _raid(region: String, seed_: int) -> void:
	Game.raid_region = region
	Game.raid_seed = seed_
	Game.raid_tod = "morning"
	Game.raid_rain = false
	Game.raid_fog = false
	Main.next = "raid"
	Game.change_scene("res://scenes/main.tscn")
	await AutoTest.seconds(0.8)
	_find_raid()
	raid.events.set_process(false)


func _hub() -> void:
	Main.next = "hub"
	Game.change_scene("res://scenes/main.tscn")
	await AutoTest.seconds(0.6)
	_find_raid()


func _quiet() -> void:
	for e in raid.enemies:
		if is_instance_valid(e) and not e.dead and e.title == "":
			e.process_mode = Node.PROCESS_MODE_DISABLED
			e.position = Vector2(40, 40)


func _take(giver: String, id: String) -> void:
	raid.hud.open_quests(giver)
	await AutoTest.frames(3)
	var ui: QuestUI = raid.hud.inv_ui
	_check(ui.current().get("id", "") == id, "%s's first row is %s (%s)" % [giver, id, ui.current().get("id", "-")])
	await AutoTest.shot("take_" + id)
	ui.primary()
	await AutoTest.frames(2)
	_check(Game.quest_active(id), "%s taken" % id)
	ui.close()
	await AutoTest.frames(2)


func _hand_in(giver: String, id: String) -> void:
	raid.hud.open_quests(giver)
	await AutoTest.frames(3)
	var ui: QuestUI = raid.hud.inv_ui
	_check(Game.quest_ready(id), "%s can be handed in" % id)
	ui.primary()
	await AutoTest.frames(3)
	_check(id in Game.quests_done, "%s handed in" % id)
	_check(ui.talk != "", "%s has something to say" % giver)
	await AutoTest.shot("said_" + id)
	ui.primary()
	ui.close()
	await AutoTest.frames(2)


func run() -> void:
	await AutoTest.seconds(0.6)
	_find_raid()
	# The opening assignment must work at starting reputation.
	_check(Game.quest_state("m_listen") == "open", "the first assignment needs no reputation")
	_check(raid.hud._nav_marks().any(func(m): return m.kind == "story" and m.label == "林博士"), "camp marks the scientist")
	raid.hud.open_quests("scientist")
	await AutoTest.frames(3)
	await AutoTest.shot("first_assignment")
	raid.hud.inv_ui.close()
	raid.hud.big_map = true
	Game.rep.wardens = 30
	await AutoTest.seconds(0.6)
	await AutoTest.shot("camp_mark")
	raid.hud.big_map = false
	await _take("scientist", "m_listen")
	_check(raid.hud._nav_marks().any(func(m): return m.kind == "story" and m.label.contains("第四林场")), "camp marks the forest exit")
	_check("relay" in Story.must() and "cabin" in Story.must(), "the next forest map must have the relay station and the cabin (%s)" % [Story.must()])
	AutoTest.to_core("m_listen")
	# --- 1: the tap
	await _raid("forest", 5123)
	_check(raid.map.places.has("relay_tap"), "there is a cabinet to tap")
	_quiet()
	raid.player.global_position = raid.free_pos_near(raid.map.places["relay_tap"] + Vector2(0, 20))
	await AutoTest.seconds(0.5)
	_check(not raid.nearest_interact().is_empty(), "it can be worked")
	raid.try_interact()
	await AutoTest.seconds(1.5)
	await AutoTest.shot("tap")
	await AutoTest.seconds(5.5)
	_check(Game.quest_part("m_listen") == Quests.core(Quests.get_def("m_listen")) + 1 and not Game.quest_ready("m_listen"), "the tap is on the line, the recording comes next")
	await AutoTest.shot("tap_done")
	AutoTest.past("m_listen")
	raid._finish_raid(true)
	await _hub()
	await _hand_in("scientist", "m_listen")
	# --- 2: the route map
	await _take("trader", "m_route")
	AutoTest.to_core("m_route")
	for sd in [5124, 5125, 5126]:
		await _raid("forest", sd)
		_check(raid.map.places.has("route_map"), "seed %d: the map lies in the railyard hut" % sd)
	_quiet()
	var got := false
	for b in raid.boxes:
		if b.inv.count("route_map") > 0:
			raid.player.global_position = raid.free_pos_near(b.global_position + Vector2(0, 16))
			got = true
			b.inv.take("route_map", 1)
			Game.pockets.add("route_map", 1)
	_check(got, "a container holds it")
	await AutoTest.seconds(0.4)
	await AutoTest.shot("route")
	raid._finish_raid(true)
	await _hub()
	AutoTest.past("m_route")
	await _hand_in("trader", "m_route")
	# --- 3: the captain
	await _take("trader", "m_badger")
	AutoTest.to_core("m_badger")
	for sd in [5127, 5128, 5129]:
		await _raid("forest", sd)
		var boss: Raider = null
		var men := 0
		for e in raid.enemies:
			if e.kind == "boss_badger":
				boss = e
			elif e.kind == "deserter" and e.get("group") == 900:
				men += 1
		# After the two perimeter posts are cleared, the live story deliberately
		# leaves one ordinary guard with 灰獾. This is the intended chapter-three
		# difficulty and matches the player-facing route guide.
		_check(boss != null and men == 1 and raid.map.places.has("badger"), "seed %d: 灰獾 holds the checkpoint with %d man" % [sd, men])
		if boss and sd == 5129:
			_quiet()
			raid.player.max_hp = 90000.0
			raid.player.hp = 90000.0
			raid.player.global_position = raid.free_pos_near(boss.global_position + Vector2(90, 40))
			await AutoTest.seconds(1.2)
			await AutoTest.shot("badger")
			boss.take_hit(9000.0, Vector2.LEFT, raid.player, 3, boss.global_position)
			await AutoTest.seconds(0.6)
			var bx: LootBox = raid.boxes[-1]
			_check(bx.inv.count("gate_key") == 1, "the key is on him")
			bx.inv.take("gate_key", 1)
			Game.pockets.add("gate_key", 1)
			raid.player.max_hp = 100.0
			raid.player.hp = 100.0
	raid._finish_raid(true)
	await _hub()
	_check(not Regions.unlocked("town"), "the tunnel is still shut")
	AutoTest.past("m_badger")
	await _hand_in("trader", "m_badger")
	_check(Regions.unlocked("town"), "the tunnel is open")
	raid.hud._deploy_dialog()
	await AutoTest.frames(3)
	await AutoTest.shot("deploy")
	var d: Dialog = raid.hud.inv_ui
	_check(str(d.options[1][0]).contains("白塔镇"), "the gate offers the town")
	d.choose(1)
	await AutoTest.frames(4)
	_check(Game.raid_region == "town", "going to the town")
	raid.hud.inv_ui.close()
	await AutoTest.frames(2)
	# --- the notice board
	_check(Game.contracts.size() == 3, "three contracts on the board")
	raid.hud.open_quests("guard")
	await AutoTest.frames(3)
	await AutoTest.shot("contracts")
	var ui: QuestUI = raid.hud.inv_ui
	ui.primary()
	var cid: String = ""
	for c in Game.contracts:
		if Game.quest_active(c.id):
			cid = c.id
	_check(cid != "", "a contract was taken")
	ui.close()
	await AutoTest.frames(2)
	Game.next_day()
	_check(Game.contracts.size() == 3 and not Quests.get_def(cid).is_empty(), "a taken contract survives the night")
	# --- save and load (JSON turns whole numbers into floats)
	var c0 := Quests.get_def(cid).duplicate(true)
	var d0 := JSON.stringify({"contracts": Game.contracts, "quests": Game.quests, "flags": Game.flags})
	var d1: Dictionary = JSON.parse_string(d0)
	Game.contracts = d1.contracts
	for c in Game.contracts:
		c.count = int(c.count)
	_check(int(Quests.get_def(cid).count) == int(c0.count) and d1.flags.town == true, "contracts and flags survive the save file")
	raid.hud.open_quests()
	await AutoTest.frames(3)
	await AutoTest.shot("journal")
	raid.hud.inv_ui.close()
	AutoTest.log_msg("PASS" if bad == 0 else "FAILED: %d" % bad)
	AutoTest.finish(0 if bad == 0 else 1)
