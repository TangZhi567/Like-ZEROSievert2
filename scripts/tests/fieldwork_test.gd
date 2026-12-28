extends Node
var failed := false

func check(ok: bool, label: String) -> void:
	if not ok:
		failed = true
	AutoTest.log_msg(("ok " if ok else "FAIL ") + label)


func run() -> void:
	var original := Game.save_path
	Game.save_path = "user://fieldwork_test_%d.json" % Time.get_ticks_usec()
	check(Game.load_game("res://scripts/tests/old_save.json") and Raid.Fieldwork.points("forest") == 0, "legacy save")
	Game.new_game()
	Base.track("workbench")
	check(Base.material_note("scrap").ends_with("4/4") and Base.material_note("tools").is_empty(), "tracked material quantities")
	Game.raid_seed = 6192
	var r := Raid.new()
	add_child(r)
	var ui := InvUI.new()
	ui.raid = r
	for i in 3:
		ui.other_box = r.boxes[i]
		ui._mark_searched()
		ui._mark_searched()
		check(r.fieldwork.progress.search == i + 1, "one search per box")
	ui.free()
	var f := r.fieldwork
	var ps := [{"rect": Rect2i(1,1,3,3)}, {"rect": Rect2i(5,5,3,3)}]
	check(not f.visit(ps, Vector2i(1,1)) and not f.visit(ps, Vector2i(2,2)) and f.visit(ps, Vector2i(7,7)), "distinct sites")
	for i in 3:
		r.field_action("combat")
	var w := r.player.weapon
	w.ammo = 0
	check(r.player.start_reload(5) and is_equal_approx(w.reload_total,w.def.reload * 0.88), "player reload")
	check(f.earned() == 3, "three disciplines")
	var initial := r.player.hp
	r.player.take_hit(1.0, Vector2.RIGHT, null, 0, r.player.global_position)
	check(r.player.hp == initial - 1.0, "active raid damage unchanged")
	var earned_before := r.xp_raid
	r._finish_raid(true)
	var hp_at_exit := r.player.hp
	r.player.take_hit(10.0,Vector2.RIGHT,null,0,r.player.global_position)
	check(r.player.hp == hp_at_exit and not r.player.is_processing() and not r.player.is_physics_processing(), "no damage or survival ticks during debrief")
	check(Game.last_result.xp == earned_before + 120 + int(maxi(0, Game.last_result.value) / 250), "extraction XP in summary")
	check(Game.rep.wardens == 4 and Raid.Fieldwork.points("forest") == 3 and f.settle("forest", true) == "", "extract once")
	r.free()
	Game.new_game()
	check(Game.load_game() and Raid.Fieldwork.points("forest") == 3 and Game.rep.wardens == 4, "saved points")
	check(Base.plan() == "workbench" and Base.build("workbench") and Base.plan().is_empty(), "plan persists then clears on build")
	Base.track("radio")
	check(not Base.build("radio") and Base.plan() == "radio", "unmet requirements keep plan")
	Base.track("")
	check(Base.plan().is_empty(), "cancel plan")
	for n in 5:
		f = Raid.Fieldwork.new()
		check(f.earned() == 0, "reset local bonuses")
		for k in f.TRACKS:
			for i in 6:
				f.advance(k)
		f.settle("forest", n != 0)
		if n == 0:
			check(Game.rep.wardens == 4 and Raid.Fieldwork.points("forest") == 3, "no death reward")
	check(Game.rep.wardens == 18 and Raid.Fieldwork.points("forest") == 9 and Raid.Fieldwork.points("town") == 0, "cap and region isolation")
	Game.new_game()
	Game.quests_done = ["m_listen"]
	Game.accept_quest("m_route")
	Game.next_part("m_route")
	Game.pockets.add("route_map",1)
	Game.next_part("m_route")
	Game.next_part("m_route")
	check(Game.quest_ready("m_route"), "map and verification ready")
	Game.lose_carried()
	Game.reconcile_story_item()
	check(Game.quest_goal("m_route").begins_with("岔道已核对"), "retained objective shown on retry")
	check(Story.targets("forest") == ["货运站"] and not Game.quest_ready("m_route"), "return to missing item before map generation")
	Game.pockets.add("route_map",1)
	Game.next_part("m_route")
	check(Game.quest_ready("m_route"), "verification survives item loss")
	Game.new_game()
	Game.quests_done = ["m_listen", "m_route"]
	Game.rep.wardens = 24
	Game.stash.add("water", 2)
	Game.contracts = []
	check(Story.rep_job(Story.step()).get("id") == "w_supply", "recommend held supplies")
	Game.accept_quest("w_supply")
	check(Story.rep_job(Story.step()).get("id") == "w_supply", "recommend ready hand-in")
	Game.rep.wardens = 30
	check(Story.rep_job(Story.step()).is_empty(), "no advice after gate opens")
	check(not Game.claim_service_award("vest_light"), "needs field experience")
	Game.flags.field_forest = 5
	Game.rep.wardens = 29
	check(not Game.claim_service_award("vest_light"), "needs reputation")
	Game.rep.wardens = 30
	Game.stash = Inventory.new(2, 2)
	check(not Game.claim_service_award("vest_light") and Game.service_award().ready, "full stash preserves award")
	Game.stash = Inventory.new(10, 14)
	check(not Game.claim_service_award("kr7") and Game.claim_service_award("vest_light"), "ordered awards")
	check(Game.load_game(Game.save_path) and not Game.claim_service_award("vest_light") and Game.stash.count("vest_light") == 1, "vest once across reload")
	Game.stash = Inventory.new(4, 2)
	check(not Game.claim_service_award("kr7") and Game.stash.items.is_empty(), "no partial rifle without ammo")
	Game.stash = Inventory.new(10, 14)
	check(Game.claim_service_award("kr7") and Game.stash.count("a_762x39") == 60 and Game.stash.count("kr7") == 1, "rifle plus reserve")
	Game.lose_carried()
	check(Game.service_award().is_empty() and not Game.claim_service_award("kr7"), "death cannot reset award")
	DirAccess.remove_absolute(Game.save_path)
	Game.save_path = original
	AutoTest.finish(1 if failed else 0)
