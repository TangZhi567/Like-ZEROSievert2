extends Node
## Pictures of 白塔镇 for looking at it (not part of run_all): one per place, outside and inside, with nobody around.
## Game arguments: --seed=1000 --tod=morning|dusk|night --power=1 --rain=1 --only=<part of a place name> --fog=1

var raid: Raid


func _arg(nm: String, def := "") -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--" + nm + "="):
			return a.substr(nm.length() + 3)
	return def


func _start() -> void:
	Game.raid_region = _arg("region", "town")
	Game.raid_seed = int(_arg("seed", "1000"))
	Game.raid_tod = _arg("tod", "morning")
	Game.raid_rain = _arg("rain") == "1"
	Game.raid_fog = false
	if _arg("power") == "1":
		Game.flags["power"] = true
	Main.next = "raid"
	Game.change_scene("res://scenes/main.tscn")
	await AutoTest.seconds(1.0)
	for c in get_tree().current_scene.get_children():
		if c is Raid:
			raid = c
	raid.fog_enabled = _arg("fog") == "1"
	raid.player.set_physics_process(false)
	for e in raid.enemies:
		e.set_physics_process(false)
		e.set_process(false)
		e.visible = false
		e.global_position = Vector2(-500, -500)


func _at(p: Vector2, nm: String) -> void:
	raid.player.global_position = p
	raid.camera.global_position = p
	await AutoTest.seconds(0.5)
	await AutoTest.shot(nm)


func run() -> void:
	await _start()
	var m: MapData = raid.map
	AutoTest.log_msg("region %s, %d props, %d boxes, %d lights" % [m.region, m.props.size(), m.containers.size(), m.lights.size()])
	var only := _arg("only")
	if only == "":
		await _at(m.player_spawn, "ts_spawn")
	var i := 0
	for poi in m.pois:
		i += 1
		if only != "" and not only in str(poi.name):
			continue
		var r: Rect2i = poi.rect
		var c := m.cell_center(r.get_center())
		AutoTest.log_msg("%02d %s %s" % [i, poi.name, r])
		await _at(raid.free_pos_near(Vector2(c.x, (r.end.y + 2) * 16.0)), "ts_%02d_out" % i)
		if m.inside_at(r.get_center()) > 0 or only != "":
			await _at(raid.free_pos_near(c), "ts_%02d_in" % i)
	if only == "":
		for k in m.places:
			await _at(raid.free_pos_near(m.places[k]), "ts_p_" + k)
	AutoTest.finish(0)
