extends Node
## Not a test: writes the models and the level scenes (LevelBake). Started by tools/bake.ps1, which takes the files over into
## the project. --levels=forest,town,institute,camp --start=none

const SEEDS := {"forest": 1, "town": 1, "institute": 1}
const TITLES := {"forest": "第四林场", "town": "白塔镇", "institute": "白塔研究所", "camp": "守林人营地"}


func run() -> void:
	var list: Array = ["camp", "institute", "forest", "town"]
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--levels="):
			list = Array(a.get_slice("=", 1).split(","))
	ModelLib.off = true
	MapGen.whole = true
	Game.new_game()
	Game.flags["power"] = false
	var bad := 0
	for nm: String in list:
		Game.raid_region = nm
		Game.raid_seed = SEEDS.get(nm, 1)
		Game.raid_tod = "morning"
		Game.raid_rain = false
		Game.raid_fog = false
		Main.next = "hub" if nm == "camp" else "raid"
		Game.change_scene("res://scenes/main.tscn")
		await AutoTest.seconds(1.5)
		var r: Raid = null
		for c in get_tree().current_scene.get_children():
			if c is Raid:
				r = c
		var t := Time.get_ticks_msec()
		var said := LevelBake.new().save(r, nm, TITLES[nm])
		AutoTest.log_msg("%s, %d ms" % [said, Time.get_ticks_msec() - t])
		bad += int(not said.begins_with("OK"))
	AutoTest.log_msg("PASS" if bad == 0 else "FAILED")
	AutoTest.finish(bad)
