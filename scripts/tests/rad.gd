extends Node
## Radiation hotspots: placement, dose, hp cap, warning props, map circle, lead-sealed stash.


func _scene_raid() -> Raid:
	for c in get_tree().current_scene.get_children():
		if c is Raid:
			return c
	return null


func run() -> void:
	Game.raid_tod = "morning"
	Game.raid_rain = false
	Game.raid_seed = 562
	Game.rad = 0.0
	Main.next = "raid"
	Game.change_scene("res://scenes/main.tscn")
	await AutoTest.seconds(0.6)
	var r := _scene_raid()
	for e in r.enemies:
		e.process_mode = Node.PROCESS_MODE_DISABLED
	r.player.hp = 99999.0
	var zones: Array = r.map.rad_zones
	AutoTest.log_msg("rad zones=%d %s" % [zones.size(), str(zones.map(func(z): return [Vector2i(z.pos), int(z.r), snappedf(z.power, 0.1)]))])
	if zones.is_empty():
		AutoTest.finish(1)
		return
	var z: Dictionary = zones[0]
	var signs := r.map.props.filter(func(pr): return pr.kind == "radsign" and pr.pos.distance_to(z.pos) < z.r + 40.0)
	var stash := r.boxes.filter(func(b): return b.kind == "radstash")
	AutoTest.log_msg("signs near zone0=%d radstash boxes=%d" % [signs.size(), stash.size()])
	if not stash.is_empty():
		AutoTest.log_msg("radstash loot=%s" % str(stash[0].inv.items.map(func(it): return it.id)))
	# approach from outside
	r.player.global_position = r.free_pos_near(z.pos + Vector2(0, z.r + 40.0))
	r.player.test_aim = z.pos
	await AutoTest.seconds(1.0)
	AutoTest.log_msg("outside: rad=%.1f dose=%.2f draw_calls=%d" % [Game.rad, r.rad_dose,
		Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)])
	await AutoTest.shot("edge")
	# walk in
	r.player.global_position = r.free_pos_near(z.pos + Vector2(0, z.r * 0.4))
	await AutoTest.seconds(3.0)
	AutoTest.log_msg("inside 3s: rad=%.1f dose=%.2f seen=%s" % [Game.rad, r.rad_dose, str(z.seen)])
	await AutoTest.shot("inside")
	# heavy dose: max hp shrinks
	Game.rad = 170.0
	r.player.hp = r.player.max_hp
	await AutoTest.seconds(0.3)
	AutoTest.log_msg("rad=%.0f cap=%.0f hp=%.0f max=%.0f" % [Game.rad, Game.rad_hp_cap(), r.player.hp, r.player.max_hp])
	await AutoTest.shot("sick")
	# vodka is drinkable and takes some radiation off
	var vd := Items.get_def("vodka")
	AutoTest.log_msg("vodka type=%s rad=%s" % [vd.type, str(vd.get("rad", 0))])
	r.hud.big_map = true
	await AutoTest.seconds(0.2)
	await AutoTest.shot("map")
	r.hud.big_map = false
	AutoTest.finish(0)
