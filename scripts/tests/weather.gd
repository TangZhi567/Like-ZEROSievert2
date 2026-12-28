extends Node
## Screenshots each time of day (+rain) at the same spot.

static var i := 0
const COMBOS := [["morning", false, false], ["dusk", true, false], ["night", false, false], ["night", true, false],
	["morning", false, true]]


func _scene_raid() -> Raid:
	for c in get_tree().current_scene.get_children():
		if c is Raid:
			return c
	return null


func run() -> void:
	for k in COMBOS.size():
		Game.raid_tod = COMBOS[k][0]
		Game.raid_rain = COMBOS[k][1]
		Game.raid_fog = COMBOS[k][2]
		Game.raid_seed = 4242
		Main.next = "raid"
		Game.change_scene("res://scenes/main.tscn")
		await AutoTest.seconds(0.6)
		var r := _scene_raid()
		for e in r.enemies:
			e.process_mode = Node.PROCESS_MODE_DISABLED
		var poi: Rect2i = r.map.pois[0].rect
		r.player.global_position = Vector2(poi.get_center()) * MapData.CELL + Vector2(0, 70)
		r.player.test_aim = r.player.global_position + Vector2(0, -120)
		await AutoTest.seconds(0.5)
		AutoTest.log_msg("%s: motes=%s n=%d" % [COMBOS[k][0], r.view3d.mote_kind, r.view3d.motes.size()])
		r.player._on_step()   # exercises the wet-step path in the rain combos
		if COMBOS[k][1]:
			# a short walk in the rain leaves boot prints behind
			# the spawn clearing (no trees, no walls in front) - walk west across it
			var p0: Vector2 = r.map.player_spawn + Vector2(30, 0)
			for st in 10:
				r.player.global_position = p0 + Vector2(-6.0 * st, 0)
				r.player.velocity = Vector2(-60, 0)
				r.player._on_step()
			# a hound trotting past north of the boot line: paw prints, one per 40 px
			var n0 := r.footprints.size()
			for e in r.enemies:
				if e is Hound:
					for st in 12:
						e.global_position = p0 + Vector2(-10.0 * st, -24)
						e.velocity = Vector2(-150, 0)
						e._on_step()
					break
			var paws := 0
			for fp in r.footprints:
				if fp.size() > 3 and fp[3]:
					paws += 1
			AutoTest.log_msg("hound paws: added=%d paw=%d (12 steps over 110 px, expect 3)" % [r.footprints.size() - n0, paws])
			r.player.global_position = p0 + Vector2(-27, 34)
			r.player.velocity = Vector2.ZERO
			r.player.test_aim = r.player.global_position + Vector2(0, -60)
			await AutoTest.seconds(0.6)
			AutoTest.log_msg("%s rain: footprints=%d ground=%d first print on screen %s, player %s" % [COMBOS[k][0], r.footprints.size(),
				r.map.t_at_px(p0), str(r.view3d.screen_of(r.footprints[0][0])), str(r.view3d.screen_of(r.player.global_position))])
			AutoTest.log_msg("prints drawn=%d night=%.2f" % [r.view3d.prints_n, r.night_level()])
		await AutoTest.shot("%s%s%s" % [COMBOS[k][0], "_rain" if COMBOS[k][1] else "", "_fog" if COMBOS[k][2] else ""])
	Game.raid_fog = false
	AutoTest.finish(0)
