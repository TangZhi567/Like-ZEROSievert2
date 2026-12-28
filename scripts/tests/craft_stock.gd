extends Node

var failed := false

func check(ok: bool, label: String) -> void:
	if not ok:
		failed = true
	AutoTest.log_msg(("ok " if ok else "FAIL ") + label)


func run() -> void:
	Game.new_game()
	Game.lose_carried()
	Game.stash = Inventory.new(3,3)
	Game.pockets = Inventory.new(2,1)
	var ui := CraftUI.new()
	add_child(ui)
	ui.select_out("vest_light")
	ui.toggle_plan()
	var r := Base.recipe_plan()
	Base.track("generator")
	check(InvUI.needed_items().get("scrap") == 11, "plan sums recipe and building")
	Game.stash.add("scrap",6)
	Game.stash.add("tools",1)
	Game.pockets.add("cloth",4)
	Game.stash.add("water",1)
	Game.base.workbench = 1
	check(not ui.craft_selected() and Base.have("cloth") == 4, "bench gate")
	Game.base.workbench = 2
	check(not ui.craft_selected() and ui.msg.contains("空间不足"), "no space for armor")
	check(Base.have("scrap")==6 and Base.have("cloth")==4 and Base.have("tools")==1 and Base.recipe_plan()==r, "failed output preserves components and pin")
	Game.stash.take("water",1)
	check(ui.craft_selected() and Game.stash.count("vest_light")==1 and Base.have("cloth")==0, "craft into space freed by components")
	check(Base.recipe_plan().is_empty() and Base.plan()=="generator", "clear only recipe pin")
	ui.select_out("bandage")
	Game.pockets.add("cloth",1)
	check(ui.craft_selected() and Game.pockets.count("bandage")==2 and ui.msg.contains("随身"), "pocket fallback")
	ui.free()
	AutoTest.finish(1 if failed else 0)
