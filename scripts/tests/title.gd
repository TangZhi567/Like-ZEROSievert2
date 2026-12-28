extends Node
## Title menu over the slowly panned 3D camp, worked with real keys and clicks: nothing closes it, the quality it names is
## the real one, a new game asks before it takes the place of a save, and a save that cannot be read is said to be so.
## Writes its saves into the system's temp folder, never where the player's are.

var bad := 0
var dir := ""


func _check(ok: bool, what: String) -> void:
	AutoTest.log_msg(("ok   " if ok else "FAIL ") + what)
	if not ok:
		bad += 1


func _title() -> Dialog:
	for dn in get_tree().root.find_children("*", "", true, false):
		if dn is Dialog and dn.get("backdrop") != null and not dn.is_queued_for_deletion():
			return dn
	return null


func _words() -> Array:
	var t := _title()
	return t.options.map(func(o): return o[0]) if t else []


func _key(k: Key) -> void:
	for down in [true, false]:
		var e := InputEventKey.new()
		e.keycode = k
		e.physical_keycode = k
		e.pressed = down
		Input.parse_input_event(e)
		await AutoTest.frames(2)


func _click(word: String, twice := false) -> void:
	var d := _title()
	var i := -1
	for n in d.options.size():
		if str(d.options[n][0]).begins_with(word):
			i = n
	if i < 0:
		_check(false, "there is a line '%s' to click on" % word)
		return
	var p: Vector2 = d.get_global_transform_with_canvas() * d._option_rect(i).get_center()
	p = get_viewport().get_screen_transform() * p
	for n in 2 if twice else 1:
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


func _file(nm: String) -> bool:
	return FileAccess.file_exists(dir + nm)


func _write(nm: String, s: String) -> void:
	var f := FileAccess.open(dir + nm, FileAccess.WRITE)
	f.store_string(s)
	f.close()


## Back to the title, as after a start of the game.
func _restart() -> void:
	Game.new_game()
	Game.save_note = ""
	Main.first = false
	Main.next = "title"
	Game.change_scene("res://scenes/main.tscn")
	await AutoTest.seconds(1.8)


func _in_camp() -> bool:
	for c in get_tree().current_scene.get_children():
		if c is Raid:
			return _title() == null and c.is_hub()
	return false


func run() -> void:
	dir = OS.get_temp_dir().replace("\\", "/").path_join("greypine_title_test") + "/"
	DirAccess.make_dir_recursive_absolute(dir)
	for f in DirAccess.get_files_at(dir):
		DirAccess.remove_absolute(dir + f)
	Game.save_path = dir + "save.json"
	await AutoTest.seconds(2.2)
	await AutoTest.shot("title")
	# without a save
	await _restart()
	_check(_words().size() == 3 and _words()[0] == "新的开始", "no save: no line to go on")
	for k in [KEY_ESCAPE, KEY_E, KEY_TAB, KEY_I]:
		await _key(k)
		_check(_title() != null and _words().size() == 3, "the menu stays after %s" % OS.get_keycode_string(k))
	for q in 3:
		Game.set_quality(q, false)
		await AutoTest.frames(2)
		_check("画质：" + Game.quality_name() in _words(), "the quality set from outside is the one it names: %s" % Game.quality_name())
	for n in 3:
		await _click("画质")
		_check("画质：" + Game.quality_name() in _words(), "a click: %s" % Game.quality_name())
	await _click("新的开始")
	await AutoTest.seconds(1.5)
	_check(_in_camp(), "no save: a new game starts at once")
	_check(_file("save.json") and not _file("save_old.json"), "and is saved")
	# what is saved comes back, and the one before it is kept
	Game.money = 4321
	Game.save_game()
	Game.money = 5555
	Game.save_game()
	_check(Game.read_save(dir + "save.json").get("money", 0) == 5555.0 and Game.read_save(dir + "save_backup.json").get("money", 0) == 4321.0
		and not _file("save.json.new"), "the save before stays as the backup")
	await _restart()
	_check(_words().size() == 4 and _words()[0] == "继续" and Game.money == 5555, "with a save: the line to go on, and the camp behind it is the saved one")
	await _click("新的开始")
	_check(_words() == ["重新开始", "返回"], "a new game asks first")
	await AutoTest.shot("title_ask")
	await _key(KEY_ESCAPE)
	_check(_words().size() == 4, "Esc goes back to the menu")
	await _click("新的开始", true)
	_check(_words().size() == 4 and Game.read_save(dir + "save.json").get("money", 0) == 5555.0, "a double click does no harm")
	await _key(KEY_2)
	await _key(KEY_2)
	_check(_words().size() == 4, "nor does the key pressed twice")
	await _click("继续")
	await AutoTest.seconds(1.5)
	_check(_in_camp() and Game.money == 5555, "going on")
	await _restart()
	await _click("新的开始")
	await _click("重新开始")
	await AutoTest.seconds(1.5)
	_check(_in_camp() and Game.money == 18000, "a new game after all")
	_check(Game.read_save(dir + "save_old.json").get("money", 0) == 5555.0 and not _file("save_backup.json"), "the old one is put aside")
	# saves that cannot be read
	Game.money = 777
	Game.save_game()
	Game.save_game()
	_write("save.json", JSON.stringify({"v": 1, "money": 5}).left(12))
	await _restart()
	_check(Game.money == 777 and Game.save_note != "" and _words()[0] == "继续", "cut off: the backup is used (%s)" % Game.save_note)
	_check(_file("save_broken.json"), "the broken one is kept")
	await AutoTest.shot("title_backup")
	_write("save.json", "{}")
	_write("save_backup.json", "[1, 2")
	await _restart()
	_check(Game.money == 18000 and Game.save_note != "" and _words()[0] != "继续", "both unreadable: it says so (%s)" % Game.save_note)
	await AutoTest.shot("title_broken")
	for f in DirAccess.get_files_at(dir):
		DirAccess.remove_absolute(dir + f)
	DirAccess.remove_absolute(dir)
	AutoTest.log_msg("PASS" if bad == 0 else "FAILED: %d" % bad)
	AutoTest.finish(0 if bad == 0 else 1)
