extends Node
## Mouse wheel zooms the 3D camera lens around the same look-at point, clamps at both ends,
## and keeps the projection used by aiming in sync.

var r: Raid
var bad := 0


func _check(ok: bool, what: String) -> void:
	if not ok:
		bad += 1
		AutoTest.log_msg("FAIL " + what)


func _wheel(btn: MouseButton) -> void:
	var ev := InputEventMouseButton.new()
	ev.button_index = btn
	ev.pressed = true
	get_viewport().push_input(ev)


func _screen_gap() -> float:
	var v: View3D = r.view3d
	var p: Vector2 = r.player.global_position
	return v.screen_of(p + Vector2(-40, 0), View3D.GUN_H).distance_to(v.screen_of(p + Vector2(40, 0), View3D.GUN_H))


func run() -> void:
	Game.raid_region = "forest"
	Game.raid_seed = 1037
	Game.raid_tod = "morning"
	Game.raid_rain = false
	Game.raid_fog = false
	load("res://scripts/main.gd").next = "raid"
	Game.change_scene("res://scenes/main.tscn")
	await AutoTest.seconds(1.0)
	for c in get_tree().current_scene.get_children():
		if c is Raid:
			r = c
	_check(r != null and r.view3d != null, "a raid booted")
	if r == null:
		AutoTest.finish(1)
		return
	for e in r.enemies.duplicate():
		if is_instance_valid(e):
			e.queue_free()
	r.enemies.clear()
	await AutoTest.seconds(0.25)
	var v: View3D = r.view3d
	var cam: Camera3D = v.cam
	var gap0 := _screen_gap()
	_check(is_equal_approx(v.zoom, 1.0) and is_equal_approx(cam.fov, View3D.FOV), "default lens zoom=%.2f fov=%.2f" % [v.zoom, cam.fov])

	for i in 24:
		_wheel(MOUSE_BUTTON_WHEEL_UP)
	await AutoTest.seconds(0.6)
	var gap_in := _screen_gap()
	_check(is_equal_approx(v.zoom_target, View3D.ZOOM_MAX) and absf(v.zoom - View3D.ZOOM_MAX) < 0.01, "wheel up clamps at max zoom=(%.2f target=%.2f)" % [v.zoom, v.zoom_target])
	_check(cam.fov < View3D.FOV - 1.0, "zoom in narrows fov=%.2f" % cam.fov)
	_check(gap_in > gap0 * 1.4, "zoom in enlarges picture gap %.1f -> %.1f" % [gap0, gap_in])
	var aim_pt := v.mouse_world()
	_check(aim_pt.is_finite(), "aim point stays finite while zoomed in")

	for i in 40:
		_wheel(MOUSE_BUTTON_WHEEL_DOWN)
	await AutoTest.seconds(0.6)
	var gap_out := _screen_gap()
	_check(is_equal_approx(v.zoom_target, View3D.ZOOM_MIN) and absf(v.zoom - View3D.ZOOM_MIN) < 0.01, "wheel down clamps at min zoom=(%.2f target=%.2f)" % [v.zoom, v.zoom_target])
	_check(cam.fov > View3D.FOV + 1.0, "zoom out widens fov=%.2f" % cam.fov)
	_check(gap_out < gap0 * 0.85, "zoom out shrinks picture gap %.1f -> %.1f" % [gap0, gap_out])

	# wheel scrolls UI lists instead of zooming while a panel is open
	var before := v.zoom_target
	r.ui_open = true
	for i in 3:
		_wheel(MOUSE_BUTTON_WHEEL_UP)
	await AutoTest.seconds(0.1)
	_check(is_equal_approx(v.zoom_target, before), "wheel does not zoom while UI is open")
	r.ui_open = false
	AutoTest.log_msg("cam_zoom %s (%d problems)" % ["PASS" if bad == 0 else "FAIL", bad])
	AutoTest.finish(0 if bad == 0 else 1)