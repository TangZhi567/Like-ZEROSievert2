extends Node
## Test the navigable channel, dry detour, island landing and passenger reboarding.
var bad := 0

func check(ok: bool, label: String) -> void:
	AutoTest.log_msg(("ok " if ok else "FAIL ") + label)
	if not ok:
		bad += 1


func run() -> void:
	Game.new_game()
	Game.raid_region = "forest"
	Game.raid_seed = 6192
	Game.accept_quest("m_listen")
	var r := Raid.new()
	add_child(r)
	var t = r.transport
	var m := r.map
	var p := r.player
	for a in r.enemies:
		a.process_mode = Node.PROCESS_MODE_DISABLED
	r.events.set_process(false)
	await AutoTest.frames(3)
	AutoTest.log_msg("pier %s, island %s" % [m.places.boathouse / 16, m.places.island / 16])
	var dry := r.free_pos_near(m.cell_center(Vector2i(35, 131)))
	check(not t._water(m.cell_of(dry)) and r._piece(m.cell_of(dry)) == t.region_id, "event spawns stay on mainland")
	for b in m.containers:
		if t._water(m.cell_of(b.pos)):
			check(false,"submerged " + str(b.pos))
	var path := r.find_path(m.cell_center(Vector2i(41, 91)), m.cell_center(Vector2i(66, 91)))
	var length := 0.0
	for i in range(1, path.size()):
		length += path[i].distance_to(path[i-1])/16.0
	check(length > 70 and path[-1].distance_to(m.cell_center(Vector2i(66, 91))) < 28, "walk around %.1fm for a 25m crossing" % length)
	var start: Vector2 = m.places.boathouse
	p.global_position = start - Vector2(0,16)
	p.test_move = Vector2.DOWN
	await AutoTest.frames(32)
	check(not t._water(m.cell_of(p.global_position)), "deep water blocks walking")
	p.test_move = Vector2.ZERO
	t.toggle()
	check(p.riding(), "board from pier")
	for dest in [Vector2i(52, 117), Vector2i(35, 139), Vector2i(35, 140)]:
		var goal := m.cell_center(dest)
		for j in 1600:
			var gap := goal - p.global_position
			if gap.length() < 3:
				break
			p.test_move = gap.normalized() * clampf(gap.length()/26, 0.22, 1)
			await AutoTest.frames(1)
		AutoTest.log_msg("reached %s" % str(p.global_position / 16))
	p.test_move = Vector2.ZERO
	await AutoTest.frames(24)
	t.toggle()
	check(not p.riding() and p.global_position.distance_to(m.places.island) < 100, "land on island")
	var mooring := p.global_position
	p.test_move = Vector2.DOWN
	for j in 180:
		await AutoTest.frames(1)
		if r.nearest_box() != null and r.nearest_box().inv.count("radio_parts") == 1:
			break
	p.test_move = Vector2.ZERO
	await AutoTest.frames(25)
	check(r.nearest_box() != null and r.nearest_box().inv.count("radio_parts") == 1, "island cache within reach")
	p.global_position = mooring
	t.toggle()
	check(p.riding(), "board again from island")
	for dest in [Vector2i(52, 117), Vector2i(52, 55)]:
		var goal := m.cell_center(dest)
		for j in 1600:
			var gap := goal - p.global_position
			if gap.length() < 3:
				break
			p.test_move = gap.normalized() * clampf(gap.length()/26, 0.22, 1)
			await AutoTest.frames(1)
	p.test_move = Vector2.ZERO
	await AutoTest.frames(24)
	t.toggle()
	check(not p.riding() and p.global_position.distance_to(start) < 32, "return to northern pier")
	AutoTest.finish(0 if bad == 0 else 1)
