extends Node
## Layout fixtures only. Not a recorded run.
func run() -> void:
	await AutoTest.frames(5)
	var r: Raid
	for child in get_tree().current_scene.get_children():
		if child is Raid:
			r = child
	r.hud.hub_interact({"kind":"trader"})
	await AutoTest.frames(4)
	r.hud.inv_ui.choose(0)
	await AutoTest.frames(4)
	await AutoTest.shot("camp_stock")
	r.hud.inv_ui.close()
	await AutoTest.frames(4)
	var craft := CraftUI.new()
	r.hud._open_modal(craft)
	craft.select_out("vest_light")
	craft.toggle_plan()
	await AutoTest.frames(4)
	await AutoTest.shot("craft_pin")
	craft.close()
	await AutoTest.frames(4)
	Game.flags.town = true
	Game.flags.institute = true
	Game.flags.field_forest = 4
	Base.track("radio")
	Game.quests_done = ["m_listen"]
	Game.accept_quest("m_route")
	Game.next_part("m_route")
	Game.raid_rain = true
	Game.raid_tod = "night"
	Game.hp = 35
	Game.food = 10
	r.hud._deploy_dialog()
	await AutoTest.frames(4)
	AutoTest.log_msg("dialog bottom %s" % r.hud.inv_ui.rect.end.y)
	await AutoTest.shot("deploy")
	r.hud.inv_ui.close()
	await AutoTest.frames(4)
	r.hud.open_skills()
	await AutoTest.frames(4)
	await AutoTest.shot("skills")
	r.hud.inv_ui.close()
	Game.quests_done.append("m_route")
	Game.quests.clear()
	Game.rep.wardens = 24
	r.hud.open_quests("")
	await AutoTest.frames(4)
	await AutoTest.shot("reputation")
	r.hud.inv_ui.close()
	await AutoTest.frames(4)
	Game.quests_done.erase("m_route")
	Game.accept_quest("m_route")
	Game.next_part("m_route")
	Game.raid_seed = 6192
	Main.next = "raid"
	Game.change_scene("res://scenes/main.tscn")
	await AutoTest.seconds(1.0)
	for child in get_tree().current_scene.get_children():
		if child is Raid:
			r = child
	for i in 3:
		r.field_action("combat")
	r.hud.big_map = true
	await AutoTest.frames(5)
	await AutoTest.shot("map")
	r.hud.big_map = false
	r.hud.intro_card = false
	r.player.test_aim = r.player.global_position + Vector2(-116, 80)
	Input.action_press("distract")
	var down := InputEventAction.new()
	down.action = "distract"
	down.pressed = true
	r.player._unhandled_input(down)
	await AutoTest.frames(5)
	await AutoTest.shot("stone")
	Input.action_release("distract")
	down.pressed = false
	r.player._unhandled_input(down)
	AutoTest.log_msg("remaining stones %d" % r.player.stones)
	var cabinet := LootBox.new()
	cabinet.setup("", "cabinet", Inventory.new(6,4))
	cabinet.title = "货运站文件柜"
	cabinet.inv.add("route_map")
	cabinet.inv.add("wires",4)
	cabinet.inv.add("gold_chain")
	cabinet.inv.add("medkit")
	r.add_child(cabinet)
	r.hud.open_inventory(cabinet)
	await AutoTest.seconds(2.2)
	var ui: InvUI = r.hud.inv_ui
	ui.mouse = ui._grid_pos(cabinet.inv) + Vector2(6,6)
	await AutoTest.frames(3)
	await AutoTest.shot("priority")
	ui.close()
	await AutoTest.frames(3)
	r._finish_raid(true)
	await AutoTest.seconds(2.0)
	await AutoTest.shot("results")
	AutoTest.finish()
