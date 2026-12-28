extends Node
## The town's machinery: locked safe, doors with cards, breakers and lamps, boot prints in the snow, the radiation suit,
## the hum inside the institute, steps on every floor, intruder's way in through the breach.

var raid: Raid
var bad := 0


func _check(ok: bool, what: String) -> void:
	AutoTest.log_msg(("ok   " if ok else "FAIL ") + what)
	if not ok:
		bad += 1


func _device(id: String) -> Dictionary:
	for it in raid.interacts:
		if str(it.get("id", "")) == id:
			return it
	return {}


func _put(p: Vector2) -> void:
	raid.player.global_position = p
	raid.player.velocity = Vector2.ZERO
	raid.camera.global_position = p
	await AutoTest.frames(3)


func _walk(dir: Vector2, secs: float) -> void:
	raid.player.test_move = dir
	await AutoTest.seconds(secs)
	raid.player.test_move = Vector2.ZERO
	await AutoTest.frames(2)


func _cell(t: int, indoors: int) -> Vector2:
	var m := raid.map
	var c0: Vector2i = m.cell_of(raid.player.global_position)
	var best := Vector2.INF
	for y in range(2, m.ch - 2):
		for x in range(2, m.cw - 6):
			var ok := true
			for k in 5:
				var c := Vector2i(x + k, y)
				if m.is_solid(c) or m.inside_at(c) != indoors or m.t_at_px(m.cell_center(c)) != t:
					ok = false
					break
			if ok and (best == Vector2.INF or Vector2(c0).distance_squared_to(Vector2(x, y)) < Vector2(c0).distance_squared_to(best / 16.0)):
				best = m.cell_center(Vector2i(x, y))
	return best


func run() -> void:
	Game.flags["town"] = true
	Game.flags["institute"] = true
	Game.flags.erase("power")
	await _enter("institute")
	raid.ops.use(_device("server_door"))
	_check(not raid.ops.opened.has("server_door"), "the server room has no power")
	await _enter("town")
	await _town()
	await _enter("institute")
	await _institute()
	AutoTest.log_msg("PASS" if bad == 0 else "FAILED: %d" % bad)
	AutoTest.finish(0 if bad == 0 else 1)


func _enter(region: String) -> void:
	Game.raid_region = region
	Game.raid_seed = 1037
	Game.raid_tod = "night"
	Game.raid_rain = false
	Game.raid_fog = false
	Main.next = "raid"
	Game.change_scene("res://scenes/main.tscn")
	await AutoTest.seconds(1.0)
	for c in get_tree().current_scene.get_children():
		if c is Raid:
			raid = c
	raid.events.set_process(false)
	for e in raid.enemies:
		e.process_mode = Node.PROCESS_MODE_DISABLED
		e.global_position = Vector2(30, 30)
	raid.player.max_hp = 90000.0
	raid.player.hp = 90000.0


func _town() -> void:
	var m := raid.map
	# --- snow keeps prints, floors do not
	await _put(_cell(MapData.T.SNOW, 0))
	var f0 := raid.footprints.size()
	await _walk(Vector2(1, 0), 0.9)
	_check(raid.footprints.size() >= f0 + 2, "boot prints in the snow (%d)" % (raid.footprints.size() - f0))
	await _walk(Vector2(-1, 0), 0.7)
	await AutoTest.shot("prints")
	await _put(_cell(MapData.T.TILE, 2) if _cell(MapData.T.TILE, 2) != Vector2.INF else _cell(MapData.T.TILE, 1))
	f0 = raid.footprints.size()
	await _walk(Vector2(1, 0), 0.9)
	_check(raid.footprints.size() <= f0, "none on a tiled floor")
	# --- the dark town, then the mains
	var on := 0
	for l in raid.power_lights:
		on += int(l.enabled)
	_check(on == 0 and raid.power_lights.size() > 20, "%d lamps are dead" % raid.power_lights.size())
	var sq: Vector2 = raid.free_pos_near(m.places["square"])
	await _put(sq)
	await AutoTest.seconds(0.4)
	await AutoTest.shot("dark")
	for i in 3:
		raid.ops.use(_device("breaker_%d" % i))
	raid.ops.use(_device("breaker_0"))
	_check(Game.flags.get("power", false), "three breakers bring the town back")
	await AutoTest.seconds(0.2 + raid.power_lights.size() * 0.06)
	on = 0
	for l in raid.power_lights:
		on += int(l.enabled)
	_check(on >= raid.power_lights.size() - 12, "%d of %d lamps burn (some flicker)" % [on, raid.power_lights.size()])
	await AutoTest.shot("lit")
	await _put(sq)
	await AutoTest.seconds(1.8)
	_check(raid.lab_k < 0.05 and raid.indoor_k < 0.05, "no hum on the square")
	await _safes()


func _institute() -> void:
	var m := raid.map
	var srv := _device("server_door")
	# --- cards
	raid.ops.use(srv)
	_check(not raid.ops.opened.has("server_door"), "no card, no server room")
	Game.pockets.add("lab_card", 1)
	var inside: Vector2 = m.places["server"]
	var lab_out: Vector2 = m.places["breach"]
	var p0 := raid.find_path(m.player_spawn, inside)
	_check(p0.is_empty() or p0[p0.size() - 1].distance_to(inside) > 40.0, "the server room cannot be walked to")
	raid.ops.use(srv)
	_check(raid.ops.opened.has("server_door") and Game.pockets.count("lab_card") == 0, "the card opens it and is gone")
	p0 = raid.find_path(m.player_spawn, inside)
	_check(p0.size() > 2 and p0[p0.size() - 1].distance_to(inside) < 40.0, "now it can, through the breach (%d steps)" % p0.size())
	p0 = raid.find_path(m.player_spawn, lab_out)
	_check(p0.size() > 2, "the breach lets a man into the yard without the gate")
	raid.ops.use(_device("vault_door"))
	_check(not raid.ops.opened.has("vault_door"), "the vault wants another card")
	Game.pockets.add("lab_card", 1)
	raid.ops.use(_device("vault_door"))
	_check(raid.ops.opened.has("vault_door"), "and takes it")
	# --- the hum and the light inside
	await _put(raid.free_pos_near(m.places["lab"]))
	await AutoTest.seconds(1.8)
	_check(raid.lab_k > 0.9, "the institute hums (%.2f)" % raid.lab_k)
	await AutoTest.shot("lab")
	await _put(raid.free_pos_near(m.places["vault"]))
	await AutoTest.seconds(0.6)
	await AutoTest.shot("vault")
	# --- radiation and the suit
	_check(not m.rad_zones.is_empty(), "there is a hot spot")
	if not m.rad_zones.is_empty():
		var z: Dictionary = m.rad_zones[0]
		await _put(raid.free_pos_near(z.pos))
		Game.rad = 0.0
		await AutoTest.seconds(0.8)
		var d0: float = raid.rad_dose
		raid.player.armor = {"id": "suit_haz", "durability": 60.0}
		await AutoTest.seconds(0.3)
		var d1: float = raid.rad_dose
		_check(d0 > 1.0 and absf(d1 / d0 - 0.25) < 0.05, "the suit stops three quarters (%.1f -> %.1f a second)" % [d0, d1])


func _safes() -> void:
	# --- the safe of a home wants the town key
	var m := raid.map
	var bx: LootBox = null
	for b in raid.boxes:
		if b.key_id == "town_key":
			bx = b
	_check(bx != null, "a locked safe somewhere in the flats")
	if bx:
		var stand := false
		for o in [Vector2(0, 16), Vector2(16, 0), Vector2(-16, 0), Vector2(0, -16), Vector2(16, 16), Vector2(-16, 16), Vector2(0, 26), Vector2(26, 0), Vector2(-26, 0)]:
			if m.is_solid(m.cell_of(bx.global_position + o)):
				continue
			await _put(bx.global_position + o)
			if raid.nearest_interact().is_empty() and raid.nearest_box() == bx:
				stand = true
				break
		_check(stand, "there is a spot from which the safe is the nearest thing")
		await AutoTest.seconds(0.4)
		raid.try_interact()
		await AutoTest.seconds(0.3)
		_check(raid.hud.inv_ui == null and bx.key_id == "town_key", "it stays shut without the key")
		await AutoTest.shot("safe")
		Game.pockets.add("town_key", 1)
		raid.try_interact()
		await AutoTest.seconds(0.3)
		_check(bx.key_id == "", "the key opens it")
		await AutoTest.shot("safe_open")
