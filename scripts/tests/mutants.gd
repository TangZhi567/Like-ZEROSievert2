extends Node
## The people of 白塔镇: they miss a quiet player behind them, come to noise, claw, scream for others, charge into
## walls; the knife works on the unaware. Also pictures of each kind.

var raid: Raid
var bad := 0


func _check(ok: bool, what: String) -> void:
	AutoTest.log_msg(("ok   " if ok else "FAIL ") + what)
	if not ok:
		bad += 1


func _open_spot(r: int) -> Vector2:
	var m: MapData = raid.map
	var rc := m.cell_of(m.places["square"])
	for rad in 24:
		for dy in range(-rad, rad + 1):
			for dx in range(-rad, rad + 1):
				if maxi(absi(dx), absi(dy)) != rad:
					continue
				var ok := true
				for y in range(-3, 4):
					for x in range(-r, r + 1):
						if m.is_solid(rc + Vector2i(dx + x, dy + y)):
							ok = false
				if ok:
					return m.cell_center(rc + Vector2i(dx, dy))
	return m.places["square"]


func _clear() -> void:
	for e in raid.enemies:
		if is_instance_valid(e):
			e.queue_free()
	raid.enemies.clear()
	raid.player.knock = Vector2.ZERO       # the last blow would carry on
	raid.player.velocity = Vector2.ZERO
	raid.player.hp = raid.player.max_hp
	raid.player.bleed = 0.0
	raid.player.fracture = false


func _put(kind: String, off: Vector2, look_to := Vector2.ZERO) -> Mutant:
	var a: Mutant = raid.spawn_ai(kind, raid.player.global_position + off, 77)
	a.home = a.global_position
	a.wait_t = 60.0
	a.aim_dir = look_to if look_to != Vector2.ZERO else off.normalized()
	return a


func run() -> void:
	Game.flags["town"] = true
	Game.raid_region = "town"
	Game.raid_seed = 1037
	Game.raid_tod = "morning"
	Game.raid_rain = false
	Game.raid_fog = false
	Main.next = "raid"
	Game.change_scene("res://scenes/main.tscn")
	await AutoTest.seconds(1.0)
	for c in get_tree().current_scene.get_children():
		if c is Raid:
			raid = c
	raid.events.set_process(false)
	var p: Player = raid.player
	var at := _open_spot(9)
	p.global_position = at
	_clear()
	# --- ears and eyes
	var a := _put("mutant", Vector2(110, 0))          # looks away from the player
	await AutoTest.seconds(1.5)
	_check(a.state == Hound.S.WANDER, "does not notice someone standing behind it (state %d, spot %.2f)" % [a.state, a.spot])
	_check(p.can_takedown(a), "the knife would find it unaware")
	raid.make_noise(at + Vector2(0, 30), 200.0, p)
	_check(a.state == Mutant.LISTEN, "walks to a noise")
	await AutoTest.seconds(0.4)
	await AutoTest.shot("mut_listen")
	await AutoTest.seconds(4.0)
	_check(p.hp < p.max_hp, "finds the player and claws (hp %.0f)" % p.hp)
	await AutoTest.shot("mut_claw")
	_clear()
	# --- knife
	a = _put("mutant", Vector2(24, 0))
	p.aim_dir = Vector2.RIGHT
	p.melee()
	await AutoTest.frames(3)
	_check(a.dead, "the knife kills an unaware one")
	_clear()
	# --- a group comes from several sides
	for i in 4:
		a = _put("mutant", Vector2.from_angle(i * 0.35 - 0.5) * 120.0, Vector2.LEFT)
	await AutoTest.seconds(1.6)
	await AutoTest.shot("mut_group")
	_clear()
	# --- screamer: calls the others; a hit while it breathes in stops it
	var far := _put("mutant", Vector2(-150, 40), Vector2.LEFT)
	var sc := _put("screamer", Vector2(120, 0), Vector2.LEFT)
	var t := 0.0
	while sc.state != Mutant.ROAR and t < 5.0:
		await AutoTest.frames(1)
		t += get_process_delta_time()
	_check(sc.state == Mutant.ROAR, "the screamer breathes in (after %.1f s)" % t)
	await AutoTest.seconds(0.3)
	await AutoTest.shot("mut_breath")
	_check(far.state == Hound.S.WANDER, "nobody has been called yet")
	await AutoTest.seconds(0.55)
	await AutoTest.shot("mut_scream")
	_check(far.state != Hound.S.WANDER, "the scream brings the others (state %d)" % far.state)
	_clear()
	sc = _put("screamer", Vector2(120, 0), Vector2.LEFT)
	t = 0.0
	while sc.state != Mutant.ROAR and t < 5.0:
		await AutoTest.frames(1)
		t += get_process_delta_time()
	await AutoTest.seconds(0.2)
	sc.take_hit(20.0, Vector2.RIGHT, p, 1, sc.global_position)
	_check(sc.state == Mutant.DAZED, "a hit takes its breath away")
	_clear()
	# --- brute: slam, charge, wall
	var b := _put("brute", Vector2(30, 0), Vector2.LEFT)
	b.roar_cd = 99.0
	await AutoTest.seconds(0.65)
	await AutoTest.shot("brute_windup")
	t = 0.0
	while p.hp >= p.max_hp and t < 3.0:
		await AutoTest.frames(1)
		t += get_process_delta_time()
	await AutoTest.frames(2)
	await AutoTest.shot("brute_slam")
	_check(p.hp < p.max_hp - 10.0, "the slam hurts (hp %.0f)" % p.hp)
	_clear()
	p.global_position = at
	b = _put("brute", Vector2(128, 0), Vector2.LEFT)
	t = 0.0
	while b.state != Mutant.CHARGE and t < 6.0:
		await AutoTest.frames(1)
		t += get_process_delta_time()
	_check(b.state == Mutant.CHARGE, "the brute charges (after %.1f s)" % t)
	await AutoTest.seconds(0.15)
	await AutoTest.shot("brute_charge")
	_clear()
	# into a wall: the north wall of the town hall, seen from inside the square
	var m: MapData = raid.map
	var wall := Vector2i(-1, -1)
	for poi in m.pois:
		if poi.name == "镇公所":
			for x in range(poi.rect.position.x + 2, poi.rect.end.x - 2):
				var c := Vector2i(x, poi.rect.end.y - 1)
				if m.wall_at(c) >= 0 and not m.windows.has(c) and not m.is_solid(c + Vector2i(0, 4)) and not m.is_solid(c + Vector2i(0, 2)) and not m.is_solid(c + Vector2i(0, 1)):
					wall = c
	if wall.x >= 0:
		p.global_position = m.cell_center(wall + Vector2i(0, 8))
		b = _put("brute", Vector2(0, -60))
		b.prey = p
		b.lunge_dir = Vector2.UP
		b._set_state(Mutant.CHARGE)
		b.velocity = Vector2.UP * 120.0
		await AutoTest.seconds(1.0)
		_check(b.state == Mutant.DAZED, "a wall stops the charge and leaves it dazed (state %d)" % b.state)
		await AutoTest.shot("brute_dazed")
	_clear()
	# --- the dead
	p.global_position = at
	var i := 0
	for k in ["mutant", "screamer", "brute", "mutant"]:
		a = _put(k, Vector2(-60 + i * 40, 30), Vector2.DOWN)
		a.take_hit(5000.0, Vector2.RIGHT, p, 3, a.global_position)
		i += 1
	await AutoTest.seconds(0.6)
	await AutoTest.shot("mut_dead")
	AutoTest.log_msg("PASS" if bad == 0 else "FAILED: %d" % bad)
	AutoTest.finish(0 if bad == 0 else 1)
