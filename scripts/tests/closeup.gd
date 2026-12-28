extends Node
## Pictures of the small things for a look from close by: how people fall, blood on grass and on a road, boot prints, doors,
## a scope, a torch in the dark, lightning. Not part of run_all.
## --what=gore,prints,door,scope,torch,bolt,beasts,blast --tod=morning|dusk|night --rain=1 --region=forest|town

var r: Raid


func _clear(c: Vector2i, n: int, t := -1) -> bool:
	for y in range(-n, n + 1):
		for x in range(-n, n + 1):
			var q := c + Vector2i(x, y)
			if not r.map.in_bounds(q) or r.map.is_solid(q) or r.map.wall_at(q) >= 0:
				return false
			if t >= 0 and r.map.t_at_px(r.map.cell_center(q)) != t:
				return false
	return true


## The free spot of this ground (MapData.T, -1: any) that is nearest to where the player came in.
func _spot(n: int, t := -1, open := 0) -> Vector2:
	var c0 := r.map.cell_of(r.map.player_spawn)
	var best := Vector2.ZERO
	var bd := INF
	for y in range(8, r.map.ch - 8):
		for x in range(8, r.map.cw - 8):
			var c := Vector2i(x, y)
			var d := Vector2(c - c0).length()
			if d < bd and _clear(c, n, t) and (open == 0 or _clear(c + Vector2i(open, open), open)):
				bd = d
				best = r.map.cell_center(c)
	return best


func _stand(at: Vector2, aim: Vector2) -> void:
	r.player.global_position = at
	r.player.hp = 100.0
	r.player.bleed = 0.0
	r.player.test_aim = at + aim
	await AutoTest.seconds(1.2)


func _foe(kind: String, at: Vector2, wid := "kr7") -> Actor:
	var a := r.spawn_ai(kind, at, 90, wid)
	a.set_physics_process(false)
	a.aim_dir = (r.player.global_position - at).normalized()
	return a


func _gore(name_: String, at: Vector2) -> void:
	if at == Vector2.ZERO:
		AutoTest.log_msg("no place for " + name_)
		return
	await _stand(at, Vector2(40, -40))
	var l: Array = [_foe("raider_a", at + Vector2(46, -30)), _foe("raider_elite", at + Vector2(62, 14), "rv44"), _foe("hound", at + Vector2(6, -56)),
		_foe("raider_b", at + Vector2(22, 44), "toz12")]
	await AutoTest.seconds(0.5)
	await AutoTest.shot(name_ + "_before")
	for a: Actor in l:
		a.set_physics_process(true)
		var d := (a.global_position - at).normalized()
		a.take_hit(30.0, d, r.player, 9, a.global_position + Vector2(0, -8))
		a.take_hit(400.0, d, r.player, 9, a.global_position + Vector2(0, -8))
	await AutoTest.seconds(0.25)
	await AutoTest.shot(name_ + "_fall")
	await AutoTest.seconds(2.6)
	await AutoTest.shot(name_ + "_lie")


func run() -> void:
	var arg := {"what": "gore,prints,door,scope,beasts", "tod": "morning", "rain": "", "region": "forest", "seed": "1037"}
	for a in OS.get_cmdline_user_args():
		for k: String in arg:
			if a.begins_with("--%s=" % k):
				arg[k] = a.get_slice("=", 1)
	var what: PackedStringArray = arg.what.split(",")
	Game.flags["town"] = true
	Game.raid_region = arg.region
	Game.raid_seed = int(arg.seed)
	Game.raid_tod = arg.tod
	Game.raid_rain = arg.rain != ""
	Game.raid_fog = false
	load("res://scripts/main.gd").next = "raid"
	Game.change_scene("res://scenes/main.tscn")
	await AutoTest.seconds(1.0)
	for c in get_tree().current_scene.get_children():
		if c is Raid:
			r = c
	r.events.set_process(false)
	r.ui_layer.visible = false
	for e in r.enemies:
		e.set_physics_process(false)
		e.global_position = Vector2(40, 40)
	var p := r.player
	if "gore" in what:
		await _gore("grass", _spot(5, MapData.T.GRASS))
		await _gore("road", _spot(3, MapData.T.ASPHALT))
		await _gore("dirt", _spot(2, MapData.T.DIRT))
	if "prints" in what:
		for t: int in [MapData.T.SNOW, MapData.T.DIRT, MapData.T.GRASS]:
			var at := _spot(2, t, 4)
			if at == Vector2.ZERO:
				continue
			await _stand(at + Vector2(-48, 0), Vector2(60, 10))
			p.test_move = Vector2(1, 0.15)
			p.test_aim = at + Vector2(300, 40)
			await AutoTest.seconds(1.7)
			p.test_move = Vector2.ZERO
			await AutoTest.seconds(0.5)
			await AutoTest.shot("prints_%d" % t)
		p.test_move = Vector2.INF
	if "door" in what:
		for d in r.map.doors.slice(0, 3):
			await _stand(d.pos + Vector2(20, 26), Vector2(-20, -30))
			await AutoTest.shot("door_%s_shut" % d.id)
			r.ops.open_door(d.id)
			await AutoTest.seconds(1.2)
			await AutoTest.shot("door_%s_open" % d.id)
	if "scope" in what:
		await _stand(_spot(4), Vector2(150, -60))
		p.equip("vk9", true, {"optic": "opt_4x"})
		p.test_aim_hold = true
		await AutoTest.seconds(1.0)
		await AutoTest.shot("scope")
		p.test_aim_hold = false
	if "beasts" in what:
		var at := _spot(4)
		await _stand(at, Vector2(40, -40))
		var x := 0
		for k: String in ["mutant", "mutant", "screamer", "brute"]:
			if Foes.LIST.has(k):
				_foe(k, at + [Vector2(40, -48), Vector2(60, -6), Vector2(8, -62), Vector2(64, 40)][x])
			x += 1
		await AutoTest.seconds(0.8)
		await AutoTest.shot("beasts")
	if "blast" in what:
		for q: Array in [["grass", MapData.T.GRASS], ["road", MapData.T.ASPHALT], ["dirt", MapData.T.DIRT]]:
			var at := _spot(3, q[1], 3)
			if at == Vector2.ZERO:
				continue
			await _stand(at, Vector2(60, -20))
			p.max_hp = 9000.0
			p.hp = 9000.0
			r.grenades.explode(at + Vector2(58, 6), p)
			var was := 0.0
			for t: float in [0.06, 0.2, 0.6, 3.0]:
				await AutoTest.seconds(t - was)
				was = t
				await AutoTest.shot("blast_%s_%03d" % [q[0], int(t * 100)])
	if "torch" in what:
		p.torch = true
		var at := _spot(4)
		for q: Array in [["right", Vector2(80, -80)], ["up", Vector2(-80, -80)], ["cam", Vector2(80, 80)], ["left", Vector2(-80, 80)]]:
			await _stand(at, q[1])
			await AutoTest.shot("torch_" + str(q[0]))
	if "bolt" in what:
		await _stand(_spot(4), Vector2(60, -60))
		for k: float in [0.0, 0.5, 1.0]:
			r.view3d.lightning_k = k
			await AutoTest.frames(4)
			await AutoTest.shot("bolt_%d" % int(k * 10.0))
		r.view3d.lightning_k = 0.0
	AutoTest.finish(0)
