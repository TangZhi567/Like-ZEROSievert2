extends Node
## Night raid: raider flashlights (beams through the fog of war, dropped light on death), the player's
## own flashlight, a thunderstorm lightning flash. Logs fps / draw calls with all lights on.


func _scene_raid() -> Raid:
	for c in get_tree().current_scene.get_children():
		if c is Raid:
			return c
	return null


func run() -> void:
	Game.raid_tod = "night"
	Game.raid_rain = true
	Game.raid_seed = 4242
	Game.world = {"threat": 2, "events": [], "day": Game.day}
	Main.next = "raid"
	Game.change_scene("res://scenes/main.tscn")
	await AutoTest.seconds(0.6)
	var r := _scene_raid()
	r.player.hp = 99999.0
	r.events.thunder_t = 9999.0
	for e in r.enemies:
		e.process_mode = Node.PROCESS_MODE_DISABLED
	var lit: Array = r.enemies.filter(func(e): return e is Raider and e.torch and e.team == 1)
	AutoTest.log_msg("raiders=%d with torch=%d night=%.2f" % [r.enemies.filter(func(e): return e is Raider).size(),
		lit.size(), r.night_level()])
	# bring a lit raider to open ground near the player's spawn (buildings would block the beams)
	var t: Raider = lit[0]
	var spot := r.player.global_position
	# a spot ~7 m away with no tree within 3 m (pine foliage would swallow the beam)
	var best := spot + Vector2(110, -60)
	for i in 36:
		var c: Vector2 = spot + Vector2.from_angle(TAU * i / 36.0) * 115.0
		var clear := not r.map.is_solid(r.map.cell_of(c))
		for pr in r.map.props:
			if str(pr.kind).begins_with("tree") and (pr.pos as Vector2).distance_to(c) < 48.0:
				clear = false
				break
		if clear and r.line_of_sight(spot + Vector2(0, -8), c + Vector2(0, -8)):
			best = c
			break
	t.global_position = r.free_pos_near(best)
	var to_p := (spot - t.global_position).normalized()
	t.aim_dir = to_p.rotated(0.45)
	r.player.test_aim = t.global_position + to_p.orthogonal() * 40.0
	await AutoTest.seconds(0.8)
	var beams := 0
	for e in r.view3d.actors:
		if e.has("fl") and e.fl.visible:
			beams += 1
	AutoTest.log_msg("beams=%d player torch=%s" % [beams, str(r.view3d.p_torch != null and r.view3d.p_torch.visible)])
	var t0 := Time.get_ticks_usec()
	for i in 60:
		await get_tree().process_frame
	AutoTest.log_msg("fps=%.0f draw_calls=%d" % [60.0 / ((Time.get_ticks_usec() - t0) / 1e6),
		Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)])
	await AutoTest.shot("beams")
	# the raider dies: his flashlight drops and keeps shining
	t.armor = {}
	t.take_hit(9999.0, Vector2.RIGHT, r.player, 3, t.global_position)
	await AutoTest.seconds(1.2)
	await AutoTest.shot("dropped")
	# a hound in the dark a few metres off, looking at the player: glowing eyes
	var hounds: Array = r.enemies.filter(func(e): return e is Hound and not e.dead)
	if not hounds.is_empty():
		var h: Hound = hounds[0]
		var hp_: Vector2 = r.free_pos_near(r.player.global_position + Vector2(-70, 40))
		h.global_position = hp_
		h.aim_dir = (r.player.global_position - hp_).normalized()
		r.player.test_aim = r.player.global_position + Vector2(120, -30)
		await AutoTest.seconds(0.4)
		await AutoTest.shot("eyes")
	# lightning
	r.events.lightning(0.05)
	var lk := 0.0
	for i in 8:
		await get_tree().process_frame
		lk = maxf(lk, r.view3d.lightning_k)
	await AutoTest.shot("lightning")
	AutoTest.log_msg("lightning_k=%.2f" % lk)
	await AutoTest.seconds(3.0)
	# a relaxed raider smoking in the dark: the ember shows before he does
	var sm: Raider = null
	for x in r.enemies:
		if is_instance_valid(x) and x is Raider and not x.dead:
			sm = x
			break
	if sm:
		sm.smoker = true
		sm.state = Raider.S.IDLE
		sm.global_position = r.free_pos_near(r.player.global_position + Vector2(-60, 90))
		sm.aim_dir = Vector2.UP
		await AutoTest.seconds(1.0)
		AutoTest.log_msg("ember: smoker idle at %.0f px" % sm.global_position.distance_to(r.player.global_position))
		await AutoTest.shot("ember")
	AutoTest.log_msg("tips shown: %s" % str(Game.hints.keys()))
	# the player's own flashlight: F toggles it; lit = longer view, but raiders spot you from further
	var cone_on: float = r.player_cone()
	var lit_on: bool = r.player.torch_lit()
	r.player.toggle_torch()
	await AutoTest.seconds(0.2)
	AutoTest.log_msg("flashlight: on cone=%.0f lit=%s | off cone=%.0f lit=%s beam=%s" % [cone_on, str(lit_on), r.player_cone(),
		str(r.player.torch_lit()), str(r.view3d.p_torch.visible if r.view3d.p_torch else false)])
	r.player.toggle_torch()
	AutoTest.finish(0 if beams > 0 and lk > 0.3 else 1)
