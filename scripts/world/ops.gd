class_name RaidOps
extends Node
## Things in a raid that are worked with E and are not loot: locked doors, devices, the town's mains.

var raid: Raid
var map: MapData
var opened := {}         # door ids
var breakers := {}       # breaker ids switched on in this raid


func setup(r: Raid) -> void:
	raid = r
	map = r.map


func has_item(id: String) -> bool:
	for inv in Game.carried_invs():
		if inv.count(id) > 0:
			return true
	return false


func power_on() -> bool:
	return Game.flags.get("power", false)


## E on a door or device.
func use(it: Dictionary) -> void:
	match it.kind:
		"door":
			_use_door(it)
		"device":
			_use_device(it)


func _refuse(text: String) -> void:
	raid.hud.toast(text)
	Sfx.ui("ui_error")


# ------------------------------------------------------------------ doors
func door(id: String) -> Dictionary:
	for d in map.doors:
		if d.id == id:
			return d
	return {}


func _use_door(it: Dictionary) -> void:
	var d := door(it.id)
	if d.is_empty() or opened.has(it.id):
		return
	if d.power and not power_on():
		_refuse("电子锁没有电。全镇的电闸都在变电站。")
		return
	if d.key != "" and not has_item(d.key):
		_refuse("%s锁着。需要 %s。" % [d.label, Items.name_of(d.key)])
		return
	open_door(it.id)
	if d.power:          # the inner doors keep the card
		for inv in Game.carried_invs():
			if inv.take(d.key, 1) > 0:
				break
		raid.hud.toast("%s打开了。读卡器把卡吞了进去。" % d.label, 3.5)


func open_door(id: String) -> void:
	var d := door(id)
	if d.is_empty() or opened.has(id):
		return
	opened[id] = true
	for it in raid.interacts:
		if it.kind == "door" and it.id == id:
			it["off"] = true
	for c in d.cells:
		map.set_solid(c, false)
		raid.open_cell(c)
	if raid.door_bodies.has(id):
		raid.door_bodies[id].queue_free()
		raid.door_bodies.erase(id)
	if raid.view3d and raid.view3d.town:
		raid.view3d.town.open_door(id)
	var big: bool = d.cells.size() > 4
	Sfx.play("gate", d.pos, 0.0 if big else -5.0, 0.04 if big else 0.2)
	raid.make_noise(d.pos, 420.0 if big else 160.0, raid.player)
	raid.hud.toast("%s打开了。" % d.label)


# ------------------------------------------------------------------ devices
func _use_device(it: Dictionary) -> void:
	var id := str(it.id)
	if id.begins_with("breaker"):
		_throw_breaker(it)
	elif raid.story:
		raid.story.use_device(it)


func _throw_breaker(it: Dictionary) -> void:
	if breakers.has(it.id) or power_on():
		return
	breakers[it.id] = true
	it["off"] = true
	Sfx.play("breaker", it.pos, 2.0)
	raid.fx.sparks(it.pos + Vector2(4, -20), Vector2(0, -1), 6)
	raid.make_noise(it.pos, 300.0, raid.player)
	if raid.view3d and raid.view3d.town:
		raid.view3d.town.set_lamp(str(it.id), Color(0.35, 1.0, 0.45))
	if breakers.size() >= 3:
		switch_power()
	else:
		raid.hud.toast("电闸合上了。还差 %d 处。" % (3 - breakers.size()))


## All three breakers in: the lamps come on, street by street.
func switch_power() -> void:
	Game.flags["power"] = true
	if Game.quest_active("m_power") and raid.story:
		raid.story.core_done("m_power")
	raid.hud.toast("变压器嗡嗡作响——白塔镇的灯亮了。", 4.0)
	var lamps: Array = raid.power_lights.duplicate()
	var from: Vector2 = raid.player.global_position
	lamps.sort_custom(func(a, b): return a.position.distance_squared_to(from) < b.position.distance_squared_to(from))
	var tw := create_tween()
	for i in lamps.size():
		var l: PointLight2D = lamps[i]
		tw.tween_callback(func(): l.enabled = true).set_delay(0.05)
	if raid.view3d and raid.view3d.town:
		create_tween().tween_method(raid.view3d.town.set_power, 0.0, 1.0, 2.2)


# ------------------------------------------------------------------ captains
## A spot out of the player's sight, near `at`, that can be walked to from there.
func hidden_spot(at: Vector2, rmin: float, rmax: float) -> Vector2:
	var pp: Vector2 = raid.player.global_position
	var best := raid.free_pos_near(at)
	for i in 60:
		var q := raid.free_pos_near(at + Vector2.from_angle(randf() * TAU) * randf_range(rmin, rmax))
		if q.distance_to(pp) < 190.0 or (i < 45 and raid.line_of_sight(pp + Vector2(0, -12), q + Vector2(0, -12))):
			continue
		var path := raid.find_path(q, at)
		if path.size() < 2 or path[path.size() - 1].distance_to(at) > 40.0:
			continue
		return q
	return best


func captain_calls(c: Raider) -> void:
	# Cutting the perimeter network prevents radio calls. Crow can still release mutants.
	if c.kind == "boss_badger" and Game.quest_part("m_badger") >= 1:
		return
	if c.kind == "boss_crow" and Game.quest_part("m_crow") >= 1 and c.phase == 1:
		return
	var kinds: Array = ["deserter", "deserter"]
	if c.kind == "boss_crow":
		kinds = ["tower_guard", "tower_guard"] if c.phase == 1 else ["mutant", "mutant", "mutant", "tower_guard"]
		if Game.quest_part("m_crow") >= 1:
			kinds.erase("tower_guard")
	for k in kinds:
		var p := hidden_spot(c.global_position, 180.0, 420.0)
		var a := raid.spawn_ai(k, p, c.group if k != "mutant" else 950, ["kr5", "kr7", "vsk"][randi() % 3])
		if a is Mutant:
			a.go_listen(raid.player.global_position)
		else:
			a.alerted(raid.player.global_position)
