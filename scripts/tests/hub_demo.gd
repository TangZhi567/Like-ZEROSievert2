extends Node
## Demo recording, not a regression test: tools/record_demo.py runs it under Godot's Movie Maker
## (started with --start=title). Title screen; the camp: past the fire into the trader's house, the inventory;
## a dusk raid: up to a raider group, a firefight, searching a body; the town in the snow: a pack of mutants comes
## running; a rainy night: men with flashlights, lightning. Logs "MARK <name> frame=<n>" lines; the recorder cuts
## the clips there.

const DIRS := [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1),
	Vector2i(1, 1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(-1, -1)]
const HP_FLOOR := 60.0

var r: Raid
var aim_dir := Vector2.RIGHT
var pics := "--pics=1" in OS.get_cmdline_user_args()
var pic_t := 0
var pic_n := 0


func _raid() -> Raid:
	for c in get_tree().current_scene.get_children():
		if c is Raid:
			return c
	return null


func _mark(name_: String) -> void:
	AutoTest.log_msg("MARK %s frame=%d" % [name_, Engine.get_frames_drawn()])


## One frame. `--pics=1` (trying the script out without recording): a small picture every 0.5 s in <shots>/demo_NNN.jpg.
func _dt() -> float:
	await get_tree().process_frame
	if r and r.player and not r.player.dead:
		r.player.hp = maxf(r.player.hp, HP_FLOOR)
	if pics and Game.ms() > pic_t:
		pic_t = Game.ms() + 500
		var img := get_viewport().get_texture().get_image()
		img.resize(640, 360, Image.INTERPOLATE_BILINEAR)
		img.save_jpg("%s/demo_%03d.jpg" % [AutoTest.shot_dir, pic_n], 0.85)
		pic_n += 1
	return get_process_delta_time()


func _goto(next: String) -> void:
	Main.next = next
	Game.change_scene("res://scenes/main.tscn")
	await AutoTest.seconds(0.3)
	r = _raid()


## Shortest walk on the cell grid (8 neighbours, no corner cutting), then pulled tight where the way is clear.
func _path(from: Vector2, to: Vector2) -> Array:
	var m: MapData = r.map
	var a := m.cell_of(from)
	var b := m.cell_of(to)
	var prev := {a: a}
	var q: Array[Vector2i] = [a]
	var head := 0
	while head < q.size() and not prev.has(b):
		var cur: Vector2i = q[head]
		head += 1
		for d: Vector2i in DIRS:
			var n := cur + d
			if prev.has(n) or m.is_solid(n):
				continue
			if d.x != 0 and d.y != 0 and (m.is_solid(cur + Vector2i(d.x, 0)) or m.is_solid(cur + Vector2i(0, d.y))):
				continue
			prev[n] = cur
			q.append(n)
	if not prev.has(b):
		return [to]
	var pts: Array = [to]
	var c: Vector2i = prev[b]
	while c != a:
		pts.push_front(m.cell_center(c))
		c = prev[c]
	# string pulling: from each point, jump to the farthest one reachable in a straight line
	var out: Array = []
	var at := from
	var i := 0
	while i < pts.size():
		var j := pts.size() - 1
		while j > i and not _clear(at, pts[j]):
			j -= 1
		out.append(pts[j])
		at = pts[j]
		i = j + 1
	return out


func _clear(a: Vector2, b: Vector2) -> bool:
	var n := int(a.distance_to(b) / 4.0) + 1
	for k in n + 1:
		var p := a.lerp(b, float(k) / n)
		for o: Vector2 in [Vector2(6, 6), Vector2(-6, 6), Vector2(6, -6), Vector2(-6, -6)]:
			if r.map.is_solid(r.map.cell_of(p + o)):
				return false
	return true


func _face(d: Vector2, k := 0.12) -> void:
	var nd := aim_dir.lerp(d.normalized(), k)
	if nd.length() > 0.2:
		aim_dir = nd.normalized()


## Walk the points, looking where he goes (or at look_at); gives up after max_t seconds.
func _walk(pts: Array, max_t := 15.0, look_at := Vector2.INF) -> void:
	var p := r.player
	var t := 0.0
	var i := 0
	while i < pts.size() and t < max_t:
		var d: Vector2 = (pts[i] as Vector2) - p.global_position
		if d.length() < 6.0:
			i += 1
			continue
		p.test_move = d.normalized()
		_face(d if look_at == Vector2.INF else look_at - p.global_position)
		p.test_aim = p.global_position + aim_dir * 70.0
		t += await _dt()
	p.test_move = Vector2.ZERO


func _idle(t: float, look_at := Vector2.INF) -> void:
	var p := r.player
	p.test_move = Vector2.ZERO
	while t > 0.0:
		if look_at != Vector2.INF:
			_face(look_at - p.global_position, 0.08)
		p.test_aim = p.global_position + aim_dir * 70.0
		t -= await _dt()


func run() -> void:
	await AutoTest.frames(5)
	r = _raid()
	if r.title_mode:
		_mark("title_start")
		await AutoTest.seconds(3.5)
		_mark("title_end")
		await _goto("hub")
	await _camp()
	await _raid_part()
	await _town_part()
	await _night_part()
	AutoTest.finish(0)


func _camp() -> void:
	var m: MapData = r.map
	var p := r.player
	p.global_position = m.cell_center(Vector2i(21, 22))
	aim_dir = Vector2(1, -0.4).normalized()
	p.test_aim = p.global_position + aim_dir * 70.0
	await AutoTest.seconds(1.0)
	_mark("camp_start")
	await _idle(0.5)
	await _walk(_path(p.global_position, m.cell_center(Vector2i(28, 18))))
	await _walk(_path(p.global_position, m.cell_center(Vector2i(35, 13))))
	await _walk(_path(p.global_position, m.cell_center(Vector2i(35, 10))))
	await _idle(1.0, m.cell_center(Vector2i(37, 8)))
	r.hud.open_inventory(null)
	await AutoTest.seconds(2.6)
	if r.hud.inv_ui and r.hud.inv_ui.has_method("close"):
		r.hud.inv_ui.close()
	await _idle(0.5, m.cell_center(Vector2i(37, 8)))
	_mark("camp_end")


func _raid_part() -> void:
	Game.raid_tod = "dusk"
	Game.raid_rain = false
	Game.raid_fog = false
	var env_seed := OS.get_environment("GREYPINE_DEMO_SEED")
	Game.raid_seed = int(env_seed) if env_seed != "" else 4242
	Game.world = {"threat": 2, "events": [], "day": Game.day}
	await _goto("raid")
	var p := r.player
	# the raider group (2+) with the most walls around it; everyone else near it is sent away
	var groups := {}
	for e in r.enemies:
		if e is Raider and e.team == 1 and not e.dead:
			groups.get_or_add(e.group, []).append(e)
	var best: Array = []
	var best_score := -1.0
	for g in groups:
		var mem: Array = groups[g]
		if mem.size() < 2:
			continue
		var c := Vector2.ZERO
		for e in mem:
			c += e.global_position
		c /= mem.size()
		var walls := 0
		var cc := r.map.cell_of(c)
		for y in range(-5, 6):
			for x in range(-5, 6):
				if r.map.wall_at(cc + Vector2i(x, y)) >= 0:
					walls += 1
		var score := walls + 4.0 * minf(mem.size(), 3)
		if score > best_score:
			best_score = score
			best = mem
	var center := Vector2.ZERO
	for e in best:
		center += e.global_position
	center /= maxi(1, best.size())
	for e in r.enemies:
		if not best.has(e) and e.global_position.distance_to(center) < 800.0:
			e.global_position += Vector2(4000, 0)
			e.process_mode = Node.PROCESS_MODE_DISABLED
	# start south of them (toward the camera), in the open, with a clear look at them
	var start := r.free_pos_near(center + Vector2(50, 205))
	for k in 24:
		var a := PI * 0.5 + (k >> 1) * 0.22 * (1.0 if k % 2 == 0 else -1.0)
		var s := r.free_pos_near(center + Vector2.from_angle(a) * 215.0)
		if r.line_of_sight(s + Vector2(0, -8), center + Vector2(0, -8)):
			start = s
			break
	p.global_position = start
	p.max_hp = 100.0
	p.hp = 100.0
	aim_dir = (center - start).normalized()
	p.test_aim = start + aim_dir * 70.0
	AutoTest.log_msg("raid: seed=%d group=%d score=%.0f start=%s center=%s" % [Game.raid_seed, best.size(), best_score, str(start), str(center)])
	await AutoTest.seconds(1.0)    # the camera settles on the new spot (the recorder cuts this away)
	_mark("raid_start")
	# walk up until someone is in sight
	var t := 0.0
	var path := _path(p.global_position, r.free_pos_near(center))
	var i := 0
	while t < 6.0 and _target(best, 240.0) == null and i < path.size():
		var d: Vector2 = (path[i] as Vector2) - p.global_position
		if d.length() < 6.0:
			i += 1
			continue
		p.test_move = d.normalized()
		_face(d)
		p.test_aim = p.global_position + aim_dir * 70.0
		t += await _dt()
	# firefight: bursts at the nearest one in sight, side-stepping
	t = 0.0
	var side := 1.0
	var side_t := 0.8
	var quiet := 0.0
	var lost := 0.0
	while t < 16.0 and quiet < 1.5:
		var tg := _target(best, 380.0)
		if tg:
			quiet = 0.0
			lost = 0.0
			var to_e: Vector2 = (tg.global_position - p.global_position).normalized()
			p.test_aim = tg.global_position + Vector2(0, -10)
			aim_dir = to_e
			p.test_fire = fmod(t, 0.7) < 0.4
			p.test_move = Vector2(-to_e.y, to_e.x) * side * 0.55
		else:
			p.test_fire = false
			p.test_move = Vector2.ZERO
			lost += 1.0 / 60.0
			if _alive(best) == 0 or t > 14.0:
				quiet += 1.0 / 60.0
			elif lost > 0.5:
				_hunt(best)
		side_t -= 1.0 / 60.0
		if side_t <= 0.0:
			side = -side
			side_t = 1.1
		if p.weapon and p.weapon.ammo == 0 and not p.weapon.is_reloading():
			p.request_reload()
		p.hp = maxf(p.hp, HP_FLOOR)
		t += await _dt()
	p.test_fire = false
	p.test_move = Vector2.ZERO
	AutoTest.log_msg("fight: %.1f s, %d of %d left, hp %.0f" % [t, _alive(best), best.size(), p.hp])
	# search the nearest body
	var body: Node2D = null
	for e in best:
		if is_instance_valid(e) and e.dead and (body == null or e.global_position.distance_to(p.global_position) < body.global_position.distance_to(p.global_position)):
			body = e
	if body:
		var stand := body.global_position + Vector2(0, 8)
		if r.map.is_solid(r.map.cell_of(stand)):
			stand = body.global_position
		await _walk(_path(p.global_position, stand), 6.0, body.global_position)
		await _idle(0.4, body.global_position)
		r.try_interact()
		await AutoTest.seconds(2.8)
		AutoTest.log_msg("loot open: %s" % str(r.ui_open))
		if r.hud.inv_ui and r.hud.inv_ui.has_method("close"):
			r.hud.inv_ui.close()
	await AutoTest.seconds(0.8)
	_mark("raid_end")


## Nobody in sight: goes after the nearest one who is still alive.
var way: Array = []
var way_f := -100
func _hunt(mem: Array) -> void:
	var p := r.player
	if Engine.get_process_frames() - way_f > 30:
		way_f = Engine.get_process_frames()
		var near: Node2D = null
		for e in mem:
			if is_instance_valid(e) and not e.dead and (near == null or e.global_position.distance_to(p.global_position) < near.global_position.distance_to(p.global_position)):
				near = e
		way = _path(p.global_position, near.global_position) if near else []
	while not way.is_empty() and (way[0] as Vector2).distance_to(p.global_position) < 6.0:
		way.pop_front()
	if way.is_empty():
		return
	var d: Vector2 = (way[0] as Vector2) - p.global_position
	p.test_move = d.normalized()
	_face(d)
	p.test_aim = p.global_position + aim_dir * 70.0


## An open place: no wall within w cells to the sides and h up and down.
func _open(near: Vector2, w: int, h: int) -> Vector2:
	var m: MapData = r.map
	var rc := m.cell_of(near)
	for rad in 26:
		for dy in range(-rad, rad + 1):
			for dx in range(-rad, rad + 1):
				if maxi(absi(dx), absi(dy)) != rad:
					continue
				var ok := true
				for y in range(-h, h + 1):
					for x in range(-w, w + 1):
						if m.is_solid(rc + Vector2i(dx + x, dy + y)):
							ok = false
				if ok:
					return m.cell_center(rc + Vector2i(dx, dy))
	return near


## Right / down in the picture (px on the ground) -> map.
func _scr(v: Vector2) -> Vector2:
	return Vector2(0.7071, -0.7071) * v.x + Vector2(0.7071, 0.7071) * v.y


func _send_away() -> void:
	for e in r.enemies:
		if is_instance_valid(e):
			e.queue_free()
	r.enemies.clear()
	r._sorted_f = -100           # (its lists of who is where are kept for a moment)


## Shoots whoever is closest, steps back from what comes too near.
func _fight(mem: Array, max_t: float, retreat := false) -> void:
	var p := r.player
	var t := 0.0
	var quiet := 0.0
	while t < max_t and quiet < 1.2:
		var tg := _target(mem, 420.0)
		if tg:
			quiet = 0.0
			var to_e: Vector2 = tg.global_position - p.global_position
			p.test_aim = tg.global_position + Vector2(0, -10)
			aim_dir = to_e.normalized()
			p.test_fire = fmod(t, 0.6) < 0.4
			p.test_move = Vector2.ZERO
			if retreat and to_e.length() < 90.0:
				p.test_move = -to_e.normalized().rotated(0.5)
		else:
			p.test_fire = false
			p.test_move = Vector2.ZERO
			if _alive(mem) == 0 or t > max_t * 0.7:
				quiet += 1.0 / 60.0
		if p.weapon and p.weapon.ammo == 0 and not p.weapon.is_reloading():
			p.request_reload()
		p.hp = maxf(p.hp, HP_FLOOR)
		t += await _dt()
	p.test_fire = false
	p.test_move = Vector2.ZERO
	AutoTest.log_msg("fight: %.1f s, %d of %d left, hp %.0f" % [t, _alive(mem), mem.size(), p.hp])


func _town_part() -> void:
	Game.flags["town"] = true
	Game.raid_region = "town"
	Game.raid_tod = "morning"
	Game.raid_seed = 1037
	await _goto("raid")
	r.events.set_process(false)
	_send_away()
	var p := r.player
	p.max_hp = 100.0
	p.hp = 100.0
	# past the cars in front of the clinic
	for poi in r.map.pois:
		if poi.name == "诊所":
			var lot: Rect2i = poi.rect
			var c := r.map.cell_center(Vector2i(lot.get_center().x, lot.end.y + 3))
			p.global_position = r.free_pos_near(c + Vector2(-190, 20))
			aim_dir = Vector2.RIGHT
			p.test_aim = p.global_position + aim_dir * 70.0
			await AutoTest.seconds(1.5)
			_mark("street_start")
			await _walk(_path(p.global_position, r.free_pos_near(c + Vector2(230, 10))), 6.5)
			await _idle(0.3)
			_mark("street_end")
			break
	var at := _open(r.map.places["square"], 7, 3)
	p.global_position = at + Vector2(-60, 30)
	p.max_hp = 100.0
	p.hp = 100.0
	aim_dir = Vector2(1, -0.3).normalized()
	p.test_aim = p.global_position + aim_dir * 70.0
	await AutoTest.seconds(1.2)
	_mark("town_start")
	await _walk([at + Vector2(10, 10)])
	var pack: Array = []
	for q in [Vector2(150, -70), Vector2(215, 10), Vector2(235, -55), Vector2(170, 95), Vector2(300, 30), Vector2(290, -90)]:
		var a: Actor = r.spawn_ai("mutant", r.free_pos_near(p.global_position + _scr(q)), 77)
		a.aim_dir = (p.global_position - a.global_position).normalized()
		pack.append(a)
	await _idle(0.9, pack[1].global_position)
	r.make_noise(p.global_position, 420.0, p)
	await _fight(pack, 9.0, true)
	await _idle(0.6)
	_mark("town_end")


func _night_part() -> void:
	Game.raid_region = "forest"
	Game.raid_tod = "night"
	Game.raid_rain = true
	Game.raid_seed = 1037
	await _goto("raid")
	r.events.set_process(false)
	_send_away()
	var p := r.player
	# a camp of theirs in the rain: three men with flashlights around the fire
	var fire := r.map.player_spawn
	for poi in r.map.pois:
		if str(poi.name) == "营地":
			fire = r.map.cell_center((poi.rect as Rect2i).get_center())
	var men: Array = []
	for k in 3:
		var off := _scr([Vector2(34, -26), Vector2(62, 22), Vector2(-8, -44)][k])
		var a: Actor = r.spawn_ai(["raider_a", "raider_c", "raider_b"][k], r.free_pos_near(fire + off), 78)
		a.set("torch", true)
		a.aim_dir = _scr([Vector2(1, -0.4), Vector2(0.6, 1), Vector2(-1, 0.2)][k]).normalized()
		a.set("look_angle", a.aim_dir.angle())
		men.append(a)
	var at := r.free_pos_near(fire + _scr(Vector2(-165, 40)))
	for k in 24:
		var d := _scr(Vector2(-165, 40)).rotated((k >> 1) * 0.16 * (1.0 if k % 2 == 0 else -1.0))
		var q := r.free_pos_near(fire + d)
		if r.line_of_sight(q + Vector2(0, -8), fire + Vector2(0, -8)):
			at = q
			break
	p.global_position = at
	p.max_hp = 100.0
	p.hp = 100.0
	p.torch = false
	aim_dir = (fire - at).normalized()
	p.test_aim = at + aim_dir * 70.0
	AutoTest.log_msg("night: fire %s, player %s" % [str(fire), str(at)])
	for m in men:
		m.set_physics_process(false)          # (they have not seen him yet)
	await AutoTest.seconds(1.2)
	_mark("night_start")
	await _idle(1.0, fire)
	r.events.lightning(0.15)
	await _idle(1.3, fire)
	for m in men:
		m.set_physics_process(true)
	p.torch = true
	await _fight(men, 9.0)
	await _idle(0.8)
	_mark("end")


func _alive(mem: Array) -> int:
	var n := 0
	for e in mem:
		if is_instance_valid(e) and not e.dead:
			n += 1
	return n


func _target(mem: Array, max_d: float) -> Node2D:
	var best: Node2D = null
	var bd := max_d
	for e in mem:
		if is_instance_valid(e) and not e.dead and r.visibility_at(e.global_position) > 0.5:
			var d: float = e.global_position.distance_to(r.player.global_position)
			if d < bd:
				bd = d
				best = e
	return best
