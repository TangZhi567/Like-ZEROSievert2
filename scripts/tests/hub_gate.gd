extends "res://scripts/tests/hub_pause.gd"
## Push the same collision body against both jambs, by foot and by bike.

func _push(r: Raid, x: float, dx: float, bike: bool) -> void:
	var p := r.player
	var door := r.camp_gate
	p.test_aim = door.get_center()
	p.velocity = Vector2.ZERO
	p.global_position = Vector2(x, door.position.y - 30)
	if bike:
		var v: Dictionary = r.transport.fleet[0]
		v.pos = p.global_position
		r.transport._sync(v)
		r.transport.toggle()
	_check(p.riding() == bike, "vehicle state %s" % bike)
	p.test_move = Vector2(dx, 1).normalized()
	var max_y := p.global_position.y
	for i in 48:
		await get_tree().physics_frame
		max_y = maxf(p.global_position.y, max_y)
	p.test_move = Vector2.ZERO
	var kind := "bike" if bike else "foot"
	var limit := door.position.y - (MapData.CELL if bike else 0)
	_check(max_y <= limit and max_y > limit - 14 and not r.ui_open and r.mode == "hub", "%s x=%.0f dir=%.2f stopped y=%.2f" % [kind, x, dx, max_y])
	if dx == 0:
		_check(r.nearest_interact().get("kind", "") == "deploy", "reachable from inside")
		await AutoTest.seconds(0.2)
		await AutoTest.shot(kind)
	if bike:
		r.try_interact()
		_check(not r.ui_open, "riding cannot start combat")
		r.transport.toggle()
		_check(not p.riding() and p.global_position.y <= door.position.y, "dismounted on inside")


func run() -> void:
	await AutoTest.seconds(0.6)
	var r := _raid()
	var door := r.camp_gate
	var c := door.get_center()
	var below := r.map.cell_of(c + Vector2.DOWN * 24)
	var above := r.map.cell_of(c + Vector2.UP * 24)
	_check(door.size.x >= 32 and r._piece(below) != r._piece(above), "pathfinding closed across doorway")
	for bike in [false, true]:
		await _push(r, c.x + 8, 0.0, bike)
		await _push(r, door.position.x + 10, -0.31, bike)
		await _push(r, door.end.x - 10, 0.31, bike)
	var p := r.player
	p.global_position = c + Vector2.UP * 14
	await AutoTest.frames(3)
	await _key(KEY_E)
	if not r.hud.inv_ui is Dialog:
		_check(false, "gate menu missing")
		AutoTest.finish(1)
		return
	await _key(KEY_ESCAPE)
	_check(not r.ui_open and r.mode == "hub", "cancel stays inside")
	await _key(KEY_E)
	await _key(KEY_2)
	await AutoTest.seconds(1.0)
	r = _raid()
	if not r.is_outskirts():
		_check(false, "safe route missing")
		AutoTest.finish(1)
		return
	_check(r.hud._nav_marks().any(func(pin): return pin.label == "回营地"), "outer map marks the return trip")
	await _key(KEY_M)
	await AutoTest.frames(5)
	var hits: Array = r.hud.map_hits
	for i in hits.size():
		for j in i:
			_check(not hits[i].box.intersects(hits[j].box), "separate labels %s / %s" % [hits[i].pin.label, hits[j].pin.label])
	await AutoTest.shot("outer_map")
	await _key(KEY_M)
	p = r.player
	for side: Vector2 in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]:
		var edge: Vector2 = r.map.px_size() * (Vector2.ONE + side) * 0.5
		p.global_position = edge - side * 31
		p.velocity = Vector2.ZERO
		p.test_move = side
		for j in 30:
			await get_tree().physics_frame
		p.test_move = Vector2.ZERO
		_check((edge - p.global_position).dot(side) >= 15.9, "solid map edge %s" % side)
	p.velocity = Vector2.ZERO
	p.global_position = r.map.player_spawn
	await AutoTest.frames(4)
	await _key(KEY_E)
	await AutoTest.seconds(0.8)
	_check(_raid().mode == "hub", "returned via interaction")
	AutoTest.finish(1 if failed else 0)
