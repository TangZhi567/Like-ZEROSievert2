extends Node
var fails := 0

func check(ok: bool, label: String) -> void:
	if not ok:
		fails += 1
	AutoTest.log_msg(("ok " if ok else "FAIL ") + label)


func show_box(box: LootBox) -> InvUI:
	var ui := InvUI.new()
	ui.other_box = box
	ui.other = box.inv
	add_child(ui)
	return ui


func run() -> void:
	Game.new_game()
	Game.lose_carried()
	Game.gear.w0 = Inventory.new_item("bk41",1,{"ammo":7})
	Game.pockets.add("a_9x18",34)
	Game.pockets.add("bandage",2)
	Game.pockets.add("medkit",1)
	var camp := InvUI.new()
	camp.other = Game.stash
	add_child(camp)
	camp._quick_move(Game.gear.w0, "w0")
	check(Game.stash.count("bk41") == 1 and Game.pockets.count("bk41") == 0 and Game.gear.w0.is_empty(), "camp stows replaced weapon")
	Game.gear.w0 = Inventory.new_item("kr7")
	var money := Game.money
	check(camp._take_needed() == 0 and camp._take_needed(true) == 60, "camp supply takes two magazines only")
	check(camp._take_needed(true) == 0 and Game.stash.count("a_762x39") == 60 and Game.money == money, "leave reserve, never auto-purchase")
	check(Game.pockets.count("a_762x39") == 60, "space left for rifle reserve")
	camp.free()
	Game.new_game()
	Game.quests_done = ["m_listen"]
	Game.accept_quest("w_supply")
	Game.accept_quest("m_route")
	Game.next_part("m_route")
	Base.track("generator")
	var box := LootBox.new()
	box.setup("", "crate", Inventory.new(6,5))
	for pair in [["gold_chain",1],["scrap",5],["water",3],["route_map",1]]:
		box.inv.add(pair[0],pair[1])
	var ui := show_box(box)
	check(ui._take_needed() == 0 and box.inv.count("route_map") == 1,"cannot collect unseen goods")
	ui._process(0.50)
	var first: Dictionary = box.inv.items.front()
	var second: Dictionary = box.inv.items[1]
	ui._quick_move(first,box.inv)
	check(box.inv.count("gold_chain") == 0 and box.unseen.has(second),"taking one item does not reveal the next")
	ui._quick_move(second,box.inv)
	check(box.inv.count("scrap") == 5,"no early transfer")
	ui._process(0.20)
	ui.free()
	ui = show_box(box)
	ui._process(0.22)
	check(not box.unseen.has(second) and not box.searched,"resume partial search")
	for i in 4:
		ui._process(0.46)
	check(box.searched and box.unseen.is_empty(),"all goods revealed")
	Game.lose_carried()
	Game.pockets = Inventory.new(2,1)
	check(ui._take_needed() == 1 and Game.pockets.count("route_map") == 1,"reserve last two slots for main quest")
	check(box.inv.count("water") == 3 and box.inv.count("scrap") == 5,"no loss when full")
	Game.pockets = Inventory.new(5,2)
	Game.pockets.add("water",1)
	check(ui._take_needed() == 3 and box.inv.count("water") == 1 and box.inv.count("scrap") == 4,"only take combined shortage")
	check(ui._take_needed() == 0 and Game.count_owned("scrap") == 5,"idempotent, includes stash")
	Game.lose_carried()
	Game.gear.w0 = Inventory.new_item("pm9")
	Game.gear.w1 = Inventory.new_item("bk41")
	Game.stash.add("a_9x18", 60)
	Game.pockets.add("a_9x18", 58)
	box.inv.add("a_9x18", 35)
	box.inv.add("a_762x39", 12)
	box.inv.add("bandage", 4)
	box.inv.add("medkit", 1, {"uses": 1})
	box.searched = false
	check(ui._take_needed(true) == 0, "supplies require complete search")
	box.searched = true
	check(ui._take_needed(true) == 15 and Game.pockets.count("a_9x18") == 70, "two larger magazines for shared caliber, ignore camp")
	check(box.inv.count("a_762x39") == 12 and box.inv.count("a_9x18") == 23 and box.inv.count("bandage") == 2, "leave excess and incompatible rounds")
	check(ui._take_needed(true) == 0 and Game.pockets.items.any(func(it): return it.id == "medkit" and it.data.uses == 1), "preserve partial medicine")
	var item := Inventory.new_item("gold_chain")
	check(ui._trade_note(item,false).contains(str(TraderUI.sell_price(item))),"field quote equals trader")
	Game.accept_quest("w_caches")
	Game.quest_entry("w_caches").progress = 1
	Game.stash.take("canned_meat",2)
	check(InvUI.needed_items().get("canned_meat",0) == 2,"remaining delivery locations")
	ui.free()
	box.free()
	Game.new_game()
	Game.quests_done = ["m_listen","m_route","m_badger","m_town"]
	Game.accept_quest("m_records")
	var m := LevelLoad.read("town")
	m.pois = [{"name": "诊所", "rect": Rect2i(0,0,15,15)}]
	var crowded := []
	for i in 20:
		crowded.append({"id":"gold_chain","n":1})
	crowded.append({"id":"med_records","n":1})
	m.containers = [{"kind":"clinic","pos":Vector2(32,32),"key":"lab_card","loot":[{"id":"med_records","n":4}]},
		{"kind":"office","pos":Vector2(64,64),"loot":crowded}]
	RaidStory.prepare(m,RandomNumberGenerator.new())
	var grid := Inventory.new(5,4)
	for entry in m.containers[1].loot:
		grid.add(entry.id,entry.n)
	check(grid.count("med_records") >= 3,"clinic records fit even when optional loot fills the cabinet")
	m.level.free()
	AutoTest.finish(1 if fails else 0)
