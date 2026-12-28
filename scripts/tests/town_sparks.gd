extends Node
## Pictures of the overhead lines and their damaged spots (Wires3D): each spot while it throws sparks, and one a moment
## later. Not part of run_all.  --region=town|forest|hub --seed=1037 --tod=night|dusk|morning --rain=1 --power=1

var raid: Raid


func _arg(nm: String, def := "") -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--" + nm + "="):
			return a.substr(nm.length() + 3)
	return def


func run() -> void:
	var region := _arg("region", "town")
	if region == "hub":
		Main.next = "hub"
	else:
		Game.raid_region = region
		Game.raid_seed = int(_arg("seed", "1037"))
		Game.raid_tod = _arg("tod", "dusk")
		Game.raid_rain = _arg("rain") == "1"
		Game.raid_fog = false
		Game.flags["town"] = true
		if _arg("power") == "1":
			Game.flags["power"] = true
		Main.next = "raid"
	Game.change_scene("res://scenes/main.tscn")
	await AutoTest.seconds(1.2)
	for c in get_tree().current_scene.get_children():
		if c is Raid:
			raid = c
	raid.player.set_physics_process(false)
	raid.fog_enabled = false
	for e in raid.enemies:
		e.set_physics_process(false)
		e.set_process(false)
		e.visible = false
		e.global_position = Vector2(-500, -500)
	var w: Wires3D = null
	for n in raid.view3d.find_children("*", "", true, false):
		if n is Wires3D:
			w = n
	if w == null:
		AutoTest.log_msg("no wires on this map")
		AutoTest.finish(1)
		return
	AutoTest.log_msg("%d poles, %d places that could spark, %d that do" % [w.poles.size(), w.hot.size(), w.spots.size()])
	for s: Wires3D.Spot in w.spots:
		s.wait = 1e6
	var i := 0
	for s: Wires3D.Spot in w.spots:
		i += 1
		AutoTest.log_msg("spot %d at %.1f %.1f %.1f, falls to %.2f" % [i, s.p.x, s.p.y, s.p.z, s.floor_])
		var at := raid.free_pos_near(Vector2(s.p.x - 0.658 * s.p.y + 1.0, s.p.z - 0.658 * s.p.y + 2.0) * 16.0)
		raid.player.global_position = at
		raid.camera.global_position = at
		await AutoTest.seconds(0.6)
		w.burst(s)
		await AutoTest.seconds(0.09)
		await AutoTest.shot("spark_%d_a" % i)
		w.burst(s)
		await AutoTest.seconds(0.4)
		await AutoTest.shot("spark_%d_b" % i)
	AutoTest.finish(0)
