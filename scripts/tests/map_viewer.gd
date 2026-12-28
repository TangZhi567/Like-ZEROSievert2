extends Node
## Starts the map viewer (scripts/proto/map_viewer.tscn) and takes a picture of each whole map. Run with --start=none.
## --seed=1037


func run() -> void:
	var v: Node = load("res://scripts/proto/map_viewer.tscn").instantiate()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--seed="):
			v.seed_ = int(a.get_slice("=", 1))
	add_child(v)
	for i in 3:
		if i > 0:
			v.region = i
			v.zoom = 6.5 if i < 2 else 2.0
			v.load_map()
		await AutoTest.seconds(3.0)
		AutoTest.log_msg(v.head.text.get_slice("\n", 0))
		await AutoTest.shot(v.REGIONS[i][0])
	AutoTest.log_msg("PASS")
	AutoTest.finish(0)
