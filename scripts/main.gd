class_name Main
extends Node
## Entry point: routes to the camp (hub) or a raid.

static var next := "hub"
static var first := true


func _ready() -> void:
	get_tree().auto_accept_quit = false      # closing the window goes through _close_requested
	if Game.stash == null:
		Game.new_game()
	var target := next
	if first:
		first = false
		target = "title"
		if AutoTest.active:
			target = "outskirts" if AutoTest.scenario_name == "outskirts" else ("hub" if AutoTest.scenario_name.begins_with("outskirts") or AutoTest.scenario_name.get_slice("_", 0) in ["hub", "story", "side", "town"] else ("title" if AutoTest.scenario_name == "title" else "raid"))
			if AutoTest.scenario_name.begins_with("iso"):
				target = "iso"
		for a in OS.get_cmdline_user_args():
			if a.begins_with("--start="):
				target = a.get_slice("=", 1)
	if target == "none":       # tests that bring their own stage (scripts/tests/lab.gd)
		return
	Game.playing = target != "title"
	if target == "hub" and Story.ending() != "" and not Game.flags.get("ending_seen", false):
		target = "ending"
	if target != "iso" and DisplayServer.get_name() != "headless":
		if not Game.entering:
			await Game.begin_entry(target)
		Game.entry_layer.begin(target)
		InvUI.warm_preview()
		Guns3D.prepare_equipment()
		await Icons.warm()
		while Sfx._coming:
			await get_tree().process_frame
		Game.entry_layer.mark(1)
		await RenderingServer.frame_post_draw
		await get_tree().process_frame
	_build_scene(target)
	Game.finish_entry()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		_close_requested()


## Closing the window mid-raid counts as abandoning the raid, the same as quitting from the pause
## menu: carried gear and loot are lost and the result is saved. Otherwise Alt+F4 would be a free
## extraction. Camp, title and already-finished raids just close.
func _close_requested() -> void:
	if Game.quitting:
		return
	for c in get_children():
		if c is Raid and c.mode == "raid" and not c.title_mode and c.state == "play":
			if c.player and not c.player.dead:
				c.player.hp = 0.0
				c.player.die(null)
			break
	Game.quit_game()


func _build_scene(target: String) -> void:
	if target == "ending":
		var back := Raid.new()
		back.mode = "hub"
		back.title_mode = true
		add_child(back)
		var el := CanvasLayer.new()
		el.layer = 20
		add_child(el)
		el.add_child(load("res://scripts/ui/ending.gd").new())
		return
	if target == "iso":
		add_child(load("res://scripts/proto/iso_proto.gd").new())
		return
	if target == "title":
		# the player's own camp, slowly panned, behind the title menu
		if Game.has_save() and (not AutoTest.active or Game.save_path != Game.SAVE_PATH):
			Game.load_game()
		var bg := Raid.new()
		bg.mode = "hub"
		bg.title_mode = true
		add_child(bg)
		var tl: Control = load("res://scripts/ui/title.gd").new()
		tl.set("backdrop", true)
		var layer := CanvasLayer.new()
		layer.layer = 20
		add_child(layer)
		layer.add_child(tl)
		return
	var r := Raid.new()
	r.mode = "outskirts" if target == "outskirts" else ("raid" if target == "raid" else "hub")
	add_child(r)
