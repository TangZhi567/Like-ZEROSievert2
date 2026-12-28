extends Node
## Picture quality switched in the middle of a raid, the way a player does it: Esc, a click on the line "画质", "继续".
## Looks at the picture at every level and checks that a full round gives the first picture back.
## Arguments: --region=town --tod=dusk

var r: Raid


func _arg(nm: String, def := "") -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--" + nm + "="):
			return a.substr(nm.length() + 3)
	return def


func _dialog() -> Dialog:
	for dn in get_tree().root.find_children("*", "", true, false):
		if dn is Dialog and not dn.is_queued_for_deletion():
			return dn
	return null


func _key(k: Key) -> void:
	for down in [true, false]:
		var e := InputEventKey.new()
		e.keycode = k
		e.physical_keycode = k
		e.pressed = down
		Input.parse_input_event(e)
		await AutoTest.frames(2)


func _click(i: int) -> void:
	var d := _dialog()
	var p: Vector2 = d.get_global_transform_with_canvas() * d._option_rect(i).get_center()
	p = get_viewport().get_screen_transform() * p
	var mv := InputEventMouseMotion.new()
	mv.position = p
	mv.global_position = p
	Input.parse_input_event(mv)
	await AutoTest.frames(2)
	for down in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.position = p
		e.global_position = p
		e.pressed = down
		Input.parse_input_event(e)
		await AutoTest.frames(2)


func run() -> void:
	Game.flags["town"] = true
	Game.raid_region = _arg("region", "town")
	Game.raid_seed = 1037
	Game.raid_tod = _arg("tod", "dusk")
	Game.raid_rain = false
	Game.raid_fog = false
	Main.next = "raid"
	Game.change_scene("res://scenes/main.tscn")
	await AutoTest.seconds(1.2)
	for c in get_tree().current_scene.get_children():
		if c is Raid:
			r = c
	if r.events:
		r.events.set_process(false)
	for e in r.enemies:
		e.set_physics_process(false)
		e.set_process(false)
		e.visible = false
		e.global_position = Vector2(-500, -500)
	if r.map.region == "town":
		for poi in r.map.pois:
			if poi.name == "诊所":
				var lot: Rect2i = poi.rect
				r.player.global_position = r.free_pos_near(r.map.cell_center(Vector2i(lot.get_center().x, lot.end.y + 2)))
	r.player.hp = 100.0
	await AutoTest.seconds(1.5)
	var ok := true
	for k in 4:
		await AutoTest.seconds(0.8)
		var vp := get_tree().root
		AutoTest.log_msg("%s: scale %.2f, msaa %d, fps %d" % [Game.quality_name(), vp.scaling_3d_scale, vp.msaa_3d, Engine.get_frames_per_second()])
		await AutoTest.shot("%d_%s" % [k, ["low", "mid", "high"][Game.quality]])
		if k == 3:
			break
		await _key(KEY_ESCAPE)
		await AutoTest.seconds(0.25)
		var d := _dialog()
		if d == null:
			AutoTest.log_msg("FAIL Esc did not open the pause menu")
			ok = false
			break
		await _click(1)
		d = _dialog()
		var before := Game.quality
		var line := -1
		for i in d.options.size():
			if str(d.options[i][0]).begins_with("画质"):
				line = i
		await _click(line)
		await AutoTest.seconds(0.25)
		d = _dialog()
		var txt := str(d.options[line][0]) if d else "?"
		AutoTest.log_msg("click: %d -> %d, the line says %s" % [before, Game.quality, txt])
		if Game.quality != (before + 2) % 3 or not txt.ends_with(Game.quality_name()):
			AutoTest.log_msg("FAIL the click did not switch the quality")
			ok = false
		if k == 0:
			await AutoTest.shot("menu")
		await _key(KEY_ESCAPE)
		if not get_tree().paused or _dialog() == null:
			AutoTest.log_msg("FAIL Esc from settings must remain paused")
			ok = false
			break
		await _key(KEY_ESCAPE)
		await AutoTest.seconds(0.2)
		if get_tree().paused or _dialog() != null:
			AutoTest.log_msg("FAIL the menu did not close")
			ok = false
	AutoTest.finish(0 if ok and Game.quality == 2 else 1)
