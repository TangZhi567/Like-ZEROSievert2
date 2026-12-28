extends Node
var fails := 0

func check(ok: bool, text: String) -> void:
	if not ok:
		fails += 1
	AutoTest.log_msg(("ok " if ok else "FAIL ") + text)

func run() -> void:
	Game.new_game()
	Game.flags.field_town = 2
	Game.raid_seed = 6192
	var r := Raid.new()
	add_child(r)
	check(r.player.stones == 0 and not r.player.throw_stone(), "region lock")
	r.free()
	await AutoTest.frames(1)
	Game.flags.field_forest = 2
	r = Raid.new()
	add_child(r)
	var p := r.player
	check(p.stones == 2, "district unlock")
	p.aim_point = p.global_position
	check(not p.throw_stone() and p.stones == 2, "invalid target free")
	for j in 32:
		var goal := p.global_position + Vector2.from_angle(TAU*j/32.0)*110
		if r.map.cell_of(goal).x > 2 and r.map.cell_of(goal).y > 2 and r.line_of_fire(p.global_position, goal) and r.line_of_sight(p.global_position,goal):
			p.aim_point = goal
			break
	var a := r.spawn_ai("deserter", p.aim_point - Vector2(1,0), 981,"kr7") as Raider
	var b := r.spawn_ai("deserter", p.aim_point - Vector2(6,0), 981,"kr7") as Raider
	var hp := a.hp
	check(p.throw_stone() and p.stones == 1 and not p.throw_stone(),"cooldown")
	p._tick_stone(0.35)
	check(a.state != Raider.S.INVESTIGATE, "delayed sound")
	p._tick_stone(0.25)
	check(a.state == Raider.S.INVESTIGATE and a.last_known == p.aim_point and b.state != Raider.S.INVESTIGATE and a.hp == hp,"one guard investigates landing without damage")
	p._tick_stone(8.0)
	a.state = Raider.S.COMBAT
	a.target = p
	a.last_known = p.global_position
	b.sniper = true
	check(p.throw_stone(), "second throw")
	p._tick_stone(9.0)
	check(a.state == Raider.S.COMBAT and a.last_known == p.global_position and b.state != Raider.S.INVESTIGATE, "combat and sniper unaffected")
	check(p.stones == 0 and not p.throw_stone(), "charge limit")
	r.free()
	AutoTest.finish(1 if fails else 0)
