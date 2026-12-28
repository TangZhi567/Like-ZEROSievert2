extends "res://scripts/tests/hub_pause.gd"
## A continuous first minute in the camp. In-engine events only. No
## screenshots, warps, HP grants or skipped loading while measuring.
var r: Raid
var keys := {}
var start_time := 0
var previous := -1
var ride_samples := 0
var on_foot_samples := 0
var pressed := 0
var traveled := 0.0
var prev_pos := Vector2.ZERO
var profile := {}
var vp: RID


func _input_key(k: Key, down: bool) -> void:
	if keys.get(k, false) == down:
		return
	var e := InputEventKey.new()
	e.keycode = k
	e.physical_keycode = k
	e.pressed = down
	keys[k] = down
	Input.parse_input_event(e)
	pressed += 1


func _step() -> void:
	var section := "map" if r.hud.big_map else "world"
	var sample: Array = profile[section]
	sample[0] += 1
	sample[1] += RenderingServer.viewport_get_measured_render_time_cpu(vp)
	sample[2] += RenderingServer.viewport_get_measured_render_time_gpu(vp)
	sample[3] += RenderingServer.viewport_get_render_info(vp, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME)
	var elapsed := (Time.get_ticks_usec() - start_time) * 0.000001
	var segment := floori(elapsed / 2.5)
	var local := fmod(elapsed, 2.5)
	var p := r.player
	traveled += p.global_position.distance_to(prev_pos)
	prev_pos = p.global_position
	if p.riding():
		ride_samples += 1
	else:
		on_foot_samples += 1
	if segment != previous:
		previous = segment
		if segment in [0, 6, 12, 18]:
			_input_key(KEY_Q, true)
		if segment in [5, 11, 17, 23]:
			_input_key(KEY_M, true)
	_input_key(KEY_Q, false)
	_input_key(KEY_M, false)
	var e := InputEventMouseMotion.new()
	var at := Vector2(320, 180) + Vector2.from_angle(elapsed * 1.75) * 123
	e.position = get_viewport().get_screen_transform() * at
	Input.parse_input_event(e)
	_input_key(KEY_W, local < 1.5 and (p.riding() or segment % 2 == 0))
	_input_key(KEY_S, (local > 1.65 and p.riding()) or (not p.riding() and local < 1.5 and segment % 2 == 1))
	_input_key(KEY_D, not p.riding() and local > 1.7 and segment % 2 == 0)
	_input_key(KEY_A, not p.riding() and local > 1.7 and segment % 2 == 1)
	_input_key(KEY_SHIFT, not p.riding() and local < 0.7)


func run() -> void:
	r = _raid()
	prev_pos = r.player.global_position
	vp = get_viewport().get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(vp, true)
	profile = {"map": [0, 0.0, 0.0, 0], "world": [0, 0.0, 0.0, 0]}
	var seconds := 60.0
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--duration="):
			seconds = float(arg.get_slice("=", 1))
		elif arg.begins_with("--presentation="):
			DisplayServer.window_set_vsync_mode(int(arg.get_slice("=", 1)))
	start_time = Time.get_ticks_usec()
	get_tree().process_frame.connect(_step)
	await preload("res://scripts/tests/frame_window.gd").measure("camp", seconds)
	get_tree().process_frame.disconnect(_step)
	for key in profile:
		var a: Array = profile[key]
		var n := maxf(1, a[0])
		AutoTest.log_msg("render %s n=%d cpu_ms=%.2f gpu_ms=%.2f primitives=%d" % [key, a[0], a[1] / n, a[2] / n, a[3] / n])
	for k in keys.keys():
		_input_key(k, false)
	_check(ride_samples > 30 and on_foot_samples > 30 and traveled > 100, "moving frames bike=%d foot=%d keys=%d distance_m=%.1f" % [ride_samples, on_foot_samples, pressed, traveled / 16.0])
	AutoTest.finish(1 if failed else 0)
