extends Node
## Weapon condition: wear per shot, jams at low condition (R clears), workbench repair cap and cost.


func _scene_raid() -> Raid:
	for c in get_tree().current_scene.get_children():
		if c is Raid:
			return c
	return null


func run() -> void:
	Game.raid_tod = "morning"
	Game.raid_rain = false
	Game.raid_seed = 99
	Main.next = "raid"
	Game.change_scene("res://scenes/main.tscn")
	await AutoTest.seconds(0.6)
	var r := _scene_raid()
	for e in r.enemies:
		e.process_mode = Node.PROCESS_MODE_DISABLED
	r.player.hp = 99999.0
	Game.pockets.add("a_762x39", 60)
	Game.pockets.add("a_762x39", 60)
	var w: Dictionary = Game.gear.w0
	AutoTest.log_msg("weapon=%s cond0=%.1f wear/shot=%.3f" % [w.id, Items.cond_of(w), Items.wear_of(w.id)])
	w.data["cond"] = 30.0
	AutoTest.log_msg("jam chance @30=%.3f @60=%.3f @80=%.3f" % [Items.jam_chance(30.0), Items.jam_chance(60.0), Items.jam_chance(80.0)])
	r.player.test_aim = r.player.global_position + Vector2(80, -30)
	var jams := 0
	var shots_t := 0.0
	var shot_taken := false
	while shots_t < 14.0:
		r.player.test_fire = true
		await AutoTest.seconds(0.1)
		shots_t += 0.1
		if r.player.weapon.ammo <= 0 and not r.player.weapon.is_reloading():
			r.player.test_fire = false
			r.player.request_reload()
			await AutoTest.seconds(2.6)
		if r.player.weapon.jammed:
			jams += 1
			r.player.test_fire = false
			await AutoTest.seconds(0.15)
			if not shot_taken:
				shot_taken = true
				await AutoTest.shot("jammed")
			r.player.request_reload()
			await AutoTest.seconds(0.2)
			if not shot_taken or jams == 1:
				await AutoTest.shot("clearing")
			await AutoTest.seconds(0.8)
			AutoTest.log_msg("jam %d cleared=%s cond=%.1f" % [jams, str(not r.player.weapon.jammed), Items.cond_of(w)])
	r.player.test_fire = false
	AutoTest.log_msg("after firing: cond=%.1f jams=%d" % [Items.cond_of(w), jams])
	# workbench repair
	Game.base["workbench"] = 1
	Game.money = 50000
	var c1 := Base.repair_cost(w)
	var ok := Base.repair(w)
	AutoTest.log_msg("repair L1: ok=%s cost=%d cond=%.0f money=%d" % [str(ok), c1, Items.cond_of(w), Game.money])
	Game.base["workbench"] = 3
	var c3 := Base.repair_cost(w)
	Base.repair(w)
	AutoTest.log_msg("repair L3: cost=%d cond=%.0f" % [c3, Items.cond_of(w)])
	var sp_new: int = TraderUI.sell_price({"id": "kr7", "n": 1, "data": {"cond": 100.0}})
	var sp_old: int = TraderUI.sell_price({"id": "kr7", "n": 1, "data": {"cond": 30.0}})
	AutoTest.log_msg("sell kr7 100%%=%d 30%%=%d" % [sp_new, sp_old])
	AutoTest.finish(0 if jams > 0 and Items.cond_of(w) >= 99.0 else 1)
