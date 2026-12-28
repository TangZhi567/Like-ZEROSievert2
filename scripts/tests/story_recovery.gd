extends Node

var failed := false

func check(value: bool, message: String) -> void:
	failed = failed or not value
	AutoTest.log_msg(("ok " if value else "FAIL ") + message)

func run() -> void:
	Game.new_game()
	check(not Game.replace_access_card(), "no early access")
	Game.accept_quest("m_listen")
	check(Game.escort_count("forest") == 0, "solo tutorial start")
	Game.record_route("forest",Game.route_key("forest"),false)
	check(Game.escort_count("forest") == 1, "guide available after tutorial setback")
	Game.new_game()
	Game.quests_done = ["m_listen","m_route"]
	Game.rep.wardens = 30
	Game.accept_quest("m_badger")
	var key := Game.route_key("forest")
	check(Game.escort_count("forest") == 1, "one scout for first perimeter attempt")
	Game.record_route("forest",key,false)
	check(Game.escort_count("forest") == 2 and Game.escort_count("town") == 0, "same route only")
	Game.record_route("forest",key,false)
	check(Game.escort_count("forest") == 3, "patrol on repeat failure")
	Game.next_part("m_badger")
	check(Game.escort_count("forest") == 1, "progress resets patrol")
	Game.pockets.add("gate_key")
	Game.next_part("m_badger")
	Game.lose_carried()
	Game.reconcile_story_item()
	check(Game.quest_part("m_badger") == 1, "lost key requires another fight")
	Game.stash.add("gate_key")
	Game.next_part("m_badger")
	Game.lose_carried()
	Game.reconcile_story_item()
	check(Game.quest_part("m_badger") == 2 and not Game.quest_ready("m_badger"), "banked key still requires gate defence")
	Game.new_game()
	Game.quests_done = ["m_listen","m_route","m_badger","m_town","m_records","m_power"]
	Game.accept_quest("m_card")
	var town := MapData.new()
	town.region = "town"
	var officer := {"kind":"tower_officer","group":7,"card":true}
	var other := {"kind":"tower_guard","group":8}
	town.enemies = [officer, other]
	for i in 4:
		town.enemies.append({"kind":"tower_guard","group":7,"index":i})
	for expected in [6,4,3]:
		RaidStory.prepare(town, RandomNumberGenerator.new())
		check(town.enemies.size() == expected and officer in town.enemies and other in town.enemies, "gate roster %d" % expected)
		if expected > 3:
			Game.next_part("m_card")
	Game.new_game()
	Game.quests_done = ["m_listen","m_route","m_badger","m_town","m_records","m_power","m_card"]
	Game.accept_quest("m_server")
	check(InvUI.reserve_target(Items.get_def("bk41")) == 120 and InvUI.reserve_target(Items.get_def("kr7")) == 120, "urban reserve")
	Game.stash.add("lab_card")
	check(not Game.replace_access_card(), "use stored copy")
	Game.stash.take("lab_card",1)
	check(Game.replace_access_card() and not Game.replace_access_card(), "single replacement")
	for it in Game.pockets.items:
		if it.id == "lab_card":
			check(TraderUI.sell_price(it) == 0, "replacement has no resale value")
	Game.lose_carried()
	check(Game.count_owned("lab_card") == 0 and Game.needs_access_card(), "replacement lost on death")
	Game.stash.take("toz12", 1)
	Game.money = 0
	Game.stats.deaths = 2
	Game.rep.wardens = 60
	var mission := Game.route_key("institute")
	Game.record_route("institute",mission,false)
	check(not Game.rifle_relief(), "first setback uses ordinary relief")
	Game.record_route("institute",mission,false)
	check(Game.rifle_relief() and Game.claim_relief(), "repeated institute setback unlocks support")
	check(Game.gear_weapon_id(0) == "kr7" and Game.pockets.count("a_762x39") >= 60, "rifle has matching rounds")
	check(TraderUI.sell_price(Game.gear.w0) == 0 and TraderUI.sell_price(Game.gear.armor) == 0, "issued rifle and vest cannot be cashed out")
	Game.lose_carried()
	check(Game.gear.w0.is_empty() and not Game.claim_relief(), "one kit per death")
	AutoTest.finish(1 if failed else 0)
