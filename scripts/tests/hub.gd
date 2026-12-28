extends Node
## Hub: screenshots of camp, NPC dialogs, trader, quest flow, stash.


func _raid() -> Raid:
	for c in get_tree().current_scene.get_children():
		if c is Raid:
			return c
	return null


func _interact(r: Raid, kind: String) -> Dictionary:
	for it in r.interacts:
		if it.kind == kind:
			r.player.global_position = it.pos + Vector2(0, 8)
			return it
	return {}


func run() -> void:
	await AutoTest.frames(5)
	var r := _raid()
	AutoTest.log_msg("mode=%s npcs=%d interacts=%d" % [r.mode, r.npcs.size(), r.interacts.size()])
	await AutoTest.seconds(0.5)
	await AutoTest.shot("camp")
	var it := _interact(r, "trader")
	await AutoTest.seconds(0.3)
	await AutoTest.shot("near_trader")
	r.hud.hub_interact(it)
	await AutoTest.seconds(0.2)
	await AutoTest.shot("trader_dialog")
	var d: Dialog = r.hud.inv_ui
	d.choose(1)  # quests
	await AutoTest.seconds(0.2)
	await AutoTest.shot("quests")
	var qs: QuestUI = r.hud.inv_ui
	for i in qs.rows.size():
		if qs.rows[i].id == "w_raiders":
			qs.sel = i
	qs.accept()
	await AutoTest.seconds(0.2)
	AutoTest.to_core("w_raiders")
	Game.quest_event("kill", "raider_a")
	if Game.quest_progress("w_raiders") != "1/3":
		AutoTest.log_msg("FAIL the kill does not count: %s" % Game.quest_progress("w_raiders"))
	AutoTest.log_msg("quests=%s" % str(Game.quests))
	r.hud.inv_ui.close()
	await AutoTest.seconds(0.1)
	r.hud.hub_interact(it)
	await AutoTest.seconds(0.1)
	r.hud.inv_ui.choose(0)  # trade
	await AutoTest.seconds(0.2)
	var t: TraderUI = r.hud.inv_ui
	var m0 := Game.money
	t._buy("medkit")
	t.mouse = t._row_rect(3).get_center()
	await AutoTest.seconds(0.1)
	await AutoTest.shot("trader")
	AutoTest.log_msg("money %d -> %d medkits=%d" % [m0, Game.money, Game.stash.count("medkit")])
	t.close()
	await AutoTest.seconds(0.2)
	await AutoTest.shot("hud_quests")
	var s := _interact(r, "scientist")
	await AutoTest.seconds(0.3)
	r.hud.hub_interact(s)
	await AutoTest.seconds(0.2)
	await AutoTest.shot("scientist")
	r.hud.inv_ui.close()
	_interact(r, "deploy")
	await AutoTest.seconds(0.3)
	await AutoTest.shot("gate")
	# standing against a wall: the head must not sink into a wall behind (north), the boots must show,
	# and a wall in front (south) opens a clean see-through hole around the player
	var wall := _wall_run(r, s.pos)
	AutoTest.log_msg("wall run near the scientist: %s" % str(wall))
	if wall != Vector2i(-1, -1):
		var c := float(MapData.CELL)
		for side in [["wall_behind", Vector2(c * 0.5, c + 6.0)], ["wall_front", Vector2(c * 0.5, -6.0)]]:
			var pos: Vector2 = Vector2(wall) * c + side[1]
			r.player.global_position = pos
			r.player.test_aim = pos + Vector2(40, 30)
			await AutoTest.seconds(0.4)
			AutoTest.log_msg("%s: player at %s screen %s hidden=%s hole=%.2f" % [side[0], str(r.player.global_position),
				str(r.view3d.screen_of(r.player.global_position)), r.view3d.player_hidden, r.view3d.wall_hole])
			await AutoTest.shot(side[0])
		# silhouettes: a camp guard hidden behind the wall while the player stands clear of it on the other side,
		# then the player himself behind it with the see-through hole off (normally the hole shows him)
		var guard: Actor = null
		for n: Actor in r.npcs:
			if guard == null or n.kind == "guard":
				guard = n
		if guard:
			var home := guard.global_position
			guard.global_position = Vector2(wall) * c + Vector2(c * 0.5, -6.0)
			r.player.global_position = Vector2(wall) * c + Vector2(c * 3.5, c + 6.0)
			r.player.test_aim = r.player.global_position + Vector2(-40, -20)
			await AutoTest.seconds(0.4)
			AutoTest.log_msg("sil_npc: %s at %s, player hidden=%s" % [guard.kind, str(guard.global_position), r.view3d.player_hidden])
			await AutoTest.shot("sil_npc")
			guard.global_position = home
		r.view3d.see_through = false
		r.player.global_position = Vector2(wall) * c + Vector2(c * 0.5, -6.0)
		r.player.test_aim = r.player.global_position + Vector2(40, 30)
		await AutoTest.seconds(0.4)
		AutoTest.log_msg("sil_player: hidden=%s see_through=%s" % [r.view3d.player_hidden, r.view3d.see_through])
		await AutoTest.shot("sil_player")
		r.view3d.see_through = true
	AutoTest.finish(0)


## A straight bit of wall near p: solid with solid cells left and right, two free cells north and south.
func _wall_run(r: Raid, p: Vector2) -> Vector2i:
	var c0 := r.map.cell_of(p)
	for rad in range(1, 16):
		for dy in range(-rad, rad + 1):
			for dx in range(-rad, rad + 1):
				if maxi(absi(dx), absi(dy)) != rad:
					continue
				var c := c0 + Vector2i(dx, dy)
				var ok := r.map.is_solid(c) and r.map.is_solid(c + Vector2i(-1, 0)) and r.map.is_solid(c + Vector2i(1, 0))
				for k in [1, 2, -1, -2]:
					ok = ok and not r.map.is_solid(c + Vector2i(0, k))
				if ok:
					return c
	return Vector2i(-1, -1)
