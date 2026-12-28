extends Node
## Additional headless checks, --start=none. All progress lives in the test directory.
var bad := false


func check(ok: bool, what: String) -> void:
	bad = bad or not ok
	AutoTest.log_msg(("ok " if ok else "FAIL ") + what)


func run() -> void:
	Game.save_path = AutoTest.shot_dir.path_join("support.json")
	Game.new_game()
	Game.raid_seed = 6192
	for id in Game.NPCS:
		check(not Game.npc_request(id, "drop") and not Game.npc_request(id, "support") and not Game.claim_npc_reward(id), "not promised " + id)
		check(Items.db.has(Game.npc_special_reward(id)), "real gear " + id)
	var job := "w_hunter_patrol"
	Game.accept_quest(job)
	for i in 4:
		Game.quest_event("kill", "hound")
	check(Game.quest_ready(job) and not Game.fail_attempt(job), "completed hunt cannot be treated as a loss")
	Game.npc_raise_affinity("hunter", 38)
	Game.stash = Inventory.new(1, 1)
	Game.stash.add("scrap")
	Game.pockets = Inventory.new(1, 1)
	check(Game.pockets.add("bandage") == 0, "pockets full")
	var balance := Game.money
	check(not Game.complete_quest(job) and Game.money == balance and Game.quest_active(job) and Game.npc_affinity("hunter") == 38, "no lost rewards or change on full storage")
	Game.accept_quest("w_mechanic_parts")
	Game.stash = Inventory.new(1, 1)
	check(Game.stash.add("bandage") == 0, "stash full")
	Game.pockets = Inventory.new(2, 1)
	check(Game.pockets.add("scrap", 8) == 0, "delivery fills both free slots")
	check(Game.complete_quest("w_mechanic_parts") and Game.pockets.count("a_762x39") == 30, "payment uses the pocket freed by a delivery")
	Game.npc_raise_affinity("mechanic", -Game.npc_affinity("mechanic"))
	Game.stash = Inventory.new(16, 12)
	Game.pockets = Inventory.new(5, 2)
	check(Game.complete_quest(job) and Game.npc_request("hunter", "support") and not Game.npc_request("hunter", "drop"), "turn-in unlocks escort")
	Game.npc_raise_affinity("mechanic", 75)
	check(Game.npc_request("mechanic", "drop") and Game.load_game(), "drop promise survives restart")
	for i in 2:
		var r := Raid.new()
		r.mode = "raid"
		add_child(r)
		# The allied roster is rebuilt in Raid._process, not _ready.
		await AutoTest.frames(3)
		var names := r.friends.filter(func(a): return a.get_meta("npc_id", "") == "hunter" and a.escort)
		var crates := r.boxes.filter(func(b): return b.title == "老秦的空投补给")
		check(names.size() == 1 - i and crates.size() == 1 - i, "one sortie only: allies=%d crates=%d" % [names.size(), crates.size()])
		if i == 0 and crates.size() == 1:
			check(crates[0].inv.count("medkit") == 1 and crates[0].inv.count("bandage") == 2, "usable supplies")
		r.queue_free()
		await AutoTest.frames(2)
		check(Game.load_game() and not Game.flags.has("npc_support_next") and not Game.flags.has("npc_drop_next"), "no duplicate on reload")
	AutoTest.finish(1 if bad else 0)
