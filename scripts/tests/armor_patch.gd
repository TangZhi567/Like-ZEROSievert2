extends Node
var failures := 0

func check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
	AutoTest.log_msg(("ok " if ok else "FAIL ") + label)

func run() -> void:
	Game.new_game()
	Game.lose_carried()
	Game.stash = Inventory.new(10,14)
	Game.gear.armor = Inventory.new_item("vest_light", 1, {"durability":0.0})
	var price := TraderUI.sell_price(Game.gear.armor)
	Game.pockets.add("scrap", 5)
	Game.stash.add("cloth", 5)
	check(not Base.patch_armor(), "bench required")
	Game.base.workbench = 1
	var r := Raid.new()
	r.mode = "hub"
	add_child(r)
	r.hud._repair_dialog()
	await AutoTest.frames(4)
	await AutoTest.shot("patch")
	r.hud.inv_ui.choose(0)
	await AutoTest.frames(3)
	check(r.player.armor.durability == 20 and Game.gear.armor.data.durability == 20, "dialog sync to player")
	r.hud.inv_ui.close()
	await AutoTest.frames(3)
	check(Base.have("scrap")==4 and Base.have("cloth")==4,"one unit from each inventory")
	check(Base.patch_armor() and Base.patch_armor() and not Base.patch_armor(), "repair cap")
	check(Game.gear.armor.data.durability == 48 and TraderUI.sell_price(Game.gear.armor) == price, "80 percent, no resale profit")
	Game.base.workbench = 2
	check(Base.patch_armor() and Game.gear.armor.data.durability == 57, "95 percent")
	Game.base.workbench = 3
	Game.stash.take("cloth", 1)
	check(not Base.patch_armor() and Base.have("scrap") == 1, "shortage preserves scrap")
	Game.stash.add("cloth",1)
	check(Base.patch_armor() and Game.gear.armor.data.durability == 60, "full repair")
	Game.lose_carried()
	check(Game.gear.armor.is_empty(), "normal loss")
	r.free()
	AutoTest.finish(1 if failures else 0)
