extends "res://scripts/tests/hub_demo.gd"

var tactical := OS.get_environment("POST_CONTROL") != "baseline"
var evade := OS.get_environment("POST_CONTROL") in ["", "evade","kite"]
var kite := OS.get_environment("POST_CONTROL") in ["","kite"]
var sprint_evade := false
var disengaging := false
var baited := false

func _engaged(e: Node2D) -> bool:
	return (e is Raider and e.target == r.player) or (e is Hound and e.prey == r.player)

func _hostile(max_d: float) -> Node2D:
	var mem: Array = []
	for e in r.enemies:
		if is_instance_valid(e) and e is Actor and r.player.hostile_to(e):
			mem.append(e)
	var best = null
	var dist := INF
	for e in mem:
		var d: float = r.player.global_position.distance_to(e.global_position) - (30 if e == sh_tg and e.hp < e.max_hp else 0)
		if d >= max_d:
			continue
		if evade and e == sh_tg and e.hp < e.max_hp:
			d -= 100
		if tactical and _engaged(e) and (disengaging or not r.player.hit_marks.is_empty()):
			d -= max_d + 30
		if not e.dead and d < dist and r.line_of_fire(r.player.global_position + Vector2(0,-8),e.global_position + Vector2(0,-8)):
			best = e
			dist = d
	return best


func _hit_from() -> Vector2:
	var p := r.player
	if not p.hit_marks.is_empty() and float(p.hit_marks[-1].t) > 0.9:
		return p.hit_marks[-1].src
	return Vector2.INF


var sh_tg: Node2D = null        # who is being shot at, his health, how long nothing has hit him
var sh_hp := 0.0
var sh_t := 0.0
var sh_path: Array = []
var sh_f := -100


func _shoot(tg: Node2D, t: float) -> void:
	var p := r.player
	var to_e: Vector2 = tg.global_position - p.global_position
	p.test_aim = tg.global_position + Vector2(0, -8) + tg.velocity * (to_e.length() / (float(p.weapon.def.speed) if p.weapon else 860.0))
	p.test_aim_hold = true
	Input.action_release("sprint")
	aim_dir = to_e.normalized()
	if not p.weapon:
		p.test_move = -aim_dir
		p.melee()
		return
	var rifle: bool = p.weapon.def.range >= 500 and tg is Raider
	var auto: bool = p.weapon != null and p.weapon.mode() == "auto"
	p.test_fire = (to_e.length() < 170 or fmod(t, 0.5) < 0.28) if auto else fmod(t, 0.19) < 0.08
	var side := Vector2(-aim_dir.y, aim_dir.x) * (1.0 if fmod(t, 5.0) < 2.5 else -1.0)
	p.test_move = -aim_dir if to_e.length() < 70.0 else side if to_e.length() < 150 else aim_dir
	if rifle:
		var gap := to_e.length()
		p.test_fire = gap < 145 or fmod(t, 0.48) < 0.19
		p.test_move = -aim_dir if gap < 155 else (Vector2.ZERO if p.test_fire else side)
	if evade and tg is Raider:
		Input.action_release("walk")
		p.test_aim = tg.global_position + Vector2(0,-11) + tg.velocity * (maxf(0,to_e.length()-16) / float(p.weapon.def.speed))
		var dist := to_e.length()
		if auto and dist < 240:
			p.test_fire = true
		var radial := clampf((dist - (260 if rifle else 185))/80.0,-0.7,0.5)
		p.test_move = (side + aim_dir*radial).normalized()
		if p.move_and_collide(p.test_move*14,true):
			p.test_move = (-side + aim_dir*radial).normalized()
		if kite and Game.quest_part("m_badger") == 1:
			var lateral := Vector2(-aim_dir.y,aim_dir.x)
			if lateral.dot(p.velocity) < 0:
				lateral = -lateral
			var gap := clampf((dist-235)/50,-1,0.5)
			if p.weapon.is_reloading():
				gap = -1.4
			p.test_move = (lateral + aim_dir*gap).normalized()
			if p.move_and_collide(p.test_move*20,true):
				p.test_move = (-lateral+aim_dir*gap).normalized()
			if auto:
				p.test_fire = true
	# Reposition if the target is obscured.
	if tg != sh_tg:
		AutoTest.log_msg("target %s dist=%.0f ammo=%d" % [tg.kind,to_e.length(),p.weapon.ammo if p.weapon else 0])
	if tg != sh_tg or tg.hp < sh_hp:
		sh_t = 0.0
	sh_tg = tg
	sh_hp = tg.hp
	sh_t += 1.0 / 60.0
	var free := r.line_of_fire(p.global_position + Vector2(0, -8), tg.global_position + Vector2(0, -8))
	if rifle and sh_t > 1.6:
		p.test_move = side
	if (not free or (not evade and not rifle and sh_t > 1.6)) and to_e.length() > 55.0:
		if Engine.get_process_frames() - sh_f > 40:
			sh_f = Engine.get_process_frames()
			sh_path = _path(p.global_position, r.free_pos_near(tg.global_position))
		while sh_path.size() > 1 and (sh_path[0] as Vector2).distance_to(p.global_position) < 7.0:
			sh_path.pop_front()
		if not sh_path.is_empty():
			p.test_aim_hold = false
			p.test_move = ((sh_path[0] as Vector2) - p.global_position).normalized()
		if not free:
			p.test_fire = false
	if tg is Raider and to_e.length() > 125 and to_e.length() < 200 and p.grenade_count() and p.aim_point.distance_to(tg.global_position) < 25 and sh_tg == tg and (tg.kind.contains("elite") or tg.kind.begins_with("boss")):
		p.throw_grenade()
	if to_e.length() < 30 and p.melee_target():
		p.melee()
	for ally in r.friends:
		if not is_instance_valid(ally) or ally == p or ally.dead:
			continue
		var line := Geometry2D.get_closest_point_to_segment(ally.global_position,p.global_position,p.test_aim + Vector2(0,10))
		if line.distance_to(ally.global_position) < 10:
			p.test_fire = false
			p.test_move = side
			break
	if p.weapon and p.weapon.ammo == 0 and not p.weapon.is_reloading():
		p.test_fire = false
		p.request_reload()


func _stop() -> void:
	Input.action_release("walk")
	Input.action_release("sprint")
	r.player.test_aim_hold = false
	r.player.test_fire = false
	r.player.test_move = Vector2.ZERO


## Runs while there is breath for it.
func _run(on: bool) -> void:
	var p := r.player
	if on and p.use_timer <= 0.0 and (p.sprinting or p.stamina > 55.0) and p.stamina > 8.0:
		Input.action_press("sprint")
	else:
		Input.action_release("sprint")


## Walks to goal, fights what comes into sight on the way. False when it took too long.
func _travel(goal: Vector2, max_t := 120.0, near := 10.0, fight_r := 405.0, sneak := false) -> bool:
	var p := r.player
	var path: Array = []
	var t := 0.0
	var still := 0.0
	var stuck := 0
	var last := p.global_position
	var check_pos := last
	var check_t := 0.0
	while t < max_t and r.state == "play":
		if p.global_position.distance_to(goal) < near or (r.is_hub() and p.global_position.distance_to(goal) < 21 and not r.nearest_interact().is_empty()):
			break
		var rifle: bool = p.weapon and p.weapon.def.range >= 500
		var tg := _hostile(minf(fight_r,390 if rifle else 320) if p.weapon else 0.0)
		Input.action_release("walk")
		var quiet: bool = tg is Raider and tg.target != p and p.hit_marks.is_empty()
		if tg is Hound and tg.prey != p and p.global_position.distance_to(tg.global_position) > 100:
			tg = null
			quiet = true
		if not sneak and quiet and rifle and tg and tg.team == 3 and tg.global_position.distance_to(goal) < 360:
			quiet = false
		if quiet and tg:
			var unaware: bool = p.can_takedown(tg)
			var range_px := p.global_position.distance_to(tg.global_position)
			if unaware and range_px < 33 and p.melee_target() == tg:
				p.melee()
				tg = null
			elif sneak or unaware or (tg.spot < 0.65 and range_px > 75):
				tg = null
		if sneak and not tg and p.hit_marks.is_empty() and p.global_position.distance_to(goal) < 480:
			quiet = true
		if quiet:
			Input.action_release("sprint")
			if not tg:
				Input.action_press("walk")
		# Break contact instead of advancing across open ground against weapons
		# that outrange the relief SMG, especially while carrying a quest item.
		if tg is Raider and p.weapon and p.weapon.def.range < 400:
			var to_enemy: Vector2 = tg.global_position - p.global_position
			if to_enemy.length() > 180 and to_enemy.normalized().dot(p.global_position.direction_to(goal)) < 0.25:
				tg = null
				quiet = false
		if tg and p.weapon.ammo == 0 and p.reserve_for(p.weapon.def.caliber) == 0:
			tg = null
		if not r.is_hub() and p.melee_target() and p.can_counter(p.melee_target()):
			p.melee()
		if not tg and not r.is_hub() and p.use_timer <= 0:
			if p.bleed > 0 and Game.pockets.count("bandage"):
				r.quick_use("quick_1")
			elif p.hp < 74 and Game.carried_invs().any(func(v): return v.count("medkit") > 0):
				r.quick_use("quick_2")
		var src := _hit_from()
		if tg:
			_shoot(tg, t)
			path.clear()
			still = 0.0
		else:
			p.test_fire = false
			p.test_aim_hold = false
			if t >= check_t + 2.5:
				if check_pos.distance_to(p.global_position) < 15 and not r.is_hub():
					stuck += 1
					path.clear()
					AutoTest.log_msg("repath " + str(p.global_position))
					if stuck >= 4:
						break
				check_t = t
				check_pos = p.global_position
			if path.is_empty():
				path = _camp_path(goal) if stuck > 0 else _route(goal)
				if path.is_empty() or path.back().distance_to(goal) < 16:
					path.append(goal)
			_run(not quiet and p.global_position.distance_to(goal) > 120.0 and src == Vector2.INF)
			if p.weapon and p.weapon.ammo < int(p.weapon.def.mag)*0.55 and not _hostile(310) and not p.weapon.is_reloading() and p.use_timer <= 0.0:
				p.request_reload()
			while path.size() > 1 and (path[0] as Vector2).distance_to(p.global_position) < 3.8:
				path.pop_front()
			for j in range(mini(path.size()-1, 5), 0, -1):
				var direct: Vector2 = path[j] - p.global_position
				if direct.length() < 46 and p.move_and_collide(direct,true) == null:
					path = path.slice(j)
					break
			var d: Vector2 = (path[0] as Vector2) - p.global_position
			if still > 0.22:
				d = d.rotated(1.35 if stuck % 2 == 0 else -1.35)
			p.test_move = d.normalized()
			_face(d if src == Vector2.INF else src - p.global_position, 0.12 if src == Vector2.INF else 0.3)
			p.test_aim = p.global_position + aim_dir * 70.0
			still = still + 1.0 / 60.0 if p.global_position.distance_to(last) < 0.4 else 0.0
			if still > 1.4:
				still = 0.0
				stuck += 1
				if stuck > 3:
					break
				path = []
				p.test_move = d.normalized().rotated(1.5 if stuck % 2 else -1.5)
				await AutoTest.frames(14)
		last = p.global_position
		t += await _dt()
	_stop()
	var ok := p.global_position.distance_to(goal) < near * 2.5
	if not ok:
		AutoTest.log_msg("travel: %.0f px short of %s after %.0f s" % [p.global_position.distance_to(goal), str(goal), t])
	return ok


## Stays near pos and fights until done says so (or max_t).
func _guard(pos: Vector2, radius: float, done: Callable, max_t: float) -> void:
	var p := r.player
	var t := 0.0
	var look := 0.0
	while t < max_t and not done.call() and r.state == "play":
		var tg := _hostile(385.0 if p.weapon and p.weapon.def.range >= 500 else 308.0)
		if tg is Hound and tg.prey != p and p.global_position.distance_to(tg.global_position) > 90:
			tg = null
		var src := _hit_from()
		if tg:
			_shoot(tg, t)
			if p.melee_target() and p.can_counter(p.melee_target()):
				p.melee()
			if p.global_position.distance_to(pos) > radius * 0.75:
				p.test_move = (pos - p.global_position).normalized()
		else:
			p.test_fire = false
			p.test_move = (pos - p.global_position).normalized() if p.global_position.distance_to(pos) > 8.0 else Vector2.ZERO
			look += 1.0 / 60.0
			_face(src - p.global_position if src != Vector2.INF else Vector2.from_angle(look * 0.9), 0.1)
			p.test_aim = p.global_position + aim_dir * 70.0
			if p.weapon and p.weapon.ammo < int(p.weapon.def.get("mag", 30)) / 2 and not p.weapon.is_reloading() and not _hostile(360):
				p.request_reload()
		t += await _dt()
	_stop()
	AutoTest.log_msg("guard: %.1f s" % t)


func _device(id: String) -> Dictionary:
	var best := {}
	for it in r.interacts:       # (a door has one on each side: the nearer one)
		if str(it.get("id", "")) == id and (best.is_empty() or it.pos.distance_to(r.player.global_position) < best.pos.distance_to(r.player.global_position)):
			best = it
	return best


func _ending() -> void:
	await AutoTest.seconds(0.3)
	var el: Control = null
	for c in get_tree().current_scene.get_children():
		if c is CanvasLayer and c.get_child_count() > 0 and c.get_child(0).has_method("advance"):
			el = c.get_child(0)
	if el == null:
		AutoTest.log_msg("no ending screen")
		return
	_mark("ending_start")
	var all: float = 1.5 + el.lines.size() * 4.2 + 2.5
	while is_instance_valid(el) and el.page == 0 and el.t < all:
		await get_tree().process_frame
	if is_instance_valid(el):
		el.advance()
		await AutoTest.seconds(9.0)
	_mark("ending_end")



var take_seed := int(OS.get_environment("TAKE"))

func _ready() -> void:
	var slot := OS.get_environment("FILM_SLOT")
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--film-slot="):
			slot = arg.trim_prefix("--film-slot=")
		if arg.begins_with("--take="):
			take_seed = int(arg.trim_prefix("--take="))
	Game.save_path = "user://film_" + slot.validate_filename() + ".json"
	Game._film = true

func _dt() -> float:
	# Apply evasive input after the route/attack command and before yielding.
	if not evade:
		await get_tree().process_frame
	if is_instance_valid(r) and not r.is_hub() and r.state == "play" and not r.ui_open:
		_cover()
		_dodge()
	if evade:
		await get_tree().process_frame
	return get_process_delta_time()


var camp_nav: AStarGrid2D
var camp_id := -1
var open_doors := 0

func _camp_path(goal: Vector2) -> Array:
	if camp_id != r.get_instance_id() or (not r.is_hub() and r.ops.opened.size() != open_doors):
		open_doors = 0 if r.is_hub() else r.ops.opened.size()
		camp_id = r.get_instance_id()
		camp_nav = AStarGrid2D.new()
		camp_nav.cell_size = Vector2(6,6)
		camp_nav.region = Rect2i(Vector2i.ZERO,Vector2i(r.map.px_size()/6))
		camp_nav.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
		camp_nav.update()
		var query := PhysicsShapeQueryParameters2D.new()
		var shape := CircleShape2D.new()
		shape.radius = 5.5
		query.shape = shape
		query.collision_mask = Actor.LAYER_SOLID
		var space := r.player.get_world_2d().direct_space_state
		for x in camp_nav.region.size.x:
			for y in camp_nav.region.size.y:
				var cell := Vector2i(x,y)
				query.transform = Transform2D(0,Vector2(cell)*6+Vector2(0,-2))
				if (not r.is_hub() and r.map.t_at_px(Vector2(cell)*6) == MapData.T.WATER) or not space.intersect_shape(query,1).is_empty():
					camp_nav.set_point_solid(cell)
	var ends := []
	for pos in [r.player.global_position,goal]:
		var base := Vector2i((pos as Vector2).round()/6)
		var best := INF
		var cell := base
		for x in range(-5,6):
			for y in range(-5,6):
				var c := base + Vector2i(x,y)
				var dist := (Vector2(c)*6).distance_to(pos)
				if dist < best and camp_nav.is_in_boundsv(c) and not camp_nav.is_point_solid(c):
					best = dist
					cell = c
		ends.append(cell)
	return Array(camp_nav.get_point_path(ends[0],ends[1],true))

func _route(goal: Vector2) -> Array:
	var p := r.player
	if r.is_hub():
		return _camp_path(goal)
	var nav := AStarGrid2D.new()
	nav.region = r.astar.region
	nav.cell_size = r.astar.cell_size
	nav.offset = r.astar.offset
	nav.diagonal_mode = r.astar.diagonal_mode
	nav.default_compute_heuristic = r.astar.default_compute_heuristic
	nav.update()
	for y in r.map.ch:
		for x in r.map.cw:
			var c := Vector2i(x,y)
			if r.astar.is_point_solid(c):
				nav.set_point_solid(c)
	for e in r.enemies:
		if not is_instance_valid(e) or e.dead or not p.hostile_to(e):
			continue
		var a := r.map.cell_of(e.global_position)
		for y in range(-21,22):
			for x in range(-21,22):
				var b := a + Vector2i(x,y)
				if nav.is_in_boundsv(b) and x*x+y*y < 441:
					var risk := (441-x*x-y*y)*0.012
					if e is Raider and e.global_position.distance_to(goal) < 470:
						var pt := r.map.cell_center(b)
						if not r.line_of_sight(e.eye_world(),pt+Vector2(0,-9)):
							risk = 0
						elif e.aim_dir.dot(e.global_position.direction_to(pt)) < 0.1:
							risk *= 0.22
						else:
							risk += 3.0
					nav.set_point_weight_scale(b,nav.get_point_weight_scale(b)+risk)
	var start := r.map.cell_of(p.global_position)
	var end := r.map.cell_of(goal)
	if not nav.is_in_boundsv(start) or not nav.is_in_boundsv(end):
		return []
	return Array(nav.get_point_path(start,end,true))


var cover_until := 0
var shelter := Vector2.INF

# Find a reachable side of a solid wall or trunk that breaks incoming lines of fire.
func _cover() -> void:
	var p := r.player
	if not p.weapon:
		return
	if p.weapon.jammed and not p.weapon.is_reloading():
		p.request_reload()
	var busy := p.weapon.is_reloading() or p.use_timer > 0
	var now := Game.ms()
	if now >= cover_until:
		cover_until = now + 330
		shelter = Vector2.INF
		var threats := []
		for e in r.enemies:
			if is_instance_valid(e) and not e.dead and e is Raider and e.target == p and p.global_position.distance_to(e.global_position) < 420:
				threats.append(e.global_position + Vector2(0,-10))
		var wiring: bool = tactical and r.story.task.get("kind") == "post_radio"
		if threats.is_empty() or (not busy and threats.size() < 2 and not wiring):
			return
		var best := 0.0
		for i in 16:
			var dir := Vector2.from_angle(i*TAU/16)
			for dist in [14,28,46,70]:
				var motion: Vector2 = dir * dist
				if p.move_and_collide(motion,true):
					break
				var at := p.global_position + motion
				if not disengaging and not r.story.task.is_empty() and at.distance_to(r.story.task.pos) >= r.story.task.r - 5:
					continue
				var score: float = -dist
				if disengaging and not r.story.task.is_empty() and at.distance_to(r.story.task.pos) < 34:
					continue
				for enemy in threats:
					if not r.line_of_fire(enemy,at+Vector2(0,-10)):
						score += 110
				if score > best:
					best = score
					shelter = at
	if shelter.is_finite():
		p.test_aim_hold = false
		p.test_move = p.global_position.direction_to(shelter) if p.global_position.distance_to(shelter) > 4 else Vector2.ZERO
		if busy:
			_run(p.test_move != Vector2.ZERO)

func _dodge() -> void:
	var p := r.player
	if sprint_evade:
		Input.action_release("sprint")
		sprint_evade = false
	var threats := []
	for b in r.bullets.list:
		if b.team == 0 or b.get("hit",false):
			continue
		var offset: Vector2 = p.global_position + Vector2(0,-8) - b.pos
		var t: float = offset.dot(b.dir) / b.speed
		if t > 0 and t < 0.42 and absf(offset.cross(b.dir)) < 40:
			threats.append([offset,b.dir,t])
	if threats.is_empty():
		return
	if evade:
		Input.action_release("walk")
	var best := -INF
	var mv := p.test_move
	var sprint := false
	var can_run: bool = kite and p.stamina > 10 and p.stamina_lock <= 0 and not p.fracture and p.use_timer <= 0
	for i in (32 if can_run else 16):
		var d := Vector2.from_angle(i*TAU/16.0)
		var score := d.dot(mv) + d.dot(p.velocity.normalized()) * 1.2
		if i >= 16:
			score -= 5.0
		if p.move_and_collide(d*14,true) != null:
			score -= 600 if evade else 60
		for a in threats:
			var vt := p.velocity
			var pos: Vector2 = a[0] + Vector2(0,-3)
			for j in ceili(a[2]*60):
				vt = vt.move_toward(d*(114.7 if i >= 16 else 74.0),15)
				pos += vt/60.0
			var miss := absf(pos.cross(a[1])) - 7.0*absf(a[1].x)
			score -= maxf(0, 10-miss) ** 2
		if score > best:
			best = score
			p.test_move = d
			sprint = i >= 16
	if sprint:
		sprint_evade = true
		Input.action_press("sprint")
	p.test_aim_hold = false

func _hub(kind: String) -> bool:
	for it in r.interacts:
		if it.kind == kind:
			await _travel(r.free_pos_near(it.pos), 19, 13)
			await _idle(0.45, it.pos)
			AutoTest.log_msg("interact " + str(r.nearest_interact().get("kind","none")) + " " + str(r.player.global_position) + " goal " + str(it.pos))
			if r.nearest_interact().get("kind","") == kind:
				r.try_interact()
				await AutoTest.seconds(1.4)
				return true
	return false

func _quest(id: String) -> void:
	var d := Quests.get_def(id)
	if not await _hub(d.giver):
		return
	r.hud.inv_ui.choose(0 if d.giver == "guard" else 1)
	await AutoTest.frames(4)
	var ui: QuestUI = r.hud.inv_ui
	ui.collect(id)
	await AutoTest.seconds(2.2 if d.giver == "guard" else 5)
	if ui.current().get("id") == id:
		ui.primary()
	await AutoTest.seconds(5 if id in Game.quests_done else 1.2)
	ui.close()
	await AutoTest.frames(3)
	_mark(id + "_" + Game.quest_state(id))

func _break_contact(fallback: Vector2) -> void:
	_stop()
	disengaging = true
	cover_until = 0
	var p := r.player
	var t := 0.0
	var safe := 0.0
	AutoTest.log_msg("withdraw hp=%.1f" % p.hp)
	while r.state == "play" and t < 9:
		var enemy := _hostile(360)
		if enemy and _engaged(enemy):
			safe = 0.0
			_shoot(enemy,t)
			var away := p.global_position.direction_to(fallback)
			if away.is_zero_approx() or p.move_and_collide(away*12,true):
				away = p.global_position.direction_to(enemy.global_position).rotated(PI*0.65)
			p.test_move = away
		else:
			_stop()
			safe += get_process_delta_time()
			if p.use_timer <= 0 and safe > 0.35:
				if p.bleed > 0 and Game.pockets.count("bandage"):
					r.quick_use("quick_1")
				elif p.hp < p.max_hp * 0.78 and Game.carried_invs().any(func(v): return v.count("medkit") > 0):
					r.quick_use("quick_2")
				elif p.weapon and p.weapon.ammo < p.weapon.def.mag / 2 and p.reserve_for(p.weapon.def.caliber) > 0:
					p.request_reload()
				else:
					break
		t += await _dt()
	disengaging = false
	shelter = Vector2.INF
	_stop()

func _cut_radio(it: Dictionary) -> void:
	var p := r.player
	if p.torch_lit():
		p.toggle_torch()
	# Walk the final stretch. Do not start a firefight with an unaware patrol.
	var second := tactical and int(Game.quest_entry("m_badger").get("n",0)) > 0
	AutoTest.log_msg("radio approach %s distance=%.1fm slow=%s" % [it.name, p.global_position.distance_to(it.pos)/16.0, second])
	# Carry the risk-weighted navigation path around the last wall, instead
	# of switching to a straight line six metres before the interaction.
	await _travel(it.pos, 70 if second else 55, 22 if second else 98, 235 if evade and second else 405, second)
	var fallback := p.global_position
	if second:
		var back := r.find_path(p.global_position, r.map.player_spawn)
		if back.size() > 1:
			fallback = back[mini(6,back.size()-1)]
	if r.state != "play" or it not in r.interacts:
		return
	var t := 0.0
	while r.state == "play" and t < 7 and r.nearest_interact() != it:
		if tactical and not p.hit_marks.is_empty():
			var threat := _hostile(320)
			if threat and _engaged(threat):
				if p.hp < p.max_hp * 0.70:
					await _break_contact(fallback)
					return
				_shoot(threat,t)
				t += await _dt()
				continue
			p.test_fire = false
			p.test_aim_hold = false
		Input.action_press("walk")
		p.test_move = p.global_position.direction_to(it.pos)
		p.test_aim = it.pos
		t += await _dt()
	_stop()
	if r.state != "play" or r.nearest_interact() != it:
		return
	r.try_interact()
	t = 0.0
	while r.state == "play" and r.story.task.get("kind") == "post_radio" and t < 20:
		Input.action_press("walk")
		var enemy := _hostile(270)
		if tactical and p.hp < p.max_hp * 0.70 and (_hit_from().is_finite() or (enemy and _engaged(enemy))):
			await _break_contact(fallback)
			break
		if (enemy is Raider and enemy.target == p) or (tactical and enemy and _engaged(enemy)):
			_shoot(enemy, t)
			if tactical:
				var offset: Vector2 = p.global_position - it.pos
				if (offset + p.test_move * 6).length() > r.story.task.r - 3:
					p.test_move = (p.test_move.slide(offset.normalized()) - offset.normalized()*0.6).normalized()
				t += await _dt()
				continue
		else:
			p.test_fire = false
			p.test_aim = it.pos + Vector2(0, 90)
		p.test_move = p.global_position.direction_to(it.pos) if p.global_position.distance_to(it.pos) > 10 else Vector2.ZERO
		t += await _dt()
	_stop()
	AutoTest.log_msg("radio hold %.1f" % t)


func _operate(it: Dictionary) -> void:
	if it.is_empty() or r.state != "play":
		return
	await _travel(r.free_pos_near(it.pos), 100, 15)
	if r.state != "play":
		return
	await _guard(it.pos, 28, func(): return not _hostile(320) and r.player.use_timer <= 0 and r.player.hit_marks.is_empty(), 10)
	if r.state != "play" or _hostile(240) or r.player.global_position.distance_to(it.pos) > 26:
		return
	if r.player.weapon and r.player.weapon.ammo < r.player.weapon.def.mag * 0.65:
		r.player.request_reload()
		await _guard(it.pos,28,func(): return not r.player.weapon.is_reloading(),5)
	if r.player.hp < 78 and Game.carried_invs().any(func(v): return v.count("medkit") > 0):
		r.quick_use("quick_2")
		await _guard(it.pos, 30, func(): return r.player.use_timer <= 0, 6)
	await _idle(0.3, it.pos)
	AutoTest.log_msg("use " + str(r.nearest_interact().get("label","none")) + " hp " + str(r.player.hp))
	r.try_interact()
	await AutoTest.frames(4)
	if r.hud.inv_ui:
		r.hud.inv_ui.close()
	await _guard(it.pos, maxf(46.0, r.story.task.get("r", 46.0)), func(): return r.story.task.is_empty() or r.hud.inv_ui is Dialog, 100)
	if r.hud.inv_ui is Dialog and get_tree().paused:
		await get_tree().create_timer(7.0,true).timeout
		r.hud.inv_ui.choose(1 if OS.get_environment("PROBE_ENDING") == "silence" else 0)
		_mark("ending choice " + Story.ending())
	await AutoTest.seconds(1)


func _core(id: String) -> bool:
	var d := Quests.get_def(id)
	if d.has("spots"):
		var points = r.interacts.filter(func(it): return it.get("quest","") == id and not it.get("off",false))
		points.sort_custom(func(a,b): return a.pos.distance_to(r.player.global_position) < b.pos.distance_to(r.player.global_position))
		if points.is_empty():
			return false
		await _operate(points[0])
	elif id == "m_town":
		await _travel(r.map.places.square,100,30)
		await AutoTest.seconds(1.5)
		return false
	elif id == "m_power":
		for i in 3:
			var it := _device("breaker_%d" % i)
			if not it.is_empty() and not it.get("off",false) and not r.ops.breakers.has(it.id):
				await _operate(it)
				break
	elif id == "m_server":
		if not r.ops.opened.has("server_door"):
			await _operate(_device("server_door"))
		if r.ops.opened.has("server_door"):
			await _operate(_device("server"))
			if r.story.copied and not Game.count_owned("lab_data"):
				await _collect("lab_data")
	elif id == "m_final":
		await _operate(_device("transmitter"))
		return false
	elif d.type == "fetch":
		if await _collect(d.item):
			await AutoTest.seconds(0.6)
			return true
		var kind: String = {"m_badger":"boss_badger","m_crow":"boss_crow","m_card":"tower_officer","i_fangs":"hound","s_tissue":"mutant"}.get(id,"")
		if kind == "":
			return false
		return await _hunt_target([kind],id)
	elif d.type == "kill":
		return await _hunt_target(d.targets,id)
	else:
		return false
	return true

func _checkpoint_flank(spot: Vector2) -> Vector2:
	var p := r.player
	var side := spot.direction_to(p.global_position)
	var best := INF
	var chosen := Vector2.INF
	var eye := Vector2(0,-8)
	for angle in [0.6,-0.6,1.2,-1.2,1.8,-1.8,0.0]:
		var pos := r.free_pos_near(spot + side.rotated(angle)*215)
		if not r.line_of_fire(pos+eye,spot+eye) or pos.distance_to(spot) < 140:
			continue
		var path := r.find_path(p.global_position,pos)
		if path.is_empty() or path[-1].distance_to(pos) > 18:
			continue
		var cost := float(path.size())
		for at in path:
			if at.distance_to(spot) < 320 and r.line_of_fire(at+eye,spot+eye):
				cost += 4.0
		for e in r.enemies:
			if is_instance_valid(e) and e is Raider and not e.dead and p.hostile_to(e) and e.global_position.distance_to(pos) < 370 and r.line_of_fire(pos+eye,e.global_position+eye):
				cost += 30.0
		if cost < best:
			best = cost
			chosen = pos
	return chosen


func _draw_patrol(spot: Vector2) -> void:
	var p := r.player
	if not p.weapon or p.weapon.ammo < 10:
		return
	var approach := spot.direction_to(p.global_position)
	var best := INF
	var blind := Vector2.INF
	var eye := Vector2(0,-10)
	for angle in [0.0,0.35,-0.35,0.7,-0.7,1.05,-1.05]:
		for radius in [410,355,300]:
			var pos := r.free_pos_near(spot + approach.rotated(angle)*radius)
			if pos.distance_to(spot) > 445 or r.line_of_fire(pos+eye,spot+eye):
				continue
			var path := r.find_path(p.global_position,pos)
			if path.is_empty() or path[-1].distance_to(pos)>18:
				continue
			var cost := float(path.size())
			for at in path:
				if at.distance_to(spot)<350 and r.line_of_fire(at+eye,spot+eye):
					cost+=4
			if cost < best:
				best = cost
				blind = pos
	if not blind.is_finite():
		return
	_mark("绕到掩体后引开巡逻队")
	await _travel(blind,45,15,255,true)
	if r.state != "play" or p.global_position.distance_to(blind)>35:
		return
	if not _hostile(280):
		p.test_aim = spot
		p.test_fire = true
		await _dt()
		_stop()
	var start := r.raid_time
	await _guard(blind,110,func(): return p.hp < 65 or (r.raid_time-start > 10 and not _hostile(300)),20)
	if r.state == "play" and not _hostile(330):
		await _salvage_post(p.global_position)
		if r.state == "play" and Game.gear.w1.get("id","") in ["kr7","kr5","mr3","rl75","dr10"]:
			p.switch_slot(1)
			_mark("换用缴获的步枪")


func _hunt_target(kinds: Array, id: String) -> bool:
	var candidates := []
	for e in r.enemies:
		if not is_instance_valid(e) or e.dead or e.kind not in kinds:
			continue
		if id != "m_card" or e.get_meta("drops",[]).any(func(x): return x[0] == "lab_card"):
			candidates.append(e)
	if candidates.is_empty():
		return false
	candidates.sort_custom(func(a,b): return a.global_position.distance_to(r.player.global_position) < b.global_position.distance_to(r.player.global_position))
	var spot: Vector2 = candidates.front().global_position
	if tactical and id == "m_badger":
		if evade and not baited:
			baited = true
			await _draw_patrol(spot)
			return true
		var flank := _checkpoint_flank(spot)
		if flank.is_finite():
			_mark("检查站侧翼接敌")
			await _travel(flank,60,24,320 if kite else 280,true)
			if r.state == "play":
				await _guard(flank,65,func(): return not is_instance_valid(candidates.front()) or candidates.front().dead or r.player.hp < r.player.max_hp*0.5,6)
			if r.state == "play" and r.player.hp < r.player.max_hp*0.5:
				await _break_contact(r.map.player_spawn)
			return true
	await _travel(r.free_pos_near(spot),65,40)
	await _guard(spot,130,func(): return not is_instance_valid(candidates.front()) or candidates.front().dead,6)
	return true

func _plan() -> String:
	var main := Story.step()
	if Game.quest_state(main.id) != "locked":
		return main.id
	var jobs := ["w_supply","w_powder","t_doors","w_tools","w_elite","t_police","w_hounds","w_raiders","t_guards","w_raiders2"]
	if main.giver == "scientist":
		jobs = ["i_probes","s_walkers","s_signal","i_fangs","i_radio","i_docs","i_relay","s_tissue","i_hunt"]
	for job in jobs:
		if Game.quest_state(job) == "open" and Quests.get_def(job).type == "fetch" and Game.count_owned(Quests.get_def(job).item) >= Quests.get_def(job).count:
			return job
	for job in jobs:
		if Game.quest_state(job) in ["ready","open","active"]:
			return job
	return ""

func _prepare_jobs() -> String:
	if evade and Story.step().get("id") == "m_badger" and Game.quest_part("m_badger") == 1:
		for job in ["i_fangs","w_elite"]:
			if Game.quest_state(job) == "open":
				await _quest(job)
		if Game.money < 9000 and not Game.escort_count("forest"):
			for job in Game.contracts:
				if job.type == "kill" and "hound" in job.targets and Game.quest_active(job.id):
					return job.id
	for i in 7:
		var id := _plan()
		if id == "":
			return ""
		if Game.quest_state(id) == "open":
			await _quest(id)
		if not Game.quest_active(id):
			return ""
		var goods := {"w_supply":"water","w_tools":"tools","w_powder":"gunpowder","t_police":"a_545x39"}
		if goods.has(id) and not Game.core_met(id):
			var ui := await _shop()
			if ui:
				await _buy(ui,goods[id],Quests.get_def(id).count)
				ui.close()
				await AutoTest.frames(5)
		if Game.quest_ready(id):
			await _quest(id)
			continue
		if goods.has(id) and not Game.core_met(id) and id != "t_police":
			for alt in ["w_elite","w_hounds","w_raiders"]:
				if Game.quest_state(alt) == "open":
					await _quest(alt)
				if Game.quest_active(alt):
					return alt
		return id
	return ""

func _destination(id: String) -> String:
	if id in ["i_radio","i_docs","i_relay","i_fangs","i_probes","w_hounds","w_raiders","w_elite","w_raiders2"]:
		return "forest"
	return Quests.region_of(Quests.get_def(id))

func _lure_post(c: Dictionary) -> void:
	var p := r.player
	if r.state != "play" or p.stones == 0 or p.stone_cd > 0 or p.use_timer > 0 or _hostile(175):
		return
	var to_post: Vector2 = p.global_position.direction_to(c.pos)
	var best := INF
	var goal := Vector2.INF
	for angle in [0.55,-0.55,0.8,-0.8,0.3,-0.3,0.0]:
		var pos := p.stone_landing(p.global_position + to_post.rotated(angle) * 220)
		var dist := p.global_position.distance_to(pos)
		var from_post: float = pos.distance_to(c.pos)
		if dist < 50 or from_post > 180:
			continue
		var score := absf(from_post - 86.0) + absf(dist - 160) * 0.15
		if score < best:
			goal = pos
			best = score
	if not goal.is_finite():
		return
	p.test_aim = goal
	await AutoTest.frames(4)
	if p.throw_stone():
		_mark("投石引开岗哨")
		await _guard(p.global_position, 145, func(): return false, 2.4)


func _clear_post(c: Dictionary, run_: Dictionary) -> void:
	# Fire from the approach, sweep the flanks, then return to the radio.
	var ranged: bool = r.player.weapon and r.player.weapon.def.range >= 500
	await _travel(c.pos, 55, 290 if ranged else 210)
	if r.state != "play" or c not in run_.spots:
		return
	var side: Vector2 = c.pos.direction_to(r.player.global_position)
	await _lure_post(c)
	for offset in [0.0, 1.45, -1.45, 3.14]:
		var left: Array = c.men.filter(func(e): return is_instance_valid(e) and not e.dead)
		AutoTest.log_msg("post %s remaining %d" % [c.name, left.size()])
		if left.is_empty() or c not in run_.spots or r.state != "play":
			break
		var flank := r.free_pos_near(c.pos + side.rotated(offset) * (235 if ranged else 145))
		await _travel(flank, 12, 32)
		await _lure_post(c)
		await _guard(flank, 225, func(): return left.all(func(e): return not is_instance_valid(e) or e.dead), 4)
	if r.state == "play" and c in run_.spots:
		await _travel(c.pos, 18, 60)
		await _guard(c.pos, 150, func(): return c not in run_.spots, 3)


# Sweep the cleared post only while safe. Inspect contents after normal search.
func _salvage_post(center: Vector2) -> void:
	var bodies := r.boxes.filter(func(b): return is_instance_valid(b) and b.kind == "corpse" and b.global_position.distance_to(center) < 215)
	bodies.sort_custom(func(a,b): return a.global_position.distance_to(r.player.global_position) < b.global_position.distance_to(r.player.global_position))
	await _search_nearby(bodies.slice(0, 3), false)


func _supply_run() -> void:
	_mark("轻装搜箱，先积累林场熟练度")
	var ruins: Vector2 = r.map.places.trail_ruins
	var shed: Vector2 = r.map.places.trail_shed
	var boxes := r.boxes.filter(func(b):
		if not is_instance_valid(b) or b.kind == "corpse" or b.key_id != "":
			return false
		return b.global_position.distance_to(ruins) < 180 or b.global_position.distance_to(shed) < 280)
	boxes.sort_custom(func(a,b): return a.global_position.x > b.global_position.x)
	for pin in [ruins, shed]:
		if r.state != "play" or r.player.hp < 55:
			return
		await _travel(r.free_pos_near(pin), 28, 60)
		if evade and r.state == "play" and not _hostile(330):
			await _salvage_post(r.player.global_position)
		await _search_nearby(boxes.filter(func(b): return b.global_position.distance_to(pin) < 280), true)
	if r.state == "play":
		AutoTest.log_msg("north trail " + str(r.fieldwork.progress))


func _hound_contract(id: String) -> void:
	_mark("猎犬悬赏 · 为检查站筹备装备")
	for i in 5:
		if r.state != "play" or r.player.hp < 65 or Game.quest_ready(id):
			break
		if not await _hunt_target(["hound"],id):
			break
		if r.state == "play" and not _hostile(330):
			await _salvage_post(r.player.global_position)
	if r.state == "play" and Game.quest_ready(id):
		_mark("悬赏完成，带回猎犬样本")


func _search_nearby(boxes: Array, stocking: bool) -> void:
	for b in boxes:
		if stocking and (r.fieldwork.active("search") or r.raid_time > 105):
			return
		if r.state != "play" or (not stocking and _hostile(330)) or r.player.hp < 55 or r.player.bleed > 0:
			return
		await _travel(r.free_pos_near(b.global_position), 24 if stocking else 7, 10)
		if r.state != "play" or _hostile(330) or r.nearest_box() != b or not r.nearest_interact().is_empty():
			continue
		r.try_interact()
		await AutoTest.frames(3)
		var ui := r.hud.inv_ui as InvUI
		if not ui:
			continue
		for i in 240:
			if not is_instance_valid(ui) or b.searched:
				break
			await AutoTest.frames(1)
		if not is_instance_valid(ui) or r.state != "play":
			return
		if b.searched and ui.other_box == b:
			ui._take_needed()
			for it in b.inv.items.duplicate():
				if (it.id in ["kr7","kr5","mr3","dr10","rl75"] and Game.gear.w1.is_empty() and Game.gear.w0.get("id","") != it.id) or (it.id in ["vest_light","vest_heavy","vest_plate"] and Game.gear.armor.is_empty()):
					await _use_item(ui, b.inv, it)
			var taken := ui._take_needed(true)
			for it in b.inv.items.duplicate():
				if it.id in ["gold_chain", "old_watch", "silver_fork", "icon_frame", "cigarettes", "water", "crackers","grenade","medkit"]:
					ui._quick_move(it, b.inv)
					await AutoTest.seconds(0.25)
			AutoTest.log_msg("salvage supplies=%d secondary=%s" % [taken, Game.gear.w1.get("id","")])
			await AutoTest.seconds(0.7)
		ui.close()
		await AutoTest.frames(4)


func _objective(id: String) -> void:
	for k in 7:
		if r.state != "play" or Game.quest_ready(id) or r.raid_time > 270:
			break
		if r.player.hp < r.player.max_hp - 50 and not _hostile(320) and Game.carried_invs().any(func(inv): return inv.count("medkit") > 0):
			if r.player.use_timer <= 0:
				r.quick_use("quick_2")
			await _guard(r.player.global_position, 36, func(): return r.player.use_timer <= 0, 6)
			if r.state != "play":
				break
		if k > 0 and r.player.hp < r.player.max_hp * 0.45 and not Game.carried_invs().any(func(inv): return inv.count("medkit") > 0):
			_mark("伤重，先撤离补给")
			break
		if id == "m_route" and Game.quest_part(id) > Quests.core(Quests.get_def(id)) and Game.stash.count("route_map") == 0:
			var toward: Vector2 = r.player.global_position
			var gate := r.map.exits.filter(func(e): return e.name == "铁路隧道")
			if not gate.is_empty() and r.extracts.any(func(e): return r.extract_ok(e) and toward.distance_to(e.pos) < toward.distance_to(gate[0].pos) * 0.75):
				_mark("先把调度图带回营地")
				break
		if id == "m_badger" and Game.core_met(id) and r.extracts.any(func(e): return e.name == "守林人接应点"):
			_mark("先把钥匙带回营地")
			break
		_mark(Game.quest_goal(id))
		var part = r.story.runs.filter(func(x): return x.id == id)
		if part.size() and part[0].spots.size():
			var c: Dictionary = part[0].spots[0]
			if id == "m_badger" and c.has("men"):
				if c.has("radio") and not c.get("cut", false):
					_mark("切断岗哨电台线路")
					await _cut_radio(c.radio)
				elif not c.get("cut", false):
					await _clear_post(c, part[0])
				if r.state != "play":
					break
				if c not in part[0].spots:
					if not c.get("cut", false) or (evade and r.kills > 0 and not _hostile(330)):
						await _salvage_post(c.pos)
					_mark("岗哨已确认，先撤回补给")
					break
			elif c.has("it"):
				await _operate(c.it)
			else:
				await _travel(r.free_pos_near(c.pos), 80)
				await _guard(c.pos, 80, func(): return not c in part[0].spots, 5)
		elif id == "m_listen":
			await _operate(_device("relay_tap"))
		elif not await _core(id):
			break

func _exit_zone() -> void:
	var exits := r.extracts.filter(func(e): return r.extract_ok(e))
	exits.sort_custom(func(a,b): return r.player.global_position.distance_to(a.pos) < r.player.global_position.distance_to(b.pos))
	for e in exits:
		if r.state != "play":
			break
		_mark(e.name)
		await _travel(e.pos, 100, 14)
		await _guard(e.pos, 25, func(): return r.state != "play", 12)


func _shop() -> TraderUI:
	if not await _hub("trader"):
		return null
	r.hud.inv_ui.choose(0)
	await AutoTest.seconds(0.8)
	return r.hud.inv_ui

func _buy(ui: TraderUI, id: String, amount: int) -> void:
	if id not in ui.stock:
		return
	ui.scroll = clampi(ui.stock.find(id) - 3,0,maxi(0,ui.stock.size()-ui.ROWS))
	while Game.count_owned(id) < amount and Game.money >= ui.buy_price(id):
		var n := Game.money
		ui._buy(id)
		await AutoTest.seconds(0.42)
		if Game.money == n:
			break

func _use_item(ui: InvUI, inv: Inventory, it: Dictionary) -> void:
	ui.mouse = ui._grid_pos(inv) + (Vector2(it.x,it.y) + Vector2.ONE * 0.5) * ui.CELL
	ui._use_under_mouse()
	await AutoTest.seconds(0.6)

func _fit_armor(ui: InvUI) -> void:
	var equipped: Dictionary = Game.gear.armor
	var best: Dictionary = {}
	var durability := float(equipped.get("data",{}).get("durability",0))
	for it in Game.stash.items:
		if Items.get_def(it.id).get("type") != "armor":
			continue
		if not equipped.is_empty() and equipped.id != it.id and float(equipped.data.get("durability",0)) > 0:
			continue
		if float(it.data.get("durability",0)) > durability:
			best = it
			durability = float(it.data.durability)
	if not best.is_empty():
		await _use_item(ui, Game.stash, best)


func _loadout() -> void:
	var ui := await _shop()
	if not ui:
		return
	if Game.money < 920 and Game.gear.w0.get("id") == "bk41" and Game.count_owned("a_9x18") < 35:
		for it in Game.stash.items.duplicate():
			if it.id == "signal_flare" and InvUI.task_notes(it.id).is_empty():
				ui._sell_hook(it, Game.stash)
				await AutoTest.seconds(0.6)
				break
	for inv in Game.carried_invs() + [Game.stash]:
		for it in inv.items.duplicate():
			if it.id in ["old_watch","silver_fork","gold_chain","icon_frame","cigarettes","a_762x54","opt_4x","antirad","a_12ga","mag_kr45","serum"] and InvUI.task_notes(it.id).is_empty() and (Game.money < 20000 or Game.raids > 2):
				ui._sell_hook(it,inv)
				await AutoTest.seconds(0.35)
			elif it.id in ["gate_key","route_map","radio_parts","documents","relay_module","hound_fang","mut_tissue","lab_card","tower_core","power_cell"] and inv != Game.stash:
				ui._quick_move(it,inv)
				await AutoTest.seconds(0.35)
	if Story.step().get("region","") == "institute":
		for card in Game.stash.items.duplicate():
			if card.id == "lab_card":
				ui._quick_move(card,Game.stash)
				break
	var stored := Game.stash.items.any(func(it): return Items.get_def(it.id).type == "weapon")
	if Game.gear.w1.get("id","") == "kr7" and Game.gear.w0.get("id","") != "kr7":
		ui._quick_move(Game.gear.w1, "w1")
		await AutoTest.seconds(0.5)
	if Game.stash.count("kr7") and Game.gear.w0.get("id","") in ["bk41","pm9","vsk"]:
		ui._quick_move(Game.gear.w0, "w0")
		await AutoTest.seconds(0.5)
	if Game.gear.w0.is_empty():
		if not stored and Game.money >= 43000:
			await _buy(ui,"kr7",1)
		if not stored and not Game.stash.count("kr7"):
			var box_cost := 0 if Game.count_owned("a_9x18") else TraderUI.buy_price("a_9x18")
			for candidate in ["bk41", "pm9"]:
				if Game.money >= TraderUI.buy_price(candidate) + box_cost:
					await _buy(ui,candidate,1)
					break
		for it in Game.stash.items.duplicate():
			if it.id == "kr7" or (not Game.stash.count("kr7") and Items.get_def(it.id).type == "weapon"):
				await _use_item(ui,Game.stash,it)
				break
	var gun: String = Game.gear.w0.get("id","")
	if gun != "":
		var ammo := "a_" + str(Items.get_def(gun).caliber)
		var calibers := []
		for equipped in [Game.gear.w0, Game.gear.w1]:
			if not equipped.is_empty():
				calibers.append("a_" + str(Items.get_def(equipped.id).caliber))
		for inv in Game.carried_invs():
			for it in inv.items.duplicate():
				if it.id.begins_with("a_") and it.id not in calibers and InvUI.task_notes(it.id).is_empty():
					ui._quick_move(it, inv)
					await AutoTest.seconds(0.3)
		if Game.count_owned(ammo) + int(Game.gear.w0.data.get("ammo",0)) == 0:
			await _buy(ui,ammo,1)
		if Game.water < 35:
			await _buy(ui,"water",1)
		if Game.food < 35:
			await _buy(ui,"crackers",1)
		await _buy(ui,ammo,InvUI.reserve_target(Items.get_def(gun)))
		await _fit_armor(ui)
		if float(Game.gear.armor.get("data",{}).get("durability",0)) <= 0 and Game.money >= ui.buy_price("vest_light") + 1500:
			await _buy(ui,"vest_light",Game.count_owned("vest_light") + 1)
		if not Game.bag and Game.money > 13000:
			await _buy(ui,"bag_small",1)
		await _fit_armor(ui)
		for it in Game.stash.items.duplicate():
			if it.id.begins_with("bag_") and not Game.bag:
				await _use_item(ui,Game.stash,it)
		if Game.money > 16000:
			await _buy(ui,"grenade",1)
		if Game.money > 9500:
			await _buy(ui,"medkit",1)
		ui._take_needed(true)
		await AutoTest.seconds(0.5)
		for it in Game.stash.items.duplicate():
			if it.id == "grenade" and Game.pockets.count(it.id) == 0:
				ui._quick_move(it,Game.stash)
				await AutoTest.seconds(0.4)
	if Game.water < 48:
		await _buy(ui,"water",1)
	if Game.food < 48:
		await _buy(ui,"crackers",1)
	for it in Game.stash.items.duplicate():
		if it.id == "water" and not Game.quest_active("w_supply") or it.id == "crackers":
			ui._quick_move(it,Game.stash)
	ui.close()
	await AutoTest.frames(4)
	for action in ["water","crackers"]:
		if (Game.water if action == "water" else Game.food) < 50:
			for inv in Game.carried_invs():
				for it in inv.items.duplicate():
					if it.id == action:
						r.hud.open_inventory(null)
						await AutoTest.seconds(0.6)
						await _use_item(r.hud.inv_ui,inv,it)
						await AutoTest.seconds(3)
						break
	if r.hud.inv_ui:
		r.hud.inv_ui.close()
	AutoTest.log_msg("LOADOUT %s money %d food %.0f water %.0f" % [gun, Game.money, Game.food, Game.water])

func _collect(item: String) -> bool:
	var targets = r.boxes.filter(func(b): return is_instance_valid(b) and b.inv.count(item) and b.key_id == "")
	targets.sort_custom(func(a,b): return a.global_position.distance_to(r.player.global_position) < b.global_position.distance_to(r.player.global_position))
	for b in targets.slice(0,3):
		if r.state != "play":
			break
		_mark("search " + item)
		await _travel(r.free_pos_near(b.global_position),55,7)
		if r.state != "play":
			break
		await _idle(0.3,b.global_position)
		# Stop only when the normal E prompt actually points at the cabinet.
		for i in 42:
			if r.state != "play" or (r.nearest_box() == b and r.nearest_interact().is_empty()):
				break
			var d := r.player.global_position.direction_to(b.global_position)
			r.player.test_move = d.rotated(1.25 if i > 29 else -1.25 if i > 16 else 0.0)
			await _dt()
		_stop()
		if r.state != "play":
			break
		if r.nearest_box() != b or not r.nearest_interact().is_empty():
			AutoTest.log_msg("no prompt for %s, distance %.1f" % [item, b.reach_dist(r.player.global_position)])
			continue
		r.try_interact()
		await AutoTest.seconds(0.55)
		var ui = r.hud.inv_ui
		if not ui:
			continue
		var n := Game.count_owned(item)
		if ui is InvUI and ui.other:
			for i in 240:
				if not ui.other_box or ui.other_box.searched:
					break
				await AutoTest.frames(1)
			if not is_instance_valid(ui) or r.state != "play":
				return false
			if item in InvUI.needed_items():
				ui._take_needed()
				await AutoTest.seconds(0.7)
			else:
				for it in ui.other.items.duplicate():
					if it.id == item:
						ui._quick_move(it,ui.other)
						await AutoTest.seconds(0.7)
		if is_instance_valid(ui):
			ui.close()
		await AutoTest.frames(4)
		if Game.count_owned(item) > n:
			return true
	return false

func run() -> void:
	await AutoTest.frames(5)
	var title = get_tree().current_scene.get_child(-1).get_child(0)
	await AutoTest.seconds(1 if Game.has_save() else 3)
	title.choose(0)
	await AutoTest.seconds(2)
	r = _raid()
	_mark("camp")
	if Game.skill_points:
		r.hud.open_skills()
		await AutoTest.seconds(1)
		for skill in ["vitality","vitality","vitality","medic","steady","breath","control","weakspot","reload"]:
			if Skills.can_learn(skill) and r.hud.inv_ui.try_learn(skill):
				await AutoTest.seconds(0.7)
		r.hud.inv_ui.close()
		await AutoTest.frames(4)
	for ready in Game.quests.duplicate():
		if Game.quest_ready(ready.id):
			await _quest(ready.id)
	var id := await _prepare_jobs()
	if id.is_empty():
		AutoTest.finish(2)
		return
	for rank in 2:
		var award := Game.service_award()
		if not award.get("ready", false) or not await _hub("guard"):
			break
		r.hud.inv_ui.choose(2 if Game.can_claim_relief() else 1)
		await AutoTest.seconds(1.6)
		if Game.service_award() == award:
			break
		_mark("嘉奖入库 " + award.id)
	var claimed := false
	for stage in 2:
		var offer := Game.post_supply()
		if offer.is_empty() or not await _hub("guard"):
			break
		var dialog: Dialog = r.hud.inv_ui
		var idx := dialog.options.find_custom(func(opt): return str(opt[0]).begins_with("岗哨补给"))
		if idx < 0:
			dialog.close()
			break
		dialog.choose(idx)
		await AutoTest.seconds(1.2)
		if Game.post_supply() == offer:
			break
		claimed = true
		_mark("岗哨补给入库 %d" % offer.stage)
	var relief := Game.can_claim_relief()
	if Game.can_claim_relief() and await _hub("guard"):
		r.hud.inv_ui.choose(1)
		await AutoTest.seconds(1.8)
		_mark("relief " + Game.gear_weapon_id(0))
	if Game.hp < Skills.max_hp() and Game.money < 5000 and await _hub("rest"):
		r.hud.inv_ui.choose(0)
		await AutoTest.seconds(1.6)
	elif Game.hp < Skills.max_hp() and Game.money >= 2500 and await _hub("scientist"):
		r.hud.inv_ui.choose(2)
		await AutoTest.seconds(1)
	if Game.raids == 0 and await _hub("scientist"):
		r.hud.inv_ui.choose(0)
		await AutoTest.seconds(1)
		var ui = r.hud.inv_ui
		ui._buy("medkit")
		await AutoTest.seconds(0.6)
		for item in Game.stash.items.duplicate():
			if item.id in ["medkit", "a_762x39"]:
				ui._quick_move(item, Game.stash)
				await AutoTest.seconds(0.55)
		ui.close()
		await AutoTest.frames(4)
	if Game.raids > 0 and not relief and (claimed or Game.money > 3000 or Game.gear.w0.is_empty() or Game.water < 35 or Game.food < 35):
		for contract in Game.contracts.duplicate():
			if contract.type == "kill" and Game.quest_state(contract.id) == "open":
				await _quest(contract.id)
		await _loadout()
		# Treatment and provisions may have consumed the pistol budget.
		if Game.can_claim_relief() and await _hub("guard"):
			r.hud.inv_ui.choose(1)
			await AutoTest.seconds(1.8)
			relief = not Game.gear.w0.is_empty()
			if relief:
				_mark("整备后领取救济 " + Game.gear_weapon_id(0))
		if Game.quest_ready("w_supply"):
			await _quest("w_supply")
	if relief:
		for action in ["water","crackers"]:
			for it in Game.pockets.items.duplicate():
				if it.id == action:
					r.hud.open_inventory(null)
					await AutoTest.seconds(0.6)
					await _use_item(r.hud.inv_ui,Game.pockets,it)
					await AutoTest.seconds(3.0)
	if relief and (claimed or Game.stash.count("vest_light") > 0 or Game.stash.count("a_9x18") >= 60 or Game.gear_weapon_id(0) == "kr7"):
		var stock := await _shop()
		if stock:
			await _fit_armor(stock)
			stock._take_needed(true)
			stock.close()
			await AutoTest.frames(4)
	if _destination(id) == "institute" and not Game.carried_invs().any(func(inv): return inv.count("lab_card") > 0):
		if Game.needs_access_card() and await _hub("scientist"):
			r.hud.inv_ui.choose(3)
			await AutoTest.seconds(1.5)
		elif Game.stash.count("lab_card"):
			var storage := await _shop()
			if storage:
				for card in Game.stash.items.duplicate():
					if card.id == "lab_card":
						storage._quick_move(card,Game.stash)
						break
				storage.close()
				await AutoTest.frames(4)
	if Game.gear.w0.is_empty() and Game.gear.w1.is_empty():
		AutoTest.log_msg("No weapon available after resupply, staying in camp")
		AutoTest.finish(2)
		return
	if not Game.quest_active(id) or not await _hub("deploy"):
		AutoTest.finish(2)
		return
	r.hud.inv_ui.choose(0) # gate -> combat deployment
	await AutoTest.frames(3)
	AutoTest.log_msg("loadout %s armor=%s hp=%.0f durability=%.0f" % [Game.gear.w0.get("id",""),Game.gear.armor.get("id",""),Game.hp,Game.gear.armor.get("data",{}).get("durability",0)])
	AutoTest.log_msg("departure armor_hp=%.1f food=%.1f water=%.1f" % [Game.gear.armor.get("data",{}).get("durability",0),Game.food,Game.water])
	var reg := _destination(id)
	if reg != "" and reg != Game.raid_region:
		for i in r.hud.inv_ui.options.size():
			if r.hud.inv_ui.options[i][0] == "改去 " + Regions.info(reg).name:
				r.hud.inv_ui.choose(i)
				await AutoTest.seconds(1.6)
				break
	await AutoTest.seconds(2)
	var departure := 0
	var needs_supplies: bool = Game.gear.armor.is_empty() and Raid.Fieldwork.points("forest") < 5 and Game.route_retries("forest") > 0
	if evade and id == "m_badger" and Game.quest_part(id) == 1 and Game.gear.w1.is_empty() and Game.raids % 3 == 2 and not Game.escort_count("forest"):
		needs_supplies = true
	var hound_job: bool = id.begins_with("c_") and "hound" in Quests.get_def(id).get("targets",[])
	if hound_job or (id == "m_badger" and needs_supplies and Game.gear.w0.get("id","") in ["bk41", "pm9"]):
		for i in r.hud.inv_ui.options.size():
			if str(r.hud.inv_ui.options[i][0]).begins_with("北线补给"):
				departure = i
	seed(take_seed + Game.raids)
	r.hud.inv_ui.choose(departure)
	await AutoTest.seconds(0.4)
	r = _raid()
	_mark("raid " + str(Game.raid_seed))
	if evade and r.player.torch_lit():
		r.player.toggle_torch()
	if r.player.weapon:
		AutoTest.log_msg("start ammo=%d reserve=%d" % [r.player.weapon.ammo,r.player.reserve_for(r.player.weapon.def.caliber)])
	r.hud.intro_card = true
	await AutoTest.seconds(4.4)
	r.hud.big_map = true
	await AutoTest.seconds(2.8)
	r.hud.big_map = false
	if r.map.region == "institute":
		await _operate(_device("gate"))
	if hound_job:
		await _hound_contract(id)
	elif r.map.supply_entry:
		await _supply_run()
	else:
		await _objective(id)
	await _exit_zone()
	if r.state == "play":
		r.hud._pause_menu()
		await AutoTest.frames(50)
		for i in r.hud.inv_ui.options.size():
			if str(r.hud.inv_ui.options[i][0]).begins_with("放弃行动"):
				r.hud.inv_ui.choose(i)
				if r.hud.inv_ui and r.hud.inv_ui.title == "放弃行动？":
					r.hud.inv_ui.choose(1)
				break
		await AutoTest.seconds(3)
	var searched := r.boxes.filter(func(b): return is_instance_valid(b) and b.searched and b.kind != "corpse").size()
	AutoTest.log_msg("RAID_METRICS " + JSON.stringify({"seconds": snappedf(r.raid_time, 0.1), "boxes": searched, "kills": r.kills, "region": r.map.region, "north": r.map.supply_entry, "field": r.fieldwork.earned(), "result": r.state}))
	_mark(r.state + " kills=" + str(r.kills))
	await AutoTest.seconds(5)
	if r.state == "play":
		AutoTest.finish(3)
		return
	r.hud._leave()
	await AutoTest.seconds(2)
	if Story.ending() != "":
		await _ending()
		AutoTest.log_msg("COMPLETE ending " + Story.ending())
		AutoTest.finish()
		return
	r = _raid()
	for q in Game.quests.duplicate():
		if Game.quest_ready(q.id):
			await _quest(q.id)
	await AutoTest.seconds(2)
	AutoTest.log_msg("COMPLETE " + str(Game.quests_done) + str(Game.rep))
	AutoTest.finish()
