class_name Mutant
extends Hound
## What became of the people of 白塔镇. Bad eyes, very good ears: noise brings them from far away, a slow step gets
## past them. Three kinds: mutant (claws, comes in groups), screamer (its scream calls everything near, keeps away
## itself), brute (slams, and charges - a charge into a wall leaves it dazed).

## States on top of Hound.S
const LISTEN := 10      # walks to where a noise came from and looks around there
const ROAR := 11        # screamer: breathes in, then screams; brute: roars before it charges
const CHARGE := 12
const DAZED := 13

const STATS := {
	"mutant": {"hp": 95.0, "walk": 26.0, "run": 100.0, "sight": 150.0, "ear": 1.25, "reach": 21.0, "dmg": [10.0, 15.0], "wind": 0.42, "rec": [0.5, 0.9]},
	"screamer": {"hp": 70.0, "walk": 30.0, "run": 108.0, "sight": 210.0, "ear": 1.45, "reach": 20.0, "dmg": [6.0, 9.0], "wind": 0.4, "rec": [0.8, 1.3]},
	"brute": {"hp": 520.0, "walk": 24.0, "run": 82.0, "sight": 190.0, "ear": 1.2, "reach": 31.0, "dmg": [26.0, 34.0], "wind": 0.7, "rec": [1.0, 1.5]},
}
const SCREAM_R := 620.0

var st: Dictionary
var look := 0
var spot := 0.0             # 0..1 how far it has made out the player (HUD ring)
var heard := Vector2.ZERO
var turn := false           # it heard something new
var last_seen := Vector2.ZERO
var lost_t := 0.0
var wait_t := 0.0
var groan_t := 5.0
var roar_cd := 0.0
var daze := 1.0
var slot := 0.0             # angle at which it closes in, so a group comes from several sides
var push := Vector2.ZERO
var push_t := 0.0
var wall_t := 0.0


func setup(raid_: Node, kind_: String, team_: int) -> void:
	super.setup(raid_, kind_, team_)
	st = STATS[kind]
	look = randi() % 3
	slot = randf() * TAU


func sprite_name() -> String:
	return "mutant_%d" % look if kind == "mutant" else kind


func _ready() -> void:
	super._ready()
	max_hp = st.hp
	hp = max_hp
	accel = 420.0 if kind == "brute" else 620.0
	death_snd = "death_mutant"
	tall = {"mutant": 40.0, "screamer": 52.0, "brute": 64.0}[kind]
	eye_h = {"mutant": 1.36, "screamer": 0.0, "brute": 1.95}[kind]
	eye_col = Color(1.0, 0.45, 0.12) if kind == "brute" else Color(1.0, 0.78, 0.3)
	groan_t = randf_range(2.0, 14.0)
	wait_t = randf_range(0.0, 6.0)
	aim_dir = Vector2.from_angle(randf() * TAU)
	if kind == "brute":
		title = "巨怪"
	var hs: CollisionShape2D = hitbox.get_child(0)
	var cap := CapsuleShape2D.new()
	cap.radius = 11.0 if kind == "brute" else 6.0
	cap.height = 42.0 if kind == "brute" else (34.0 if kind == "screamer" else 26.0)
	hs.shape = cap
	hs.rotation = 0.0
	hs.position = Vector2(0, -15 if kind == "brute" else (-14 if kind == "screamer" else -10))
	if kind == "brute":
		(get_child(0) as CollisionShape2D).shape.radius = 7.0


func paws() -> bool:
	return false


func can_be_countered() -> bool:
	return kind != "brute"


func unaware() -> bool:
	return kind != "brute" and state in [S.WANDER, LISTEN] and spot < 1.0


func ear() -> float:
	return st.ear


func eye_world() -> Vector2:
	return global_position + Vector2(0, -12)


func current_speed() -> float:
	match state:
		S.WANDER: return st.walk
		LISTEN: return 64.0
		S.CHASE: return st.run
		S.LUNGE: return 60.0 if kind == "brute" else 170.0
		S.RECOVER: return 20.0 if kind == "brute" else 46.0
		CHARGE: return 236.0
	return 30.0


# ------------------------------------------------------------------ perception
## Eyes: slow to make the player out, and only close by. A torch, sprinting help it, the walk key helps him.
func _notice() -> void:
	var p: Player = raid.player
	if p != null and hostile_to(p):
		var to := p.global_position - global_position
		var d := to.length()
		var sight: float = st.sight
		if p.torch_lit():
			sight *= 1.5
		elif raid.night_level() > 0.5:
			sight *= 0.75
		if p.sprinting:
			sight *= 1.25
		elif Input.is_action_pressed("walk") and not AutoTest.active:
			sight *= 0.6
		var in_view := d < 45.0 or absf(aim_dir.angle_to(to)) < 1.4
		if d < sight and in_view and raid.line_of_sight(eye_world(), p.eye_world()):
			spot = 1.0 if d < 40.0 else minf(1.0, spot + clampf(1.5 - d / sight, 0.25, 1.2) * 0.3)
		else:
			spot = maxf(0.0, spot - 0.04)
		if spot >= 1.0:
			_aggro(p)
			return
	var o := _sniff()
	if o:
		_aggro(o)


## Other people only when they are almost within reach: the garrison has learned to stand still.
func _sniff() -> Actor:
	for e in raid.around(global_position):
		if is_instance_valid(e) and e is Raider and e.global_position.distance_squared_to(global_position) < 72.0 * 72.0 and hostile_to(e):
			if raid.line_of_sight(eye_world(), e.eye_world()):
				return e
	return null


func hear(pos: Vector2, source: Node) -> void:
	if dead or (source is Actor and not hostile_to(source)):
		return
	if state == S.CHASE:
		if source == prey:
			last_seen = pos
			lost_t = 0.0
		return
	if state != S.WANDER and state != LISTEN:
		return
	go_listen(pos)
	if source is Actor and global_position.distance_to(pos) < 60.0 and raid.line_of_sight(eye_world(), source.eye_world()):
		_aggro(source)


func go_listen(pos: Vector2) -> void:
	if state == S.WANDER and randf() < 0.4:
		Sfx.play("mut_groan", global_position, -6.0, 0.12)
	heard = pos + Vector2.from_angle(randf() * TAU) * randf_range(6.0, 34.0)
	_set_state(LISTEN)
	wait_t = randf_range(3.5, 7.0)
	turn = true          # the way is looked for in _listen, twice a second at most: in a fight it hears ten shots a second


func _go(pos: Vector2) -> void:
	path = raid.find_path(global_position, pos)
	path_i = 1
	repath_t = 0.5


func _aggro(who: Actor = null) -> void:
	if who != null:
		prey = who
	if dead or state in [S.CHASE, S.WINDUP, S.LUNGE, S.RECOVER, ROAR, CHARGE, DAZED]:
		return
	if prey == null:
		prey = raid.player
	if prey == null:
		return
	_set_state(S.CHASE)
	last_seen = prey.global_position
	lost_t = 0.0
	repath_t = 0.0
	alert_ms = Game.ms()
	Sfx.play("mut_alert", global_position, 0.0 if kind != "brute" else 2.0, 0.12 if kind != "brute" else 0.3)
	if prey == raid.player:
		raid.spotted_stinger(self)
	# the ones next to it come along
	for e in raid.enemies:
		if e is Mutant and e != self and not e.dead and e.group == group and e.global_position.distance_squared_to(global_position) < 240.0 * 240.0:
			e._aggro(prey)


func _on_hurt(dmg: float, _dir: Vector2, shooter: Node) -> void:
	if randf() < 0.45:
		Sfx.play("mut_alert", global_position, -7.0, 0.2)
	if hostile_to(shooter):
		if state in [S.WANDER, LISTEN]:
			_aggro(shooter)
		elif shooter is Player:
			prey = shooter
			last_seen = shooter.global_position
			lost_t = 0.0
	# a good hit stops it in its tracks; a screamer loses its breath
	if kind == "screamer" and state == ROAR and state_t < 0.6 and dmg > 14.0:
		roar_cd = 6.0
		_daze(0.9)
	elif kind == "mutant" and dmg >= 24.0 and state in [S.CHASE, S.WINDUP] and randf() < 0.45:
		_daze(0.34)


func take_hit(dmg: float, dir: Vector2, shooter: Node, pen: int, pos: Vector2, hit3 := Vector3.INF) -> void:
	if kind == "brute":      # hide like a tyre: soft bullets do little
		dmg *= {0: 0.6, 1: 0.8}.get(pen, 1.0)
	super.take_hit(dmg, dir, shooter, pen, pos, hit3)
	if kind == "brute":
		knock *= 0.12


func _daze(t: float) -> void:
	daze = t
	_set_state(DAZED)
	desired_move = Vector2.ZERO


# ------------------------------------------------------------------ behaviour
func _brain(delta: float) -> void:
	roar_cd -= delta
	groan_t -= delta
	if prey != null and (not is_instance_valid(prey) or prey.dead):
		prey = null
		if state != S.WANDER:
			_set_state(S.WANDER)
			wait_t = 2.0
	if groan_t <= 0.0:
		groan_t = randf_range(7.0, 18.0)
		if state in [S.WANDER, LISTEN] and raid.player and global_position.distance_squared_to(raid.player.global_position) < 420.0 * 420.0:
			Sfx.play("mut_groan", global_position, -9.0 if kind != "brute" else -3.0, 0.15)
	match state:
		S.WANDER:
			_wander(delta)
		LISTEN:
			_listen(delta)
		S.CHASE:
			_chase(delta)
		S.WINDUP:
			desired_move = Vector2.ZERO
			if prey:
				lunge_dir = (prey.global_position - global_position).normalized()
			if state_t > st.wind:
				_set_state(S.LUNGE)
				bit = false
				velocity = lunge_dir * (70.0 if kind == "brute" else 170.0)
				Sfx.play("mut_swing", global_position, 0.0 if kind != "brute" else 3.0, 0.1)
		S.LUNGE:
			_strike()
		S.RECOVER:
			desired_move = Vector2.ZERO
			if state_t > recover_time:
				_set_state(S.CHASE if prey else S.WANDER)
		ROAR:
			_roar()
		CHARGE:
			_charge(delta)
		DAZED:
			desired_move = Vector2.ZERO
			if state_t > daze:
				_set_state(S.CHASE if prey else S.WANDER)
	_spread(delta)


func _look(delta: float) -> void:
	if think_t <= 0.0:
		think_t = 0.15
		_notice()


func _wander(delta: float) -> void:
	_look(delta)
	if state != S.WANDER:
		return
	if path.is_empty() or path_i >= path.size():
		desired_move = Vector2.ZERO
		wait_t -= delta
		if wait_t <= 0.0:
			wait_t = randf_range(2.5, 8.0)
			wander_target = raid.free_pos_near(home + Vector2(randf_range(-84, 84), randf_range(-64, 64)))
			_go(wander_target)
		return
	_follow(1.0)


func _listen(delta: float) -> void:
	_look(delta)
	if state != LISTEN:
		return
	if turn and repath_t <= 0.0:
		turn = false
		_go(heard)
		repath_t = randf_range(0.4, 0.7)
	if path_i < path.size() and state_t < 14.0:
		_follow(1.0)
		return
	desired_move = Vector2.ZERO
	wait_t -= delta
	aim_dir = aim_dir.rotated(sin(state_t * 1.7) * delta * 1.6)
	if wait_t <= 0.0:
		home = global_position      # it stays where the noise was
		path = PackedVector2Array()
		_set_state(S.WANDER)


func _chase(delta: float) -> void:
	if prey == null:
		_set_state(S.WANDER)
		return
	var to := prey.global_position - global_position
	var d := to.length()
	if think_t <= 0.0:
		think_t = 0.15
		if d < 40.0 or (d < 420.0 and raid.line_of_sight(eye_world(), prey.eye_world())):
			last_seen = prey.global_position
			lost_t = 0.0
		else:
			lost_t += 0.15
		if lost_t > 4.5:
			spot = 0.0
			go_listen(last_seen)
			return
	var sees := lost_t < 0.1
	if kind == "screamer" and _keep_away(sees, to, d):
		return
	if kind == "brute" and sees and roar_cd <= 0.0 and d > 92.0 and d < 280.0:
		roar_cd = randf_range(6.5, 9.0)
		_set_state(ROAR)
		Sfx.play("brute_roar", global_position, 3.0, 0.05)
		raid.make_noise(global_position, 500.0, self)
		return
	if repath_t <= 0.0:
		repath_t = 0.35
		var goal := last_seen
		if sees:
			goal += Vector2.from_angle(slot) * clampf(d * 0.3, 0.0, 30.0)
		if sees and d < 130.0 and raid.line_of_sight(global_position + Vector2(0, -2), prey.global_position + Vector2(0, -2)):
			path = PackedVector2Array([global_position, goal])
		else:
			path = raid.find_path(global_position, goal)
		path_i = 1
	_follow(1.0)
	if sees and d < float(st.reach) + 5.0 and (kind == "brute" or _attackers() < 2):
		_set_state(S.WINDUP)
		lunge_dir = to.normalized()


## The screamer wants to be seen from afar and not touched. True while it is busy with that.
func _keep_away(sees: bool, to: Vector2, d: float) -> bool:
	if sees and roar_cd <= 0.0 and d < 330.0 and d > 30.0:
		roar_cd = randf_range(10.0, 14.0)
		_set_state(ROAR)
		desired_move = Vector2.ZERO
		raid.hint("screamer", "尖啸者在吸气——它一叫，附近的东西全会过来。先打它！")
		return true
	if not sees or d < 34.0 or d > 240.0:
		return false
	if repath_t <= 0.0:
		repath_t = 0.7
		var away := -to.normalized()
		var best := Vector2.INF
		var bs := -INF
		for i in 7:
			var c: Vector2 = global_position + away.rotated((i - 3) * 0.5) * 90.0
			if raid.map.is_solid(raid.map.cell_of(c)):
				continue
			var sc: float = c.distance_to(prey.global_position) - absf(i - 3) * 6.0
			if sc > bs:
				bs = sc
				best = c
		if best != Vector2.INF:
			path = raid.find_path(global_position, best)
			path_i = 1
	_follow(0.9)
	return true


func _roar() -> void:
	desired_move = Vector2.ZERO
	if prey:
		lunge_dir = (prey.global_position - global_position).normalized()
		aim_dir = lunge_dir
	if kind == "brute":
		if state_t > 0.85:
			_set_state(CHARGE)
			bit = false
			wall_t = 0.0
			velocity = lunge_dir * 120.0
		return
	if state_t < 0.6:
		return
	if not screamed:
		screamed = true
		Sfx.play("mut_scream", global_position, 5.0, 0.04)
		raid.fx.ring(global_position + Vector2(0, -18), 90.0, Color(0.95, 0.85, 0.8, 0.5), 0.5)
		raid.fx.ring(global_position + Vector2(0, -18), 46.0, Color(0.95, 0.85, 0.8, 0.6), 0.35)
		var p: Player = raid.player
		if p and not p.dead:
			var d := p.global_position.distance_to(global_position)
			if d < 300.0:
				p.add_trauma(0.45 * (1.0 - d / 300.0) + 0.1)
		for e in raid.enemies:
			if e is Hound and e != self and not e.dead and e.team == team:
				var de: float = e.global_position.distance_to(global_position)
				if de > SCREAM_R:
					continue
				if e is Mutant:
					if de < 200.0 and prey:
						e._aggro(prey)
					else:
						e.go_listen(last_seen)
				elif prey:
					e._aggro(prey)
	if state_t > 1.9:
		_set_state(S.CHASE)
		repath_t = 0.0


var screamed := false


func _set_state(s: int) -> void:
	super._set_state(s)
	screamed = false
	if s == S.RECOVER:
		recover_time = randf_range(st.rec[0], st.rec[1])


## Head down, straight on. People are thrown aside; a wall ends it, and leaves it dazed.
func _charge(delta: float) -> void:
	desired_move = lunge_dir
	aim_dir = lunge_dir
	step_fx -= delta
	if step_fx <= 0.0:
		step_fx = 0.13
		Sfx.play("brute_step", global_position, 2.0, 0.1)
		raid.fx.dust(global_position, 3, Color(0.8, 0.84, 0.9, 0.5))
		_shake(0.12, 240.0)
	if not bit:
		for a in _humans():
			if a.global_position.distance_to(global_position) < 21.0:
				bit = true
				a.take_hit(randf_range(30.0, 38.0), lunge_dir, self, 0, a.global_position + Vector2(0, -8))
				a.knock += (lunge_dir + Vector2(-lunge_dir.y, lunge_dir.x) * 0.4).normalized() * 330.0
				Sfx.play("brute_slam", global_position, 0.0, 0.1)
				_set_state(S.RECOVER)
				return
	wall_t = wall_t + delta if state_t > 0.18 and get_real_velocity().length() < 70.0 else 0.0
	if wall_t > 0.05:
		Sfx.play("brute_slam", global_position, 4.0, 0.05)
		raid.fx.dust(global_position + lunge_dir * 8.0, 12, Color(0.7, 0.7, 0.7, 0.7))
		raid.fx.chips(global_position + lunge_dir * 10.0 + Vector2(0, -12), -lunge_dir, Color(0.6, 0.6, 0.58), 10)
		_shake(0.4, 300.0)
		raid.hint("brute", "巨怪撞墙后会晕一会儿——引它冲向墙壁，再开火。")
		_daze(1.9)
	elif state_t > 1.35:
		_set_state(S.RECOVER)


var step_fx := 0.0


func _strike() -> void:
	desired_move = Vector2.ZERO
	if kind == "brute":
		if not bit and state_t > 0.07:
			bit = true
			var c := global_position + lunge_dir * 20.0
			Sfx.play("brute_slam", c, 3.0, 0.08)
			raid.fx.ring(c, 44.0, Color(0.9, 0.9, 0.92, 0.5), 0.3)
			raid.fx.dust(c, 12, Color(0.8, 0.83, 0.88, 0.6))
			_shake(0.45, 220.0)
			for a in _humans():
				var v: Vector2 = a.global_position - c
				if v.length() < 38.0:
					var dir := v.normalized() if v.length() > 2.0 else lunge_dir
					a.take_hit(randf_range(st.dmg[0], st.dmg[1]), dir, self, 0, a.global_position + Vector2(0, -8))
					a.knock += dir * 230.0
		if state_t > 0.45:
			_set_state(S.RECOVER)
		return
	if not bit and state_t < 0.2 and prey:
		var to := prey.global_position - global_position
		if to.length() < float(st.reach) + 3.0 and lunge_dir.dot(to.normalized()) > 0.1:
			bit = true
			prey.take_hit(randf_range(st.dmg[0], st.dmg[1]), lunge_dir, self, 0, prey.global_position + Vector2(0, -9))
			if randf() < 0.25:
				prey.bleed = maxf(prey.bleed, 0.9)
			Sfx.play("hound_bite", global_position, -3.0, 0.15)
	if state_t > 0.28:
		_set_state(S.RECOVER)


func _humans() -> Array:
	var out: Array = []
	if raid.player and hostile_to(raid.player):
		out.append(raid.player)
	for e in raid.enemies:
		if e is Raider and hostile_to(e):
			out.append(e)
	return out


func _shake(k: float, r: float) -> void:
	var p: Player = raid.player
	if p and not p.dead:
		var d := p.global_position.distance_to(global_position)
		if d < r:
			p.add_trauma(k * (1.0 - d / r))


## Keep a little apart from each other: they have no bodies for one another.
func _spread(delta: float) -> void:
	push_t -= delta
	if push_t <= 0.0:
		push_t = randf_range(0.14, 0.22)
		push = Vector2.ZERO
		if state in [S.CHASE, LISTEN]:
			for e in raid.around(global_position):
				if is_instance_valid(e) and e != self:
					var v: Vector2 = global_position - e.global_position
					if v.length_squared() < 17.0 * 17.0 and e is Mutant and not e.dead:
						var l := v.length()
						push += (v / l if l > 0.5 else Vector2.from_angle(slot)) * (1.0 - l / 17.0)
	if push != Vector2.ZERO:
		desired_move = (desired_move + push * 0.8).limit_length(1.0)


# ------------------------------------------------------------------ looks
func _steps(delta: float) -> void:
	var v := velocity.length()
	if v <= 6.0 or state in [S.WINDUP, S.LUNGE, S.RECOVER, ROAR, CHARGE]:
		return
	anim_t += delta * v / (11.0 if kind != "brute" else 12.0)
	var w: Array = _meta.anims.walk
	var f := int(anim_t) % w.size()
	if f != last_step_frame and (f == 1 or f == 4):
		_on_step()
	last_step_frame = f


func _pose(delta: float) -> void:
	var anims: Dictionary = _meta.get("anims", {})
	var atk: Array = anims.get("attack", [0, 0, 0])
	var speed := velocity.length()
	match state:
		S.WINDUP:
			body.frame = atk[0]
		S.LUNGE:
			body.frame = atk[1]
		S.RECOVER:
			body.frame = atk[2] if state_t < 0.4 else anims.idle[0]
		ROAR:
			var sc: Array = anims.get("scream", [0])
			body.frame = sc[0] if state_t < 0.6 else sc[1 + int(state_t * 14.0) % 2]
		CHARGE:
			anim_t += delta * 13.0
			var ch: Array = anims.get("charge", anims.walk)
			body.frame = ch[int(anim_t) % ch.size()]
		_:
			if speed > 6.0:
				anim_t += delta * speed / (11.0 if kind != "brute" else 12.0)
				var w: Array = anims.walk
				var f := int(anim_t) % w.size()
				body.frame = w[f]
				if f != last_step_frame and (f == 1 or f == 4):
					_on_step()
				last_step_frame = f
			else:
				anim_t += delta * 1.5
				body.frame = anims.idle[int(anim_t) % 2]
	body.position.x = sin(state_t * 60.0) * 0.8 if state == DAZED and kind != "brute" else 0.0


func _crunch(deep: float, v := 4.0) -> void:
	if kind == "brute":
		Sfx.play("step_snow_big", global_position, -4.0, 0.08)
	else:
		super._crunch(deep, v)


func _on_step() -> void:
	if kind == "brute":
		if not _feet_seen(snow_depth()):
			Sfx.play("brute_step", global_position, -3.0, 0.1)
		raid.fx.dust(global_position, 2, Color(0.8, 0.84, 0.9, 0.4))
		if state == S.CHASE:
			_shake(0.08, 160.0)
		if raid.map.t_at_px(global_position) == MapData.T.SNOW:
			_print(false)
		return
	super._on_step()


func die(killer: Node) -> void:
	super.die(killer)
	body.flip_v = false
	body.frame = (_meta.get("anims", {}).get("idle", [0]) as Array)[0]
	body.rotation = -PI / 2 * facing
	body.position = Vector2(0, -4)
	if kind == "brute":
		_shake(0.5, 260.0)
		Sfx.play("brute_slam", global_position, 0.0, 0.1)
