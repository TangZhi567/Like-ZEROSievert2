extends Node
## Closing the window mid-raid must count as abandoning the raid, not as a free extraction:
## carried gear is lost and the result is saved. Uses a throwaway profile.

var failed := false


func _check(ok: bool, label: String) -> void:
	AutoTest.log_msg(("ok " if ok else "FAIL ") + label)
	failed = failed or not ok


func _raid() -> Raid:
	for c in get_tree().current_scene.get_children():
		if c is Raid and c.mode == "raid":
			return c
	return null


func run() -> void:
	Game.save_path = AutoTest.shot_dir.path_join("window_close_test.json")
	await AutoTest.frames(6)
	_check(not get_tree().auto_accept_quit, "window close is handled by the game")
	Game.new_game()
	Game.stash.add("bandage", 3)
	var bandages: int = Game.stash.count("bandage")
	Game.save_game()
	var deaths_before: int = Game.stats.deaths
	_check(not Game.gear.get("w0", {}).is_empty(), "leaves camp with gear")
	Game.raid_seed = 6192
	Main.next = "raid"
	Game.change_scene("res://scenes/main.tscn")
	if Game.entering:
		await Game.entered
	await AutoTest.frames(4)
	var r := _raid()
	_check(r != null and r.state == "play" and r.player != null and not r.player.dead, "started a raid")
	if r == null or r.player == null:
		AutoTest.finish(1)
		return
	var main: Node = get_tree().current_scene
	# The OS close button: the current scene root receives NOTIFICATION_WM_CLOSE_REQUEST.
	main.notification(NOTIFICATION_WM_CLOSE_REQUEST)
	_check(Game.quitting, "quit requested")
	_check(r.state == "dead" and r.player.dead, "closing the window dies in the raid")
	_check(Game.last_result.get("success", true) == false, "raid settled as failed")
	_check(Game.load_game() and Game.gear.get("w0", {}).is_empty() and Game.gear.get("armor", {}).is_empty() and Game.stash.count("bandage") == bandages,
		"carried gear lost, camp stash kept on disk")
	_check(Game.stats.deaths == deaths_before + 1, "death recorded on disk")
	AutoTest.finish(1 if failed else 0)