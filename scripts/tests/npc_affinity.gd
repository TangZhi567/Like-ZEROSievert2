extends "res://scripts/tests/hub_pause.gd"
## Use a throwaway profile. Never change the save used by a player.


func _option(d: Dialog, prefix: String) -> int:
	for i in d.options.size():
		if d.options[i][0].begins_with(prefix):
			return i
	return -1


func _social(r: Raid) -> void:
	for id in Game.NPCS:
		var found := 0
		for i in range(1, 15):
			Game.day = i
			var before := Game.npc_affinity(id)
			var words := Game.npc_greeting(id)
			if Game.npc_affinity(id) > before:
				found += 1
				_check(words.contains(Game.Neighbors.WEEK[id][1]), "calendar line " + id)
			Game.npc_greeting(id)
		_check(found == 2 and Game.npc_affinity(id) == 8, "weekly only and no farming " + id)
		var gift := Game.npc_gift_item(id)
		Game.stash.add(gift, 2)
		var n := Game.count_owned(gift)
		_check(not Game.npc_gift(id, "knife") and Game.count_owned(gift) == n, "unwanted gift " + id)
		r.hud.hub_interact({"kind":id})
		await AutoTest.frames(3)
		var d: Dialog = r.hud.inv_ui
		var public_text := d.body + str(d.options.map(func(o): return o[0]))
		_check(not public_text.contains("好感") and not public_text.contains("闲聊") and not public_text.contains("/100"), "no meter " + id)
		if id == "guard":
			await AutoTest.shot("guard")
		var opt := _option(d, "赠送")
		_check(opt >= 0, "can offer " + id)
		d.choose(opt)
		await AutoTest.frames(3)
		_check(Game.npc_affinity(id) == 13 and Game.count_owned(gift) == n - 1 and d.body == Game.Neighbors.LINES[id].gift, "gift and reaction " + id)
		if id == "mechanic":
			await AutoTest.shot("gift")
		_check(not Game.npc_gift(id) and Game.count_owned(gift) == n - 1, "one gift per day " + id)
		d.close()
		await AutoTest.frames(3)
	_check(Game.load_game() and Game.npc_affinity("hunter") == 13 and not Game.npc_gift("hunter"), "gift persists")
	Game.day += 1
	_check(Game.npc_gift("hunter"), "new day gift")
	Game.npc_raise_affinity("hunter", 82)
	Game.npc_raise_affinity("guard", 96)
	_check(Game.npc_tier("hunter") == 4 and Game.npc_affinity("guard") == 100, "bounded")
	r.hud.hub_interact({"kind":"guard"})
	await AutoTest.frames(4)
	var guard: Dialog = r.hud.inv_ui
	_check(_option(guard, "悬赏板") == 0 and _option(guard, "请求随行") >= 0 and _option(guard, "请求投放") >= 0 and _option(guard, "领取专属") >= 0, "all guard choices available")
	await AutoTest.shot("friend")
	guard.close()
	await AutoTest.frames(3)
	_check(Game.npc_request("hunter", "support") and Game.npc_request("guard", "drop") and not Game.npc_request("guard", "support"), "aid cannot overwrite a promise")
	Game.stash = Inventory.new(16, 16)
	_check(Game.claim_npc_reward("hunter") and not Game.claim_npc_reward("hunter"), "unique gear once")


func _tasks(r: Raid) -> void:
	Game.new_game()
	# Cancelling a side job is only offered in a safe zone, so open the screens in camp.
	Main.next = "hub"
	Game.change_scene("res://scenes/main.tscn")
	if Game.entering:
		await Game.entered
	await AutoTest.frames(4)
	r = _raid()
	var id := "w_mechanic_parts"
	var giver := "mechanic"
	Game.accept_quest("m_listen")
	_check(not Game.abandon_quest("m_listen") and Game.quest_active("m_listen"), "main protected")
	r.hud.open_quests(giver)
	await AutoTest.frames(3)
	var ui: QuestUI = r.hud.inv_ui
	ui.collect(id)
	await _key(KEY_E)
	_check(Game.quest_active(id), "accepted")
	await _key(KEY_X)
	await AutoTest.shot("cancel")
	await _key(KEY_ESCAPE)
	_check(Game.quest_active(id) and Game.npc_affinity(giver) == 0, "escape keeps job")
	await _key(KEY_X)
	await _key(KEY_Y)
	_check(not Game.quest_active(id) and Game.npc_affinity(giver) == -3 and not Game.abandon_quest(id), "small penalty, applied once")
	ui.close()
	await AutoTest.frames(3)
	_check(Game.load_game() and Game.npc_affinity(giver) == -3 and not Game.quest_active(id), "negative and cancellation persisted")
	r.hud.hub_interact({"kind":giver})
	await AutoTest.frames(4)
	_check(r.hud.inv_ui.body.contains("车架上的螺丝"), "remembers the job")
	await AutoTest.shot("cancel_reply")
	r.hud.inv_ui.close()
	await AutoTest.frames(3)
	Game.accept_quest(id)
	Game.npc_raise_affinity(giver, 16)
	Game.stash.add("scrap", 8)
	var old := Game.stash.count("scrap")
	r.hud.open_quests(giver)
	await AutoTest.frames(3)
	ui = r.hud.inv_ui
	ui.collect(id)
	await _key(KEY_E)
	_check(Game.npc_affinity(giver) == 25 and Game.stash.count("scrap") == old - 6, "turn-in includes newly earned bonus")
	_check(ui.talk.contains("废金属 ×2") and ui.talk.contains(Game.Neighbors.EXTRA[giver]) and not ui.talk.contains("好感"), "extra goods, no meter")
	await AutoTest.shot("bonus")
	ui.close()
	await AutoTest.frames(3)
	_check(not Game.complete_quest(id) and Game.npc_affinity(giver) == 25, "no double payment")
	Game.accept_quest("w_hunter_patrol")
	r.hud.open_quests()
	await AutoTest.frames(3)
	ui = r.hud.inv_ui
	ui.collect("w_hunter_patrol")
	await _key(KEY_X)
	await _key(KEY_Y)
	_check(Game.npc_affinity("hunter") == -3 and not Game.quest_active("w_hunter_patrol"), "journal cancel in camp")
	ui.close()
	await AutoTest.frames(3)


func _loss() -> void:
	Game.new_game()
	Game.accept_quest("m_listen")
	Game.accept_quest("i_medic_supplies")
	Game.accept_quest("w_hunter_patrol")
	Game.raid_seed = 1037
	Main.next = "raid"
	Game.change_scene("res://scenes/main.tscn")
	if Game.entering:
		await Game.entered
	await AutoTest.frames(4)
	var r := _raid()
	_check(r.story.interrupted_job() == "", "unrelated casualties exempt")
	r.hud.open_quests()
	await AutoTest.frames(3)
	var ui: QuestUI = r.hud.inv_ui
	ui.collect("w_hunter_patrol")
	await _key(KEY_X)
	_check(ui.cancelling.is_empty(), "cannot cancel out of an attempt in combat")
	ui.close()
	await AutoTest.frames(3)
	Game.pockets.add("medkit")
	_check(r.story.interrupted_job() == "i_medic_supplies", "newly gathered delivery would be lost")
	r.story._hold("tap", "录音", 30.0, {"id":"relay_tap", "pos":r.player.global_position}, 80.0)
	_check(r.story.interrupted_job() == "m_listen", "interrupted defence takes priority")
	r.player.die(null)
	await AutoTest.frames(3)
	_check(Game.npc_affinity("scientist") == -22 and Game.quest_active("m_listen"), "failed job hurts, retry remains open")
	_check(Game.npc_affinity("hunter") == 0 and Game.npc_affinity("medic") == 0, "one officer, no collateral")
	_check(not Game.fail_attempt("m_listen"), "no repeat penalty for same step")
	_check(Game.load_game() and Game.npc_affinity("scientist") == -22 and not Game.fail_attempt("m_listen"), "failure persisted")
	Main.next = "hub"
	Game.change_scene("res://scenes/main.tscn")
	if Game.entering:
		await Game.entered
	await AutoTest.frames(3)
	r = _raid()
	r.hud.hub_interact({"kind":"scientist"})
	await AutoTest.frames(4)
	var d: Dialog = r.hud.inv_ui
	_check(d.body.contains("监听") and d.body.split("\n")[0] in Game.Neighbors.LINES.scientist.bitter and _option(d, "任务") >= 0, "biting reply, service still available")
	await AutoTest.shot("failed_job")
	d.close()
	await AutoTest.frames(3)
	Game.npc_raise_affinity("scientist", -100)
	_check(Game.npc_tier("scientist") == 0 and Game.npc_affinity("scientist") == -50, "negative bound")


func run() -> void:
	Game.save_path = AutoTest.shot_dir.path_join("neighbors_test.json")
	await AutoTest.frames(8)
	var r := _raid()
	await _social(r)
	await _tasks(r)
	await _loss()
	AutoTest.finish(1 if failed else 0)
