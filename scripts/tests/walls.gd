extends Node
## Walls that go down in front of the room the player is in (Walls3D.follow): rooms and doorways are found, what hides the
## room goes down and nothing else does, all of it comes up again outside. Pictures of rooms, a doorway and a wall on its way.
## --region=town|forest|hub (one only), --seed=N, --shots_n=N pictures per region.

var r: Raid
var bad := 0


func _arg(k: String, d: String) -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--%s=" % k):
			return a.get_slice("=", 1)
	return d


func _check(ok: bool, what: String) -> void:
	if not ok:
		bad += 1
		AutoTest.log_msg("FAIL " + what)


func _open(region: String) -> void:
	Game.flags["town"] = true
	Game.raid_region = "town" if region == "town" else "forest"
	Game.raid_seed = int(_arg("seed", "1037"))
	Game.raid_tod = _arg("tod", "morning")
	Game.raid_rain = false
	Game.raid_fog = false
	load("res://scripts/main.gd").next = "hub" if region == "hub" else "raid"
	Game.change_scene("res://scenes/main.tscn")
	await AutoTest.seconds(1.0)
	for c in get_tree().current_scene.get_children():
		if c is Raid:
			r = c
	if r.events:
		r.events.set_process(false)
	r.ui_layer.visible = false
	for e in r.enemies.duplicate():
		e.queue_free()
	r.enemies.clear()
	r._sorted_f = -100


## The walls as they are now are right for somebody in these rooms.
func _right(w: Walls3D, ids: Array, what: String) -> void:
	var m: MapData = r.map
	var low := {}
	for id in ids:
		for i in w.front[id]:
			low[i] = true
	var wrong := 0
	for y in m.ch:
		for x in m.cw:
			var i := y * m.cw + x
			if m.walls[i] < 0:
				continue
			var h := w.height(Vector2i(x, y))
			if absf(h - (Walls3D.KERB if low.has(i) else Walls3D.H)) > 0.01:
				wrong += 1
	_check(wrong == 0, "%s: %d cells of wall stand wrong" % [what, wrong])
	# nothing as high as a wall is left between the floor of the room and the camera
	var hid := 0
	for y in m.ch:
		for x in m.cw:
			if w.room_of[y * m.cw + x] in ids:
				for d in [Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1)]:
					if m.wall_at(Vector2i(x, y) + d) >= 0 and w.height(Vector2i(x, y) + d) > 1.0:
						hid += 1
	_check(hid == 0, "%s: %d cells of wall hide the room" % [what, hid])


func _stand(c: Vector2i, t := 0.9) -> void:
	r.player.global_position = r.map.cell_center(c)
	r.player.test_aim = r.player.global_position + Vector2(60, 20)
	await AutoTest.seconds(t)


func _region(region: String) -> void:
	await _open(region)
	var w: Walls3D = r.view3d.scenery.walls
	var m: MapData = r.map
	var sizes := {}
	var mid := {}
	for y in m.ch:
		for x in m.cw:
			var id := w.room_of[y * m.cw + x]
			if id > 0:
				sizes[id] = int(sizes.get(id, 0)) + 1
				mid[id] = (mid.get(id, Vector2.ZERO) as Vector2) + Vector2(x, y)
	var ids: Array = sizes.keys()
	ids.sort_custom(func(a, b): return sizes[a] > sizes[b])
	var kerb := 0
	for id in ids:
		kerb += w.front[id].size()
	AutoTest.log_msg("%s: %d rooms, the largest %s cells, %d doorways, %d cells of wall go down for somebody" % [region, ids.size(),
		str(ids.slice(0, 6).map(func(k): return sizes[k])), w.gaps.size(), kerb])
	_check(not ids.is_empty(), region + ": no rooms")
	_right(w, [], region + " outside")
	var n := int(_arg("shots_n", "4"))
	for k in mini(n, ids.size()):
		var id: int = ids[k * maxi(1, ids.size() / (n * 2))]
		var c0: Vector2 = mid[id] / float(sizes[id])
		var best := Vector2i(-1, -1)
		for y in m.ch:
			for x in m.cw:
				if w.room_of[y * m.cw + x] == id and not m.is_solid(Vector2i(x, y)) and (best.x < 0 or Vector2(x, y).distance_to(c0) < Vector2(best).distance_to(c0)):
					best = Vector2i(x, y)
		if best.x < 0:
			continue
		if k == 1:                 # a wall on its way down
			await _stand(best, 0.1)
			await AutoTest.shot(region + "_going_down")
		await _stand(best)
		_right(w, [id], "%s room %d" % [region, id])
		await AutoTest.shot("%s_room%d" % [region, k])
	# somebody he sees in another room: that one opens too, and closes when he is gone
	if ids.size() > 1:
		var cell := {}
		for y in m.ch:
			for x in m.cw:
				var c := Vector2i(x, y)
				if w.room_at(c) in [ids[0], ids[1]] and not m.is_solid(c):
					cell[w.room_at(c)] = c
		if cell.size() == 2:
			await _stand(cell[ids[0]])
			w.follow(cell[ids[0]], [cell[ids[1]]], 0.0)
			await AutoTest.seconds(0.7)
			_right(w, [ids[0], ids[1]], region + " somebody in another room")
			await AutoTest.seconds(1.6)
			_right(w, [ids[0]], region + " nobody there any more")
	# in a doorway both rooms are open
	for g: Vector2i in w.gaps:
		if w.gaps[g].size() == 2 and not m.is_solid(g):
			await _stand(g)
			_right(w, w.gaps[g], region + " doorway")
			await AutoTest.shot(region + "_doorway")
			break
	# a locked door in a wall that goes down, with bullet holes beside it
	for d in m.doors:
		var c := Vector2i(d.cells[0])
		var inner := c - (Vector2i(0, 1) if int(d.rot) % 2 == 0 else Vector2i(1, 0))
		var id := w.room_at(inner)
		if id == 0 or not w.front[id].has(c.y * m.cw + c.x):
			continue
		await _stand(inner + (Vector2i(0, 6) if int(d.rot) % 2 == 0 else Vector2i(6, 0)))
		for k in 5:
			r.view3d.hit_wall(m.cell_center(c) + (Vector2(-14 - k * 7, 8) if int(d.rot) % 2 == 0 else Vector2(8, -14 - k * 7)) - Vector2(0, View3D.GUN_H),
				Vector2(0, 1) if int(d.rot) % 2 == 0 else Vector2(1, 0))
		await AutoTest.seconds(0.2)
		await AutoTest.shot(region + "_door_up")
		await _stand(inner)
		await AutoTest.shot(region + "_door_down")
		break
	# and outside everything comes up again
	await _stand(m.cell_of(m.player_spawn))
	_check(w.down.is_empty() or not w.here.is_empty(), region + ": walls are still down outside")
	if w.here.is_empty():
		_right(w, [], region + " outside again")


func run() -> void:
	var one := _arg("region", "")
	for region in ([one] if one != "" else ["forest", "town", "hub"]):
		await _region(region)
	AutoTest.finish(1 if bad > 0 else 0)
