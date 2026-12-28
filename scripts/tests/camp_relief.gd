extends Node

var failed := false

func check(ok: bool, label: String) -> void:
	if not ok:
		failed = true
	AutoTest.log_msg(("ok " if ok else "FAIL ") + label)

func run() -> void:
	Game.rep.wardens = 95
	Game.raid_fog = true
	Game.last_result = {"success": true}
	Game.new_game()
	check(Game.rep.wardens == 0 and not Game.raid_fog and Game.last_result.is_empty(), "fresh campaign reset")
	Game.accept_quest("m_route")
	check(InvUI.task_notes("route_map") == ["留用 · 旧铁路线"] and InvUI.task_notes("cloth").is_empty(), "quest sale hint")
	Game.new_game()
	check(not Game.claim_relief(), "no relief on fresh start")
	Game.stats.deaths = 1
	Game.lose_carried()
	Game.money = 0
	check(not Game.claim_relief(), "use stored gun first")
	Game.stash.take("toz12",1)
	Game.money = TraderUI.buy_price("pm9")
	check(Game.can_claim_relief(), "empty pistol alone is not a loadout")
	Game.stash.add("a_9x18", 8)
	check(not Game.can_claim_relief(), "stored ammunition makes pistol usable")
	Game.stash.take("a_9x18", 8)
	Game.money += TraderUI.buy_price("a_9x18")
	check(not Game.claim_relief(), "can afford pistol and ammunition")
	Game.money = 2260
	Game.pockets = Inventory.new(1,1)
	check(not Game.claim_relief() and Game.pockets.items.is_empty(), "no partial grant")
	Game.pockets = Inventory.new(5,2)
	check(Game.claim_relief() and Game.gear.w0.data.ammo == 35 and Game.pockets.count("a_9x18") == 60, "loaded relief gun")
	check(TraderUI.sell_price(Game.gear.w0) == 0, "no gun resale")
	check(Game.pockets.count("medkit") == 0, "use existing stored medical supplies first")
	Game.stash.take("medkit", 1)
	Game.lose_carried()
	check(not Game.claim_relief(), "one claim per death")
	Game.stats.deaths += 1
	check(Game.claim_relief(), "eligible after next death")
	var kit: Dictionary = Game.pockets.items.filter(func(it): return it.id == "medkit").front()
	check(kit.data.uses == 1 and TraderUI.sell_price(kit) == 0, "no resale of one-use emergency treatment")
	Game.hp = 20.0
	Game.apply_consumable(kit, Game.pockets, null)
	check(Game.hp == 80 and Game.pockets.count("medkit") == 0, "single use")
	Game.new_game()
	Game.quests_done = ["m_listen","m_route"]
	Game.accept_quest("m_badger")
	Game.lose_carried()
	Game.stash = Inventory.new(10,14)
	Game.stats.deaths = 2
	Game.money = 300
	Game.flags.field_forest = 5
	Game.rep.wardens = 30
	var step := Game.route_key("forest")
	Game.record_route("forest",step,false)
	check(not Game.worn_vest_available(), "only one setback")
	Game.record_route("forest",step,false)
	Game.flags.field_forest = 4
	check(not Game.worn_vest_available(), "field rank required")
	Game.flags.field_forest = 5
	Game.stash.add("vest_light",1)
	check(not Game.worn_vest_available(), "use stored vest first")
	Game.stash.take("vest_light",1)
	check(Game.worn_vest_available() and Game.claim_relief(), "veteran hardship relief")
	check(Game.gear.armor.data.durability == 20 and TraderUI.sell_price(Game.gear.armor)==0, "worn vest cannot be sold")
	Game.lose_carried()
	check(Game.gear.armor.is_empty() and not Game.claim_relief(), "relief vest lost like normal armor")
	Game.new_game()
	Game.accept_quest("m_listen")
	for part in 3:
		var m := LevelLoad.raid("forest",6192,Story.must())
		RaidStory.prepare(m,RandomNumberGenerator.new())
		check(m.enemies.filter(func(e): return e.get("sentry", false)).size() == 1,"single relay sentry")
		var targets := []
		for poi in m.pois:
			if poi.name == "木屋":
				targets.append(m.cell_center(poi.rect.get_center()))
		if part > 0:
			targets = [m.places.relay_tap]
		var nearest := INF
		for target in targets:
			nearest = minf(nearest,m.player_spawn.distance_to(target)/MapData.CELL)
		AutoTest.log_msg("part %d distance %.1f m" % [part,nearest])
		check(nearest > 25 and nearest <= 105, "reasonable distance")
		Game.next_part("m_listen")
	AutoTest.finish(1 if failed else 0)
