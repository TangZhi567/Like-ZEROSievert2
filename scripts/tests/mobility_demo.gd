extends Node
## Record in-engine transport gameplay. --start=none --autotest=mobility_demo
var r: Raid
var p: Player
var t: Node

func run() -> void:
	seed(6192)
	Game.new_game()
	Game.raid_region = "forest"
	Game.raid_seed = 6192
	Game.raid_tod = "morning"
	Game.raid_fog = false
	Game.raid_rain = false
	Game.accept_quest("m_listen")
	r = Raid.new()
	add_child(r)
	t = r.transport
	p = r.player
	var encounter := "--encounter" in OS.get_cmdline_user_args()
	if not encounter:
		for a in r.enemies:
			a.process_mode = Node.PROCESS_MODE_DISABLED
	r.events.set_process(false)
	r.hint_t = 1000
	r.hud.intro_card = true
	p.test_move = Vector2.ZERO
	p.test_aim = p.global_position + Vector2(32, 40)
	if "--lake" in OS.get_cmdline_user_args():
		r.hud.intro_card = false
		await _lake()
		return
	await AutoTest.frames(285)
	r.hud.big_map = true
	await AutoTest.frames(174)
	r.hud.big_map = false
	await AutoTest.frames(30)
	if encounter:
		await _fight()
		AutoTest.finish()
		return
	await _lake()


func _lake() -> void:
	var start: Vector2 = t.fleet[0].pos
	_at(start - Vector2(0, 25), 18)
	await AutoTest.frames(45)
	_mark("boat")
	await AutoTest.frames(68)
	t.toggle()
	await AutoTest.frames(42)
	for dest in [Vector2i(52, 117), Vector2i(35, 139), Vector2i(35, 140)]:
		await _paddle(r.map.cell_center(dest))
	p.test_move = Vector2.ZERO
	await AutoTest.frames(44)
	t.toggle()
	await AutoTest.frames(38)
	if p.riding():
		AutoTest.finish(1)
		return
	p.test_aim = r.map.places.island
	p.test_move = Vector2.DOWN
	await AutoTest.frames(56)
	p.test_move = Vector2.ZERO
	await AutoTest.frames(25)
	r.try_interact()
	await AutoTest.frames(116)
	if not r.hud.inv_ui:
		AutoTest.log_msg("Missing cache at %s" % p.global_position)
		AutoTest.finish(1)
		return
	if r.hud.inv_ui:
		var loot: InvUI = r.hud.inv_ui
		for item in loot.other.items.duplicate():
			loot._quick_move(item, loot.other)
			await AutoTest.frames(27)
		await AutoTest.frames(44)
		loot.close()
		_mark("looted")
	await AutoTest.frames(50)
	_mark("boat_end")
	var cart: Dictionary = t.fleet[1]
	_at(cart.pos + Vector2(0, 17), 14)
	await AutoTest.frames(45)
	_mark("cart")
	await AutoTest.frames(72)
	t.toggle()
	await AutoTest.frames(90)
	r.hud.open_inventory(cart.box)
	await AutoTest.frames(54)
	var ui: InvUI = r.hud.inv_ui
	for item in Game.bag.items.duplicate():
		ui._quick_move(item, Game.bag)
		await AutoTest.frames(26)
	await AutoTest.frames(42)
	ui.close()
	await AutoTest.frames(30)
	_mark("rolling")
	for i in 600:
		p.test_move = Vector2.RIGHT
		r.view3d.cam.fov = 14 + 10 * smoothstep(20, 155, i) - 7 * smoothstep(310, 485, i)
		await AutoTest.frames(1)
		if not r.current_extract.is_empty():
			break
	_mark("rail_stop")
	p.test_move = Vector2.ZERO
	await AutoTest.frames(504)
	_mark(r.state)
	var ok := r.state == "extracted"
	r.queue_free()
	await AutoTest.frames(3)
	AutoTest.finish(0 if ok else 1)


func _mark(label: String) -> void:
	AutoTest.log_msg("MARK %s frame=%d pos=%s" % [label, Engine.get_frames_drawn(), p.global_position])


func _at(pos: Vector2, lens: float) -> void:
	p.global_position = pos
	p.test_aim = pos + Vector2(24, 26)
	p.velocity = Vector2.ZERO
	p.cam_look = Vector2.ZERO
	r.view3d.cam.fov = lens
	r.hud.msg_t = 0.0


func _clear_run(pos: Vector2) -> Vector2:
	var best := -INF
	var route := Vector2.DOWN
	for a in range(14, 167):
		var dir := Vector2.RIGHT.rotated(deg_to_rad(a))
		for i in range(1, 171):
			var at := pos + dir * (4 * i)
			var side := dir.orthogonal() * 7
			if i == 170 or not t._land(r.map.cell_of(at)) or not t._land(r.map.cell_of(at + side)) or not t._land(r.map.cell_of(at - side)) or r.is_indoors(at):
				var score := i + dir.y * 30
				if score > best:
					route = dir
					best = score
				break
	return route


func _paddle(goal: Vector2) -> void:
	for i in 950:
		var gap := goal - p.global_position
		if gap.length() < 3:
			break
		var y := p.global_position.y / 16.0
		r.view3d.cam.fov = 18 + 11 * smoothstep(61, 84, y) - 13 * smoothstep(116, 140, y)
		p.test_move = gap.normalized() * clampf(gap.length() / 26.0, 0.22, 1.0)
		await AutoTest.frames(1)
	_mark("paddle")


# Capture an actual encounter from the raid, including health loss, recoil and ammunition.
func _fight() -> void:
	var enemies := r.enemies.filter(func(a): return is_instance_valid(a) and not a.dead and p.hostile_to(a))
	enemies.sort_custom(func(a, b): return p.global_position.distance_to(a.global_position) < p.global_position.distance_to(b.global_position))
	var actor: Actor = enemies[0]
	AutoTest.log_msg("Approach %s at %s" % [actor.kind, actor.global_position])
	var path := r.find_path(p.global_position, actor.global_position)
	var j := 0
	for i in 630:
		r.view3d.cam.fov = lerpf(14, 25, smoothstep(0, 65, i))
		if not is_instance_valid(actor) or actor.dead:
			_mark("kill")
			break
		var at := actor.global_position
		var dist := p.global_position.distance_to(at)
		p.test_aim = at + Vector2(0, -8)
		while j < path.size() and p.global_position.distance_to(path[j]) < 7:
			j += 1
		var clear := dist < 189 and r.line_of_fire(p.eye_world(), at + Vector2(0,-8))
		p.test_move = Vector2.ZERO if clear else p.global_position.direction_to(path[j] if j < path.size() else at)
		p.test_fire = clear and i % 34 < 16
		await AutoTest.frames(1)
	p.test_move = Vector2.ZERO
	p.test_fire = false
	await AutoTest.frames(95)
	_mark("fight_end")
