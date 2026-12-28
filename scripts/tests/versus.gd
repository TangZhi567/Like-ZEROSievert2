extends Node
## Scenes laid out like the official pictures of the game we take as a model, to put them side by side.
## Not part of run_all. Game arguments:
## --what=farm|yard|camp|room|snow   --seed=   --tod=   --at=x,y (cells from the place's middle)   --aim=x,y
## --poi=<name of the place>   --hud=1   --foes=0

var r: Raid
var args := {}


func _arg(nm: String, def := "") -> String:
	return args.get(nm, def)


func _vec(nm: String, def: Vector2) -> Vector2:
	if not args.has(nm):
		return def
	var q: PackedStringArray = str(args[nm]).split(",")
	return Vector2(float(q[0]), float(q[1]))


func _goto(next: String) -> void:
	Main.next = next
	Game.change_scene("res://scenes/main.tscn")
	await AutoTest.seconds(1.0)
	r = null
	for c in get_tree().current_scene.get_children():
		if c is Raid:
			r = c
	if r.events:
		r.events.set_process(false)
	r.ui_layer.visible = _arg("hud") == "1"


## Everybody who lives here goes away; the picture gets its own people.
func _empty() -> void:
	for e in r.enemies:
		if is_instance_valid(e):
			e.process_mode = Node.PROCESS_MODE_DISABLED
			e.global_position = Vector2(-600, -600)


func _man(kind: String, at: Vector2, look: Vector2, wid := "kr7", torch := false) -> Actor:
	var a := r.spawn_ai(kind, at, 90, wid)
	a.aim_dir = look.normalized()
	if a is Raider:
		a.torch = torch
	a.set_physics_process(false)
	return a


func _middle(poi_name: String) -> Vector2:
	for q in r.map.pois:
		if q.name == poi_name:
			return Vector2(q.rect.get_center()) * MapData.CELL
	if r.map.places.has(poi_name):
		return r.map.places[poi_name]
	return Vector2.INF


func run() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--") and "=" in a:
			args[a.get_slice("=", 0).substr(2)] = a.get_slice("=", 1)
	Game.flags["town"] = true
	Game.flags["power"] = true
	Game.raid_rain = _arg("rain") == "1"
	Game.raid_fog = false
	AutoTest.log_msg("sound: " + AudioServer.get_driver_name())
	match _arg("what", "farm"):
		"farm":
			await _farm()
		"yard":
			await _yard()
		"camp":
			await _camp()
		"room":
			await _room()
		"snow":
			await _snow()
	AutoTest.finish(0)


func _raid(region: String, tod: String, place: String) -> Vector2:
	Game.raid_region = region
	Game.raid_tod = _arg("tod", tod)
	var sd := int(_arg("seed", "0"))
	if sd == 0:
		sd = 500
		for s in 60:
			var have := false
			for q in MapGen.new().generate(500 + s * 31).pois:
				have = have or q.name == place
			if have:
				sd = 500 + s * 31
				break
	Game.raid_seed = sd
	await _goto("raid")
	_empty()
	var c := _middle(_arg("poi", place))
	AutoTest.log_msg("seed %d, %s at %s" % [sd, _arg("poi", place), c / MapData.CELL])
	return c


func _stand(at: Vector2, aim: Vector2) -> void:
	var p := r.player
	p.global_position = at
	p.max_hp = 100.0
	p.hp = 100.0
	p.test_aim = at + aim
	await AutoTest.seconds(1.4)


## By day: the house, a machine, the wood around; beasts come running and he shoots.
func _farm() -> void:
	var c := await _raid("forest", "morning", "农场")
	var p := r.player
	var at := r.free_pos_near(c + _vec("at", Vector2(5, 9)) * MapData.CELL)
	var aim := _vec("aim", Vector2(90, -90))
	await _stand(at, aim)
	if _arg("foes", "1") == "0":
		await AutoTest.shot("farm")
		return
	var d := aim.normalized()
	var l: Array = []
	for q: Vector2 in [Vector2(128, -6), Vector2(150, 34), Vector2(176, -30)]:
		var h := _man("hound", r.free_pos_near(at + d * q.x + d.orthogonal() * q.y), -d)
		h.set_physics_process(true)
		l.append(h)
	for i in 8:
		await AutoTest.seconds(0.16)
		if is_instance_valid(l[0]) and not l[0].dead:
			p.test_aim = l[0].global_position + Vector2(0, -4)
		p.test_fire = true
		await AutoTest.frames(2)
		await AutoTest.shot("farm_%d" % i)
	p.test_fire = false


## At night: wagons and crates, men with torches, one of them dead on the ground.
func _yard() -> void:
	var c := await _raid("forest", "night", _arg("poi", "货运站"))
	var p := r.player
	p.torch = _arg("torch") == "1"
	var at := r.free_pos_near(c + _vec("at", Vector2(0, 0)) * MapData.CELL)
	var aim := _vec("aim", Vector2(80, -50))
	await _stand(at, aim)
	if _arg("foes", "1") == "0":
		await AutoTest.shot("yard")
		return
	var a := _man("raider_elite", r.free_pos_near(at + _vec("a", Vector2(70, -30))), _vec("la", Vector2(-1, 0.5)), "kr7", true)
	_man("raider_a", r.free_pos_near(at + _vec("b", Vector2(120, -90))), _vec("lb", Vector2(-0.6, 1)), "kr7", true)
	_man("raider_b", r.free_pos_near(at + _vec("c", Vector2(20, -110))), _vec("lc", Vector2(0.2, 1)), "bk41", true)
	var dead := _man("raider_c", r.free_pos_near(a.global_position + _vec("d", Vector2(16, 14))), Vector2(1, 0), "kr7")
	dead.torch = false
	dead.set_physics_process(true)
	dead.take_hit(500.0, Vector2(1, 0.2).normalized(), p, 5, dead.global_position + Vector2(0, -8))
	await AutoTest.seconds(1.6)
	a.alert_ms = Game.ms()
	await AutoTest.frames(3)
	await AutoTest.shot("yard")


func _camp() -> void:
	for k in Base.FAC:
		Game.base[k] = Base.max_level(k)
	await _goto("hub")
	var c := r.map.player_spawn
	if args.has("at"):
		c = r.map.cell_center(Vector2i(_vec("at", Vector2.ZERO)))
	await _stand(c, _vec("aim", Vector2(60, -40)))
	await AutoTest.shot("camp")


func _room() -> void:
	var c := await _raid("town", "night", _arg("poi", "商店街"))
	var p := r.player
	p.torch = false
	var at := r.free_pos_near(c + _vec("at", Vector2(0, 0)) * MapData.CELL)
	await _stand(at, _vec("aim", Vector2(60, -60)))
	if _arg("foes", "1") == "1":
		for k in ["a", "b", "c"]:
			if args.has(k):
				_man({"a": "tower_guard", "b": "tower_guard", "c": "tower_officer"}[k], r.free_pos_near(at + _vec(k, Vector2.ZERO)), _vec("l" + k, Vector2(0, 1)))
		await AutoTest.seconds(1.0)
	await AutoTest.shot("room")


func _snow() -> void:
	Game.raid_rain = _arg("rain", "1") == "1"
	var c := await _raid("town", "dusk", _arg("poi", "transmitter"))
	var at := r.free_pos_near(c + _vec("at", Vector2(0, 0)) * MapData.CELL)
	await _stand(at, _vec("aim", Vector2(60, -60)))
	if _arg("foes", "1") == "1" and args.has("a"):
		_man("tower_guard", r.free_pos_near(at + _vec("a", Vector2.ZERO)), _vec("la", Vector2(0, 1)))
		await AutoTest.seconds(1.0)
	await AutoTest.shot("snow")
