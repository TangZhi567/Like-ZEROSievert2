extends Node
## Pictures of what Land3D has worked out: heights and stuffs of the whole map, from above. Not part of run_all.
## --region=forest|town|hub --seed=1037

func run() -> void:
	var arg := {"region": "forest", "seed": "1037"}
	for a in OS.get_cmdline_user_args():
		for k: String in arg:
			if a.begins_with("--%s=" % k):
				arg[k] = a.get_slice("=", 1)
	Game.flags["town"] = true
	Game.raid_region = "forest" if arg.region == "hub" else arg.region
	Game.raid_seed = int(arg.seed)
	Game.raid_tod = "morning"
	load("res://scripts/main.gd").next = "hub" if arg.region == "hub" else "raid"
	Game.change_scene("res://scenes/main.tscn")
	await AutoTest.seconds(1.0)
	var r: Raid = null
	for c in get_tree().current_scene.get_children():
		if c is Raid:
			r = c
	var land: Land3D = r.view3d.scenery.land
	var names := ["land", "mats", "veg"]
	for i in 3:
		var f := FileAccess.open(ProjectSettings.globalize_path("%s/landmap_%s.bin" % [AutoTest.shot_dir, names[i]]), FileAccess.WRITE)
		f.store_buffer(land.gpu.rd.texture_get_data(land.raw[i], 0))
	AutoTest.log_msg("%s %d x %d" % [arg.region, land.w, land.h])
	AutoTest.finish(0)
