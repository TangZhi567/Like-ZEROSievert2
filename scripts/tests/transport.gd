extends Node

var failed := 0

func check(ok: bool, what: String) -> void:
	if not ok:
		failed += 1
	AutoTest.log_msg(("ok " if ok else "FAIL ") + what)


func run() -> void:
	Game.new_game()
	Game.raid_region = "forest"
	Game.raid_seed = 6192
	for sound in Sfx.CONTACT:
		var first := Sfx._variant(sound)
		check(first is AudioStreamOggVorbis and Sfx._variant(sound) != first and not first.loop, "variants " + sound)
	var camp := Raid.new()
	camp.mode = "hub"
	add_child(camp)
	await AutoTest.frames(3)
	var bikes = camp.transport
	check(bikes.fleet.size() == 1 and bikes.fleet.front().kind == "bike", "camp bike")
	bikes.toggle()
	check(camp.player.riding(), "mount in camp")
	camp.player.test_move = camp.player.global_position.direction_to(camp.map.player_spawn)
	await AutoTest.frames(20)
	bikes.toggle()
	check(not camp.player.riding(), "dismount in camp")
	camp.queue_free()
	await AutoTest.frames(2)
	var r := Raid.new()
	add_child(r)
	var t = r.transport
	var p := r.player
	await AutoTest.frames(3)
	check(t.fleet.size() == 2 and t.fleet.all(func(v): return v.kind != "bike"), "fleet %d, track %.1f m" % [t.fleet.size(), t.track.size.x / 16])
	for a in r.enemies:
		a.process_mode = Node.PROCESS_MODE_DISABLED
	for v in t.fleet:
		var start: Vector2 = v.pos
		p.global_position = t._bank(start) if v.kind == "boat" else start
		t.toggle()
		check(p.riding() and t.active.kind == v.kind, "board " + v.kind)
		if not p.riding():
			continue
		var dir := Vector2.RIGHT
		if v.kind == "boat":
			var offshore := false
			for y in range(-10, 11):
				for x in range(-10, 11):
					var point := start + Vector2(x,y) * 16
					if t._water(r.map.cell_of(point)) and not t._bank(point).is_finite():
						v.pos = point
						t.toggle()
						offshore = p.riding()
						v.pos = start
						break
				if offshore:
					break
			check(offshore, "cannot exit in open water")
			for d: Vector2 in [Vector2.LEFT, Vector2.UP, Vector2.DOWN, Vector2.RIGHT]:
				if t._water(r.map.cell_of(start + d * 16)):
					dir = d
		if v.kind == "cart":
			Game.pockets.add("scrap")
			r.on_player_hurt(35)
			check(v.hp == 65, "damage")
			t.repair()
			check(v.hp == 100, "repair")
			v.box.inv.add("scrap")
			var stash := Game.stash
			Game.stash = Inventory.new(1, 1)
			Game.stash.add("scrap", 5)
			check(not t.unload() and v.box.inv.count("scrap") == 1 and Game.stash.count("scrap") == 5, "full stash protects cargo")
			Game.stash = stash
			var before := Game.stash.count("scrap")
			check(t.unload() and Game.stash.count("scrap") == before + 1 and v.box.inv.items.is_empty(), "unload once")
		p.test_move = dir
		await AutoTest.frames(22)
		check(start.distance_to(v.pos) > 6 and v.pin.pos == v.pos, "move and update marker " + v.kind)
		if v.kind == "boat":
			check(t._water(r.map.cell_of(v.pos)), "stay on water")
			p.test_move = -dir
			await AutoTest.frames(60)
		if v.kind == "cart":
			check(v.pos.y == start.y, "rail constraint")
		p.test_move = Vector2.ZERO
		t.toggle()
		check(not p.riding() and not r.map.is_solid(r.map.cell_of(p.global_position)), "safe exit " + v.kind)
		await AutoTest.frames(2)
	var cart: Dictionary = t.fleet.back()
	p.global_position = cart.pos
	t.toggle()
	cart.box.inv.add("scrap", 2)
	var count := Game.stash.count("scrap")
	p.test_move = Vector2.RIGHT
	await AutoTest.frames(ceili((t.track.size.x / 192.0 + r.extract_need + 2.0) * 60.0))
	check(r.state == "extracted" and Game.stash.count("scrap") == count + 2, "rail exit delivers cargo")
	AutoTest.finish(0 if failed == 0 else 1)
