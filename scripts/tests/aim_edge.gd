extends Node
## Raid edges stop the player; the crosshair point is the bullet impact point:
## an open cursor ray gives the far point (a flat shot towards the cursor), and a cursor ray
## crossing a solid thing picks that thing even when the player stands off its axis.

var r: Raid
var bad := 0


func _check(ok: bool, what: String) -> void:
	if not ok:
		bad += 1
		AutoTest.log_msg("FAIL " + what)


func _open() -> void:
	Game.raid_region = "forest"
	Game.raid_seed = 1037
	Game.raid_tod = "morning"
	Game.raid_rain = false
	Game.raid_fog = false
	load("res://scripts/main.gd").next = "raid"
	Game.change_scene("res://scenes/main.tscn")
	await AutoTest.seconds(1.0)
	for c in get_tree().current_scene.get_children():
		if c is Raid:
			r = c
	_check(r != null and not r.is_hub(), "a raid booted")
	if r == null:
		AutoTest.finish(1)
		return
	for e in r.enemies.duplicate():
		if is_instance_valid(e):
			e.queue_free()
	r.enemies.clear()


func _lane(n: int) -> Vector2i:
	for y in range(20, r.map.ch - 20):
		for x in range(20, r.map.cw - 20 - n):
			var ok := true
			for k in range(-2, n):
				for dy in [-1, 0, 1]:
					if r.map.is_solid(Vector2i(x + k, y + dy)):
						ok = false
						break
				if not ok:
					break
			if ok:
				return Vector2i(x, y)
	return Vector2i(40, 40)


func _edge() -> void:
	var p := r.player
	var extent := r.map.px_size()
	for side: Vector2 in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]:
		var edge: Vector2 = extent * (Vector2.ONE + side) * 0.5
		p.global_position = edge - side * 31
		p.velocity = Vector2.ZERO
		p.test_move = side
		for j in 48:
			await get_tree().physics_frame
		p.test_move = Vector2.ZERO
		var gap := (edge - p.global_position).dot(side)
		_check(gap >= 2.0 and gap < 20.0, "map edge blocks walker %s gap=%.2f" % [str(side), gap])
		_check(r.map.in_bounds(r.map.cell_of(p.global_position)), "still on the map %s" % str(side))
	p.velocity = Vector2.ZERO


func _shots() -> void:
	var p := r.player
	for e in r.enemies.duplicate():
		if is_instance_valid(e):
			e.queue_free()
	r.enemies.clear()
	var spot := _lane(32)
	p.global_position = r.map.cell_center(spot)
	p.test_aim = p.global_position + Vector2(-100, 0)
	p.test_aim_hold = true
	await AutoTest.seconds(0.15)
	# holding right (iron sights) every gun the player fires lands exactly on the aim point
	for id in ["kr7", "db12", "bk41"]:
		if not Items.db.has(id):
			continue
		p.slots[0] = id
		p.slot_mods[0] = {}
		p.slot_i = 0
		p.equip(id, true)
		var dist: float = 300.0 if id != "db12" else 160.0
		var foe: Raider = r.spawn_ai("raider_a", p.global_position + Vector2(dist, 0), 91, "pm9")
		foe.set_physics_process(false)
		foe.max_hp = 100000.0
		foe.hp = 100000.0
		p.test_aim = foe.global_position + Vector2(0, -11)
		await AutoTest.frames(4)
		var misses := 0
		var shots := 0
		for k in 4:
			var hp0 := foe.hp
			# keep the magazine topped up so every sample actually fires a round
			# (DB-12 holds only two shells and would dry-fire on shots 3–4)
			p.weapon.ammo = int(p.weapon.def.get("mag", 1))
			p.test_fire = true
			await AutoTest.frames(2)
			p.test_fire = false
			await AutoTest.frames(int(ceil(p.weapon.def.get("interval", 0.2) * 60.0)) + 70)
			shots += 1
			if foe.hp >= hp0:
				misses += 1
		_check(misses == 0, "%s: %d of %d shots missed the aim point" % [id, misses, shots])
		r.enemies.erase(foe)
		foe.queue_free()
		await AutoTest.frames(2)
	p.test_aim_hold = false


## Standing right beside a wall, the crosshair is NOT blocked by the wall: the pointer and
## crosshair can sit on the far side, the character faces the wall, and the shot from the muzzle
## still hits the wall first.
func _wall_cursor() -> void:
	var v: View3D = r.view3d
	var cam: Camera3D = v.cam
	var m := r.map
	var wall := Vector2i(-1, -1)
	var stand := Vector2i(-1, -1)
	for y in range(4, m.ch - 4):
		for x in range(6, m.cw - 6):
			if m.wall_at(Vector2i(x, y)) < 0 or m.windows.has(Vector2i(x, y)):
				continue
			var left := Vector2i(x - 1, y)
			var right := Vector2i(x + 1, y)
			var far_cell := Vector2i(x + 2, y)
			var open := true
			for c: Vector2i in [left, right, far_cell]:
				if m.wall_at(c) >= 0 or m.is_solid(c):
					open = false
					break
			if open:
				wall = Vector2i(x, y)
				stand = left
				break
		if wall.x >= 0:
			break
	_check(wall.x >= 0, "found an adjacent wall to aim across")
	if wall.x < 0:
		return
	var p := r.player
	p.global_position = m.cell_center(stand)
	p.velocity = Vector2.ZERO
	p.test_aim = p.global_position + Vector2(48, 0)
	await AutoTest.seconds(0.35)       # let the camera finish following the teleport
	var far_point := m.cell_center(wall + Vector2i(2, 0))
	var mp := cam.unproject_position(View3D.lp3(far_point, View3D.GUN_H))
	var cursor: Vector2 = v.cursor_world(mp)
	_check(cursor.distance_to(far_point) < 1.0, "cursor point is the far gun-plane point %s (expect %s)" % [str(cursor), str(far_point)])
	var wall_rect := Rect2(Vector2(wall) * MapData.CELL, Vector2.ONE * MapData.CELL).grow(2.0)
	_check(cursor.x > wall_rect.end.x, "cursor is not clamped to the wall (x %.1f > %.1f)" % [cursor.x, wall_rect.end.x])
	var cross_screen := v.screen_of(cursor, View3D.GUN_H)
	_check(cross_screen.distance_to(mp) < 1.0, "crosshair screen point stays under the pointer (%.1f vs %.1f)" % [cross_screen.distance_to(mp), 0.0])
	p.test_aim = cursor
	await AutoTest.seconds(0.2)
	_check(p.aim_dir.x > 0.85, "character faces the wall beside it (aim_dir=%s)" % str(p.aim_dir))
	var mz := p.muzzle_world()
	var dir := (cursor - mz).normalized()
	var space := r.get_world_2d().direct_space_state
	var spawn := p.shot_origin(mz, dir)
	var q := PhysicsRayQueryParameters2D.create(spawn, spawn + dir * 120.0, Actor.LAYER_ACTOR | Actor.LAYER_BULLET)
	q.exclude = [p.hitbox.get_rid()]
	var hit := space.intersect_ray(q)
	_check(not hit.is_empty() and wall_rect.has_point(hit.position),
		"point-blank shot still hits the wall (spawn=%s hit=%s)" % [str(spawn), str(hit.get("position", Vector2.INF))])


func run() -> void:
	await _open()
	if r == null:
		return
	await _edge()
	await _shots()
	await _wall_cursor()
	AutoTest.log_msg("aim_edge %s (%d problems)" % ["PASS" if bad == 0 else "FAIL", bad])
	AutoTest.finish(0 if bad == 0 else 1)