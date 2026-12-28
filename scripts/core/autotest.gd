extends Node
## Automated test driver. Run:
##   godot --path . -- --autotest=<name> [--shots=<dir>]
## Scenarios live in res://scripts/tests/<name>.gd and extend TestScenario.
## Screenshots are saved to res://test_shots/<name>_<n>.png

var active := false
var scenario_name := ""
var shot_dir := "res://test_shots"
var _shot_n := 0
var log_lines: PackedStringArray = []


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--autotest="):
			scenario_name = a.get_slice("=", 1)
			active = true
		elif a.begins_with("--shots="):
			shot_dir = a.get_slice("=", 1)
	if not active:
		return
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(shot_dir))
	var path := "res://scripts/tests/%s.gd" % scenario_name
	if not ResourceLoader.exists(path):
		push_error("no scenario " + path)
		get_tree().quit(2)
		return
	var scr: Script = load(path)
	if scr == null or not scr.can_instantiate():
		push_error("scenario failed to compile")
		get_tree().quit(4)
		return
	var sc = scr.new()
	add_child(sc)
	# hard timeout (--limit=600: the long video scenarios)
	var limit := 120.0
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--limit="):
			limit = float(a.get_slice("=", 1))
	get_tree().create_timer(limit, true, false, true).timeout.connect(func():
		log_msg("TIMEOUT")
		finish(3))
	_start_scenario.call_deferred(sc)


func _start_scenario(sc: Node) -> void:
	if Game.entering:
		await Game.entered
	sc.run()


func log_msg(s: String) -> void:
	print("[autotest] ", s)
	log_lines.append(s)


func shot(label: String = "") -> void:
	if DisplayServer.get_name() == "headless":      # nothing is drawn: the frame signal never comes
		return
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	var fn := "%s/%s_%02d%s.png" % [shot_dir, scenario_name, _shot_n, ("_" + label) if label != "" else ""]
	_shot_n += 1
	img.save_png(ProjectSettings.globalize_path(fn))
	log_msg("shot " + fn)


func frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func seconds(t: float) -> void:
	# counted in physics steps: a slow frame must not outrun the game
	for i in ceili(t * Engine.physics_ticks_per_second):
		await get_tree().physics_frame


## For tests of one thing: the work before a quest's own goal is done / all of the work after it is.
func to_core(id: String) -> void:
	_part_to(id, Quests.core(Quests.get_def(id)))


func past(id: String) -> void:
	if Game.core_met(id):
		_part_to(id, Quests.parts(Quests.get_def(id)))


func _part_to(id: String, part: int) -> void:
	var q := Game.quest_entry(id)
	if not q.is_empty() and int(q.get("part", 0)) < part:
		q["part"] = part
		q.erase("n")
		q.erase("seen")


func finish(code: int = 0) -> void:
	var f := FileAccess.open(ProjectSettings.globalize_path(shot_dir + "/%s_log.txt" % scenario_name), FileAccess.WRITE)
	if f:
		f.store_string("\n".join(log_lines))
	Game.quit_game(code)
