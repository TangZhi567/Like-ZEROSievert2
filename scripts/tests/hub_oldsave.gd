extends Node
## A save from before the story and the town (tests/old_save.json: no flags, region, contracts, play time) still loads,
## and the camp, the quest screen, the trader and a raid work with it.

var bad := 0


func _check(ok: bool, what: String) -> void:
	AutoTest.log_msg(("ok   " if ok else "FAIL ") + what)
	if not ok:
		bad += 1


func _raid() -> Raid:
	for c in get_tree().current_scene.get_children():
		if c is Raid:
			return c
	return null


func run() -> void:
	_check(Game.load_game("res://scripts/tests/old_save.json"), "the old save loads")
	_check(not Game.hints.get("beginner", false), "returning players can opt into the guide")
	_check(Game.money == 23400 and Game.day == 4 and Game.level == 2, "money, day and level")
	_check(Game.stash.count("water") == 3 and Game.gear.w0.id == "kr7" and Game.gear.w0.data.mods.optic == "opt_rd", "stash and gear")
	_check(Game.flags.is_empty() and Game.raid_region == "forest" and not Regions.unlocked("town"), "the story starts at its beginning")
	_check(Game.contracts.size() == 3, "the board has three jobs")
	_check(Game.quest_progress("w_raiders") == "2/3" and Game.quest_state("w_supply") == "done", "old quests keep their progress")
	Main.next = "hub"
	Game.change_scene("res://scenes/main.tscn")
	await AutoTest.seconds(1.0)
	var r := _raid()
	r.hud.open_quests("")
	await AutoTest.seconds(0.2)
	await AutoTest.shot("journal")
	r.hud.inv_ui.close()
	await AutoTest.seconds(0.1)
	r.hud.open_quests("trader")
	await AutoTest.seconds(0.2)
	_check(r.hud.inv_ui is QuestUI and r.hud.inv_ui.rows.size() >= 2, "the trader's list")
	r.hud.inv_ui.close()
	await AutoTest.seconds(0.1)
	Game.quest_event("kill", "raider_a")
	_check(Game.complete_quest("w_raiders"), "an old quest can be finished")
	_check(Story.line() != "", "the next story step: %s" % Story.line())
	Game.raid_seed = 1037
	Main.next = "raid"
	Game.change_scene("res://scenes/main.tscn")
	await AutoTest.seconds(1.2)
	r = _raid()
	_check(r != null and not r.is_hub() and r.map.region == "forest", "a raid starts")
	await AutoTest.shot("raid")
	r._finish_raid(true)
	_check(Game.day == 5 and Game.contracts.size() >= 3, "and ends")
	AutoTest.log_msg("PASS" if bad == 0 else "FAILED: %d" % bad)
	AutoTest.finish(0 if bad == 0 else 1)
