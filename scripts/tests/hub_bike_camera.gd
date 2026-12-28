extends "res://scripts/tests/hub_pause.gd"
## --start=outskirts --autotest=hub_bike_camera. Add --cruise for a minute at the normal zoom,
## --preview for frame grabs or --fixed-fps 60 --write-movie <file> (engine options) to record.
## Independent QA camera. The bike, pose, physics, speed and sound are the release code.
var raid: Raid
var p: Player
var v: Dictionary
var card: Control
var clock := 0.0
var stage := 0
var base := Vector2.ZERO
var worst := 0.0
var switched := false
var travel := 0.0
var old := Vector2.ZERO
var preview := false
var regular := false
var backing_frames := 0
var speed := 0.0
var first := 0


func _card() -> void:
	var rev: bool = raid.transport.backing
	var actual: float = p.velocity.dot(v.dir) / 16.0
	var brief := ["上车", "沿外环公路前进", "刹停后用脚撑地", "回头看路，双脚交替后退", "松开按键，停车", "向前骑行", "按住方向键，车头仍保持原向", "停车下车"]
	var key := ["Q", "W", "S", "S", " ", "W", "S + A", "Q"]
	var ink := Color8(240, 202, 115) if rev else Color8(147, 221, 207)
	var bg := Color(0.035, 0.05, 0.055, 0.92)
	card.draw_rect(Rect2(15, 14, 150, 21),bg)
	card.draw_rect(Rect2(15, 14, 1.7, 21),ink)
	Kit.text(card, Vector2(23, 28), "营地外环    /    自行车实机", Kit.TXT, 10, 0, true)
	card.draw_rect(Rect2(15, 305, 290, 39), bg)
	card.draw_rect(Rect2(15, 305, 1.7, 39), ink)
	Kit.text(card, Vector2(24, 319), "后退" if rev else ("前进" if actual > 0.05 and p.riding() else "静止"), ink, 9, 0, true)
	Kit.text(card, Vector2(65, 319), "%.1f 米 / 秒" % (absf(actual) if p.riding() else 0.0), Kit.TXT, 9)
	Kit.text(card, Vector2(24, 336), key[stage], ink, 11, 0, true)
	Kit.text(card, Vector2(65, 336), brief[stage], Kit.TXT, 10, 0, true)


func _go(action: String, on: bool) -> void:
	if Input.is_action_pressed(action) == on:
		return
	if on:
		Input.action_press(action)
	else:
		Input.action_release(action)


func _drive() -> void:
	if not p.riding():
		return
	var now: float = (Engine.get_physics_frames() - first) / 60.0
	clock = now
	var cam: Camera3D = raid.view3d.cam
	var t := fmod(now, 20.0)
	var near_ := smoothstep(3.25, 5.65, t) * (1.0 - smoothstep(16.8, 19.4, t))
	if not regular:
		raid.view3d.step_back = lerpf(1.0, 0.095, near_)
		var height := exp(lerpf(log(15.84), log(3.35), near_))
		cam.fov = rad_to_deg(2.0 * atan(height / (66.0 * raid.view3d.step_back)))
		cam.rotation_degrees = Vector3(lerpf(-47.0, -22.0, near_), lerpf(45.0, -6.0, near_), 0)
		var fore := Vector3(p.cam_look.x,0,p.cam_look.y) / 16.0
		cam.h_offset = -cam.basis.x.dot(fore) * near_
		cam.v_offset = (0.75 - cam.basis.y.dot(fore)) * near_
		card.queue_redraw()
	# The test uses the game input map. Aim changes continuously in reverse.
	var forward := t < 4.03 or (t >= 11.7 and t < 12.86)
	var back := (t >= 4.03 and t < 10.6) or (t >= 12.86 and t < 19.2)
	if regular:
		var x: float = v.pos.x / 16.0
		if x >= 49.0:
			switched = true
		elif x <= 26.0:
			switched = false
		forward = not switched
		back = switched
	_go("move_up", forward)
	_go("move_down", back)
	_go("move_left", back and t > 12.86)
	p.test_aim = p.global_position + Vector2.from_angle(t * 2.8 if back else 0.0) * 180.0
	stage = 1 if t < 4.03 else (2 if t < 5.5 else (3 if t < 10.6 else (4 if t < 11.7 else (5 if t < 12.86 else (6 if t < 19.2 else 7)))))
	if back and base.is_zero_approx():
		base = v.dir
	elif not back:
		base = Vector2.ZERO
	if back:
		worst = maxf(worst, absf(base.angle_to(v.dir)))
	if raid.transport.backing:
		backing_frames += 1
		speed = maxf(speed, p.velocity.length() / 16.0)
	travel += old.distance_to(v.pos)
	old = v.pos


func run() -> void:
	raid = _raid()
	if not raid.is_outskirts():
		Main.next = "outskirts"
		Game.change_scene("res://scenes/main.tscn")
		await Game.entered
		raid = _raid()
	p = raid.player
	regular = "--cruise" in OS.get_cmdline_user_args()
	preview = "--preview" in OS.get_cmdline_user_args()
	v = raid.transport.fleet[0]
	if not regular:
		raid.hud.visible = false
		var ui := CanvasLayer.new()
		ui.layer = 85
		add_child(ui)
		card = Control.new()
		card.mouse_filter = Control.MOUSE_FILTER_IGNORE
		card.size = Game.VIEW
		card.draw.connect(_card)
		ui.add_child(card)
		raid.view3d.cam.attributes.dof_blur_far_enabled = false
		raid.view3d.cam.attributes.dof_blur_near_enabled = false
	await AutoTest.frames(20)
	AutoTest.log_msg("START n=%d" % Engine.get_frames_drawn())
	await AutoTest.seconds(1.0)
	await _key(KEY_Q)
	_check(p.riding(), "mounted at the gate")
	if not p.riding():
		AutoTest.finish(1)
		return
	await AutoTest.seconds(0.6)
	p.test_aim = p.global_position + Vector2.RIGHT * 180.0
	await AutoTest.frames(3)
	first = Engine.get_physics_frames()
	old = v.pos
	get_tree().process_frame.connect(_drive)
	if regular:
		await preload("res://scripts/tests/frame_window.gd").measure("outskirts", 60.0)
	else:
		for target in [3.8, 4.55, 5.6, 6.35, 7.0, 7.8, 8.5, 9.5, 10.55, 12.2, 13.45, 14.5, 15.1, 16.1, 16.8, 18.05, 19.55]:
			while clock < target:
				await get_tree().process_frame
			AutoTest.log_msg("t=%.2f pos=%s heading=%s" % [clock, v.pos / 16.0, v.dir])
			if preview:
				await AutoTest.shot("pedals")
	get_tree().process_frame.disconnect(_drive)
	for key in ["move_up","move_down","move_left"]:
		_go(key,false)
	_check(worst < 0.001 and backing_frames > 240 and speed > 1.38 and speed < 1.41 and travel > (1600.0 if regular else 600.0), "turn=%.5f reverse=%d speed=%.3f distance_m=%.1f" % [worst, backing_frames, speed, travel / 16.0])
	await AutoTest.seconds(0.4)
	await _key(KEY_Q)
	p.test_aim = p.global_position + Vector2.RIGHT * 28.0
	if not regular:
		card.queue_redraw()
	await AutoTest.seconds(1.3)
	AutoTest.log_msg("END n=%d" % Engine.get_frames_drawn())
	AutoTest.finish(1 if failed else 0)
