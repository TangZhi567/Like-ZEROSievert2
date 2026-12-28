extends Node
## Exercise the camp checks before a player with a hand tool can even start a raid.

var failures := 0


func _check(ok: bool, label: String) -> void:
	AutoTest.log_msg(("ok " if ok else "FAIL ") + label)
	if not ok:
		failures += 1


func _raid() -> Raid:
	for child in get_tree().current_scene.get_children():
		if child is Raid:
			return child
	return null


func run() -> void:
	await AutoTest.seconds(0.6)
	var r := _raid()
	Game.lose_carried()
	Game.stash.items.clear()
	Game.money = 10000
	r.sync_player_from_gear()
	var shop := TraderUI.new()
	shop.raid = r
	r.hud._open_modal(shop)
	for id in ["knife", "crowbar", "hatchet", "shovel"]:
		var note := shop._trade_note(Inventory.new_item(id), true)
		_check(note == "购入价 %d" % TraderUI.buy_price(id), "price " + id)
	_check("空枪" in shop._trade_note(Inventory.new_item("pm9"), true), "empty pistol price")
	shop._buy("knife")
	_check(Game.stash.count("knife") == 1, "knife purchase")
	shop.close()
	await AutoTest.frames(2)
	Game.gear.w0 = Inventory.new_item("knife")
	Game.gear.w1 = Inventory.new_item("pm9")
	r.sync_player_from_gear()
	var needs := InvUI.supply_needs()
	_check(needs.get("a_9x18", 0) > 0 and needs.has("bandage") and not needs.has("a_"), "secondary pistol supplies")
	r.hud._deploy_dialog()
	var dialog := r.hud.inv_ui as Dialog
	_check(dialog != null and Items.name_of("pm9") + "没有备弹" in dialog.body, "secondary pistol warning")
	if dialog:
		await AutoTest.shot("secondary")
		dialog.close()
		await AutoTest.frames(2)
	Game.gear.w1 = Inventory.new_item("crowbar")
	r.sync_player_from_gear()
	needs = InvUI.supply_needs()
	_check(needs.has("medkit") and not needs.keys().any(func(id): return id.begins_with("a_")), "no ammo for two tools")
	r.hud._deploy_dialog()
	dialog = r.hud.inv_ui as Dialog
	_check(dialog != null and "近战" in dialog.body and "备弹" not in dialog.body, "tools-only departure")
	if dialog:
		await AutoTest.shot("tools")
		dialog.close()
		await AutoTest.frames(2)
	Game.stats.deaths = 1
	Game.money = 0
	_check(not Game.claim_relief() and Game.gear.w0.id == "knife" and Game.gear.w1.id == "crowbar", "never overwrite equipped tools")
	Game.gear.w1 = {}
	_check(Game.claim_relief() and Game.gear.w0.id == "knife" and Game.gear.w1.get("id") == "bk41", "relief fills free slot with tools owned")
	_check(not Game.can_claim_relief(), "no second relief")
	r.sync_player_from_gear()
	r.hud._deploy_dialog()
	dialog = r.hud.inv_ui as Dialog
	if dialog:
		dialog.choose(0)
		await AutoTest.seconds(1.0)
		r = _raid()
	_check(r != null and not r.is_hub() and r.player.weapon != null and r.player.weapon.id == "knife", "deploy with tool in first slot")
	await AutoTest.shot("arrival")
	AutoTest.finish(1 if failures else 0)
