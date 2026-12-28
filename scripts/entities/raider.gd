class_name Raider
extends Actor
## Human AI (raiders, and friendly warden squads): idle/patrol -> investigate -> combat (strafe, burst fire,
## cover) -> search. Fights whoever is hostile (see Actor.hostile_to); the player is found via the spot meter,
## other factions are spotted directly. Patrols walk `route` (ping-pong); squad members follow their `leader`.

enum S { IDLE, PATROL, INVESTIGATE, COMBAT, SEARCH, COVER }

var group := 0
var state := S.IDLE
var home := Vector2.ZERO
var target: Actor = null
var last_known := Vector2.ZERO
var spot := 0.0            # 0..1 detection meter
var alert_ms := -100000    # Game.ms() when he last went into combat (HUD "!")
var noise_ms := -1000     # his last shots that were heard (Raid.make_noise)
var noise_r := 0.0
var _half := false
var think_t := 0.0
var state_t := 0.0
var path := PackedVector2Array()
var path_i := 0
var repath_t := 0.0
var strafe := 1.0
var burst_left := 0
var burst_pause := 0.0
var reaction := 0.0
var opening_burst := false
var heard_squad := false
var aim_err := 0.0
var look_angle := 0.0
var can_see := false
var seen_by_player := false
var pref_dist := 170.0
var accuracy := 1.7
var turn_rate := 4.5
var bark_t := 0.0
var route: Array = []          # patrol waypoints (px), walked ping-pong by the squad leader
var route_i := 0
var route_step := 1
var leader: Raider = null      # squad leader to follow (patrols)
var follow_off := Vector2.ZERO
var escort := false
var pace := 0.55               # walking speed on patrol (x full speed)
var idle_wait := 5.0
var nades := 0                  # grenades carried (thrown at a target hiding behind cover)
var nade_cd := 0.0
var torch := false              # carries a flashlight (switched on after dark)
var smoker := false             # smokes while relaxed: an ember you can spot in the dark
var sniper := false             # holds position, aims ~1.4 s per shot (scope glint), long sight
var glint := 0.0                # 0..1 aim charge: drawn as a scope glint by View3D
var supp := 0.0                 # 0..1 suppression from the player's near misses (worse aim, ducks)
var phase := 0                  # captains (title != ""): how often they have called for help


func sprite_name() -> String:
	return "body_guard" if kind == "warden" else "body_" + kind


func _ready() -> void:
	super._ready()
	var cols := {"raider_a": Color8(122, 58, 44), "raider_b": Color8(92, 94, 96), "raider_c": Color8(96, 88, 58),
		"raider_elite": Color8(44, 44, 48), "warden": Color8(66, 74, 60), "deserter": Color8(146, 152, 148),
		"raider_sniper": Color8(84, 90, 62), "tower_guard": Color8(98, 112, 130), "tower_officer": Color8(50, 58, 78),
		"tower_sniper": Color8(184, 192, 200), "boss_badger": Color8(86, 90, 94), "boss_crow": Color8(202, 203, 196)}
	coat_col = cols.get(kind, Color8(100, 80, 60))
	max_hp = 90.0
	if kind == "raider_elite":
		max_hp = 130.0
		accuracy = 1.25
		turn_rate = 6.0
		armor = {"id": "vest_light", "durability": 40.0}
	if kind == "deserter":
		max_hp = 135.0
		accuracy = 1.15
		turn_rate = 5.5
		armor = {"id": "vest_heavy", "durability": 55.0}
	if kind == "raider_sniper":
		sniper = true
		max_hp = 100.0
		accuracy = 0.45
		turn_rate = 3.2
		pref_dist = 400.0
		armor = {"id": "vest_light", "durability": 40.0}
	if kind == "warden":
		max_hp = 150.0
		accuracy = 1.15
		turn_rate = 6.0
		armor = {"id": "vest_heavy", "durability": 70.0}
	match kind:          # the institute: better trained, better plates than any raider
		"tower_guard":
			max_hp = 125.0
			accuracy = 1.2
			turn_rate = 5.5
			armor = {"id": "vest_heavy", "durability": 60.0}
		"tower_officer":
			max_hp = 155.0
			accuracy = 1.0
			turn_rate = 6.5
			armor = {"id": "vest_heavy", "durability": 80.0}
		"tower_sniper":
			sniper = true
			max_hp = 105.0
			accuracy = 0.42
			turn_rate = 3.4
			pref_dist = 420.0
			armor = {"id": "vest_light", "durability": 50.0}
		"boss_badger":
			title = "逃兵队长 灰獾"
			max_hp = 420.0
			accuracy = 1.1
			turn_rate = 6.0
			armor = {"id": "vest_plate", "durability": 110.0}
		"boss_crow":
			title = "指挥官 白鸦"
			max_hp = 560.0
			accuracy = 0.9
			turn_rate = 7.0
			armor = {"id": "vest_plate", "durability": 150.0}
	nades = {"raider_elite": 1, "deserter": 2, "warden": 1, "tower_officer": 2, "boss_badger": 3, "boss_crow": 4}.get(kind, 1 if randf() < 0.2 else 0)
	torch = randf() < {"raider_elite": 0.9, "deserter": 0.85, "warden": 1.0, "tower_guard": 0.85, "tower_officer": 0.9, "boss_badger": 1.0, "boss_crow": 0.0}.get(kind, 0.65)
	smoker = team == 1 and kind != "raider_sniper" and randf() < 0.4   # the others wear gas masks
	hp = max_hp
	move_speed = 58.0
	home = global_position
	look_angle = randf() * TAU
	aim_dir = Vector2.from_angle(look_angle)
	think_t = randf() * 0.3


func equip(id: String, loaded := true, mods := {}) -> void:
	super.equip(id, loaded, mods)
	match id:
		"toz12": pref_dist = 70.0
		"pm9": pref_dist = 120.0
		"vsk": pref_dist = 110.0
		"mr3", "dr10": pref_dist = 300.0
		"bk41", "rv44": pref_dist = 110.0
		"db12": pref_dist = 60.0
		"vk9": pref_dist = 130.0
		"kr5": pref_dist = 160.0
		"rl75": pref_dist = 200.0
		_: pref_dist = 170.0


func _physics_process(delta: float) -> void:
	if dead:
		return
	if _skip > 0:
		_skip -= 1
		return
	var n := reach()
	_skip = n - 1
	if n == 4 and (state == S.IDLE or state == S.PATROL) and route.is_empty() and leader == null and not errand:
		n = 1                 # far away and standing about: his time passes at a sixth
		_skip = 5
		velocity = Vector2.ZERO
	stride = n
	var dt := delta * n          # for his head; in a big fight that works every other time
	if n == 1 and raid.crowded:
		_half = not _half
		if _half:
			super._physics_process(delta)
			return
		dt *= 2.0
	if weapon:
		weapon.tick(dt)
		if weapon.reloading > 0.0:
			_reload_tick(dt)
	think_t -= dt
	state_t += dt
	repath_t -= dt
	supp = maxf(0.0, supp - dt * 0.35)
	if think_t <= 0.0:
		think_t = 0.15 * minf(stride, 2.0)
		_perceive()
		if escort and state in [S.COMBAT, S.COVER] and global_position.distance_to(raid.player.global_position) > 310:
			target = null
			_set_state(S.IDLE)
			repath_t = 0
	if escort and state != S.COMBAT and state != S.COVER:
		_escort_player(dt)
	else:
		match state:
			S.IDLE: _idle(dt)
			S.PATROL: _patrol(dt)
			S.INVESTIGATE: _investigate(dt)
			S.COMBAT: _combat(dt)
			S.SEARCH: _search(dt)
			S.COVER: _cover(dt)
	super._physics_process(delta * n)


func _escort_player(dt: float) -> void:
	var p: Player = raid.player
	if weapon and weapon.ammo < weapon.def.mag / 2 and not weapon.is_reloading():
		start_reload(999)
	var goal := p.global_position + follow_off.rotated(p.aim_dir.angle())
	if repath_t <= 0:
		_go(raid.free_pos_near(goal))
		repath_t = 0.4
	if global_position.distance_to(goal) > 26:
		_follow_path(dt, 1.0)
	else:
		desired_move = Vector2.ZERO
	_look_toward(p.aim_dir, dt)


func _weapon_tick(_delta: float) -> void:
	pass          # (goes with the physics steps, where he fires)


func _reload_tick(delta: float) -> void:
	weapon.reloading -= delta
	if weapon.reloading <= 0.0:
		weapon.ammo = weapon.def.get("mag", 10)
		Sfx.play("reload_in", global_position, -10.0)


func _set_state(s: int) -> void:
	if s == S.IDLE or s == S.PATROL:
		heard_squad = false
	state = s
	state_t = 0.0
	path = PackedVector2Array()


## Sniper: stays put and holds the aim on the target for ~1.4 s - the scope glints (visible from far
## away, even in the dark) - then one heavy shot; the bolt cycles and he aims again.
func _sniper_fire(delta: float, aim_to: Vector2) -> void:
	desired_move = Vector2.ZERO
	if weapon == null or weapon.is_reloading():
		glint = maxf(0.0, glint - delta)
		return
	if weapon.ammo <= 0:
		glint = 0.0
		start_reload(999)
		return
	var err: float = absf(angle_difference(aim_dir.angle(), aim_to.angle()))
	if reaction <= 0.0 and err < 0.2:
		glint = minf(1.0, glint + delta / 1.6)
		if glint > 0.3 and target == raid.player:
			raid.hint("sniper", "远处有反光——狙击手在瞄你！马上躲到掩体后面。")
	else:
		glint = maxf(0.0, glint - delta * 0.5)
	if glint >= 1.0:
		if try_fire(true, accuracy * (1.0 + supp)):
			glint = 0.0
			reaction = 1.0
	else:
		try_fire(false)


func torch_on() -> bool:
	return torch and not dead and raid != null and raid.night_level() > 0.45


# ------------------------------------------------------------------ perception
func _perceive() -> void:
	var eye := eye_world()
	var fov := deg_to_rad(75.0) if state != S.COMBAT else PI
	var seen: Actor = null
	var seen_d := INF
	# the player: gradual detection (stealth meter)
	var p: Player = raid.player
	var p_vis := false
	if p != null and hostile_to(p):
		var to := p.eye_world() - eye
		var d := to.length()
		var in_fov: bool = abs(angle_difference(aim_dir.angle(), to.angle())) < fov or d < 50.0
		# a flashlight beam reaches further than eyes do in the dark
		var sight_r: float = raid.enemy_sight
		if p.torch_lit():
			sight_r *= 1.4   # a lit flashlight gives the player away in the dark
		if torch_on() and absf(angle_difference(aim_dir.angle(), to.angle())) < 0.45:
			sight_r = maxf(sight_r, 330.0)
		if sniper and (state == S.COMBAT or absf(angle_difference(aim_dir.angle(), to.angle())) < 0.35):
			sight_r = maxf(sight_r, 430.0)
		if d < sight_r and in_fov and raid.line_of_sight(eye, p.eye_world()):
			p_vis = true
			var rate: float = 1.6 * clamp(1.4 - d / (sight_r * 0.9), 0.3, 1.3)
			if p.sprinting:
				rate *= 1.4
			if Input.is_action_pressed("walk"):
				rate *= 0.6
			if state == S.COMBAT or state == S.SEARCH or state == S.INVESTIGATE:
				rate *= 2.5
			spot = min(1.0, spot + rate * 0.15 * minf(stride, 2.0))
			if spot >= 1.0:
				seen = p
				seen_d = d
		else:
			spot = max(0.0, spot - 0.04)
	# other factions: spotted on sight
	var r2: float = raid.enemy_sight * 0.85
	for e in raid.around(global_position):
		if not is_instance_valid(e):
			continue
		var to2: Vector2 = e.global_position - global_position
		if to2.length_squared() > r2 * r2 or not hostile_to(e):
			continue
		var d2 := to2.length()
		if d2 >= seen_d:
			continue
		if e is Hound and e.state == Hound.S.WANDER and d2 > (140.0 if team != 3 else 70.0):
			continue   # leave roaming packs alone unless they come close
		if d2 > 60.0 and abs(angle_difference(aim_dir.angle(), to2.angle())) > fov:
			continue
		if raid.line_of_sight(eye, e.eye_world()):
			seen = e
			seen_d = d2
	# stick with the current target while it stays visible
	if target != null and target != seen and is_instance_valid(target) and not target.dead:
		if target == p and p_vis and spot >= 1.0:
			seen = p
	can_see = seen != null
	if seen:
		target = seen
		last_known = seen.global_position
		if state != S.COMBAT and state != S.COVER:
			_enter_combat()
	elif target != null and (not is_instance_valid(target) or target.dead):
		target = null
		if state == S.COMBAT or state == S.COVER:
			_set_state(S.SEARCH if randf() < 0.5 else S.IDLE)


## A bullet from the player cracked past: aim worse for a moment, a sniper loses his aim, heavy fire
## drives raiders into cover, and an unaware one now knows roughly where the shots came from.
func suppress(shooter: Node) -> void:
	if dead:
		return
	supp = minf(1.0, supp + 0.3)
	if sniper:
		glint = maxf(0.0, glint - 0.5)
	if not (shooter is Actor) or shooter.team == team:
		return
	if state != S.COMBAT and state != S.COVER:
		target = shooter
		last_known = shooter.global_position + Vector2(randf_range(-60, 60), randf_range(-60, 60))
		_enter_combat()
		reaction = 0.6
	elif state == S.COMBAT and supp > 0.6 and randf() < 0.4:
		_bark("suppressed")
		_seek_cover()


func _enter_combat() -> void:
	_set_state(S.COMBAT)
	alert_ms = Game.ms()
	if target == raid.player:
		raid.spotted_stinger(self)
	reaction = randf_range(0.35, 0.7)
	opening_burst = target == raid.player and not sniper and title == "" and raid.map.region == "forest" and Story.index() < 3
	if opening_burst:
		# On first contact give time to break line of sight. A direct hit still provokes
		# the normal fast return shot in _on_hurt. Later bursts keep the weapon's cadence.
		reaction += 0.25 if not heard_squad else 0.55
		burst_left = 0
	heard_squad = false
	strafe = 1.0 if randf() < 0.5 else -1.0
	_bark("alert")
	# alert group mates
	for e in raid.enemies:
		if is_instance_valid(e) and e != self and not e.dead and e.get("group") == group:
			if e.global_position.distance_to(global_position) < 300.0 and e.has_method("alerted"):
				e.alerted(last_known)


func alerted(pos: Vector2) -> void:
	if state == S.COMBAT or state == S.COVER:
		return
	last_known = pos
	if state != S.INVESTIGATE:
		heard_squad = true
	_look_into()
	spot = maxf(spot, 0.6)


## On his way already he turns a little later (see _investigate): in a fight there is something to hear ten times a second.
func _look_into() -> void:
	if state == S.INVESTIGATE:
		state_t = 0.0
	else:
		_set_state(S.INVESTIGATE)


func hear(pos: Vector2, source: Node) -> void:
	if dead or state == S.COMBAT or state == S.COVER:
		if state == S.COMBAT and source == target and not can_see:
			last_known = pos
		return
	if source is Actor and source.team == team:
		# friendly gunfire: check what they're shooting at
		if source.get("target") != null:
			alerted(source.last_known)
		return
	last_known = pos
	spot = max(spot, 0.5)
	if state != S.INVESTIGATE:
		_bark("hear")
	_look_into()


func _bark(kind_: String) -> void:
	if bark_t > Game.ms() / 1000.0:
		return
	bark_t = Game.ms() / 1000.0 + 3.0
	var lines := {"alert": ["在那！", "有人！", "开火！", "找到你了！"], "hear": ["什么声音？", "谁在那？", "过去看看。"],
		"search": ["跑哪去了…", "出来！", "别躲了。"], "hurt": ["啊！", "我中弹了！", "掩护我！"], "grenade": ["手雷！", "接着！", "吃这个！"],
		"suppressed": ["压得抬不起头！", "火力太猛了！", "趴下！"], "reload": ["换弹！", "掩护我，换弹！", "弹匣空了！"]}
	var arr: Array = lines.get(kind_, [""])
	if kind == "warden":
		var wl := {"alert": ["接敌！", "掠夺者！", "开火！"], "hear": ["有动静。", "注意警戒。"], "search": ["搜索前进。", "别让他跑了。"],
			"hurt": ["我中弹了！", "掩护！"], "friendly": ["看着点打！", "自己人！"], "reload": ["换弹，掩护我！"]}
		arr = wl.get(kind_, arr)
	elif kind == "deserter":
		var dl := {"alert": ["别过来！", "离这远点！", "开火！"], "hear": ["谁？", "有人来了。"], "search": ["出来！", "我知道你在那…"],
			"hurt": ["呃！", "面罩破了！"], "reload": ["换弹匣！"]}
		arr = dl.get(kind_, arr)
	elif kind.begins_with("tower"):
		var tl := {"alert": ["入侵者！", "发现目标！", "守住大门！"], "hear": ["那边有动静。", "过去看看。"], "search": ["搜！", "别让他进楼。"],
			"hurt": ["中弹了！", "需要支援！"], "reload": ["换弹匣！"], "suppressed": ["火力太猛！", "趴下！"]}
		arr = tl.get(kind_, arr)
	elif kind == "boss_badger":
		var bl := {"alert": ["又来一个送死的。", "老葛派你来的？"], "hear": ["去个人看看。"], "search": ["出来，别浪费我的时间。"],
			"hurt": ["就这点本事？"], "reload": ["盯住他，我换弹链！"], "grenade": ["接着。"], "phase": ["都给我过来！", "想要钥匙？从我身上拿！"]}
		arr = bl.get(kind_, arr)
	elif kind == "boss_crow":
		var cl := {"alert": ["你不该来这里。", "白塔不会关。"], "hear": ["他来了。"], "search": ["我听得见你的呼吸。"],
			"hurt": ["没用的。"], "reload": ["……"], "grenade": ["让开。"], "phase": ["守备队，集合！", "把它们放出来。"]}
		arr = cl.get(kind_, arr)
	if seen_by_player and raid.hud and raid.hud.has_method("bark"):
		raid.hud.bark(self, arr[randi() % arr.size()])


# ------------------------------------------------------------------ movement helpers
func _follow_path(delta: float, speed_mul := 1.0) -> bool:
	if path.is_empty() or path_i >= path.size():
		desired_move = Vector2.ZERO
		return true
	var tgt := path[path_i]
	var to := tgt - global_position
	if to.length() < 6.0:
		path_i += 1
		if path_i >= path.size():
			desired_move = Vector2.ZERO
			return true
		tgt = path[path_i]
		to = tgt - global_position
	desired_move = to.normalized() * speed_mul
	return false


func _go(pos: Vector2) -> void:
	path = raid.find_path(global_position, pos)
	path_i = 1 if path.size() > 1 else 0
	repath_t = 0.8


func _look_toward(dir: Vector2, delta: float, rate := -1.0) -> void:
	if rate < 0:
		rate = turn_rate
	var a := aim_dir.angle()
	var b := dir.angle()
	var diff := angle_difference(a, b)
	a += clamp(diff, -rate * delta, rate * delta)
	aim_dir = Vector2.from_angle(a)


# ------------------------------------------------------------------ states
func _idle(delta: float) -> void:
	desired_move = Vector2.ZERO
	look_angle += sin(state_t * 0.7) * delta * 0.6
	_look_toward(Vector2.from_angle(look_angle), delta, 1.2)
	if leader != null and (not is_instance_valid(leader) or leader.dead):
		leader = null   # squad leader down: carry on with the route
		home = global_position
	if leader != null:
		var goal := leader.global_position + follow_off.rotated(leader.aim_dir.angle())
		if global_position.distance_to(goal) > 26.0 and state_t > 0.4:
			_set_state(S.PATROL)
			_go(goal)
		elif leader.state != S.IDLE and leader.state != S.PATROL:
			alerted(leader.last_known)
		return
	if not route.is_empty():
		if state_t > idle_wait:
			idle_wait = randf_range(2.0, 6.0)
			route_i += route_step
			if route_i >= route.size() or route_i < 0:
				route_step = -route_step
				route_i = clampi(route_i + route_step * 2, 0, route.size() - 1)
			home = route[route_i]
			_set_state(S.PATROL)
			_go(route[route_i])
		return
	if state_t > randf_range(4.0, 9.0):
		var p := home + Vector2(randf_range(-90, 90), randf_range(-70, 70))
		_go(p)
		_set_state(S.PATROL)
		_go(p)


func _patrol(delta: float) -> void:
	if leader != null and is_instance_valid(leader) and not leader.dead:
		if repath_t <= 0.0:
			_go(leader.global_position + follow_off.rotated(leader.aim_dir.angle()))
			repath_t = 1.0
		var dl := global_position.distance_to(leader.global_position)
		var done_f := _follow_path(delta, clamp(0.45 + dl / 160.0, 0.5, 0.9))
		if desired_move.length() > 0.1:
			_look_toward(desired_move, delta, 2.5)
		if done_f and dl < 40.0:
			look_angle = leader.aim_dir.angle()
			_set_state(S.IDLE)
		return
	var done := _follow_path(delta, pace)
	if desired_move.length() > 0.1:
		_look_toward(desired_move, delta, 2.5)
	if done or state_t > (70.0 if not route.is_empty() else 12.0):
		look_angle = aim_dir.angle()
		_set_state(S.IDLE)


func _investigate(delta: float) -> void:
	if path.is_empty() and (repath_t <= 0.0 or state_t < 0.1) or repath_t <= 0.0 and state_t < 1.0:
		_go(last_known)
	var done := _follow_path(delta, 0.75)
	var look := (last_known - global_position)
	if look.length() > 8.0:
		_look_toward(look, delta, 3.0)
	if done:
		desired_move = Vector2.ZERO
		look_angle += delta * 1.5
		_look_toward(Vector2.from_angle(look_angle), delta, 2.0)
		if state_t > 8.0:
			_set_state(S.IDLE)
	if state_t > 20.0:
		_set_state(S.IDLE)


func _combat(delta: float) -> void:
	var p: Actor = target
	if p == null or not is_instance_valid(p) or p.dead:
		target = null
		_set_state(S.IDLE)
		return
	var to := p.global_position - global_position
	var d := to.length()
	if can_see:
		last_known = p.global_position
		# aim with lag + wobble
		var aim_to := (p.global_position + Vector2(0, -10) + p.velocity * 0.15) - (global_position + gun_pivot_local())
		_look_toward(aim_to, delta)
		aim_point = global_position + gun_pivot_local() + aim_dir * aim_to.length()
		reaction -= delta
		if sniper:
			_sniper_fire(delta, aim_to)
			return
		# movement: keep preferred distance, strafe
		var mv := Vector2.ZERO
		var dir := to.normalized()
		if d > pref_dist * 1.25:
			mv += dir * 0.8
		elif d < pref_dist * 0.6:
			mv -= dir * 0.8
		mv += Vector2(-dir.y, dir.x) * strafe * 0.6
		if randf() < delta * 0.5:
			strafe = -strafe
		desired_move = mv.limit_length(0.85)
		# fire in bursts
		var err: float = abs(angle_difference(aim_dir.angle(), aim_to.angle()))
		if weapon and not weapon.is_reloading():
			if weapon.ammo <= 0:
				start_reload(999)
				if randf() < 0.6:
					_bark("reload")   # a tell: he is busy for a couple of seconds - push now
				if hp < max_hp * 0.6:
					_seek_cover()
			elif reaction <= 0.0 and err < 0.25:
				if burst_pause > 0.0:
					burst_pause -= delta
					try_fire(false)
				else:
					if burst_left <= 0:
						var br: Array = weapon.def.get("ai_burst", [2, 6])
						burst_left = randi_range(br[0], br[1]) if weapon.mode() == "auto" else 1
						if opening_burst:
							burst_left = mini(burst_left, 3)
					if try_fire(true, accuracy * (1.0 + supp)):
						burst_left -= 1
						if burst_left <= 0:
							burst_pause = randf_range(0.35, 1.1)
							if opening_burst:
								burst_pause = maxf(0.85, burst_pause)
								opening_burst = false
							try_fire(false)
			else:
				try_fire(false)
		if hp < max_hp * 0.35 and state_t > 2.0 and randf() < delta * 0.8:
			_seek_cover()
	else:
		try_fire(false)
		lost_t += delta
		if sniper:
			glint = maxf(0.0, glint - delta * 2.0)
			desired_move = Vector2.ZERO
			if lost_t > 8.0:
				target = null
				_set_state(S.IDLE)
			return
		_maybe_grenade(delta)
		desired_move = desired_move.move_toward(Vector2.ZERO, delta * 3.0)
		if lost_t > hold_time:
			if _searchers() < 2 or lost_t > hold_time + 6.0:
				_set_state(S.SEARCH)
				_bark("search")
			elif randf() < delta * 0.5:
				# hold the angle, shuffle a bit
				desired_move = Vector2(-to.y, to.x).normalized() * strafe * 0.35
	if can_see:
		lost_t = 0.0
		hold_time = randf_range(1.6, 3.5)
		sight_t += delta
	else:
		sight_t = max(0.0, sight_t - delta * 2.0)


var lost_t := 0.0
var sight_t := 0.0
var hold_time := 2.5


## Flush a target out of cover: throw at its last known position after losing sight of it.
func _maybe_grenade(delta: float) -> void:
	nade_cd -= delta
	if nades <= 0 or nade_cd > 0.0 or lost_t < 1.0 or raid.grenades == null:
		return
	var d := global_position.distance_to(last_known)
	if d < 85.0 or d > 220.0 or randf() > delta * 1.5:
		return
	var aim := Vector2.INF
	for k in 4:
		var q := last_known + Vector2(randf_range(-18, 18), randf_range(-14, 14))
		if _throw_clear(q):
			aim = q
			break
	if aim == Vector2.INF:        # a tree in the way would send it straight back
		nade_cd = 1.0
		return
	nades -= 1
	nade_cd = 10.0
	_bark("grenade")
	aim_dir = (aim - global_position).normalized()
	raid.grenades.throw(global_position + Vector2(0, -10), aim, self, team)
	Sfx.play("grenade_pin", global_position, -6.0)


## Nothing solid on the first three quarters of the way.
func _throw_clear(to: Vector2) -> bool:
	var from := global_position + Vector2(0, -10)
	var q := PhysicsRayQueryParameters2D.create(from, from.lerp(to, 0.75), LAYER_SOLID)
	return get_world_2d().direct_space_state.intersect_ray(q).is_empty()


func _searchers() -> int:
	var n := 0
	for e in raid.men():
		if is_instance_valid(e) and e != self and not e.dead and e.state == S.SEARCH:
			n += 1
	return n


func _search(delta: float) -> void:
	if can_see:
		_set_state(S.COMBAT)
		reaction = randf_range(0.15, 0.35)
		return
	if path.is_empty() and state_t < 0.5:
		_go(last_known)
	var done := _follow_path(delta, 0.6)
	if desired_move.length() > 0.1:
		_look_toward(desired_move, delta, 3.0)
	else:
		look_angle += delta * 1.8
		_look_toward(Vector2.from_angle(look_angle), delta, 2.0)
	if done and state_t > 6.0:
		_set_state(S.INVESTIGATE)
	if state_t > 18.0:
		_set_state(S.IDLE)


var cover_pos := Vector2.ZERO


func _seek_cover() -> void:
	var p: Actor = target if target != null and is_instance_valid(target) else raid.player
	if p == null:
		return
	var best := Vector2.ZERO
	var bd := INF
	var from := p.eye_world()
	for i in 24:
		var a := TAU * i / 24.0
		for r in [40.0, 70.0, 100.0]:
			var c: Vector2 = global_position + Vector2.from_angle(a) * r
			var cell: Vector2i = raid.map.cell_of(c)
			if raid.map.is_solid(cell):
				continue
			if raid.line_of_sight(from, c + Vector2(0, -10)):
				continue
			var score: float = c.distance_to(global_position) + c.distance_to(p.global_position) * -0.2
			if score < bd:
				bd = score
				best = c
	if best != Vector2.ZERO:
		cover_pos = best
		_set_state(S.COVER)
		_go(best)
		_bark("hurt")


func _cover(delta: float) -> void:
	var done := _follow_path(delta, 1.0)
	var p: Actor = target if target != null and is_instance_valid(target) else null
	if p:
		_look_toward(p.global_position - global_position, delta, 3.0)
	if weapon and weapon.ammo < weapon.def.get("mag", 10) and not weapon.is_reloading():
		start_reload(999)
	if done and state_t > 3.5 or state_t > 8.0:
		hp = min(max_hp, hp + 10.0)
		_set_state(S.COMBAT if can_see else S.SEARCH)


func _on_hurt(_dmg: float, dir: Vector2, shooter: Node) -> void:
	if shooter is Actor and shooter.team == team and shooter != self:
		if randf() < 0.5:
			_bark("friendly")
		return
	if shooter is Actor and shooter.team != team:
		target = shooter
		last_known = shooter.global_position
		spot = 1.0
		if state != S.COMBAT and state != S.COVER:
			_enter_combat()
			reaction = 0.2
		aim_dir = aim_dir.slerp(-dir, 0.5)
		if title != "":
			_captain_hurt()
		elif randf() < 0.3:
			_bark("hurt")


## Captains: at two thirds and at one third of their health they throw smoke, fall back and call for help.
func _captain_hurt() -> void:
	if phase >= 2 or hp <= 0.0 or hp > max_hp * (0.66 - 0.33 * phase):
		return
	phase += 1
	bark_t = 0.0
	_bark("phase")
	nades += 1
	nade_cd = 0.0
	for i in 26:
		raid.fx.smoke(global_position + Vector2(randf_range(-18, 18), randf_range(-12, 12)), Color(0.8, 0.82, 0.84, 0.75), 1,
			Vector2(randf_range(-26, 26), randf_range(-24, 4)), randf_range(2.0, 16.0))
	if raid.ops:
		raid.ops.captain_calls(self)
	_seek_cover()
