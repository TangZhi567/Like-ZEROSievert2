extends Node

var failures := 0

func check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
	AutoTest.log_msg(("ok " if ok else "FAIL ") + label)

func run() -> void:
	var original := Game.save_path
	Game.save_path = "user://post_supply_test_%d.json" % Time.get_ticks_usec()
	Game.new_game()
	Game.quests_done = ["m_listen","m_route"]
	Game.accept_quest("m_badger")
	check(Game.post_supply().is_empty() and not Game.claim_post_supply(1), "no early issue")
	Game.part_step("m_badger","锯木厂")
	Game.lose_carried()
	Game.stash = Inventory.new(1,1)
	check(not Game.claim_post_supply(1) and Game.stash.items.is_empty(), "no partial supply")
	Game.stash = Inventory.new(10,14)
	Game.base.workbench = 1
	Game.base.medbay = 1
	Game.save_game()
	check(Game.load_game(Game.save_path) and Game.post_supply().stage == 1, "death and reload keep offer")
	var hub := Raid.new()
	hub.mode = "hub"
	add_child(hub)
	hub.hud._guard_dialog()
	await AutoTest.frames(3)
	var d: Dialog = hub.hud.inv_ui
	var idx := d.options.find_custom(func(o): return str(o[0]).begins_with("岗哨补给"))
	check(idx >= 0, "guard offers supply")
	if idx >= 0:
		d.choose(idx)
	await AutoTest.frames(3)
	check(Game.stash.count("scrap")==3 and Game.stash.count("cloth")==3 and Game.stash.count("medkit")==2, "bench and clinic bonuses")
	hub.free()
	check(Game.load_game(Game.save_path) and not Game.claim_post_supply(1) and Game.post_supply().is_empty(), "no repeated issue")
	Game.part_step("m_badger","哨站")
	Game.base.clear()
	check(Game.quest_part("m_badger")==1 and Game.claim_post_supply(2), "second post starts boss phase")
	check(Game.stash.count("vest_light")==1 and Game.stash.count("bandage")==2 and Game.stash.count("medkit")==2, "second grant without facilities")
	check(Game.stash.count("water")==2 and Game.stash.count("crackers")==2 and Game.stash.count("a_9x18")==60,"two rations and one reserve")
	Game.lose_carried()
	check(not Game.claim_post_supply(2), "death never reissues")
	Game.new_game()
	Game.quests_done = ["m_listen","m_route","m_badger"]
	check(not Game.claim_post_supply(2) and Game.claim_post_supply(1) and Game.claim_post_supply(2), "legacy campaign in order")
	DirAccess.remove_absolute(Game.save_path)
	DirAccess.remove_absolute(Game.backup_path())
	Game.save_path = original
	AutoTest.finish(1 if failures else 0)
