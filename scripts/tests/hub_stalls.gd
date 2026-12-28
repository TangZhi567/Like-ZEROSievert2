extends Node
## Exercise the first and second visits to each camp panel, without taking
## screenshots or polling GPU readback while the timings are collected.
var label := "startup"
var last := 0
var pre := 0
var post := 0
var peak := {}
var rows: Array[String] = []


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	get_tree().process_frame.connect(_sample)
	RenderingServer.frame_pre_draw.connect(func(): pre = Time.get_ticks_usec())
	RenderingServer.frame_post_draw.connect(func(): post = Time.get_ticks_usec())


func _sample() -> void:
	var now := Time.get_ticks_usec()
	if last != 0:
		var ms := (now - last) * 0.001
		peak[label] = maxf(peak.get(label, 0.0), ms)
		if ms >= 24.0 and rows.size() < 60 and last <= pre and pre <= post and post <= now:
			rows.append("%s %.2f ms  process=%.2f draw=%.2f next=%.2f" % [label, ms,
				(pre - last) * 0.001, (post - pre) * 0.001, (now - post) * 0.001])
	last = now


func run() -> void:
	if Game.entering:
		await Game.entered
	label = "camp_start"
	await AutoTest.seconds(1.5)
	Game.save_path = AutoTest.shot_dir.path_join("stalls_save.json")
	var r: Raid
	for node in get_tree().current_scene.get_children():
		if node is Raid:
			r = node
	var h = r.hud
	var actions := {
		"pause": func(): h._pause_menu(),
		"pack": func(): h.open_inventory(null),
		"stash": func(): h.hub_interact({"kind": "stash"}),
		"quests": func(): h.open_quests(),
		"skills": func(): h.open_skills(),
		"trader": func(): h._npc_dialog("trader"),
		"shop": func():
			var shop := TraderUI.new()
			shop.raid = r
			h._open_modal(shop),
		"deploy": func(): h._deploy_dialog(),
		"map": func(): h.big_map = true,
	}
	for loop in 2:
		for action in actions:
			label = "%d_%s" % [loop, action]
			actions[action].call()
			await AutoTest.frames(14)
			label += "_close"
			if h.inv_ui:
				h.inv_ui.close()
			else:
				h.big_map = false
			await AutoTest.frames(8)
		label = "walk%d" % loop
		r.player.test_move = Vector2.RIGHT if loop == 0 else Vector2.LEFT
		await AutoTest.seconds(1.5)
		r.player.test_move = Vector2.ZERO
	label = "settings"
	h._pause_menu()
	h.inv_ui.choose(1)
	await AutoTest.frames(10)
	for i in 3:
		label = "quality%d" % i
		Game.cycle_quality()
		await AutoTest.frames(20)
	h.inv_ui.close()
	await AutoTest.frames(12)
	if "--field" in OS.get_cmdline_user_args():
		await _field()
	get_tree().process_frame.disconnect(_sample)
	for row in rows:
		AutoTest.log_msg("spike " + row)
	AutoTest.log_msg("peak " + str(peak))
	AutoTest.finish()


func _field() -> void:
	label = "load_forest"
	Game.raid_region = "forest"
	Game.raid_seed = 1037
	Game.raid_tod = "morning"
	Game.raid_rain = false
	Game.raid_fog = false
	Main.next = "raid"
	Game.change_scene("res://scenes/main.tscn")
	if Game.entering:
		await Game.entered
	label = "field_start"
	await AutoTest.seconds(1.5)
	var r: Raid
	for c in get_tree().current_scene.get_children():
		if c is Raid:
			r = c
	var p := r.player
	for i in 3:
		if p.dead:
			break
		for dir: Vector2 in [Vector2.RIGHT, Vector2.DOWN, Vector2.LEFT, Vector2.UP]:
			label = "field_walk"
			p.test_move = dir
			p.test_aim = p.global_position + dir * 140
			await AutoTest.seconds(1.0)
		p.test_move = Vector2.ZERO
		if p.dead:
			break
		label = "field_switch"
		p.switch_slot(1)
		await AutoTest.seconds(0.45)
		p.switch_slot(0)
		await AutoTest.seconds(0.45)
		label = "field_pack"
		r.hud.open_inventory(null)
		await AutoTest.seconds(0.35)
		if r.hud.inv_ui is InvUI:
			r.hud.inv_ui.close()
		await AutoTest.seconds(0.3)
		label = "field_shoot"
		p.test_fire = true
		await AutoTest.seconds(0.65)
		p.test_fire = false
		label = "field_reload"
		p.request_reload()
		await AutoTest.seconds(2.7)
	AutoTest.log_msg("field shots=%d dead=%s" % [r.shots, p.dead])
