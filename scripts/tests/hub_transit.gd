extends "res://scripts/tests/hub_pause.gd"
## Actual ride actions + measured model, pelvis, shoe and camera transforms.


func _switch(mode: String) -> Raid:
	Main.next = mode
	var t := Game.play_time
	Game.change_scene("res://scenes/main.tscn")
	_check(Game.entering and get_tree().paused, "immediate freeze for " + mode)
	if mode == "outskirts":
		await AutoTest.shot("loading")
	await Game.entered
	var r := _raid()
	_check(r.mode == mode and r.raid_time == 0.0 and is_equal_approx(Game.play_time, t), "no world ticks " + mode)
	_check(not get_tree().paused and Sfx._coming.is_empty() and Icons._jobs.is_empty() and Icons._warmed, "ready before input " + mode)
	return r


func _bike(r: Raid) -> void:
	var p := r.player
	var v: Dictionary = r.transport.fleet[0]
	var rig: Rig3D = r.view3d.rig_of(p)
	p.global_position = v.pos
	await _key(KEY_Q)
	_check(p.riding(), "mount")
	# At a low angle the upper sample is level with or above the eye.
	# Every ray must terminate at the lens, even on an open stretch of road.
	var view: View3D = r.view3d
	var saved := view.cam.global_position
	var clear := true
	for height in [0.25, 0.85, 1.45, 1.17]:
		view.cam.global_position = View3D.to3(p.global_position, height) + Vector3.BACK * 0.6
		if view._behind_wall(p.global_position):
			clear = false
	view.cam.global_position = saved
	_check(clear, "short level and descending sight lines stop at the lens")
	p.test_aim = p.global_position + Vector2.RIGHT * 1800
	Input.action_press("move_up")
	await AutoTest.seconds(0.9)
	var n := 0
	var repeats := 0
	var camera_repeats := 0
	var lateral := 0.0
	var last := rig.position
	var mid: Vector3 = r.view3d.mid
	var peak := 0.0
	await RenderingServer.frame_post_draw
	last = rig.position
	mid = r.view3d.mid
	var held := Time.get_ticks_usec()
	var first := held
	while Time.get_ticks_usec() - first < 2500000:
		await RenderingServer.frame_post_draw
		var now := Time.get_ticks_usec()
		peak = maxf(peak, (now - held) * 0.001)
		held = now
		if p.velocity.length() > 150:
			n += 1
			if Vector2(rig.position.x - last.x, rig.position.z - last.z).length() < 0.0001:
				repeats += 1
			if mid.distance_to(r.view3d.mid) < 0.0001:
				camera_repeats += 1
			var root: Node3D = v.model.root
			lateral = maxf(lateral, Vector2(root.position.x - rig.position.x, root.position.z - rig.position.z).length())
		last = rig.position
		mid = r.view3d.mid
	_check(n > 40 and repeats < 3 and camera_repeats < 3 and lateral < 0.0001, "ride n=%d repeated=%d camera=%d mismatch=%.5f max_ms=%.2f" % [n, repeats, camera_repeats, lateral, peak])
	var heading: Vector2 = v.dir
	Input.action_release("move_up")
	Input.action_press("move_down")
	Input.action_press("move_left")
	p.test_aim = p.global_position + Vector2.UP * 200
	await AutoTest.seconds(0.55)
	var start: Vector2 = v.pos
	var phase: float = r.transport.phase
	var low := [INF, INF]
	var high := [0.0, 0.0]
	var angle := 0.0
	var compass := 0.0
	for i in 60:
		await get_tree().physics_frame
		p.test_aim = p.global_position + Vector2.from_angle(i * 0.17) * 200
		angle = maxf(angle, absf(heading.angle_to(v.dir)))
		compass = maxf(compass, absf(heading.angle_to(p.aim_dir)))
		for j in 2:
			var foot: Vector3 = rig._pose[Rig3D.P.FOOT_L if j == 0 else Rig3D.P.FOOT_R]
			low[j] = minf(low[j], foot.y)
			high[j] = maxf(high[j], foot.y)
	var traveled: Vector2 = v.pos - start
	_check(angle < 0.0001 and absf(heading.cross(traveled)) < 0.01 and is_equal_approx(heading.x, 1.0), "backing holds heading under moving pointer and steering input")
	_check(compass < 0.0001, "map arrow keeps the bicycle heading")
	_check(absf(heading.dot(traveled) + 22.4) < 0.1 and r.transport.phase < phase, "reverse m/s=%.3f wheels rolling back" % (traveled.length() / 16.0))
	_check(low[0] < 0.11 and low[1] < 0.11 and high[0] > 0.15 and high[1] > 0.15, "feet plant and lift min=%s max=%s" % [low, high])
	await AutoTest.shot("backing")
	Input.action_release("move_down")
	Input.action_release("move_left")
	await AutoTest.seconds(0.3)
	_check(p.velocity.is_zero_approx() and v.dir.is_equal_approx(heading), "brake stays straight")
	p.test_aim = p.global_position + Vector2.UP * 220
	Input.action_press("move_up")
	await AutoTest.seconds(0.4)
	Input.action_release("move_up")
	_check(v.dir.dot(Vector2.UP) > 0.96, "forward follows pointer")
	await _key(KEY_Q)
	_check(not p.riding(), "dismount")


func _rail_and_water(r: Raid) -> void:
	for a in r.enemies:
		a.process_mode = Node.PROCESS_MODE_DISABLED
	var p := r.player
	var checked := 0
	for v in r.transport.fleet:
		p.global_position = r.transport._bank(v.pos) if v.kind == "boat" else v.pos
		await _key(KEY_Q)
		_check(p.riding(), "get aboard " + v.kind)
		if not p.riding():
			continue
		var heading: Vector2 = v.dir
		if v.kind == "cart":
			var initial: Vector2 = v.pos
			Input.action_press("move_up")
			await AutoTest.seconds(0.25)
			Input.action_release("move_up")
			_check(v.pos == initial, "W does not move the handcar")
			Input.action_press("move_right")
		else:
			p.test_move = heading
		await AutoTest.seconds(0.95)
		if v.kind == "cart":
			Input.action_release("move_right")
			Input.action_press("move_left")
		else:
			p.test_move = -heading
		await AutoTest.seconds(0.53)
		var old: Vector2 = v.pos
		var phase: float = r.transport.phase
		await AutoTest.seconds(0.35)
		var retreat: Vector2 = v.pos - old
		_check(heading.dot(retreat) < -0.5 and heading.is_equal_approx(v.dir) and r.transport.phase < phase, "retreat without turning " + v.kind + " " + str(retreat))
		if v.kind == "boat":
			var rig: Rig3D = r.view3d.rig_of(p)
			var oar: Node3D = v.model.moving[1]
			var error := 0.0
			for i in 24:
				await RenderingServer.frame_post_draw
				var handle: Vector3 = oar.transform * Rig3D.TransportModel.OAR_HANDLE
				error = maxf(error, handle.distance_to(rig.hand_l))
			_check(error < 0.002, "oar grip error %.4f m" % error)
			_check(r.transport._water(r.map.cell_of(v.pos)), "remains on water")
			for i in 180:
				if r.transport._bank(v.pos).is_finite():
					break
				await get_tree().physics_frame
			p.test_move = Vector2.INF
		else:
			Input.action_release("move_left")
			_check(is_equal_approx(v.pos.y, r.transport.track.position.y), "remains on rail")
		await _key(KEY_Q)
		_check(not p.riding(), "get off " + v.kind)
		checked += 1
	_check(checked == 2, "both other vehicles covered")


func run() -> void:
	await AutoTest.frames(8)
	var r := await _switch("outskirts")
	await _bike(r)
	Game.raid_region = "forest"
	Game.raid_seed = 6192
	r = await _switch("raid")
	await _rail_and_water(r)
	AutoTest.finish(1 if failed else 0)
