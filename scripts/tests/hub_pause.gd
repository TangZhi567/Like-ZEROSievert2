extends Node
## Navigate the actual modal via in-game input, never the OS keyboard.
var failed := false


func _check(condition: bool, label: String) -> void:
	AutoTest.log_msg(("ok " if condition else "FAIL ") + label)
	failed = failed or not condition


func _key(code: Key) -> void:
	for down in [true, false]:
		var key := InputEventKey.new()
		key.keycode = code
		key.physical_keycode = code
		key.pressed = down
		Input.parse_input_event(key)
		await AutoTest.frames(2)


func _click(d: Dialog, at: Vector2) -> void:
	var p := get_viewport().get_screen_transform() * (d.get_global_transform_with_canvas() * at)
	var move := InputEventMouseMotion.new()
	move.position = p
	move.global_position = p
	Input.parse_input_event(move)
	await AutoTest.frames(2)
	for down in [true, false]:
		var button := InputEventMouseButton.new()
		button.button_index = MOUSE_BUTTON_LEFT
		button.position = p
		button.global_position = p
		button.pressed = down
		Input.parse_input_event(button)
		await AutoTest.frames(2)


func _raid() -> Raid:
	for c in get_tree().current_scene.get_children():
		if c is Raid:
			return c
	return null


func run() -> void:
	await AutoTest.seconds(0.7)
	var r := _raid()
	var path := AutoTest.shot_dir.path_join("fps_test.cfg")
	var cfg := ConfigFile.new()
	cfg.set_value("video", "quality", 1)
	cfg.set_value("audio", "volume", 3)
	cfg.save(path)
	Game.save_path = AutoTest.shot_dir.path_join("pause_test.json")
	await _key(KEY_ESCAPE)
	var d = r.hud.inv_ui
	if not d is Dialog:
		_check(false, "pause menu opens")
		AutoTest.finish(1)
		return
	_check(d.page == "home" and d.options.size() == 4 and get_tree().paused, "four pause actions")
	await AutoTest.shot("home")
	await _click(d, d._option_rect(1).get_center())
	_check(d.page == "settings" and d.options.size() == 7 and "显示帧率" in d.options[4][0] and "帧率上限" in d.options[5][0] and "高画质偏好" in d.options[6][0], "settings page")
	await AutoTest.shot("settings_off")
	var v := Sfx.volume_i
	await _key(KEY_LEFT)
	_check(Sfx.volume_i == posmod(v - 1, Sfx.VOLUMES.size()), "left decreases volume")
	await _key(KEY_RIGHT)
	_check(Sfx.volume_i == v, "right restores volume")
	var sh := Game.shake_i
	var row: Rect2 = d._option_rect(2)
	await _click(d, Vector2(row.end.x - 77, row.get_center().y))
	_check(Game.shake_i == posmod(sh - 1, Game.SHAKES.size()), "left arrow decreases shake")
	await _click(d, Vector2(row.end.x - 11, row.get_center().y))
	_check(Game.shake_i == sh, "right arrow restores shake")
	await _click(d, d._option_rect(4).get_center())
	await AutoTest.seconds(1.2)
	_check(Game.frame_stats_enabled() and d.options[4][0].ends_with("开"), "FPS on via click")
	_check(cfg.load(path) == OK and cfg.get_value("video", "show_fps", false) and cfg.get_value("video", "quality") == 1 and cfg.get_value("audio", "volume") == 3, "FPS saved without changing other settings")
	await AutoTest.shot("settings_on")
	var limit := Engine.max_fps
	await _key(KEY_6)
	_check(Engine.max_fps != limit and cfg.load(path) == OK and cfg.get_value("video", "max_fps") == Engine.max_fps and cfg.get_value("video", "show_fps"), "render cap saved separately")
	await _key(KEY_LEFT)
	_check(Engine.max_fps == limit and Engine.physics_ticks_per_second == 60 and get_tree().paused, "cap restored without changing physics or pause")
	for i in Game.FRAME_LIMITS.size():
		await _key(KEY_RIGHT)
	_check(Engine.max_fps == limit, "frame limit options wrap")
	var vp := get_tree().root
	_check(not Game.fine_shadows and vp.msaa_3d == Viewport.MSAA_DISABLED and vp.scaling_3d_scale == 1.0, "native high uses smooth sampling")
	await _key(KEY_7)
	_check(Game.fine_shadows and vp.msaa_3d == Viewport.MSAA_4X and cfg.load(path) == OK and cfg.get_value("video", "fine_shadows"), "fine sampling available and persisted")
	await _key(KEY_LEFT)
	_check(not Game.fine_shadows and Engine.max_fps == limit and vp.msaa_3d == Viewport.MSAA_DISABLED and Game.frame_stats_enabled(), "smooth mode restored without touching cap or stats")
	await _key(KEY_F3)
	_check(not Game.frame_stats_enabled() and d.options[4][0].ends_with("关"), "F3 sync")
	_check(cfg.load(path) == OK and not cfg.get_value("video", "show_fps", true), "F3 off saved")
	_check(cfg.get_value("video", "max_fps") == limit and Engine.max_fps == limit, "F3 preserves frame cap")
	await _key(KEY_5)
	_check(Game.frame_stats_enabled() and d.options[4][0].ends_with("开"), "FPS on via shortcut")
	await _click(d, d._back_rect().get_center())
	_check(get_tree().paused and d.page == "home" and d.selected == 1, "back leaves game paused and selects settings")
	await _key(KEY_ENTER)
	_check(d.page == "settings", "Enter reopens settings")
	await _key(KEY_ESCAPE)
	_check(get_tree().paused and d.page == "home" and r.hud.inv_ui == d, "settings Esc returns without replacing modal")
	await _key(KEY_ESCAPE)
	_check(not get_tree().paused and r.hud.inv_ui == null and Game.frame_stats_enabled(), "resume with FPS still shown")
	await _key(KEY_F3)
	_check(not Game.frame_stats_enabled(), "F3 off during play")
	await _key(KEY_ESCAPE)
	await _key(KEY_DOWN)
	await _key(KEY_DOWN)
	await _key(KEY_ENTER)
	_check(not get_tree().paused and not Game.read_save(Game.save_path).is_empty(), "camp save via keyboard")
	Main.next = "raid"
	Game.raid_seed = 1037
	Game.change_scene("res://scenes/main.tscn")
	await AutoTest.seconds(1.2)
	r = _raid()
	await _key(KEY_ESCAPE)
	d = r.hud.inv_ui
	var t := r.raid_time
	await AutoTest.shot("raid_pause")
	await _key(KEY_3)
	_check(d.page == "confirm" and not r.player.dead, "abandon requires confirmation")
	await AutoTest.shot("confirm")
	await _key(KEY_ESCAPE)
	await _key(KEY_4)
	_check(d.page == "confirm" and not r.player.dead, "quit requires confirmation")
	await _key(KEY_1)
	_check(get_tree().paused and d.page == "home" and not r.player.dead and r.raid_time == t, "cancel without losing time or gear")
	await _key(KEY_1)
	_check(not get_tree().paused and r.hud.inv_ui == null, "resume action")
	await _key(KEY_ESCAPE)
	await _key(KEY_3)
	await _key(KEY_2)
	_check(not get_tree().paused and r.player.dead, "confirmed abandonment ends the raid")
	AutoTest.finish(1 if failed else 0)
