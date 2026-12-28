extends Node
## 3D view smoke test: screenshots around the map + a short firefight.


func _scene_raid() -> Raid:
	for c in get_tree().current_scene.get_children():
		if c is Raid:
			return c
	return null


func _perf(r: Raid) -> void:
	AutoTest.log_msg("fps=%d fx=%d dc=%d prims=%d" % [Engine.get_frames_per_second(), r.fx.p_pos.size(), Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)])


func run() -> void:
	await AutoTest.frames(5)
	var r := _scene_raid()
	AutoTest.log_msg("view3d=%s tod=%s rain=%s" % [str(r.view3d != null), Game.raid_tod, str(Game.raid_rain)])
	r.player.hp = 600.0
	r.player.max_hp = 600.0
	r.player.test_aim = r.player.global_position + Vector2(80, 30)
	await AutoTest.seconds(0.6)
	_perf(r)
	await AutoTest.shot("start")
	# visit the first two POIs
	var k := 0
	for poi in r.map.pois:
		if k >= 2:
			break
		var rc := Rect2(poi.rect)
		var p := Vector2(rc.get_center().x, rc.end.y + 3) * MapData.CELL
		for i in 20:
			if not r.map.is_solid(r.map.cell_of(p)):
				break
			p.y += MapData.CELL
		r.player.global_position = p
		r.player.test_aim = p + Vector2(0, -60)
		await AutoTest.seconds(0.6)
		await AutoTest.shot("poi%d_%s" % [k, str(poi.name)])
		k += 1
	# firefight
	var target: Node2D = null
	for e in r.enemies:
		if e is Raider:
			target = e
			break
	if target:
		var spot := target.global_position
		for i in 48:
			var a := TAU * i / 48.0
			var p := target.global_position + Vector2(cos(a), sin(a)) * 150.0
			if not r.map.is_solid(r.map.cell_of(p)) and r.line_of_sight(p + Vector2(0, -8), target.global_position + Vector2(0, -8)):
				spot = p
				break
		r.player.global_position = spot
		await AutoTest.seconds(0.3)
		var t := 0.0
		var n := 0
		while t < 6.0:
			var best: Node2D = null
			var bd := 300.0
			for e in r.enemies:
				if is_instance_valid(e) and not e.dead and r.visibility_at(e.global_position) > 0.5:
					var d: float = e.global_position.distance_to(r.player.global_position)
					if d < bd:
						bd = d
						best = e
			if best:
				r.player.test_aim = best.global_position + Vector2(0, -10)
				r.player.test_fire = true
			else:
				r.player.test_fire = false
			if r.player.weapon and r.player.weapon.ammo == 0 and not r.player.weapon.is_reloading():
				r.player.request_reload()
			await AutoTest.seconds(0.05)
			t += 0.05
			if r.player.test_fire and n < 3 and int(t * 20) % 9 == 0:
				n += 1
				_perf(r)
				await AutoTest.shot("fight%d" % n)
		r.player.test_fire = false
	await AutoTest.seconds(1.0)
	_perf(r)
	await AutoTest.shot("end")
	AutoTest.finish(0)
