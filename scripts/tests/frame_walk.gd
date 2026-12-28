extends Node
## Matched route for comparing storage and frame pacing. No combat overrides.
## Start with --start=none to avoid building the first map twice.


func _toggle() -> void:
	for down in [true, false]:
		var event := InputEventKey.new()
		event.keycode = KEY_F3
		event.physical_keycode = KEY_F3
		event.pressed = down
		Input.parse_input_event(event)
		await AutoTest.frames(2)


func run() -> void:
	Game.raid_region = "forest"
	Game.raid_seed = 1037
	Game.raid_tod = "morning"
	Game.raid_rain = false
	Game.raid_fog = false
	Main.next = "raid"
	Game.change_scene("res://scenes/main.tscn")
	await AutoTest.seconds(1.5)
	var raid: Raid
	for child in get_tree().current_scene.get_children():
		if child is Raid:
			raid = child
	var p := raid.player
	await _toggle()
	var visible := Game._frame_stats != null
	await AutoTest.seconds(1.2)
	await AutoTest.shot("overlay")
	await AutoTest.seconds(0.5)
	var times := PackedFloat64Array()
	var start := Time.get_ticks_usec()
	var last := start
	var prev := p.global_position
	var distance := 0.0
	var camera_samples := 0
	var camera_still := 0
	var rig_still := 0
	var max_step := 0.0
	var view: View3D = raid.view3d
	var rig: Node3D = view.rig_of(p) if view else null
	var last_mid := view.mid if view else Vector3.ZERO
	var last_rig := rig.position if rig else Vector3.ZERO
	var slow := 0
	var very_slow := 0
	var route := [Vector2.RIGHT, Vector2.DOWN, Vector2.LEFT, Vector2.UP]
	var first_tick := Engine.get_physics_frames()
	while Engine.get_physics_frames() - first_tick < 480 and not p.dead:
		var tick := Engine.get_physics_frames() - first_tick
		p.test_move = route[floori(tick / 60.0) % route.size()]
		p.test_aim = p.global_position + Vector2(120, -30)
		await get_tree().process_frame
		var now := Time.get_ticks_usec()
		var ms := (now - last) / 1000.0
		last = now
		times.append(ms)
		if ms > 33.34:
			slow += 1
		if ms > 50.0:
			very_slow += 1
		distance += prev.distance_to(p.global_position)
		prev = p.global_position
		if view and rig:
			# Measure actual render transforms at constant walking speed. Discard
			# acceleration, turns and the camera settling after starting to walk.
			if tick >= 60 and tick % 60 >= 12 and p.velocity.length() > 70:
				var change := Vector2(view.mid.x - last_mid.x, view.mid.z - last_mid.z).length() * View3D.PXM
				camera_samples += 1
				max_step = maxf(max_step, change)
				if change < 0.01:
					camera_still += 1
				if Vector2(rig.position.x - last_rig.x, rig.position.z - last_rig.z).length() * View3D.PXM < 0.01:
					rig_still += 1
			last_mid = view.mid
			last_rig = rig.position
	p.test_move = Vector2.ZERO
	times.sort()
	var n := times.size()
	var size := get_window().size
	AutoTest.log_msg("walk frames=%d seconds=%.2f distance=%.1f fps=%.1f p95=%.2f p99=%.2f max=%.2f over33=%d over50=%d resolution=%dx%d quality=%d" % [
		n, (last - start) / 1e6, distance, n * 1e6 / (last - start), times[ceili(n * 0.95) - 1],
		times[ceili(n * 0.99) - 1], times[-1], slow, very_slow, size.x, size.y, Game.quality])
	AutoTest.log_msg("render samples=%d camera_still=%d rig_still=%d max_step=%.3f physics_hz=%d" % [
		camera_samples, camera_still, rig_still, max_step, Engine.physics_ticks_per_second])
	await _toggle()
	var closed := Game._frame_stats == null
	AutoTest.log_msg("F3 opened=%s closed=%s" % [visible, closed])
	var ok := visible and closed and distance > 100.0 and not p.dead
	# At high refresh, a 60 Hz staircase must be distinguishable from normal
	# movement. Ignore an occasional very short frame or scheduling hitch.
	if view and n * 1e6 / (last - start) >= 85.0:
		ok = ok and camera_samples > 0 and maxi(camera_still, rig_still) < camera_samples * 0.05
	p.test_move = Vector2.RIGHT
	await AutoTest.seconds(0.2)
	var original := p.global_position
	p.global_position += Vector2(48, 0)
	var snaps := p.walk_render_offset() == Vector2.ZERO
	p.global_position = original
	p.test_move = Vector2.ZERO
	await AutoTest.seconds(0.35)
	var settled := p.walk_render_offset() == Vector2.ZERO
	AutoTest.log_msg("teleport snaps=%s stopped=%s smooth=%s" % [snaps, settled, ok])
	AutoTest.finish(0 if ok and snaps and settled else 1)
