extends Node
## What somebody does in the editor has to arrive in the game: in a copy of the town's scene the clinic is moved, a home is
## copied, the police station deleted, a tree is moved; then a raid begins there.

const TO := Vector2i(3, 13)

var bad := 0
var raid: Raid


func _check(ok: bool, what: String) -> void:
	AutoTest.log_msg("%s %s" % ["  ok  " if ok else "FAIL  ", what])
	bad += int(not ok)


func _house(lv: Level, nm: String) -> LevelHouse:
	for h: LevelHouse in lv.houses():
		if h.name.begins_with(nm):
			return h
	return null


func _raid() -> void:
	Game.raid_region = "town"
	Game.raid_seed = 5
	Game.raid_tod = "morning"
	Game.raid_rain = false
	Game.raid_fog = false
	Main.next = "raid"
	Game.change_scene("res://scenes/main.tscn")
	await AutoTest.seconds(1.2)
	for c in get_tree().current_scene.get_children():
		if c is Raid:
			raid = c
	raid.events.set_process(false)
	for e in raid.enemies:
		e.process_mode = Node.PROCESS_MODE_DISABLED
	raid.player.max_hp = 90000.0
	raid.player.hp = 90000.0


func _look(at: Vector2, nm: String) -> void:
	raid.player.global_position = raid.free_pos_near(at)
	await AutoTest.seconds(1.2)
	await AutoTest.shot(nm)


func run() -> void:
	var was := LevelLoad.read("town")
	var lv: Level = (load(LevelLoad.path("town")) as PackedScene).instantiate()
	var clinic := _house(lv, "诊所")
	var r := clinic.rect()
	var inside := clinic.get_children().filter(func(n): return n is LevelItem).size()
	clinic.position += Vector3(TO.x, 0, TO.y)
	var home := _house(lv, "民房")
	var r2 := home.rect()
	var twin: LevelHouse = home.duplicate()
	home.get_parent().add_child(twin)
	twin.owner = lv
	for c in twin.get_children():
		c.owner = lv
	twin.position += Vector3(0, 0, 22)
	var police := _house(lv, "警察局")
	var r3 := police.rect()
	var gone := police.get_children().filter(func(n): return n is LevelItem and n.类别 == "props").size()
	police.free()
	var tree: LevelItem = null
	for t: LevelItem in lv.get_node("树木").get_children():
		if tree == null and not t.占地.is_empty() and t.position.x > 150.0 and t.position.x < 230.0:
			tree = t
	tree.position += Vector3(2, 0, 1)
	var tree_at := Vector2(tree.position.x, tree.position.z) * 16.0
	var extra := twin.get_children().filter(func(n): return n is LevelItem and n.类别 == "props").size()
	var ps := PackedScene.new()
	_check(ps.pack(lv) == OK and ResourceSaver.save(ps, "user://moved.scn") == OK, "the changed scene is saved")
	lv.free()
	LevelLoad.swap["town"] = "user://moved.scn"
	await _raid()
	var m := raid.map
	var same := 0
	var all := 0
	for y in range(r.position.y, r.end.y):
		for x in range(r.position.x, r.end.x):
			var c := Vector2i(x, y)
			all += 1
			same += int(was.wall_at(c) == m.wall_at(c + TO) and was.inside_at(c) == m.inside_at(c + TO) and was.windows.has(c) == m.windows.has(c + TO))
	_check(same == all, "the clinic stands %s further (%d of %d cells)" % [TO, same, all])
	_check(m.wall_at(r.position) < 0 and m.inside_at(r.position + Vector2i(3, 3)) == 0 and not m.is_solid(r.position), "and no longer where it was")
	_check(m.props.size() == was.props.size() - gone + extra, "props: %d, less %d of the police, more %d of the second home = %d (%d went with the clinic)" % [was.props.size(), gone, extra, m.props.size(), inside])
	_check(m.wall_at(r2.position) >= 0 and m.wall_at(r2.position + Vector2i(0, 22)) == was.wall_at(r2.position), "the home stands there twice")
	_check(m.wall_at(r3.position) < 0 and m.inside_at(r3.get_center()) == 0, "the police station is gone")
	_check(m.props.any(func(p): return p.pos.distance_to(tree_at) < 1.0), "the tree stands in its new place")
	_check(m.is_solid(m.cell_of(tree_at)), "and is in the way there")
	var mid := Vector2(r.get_center() + TO) * 16.0
	await _look(mid + Vector2(0, r.size.y * 8 + 40), "clinic_front")
	await _look(mid, "clinic_inside")
	_check(raid.player.global_position.distance_to(mid) < 80.0 and m.in_room(m.cell_of(raid.player.global_position)), "one can stand in it")
	await _look(Vector2(r.get_center()) * 16.0 - Vector2(0, 30), "clinic_old_place")
	await _look(Vector2(r2.get_center() + Vector2i(0, 22)) * 16.0 + Vector2(30, 60), "second_home")
	await _look(Vector2(r3.get_center()) * 16.0, "no_police")
	LevelLoad.swap.clear()
	AutoTest.log_msg("PASS" if bad == 0 else "FAILED: %d" % bad)
	AutoTest.finish(0 if bad == 0 else 1)
