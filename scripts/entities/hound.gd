class_name Hound
extends Actor
## Mutant hound: pack hunter. wander -> chase -> bite (windup, lunge) -> recover.

enum S { WANDER, CHASE, WINDUP, LUNGE, RECOVER, FLEE }

var group := 0
var state := S.WANDER
var state_t := 0.0
var home := Vector2.ZERO
var think_t := 0.0
var path := PackedVector2Array()
var path_i := 0
var repath_t := 0.0
var lunge_dir := Vector2.ZERO
var bit := false
var seen_by_player := false
var wander_target := Vector2.ZERO
var alert_ms := -100000    # Game.ms() when the pack started chasing (HUD "!")
var _half := false
var growl_t := 0.0
var circle_dir := 1.0
var prey: Actor = null      # who the pack is hunting (player or any human)
var eye_h := 0.5            # glowing eyes in the dark: height in m (0: none) and colour
var eye_col := Color(1.0, 0.17, 0.1)


func sprite_name() -> String:
	return "hound"


func _ready() -> void:
	super._ready()
	max_hp = 55.0
	hp = max_hp
	move_speed = 46.0
	accel = 700.0
	home = global_position
	wander_target = home
	death_snd = "death_hound"
	tall = 24.0
	arms.visible = false
	gun.visible = false
	circle_dir = 1.0 if randf() < 0.5 else -1.0
	# smaller, lower hitbox
	var hs: CollisionShape2D = hitbox.get_child(0)
	var cap := CapsuleShape2D.new()
	cap.radius = 6.0
	cap.height = 24.0
	hs.shape = cap
	hs.rotation = PI / 2
	hs.position = Vector2(0, -5)


func current_speed() -> float:
	match state:
		S.CHASE: return 128.0
		S.LUNGE: return 240.0
		S.RECOVER: return 80.0
		S.FLEE: return 120.0
	return move_speed


func _set_state(s: int) -> void:
	state = s
	state_t = 0.0


func _physics_process(delta: float) -> void:
	if dead:
		return
	if _skip > 0:
		_skip -= 1
		return
	var n := reach()
	_skip = n - 1
	if n == 4 and state == S.WANDER and not errand:
		n = 1                 # nothing happens there anyway: its time passes at a sixth
		_skip = 5
		velocity = Vector2.ZERO
	stride = n
	var dt := delta * n          # for its head; in a big fight that works every other time
	if n == 1 and raid.crowded:
		_half = not _half
		if _half:
			super._physics_process(delta)
			return
		dt *= 2.0
	state_t += dt
	think_t -= dt
	repath_t -= dt
	_brain(dt)
	if desired_move.length_squared() > 0.0025:
		aim_dir = desired_move.normalized()
	super._physics_process(delta * n)


## How far it hears, against a man.
func ear() -> float:
	return 1.0


func _brain(delta: float) -> void:
	if prey != null and (not is_instance_valid(prey) or prey.dead or prey.global_position.distance_to(global_position) > 520.0):
		prey = null
		if state != S.WANDER:
			_set_state(S.WANDER)
	var p: Actor = prey if prey != null else raid.player
	var alive := p != null and is_instance_valid(p) and not p.dead
	var to := (p.global_position - global_position) if alive else Vector2.ZERO
	var d := to.length()
	match state:
		S.WANDER:
			if think_t <= 0.0:
				think_t = 0.3
				var found := _sniff()
				if found:
					_aggro(found)
			if global_position.distance_to(wander_target) < 8.0 or state_t > 6.0:
				wander_target = home + Vector2(randf_range(-70, 70), randf_range(-50, 50))
				state_t = 0.0
				path = raid.find_path(global_position, wander_target)
				path_i = 1
			_follow(0.6)
		S.CHASE:
			if not alive:
				_set_state(S.WANDER)
			else:
				if repath_t <= 0.0:
					repath_t = 0.4
					var tgt: Vector2 = p.global_position + Vector2(-to.y, to.x).normalized() * circle_dir * clamp(d * 0.3, 0.0, 40.0)
					if raid.line_of_sight(global_position + Vector2(0, -4), p.global_position + Vector2(0, -4)) and d < 140:
						path = PackedVector2Array([global_position, tgt])
					else:
						path = raid.find_path(global_position, tgt)
					path_i = 1
				_follow(1.0)
				if d < 34.0 and _attackers() == 0:
					_set_state(S.WINDUP)
					lunge_dir = to.normalized()
					Sfx.play("hound_growl", global_position, -2.0)
				growl_t -= delta
				if growl_t <= 0.0:
					growl_t = randf_range(1.5, 3.0)
					Sfx.play("hound_bark", global_position, -6.0)
		S.WINDUP:
			desired_move = -lunge_dir * 0.3
			if alive:
				lunge_dir = (p.global_position - global_position).normalized()
			if state_t > 0.32:
				_set_state(S.LUNGE)
				bit = false
				velocity = lunge_dir * 240.0
		S.LUNGE:
			desired_move = lunge_dir
			if alive and not bit and global_position.distance_to(p.global_position) < 16.0:
				bit = true
				var dmg := randf_range(8.0, 13.0)
				p.take_hit(dmg, lunge_dir, self, 0, p.global_position + Vector2(0, -8))
				if randf() < 0.3:
					p.bleed = max(p.bleed, 0.9)
				Sfx.play("hound_bite", global_position, 0.0)
			if state_t > 0.22:
				_set_state(S.RECOVER)
				circle_dir = -circle_dir
		S.RECOVER:
			if alive:
				desired_move = (-to.normalized() + Vector2(-to.y, to.x).normalized() * circle_dir).normalized()
			if state_t > recover_time:
				_set_state(S.CHASE if alive else S.WANDER)
				recover_time = randf_range(0.8, 1.4)
		S.FLEE:
			if alive:
				desired_move = -to.normalized()
			if state_t > 3.0:
				_set_state(S.CHASE if alive else S.WANDER)
	if hp < max_hp * 0.25 and state == S.CHASE and randf() < delta * 0.5:
		_set_state(S.FLEE)


var recover_time := 1.0


func _attackers() -> int:
	var n := 0
	for e in raid.beasts():
		if is_instance_valid(e) and not e.dead and (e.state == S.WINDUP or e.state == S.LUNGE):
			n += 1
	return n


## Nearest human worth hunting (sight within 230 px, or smell within 90 px).
func _sniff() -> Actor:
	var best: Actor = null
	var bd := 230.0
	for c in [raid.player] + raid.around(global_position):
		if c == null or not is_instance_valid(c) or c is Hound:
			continue
		var dd: float = c.global_position.distance_to(global_position)
		if dd >= bd or (c.team == 1 and dd > 110.0) or not hostile_to(c):
			continue
		if dd < 90.0 or raid.line_of_sight(global_position + Vector2(0, -6), c.eye_world()):
			best = c
			bd = dd
	return best


func _aggro(who: Actor = null) -> void:
	if who != null:
		prey = who
	if state == S.CHASE:
		return
	if prey == null:
		prey = raid.player
	_set_state(S.CHASE)
	alert_ms = Game.ms()
	Sfx.play("hound_bark", global_position, 0.0)
	if prey == raid.player:
		raid.spotted_stinger(self)
	for e in raid.enemies:
		if is_instance_valid(e) and e != self and not e.dead and e.get("group") == group and e.has_method("_aggro"):
			e._aggro(prey)


func _follow(mul: float) -> void:
	if path.is_empty() or path_i >= path.size():
		desired_move = Vector2.ZERO
		return
	var to := path[path_i] - global_position
	if to.length() < 6.0:
		path_i += 1
		if path_i >= path.size():
			desired_move = Vector2.ZERO
			return
		to = path[path_i] - global_position
	desired_move = to.normalized() * mul


func hear(pos: Vector2, source: Node) -> void:
	if state == S.WANDER and global_position.distance_to(pos) < 400.0 and hostile_to(source):
		_aggro(source)


func _on_hurt(_dmg: float, _dir: Vector2, shooter: Node) -> void:
	Sfx.play("hound_yelp", global_position, -2.0)
	if hostile_to(shooter) and (state == S.WANDER or prey == null or randf() < 0.5):
		prey = shooter
		if state == S.WANDER:
			_aggro(shooter)


func _process(delta: float) -> void:
	if dead:
		return
	if raid.view3d:
		delta = lazy(delta)
		if delta <= 0.0:
			return
		var side := aim_dir.x - aim_dir.y
		if absf(side) > 0.08:
			facing = 1 if side > 0.0 else -1
		_steps(delta)
		if hit_flash > 0.0:
			hit_flash -= delta
		if bleed > 0.0:
			_bleed_tick(delta)
		return
	var vd := vis_dir()
	if abs(vd.x) > 0.08:
		facing = 1 if vd.x > 0 else -1
	_pose(delta)
	body.flip_h = facing < 0
	_hit_flash_tick(delta)
	_bleed_tick(delta)
	queue_redraw()


## What its feet do to the world (the 3D figure has its own legs).
func _steps(delta: float) -> void:
	var v := velocity.length()
	if v > 10.0:
		anim_t += delta * v / 10.0
		if int(anim_t) % 4 == 0 and randf() < 0.2:
			raid.fx.dust(global_position, 1)


func paws() -> bool:
	return true


func can_be_countered() -> bool:
	return true


func _pose(delta: float) -> void:
	var anims: Dictionary = _meta.get("anims", {})
	var fr: Array
	if state == S.WINDUP or state == S.LUNGE:
		fr = anims.get("bite", [0])
		body.frame = fr[0 if state == S.WINDUP else 1]
	elif velocity.length() > 10.0:
		anim_t += delta * velocity.length() / 10.0
		fr = anims.get("run", [0])
		body.frame = fr[int(anim_t) % fr.size()]
		if int(anim_t) % 4 == 0 and randf() < 0.2:
			raid.fx.dust(global_position, 1)
	else:
		anim_t += delta * 2.0
		fr = anims.get("idle", [0])
		body.frame = fr[int(anim_t) % fr.size()]


func die(killer: Node) -> void:
	super.die(killer)
	body.rotation = 0
	body.flip_v = true
	body.position = Vector2(0, -2)
